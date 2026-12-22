--!strict
-- StatPlan: geplante Verteilung freier Statpunkte und Vorschau der Werte (T-0056). Rein: keine
-- Roblox-Dienste. Rechnet nur zur Anzeige mit denselben Regelmodulen wie der Server; ob eine Verteilung
-- gilt, entscheidet allein der Server (AllocateStats). Tests: tests/StatPlan.spec.luau.

local CharacterRules = require(script.Parent.CharacterRules)
local ClassRules = require(script.Parent.ClassRules)
local CombatRules = require(script.Parent.CombatRules)
local DerivedStats = require(script.Parent.DerivedStats)
local EquipmentStats = require(script.Parent.EquipmentStats)

-- Zusätzlich geplante Punkte je Attribut-Id.
export type Plan = { [string]: number }

-- Teil der Server-Ansicht (CharacterView), den die Anzeige braucht.
export type CharacterInfo = {
	race: string,
	startClass: string,
	level: number,
	freePoints: number,
	allocated: { [string]: number },
	attributes: { [string]: number }, -- Startwert + verteilt, ohne Klassenbonus
}

-- Teil der Klassensammlung (ClassView), den die Anzeige braucht.
export type ClassInfo = {
	main: string?,
	attributeBonus: { [string]: number },
	classes: { { id: string, acquiring: boolean } },
}

export type AttributeRow = {
	id: string,
	current: number, -- Wert jetzt (mit Klassenbonus)
	after: number, -- Wert mit geplanten Punkten
	planned: number,
	recommended: boolean, -- Hauptattribut der eigenen Klasse
}

export type DerivedRow = {
	id: string,
	before: number,
	after: number,
}

export type Preview = {
	classId: string, -- Klasse, für die empfohlen wird
	attributes: { AttributeRow },
	derived: { DerivedRow },
}

local StatPlan = {}

function StatPlan.total(plan: Plan): number
	local sum = 0
	for _, amount in plan do
		sum += amount
	end
	return sum
end

-- Darf ein weiterer Punkt in id geplant werden? Obergrenze wie auf dem Server: Startwert + verteilt.
function StatPlan.canAdd(plan: Plan, id: string, character: CharacterInfo, cap: number): boolean
	local own = character.attributes[id]
	if own == nil then
		return false
	end
	return StatPlan.total(plan) < character.freePoints and own + (plan[id] or 0) < cap
end

-- Neuer Plan mit einem Punkt mehr (delta 1) oder weniger (delta -1); zweiter Wert: hat sich etwas geändert?
function StatPlan.change(
	plan: Plan,
	id: string,
	delta: number,
	character: CharacterInfo,
	cap: number
): (Plan, boolean)
	local result = table.clone(plan)
	local planned = result[id] or 0
	if delta > 0 then
		if not StatPlan.canAdd(plan, id, character, cap) then
			return result, false
		end
		result[id] = planned + 1
	else
		if planned <= 0 then
			return result, false
		end
		result[id] = if planned > 1 then planned - 1 else nil
	end
	return result, true
end

-- Plan an einen neuen Server-Stand anpassen: nie mehr als die freien Punkte, nie über die Obergrenze.
-- order: Attribut-Reihenfolge (stats.json).
function StatPlan.reconcile(
	plan: Plan,
	character: CharacterInfo,
	cap: number,
	order: { string }
): Plan
	local result: Plan = {}
	local left = character.freePoints
	for _, id in order do
		local own = character.attributes[id]
		if own ~= nil then
			local amount = math.min(plan[id] or 0, left, cap - own)
			if amount > 0 then
				result[id] = amount
				left -= amount
			end
		end
	end
	return result
end

-- Argumente für AllocateStats: ein Wert je Attribut in der Reihenfolge von stats.json.
function StatPlan.request(plan: Plan, order: { string }): { number }
	local args: { number } = {}
	for index, id in order do
		args[index] = plan[id] or 0
	end
	return args
end

-- Punkte, die ein neuer Server-Stand durch einen Stufenaufstieg gebracht hat (0 = kein Aufstieg).
-- Ohne früheren Stand (erster Empfang) gibt es keinen Hinweis.
function StatPlan.levelUpPoints(previous: CharacterInfo?, current: CharacterInfo): number
	if previous == nil or current.level <= previous.level then
		return 0
	end
	return math.max(0, current.freePoints - previous.freePoints)
end

-- Wirkung der Hauptklasse wie auf dem Server (ClassBonus.build): voll gelernte Hauptklasse, sonst die
-- Startklasse ohne Bonus.
function StatPlan.classProfile(
	rules: CharacterRules.Rules,
	startClass: string,
	classes: ClassInfo?
): CharacterRules.ClassProfile
	local main: string? = nil
	if classes and classes.main then
		for _, entry in classes.classes do
			if entry.id == classes.main and not entry.acquiring then
				main = entry.id
			end
		end
	end
	local mainStats = if main then ClassRules.stats(rules.classes, main) else nil
	local stats = mainStats or ClassRules.stats(rules.classes, startClass)
	assert(stats, "StatPlan: unbekannte Klasse")
	return {
		classId = stats.id,
		attributeBonus = if mainStats and classes then classes.attributeBonus else {},
		armorClass = stats.armorClass,
		passives = {},
		fromMain = mainStats ~= nil,
	}
end

local function toData(character: CharacterInfo, plan: Plan): CharacterRules.CharacterData
	local allocated = table.clone(character.allocated)
	for id, amount in plan do
		allocated[id] = (allocated[id] or 0) + amount
	end
	return {
		race = character.race,
		startClass = character.startClass,
		level = character.level,
		xp = 0,
		freePoints = 0,
		allocated = allocated,
		classPointsPending = 0,
		createdAt = 0,
	}
end

-- Abgeleitete Werte in der Reihenfolge der Anzeige. "damage" nur mit Kampf-Daten.
local DERIVED_ORDER = {
	"hp",
	"damage",
	"critChance",
	"mana",
	"manaRegen",
	"energy",
	"accuracy",
	"evasion",
	"merchantDiscount",
	"carryCapacity",
}

local function derivedValues(
	rules: CharacterRules.Rules,
	combat: CombatRules.Config?,
	data: CharacterRules.CharacterData,
	profile: CharacterRules.ClassProfile,
	gear: EquipmentStats.Gear?
): { [string]: number }
	local summary = CharacterRules.summary(rules, data, nil, profile)
	local values: { [string]: number } = {
		hp = EquipmentStats.maxHp(summary.hp, gear),
		mana = summary.mana,
		manaRegen = summary.manaRegen,
		energy = summary.energy,
		accuracy = summary.accuracy,
		evasion = summary.evasion * (1 - (if gear then gear.evasionPenalty else 0)),
		critChance = summary.critChance,
		merchantDiscount = summary.merchantDiscount,
		carryCapacity = summary.carryCapacity,
	}
	if combat then
		-- Normaler Treffer mit dem Basisangriff, ohne Krit und Schutz des Gegners.
		local attacker = CombatRules.playerAttacker(rules, combat, data, profile, gear)
		values.critChance = attacker.critChance
		values.damage = DerivedStats.hitDamage(rules.derived, {
			weaponDamage = attacker.weaponDamage,
			attribute = attacker.attribute,
			skillFactor = combat.basicAttack.skillFactor,
		}) * (1 + (if gear then gear.damageDealt else 0))
	end
	return values
end

-- Alles, was das Fenster anzeigt. combat: geprüfte combat.json oder nil (dann ohne Schadenszeile).
-- gear: Werte der angelegten Ausrüstung (EquipmentStats.compute) oder nil.
function StatPlan.preview(
	rules: CharacterRules.Rules,
	combat: CombatRules.Config?,
	character: CharacterInfo,
	classes: ClassInfo?,
	plan: Plan,
	gear: EquipmentStats.Gear?
): Preview
	local profile = StatPlan.classProfile(rules, character.startClass, classes)
	local stats = ClassRules.stats(rules.classes, profile.classId)
	assert(stats, "StatPlan: unbekannte Klasse")
	local before = toData(character, {})
	local after = toData(character, plan)
	local currentTotals = CharacterRules.attributes(rules, before, profile)
	local afterTotals = CharacterRules.attributes(rules, after, profile)

	local attributes: { AttributeRow } = {}
	for _, id in rules.stats.attributes do
		table.insert(attributes, {
			id = id,
			current = currentTotals[id],
			after = afterTotals[id],
			planned = plan[id] or 0,
			recommended = id == stats.primaryAttribute,
		})
	end

	local valuesBefore = derivedValues(rules, combat, before, profile, gear)
	local valuesAfter = derivedValues(rules, combat, after, profile, gear)
	local derived: { DerivedRow } = {}
	for _, id in DERIVED_ORDER do
		if valuesBefore[id] ~= nil then
			table.insert(derived, { id = id, before = valuesBefore[id], after = valuesAfter[id] })
		end
	end
	return { classId = profile.classId, attributes = attributes, derived = derived }
end

return StatPlan

--!strict
-- ClassBonus: Was die aktive Hauptklasse (und die Nebenklasse) am Kampfwert ändert (T-0033, D-0020):
-- Attributbonus nach Seltenheit (2 : 1 auf Haupt-/Zweitattribut), LP-Faktor und Hauptattribut der Klasse,
-- Rüstungsart und Passive. Passive der Nebenklasse wirken zu `subClass.passiveFactor` (0,5, D-0020).
-- Rein: keine Roblox-Dienste. Ausrüstung ist nicht enthalten. Tests: tests/ClassBonus.spec.luau.
-- Der Server (ClassService.profile) baut das Profil aus der Klassensammlung; CharacterRules.summary und
-- CombatRules nehmen es als optionalen Parameter. Ohne gültige Hauptklasse (nicht voll gelernt, legendär
-- ohne Werte in classes.json) gilt die Startklasse ohne Bonus und ohne Passive der Hauptklasse.

local ClassCatalog = require(script.Parent.ClassCatalog)
local ClassRules = require(script.Parent.ClassRules)
local ClassState = require(script.Parent.ClassState)

-- Mehr Schaden je erlittenem Treffer (Wutstau). perHit und maxBonus sind schon mit dem Faktor der Rolle skaliert.
export type HitTakenPassive = { perHit: number, maxBonus: number }
-- Jeder n-te Basisangriff trifft stärker (Schlagserie: Faktor, Schwerer Bolzen: Faktor + Rückstoß).
export type NthPassive = {
	every: number,
	multiplier: number,
	knockbackStuds: number, -- 0 = kein Rückstoß
	eliteKnockbackFactor: number, -- Rückstoß gegen Elite
	bossKnockbackFactor: number, -- Rückstoß gegen Bosse
}

export type Passives = {
	hitTaken: HitTakenPassive?, -- wutstau
	doubleStrike: NthPassive?, -- schlagserie
	heavyBolt: NthPassive?, -- schwererBolzen
	hiddenOpener: number?, -- hinterhalt: Zusatzschaden des ersten Treffers aus dem Verborgenen (Anteil)
}

export type Profile = {
	classId: string, -- Klasse, deren LP-Faktor und Hauptattribut gelten
	attributeBonus: { [string]: number }, -- Bonus der Hauptklasse (Seltenheit), leer bei gewöhnlich
	armorClass: string?, -- Rüstungsart der Hauptklasse (cloth, light, medium, heavy)
	passives: Passives,
	fromMain: boolean, -- false: Rückfall auf die Startklasse
}

-- Eingabe für die Passive eines Treffers.
export type AttackContext = {
	hitsTaken: number, -- erlittene Treffer im laufenden Kampf
	basicIndex: number?, -- Zähler der Basisangriffe (1 = erster), nil bei Skill-Treffern
	hidden: boolean, -- Angreifer ist verborgen
	target: string?, -- "normal" (Standard), "elite" oder "boss": bestimmt den Rückstoß
}

export type AttackModifiers = {
	multiplier: number, -- Faktor auf den Schaden
	knockbackStuds: number, -- Rückstoß in Studs (0 = keiner)
	usesHidden: boolean, -- der Treffer nutzt den Hinterhalt (Verborgenheit endet ohnehin beim Angriff)
}

local ClassBonus = {}

local PASSIVE_KIND = "passive"

local function emptyPassives(): Passives
	return {}
end

-- Skaliert einen Mehrfachfaktor (2.0 = doppelt) mit dem Anteil der Rolle: 1 + (m − 1) × f.
local function scaleMultiplier(multiplier: number, factor: number): number
	return 1 + (multiplier - 1) * factor
end

local function addPassive(
	passives: Passives,
	skillId: string,
	def: { [string]: any },
	factor: number
)
	if skillId == "wutstau" then
		local perHit = def.damagePerHitTaken
		local maxBonus = def.maxDamageBonus
		if type(perHit) == "number" and type(maxBonus) == "number" then
			passives.hitTaken = { perHit = perHit * factor, maxBonus = maxBonus * factor }
		end
	elseif skillId == "schlagserie" then
		local every = def.everyNthBasicAttack
		local multiplier = def.damageMultiplier
		if type(every) == "number" and every >= 1 and type(multiplier) == "number" then
			passives.doubleStrike = {
				every = every,
				multiplier = scaleMultiplier(multiplier, factor),
				knockbackStuds = 0,
				eliteKnockbackFactor = 1,
				bossKnockbackFactor = 1,
			}
		end
	elseif skillId == "schwererBolzen" then
		local every = def.everyNthBasicAttack
		local multiplier = def.factor
		local knockback = def.knockbackStuds
		local eliteFactor = def.eliteKnockbackFactor
		local bossFactor = def.bossKnockbackFactor
		if
			type(every) == "number"
			and every >= 1
			and type(multiplier) == "number"
			and type(knockback) == "number"
			and type(eliteFactor) == "number"
			and type(bossFactor) == "number"
		then
			passives.heavyBolt = {
				every = every,
				multiplier = scaleMultiplier(multiplier, factor),
				knockbackStuds = knockback * factor,
				eliteKnockbackFactor = eliteFactor,
				bossKnockbackFactor = bossFactor,
			}
		end
	elseif skillId == "hinterhalt" then
		local bonus = def.firstHitBonus
		if type(bonus) == "number" then
			passives.hiddenOpener = bonus * factor
		end
	end
end

-- Baut das Profil. skillDefs: Rohwerte der Klassen-Skills (classSkills.json -> skills); state: Sammlung;
-- startClass: Rückfall (Startklasse des Charakters). Der Attributbonus kommt aus classes.json (Seltenheit).
function ClassBonus.build(
	catalog: ClassCatalog.Config,
	classes: ClassRules.Config,
	skillDefs: { [string]: { [string]: any } },
	state: ClassState.State,
	startClass: string
): Profile
	local main = state.main
	local mainStats = if main ~= nil and ClassState.isLearned(state, main)
		then ClassRules.stats(classes, main)
		else nil
	local fromMain = mainStats ~= nil
	local classStats = mainStats or ClassRules.stats(classes, startClass)
	assert(classStats, "ClassBonus: Startklasse unbekannt: " .. startClass)

	local bonus: { [string]: number } = {}
	if mainStats and main then
		bonus = ClassState.attributeBonus(
			catalog,
			main,
			mainStats.primaryAttribute,
			mainStats.secondaryAttribute
		)
	end

	local passives = emptyPassives()
	if fromMain then
		for skillId, role in ClassState.unlockedSkills(catalog, state) do
			local def = skillDefs[skillId]
			if def and def.kind == PASSIVE_KIND then
				addPassive(passives, skillId, def, ClassState.passiveFactor(catalog, role))
			end
		end
	end
	return {
		classId = classStats.id,
		attributeBonus = bonus,
		armorClass = classStats.armorClass,
		passives = passives,
		fromMain = fromMain,
	}
end

-- Profil ohne Klassen-System (nur Startklasse, kein Bonus, keine Passive).
function ClassBonus.fallback(classes: ClassRules.Config, startClass: string): Profile
	local classStats = ClassRules.stats(classes, startClass)
	assert(classStats, "ClassBonus: Startklasse unbekannt: " .. startClass)
	return {
		classId = classStats.id,
		attributeBonus = {},
		armorClass = classStats.armorClass,
		passives = emptyPassives(),
		fromMain = false,
	}
end

-- Passive eines Treffers (Rückstoß schon nach Elite/Boss des Ziels): Wutstau (je erlittenem Treffer), Schlagserie und Schwerer Bolzen (jeder n-te
-- Basisangriff), Hinterhalt (aus dem Verborgenen). Faktoren multiplizieren sich.
function ClassBonus.attackModifiers(passives: Passives, context: AttackContext): AttackModifiers
	local multiplier = 1
	local knockback = 0
	local usesHidden = false

	local taken = passives.hitTaken
	if taken then
		multiplier *= 1 + math.min(taken.maxBonus, taken.perHit * math.max(0, context.hitsTaken))
	end
	local index = context.basicIndex
	if index ~= nil then
		for _, nth in { passives.doubleStrike, passives.heavyBolt } do
			if nth and index % nth.every == 0 then
				multiplier *= nth.multiplier
				local studs = nth.knockbackStuds
				if context.target == "boss" then
					studs *= nth.bossKnockbackFactor
				elseif context.target == "elite" then
					studs *= nth.eliteKnockbackFactor
				end
				knockback = math.max(knockback, studs)
			end
		end
	end
	local opener = passives.hiddenOpener
	if opener and context.hidden then
		multiplier *= 1 + opener
		usesHidden = true
	end
	return { multiplier = multiplier, knockbackStuds = knockback, usesHidden = usesHidden }
end

return ClassBonus

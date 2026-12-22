--!strict
-- EquipmentStats: Kampfwerte aus der angelegten Ausrüstung (T-0054). Rein: keine Roblox-Dienste.
-- Quellen: design/systems/items.md (Waffenfaktor, Rüstungsanteile, Qualität, Haltbarkeit, Handschuhe als
-- Waffe, Unikat-Wirkungen), stats.md (W, Schutz, Ausweichen). Zahlen: data/items/equipment.json, uniques.json,
-- data/balance/crafting.json (Qualität), stats.json (W). Tests: tests/EquipmentStats.spec.luau.
-- Das Verhalten ohne Waffe (waffenlos) steckt in CombatRules.playerAttacker.
-- Nicht enthalten: Schmuck-Attribute (die Instanz speichert kein gewähltes Attribut) und die Unikat-Wirkungen,
-- die es erst ab Thema 2 gibt (moveSpeed, manaRegenBonus, staminaRegenBonus, healingDone, thornsFactor,
-- startShield).

local DerivedStats = require(script.Parent.DerivedStats)
local ItemCatalog = require(script.Parent.ItemCatalog)

export type Gear = {
	weaponDamage: number, -- W der besten angelegten Waffe (mit Faktor, Qualität, Haltbarkeit); 0 = keine
	armor: number, -- Rüstungswert aller Teile und des Schilds
	evasionPenalty: number, -- Anteil, um den Ausweichen E sinkt (0,12 = −12 %)
	-- Sonderwirkungen der Unikate, als Anteile (0,05 = 5 %)
	critChance: number,
	damageDealt: number,
	lifesteal: number,
	maxHpBonus: number,
	cooldownRecovery: number,
	damageTakenReduction: number,
}

type Slot = { group: string, weaponFactor: number?, armorShare: number?, armorShareExtra: number? }
type ArmorClass = { base: number, perItemLevel: number, evasionModifier: number }
type Effect = { effect: string, theme: number, armorClass: string? }

export type Config = {
	slots: { [string]: Slot },
	armorClasses: { [string]: ArmorClass },
	shieldArmorClass: string,
	qualityFactor: { [string]: number },
	brokenAt: number,
	brokenEffectFactor: number,
	gloveWeaponFactor: number,
	gloveWeaponClasses: { [string]: boolean },
	effects: { [string]: { base: number, perTier: number } },
	effectCaps: { [string]: number },
	templates: { [string]: Effect },
}

-- Unikat-Wirkungen, die der Kampf auswertet; die Namen sind zugleich Felder von Gear.
local APPLIED_EFFECTS = {
	"critChance",
	"damageDealt",
	"lifesteal",
	"maxHpBonus",
	"cooldownRecovery",
	"damageTakenReduction",
}
local MAIN_HAND = "mainHand"
local GLOVES_KEY = "hands"
local SHIELD_ARMOR_CLASS = "heavy" -- items.md: Schild = Anteil der schweren Rüstungsformel

local EquipmentStats = {}

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

-- Lädt und prüft equipment.json, crafting.json (quality.tiers) und uniques.json. Fehler: (nil, Meldung).
function EquipmentStats.load(equipment: any, crafting: any, uniques: any): (Config?, string?)
	if type(equipment) ~= "table" or type(crafting) ~= "table" or type(uniques) ~= "table" then
		return nil, "EquipmentStats: eine Datendatei fehlt"
	end
	local slots: { [string]: Slot } = {}
	for id, def in equipment.slots or {} do
		if type(def) ~= "table" or type(def.group) ~= "string" then
			return nil, "equipment.json: slots." .. tostring(id) .. " ungültig"
		end
		if def.group == "weapon" and not isNumber(def.weaponFactor) then
			return nil, "equipment.json: weaponFactor fehlt bei " .. tostring(id)
		end
		if def.group == "armor" and not isNumber(def.armorShare) then
			return nil, "equipment.json: armorShare fehlt bei " .. tostring(id)
		end
		if def.group == "offhand" and not isNumber(def.armorShareExtra) then
			return nil, "equipment.json: armorShareExtra fehlt bei " .. tostring(id)
		end
		slots[id] = def
	end
	local armorClasses: { [string]: ArmorClass } = {}
	for id, def in equipment.armorClasses or {} do
		if
			type(def) ~= "table"
			or not isNumber(def.base)
			or not isNumber(def.perItemLevel)
			or not isNumber(def.evasionModifier)
		then
			return nil, "equipment.json: armorClasses." .. tostring(id) .. " ungültig"
		end
		armorClasses[id] = def
	end
	local fists = if type(equipment.weapons) == "table"
		then equipment.weapons.fistsFromGloves
		else nil
	local durability = equipment.durability
	if
		next(slots) == nil
		or armorClasses[SHIELD_ARMOR_CLASS] == nil
		or type(fists) ~= "table"
		or not isNumber(fists.weaponFactor)
		or type(fists.classes) ~= "table"
		or type(durability) ~= "table"
		or not isNumber(durability.brokenAt)
		or not isNumber(durability.brokenEffectFactor)
	then
		return nil, "equipment.json: slots, armorClasses, weapons oder durability ungültig"
	end
	local gloveClasses: { [string]: boolean } = {}
	for _, classId in fists.classes do
		gloveClasses[classId] = true
	end
	local qualityFactor: { [string]: number } = {}
	local tiers = if type(crafting.quality) == "table" then crafting.quality.tiers else nil
	for _, tier in tiers or {} do
		if type(tier) ~= "table" or type(tier.id) ~= "string" or not isNumber(tier.factor) then
			return nil, "crafting.json: quality.tiers ungültig"
		end
		qualityFactor[tier.id] = tier.factor
	end
	if next(qualityFactor) == nil then
		return nil, "crafting.json: quality.tiers fehlt"
	end
	local effects = uniques.effects
	local caps = uniques.effectCaps
	if type(effects) ~= "table" or type(caps) ~= "table" then
		return nil, "uniques.json: effects oder effectCaps fehlt"
	end
	for _, id in APPLIED_EFFECTS do
		local def = effects[id]
		if type(def) ~= "table" or not isNumber(def.base) or not isNumber(def.perTier) then
			return nil, "uniques.json: effects." .. id .. " ungültig"
		end
	end
	local templates: { [string]: Effect } = {}
	for id, def in uniques.templates or {} do
		if type(def) ~= "table" or type(def.effect) ~= "string" or not isNumber(def.theme) then
			return nil, "uniques.json: templates." .. tostring(id) .. " ohne effect oder theme"
		end
		templates[id] = { effect = def.effect, theme = def.theme, armorClass = def.armorClass }
	end
	return {
		slots = slots,
		armorClasses = armorClasses,
		shieldArmorClass = SHIELD_ARMOR_CLASS,
		qualityFactor = qualityFactor,
		brokenAt = durability.brokenAt,
		brokenEffectFactor = durability.brokenEffectFactor,
		gloveWeaponFactor = fists.weaponFactor,
		gloveWeaponClasses = gloveClasses,
		effects = effects,
		effectCaps = caps,
		templates = templates,
	},
		nil
end

function EquipmentStats.empty(): Gear
	return {
		weaponDamage = 0,
		armor = 0,
		evasionPenalty = 0,
		critChance = 0,
		damageDealt = 0,
		lifesteal = 0,
		maxHpBonus = 0,
		cooldownRecovery = 0,
		damageTakenReduction = 0,
	}
end

local function armorValue(class: ArmorClass, itemLevel: number): number
	return class.base + class.perItemLevel * itemLevel
end

-- Werte aus den angelegten Stücken ([Platzschlüssel] = Einzelstück). classId: Hauptklasse (Faustkämpfer
-- nutzen die Handschuhe als Waffe). Unbekannte oder unvollständige Stücke zählen nicht.
function EquipmentStats.compute(
	config: Config,
	derived: DerivedStats.Config,
	equipment: { [string]: ItemCatalog.Instance },
	classId: string
): Gear
	local gear = EquipmentStats.empty()
	local values = gear :: any
	for key, item in equipment do
		local slot = config.slots[item.slot]
		local quality = config.qualityFactor[item.quality]
		if slot == nil or quality == nil or not isNumber(item.itemLevel) then
			continue
		end
		local condition = if isNumber(item.durability)
				and item.durability <= config.brokenAt
			then config.brokenEffectFactor
			else 1
		local strength = quality * condition
		local template = if item.templateId then config.templates[item.templateId] else nil

		local weaponFactor: number? = nil
		if key == MAIN_HAND and slot.group == "weapon" then
			weaponFactor = slot.weaponFactor
		elseif key == GLOVES_KEY and config.gloveWeaponClasses[classId] then
			weaponFactor = config.gloveWeaponFactor
		end
		if weaponFactor then
			local damage = DerivedStats.weaponDamage(derived, item.itemLevel)
				* weaponFactor
				* strength
			gear.weaponDamage = math.max(gear.weaponDamage, damage)
		end

		if slot.group == "armor" then
			-- Unikate tragen ihre Rüstungsart in der Vorlage, nicht am Stück.
			local classKey = item.armorClass or (if template then template.armorClass else nil)
			local class = if classKey then config.armorClasses[classKey] else nil
			local share = slot.armorShare or 0
			if class then
				gear.armor += share * armorValue(class, item.itemLevel) * strength
				gear.evasionPenalty += share * math.max(0, -class.evasionModifier)
			end
		elseif slot.group == "offhand" then
			local class = config.armorClasses[config.shieldArmorClass]
			gear.armor += (slot.armorShareExtra or 0) * armorValue(class, item.itemLevel) * strength
		end

		if template and table.find(APPLIED_EFFECTS, template.effect) then
			local effect = config.effects[template.effect]
			values[template.effect] += (effect.base + effect.perTier * template.theme) * condition
		end
	end
	for _, id in APPLIED_EFFECTS do
		local cap = config.effectCaps[id]
		if cap then
			values[id] = math.min(values[id], cap)
		end
	end
	return gear
end

-- Höchste Lebenspunkte mit dem LP-Bonus der Ausrüstung (ganze Zahl nur, wenn ein Bonus wirkt).
function EquipmentStats.maxHp(baseHp: number, gear: Gear?): number
	if gear == nil or gear.maxHpBonus <= 0 then
		return baseHp
	end
	return math.floor(baseHp * (1 + gear.maxHpBonus) + 0.5)
end

return EquipmentStats

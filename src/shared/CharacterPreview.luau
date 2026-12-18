--!strict
-- CharacterPreview: Vorschau der Startwerte im Erstellungsbildschirm (T-0017, UI-Teil).
-- Rein: rechnet mit denselben Regelmodulen wie der Server (CharacterRules), nur zur Anzeige;
-- der Server entscheidet bei CreateCharacter. Texte stehen nicht hier, nur Ids und Zahlenformate;
-- die Beschriftung kommt über Lokalisierungsschlüssel (data/localization/client.json).

local CharacterRules = require(script.Parent.CharacterRules)
local ClassRules = require(script.Parent.ClassRules)
local RaceRules = require(script.Parent.RaceRules)

export type AttributeRow = {
	id: string, -- Attribut-Id (strength, …)
	value: number, -- Startwert gesamt
	raceBonus: number,
	classBonus: number,
}

export type DerivedRow = {
	id: string, -- hp, mana, manaRegen, stamina, accuracy, evasion, critChance, merchantDiscount, carryCapacity
	display: string, -- fertig formatierter Wert
}

export type Preview = {
	attributes: { AttributeRow },
	derived: { DerivedRow },
}

local CharacterPreview = {}

-- Reihenfolge der abgeleiteten Werte in der Anzeige.
local DERIVED_ORDER = {
	"hp",
	"mana",
	"stamina",
	"accuracy",
	"evasion",
	"critChance",
	"carryCapacity",
}

local PERCENT = 100

local function round(value: number, decimals: number): number
	local factor = 10 ^ decimals
	return math.floor(value * factor + 0.5) / factor
end

-- Zahl ohne unnötige Nachkommastellen ("12", "1.5").
function CharacterPreview.formatNumber(value: number, decimals: number): string
	return tostring(round(value, decimals))
end

-- Anteil (0,05) als Prozentwert ("5%", "5.3%").
function CharacterPreview.formatPercent(fraction: number): string
	return CharacterPreview.formatNumber(fraction * PERCENT, 1) .. "%"
end

local function formatDerived(id: string, value: number): string
	if id == "critChance" or id == "merchantDiscount" then
		return CharacterPreview.formatPercent(value)
	elseif id == "manaRegen" then
		return CharacterPreview.formatNumber(value, 1)
	end
	return CharacterPreview.formatNumber(value, 0)
end

-- Vorschau für Rasse + Startklasse. Fehler: (nil, Code) mit "unknownRace" oder "unknownClass".
function CharacterPreview.build(
	rules: CharacterRules.Rules,
	raceId: string,
	classId: string
): (Preview?, string?)
	local character, code = CharacterRules.create(rules, raceId, classId, 0)
	if character == nil then
		return nil, code
	end
	local summary = CharacterRules.summary(rules, character, classId)
	local raceBonus = RaceRules.attributeBonus(rules.races, raceId) or {}
	local classStats = ClassRules.stats(rules.classes, classId)
	local mainAttribute = if classStats then classStats.primaryAttribute else ""

	local attributes: { AttributeRow } = {}
	for _, id in rules.stats.attributes do
		table.insert(attributes, {
			id = id,
			value = summary.attributes[id],
			raceBonus = raceBonus[id] or 0,
			classBonus = if id == mainAttribute then rules.stats.startClassMainBonus else 0,
		})
	end

	local values: { [string]: number } = {
		hp = summary.hp,
		mana = summary.mana,
		manaRegen = summary.manaRegen,
		stamina = summary.stamina,
		accuracy = summary.accuracy,
		evasion = summary.evasion,
		critChance = summary.critChance,
		merchantDiscount = summary.merchantDiscount,
		carryCapacity = summary.carryCapacity,
	}
	local derived: { DerivedRow } = {}
	for _, id in DERIVED_ORDER do
		table.insert(derived, { id = id, display = formatDerived(id, values[id]) })
	end
	return { attributes = attributes, derived = derived }, nil
end

return CharacterPreview

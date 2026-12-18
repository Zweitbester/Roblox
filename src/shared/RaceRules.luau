--!strict
-- RaceRules: Rassen, Attributboni, Merkmale und Avatar-Zubehör (design/systems/races.md).
-- Rein: keine Roblox-Dienste; Zahlen aus data/balance/races.json, Zubehör-Haken aus raceAccessories.json.
-- Tests: tests/RaceRules.spec.luau.
-- Zubehör ist nur ein Datenhaken (Id, Art, Befestigungspunkt, Modell-Verweis); Modelle liefert das Art-Team.

export type Attributes = { [string]: number }

export type Accessory = {
	id: string,
	kind: string, -- ears, horns, scales, skinPattern, eyes, tail, face, shoulders
	attachment: string, -- Name des Roblox-Attachments am Avatar (z. B. HatAttachment)
	model: string, -- Verweis auf das Modell; leer = noch kein Asset
}

export type Race = {
	id: string,
	attributeBonus: Attributes, -- alle Attribute, fehlende mit 0
	traits: { [string]: { [string]: any } },
	recommendedClasses: { string },
	accessories: { Accessory },
}

export type Config = {
	order: { string }, -- Reihenfolge der Auswahl (wie Tabelle in races.md)
	races: { [string]: Race },
	bonusSum: number,
	bonusSumAllAttributes: number, -- Summe der Rasse mit +1 auf alle Attribute (Mensch)
	freeChangeUntilLevel: number,
}

-- Rassenmerkmale dürfen weder Sprunghöhe noch Grundtempo noch Trefferfläche/Größe ändern (Regel 3).
-- Ein Merkmal mit einem dieser Schlüsselwörter im Namen eines Wertes wird beim Laden abgelehnt.
local FORBIDDEN_TRAIT_WORDS: { string } = {
	"jump",
	"hitbox",
	"hitarea",
	"hitsurface",
	"basespeed",
	"walkspeed",
	"bodyscale",
	"avatarscale",
	"bodysize",
	"avatarsize",
}

local RaceRules = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

local function copyAccessory(source: Accessory): Accessory
	return {
		id = source.id,
		kind = source.kind,
		attachment = source.attachment,
		model = source.model,
	}
end

-- Schlüssel eines Merkmals, der ein verbotenes Wort enthält, sonst nil.
local function forbiddenKey(traits: any): string?
	for _, trait in traits do
		if type(trait) == "table" then
			for key in trait do
				local lowered = string.lower(tostring(key))
				for _, word in FORBIDDEN_TRAIT_WORDS do
					if string.find(lowered, word, 1, true) then
						return tostring(key)
					end
				end
			end
		end
	end
	return nil
end

local function loadAccessories(
	raw: any,
	raceIds: { [string]: boolean }
): ({ [string]: { Accessory } }?, string?)
	if
		type(raw) ~= "table"
		or type(raw.accessories) ~= "table"
		or type(raw.byRace) ~= "table"
		or type(raw.attachments) ~= "table"
		or type(raw.kinds) ~= "table"
	then
		return nil,
			"raceAccessories.json: Abschnitt fehlt (attachments, kinds, accessories, byRace)"
	end
	local attachments: { [string]: boolean } = {}
	for _, name in raw.attachments do
		attachments[tostring(name)] = true
	end
	local kinds: { [string]: boolean } = {}
	for _, name in raw.kinds do
		kinds[tostring(name)] = true
	end

	local defs: { [string]: Accessory } = {}
	for id, entry in raw.accessories do
		local where = "raceAccessories.json: Zubehör " .. tostring(id)
		if
			type(id) ~= "string"
			or type(entry) ~= "table"
			or not kinds[entry.kind]
			or not attachments[entry.attachment]
			or type(entry.model) ~= "string"
		then
			return nil, where .. ": kind, attachment oder model ungültig"
		end
		defs[id] =
			{ id = id, kind = entry.kind, attachment = entry.attachment, model = entry.model }
	end

	local result: { [string]: { Accessory } } = {}
	for raceId, list in raw.byRace do
		if type(raceId) ~= "string" or not raceIds[raceId] or type(list) ~= "table" then
			return nil,
				"raceAccessories.json: byRace enthält unbekannte Rasse " .. tostring(raceId)
		end
		local accessories: { Accessory } = {}
		local used: { [string]: boolean } = {}
		for _, accessoryId in list do
			local def = defs[accessoryId]
			if def == nil then
				return nil,
					string.format(
						"raceAccessories.json: %s nutzt unbekanntes Zubehör %s",
						raceId,
						tostring(accessoryId)
					)
			end
			-- Rassen-Zubehör hat Vorrang an seinem Befestigungspunkt: zwei Teile derselben Rasse
			-- dürfen sich keinen Punkt teilen.
			if used[def.attachment] then
				return nil,
					string.format(
						"raceAccessories.json: %s belegt %s doppelt",
						raceId,
						def.attachment
					)
			end
			used[def.attachment] = true
			table.insert(accessories, def)
		end
		result[raceId] = accessories
	end
	return result, nil
end

-- Prüft races.json und raceAccessories.json gegen die Attributliste aus stats.json.
-- Prüfungen: Reihenfolge (order) deckt alle Rassen genau einmal ab; Boni nur auf bekannte Attribute,
-- ganze Zahlen >= 0; Summe = attributeBonusSum (oder attributeBonusSumHuman bei +1 auf alle Attribute);
-- jede Rasse hat Merkmale; keine verbotenen Merkmale (Regel 3). Fehler: (nil, Meldung).
function RaceRules.load(
	racesRaw: any,
	accessoriesRaw: any,
	attributes: { string }
): (Config?, string?)
	if type(racesRaw) ~= "table" or type(racesRaw.races) ~= "table" then
		return nil, "races.json: Feld races fehlt"
	end
	local order = racesRaw.order
	if type(order) ~= "table" or #order == 0 then
		return nil, "races.json: order fehlt"
	end
	local bonusSum = racesRaw.attributeBonusSum
	local bonusSumAll = racesRaw.attributeBonusSumHuman
	local changeRaw = racesRaw.raceChange
	if
		not isWholeNumber(bonusSum)
		or not isWholeNumber(bonusSumAll)
		or type(changeRaw) ~= "table"
		or not isWholeNumber(changeRaw.freeUntilLevel)
	then
		return nil, "races.json: attributeBonusSum, attributeBonusSumHuman oder raceChange fehlt"
	end

	local attributeSet: { [string]: boolean } = {}
	for _, id in attributes do
		attributeSet[id] = true
	end

	local raceIds: { [string]: boolean } = {}
	local orderList: { string } = {}
	for _, id in order do
		if type(id) ~= "string" or raceIds[id] or racesRaw.races[id] == nil then
			return nil, "races.json: order enthält ungültige, doppelte oder unbekannte Rasse"
		end
		raceIds[id] = true
		table.insert(orderList, id)
	end
	for id in racesRaw.races do
		if not raceIds[id] then
			return nil, "races.json: Rasse fehlt in order: " .. tostring(id)
		end
	end

	local accessories, accessoryError = loadAccessories(accessoriesRaw, raceIds)
	if accessories == nil then
		return nil, accessoryError
	end

	local races: { [string]: Race } = {}
	for _, id in orderList do
		local raw = racesRaw.races[id]
		if type(raw) ~= "table" or type(raw.attributeBonus) ~= "table" then
			return nil, "races.json: " .. id .. ": attributeBonus fehlt"
		end
		local bonus: Attributes = {}
		for _, attribute in attributes do
			bonus[attribute] = 0
		end
		local sum = 0
		local onAll = true
		for attribute, amount in raw.attributeBonus do
			if not attributeSet[attribute] or not isWholeNumber(amount) or amount < 0 then
				return nil,
					"races.json: " .. id .. ": ungültiger Attributbonus " .. tostring(attribute)
			end
			bonus[attribute] = amount
			sum += amount
		end
		for _, attribute in attributes do
			if bonus[attribute] < 1 then
				onAll = false
			end
		end
		if not (sum == bonusSum or (onAll and sum == bonusSumAll)) then
			return nil,
				string.format(
					"races.json: %s: Bonus-Summe %d (erwartet %d, bei +1 auf alle %d)",
					id,
					sum,
					bonusSum,
					bonusSumAll
				)
		end
		if type(raw.traits) ~= "table" or next(raw.traits) == nil then
			return nil, "races.json: " .. id .. ": traits fehlt"
		end
		local forbidden = forbiddenKey(raw.traits)
		if forbidden then
			return nil,
				string.format(
					"races.json: %s: Merkmal-Wert %s verletzt Regel 3 (Sprung, Grundtempo, Trefferfläche)",
					id,
					forbidden
				)
		end
		local recommended: { string } = {}
		for _, classId in raw.recommendedClasses or {} do
			table.insert(recommended, tostring(classId))
		end
		races[id] = {
			id = id,
			attributeBonus = bonus,
			traits = raw.traits,
			recommendedClasses = recommended,
			accessories = accessories[id] or {},
		}
	end

	return {
		order = orderList,
		races = races,
		bonusSum = bonusSum,
		bonusSumAllAttributes = bonusSumAll,
		freeChangeUntilLevel = changeRaw.freeUntilLevel,
	},
		nil
end

-- Rassen-Ids in der Reihenfolge der Auswahl (Kopie).
function RaceRules.ids(config: Config): { string }
	return table.clone(config.order)
end

function RaceRules.get(config: Config, raceId: any): Race?
	if type(raceId) ~= "string" then
		return nil
	end
	return config.races[raceId]
end

-- Attributbonus der Rasse (Kopie, alle Attribute); unbekannte Rasse: nil.
function RaceRules.attributeBonus(config: Config, raceId: any): Attributes?
	local race = RaceRules.get(config, raceId)
	if race == nil then
		return nil
	end
	return table.clone(race.attributeBonus)
end

-- Datenhaken für das Rassen-Zubehör am Avatar (Kopien); unbekannte Rasse: nil, ohne Zubehör: {}.
function RaceRules.accessories(config: Config, raceId: any): { Accessory }?
	local race = RaceRules.get(config, raceId)
	if race == nil then
		return nil
	end
	local result: { Accessory } = {}
	for _, accessory in race.accessories do
		table.insert(result, copyAccessory(accessory))
	end
	return result
end

-- Sucht den Wert key in allen Merkmalen der Rasse (z. B. "carryCapacityBonus" bei Steinhünen).
-- Gibt den ersten Treffer zurück, sonst nil.
function RaceRules.traitValue(config: Config, raceId: any, key: string): any?
	local race = RaceRules.get(config, raceId)
	if race == nil then
		return nil
	end
	for _, trait in race.traits do
		if trait[key] ~= nil then
			return trait[key]
		end
	end
	return nil
end

return RaceRules

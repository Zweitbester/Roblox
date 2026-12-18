--!strict
-- StatRules: Attribute, Statpunkte, Obergrenzen und Umverteilen (design/systems/stats.md, Regeln 1–4).
-- Rein: keine Roblox-Dienste; alle Zahlen kommen aus data/balance/stats.json (StatRules.load).
-- Tests: tests/StatRules.spec.luau. Attribute werden über ihre Ids angesprochen (strength, dexterity, …).

export type Attributes = { [string]: number }

export type Config = {
	attributes: { string }, -- Reihenfolge wie in stats.json
	attributeSet: { [string]: boolean },
	baseAttribute: number,
	startClassMainBonus: number,
	pointsPerLevel: number,
	bonusEvery: number, -- jede n-te Stufe gibt Zusatzpunkte
	bonusAmount: number,
	attributeCap: number, -- ohne Ausrüstung
	levelCap: number,
	respecFreeUntilLevel: number,
	respecGoldPerLevel: number,
	respecCooldownHours: number,
}

export type AllocateResult = {
	allocated: Attributes,
	freePoints: number,
}

local SECONDS_PER_HOUR = 60 * 60

local StatRules = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

local function isPositiveWhole(value: any): boolean
	return isWholeNumber(value) and value >= 1
end

local function isNonNegativeWhole(value: any): boolean
	return isWholeNumber(value) and value >= 0
end

-- Prüft data/balance/stats.json und liefert die Attribut-Regeln. Fehler: (nil, Meldung).
function StatRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "stats.json: keine Tabelle"
	end
	local attributes = raw.attributes
	if type(attributes) ~= "table" or #attributes == 0 then
		return nil, "stats.json: attributes fehlt"
	end
	local attributeSet: { [string]: boolean } = {}
	local list: { string } = {}
	for _, id in attributes do
		if type(id) ~= "string" or id == "" or attributeSet[id] then
			return nil, "stats.json: attributes enthält ungültige oder doppelte Id"
		end
		attributeSet[id] = true
		table.insert(list, id)
	end

	local bonusPoints = raw.bonusPoints
	local respec = raw.respec
	if type(bonusPoints) ~= "table" or type(respec) ~= "table" then
		return nil, "stats.json: bonusPoints oder respec fehlt"
	end
	if
		not isNonNegativeWhole(raw.baseAttribute)
		or not isNonNegativeWhole(raw.startClassMainBonus)
		or not isNonNegativeWhole(raw.pointsPerLevel)
		or not isPositiveWhole(bonusPoints.everyLevels)
		or not isNonNegativeWhole(bonusPoints.amount)
		or not isPositiveWhole(raw.attributeCapWithoutEquipment)
		or not isPositiveWhole(raw.levelCap)
		or not isNonNegativeWhole(respec.freeUntilLevel)
		or not isNonNegativeWhole(respec.goldPerLevel)
		or type(respec.cooldownHours) ~= "number"
		or respec.cooldownHours < 0
	then
		return nil, "stats.json: Attribut-, Punkte- oder Umverteil-Werte fehlen oder sind ungültig"
	end
	if raw.baseAttribute + raw.startClassMainBonus > raw.attributeCapWithoutEquipment then
		return nil, "stats.json: Grundwert liegt über der Obergrenze"
	end

	return {
		attributes = list,
		attributeSet = attributeSet,
		baseAttribute = raw.baseAttribute,
		startClassMainBonus = raw.startClassMainBonus,
		pointsPerLevel = raw.pointsPerLevel,
		bonusEvery = bonusPoints.everyLevels,
		bonusAmount = bonusPoints.amount,
		attributeCap = raw.attributeCapWithoutEquipment,
		levelCap = raw.levelCap,
		respecFreeUntilLevel = respec.freeUntilLevel,
		respecGoldPerLevel = respec.goldPerLevel,
		respecCooldownHours = respec.cooldownHours,
	},
		nil
end

-- Neue Attribut-Tabelle, jedes Attribut mit value.
function StatRules.filled(config: Config, value: number): Attributes
	local result: Attributes = {}
	for _, id in config.attributes do
		result[id] = value
	end
	return result
end

function StatRules.isAttribute(config: Config, id: any): boolean
	return type(id) == "string" and config.attributeSet[id] == true
end

local function checkLevel(config: Config, level: number)
	assert(isPositiveWhole(level) and level <= config.levelCap, "StatRules: Stufe ungültig")
end

-- Statpunkte, die beim Erreichen von level dazukommen (level >= 2; Stufe 1 gibt keine).
function StatRules.pointsGainedAtLevel(config: Config, level: number): number
	checkLevel(config, level)
	if level < 2 then
		return 0
	end
	local points = config.pointsPerLevel
	if level % config.bonusEvery == 0 then
		points += config.bonusAmount
	end
	return points
end

-- Alle Statpunkte, die ein Charakter bis einschließlich level insgesamt bekommen hat
-- (verteilt + frei). Stufe 100: 2 × 99 + 3 × 10 = 228.
function StatRules.totalPointsAtLevel(config: Config, level: number): number
	checkLevel(config, level)
	return config.pointsPerLevel * (level - 1) + config.bonusAmount * (level // config.bonusEvery)
end

-- Startwerte: Grundwert + Rassenbonus + Bonus auf das Hauptattribut der Startklasse.
-- raceBonus darf Attribute auslassen (= 0). mainAttribute: Id des Hauptattributs der Startklasse.
function StatRules.startAttributes(
	config: Config,
	raceBonus: Attributes,
	mainAttribute: string
): Attributes
	assert(StatRules.isAttribute(config, mainAttribute), "StatRules: unbekanntes Hauptattribut")
	local result = StatRules.filled(config, config.baseAttribute)
	for id, bonus in raceBonus do
		assert(config.attributeSet[id], "StatRules: unbekanntes Attribut im Rassenbonus: " .. id)
		result[id] += bonus
	end
	result[mainAttribute] += config.startClassMainBonus
	return result
end

-- Summe aller Werte einer Attribut-Tabelle.
function StatRules.sum(values: Attributes): number
	local total = 0
	for _, value in values do
		total += value
	end
	return total
end

-- Gesamtwert je Attribut = Startwert + verteilte Punkte (ohne Ausrüstung).
function StatRules.totals(config: Config, start: Attributes, allocated: Attributes): Attributes
	local result: Attributes = {}
	for _, id in config.attributes do
		result[id] = (start[id] or 0) + (allocated[id] or 0)
	end
	return result
end

-- Verteilt Statpunkte. request = zusätzliche Punkte je Attribut (ganze Zahlen >= 0, fehlend = 0).
-- Prüft: nur bekannte Attribute, ganze Zahlen >= 0, mindestens 1 Punkt, Summe <= freePoints,
-- Startwert + verteilt + neu <= Obergrenze. Nichts wird verändert; Erfolg liefert die neuen Werte.
-- Fehlercodes: "invalidRequest", "nothingToAllocate", "noPoints", "cap".
function StatRules.allocate(
	config: Config,
	start: Attributes,
	allocated: Attributes,
	freePoints: number,
	request: Attributes
): (AllocateResult?, string?)
	local requested = 0
	for id, amount in request do
		if not StatRules.isAttribute(config, id) or not isNonNegativeWhole(amount) then
			return nil, "invalidRequest"
		end
		requested += amount
	end
	if requested == 0 then
		return nil, "nothingToAllocate"
	end
	if requested > freePoints then
		return nil, "noPoints"
	end

	local result: Attributes = {}
	for _, id in config.attributes do
		local value = (allocated[id] or 0) + (request[id] or 0)
		if (start[id] or 0) + value > config.attributeCap then
			return nil, "cap"
		end
		result[id] = value
	end
	return { allocated = result, freePoints = freePoints - requested }, nil
end

-- Goldpreis für das Umverteilen: bis zur freien Stufe 0, danach goldPerLevel × Stufe.
function StatRules.respecCost(config: Config, level: number): number
	checkLevel(config, level)
	if level <= config.respecFreeUntilLevel then
		return 0
	end
	return config.respecGoldPerLevel * level
end

-- Wartezeit zwischen zwei kostenpflichtigen Umverteilungen in Sekunden.
-- Annahme: Die Sperre gilt nur für kostenpflichtiges Umverteilen (Stufe > freie Stufe).
function StatRules.respecCooldownSeconds(config: Config): number
	return config.respecCooldownHours * SECONDS_PER_HOUR
end

return StatRules

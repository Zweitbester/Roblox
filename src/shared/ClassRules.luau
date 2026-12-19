--!strict
-- ClassRules: Klassen-Daten, die Charaktere und Formeln brauchen (Startklassen, Hauptattribut, LP-Faktor).
-- Rein: keine Roblox-Dienste; Zahlen aus data/balance/classes.json. Tests: tests/ClassRules.spec.luau.
-- Nicht Teil: Ränge, Klassenpunkte, Skills, Kombinieren (Klassen-/Skill-Tickets).

export type ClassStats = {
	id: string,
	primaryAttribute: string,
	secondaryAttribute: string,
	lpFactor: number,
	armorClass: string?, -- Rüstungsart: cloth, light, medium, heavy (nil, wenn die Daten sie nicht nennen)
}

export type Config = {
	stats: { [string]: ClassStats }, -- alle Klassen mit Attributen (Pfad-Klassen über statsFrom aufgelöst)
	starters: { string }, -- Grundklassen (gewöhnlich, Startwahl), alphabetisch sortiert
	starterSet: { [string]: boolean },
}

local ClassRules = {}

local function isPositiveNumber(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Prüft classes.json gegen die Attributliste. Startklassen = Klassen der Seltenheit "common" mit
-- eigenem Hauptattribut (ohne pathBase/combination). Fehler: (nil, Meldung).
function ClassRules.load(raw: any, attributes: { string }): (Config?, string?)
	if type(raw) ~= "table" or type(raw.classes) ~= "table" then
		return nil, "classes.json: Feld classes fehlt"
	end
	local attributeSet: { [string]: boolean } = {}
	for _, id in attributes do
		attributeSet[id] = true
	end

	local stats: { [string]: ClassStats } = {}
	local starters: { string } = {}

	local function read(id: string, entry: any): (ClassStats?, string?)
		if
			type(entry) ~= "table"
			or not attributeSet[entry.primaryAttribute]
			or not attributeSet[entry.secondaryAttribute]
			or not isPositiveNumber(entry.lpFactor)
		then
			return nil, "classes.json: " .. id .. ": Haupt-/Zweitattribut oder lpFactor ungültig"
		end
		return {
			id = id,
			primaryAttribute = entry.primaryAttribute,
			secondaryAttribute = entry.secondaryAttribute,
			lpFactor = entry.lpFactor,
			armorClass = if type(entry.armorClass) == "string" then entry.armorClass else nil,
		},
			nil
	end

	for id, entry in raw.classes do
		if type(id) == "string" and type(entry) == "table" then
			if entry.statsFrom == nil and entry.primaryAttribute ~= nil then
				-- Grundklassen und Kombinationsklassen tragen ihre Werte selbst.
				local result, err = read(id, entry)
				if result == nil then
					return nil, err
				end
				stats[id] = result
				if
					entry.rarity == "common"
					and entry.combination == nil
					and entry.pathBase == nil
				then
					table.insert(starters, id)
				end
			end
		end
	end
	-- Pfad-Klassen übernehmen die Werte ihrer Grundklasse.
	for id, entry in raw.classes do
		if type(entry) == "table" and type(entry.statsFrom) == "string" then
			local source = stats[entry.statsFrom]
			if source == nil then
				return nil, "classes.json: " .. id .. ": statsFrom verweist auf unbekannte Klasse"
			end
			stats[id] = {
				id = id,
				primaryAttribute = source.primaryAttribute,
				secondaryAttribute = source.secondaryAttribute,
				lpFactor = source.lpFactor,
				armorClass = source.armorClass,
			}
		end
	end

	if #starters == 0 then
		return nil, "classes.json: keine Startklassen gefunden"
	end
	table.sort(starters)
	local starterSet: { [string]: boolean } = {}
	for _, id in starters do
		starterSet[id] = true
	end
	return { stats = stats, starters = starters, starterSet = starterSet }, nil
end

-- Ids der Startklassen (Kopie, alphabetisch).
function ClassRules.starterIds(config: Config): { string }
	return table.clone(config.starters)
end

function ClassRules.isStarter(config: Config, classId: any): boolean
	return type(classId) == "string" and config.starterSet[classId] == true
end

-- Attribute und LP-Faktor einer Klasse (Pfad-Klassen wie ihre Grundklasse); unbekannt oder legendär: nil.
function ClassRules.stats(config: Config, classId: any): ClassStats?
	if type(classId) ~= "string" then
		return nil
	end
	return config.stats[classId]
end

return ClassRules

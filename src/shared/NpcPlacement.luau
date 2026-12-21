--!strict
-- NpcPlacement: ordnet Händler und Werkbänke den Feldern einer Ebene zu (T-0037, B-0001/B-0003) und rechnet
-- Spalte/Reihe in die Weltposition um. Quelle: data/world/layerNpcs.json
--   { version, layers = { ["<n>"] = { vendors = { {id, column, row} }, stations = { {id, column, row} } } },
--     dev = { ["<levelName>"] = { ... } } }
-- Spalten und Reihen sind 1-basiert wie im Parser. Eine Ebene ohne Eintrag hat keine Händler und keine
-- Stationen. Die Datei wird tolerant gelesen: Fehler ergeben Warnungen, nie einen Abbruch.
-- Rein (keine Roblox-Dienste); Tests: tests/NpcPlacement.spec.luau.

export type Spot = { id: string, column: number, row: number }

export type Placement = {
	vendors: { [string]: Spot },
	stations: { [string]: Spot },
	warnings: { string },
}

local NpcPlacement = {}

local function isCell(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

local function readList(
	list: any,
	kind: string,
	known: { [string]: boolean }?,
	into: { [string]: Spot },
	warnings: { string }
)
	if list == nil or known == nil then
		return -- known = nil: diese Art wird nicht gelesen (der Aufrufer braucht sie nicht), keine Warnung
	end
	if type(list) ~= "table" then
		table.insert(warnings, string.format("layerNpcs.json: %s ist keine Liste", kind))
		return
	end
	for index, entry in list do
		local id = if type(entry) == "table" then entry.id else nil
		if type(entry) ~= "table" or type(id) ~= "string" then
			table.insert(
				warnings,
				string.format("layerNpcs.json: %s Eintrag %s ohne id", kind, tostring(index))
			)
		elseif not known[id] then
			table.insert(warnings, string.format("layerNpcs.json: %s %q ist unbekannt", kind, id))
		elseif not isCell(entry.column) or not isCell(entry.row) then
			table.insert(
				warnings,
				string.format("layerNpcs.json: %s %q hat ungültige Spalte oder Reihe", kind, id)
			)
		elseif into[id] ~= nil then
			table.insert(
				warnings,
				string.format(
					"layerNpcs.json: %s %q kommt doppelt vor (erster Eintrag gilt)",
					kind,
					id
				)
			)
		else
			into[id] = { id = id, column = entry.column, row = entry.row }
		end
	end
end

-- Wählt den Eintrag der Ebene (layer ~= nil) oder des Entwicklungs-Levels (layer = nil, Schlüssel levelName).
-- knownVendors/knownStations: erlaubte Ids (vendors.json bzw. craftingMvp.json); nil = diese Art nicht lesen. Fehlende Datei, fehlende
-- Ebene oder fehlerhafte Einträge ergeben weniger oder keine Plätze und Warnungen.
function NpcPlacement.resolve(
	raw: any,
	layer: number?,
	levelName: string,
	knownVendors: { [string]: boolean }?,
	knownStations: { [string]: boolean }?
): Placement
	local result: Placement = { vendors = {}, stations = {}, warnings = {} }
	if type(raw) ~= "table" then
		table.insert(
			result.warnings,
			"layerNpcs.json fehlt oder ist ungültig: keine Händler und Stationen"
		)
		return result
	end
	local entry: any = nil
	if layer ~= nil then
		local layers = raw.layers
		entry = if type(layers) == "table" then layers[tostring(layer)] else nil
	else
		local dev = raw.dev
		entry = if type(dev) == "table" then dev[levelName] else nil
	end
	if type(entry) ~= "table" then
		return result -- kein Eintrag = keine Händler, keine Stationen (gewollt, z. B. Boss-Arena)
	end
	readList(entry.vendors, "Händler", knownVendors, result.vendors, result.warnings)
	readList(entry.stations, "Station", knownStations, result.stations, result.warnings)
	return result
end

-- Weltposition (x, y, z) der Feldmitte. Levelmitte = Ursprung, Bodenoberkante Y = 0, Reihe nach unten = +Z
-- (wie KitImporter).
function NpcPlacement.worldPosition(
	column: number,
	row: number,
	levelWidth: number,
	levelHeight: number,
	cellSize: number
): (number, number, number)
	local x = (column - (levelWidth + 1) / 2) * cellSize
	local z = (row - (levelHeight + 1) / 2) * cellSize
	return x, 0, z
end

return NpcPlacement

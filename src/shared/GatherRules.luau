--!strict
-- GatherRules: ordnet Sammelstellen (Zeichen „G“) einer Rohstofflinie und einer Stufe zu (T-0036 Teil a).
-- Rein: keine Roblox-Dienste; Tests in tests/GatherRules.spec.luau.
-- Daten: data/world/layerGather.json (Zonen je Ebene, Aufbau wie layerMonsters.json) und
-- data/items/materials.json (gültige Linien und Stufen). Die Stufe einer Sammelstelle ist die Themenstufe
-- der Ebene (PlaceRules.themeOfLevel); die Linie kommt aus der kleinsten Zone, die das Feld enthält.
-- Das Instanzen-Bauen steht in src/server/GatherNodeBuilder.luau.

local PlaceRules = require(script.Parent.PlaceRules)

export type Zone = {
	c0: number, -- Spalten und Reihen 1-basiert wie im LevelParser
	r0: number,
	c1: number,
	r1: number,
	line: string, -- Rohstofflinie aus materials.json (ore, wood, herb, hide, crystal)
}

export type ZoneSet = {
	level: string?, -- Name der Level-Datei (nur Information, bei Ebenen)
	tier: number?, -- nur bei Entwicklungs-Leveln; Ebenen leiten die Stufe aus der Nummer ab
	zones: { Zone },
}

export type Config = {
	layers: { [number]: ZoneSet }, -- Ebene -> Zonen
	dev: { [string]: ZoneSet }, -- Levelname eines Entwicklungs-Levels -> Stufe und Zonen
	minTier: number,
	maxTier: number,
}

export type Cell = { column: number, row: number }

export type Assignment = {
	column: number,
	row: number,
	line: string,
	tier: number,
}

local GatherRules = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0
end

local function readZones(
	raw: any,
	where: string,
	validLines: { [string]: boolean }
): ({ Zone }?, string?)
	if type(raw) ~= "table" then
		return nil, where .. ": zones fehlt"
	end
	local zones: { Zone } = {}
	for index, entry in raw do
		local label = string.format("%s, Zone %d", where, index)
		if type(entry) ~= "table" then
			return nil, label .. ": keine Tabelle"
		end
		for _, key in { "c0", "r0", "c1", "r1" } do
			if not isWholeNumber(entry[key]) or entry[key] < 1 then
				return nil, string.format("%s: %s muss eine ganze Zahl >= 1 sein", label, key)
			end
		end
		if entry.c0 > entry.c1 or entry.r0 > entry.r1 then
			return nil, label .. ": c0/r0 dürfen nicht hinter c1/r1 liegen"
		end
		if type(entry.line) ~= "string" or not validLines[entry.line] then
			return nil, string.format("%s: unbekannte Linie %q", label, tostring(entry.line))
		end
		table.insert(zones, {
			c0 = entry.c0,
			r0 = entry.r0,
			c1 = entry.c1,
			r1 = entry.r1,
			line = entry.line,
		})
	end
	return zones, nil
end

-- Prüft data/world/layerGather.json gegen data/items/materials.json. Fehler: (nil, Meldung).
function GatherRules.load(raw: any, materialsRaw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "layerGather.json: keine Tabelle"
	end
	if type(materialsRaw) ~= "table" or type(materialsRaw.lines) ~= "table" then
		return nil, "materials.json: Feld lines fehlt"
	end
	local tiers = materialsRaw.tiers
	if
		type(tiers) ~= "table"
		or not isWholeNumber(tiers.min)
		or not isWholeNumber(tiers.max)
		or tiers.min > tiers.max
	then
		return nil, "materials.json: tiers.min/max fehlen oder sind ungültig"
	end
	local validLines: { [string]: boolean } = {}
	for id in materialsRaw.lines do
		validLines[id] = true
	end

	local layers: { [number]: ZoneSet } = {}
	if type(raw.layers) ~= "table" then
		return nil, "layerGather.json: Feld layers fehlt"
	end
	for key, entry in raw.layers do
		local layer = tonumber(key)
		local where = string.format("layerGather.json: Ebene %s", tostring(key))
		if layer == nil or not isWholeNumber(layer) or layer < 1 then
			return nil, where .. ": Schlüssel muss eine Ebenennummer >= 1 sein"
		end
		if type(entry) ~= "table" then
			return nil, where .. ": keine Tabelle"
		end
		if entry.level ~= nil and type(entry.level) ~= "string" then
			return nil, where .. ": level muss ein Text sein"
		end
		local zones, err = readZones(entry.zones, where, validLines)
		if zones == nil then
			return nil, err
		end
		layers[layer] = { level = entry.level, tier = nil, zones = zones }
	end

	local dev: { [string]: ZoneSet } = {}
	if raw.dev ~= nil then
		if type(raw.dev) ~= "table" then
			return nil, "layerGather.json: dev ist keine Tabelle"
		end
		for name, entry in raw.dev do
			local where = string.format("layerGather.json: dev %s", tostring(name))
			if type(entry) ~= "table" then
				return nil, where .. ": keine Tabelle"
			end
			if
				not isWholeNumber(entry.tier)
				or entry.tier < tiers.min
				or entry.tier > tiers.max
			then
				return nil,
					string.format(
						"%s: tier muss eine ganze Zahl von %d bis %d sein",
						where,
						tiers.min,
						tiers.max
					)
			end
			local zones, err = readZones(entry.zones, where, validLines)
			if zones == nil then
				return nil, err
			end
			dev[name] = { level = name, tier = entry.tier, zones = zones }
		end
	end

	return {
		layers = layers,
		dev = dev,
		minTier = tiers.min,
		maxTier = tiers.max,
	}, nil
end

-- Stufe der Sammelstellen einer Ebene = Themenstufe. Ungültige Ebene oder Stufe außerhalb der
-- Materialstufen: nil.
function GatherRules.tierForLayer(
	config: Config,
	placeTable: PlaceRules.PlaceTable,
	layer: number
): number?
	local theme = PlaceRules.themeOfLevel(placeTable, layer)
	if theme == nil or theme < config.minTier or theme > config.maxTier then
		return nil
	end
	return theme
end

-- Zonen und Stufe für das gebaute Level: Ebene (layer ~= nil) oder Entwicklungs-Level (layer = nil, nach
-- Levelname). Fehlt der Eintrag, ist die Zonenliste leer (Sammelstellen darin bleiben ohne Linie).
-- Fehler: (nil, nil, Meldung), z. B. eine Ebene außerhalb der Themen.
function GatherRules.zonesFor(
	config: Config,
	placeTable: PlaceRules.PlaceTable,
	layer: number?,
	levelName: string
): ({ Zone }?, number?, string?)
	if layer ~= nil then
		local tier = GatherRules.tierForLayer(config, placeTable, layer)
		if tier == nil then
			return nil, nil, string.format("Ebene %d hat keine gültige Themenstufe", layer)
		end
		local entry = config.layers[layer]
		return if entry ~= nil then entry.zones else {}, tier, nil
	end
	local entry = config.dev[levelName]
	if entry == nil then
		return {}, config.minTier, nil
	end
	return entry.zones, entry.tier :: number, nil
end

local function area(zone: Zone): number
	return (zone.c1 - zone.c0 + 1) * (zone.r1 - zone.r0 + 1)
end

-- Linie der kleinsten Zone, die das Feld enthält (Zonen dürfen sich überlappen; bei gleicher Größe gilt die
-- zuerst genannte). Keine Zone: nil.
function GatherRules.lineFor(zones: { Zone }, column: number, row: number): string?
	local best: Zone? = nil
	for _, zone in zones do
		if
			column >= zone.c0
			and column <= zone.c1
			and row >= zone.r0
			and row <= zone.r1
			and (best == nil or area(zone) < area(best))
		then
			best = zone
		end
	end
	return if best ~= nil then best.line else nil
end

-- Teilt die Sammelstellen-Felder in zugeordnete (mit Linie und Stufe) und Felder ohne Zone.
function GatherRules.assign(
	cells: { Cell },
	zones: { Zone },
	tier: number
): ({ Assignment }, { Cell })
	local assigned: { Assignment } = {}
	local unassigned: { Cell } = {}
	for _, cell in cells do
		local line = GatherRules.lineFor(zones, cell.column, cell.row)
		if line ~= nil then
			table.insert(
				assigned,
				{ column = cell.column, row = cell.row, line = line, tier = tier }
			)
		else
			table.insert(unassigned, cell)
		end
	end
	return assigned, unassigned
end

return GatherRules

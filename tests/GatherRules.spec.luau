--!strict
-- Tests für ReplicatedStorage.Shared.GatherRules (Linie und Stufe der Sammelstellen, T-0036 Teil a).
-- Rein: eigene Beispieldaten; die echten Dateien prüfen nur die beiden letzten Tests.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local GatherRules = require(ReplicatedStorage.Shared.GatherRules)
local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)

local tests: { [string]: () -> () } = {}

local MATERIALS: any = {
	tiers = { min = 1, max = 10 },
	lines = { ore = {}, wood = {}, herb = {}, hide = {}, crystal = {} },
}

local function realData(folderName: string, name: string): any
	local data = ReplicatedStorage:WaitForChild("Data")
	local folder = data:FindFirstChild(folderName)
	assert(folder, "data/" .. folderName .. " fehlt")
	local module = folder:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), "data/" .. folderName .. "/" .. name .. " fehlt")
	return require(module)
end

local function placeTable(): PlaceRules.PlaceTable
	local table_, err = PlaceRules.load(realData("world", "places"))
	assert(table_, "places.json ungültig: " .. tostring(err))
	return table_
end

local function sampleRaw(): any
	return {
		version = 1,
		layers = {
			["1"] = {
				level = "wald01",
				zones = {
					{ c0 = 1, r0 = 1, c1 = 10, r1 = 10, line = "wood" },
					{ c0 = 4, r0 = 4, c1 = 6, r1 = 6, line = "ore" },
				},
			},
			["12"] = { zones = {} },
		},
		dev = {
			testwelt = { tier = 3, zones = { { c0 = 2, r0 = 2, c1 = 3, r1 = 3, line = "herb" } } },
		},
	}
end

local function loadOk(raw: any): GatherRules.Config
	local config, err = GatherRules.load(raw, MATERIALS)
	assert(config, "Konfiguration ungültig: " .. tostring(err))
	return config
end

tests["load: gültige Daten ergeben Ebenen, Entwicklungs-Level und Stufenbereich"] = function()
	local config = loadOk(sampleRaw())
	Expect.equal(#(config.layers[1] :: GatherRules.ZoneSet).zones, 2, "Zonen Ebene 1")
	Expect.equal((config.layers[1] :: GatherRules.ZoneSet).level, "wald01", "Levelname")
	Expect.equal(#(config.layers[12] :: GatherRules.ZoneSet).zones, 0, "Ebene ohne Zonen")
	Expect.equal((config.dev.testwelt :: GatherRules.ZoneSet).tier, 3, "Stufe im dev-Level")
	Expect.equal(config.minTier, 1, "kleinste Stufe")
	Expect.equal(config.maxTier, 10, "größte Stufe")

	local withoutDev = sampleRaw()
	withoutDev.dev = nil
	Expect.truthy(GatherRules.load(withoutDev, MATERIALS), "dev darf fehlen")
end

tests["load: ungültige Daten werden mit Ort gemeldet"] = function()
	local function broken(mutate: (any) -> ()): string
		local raw = sampleRaw()
		mutate(raw)
		local config, err = GatherRules.load(raw, MATERIALS)
		Expect.isNil(config, "Konfiguration")
		return err or ""
	end

	Expect.contains(
		broken(function(raw)
			raw.layers["1"].zones[1].line = "gold"
		end),
		'"gold"',
		"unbekannte Linie"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers["1"].zones[2].c1 = 2
		end),
		"Ebene 1, Zone 2",
		"vertauschte Ecken"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers["1"].zones[1].r0 = 0
		end),
		"r0",
		"Reihe 0"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers["1"].zones[1].c0 = 1.5
		end),
		"c0",
		"keine ganze Zahl"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers["abc"] = { zones = {} }
		end),
		"abc",
		"Ebenenschlüssel"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers["2"] = { level = "x" }
		end),
		"zones",
		"zones fehlt"
	)
	Expect.contains(
		broken(function(raw)
			raw.dev.testwelt.tier = 11
		end),
		"tier",
		"Stufe zu groß"
	)
	Expect.contains(
		broken(function(raw)
			raw.dev.testwelt.tier = nil
		end),
		"tier",
		"Stufe fehlt"
	)
	Expect.contains(
		broken(function(raw)
			raw.layers = nil
		end),
		"layers",
		"layers fehlt"
	)

	local noTable, noTableErr = GatherRules.load("kaputt", MATERIALS)
	Expect.isNil(noTable, "Text statt Tabelle")
	Expect.truthy(noTableErr, "Meldung")
	local noLines, noLinesErr = GatherRules.load(sampleRaw(), { tiers = { min = 1, max = 10 } })
	Expect.isNil(noLines, "materials ohne lines")
	Expect.contains(noLinesErr, "lines", "Meldung materials")
end

tests["lineFor: die kleinste Zone gewinnt, außerhalb gibt es keine Linie"] = function()
	local config = loadOk(sampleRaw())
	local zones = (config.layers[1] :: GatherRules.ZoneSet).zones
	Expect.equal(GatherRules.lineFor(zones, 5, 5), "ore", "in beiden Zonen: die kleine")
	Expect.equal(GatherRules.lineFor(zones, 4, 4), "ore", "Ecke der kleinen Zone")
	Expect.equal(GatherRules.lineFor(zones, 7, 5), "wood", "nur in der großen Zone")
	Expect.equal(GatherRules.lineFor(zones, 10, 10), "wood", "Ecke der großen Zone")
	Expect.isNil(GatherRules.lineFor(zones, 11, 5), "rechts daneben")
	Expect.isNil(GatherRules.lineFor(zones, 5, 11), "darunter")
	Expect.isNil(GatherRules.lineFor({}, 1, 1), "keine Zonen")

	-- gleiche Größe: die zuerst genannte Zone gilt
	local tied: { GatherRules.Zone } = {
		{ c0 = 1, r0 = 1, c1 = 2, r1 = 2, line = "herb" },
		{ c0 = 2, r0 = 2, c1 = 3, r1 = 3, line = "hide" },
	}
	Expect.equal(GatherRules.lineFor(tied, 2, 2), "herb", "Gleichstand")
end

tests["tierForLayer: Themenstufe der Ebene"] = function()
	local config = loadOk(sampleRaw())
	local places = placeTable()
	Expect.equal(GatherRules.tierForLayer(config, places, 1), 1, "Ebene 1")
	Expect.equal(
		GatherRules.tierForLayer(config, places, places.levelsPerTheme),
		1,
		"letzte Ebene Thema 1"
	)
	Expect.equal(GatherRules.tierForLayer(config, places, places.levelsPerTheme + 1), 2, "Thema 2")
	Expect.isNil(GatherRules.tierForLayer(config, places, 0), "Ebene 0")
	Expect.isNil(
		GatherRules.tierForLayer(config, places, places.levelsPerTheme * places.themeCount + 1),
		"hinter dem letzten Thema"
	)

	-- Stufenbereich der Materialien begrenzt die Themenstufe
	local narrow = loadOk(sampleRaw())
	narrow.maxTier = 1
	Expect.equal(GatherRules.tierForLayer(narrow, places, 1), 1, "Stufe 1 bleibt")
	Expect.isNil(
		GatherRules.tierForLayer(narrow, places, places.levelsPerTheme + 1),
		"Stufe 2 zu hoch"
	)
end

tests["zonesFor: Ebenen, fehlende Einträge und Entwicklungs-Level"] = function()
	local config = loadOk(sampleRaw())
	local places = placeTable()

	local zones, tier, err = GatherRules.zonesFor(config, places, 1, "wald01")
	Expect.isNil(err, "Fehler")
	Expect.equal(#(zones :: { GatherRules.Zone }), 2, "Zonen Ebene 1")
	Expect.equal(tier, 1, "Stufe Ebene 1")

	local emptyZones, emptyTier = GatherRules.zonesFor(config, places, 2, "wald02")
	Expect.equal(#(emptyZones :: { GatherRules.Zone }), 0, "Ebene ohne Eintrag: keine Zonen")
	Expect.equal(emptyTier, 1, "Ebene ohne Eintrag: trotzdem Themenstufe")

	local devZones, devTier = GatherRules.zonesFor(config, places, nil, "testwelt")
	Expect.equal(#(devZones :: { GatherRules.Zone }), 1, "Zonen testwelt")
	Expect.equal(devTier, 3, "feste Stufe im Entwicklungs-Level")

	local unknownZones, unknownTier = GatherRules.zonesFor(config, places, nil, "andere")
	Expect.equal(#(unknownZones :: { GatherRules.Zone }), 0, "unbekanntes Entwicklungs-Level")
	Expect.equal(unknownTier, config.minTier, "kleinste Stufe")

	local badZones, badTier, badErr = GatherRules.zonesFor(config, places, 0, "x")
	Expect.isNil(badZones, "Ebene 0: Zonen")
	Expect.isNil(badTier, "Ebene 0: Stufe")
	Expect.contains(badErr, "Ebene 0", "Ebene 0: Meldung")
end

tests["assign: Felder mit Zone bekommen Linie und Stufe, die übrigen werden gemeldet"] = function()
	local config = loadOk(sampleRaw())
	local zones = (config.layers[1] :: GatherRules.ZoneSet).zones
	local cells: { GatherRules.Cell } = {
		{ column = 5, row = 5 },
		{ column = 8, row = 2 },
		{ column = 20, row = 20 },
	}
	local assigned, unassigned = GatherRules.assign(cells, zones, 4)
	Expect.equal(#assigned, 2, "zugeordnet")
	Expect.equal(assigned[1].line, "ore", "erstes: Linie")
	Expect.equal(assigned[1].tier, 4, "erstes: Stufe")
	Expect.equal(assigned[1].column, 5, "erstes: Spalte")
	Expect.equal(assigned[2].line, "wood", "zweites: Linie")
	Expect.equal(assigned[2].row, 2, "zweites: Reihe")
	Expect.equal(#unassigned, 1, "ohne Zone")
	Expect.equal(unassigned[1].column, 20, "ohne Zone: Spalte")

	local none, all = GatherRules.assign({}, zones, 1)
	Expect.equal(#none + #all, 0, "keine Felder")
end

tests["echte Daten: layerGather.json ist gültig und passt zu layers.json"] = function()
	local config, err =
		GatherRules.load(realData("world", "layerGather"), realData("items", "materials"))
	Expect.isNil(err, "Fehler")
	assert(config, "Konfiguration fehlt")
	Expect.truthy(config.layers[1] ~= nil, "Beispielzonen für Ebene 1")
	Expect.truthy(config.dev.testwelt ~= nil, "Zonen für die Testwelt")

	local layers: any = realData("world", "layers")
	local levelOfLayer: { [number]: string } = {}
	for _, entry in layers.layers do
		levelOfLayer[entry.layer] = entry.level
	end
	for layer, set in config.layers do
		Expect.truthy(levelOfLayer[layer] ~= nil, "Ebene " .. layer .. " steht in layers.json")
		if set.level ~= nil then
			Expect.equal(set.level, levelOfLayer[layer], "Levelname Ebene " .. layer)
		end
	end
end

tests["echte Daten: die Testwelt-Sammelstellen liegen alle in einer Zone"] = function()
	local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
	local source = ReplicatedStorage.Data.levels:FindFirstChild("testwelt")
	assert(source and source:IsA("StringValue"), "data/levels/testwelt.txt fehlt")
	local level, parseError = LevelParser.parse(source.Value)
	assert(level, "testwelt ungültig: " .. tostring(parseError))

	local config = assert(
		GatherRules.load(realData("world", "layerGather"), realData("items", "materials")),
		"layerGather.json ungültig"
	)
	local zones, tier = GatherRules.zonesFor(config, placeTable(), nil, "testwelt")
	local assigned, unassigned =
		GatherRules.assign(level.gatherNodes, zones :: { GatherRules.Zone }, tier :: number)
	Expect.equal(#unassigned, 0, "alle Sammelstellen in einer Zone")
	Expect.equal(#assigned, #level.gatherNodes, "alle zugeordnet")
	local lines: { [string]: number } = {}
	for _, entry in assigned do
		lines[entry.line] = (lines[entry.line] or 0) + 1
	end
	Expect.truthy(lines.wood ~= nil and lines.ore ~= nil and lines.herb ~= nil, "mehrere Linien")
end

return tests

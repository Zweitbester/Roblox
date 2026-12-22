--!strict
-- Tests für ServerScriptService.Server.LevelLoader (Ebenenliste, Parsen, Ebenenregeln, T-0024).
-- Nutzt eigene Ordner mit StringValues statt der echten Level; nur der letzte Test liest die echten Daten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local LevelLoader = require(ServerScriptService.Server.LevelLoader)

local tests: { [string]: () -> () } = {}

local FOLDER_NAME = "TestLevels"

local function realWorldData(name: string): any
	local module = ReplicatedStorage.Data.world:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), "data/world/" .. name .. ".json fehlt")
	return require(module)
end

local function makeLevels(texts: { [string]: string }): Folder
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name, text in texts do
		local value = Instance.new("StringValue")
		value.Name = name
		value.Value = text
		value.Parent = folder
	end
	return folder
end

local function layersRaw(buildLayer: number, layers: { any }): any
	return { version = 1, devLevel = "testwelt", buildLayer = buildLayer, layers = layers }
end

local function loadWorld(
	raw: any,
	levels: Instance,
	placeTheme: number?
): (LevelLoader.World?, string?)
	return LevelLoader.loadWorld({
		layersRaw = raw,
		settlementsRaw = realWorldData("settlements"),
		placesRaw = realWorldData("places"),
		levels = levels,
	}, placeTheme or 0)
end

-- Entwicklungs-Level oder einzelne Ebene: das eine geladene Level.
local function runLoader(raw: any, levels: Folder): (LevelLoader.Loaded?, string?)
	local world, err = loadWorld(raw, levels)
	return if world then world.layers[1] else nil, err
end

local function realLevels(): Instance
	local folder = ReplicatedStorage.Data:FindFirstChild("levels")
	assert(folder, "data/levels fehlt")
	return folder
end

-- layers.json mit anderer Bauwahl (die Datei selbst darf der Mensch umstellen).
local function realLayers(buildTheme: number, buildLayer: number): any
	local raw = table.clone(realWorldData("layers"))
	raw.buildTheme = buildTheme
	raw.buildLayer = buildLayer
	return raw
end

tests["ohne buildLayer wird das Entwicklungs-Level geladen, ohne Ebenenregeln"] = function()
	-- Hat weder Ausgänge noch Portal: wäre für jeden Ebenentyp ungültig.
	local levels = makeLevels({ testwelt = "#P.#" })
	local loaded, err = runLoader(layersRaw(0, {}), levels)
	Expect.isNil(err, "Fehler")
	assert(loaded, "Ergebnis fehlt")
	Expect.equal(loaded.levelName, "testwelt", "Name")
	Expect.isNil(loaded.layer, "keine Ebene")
	Expect.isNil(loaded.kind, "kein Typ")
	Expect.equal(loaded.level.width, 4, "gelesen")
	levels:Destroy()
end

tests["mit buildLayer wird die Ebene geladen und gegen ihren Typ geprüft"] = function()
	local levels = makeLevels({ lindenrast = "#PWO>#", testwelt = "#P.#" })
	local loaded, err =
		runLoader(layersRaw(1, { { layer = 1, kind = "capital", level = "lindenrast" } }), levels)
	Expect.isNil(err, "Fehler")
	assert(loaded, "Ergebnis fehlt")
	Expect.equal(loaded.levelName, "lindenrast", "Name")
	Expect.equal(loaded.layer, 1, "Ebene")
	Expect.equal(loaded.kind, "capital", "Typ")
	levels:Destroy()
end

tests["ein Level gegen die Regeln seines Typs: Verstoß bricht mit Meldung ab"] = function()
	local levels = makeLevels({ lindenrast = "#PW>#" })
	local loaded, err =
		runLoader(layersRaw(1, { { layer = 1, kind = "capital", level = "lindenrast" } }), levels)
	Expect.isNil(loaded, "kein Ergebnis")
	Expect.contains(err, "Ebenenregeln", "Meldung")
	Expect.contains(err, "Ebene 1", "Ebene genannt")
	Expect.contains(err, 'Portal "O" fehlt', "Verstoß genannt")
	levels:Destroy()
end

tests["fehlende Level-Datei wird benannt"] = function()
	local levels = makeLevels({})
	local loaded, err = runLoader(layersRaw(0, {}), levels)
	Expect.isNil(loaded, "kein Ergebnis")
	Expect.contains(err, "testwelt.txt", "Dateiname")
	levels:Destroy()
end

tests["ungültiger Level-Text wird mit dem Levelnamen gemeldet"] = function()
	local levels = makeLevels({ testwelt = "#P.x#" })
	local loaded, err = runLoader(layersRaw(0, {}), levels)
	Expect.isNil(loaded, "kein Ergebnis")
	Expect.contains(err, '"testwelt"', "Levelname")
	Expect.contains(err, "Reihe 1, Spalte 4", "Position")
	levels:Destroy()
end

tests["ungültige Ebenenliste wird gemeldet"] = function()
	local levels = makeLevels({ testwelt = "#P.#" })
	local loaded, err = runLoader(layersRaw(7, {}), levels)
	Expect.isNil(loaded, "kein Ergebnis")
	Expect.contains(err, "buildLayer", "Meldung")
	levels:Destroy()
end

tests["die echten Daten (layers.json, Levels) laden"] = function()
	local world, err = loadWorld(realWorldData("layers"), realLevels())
	Expect.isNil(err, "Fehler")
	assert(world, "Ergebnis fehlt")
	for _, loaded in world.layers do
		Expect.truthy(#loaded.level.cells > 0, "Felder gelesen: " .. loaded.levelName)
	end
end

tests["Themen-Modus: alle zehn Ebenen der Wälder, nach Ebene sortiert"] = function()
	local world, err = loadWorld(realLayers(1, 0), realLevels())
	Expect.isNil(err, "Fehler")
	assert(world, "Ergebnis fehlt")
	Expect.equal(world.mode, "theme", "Modus")
	Expect.equal(world.theme, 1, "Thema")
	Expect.equal(#world.layers, 10, "Ebenen")
	for index, loaded in world.layers do
		Expect.equal(loaded.layer, index, "Ebene " .. index)
	end
	Expect.equal(world.layers[1].kind, "capital", "Start ist die Hauptstadt")
	Expect.equal(world.layers[10].kind, "boss", "Ende ist die Boss-Ebene")
end

tests["ein Themen-Place baut sein Thema, auch wenn layers.json etwas anderes wählt"] = function()
	local world, err = loadWorld(realLayers(0, 4), realLevels(), 1)
	Expect.isNil(err, "Fehler")
	assert(world, "Ergebnis fehlt")
	Expect.equal(world.mode, "theme", "Modus")
	Expect.equal(#world.layers, 10, "Ebenen")
end

tests["Testwelt und Einzelebene bleiben wählbar"] = function()
	local dev = loadWorld(realLayers(0, 0), realLevels())
	assert(dev, "Testwelt fehlt")
	Expect.equal(dev.mode, "dev", "Modus Testwelt")
	Expect.equal(#dev.layers, 1, "eine Ebene")
	Expect.isNil(dev.layers[1].layer, "ohne Ebenennummer")

	local single = loadWorld(realLayers(0, 7), realLevels())
	assert(single, "Ebene 7 fehlt")
	Expect.equal(single.mode, "layer", "Modus Einzelebene")
	Expect.equal(#single.layers, 1, "eine Ebene")
	Expect.equal(single.layers[1].layer, 7, "Ebene 7")
end

tests["ein unvollständiges Thema wird abgelehnt und nennt die fehlenden Ebenen"] = function()
	local levels = makeLevels({ lindenrast = "#PWO>#" })
	local world, err = loadWorld(
		layersRaw(0, { { layer = 1, kind = "capital", level = "lindenrast" } }),
		levels,
		1
	)
	Expect.isNil(world, "kein Ergebnis")
	Expect.contains(err, "Thema 1", "Thema genannt")
	Expect.contains(err, "2, 3", "fehlende Ebenen")
	levels:Destroy()
end

return tests

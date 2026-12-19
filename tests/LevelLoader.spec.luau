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

local function runLoader(raw: any, levels: Folder): (LevelLoader.Loaded?, string?)
	return LevelLoader.load({
		layersRaw = raw,
		settlementsRaw = realWorldData("settlements"),
		placesRaw = realWorldData("places"),
		levels = levels,
	})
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
	local levelsFolder = ReplicatedStorage.Data:FindFirstChild("levels")
	assert(levelsFolder, "data/levels fehlt")
	local loaded, err = LevelLoader.load({
		layersRaw = realWorldData("layers"),
		settlementsRaw = realWorldData("settlements"),
		placesRaw = realWorldData("places"),
		levels = levelsFolder,
	})
	Expect.isNil(err, "Fehler")
	assert(loaded, "Ergebnis fehlt")
	Expect.truthy(#loaded.level.cells > 0, "Felder gelesen")
end

return tests

--!strict
-- Tests für ServerScriptService.Server.GatherNodeBuilder (Ordner Workspace.GatherNodes, T-0036 Teil a).
-- Baut nur in nicht eingehängte Ordner (kein Eingriff in die Welt); Zonen sind eigene Beispieldaten.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local GatherNodeBuilder = require(ServerScriptService.Server.GatherNodeBuilder)
local KitImporter = require(ServerScriptService.Server.KitImporter)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local NEAR = 0.001

local function realModule(folderName: string, name: string): any
	local data = ReplicatedStorage:WaitForChild("Data")
	local folder = data:FindFirstChild(folderName)
	assert(folder, "data/" .. folderName .. " fehlt")
	local module = folder:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), "data/" .. folderName .. "/" .. name .. " fehlt")
	return require(module)
end

-- Die echte world.json, damit Maße und Konfiguration wie im Spiel sind.
local function worldConfig(): KitMapping.Config
	local config, err = KitMapping.readConfig(realModule("balance", "world"))
	assert(config, "world.json ungültig: " .. tostring(err))
	return config
end

local function inputs(gatherRaw: any): GatherNodeBuilder.Inputs
	return {
		gatherRaw = gatherRaw,
		materialsRaw = realModule("items", "materials"),
		placesRaw = realModule("world", "places"),
	}
end

-- Eine Zone über die ganze Beispielebene (Spalten 1 bis 5, Reihen 1 bis 3) und eine kleine darin.
local function sampleGather(): any
	return {
		version = 1,
		layers = {
			["2"] = {
				level = "beispiel",
				zones = {
					{ c0 = 1, r0 = 1, c1 = 5, r1 = 3, line = "wood" },
					{ c0 = 4, r0 = 1, c1 = 5, r1 = 1, line = "herb" },
				},
			},
		},
		dev = {
			testwelt = { tier = 2, zones = { { c0 = 1, r0 = 1, c1 = 3, r1 = 1, line = "ore" } } },
		},
	}
end

local LEVEL_TEXT = "#PG.G\n#.G.#\n.....\n"

local function buildLevel(text: string): (LevelParser.Level, Folder)
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	local folder = KitImporter.build(level, worldConfig(), {}, "TestLevel", { merge = true })
	return level, folder
end

tests["Sammelstellen kommen mit Linie und Themenstufe in den Ordner GatherNodes"] = function()
	local level, levelFolder = buildLevel(LEVEL_TEXT)
	local result, err =
		GatherNodeBuilder.build(levelFolder, level, 2, "beispiel", inputs(sampleGather()))
	Expect.isNil(err, "Fehler")
	assert(result, "Ergebnis fehlt")

	Expect.equal(result.folder.Name, "GatherNodes", "Ordnername")
	Expect.equal(result.folder.Name, GatherNodeBuilder.folderName, "Konstante")
	Expect.equal(result.folder.Parent, nil, "nicht eingehängt")
	Expect.equal(result.assigned, 3, "Anzahl zugeordnet")
	Expect.equal(#result.unassigned, 0, "keine ohne Zone")
	Expect.equal(result.tier, 1, "Themenstufe der Ebene 2")
	Expect.equal(#result.folder:GetChildren(), 3, "Kinder")

	local expectedLines: { [string]: string } = {
		GatherNode_3_1 = "wood",
		GatherNode_5_1 = "herb", -- kleinere Zone
		GatherNode_3_2 = "wood",
	}
	for name, line in expectedLines do
		local node = result.folder:FindFirstChild(name)
		assert(node and node:IsA("BasePart"), name .. " fehlt im Ordner")
		Expect.equal(node:GetAttribute("Line"), line, name .. ": Line")
		Expect.equal(node:GetAttribute("Tier"), 1, name .. ": Tier")
		Expect.equal(type(node:GetAttribute("Tier")), "number", name .. ": Tier ist eine Zahl")
		Expect.truthy(CollectionService:HasTag(node, "GatherNode"), name .. ": Tag")
		Expect.equal(node.Anchored, true, name .. ": verankert")
	end
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["die Sammelstellen sind aus dem Level herausgenommen, Boden und Rest bleiben"] = function()
	local level, levelFolder = buildLevel(LEVEL_TEXT)
	Expect.truthy(levelFolder:FindFirstChild("GatherNode_3_1") ~= nil, "vorher im Level")
	local result = assert(
		GatherNodeBuilder.build(levelFolder, level, 2, "beispiel", inputs(sampleGather())),
		"Aufbau fehlgeschlagen"
	)
	for _, name in { "GatherNode_3_1", "GatherNode_5_1", "GatherNode_3_2" } do
		Expect.isNil(levelFolder:FindFirstChild(name), name .. " nicht mehr im Level")
	end
	Expect.truthy(levelFolder:FindFirstChild("Spawn_2_1") ~= nil, "Spielerstart bleibt")
	-- Unter jeder Sammelstelle liegt weiter Boden (Zusammenfassen zählt die Fläche).
	local floorArea = 0
	for _, instance in levelFolder:GetChildren() do
		if instance:IsA("BasePart") and string.sub(instance.Name, 1, 6) == "Floor_" then
			floorArea += instance.Size.X * instance.Size.Z
		end
	end
	local cell = worldConfig().cellSize
	-- 5 x 3 Felder minus Spielerstart (eigener Part); Wand- und Sammelfelder haben Boden
	Expect.near(floorArea / (cell * cell), 15 - 1, NEAR, "Bodenfläche in Feldern")
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["Sammelstellen werden nie zusammengefasst, je Feld ein Part in Platzhalter-Größe"] = function()
	local level, levelFolder = buildLevel("PGGG\nGGGG")
	local config = worldConfig()
	local gather = {
		version = 1,
		layers = { ["1"] = { zones = { { c0 = 1, r0 = 1, c1 = 4, r1 = 2, line = "ore" } } } },
	}
	local result = assert(
		GatherNodeBuilder.build(levelFolder, level, 1, "x", inputs(gather)),
		"Aufbau fehlgeschlagen"
	)
	Expect.equal(result.assigned, 7, "sieben Felder, sieben Sammelstellen")
	Expect.equal(#result.folder:GetChildren(), 7, "sieben Parts")
	local node = result.folder:FindFirstChild("GatherNode_3_1")
	assert(node and node:IsA("BasePart"), "GatherNode_3_1 fehlt")
	local edge = config.cellSize * config.gatherNodeFootprint
	Expect.near(node.Size.X, edge, NEAR, "Breite")
	Expect.near(node.Size.Z, edge, NEAR, "Tiefe")
	Expect.near(node.Size.Y, config.gatherNodeHeight, NEAR, "Höhe")
	Expect.near(node.Position.Y, config.gatherNodeHeight / 2, NEAR, "steht auf dem Boden")
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["ein G ohne Zone wird nicht gebaut und gemeldet"] = function()
	local level, levelFolder = buildLevel(LEVEL_TEXT)
	local gather = {
		version = 1,
		layers = { ["2"] = { zones = { { c0 = 1, r0 = 1, c1 = 3, r1 = 1, line = "wood" } } } },
	}
	local result = assert(
		GatherNodeBuilder.build(levelFolder, level, 2, "beispiel", inputs(gather)),
		"Aufbau fehlgeschlagen"
	)
	Expect.equal(result.assigned, 1, "nur die Sammelstelle in der Zone")
	Expect.equal(#result.unassigned, 2, "zwei ohne Zone")
	Expect.equal(result.unassigned[1].column, 5, "erste ohne Zone: Spalte")
	Expect.equal(result.unassigned[1].row, 1, "erste ohne Zone: Reihe")
	Expect.truthy(result.folder:FindFirstChild("GatherNode_3_1") ~= nil, "mit Zone im Ordner")
	Expect.isNil(levelFolder:FindFirstChild("GatherNode_5_1"), "ohne Zone: aus dem Level entfernt")
	Expect.isNil(
		levelFolder:FindFirstChild("GatherNode_3_2"),
		"ohne Zone: aus dem Level entfernt (2)"
	)
	Expect.isNil(result.folder:FindFirstChild("GatherNode_5_1"), "ohne Zone: nicht im Ordner")
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["Level ohne G und Ebene ohne Eintrag: leerer Ordner"] = function()
	local plainLevel, plainFolder = buildLevel("#P.#")
	local plain = assert(
		GatherNodeBuilder.build(plainFolder, plainLevel, 2, "beispiel", inputs(sampleGather())),
		"Aufbau ohne G fehlgeschlagen"
	)
	Expect.equal(plain.assigned, 0, "keine Sammelstellen")
	Expect.equal(#plain.folder:GetChildren(), 0, "leerer Ordner")
	Expect.equal(plain.folder.Name, "GatherNodes", "Ordner trotzdem da")
	plainFolder:Destroy()
	plain.folder:Destroy()

	local level, levelFolder = buildLevel(LEVEL_TEXT)
	local noEntry = assert(
		GatherNodeBuilder.build(levelFolder, level, 3, "andere", inputs(sampleGather())),
		"Aufbau ohne Eintrag fehlgeschlagen"
	)
	Expect.equal(noEntry.assigned, 0, "Ebene ohne Zonen: nichts zugeordnet")
	Expect.equal(#noEntry.unassigned, 3, "alle drei gemeldet")
	Expect.equal(noEntry.tier, 1, "Themenstufe")
	levelFolder:Destroy()
	noEntry.folder:Destroy()
end

tests["Entwicklungs-Level: feste Stufe und Zonen nach Levelname"] = function()
	local level, levelFolder = buildLevel(LEVEL_TEXT)
	local result = assert(
		GatherNodeBuilder.build(levelFolder, level, nil, "testwelt", inputs(sampleGather())),
		"Aufbau fehlgeschlagen"
	)
	Expect.equal(result.tier, 2, "Stufe aus dem dev-Eintrag")
	Expect.equal(result.assigned, 1, "nur (3, 1) liegt in der Zone")
	local node = result.folder:FindFirstChild("GatherNode_3_1")
	assert(node, "GatherNode_3_1 fehlt")
	Expect.equal(node:GetAttribute("Line"), "ore", "Line")
	Expect.equal(node:GetAttribute("Tier"), 2, "Tier")
	Expect.isNil(
		result.folder:FindFirstChild("GatherNode_3_2"),
		"Reihe 2 liegt außerhalb der Zone"
	)
	Expect.equal(#result.unassigned, 2, "zwei ohne Zone")
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["Kit-Modell als Sammelstelle: Attribute am Model, Tag bleibt"] = function()
	local kit = Instance.new("Folder")
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(4, 4, 4)
	local model = Instance.new("Model")
	model.Name = "GatherNode"
	body.Parent = model
	model.PrimaryPart = body
	model.Parent = kit

	local level, err = LevelParser.parse("PG")
	assert(level, "Level ungültig: " .. tostring(err))
	local levelFolder = KitImporter.build(level, worldConfig(), { kit }, "TestLevel")
	local gather = {
		version = 1,
		layers = { ["1"] = { zones = { { c0 = 1, r0 = 1, c1 = 2, r1 = 1, line = "crystal" } } } },
	}
	local result = assert(
		GatherNodeBuilder.build(levelFolder, level, 1, "x", inputs(gather)),
		"Aufbau fehlgeschlagen"
	)
	local node = result.folder:FindFirstChild("GatherNode_2_1")
	assert(node and node:IsA("Model"), "Kit-Modell fehlt im Ordner")
	Expect.equal(node:GetAttribute("Line"), "crystal", "Line")
	Expect.equal(node:GetAttribute("Tier"), 1, "Tier")
	Expect.truthy(CollectionService:HasTag(node, "GatherNode"), "Tag")
	kit:Destroy()
	levelFolder:Destroy()
	result.folder:Destroy()
end

tests["ungültige Daten ergeben eine Meldung statt eines halben Aufbaus"] = function()
	local level, levelFolder = buildLevel(LEVEL_TEXT)
	local broken = sampleGather()
	broken.layers["2"].zones[1].line = "gold"
	local result, err = GatherNodeBuilder.build(levelFolder, level, 2, "beispiel", inputs(broken))
	Expect.isNil(result, "Ergebnis")
	Expect.contains(err, "gold", "Meldung nennt die Linie")
	Expect.truthy(levelFolder:FindFirstChild("GatherNode_3_1") ~= nil, "Level unverändert")

	local outside, outsideErr =
		GatherNodeBuilder.build(levelFolder, level, 0, "x", inputs(sampleGather()))
	Expect.isNil(outside, "Ebene 0: Ergebnis")
	Expect.contains(outsideErr, "Ebene 0", "Ebene 0: Meldung")
	levelFolder:Destroy()
end

tests["Testwelt aus den echten Daten: sechs Sammelstellen, vier Linien, Stufe 1"] = function()
	local source = ReplicatedStorage.Data.levels:FindFirstChild("testwelt")
	assert(source and source:IsA("StringValue"), "data/levels/testwelt.txt fehlt")
	local level, levelFolder = buildLevel(source.Value)
	local result, err = GatherNodeBuilder.build(
		levelFolder,
		level,
		nil,
		"testwelt",
		inputs(realModule("world", "layerGather"))
	)
	Expect.isNil(err, "Fehler")
	assert(result, "Ergebnis fehlt")
	Expect.equal(result.assigned, 6, "sechs Sammelstellen")
	Expect.equal(#result.unassigned, 0, "keine ohne Zone")
	local lines: { [string]: boolean } = {}
	for _, node in result.folder:GetChildren() do
		Expect.equal(node:GetAttribute("Tier"), 1, node.Name .. ": Tier")
		lines[tostring(node:GetAttribute("Line"))] = true
	end
	for _, line in { "wood", "ore", "herb", "crystal" } do
		Expect.truthy(lines[line], "Linie " .. line .. " in der Testwelt")
	end
	levelFolder:Destroy()
	result.folder:Destroy()
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.KitMapping (Zeichen -> Bauteil, T-0020).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local CONFIG: KitMapping.Config = {
	cellSize = 8,
	floorThickness = 1,
	wallHeight = 12,
	stepHeight = 3,
	waterDepth = 3,
	waterSurfaceDrop = 0.5,
	waterSheetThickness = 0.3,
	markerHeight = 0.4,
	markerFootprint = 0.75,
	waystoneHeight = 6,
	waystoneFootprint = 0.5,
	gatherNodeHeight = 3,
	gatherNodeFootprint = 0.5,
	mergeMaxCells = 16,
	groupModels = {
		Portal = { widthFill = 0.75, maxScale = 2 },
		ThemeGate = { widthFill = 1, maxScale = 4 },
		ExitDown = { widthFill = 1, maxScale = 1.25 },
		ExitUp = { widthFill = 1, maxScale = 1.25, frontAwayFromSpawn = true },
	},
	gateBarrierHeight = 48,
	crownHeight = 48,
	treeColliderHeight = 128,
	hortNestEveryCells = 6,
}

local function cellOf(kind: LevelParser.CellKind, steps: number?): LevelParser.Cell
	return { column = 3, row = 4, kind = kind, steps = steps or 0 }
end

local function configWith(key: string, value: any): any
	local raw: any = table.clone(CONFIG)
	raw[key] = value
	return raw
end

tests["data/balance/world.json ergibt eine gültige Konfiguration"] = function()
	local raw: any = require(ReplicatedStorage.Data.balance.world)
	local config, err = KitMapping.readConfig(raw)
	Expect.isNil(err, "Fehler")
	assert(config, "Konfiguration fehlt")
	Expect.equal(config.cellSize, 8, "cellSize")
	Expect.truthy(config.waterSurfaceDrop < config.waterDepth, "Wasseroberfläche über dem Bett")
end

tests["readConfig lehnt ungültige Werte mit dem Schlüssel in der Meldung ab"] = function()
	local config, err = KitMapping.readConfig("kaputt")
	Expect.isNil(config, "Text statt Tabelle")
	Expect.truthy(err, "Meldung")

	for _, key in
		{
			"cellSize",
			"waterDepth",
			"markerHeight",
			"waystoneHeight",
			"stepHeight",
			"gatherNodeHeight",
			"gatherNodeFootprint",
			"gateBarrierHeight",
			"waterSheetThickness",
			"crownHeight",
			"treeColliderHeight",
		}
	do
		local missing: any = table.clone(CONFIG)
		missing[key] = nil
		local c1, e1 = KitMapping.readConfig(missing)
		Expect.isNil(c1, key .. " fehlt")
		Expect.contains(e1, key, "Meldung zu " .. key)

		local c2, e2 = KitMapping.readConfig(configWith(key, 0))
		Expect.isNil(c2, key .. " = 0")
		Expect.contains(e2, key, "Meldung zu " .. key .. " = 0")
	end

	local nan, nanErr = KitMapping.readConfig(configWith("cellSize", 0 / 0))
	Expect.isNil(nan, "NaN")
	Expect.contains(nanErr, "cellSize", "NaN-Meldung")

	local tooBig, bigErr = KitMapping.readConfig(configWith("markerFootprint", 1.5))
	Expect.isNil(tooBig, "Footprint über 1")
	Expect.contains(bigErr, "markerFootprint", "Footprint-Meldung")

	local deep, deepErr = KitMapping.readConfig(configWith("waterSurfaceDrop", 3))
	Expect.isNil(deep, "Oberfläche nicht über dem Bett")
	Expect.contains(deepErr, "waterSurfaceDrop", "Wasser-Meldung")

	local negative, negativeErr = KitMapping.readConfig(configWith("waterSurfaceDrop", -1))
	Expect.isNil(negative, "negative Absenkung")
	Expect.contains(negativeErr, "waterSurfaceDrop", "Absenkung-Meldung")

	local flush = KitMapping.readConfig(configWith("waterSurfaceDrop", 0))
	Expect.truthy(flush, "Absenkung 0 ist erlaubt")

	local noSpan: any = table.clone(CONFIG)
	noSpan.mergeMaxCells = nil
	local missing, missingErr = KitMapping.readConfig(noSpan)
	Expect.isNil(missing, "mergeMaxCells fehlt")
	Expect.contains(missingErr, "mergeMaxCells", "fehlend: Meldung")
	local fraction, fractionErr = KitMapping.readConfig(configWith("mergeMaxCells", 2.5))
	Expect.isNil(fraction, "mergeMaxCells keine ganze Zahl")
	Expect.contains(fractionErr, "mergeMaxCells", "Bruch: Meldung")
	local zero, zeroErr = KitMapping.readConfig(configWith("mergeMaxCells", 0))
	Expect.isNil(zero, "mergeMaxCells 0")
	Expect.contains(zeroErr, "mergeMaxCells", "Null: Meldung")
end

tests["Boden, Wand und Block"] = function()
	local floor = KitMapping.piecesFor(cellOf("floor"), CONFIG)
	Expect.equal(#floor, 1, "Boden: Anzahl")
	Expect.equal(floor[1].kitName, "Floor", "Boden: Kit-Name")
	Expect.equal(floor[1].partName, "Floor_3_4", "Boden: Instanzname")
	Expect.equal(floor[1].bottom, -4, "Boden: Unterkante wie das Wasserbett")
	Expect.equal(floor[1].height, 4, "Boden: Oberkante bei 0")

	local wall = KitMapping.piecesFor(cellOf("wall"), CONFIG)
	Expect.equal(#wall, 2, "Wand: Anzahl")
	Expect.equal(wall[1].kitName, "Floor", "Wand: zuerst Boden")
	Expect.equal(wall[2].kitName, "Wall", "Wand: Kit-Name")
	Expect.equal(wall[2].partName, "Wall_3_4", "Wand: Instanzname")
	Expect.equal(wall[2].bottom, 0, "Wand: Unterkante")
	Expect.equal(wall[2].height, 12, "Wand: Höhe")

	for steps = 1, 9 do
		local block = KitMapping.piecesFor(cellOf("block", steps), CONFIG)
		Expect.equal(#block, 2, "Block: Anzahl bei " .. steps)
		Expect.equal(block[2].kitName, "Block" .. steps, "Block: Kit-Name bei " .. steps)
		Expect.equal(block[2].partName, "Block_3_4", "Block: Instanzname")
		Expect.equal(block[2].height, steps * 3, "Block: Höhe bei " .. steps)
	end
end

tests["Spielerstart ist die Bodenplatte"] = function()
	local pieces = KitMapping.piecesFor(cellOf("spawn"), CONFIG)
	Expect.equal(#pieces, 1, "Anzahl")
	Expect.equal(pieces[1].kitName, "PlayerSpawn", "Kit-Name")
	Expect.equal(pieces[1].role, "spawn", "Rolle")
	Expect.equal(pieces[1].partName, "Spawn_3_4", "Instanzname")
	Expect.equal(pieces[1].bottom, -1, "Unterkante")
end

tests["Wasser: Bett unter der Oberfläche"] = function()
	local pieces = KitMapping.piecesFor(cellOf("water"), CONFIG)
	Expect.equal(#pieces, 2, "Anzahl")
	Expect.equal(pieces[1].kitName, "WaterBed", "Bett")
	Expect.equal(pieces[1].bottom, -4, "Bett-Unterkante (Tiefe + Dicke)")
	Expect.equal(pieces[2].kitName, "Water", "Wasser")
	Expect.equal(pieces[2].role, "water", "Rolle")
	Expect.near(pieces[2].bottom, -0.8, 1e-6, "Wasser: dünne Fläche")
	Expect.near(pieces[2].bottom + pieces[2].height, -0.5, 1e-6, "Oberfläche unter dem Boden")
end

tests["Becken geschlossen: Der Boden reicht bis zur Unterkante des Wasserbetts"] = function()
	local floor = KitMapping.piecesFor(cellOf("floor"), CONFIG)[1]
	local bed = KitMapping.piecesFor(cellOf("water"), CONFIG)[1]
	Expect.equal(floor.bottom, bed.bottom, "Unterkanten")
	Expect.equal(floor.bottom + floor.height, 0, "Bodenoberkante")
	for _, kind in { "wall", "block", "exitUp", "gatherNode" } do
		local below = KitMapping.piecesFor(cellOf(kind :: LevelParser.CellKind, 1), CONFIG)[1]
		Expect.equal(below.bottom, bed.bottom, kind .. ": Ufer unter dem Aufbau")
	end
end

tests["readConfig: Wasserfläche passt ins Becken, Stämme ragen über Wände"] = function()
	local config, err = KitMapping.readConfig(configWith("waterSheetThickness", 2.6))
	Expect.isNil(config, "Wasserfläche dicker als das Becken")
	Expect.contains(err, "waterSheetThickness", "Meldung Wasser")
	config, err = KitMapping.readConfig(configWith("treeColliderHeight", 12))
	Expect.isNil(config, "Stamm so hoch wie die Wand")
	Expect.contains(err, "treeColliderHeight", "Meldung Stamm")
end

tests["Markierungen: Boden plus Bauteil mit Tag"] = function()
	local expected: { [string]: string } = {
		returnPoint = "ReturnPoint",
		waystone = "Waystone",
		monsterSpawn = "MonsterSpawn",
		hort = "Hort",
		exitDown = "ExitDown",
		exitUp = "ExitUp",
		portal = "Portal",
		themeGate = "ThemeGate",
		bossArena = "BossArena",
		gatherNode = "GatherNode",
	}
	for kind, kitName in expected do
		local pieces = KitMapping.piecesFor(cellOf(kind :: LevelParser.CellKind), CONFIG)
		Expect.equal(#pieces, 2, kind .. ": Anzahl")
		Expect.equal(pieces[1].kitName, "Floor", kind .. ": Boden zuerst")
		Expect.equal(pieces[2].kitName, kitName, kind .. ": Kit-Name")
		Expect.equal(pieces[2].tag, kitName, kind .. ": Tag")
		Expect.equal(pieces[2].role, "marker", kind .. ": Rolle")
		Expect.equal(pieces[2].bottom, 0, kind .. ": steht auf dem Boden")
	end

	local waystone = KitMapping.piecesFor(cellOf("waystone"), CONFIG)[2]
	Expect.equal(waystone.height, 6, "Wegstein: Höhe")
	Expect.equal(waystone.footprint, 0.5, "Wegstein: Grundfläche")
	local returnPoint = KitMapping.piecesFor(cellOf("returnPoint"), CONFIG)[2]
	Expect.equal(returnPoint.height, 0.4, "R: Höhe")
	Expect.equal(returnPoint.footprint, 0.75, "R: Grundfläche")
	local arena = KitMapping.piecesFor(cellOf("bossArena"), CONFIG)[2]
	Expect.equal(arena.footprint, 1, "Arena: ganzes Feld")
	local gate = KitMapping.piecesFor(cellOf("themeGate"), CONFIG)[2]
	Expect.equal(gate.footprint, 0.75, "Themen-Tor: Markierungsgröße")
	local node = KitMapping.piecesFor(cellOf("gatherNode"), CONFIG)[2]
	Expect.equal(node.height, 3, "Sammelstelle: Höhe")
	Expect.equal(node.footprint, 0.5, "Sammelstelle: Grundfläche")
	Expect.equal(node.partName, "GatherNode_3_4", "Sammelstelle: Instanzname")
end

tests["zusammenfassbar sind Böden, Wände, Blöcke, Wasser und die Arena, nichts sonst"] = function()
	local mergeable: { LevelParser.CellKind } = {
		"floor",
		"wall",
		"block",
		"water",
		"bossArena",
	}
	for _, kind in mergeable do
		for _, piece in KitMapping.piecesFor(cellOf(kind, 2), CONFIG) do
			local isArenaMarker = piece.kitName == "BossArena"
			local isFloorOrStructure = piece.role ~= "marker"
			Expect.truthy(isArenaMarker or isFloorOrStructure, kind .. ": Rolle")
			Expect.equal(piece.mergeable, true, kind .. ": " .. piece.kitName .. " zusammenfassbar")
		end
	end

	local single: { LevelParser.CellKind } = {
		"spawn",
		"returnPoint",
		"waystone",
		"monsterSpawn",
		"hort",
		"exitDown",
		"exitUp",
		"portal",
		"themeGate",
		"gatherNode",
	}
	for _, kind in single do
		for _, piece in KitMapping.piecesFor(cellOf(kind), CONFIG) do
			if piece.kitName ~= "Floor" then
				Expect.equal(piece.mergeable, false, kind .. ": " .. piece.kitName .. " einzeln")
			end
		end
	end
end

tests["mergeKey unterscheidet Bauteil, Höhe und Größe"] = function()
	local wall = KitMapping.piecesFor(cellOf("wall"), CONFIG)[2]
	local wallAgain =
		KitMapping.piecesFor({ column = 9, row = 1, kind = "wall", steps = 0 }, CONFIG)[2]
	Expect.equal(
		KitMapping.mergeKey(wall),
		KitMapping.mergeKey(wallAgain),
		"gleiche Wand, anderes Feld"
	)

	local block2 = KitMapping.piecesFor(cellOf("block", 2), CONFIG)[2]
	local block3 = KitMapping.piecesFor(cellOf("block", 3), CONFIG)[2]
	Expect.truthy(KitMapping.mergeKey(block2) ~= KitMapping.mergeKey(block3), "Block2 gegen Block3")
	Expect.truthy(KitMapping.mergeKey(wall) ~= KitMapping.mergeKey(block3), "Wand gegen Block")

	local floor = KitMapping.piecesFor(cellOf("floor"), CONFIG)[1]
	local bed = KitMapping.piecesFor(cellOf("water"), CONFIG)[1]
	Expect.truthy(KitMapping.mergeKey(floor) ~= KitMapping.mergeKey(bed), "Boden gegen Wasserbett")
end

tests["Instanznamen tragen den Namensanfang"] = function()
	for _, kind in { "floor", "wall", "water", "hort", "bossArena", "spawn" } do
		for _, piece in KitMapping.piecesFor(cellOf(kind :: LevelParser.CellKind), CONFIG) do
			Expect.equal(piece.partName, piece.namePrefix .. "_3_4", kind .. ": " .. piece.kitName)
		end
	end
end

tests["jedes Bauteil jeder Feldart steht in der Kit-Liste"] = function()
	local names = KitMapping.kitNames()
	local known: { [string]: boolean } = {}
	for index, name in names do
		Expect.isNil(known[name], "doppelter Name " .. name)
		known[name] = true
		if index > 1 then
			Expect.truthy(names[index - 1] < name, "sortiert bei " .. name)
		end
	end
	Expect.equal(#names, 24, "Anzahl Bauteile")

	local kinds: { LevelParser.CellKind } = {
		"floor",
		"wall",
		"spawn",
		"water",
		"returnPoint",
		"waystone",
		"monsterSpawn",
		"hort",
		"exitDown",
		"exitUp",
		"portal",
		"themeGate",
		"bossArena",
		"gatherNode",
	}
	for _, kind in kinds do
		for _, piece in KitMapping.piecesFor(cellOf(kind), CONFIG) do
			Expect.truthy(
				known[piece.kitName],
				kind .. ": " .. piece.kitName .. " fehlt in kitNames"
			)
		end
	end
	for steps = 1, 9 do
		Expect.truthy(known["Block" .. steps], "Block" .. steps)
	end
end

local function cellsAt(positions: { { number } }): { LevelParser.Cell }
	local cells: { LevelParser.Cell } = {}
	for _, position in positions do
		table.insert(cells, { column = position[1], row = position[2], kind = "portal", steps = 0 })
	end
	return cells
end

local function spawnAt(column: number, row: number): LevelParser.Cell
	return { column = column, row = row, kind = "spawn", steps = 0 }
end

tests["readConfig: groupModels und Höhe der Sperre werden geprüft"] = function()
	local bad: { any } = {
		false,
		{},
		{ Portal = { widthFill = 0.75, maxScale = 2 } },
		{ Portal = { widthFill = 1.5, maxScale = 2 }, ThemeGate = { widthFill = 1, maxScale = 4 } },
		{ Portal = { widthFill = 1, maxScale = 0 }, ThemeGate = { widthFill = 1, maxScale = 4 } },
	}
	for index, value in bad do
		local config, err = KitMapping.readConfig(configWith("groupModels", value))
		Expect.isNil(config, "Fall " .. index)
		Expect.contains(err, "groupModels", "Meldung " .. index)
	end
	local low, lowErr = KitMapping.readConfig(configWith("gateBarrierHeight", 6))
	Expect.isNil(low, "Sperre niedriger als eine Wand")
	Expect.contains(lowErr, "gateBarrierHeight", "Meldung")
end

tests["Portal, Tor und Ausgänge sind Gruppen-Bauteile, nur das Tor sperrt"] = function()
	local portal = KitMapping.piecesFor(cellOf("portal"), CONFIG)[2]
	Expect.equal(portal.grouped, true, "Portal: Gruppe")
	Expect.truthy(not portal.barrier, "Portal: keine Sperre")
	local gate = KitMapping.piecesFor(cellOf("themeGate"), CONFIG)[2]
	Expect.equal(gate.grouped, true, "Tor: Gruppe")
	Expect.equal(gate.barrier, true, "Tor: Sperre")
	for _, kind in { "exitUp", "exitDown" } do
		local piece = KitMapping.piecesFor(cellOf(kind :: LevelParser.CellKind), CONFIG)[2]
		Expect.equal(piece.grouped, true, kind .. ": Gruppe")
		Expect.truthy(not piece.barrier, kind .. ": keine Sperre")
	end
	for _, kind in { "hort", "monsterSpawn", "waystone", "bossArena" } do
		local piece = KitMapping.piecesFor(cellOf(kind :: LevelParser.CellKind), CONFIG)[2]
		Expect.truthy(not piece.grouped and not piece.barrier, kind .. " bleibt je Feld")
		Expect.equal(piece.sparse == true, kind == "hort", kind .. ": ausgedünnt")
	end
end

local function keys(cells: { LevelParser.Cell }): { string }
	local result: { string } = {}
	for _, cell in cells do
		table.insert(result, cell.column .. "," .. cell.row)
	end
	return result
end

tests["spreadCells: ein Feld je angefangene every, ohne Doppelte, unabhängig von der Reihenfolge"] = function()
	local cells: { LevelParser.Cell } = {}
	for row = 1, 6 do
		for column = 1, 6 do
			table.insert(cells, { column = column, row = row, kind = "hort", steps = 0 })
		end
	end
	local chosen = KitMapping.spreadCells(cells, 6)
	Expect.equal(#chosen, 6, "36 Felder, je 6")
	local seen: { [string]: boolean } = {}
	for _, key in keys(chosen) do
		Expect.isNil(seen[key], "doppelt: " .. key)
		seen[key] = true
	end
	-- Gleichmäßig: keine zwei Nester auf benachbarten Feldern.
	for index, cell in chosen do
		for other = index + 1, #chosen do
			local dx = cell.column - chosen[other].column
			local dz = cell.row - chosen[other].row
			Expect.truthy(dx * dx + dz * dz > 2, "Nester nicht nebeneinander")
		end
	end

	local reversed: { LevelParser.Cell } = {}
	for index = #cells, 1, -1 do
		table.insert(reversed, cells[index])
	end
	Expect.deepEqual(keys(KitMapping.spreadCells(reversed, 6)), keys(chosen), "deterministisch")

	Expect.equal(#KitMapping.spreadCells(cells, 7), 6, "aufgerundet")
	Expect.equal(#KitMapping.spreadCells(cells, 1), 36, "every 1: alle")
	Expect.equal(#KitMapping.spreadCells({ cells[1] }, 6), 1, "mindestens eines")
	Expect.equal(#KitMapping.spreadCells({}, 6), 0, "leer")
end

tests["readConfig: hortNestEveryCells und frontAwayFromSpawn werden geprüft"] = function()
	for _, value in { 0, 2.5 } do
		local config, err = KitMapping.readConfig(configWith("hortNestEveryCells", value))
		Expect.isNil(config, "Wert " .. value)
		Expect.contains(err, "hortNestEveryCells", "Meldung")
	end
	local models: any = table.clone(CONFIG.groupModels)
	models.ExitUp = { widthFill = 1, maxScale = 1.25, frontAwayFromSpawn = "ja" }
	local config, err = KitMapping.readConfig(configWith("groupModels", models))
	Expect.isNil(config, "Text statt Wahrheitswert")
	Expect.contains(err, "groupModels", "Meldung")
end

tests["groupLayout: Rechteck, Breite und Vorderseite zum Spielerstart"] = function()
	local wide = cellsAt({ { 3, 2 }, { 4, 2 }, { 5, 2 }, { 6, 2 }, { 3, 3 }, { 6, 3 } })
	local south = KitMapping.groupLayout(wide, spawnAt(1, 20))
	Expect.deepEqual(south, {
		column = 3,
		row = 2,
		width = 4,
		depth = 2,
		frontCells = 4,
		yawDegrees = 180,
	}, "Start im Süden")
	Expect.equal(KitMapping.groupLayout(wide, spawnAt(20, 1)).yawDegrees, 0, "Start im Norden")

	local deep = cellsAt({ { 5, 2 }, { 5, 3 }, { 5, 4 } })
	local east = KitMapping.groupLayout(deep, spawnAt(20, 3))
	Expect.equal(east.frontCells, 3, "Vorderseite entlang der Reihen")
	Expect.equal(east.yawDegrees, -90, "Start im Osten")
	Expect.equal(KitMapping.groupLayout(deep, spawnAt(1, 30)).yawDegrees, 90, "Start im Westen")
end

tests["groupLayout: quadratische Gruppe richtet sich nach der Richtung zum Spielerstart"] = function()
	local square = cellsAt({ { 10, 10 }, { 11, 10 }, { 10, 11 }, { 11, 11 } })
	Expect.equal(KitMapping.groupLayout(square, spawnAt(10, 30)).yawDegrees, 180, "Süden")
	Expect.equal(KitMapping.groupLayout(square, spawnAt(30, 11)).yawDegrees, -90, "Osten")
end

tests["groupScale: füllt die Vorderseite, höchstens maxScale"] = function()
	local model: KitMapping.GroupModel = { widthFill = 0.75, maxScale = 3 }
	Expect.near(KitMapping.groupScale(model, 2, 8, 6), 2, 0.001, "12 von 16 Studs")
	Expect.near(KitMapping.groupScale(model, 8, 8, 6), 3, 0.001, "Deckel")
	Expect.near(KitMapping.groupScale(model, 1, 8, 6), 1, 0.001, "ein Feld")
	Expect.equal(KitMapping.groupScale(model, 2, 8, 0), 1, "Modell ohne Breite")
end

return tests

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
	markerHeight = 0.4,
	markerFootprint = 0.75,
	waystoneHeight = 6,
	waystoneFootprint = 0.5,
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

	for _, key in { "cellSize", "waterDepth", "markerHeight", "waystoneHeight", "stepHeight" } do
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
end

tests["Boden, Wand und Block"] = function()
	local floor = KitMapping.piecesFor(cellOf("floor"), CONFIG)
	Expect.equal(#floor, 1, "Boden: Anzahl")
	Expect.equal(floor[1].kitName, "Floor", "Boden: Kit-Name")
	Expect.equal(floor[1].partName, "Floor_3_4", "Boden: Instanzname")
	Expect.equal(floor[1].bottom, -1, "Boden: Unterkante")
	Expect.equal(floor[1].height, 1, "Boden: Höhe")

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
	Expect.equal(pieces[2].bottom, -3, "Wasser-Unterkante")
	Expect.equal(pieces[2].height, 2.5, "Wasserhöhe bis zur Oberfläche")
end

tests["Markierungen: Boden plus Bauteil mit Tag"] = function()
	local expected: { [string]: string } = {
		returnPoint = "ReturnPoint",
		waystone = "Waystone",
		monsterSpawn = "MonsterSpawn",
		hort = "Hort",
		exitDown = "ExitDown",
		exitUp = "ExitUp",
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
	Expect.equal(#names, 20, "Anzahl Bauteile")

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

return tests

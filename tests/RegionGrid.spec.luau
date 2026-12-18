--!strict
-- Tests für ReplicatedStorage.Shared.RegionGrid (Regionen-Raster, T-0016).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local RegionGrid = require(ReplicatedStorage.Shared.RegionGrid)

local tests: { [string]: () -> () } = {}

local function grid64(): RegionGrid.Grid
	local grid, err = RegionGrid.new({ mapGridSize = 64, cellSize = 8, regionCells = 16 })
	assert(grid, "Raster fehlt: " .. tostring(err))
	return grid
end

tests["Werte aus data/balance/world.json ergeben ein gültiges Raster"] = function()
	local world: any = require(ReplicatedStorage.Data.balance.world)
	local grid, err = RegionGrid.new(world)
	Expect.isNil(err, "Fehler")
	assert(grid, "Raster fehlt")
	Expect.truthy(grid.regionCount >= 1, "mindestens eine Region")
end

tests["64 × 64 mit 16er-Regionen hat 16 Regionen"] = function()
	local grid = grid64()
	Expect.equal(grid.regionsPerSide, 4, "Regionen je Seite")
	Expect.equal(grid.regionCount, 16, "Regionen")
end

tests["ungültige Konfiguration wird abgelehnt"] = function()
	Expect.isNil(
		(RegionGrid.new({ mapGridSize = 62, cellSize = 8, regionCells = 2 })),
		"nicht durch 4 teilbar"
	)
	Expect.isNil(
		(RegionGrid.new({ mapGridSize = 64, cellSize = 8, regionCells = 12 })),
		"Regionen teilen nicht"
	)
	Expect.isNil(
		(RegionGrid.new({ mapGridSize = 64, cellSize = 0, regionCells = 16 })),
		"cellSize 0"
	)
	Expect.isNil(
		(RegionGrid.new({ mapGridSize = 64.5, cellSize = 8, regionCells = 16 })),
		"Kommazahl"
	)
	Expect.isNil((RegionGrid.new(nil)), "keine Tabelle")
end

tests["Weltposition zu Feld: Ecken, Mitte und außerhalb"] = function()
	local grid = grid64() -- 512 × 512 Studs, von -256 bis 256
	local column, row = RegionGrid.worldToCell(grid, -256, -256)
	Expect.equal(column, 1, "linke obere Ecke Spalte")
	Expect.equal(row, 1, "linke obere Ecke Reihe")
	column, row = RegionGrid.worldToCell(grid, 255.9, 255.9)
	Expect.equal(column, 64, "rechte untere Ecke Spalte")
	Expect.equal(row, 64, "rechte untere Ecke Reihe")
	column, row = RegionGrid.worldToCell(grid, 0, 0)
	Expect.equal(column, 33, "Ursprung Spalte")
	Expect.equal(row, 33, "Ursprung Reihe")
	Expect.isNil((RegionGrid.worldToCell(grid, 256, 0)), "rechts außerhalb")
	Expect.isNil((RegionGrid.worldToCell(grid, -256.1, 0)), "links außerhalb")
	Expect.isNil((RegionGrid.worldToCell(grid, 0 / 0, 0)), "NaN")
	Expect.isNil((RegionGrid.worldToCell(grid, math.huge, 0)), "inf")
end

tests["Feldmitte und zurück ergibt dasselbe Feld"] = function()
	local grid = grid64()
	for _, cell in { { 1, 1 }, { 64, 64 }, { 17, 40 }, { 33, 2 } } do
		local x, z = RegionGrid.cellCenter(grid, cell[1], cell[2])
		local column, row = RegionGrid.worldToCell(grid, x, z)
		Expect.equal(column, cell[1], "Spalte " .. cell[1])
		Expect.equal(row, cell[2], "Reihe " .. cell[2])
	end
	local x, z = RegionGrid.cellCenter(grid, 1, 1)
	Expect.equal(x, -252, "Mitte von Feld 1, X")
	Expect.equal(z, -252, "Mitte von Feld 1, Z")
end

tests["Feldnummer und Umkehrung"] = function()
	local grid = grid64()
	Expect.equal(RegionGrid.cellIndex(grid, 1, 1), 1, "erstes Feld")
	Expect.equal(RegionGrid.cellIndex(grid, 64, 1), 64, "Ende der ersten Reihe")
	Expect.equal(RegionGrid.cellIndex(grid, 1, 2), 65, "Anfang der zweiten Reihe")
	Expect.equal(RegionGrid.cellIndex(grid, 64, 64), 4096, "letztes Feld")
	Expect.isNil(RegionGrid.cellIndex(grid, 0, 1), "Spalte 0")
	Expect.isNil(RegionGrid.cellIndex(grid, 1.5, 1), "Kommazahl")
	local column, row = RegionGrid.indexToCell(grid, 65)
	Expect.equal(column, 1, "Umkehrung Spalte")
	Expect.equal(row, 2, "Umkehrung Reihe")
	Expect.isNil((RegionGrid.indexToCell(grid, 4097)), "über dem Ende")
end

tests["Regionen: Zuordnung und Grenzen passen zusammen"] = function()
	local grid = grid64()
	Expect.equal(RegionGrid.regionOfCell(grid, 1, 1), 1, "erste Region")
	Expect.equal(RegionGrid.regionOfCell(grid, 16, 16), 1, "Rand der ersten Region")
	Expect.equal(RegionGrid.regionOfCell(grid, 17, 1), 2, "zweite Region")
	Expect.equal(RegionGrid.regionOfCell(grid, 1, 17), 5, "zweite Regionsreihe")
	Expect.equal(RegionGrid.regionOfCell(grid, 64, 64), 16, "letzte Region")
	Expect.isNil(RegionGrid.regionOfCell(grid, 65, 1), "außerhalb")

	for region = 1, grid.regionCount do
		local column0, row0, column1, row1 = RegionGrid.regionBounds(grid, region)
		assert(column0 and row0 and column1 and row1, "Grenzen fehlen für Region " .. region)
		Expect.equal(
			RegionGrid.regionOfCell(grid, column0, row0),
			region,
			"obere linke Ecke " .. region
		)
		Expect.equal(
			RegionGrid.regionOfCell(grid, column1, row1),
			region,
			"untere rechte Ecke " .. region
		)
	end
	Expect.isNil((RegionGrid.regionBounds(grid, 17)), "Region 17 gibt es nicht")
end

return tests

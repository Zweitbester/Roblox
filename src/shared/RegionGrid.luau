--!strict
-- RegionGrid: Kartenraster je Ebene und seine Regionen; Umrechnung Weltposition <-> Feld <-> Region.
-- Rein: keine Roblox-Dienste; Tests in tests/RegionGrid.spec.luau.
-- Werte aus data/balance/world.json (mapGridSize, regionCells, cellSize).
-- Koordinaten wie im LevelBuilder: Mitte des Rasters = Weltursprung (X/Z), Spalte nach rechts = +X,
-- Reihe nach unten = +Z. Spalten, Reihen und Regionen sind 1-basiert; Regionen zählen zeilenweise
-- von links oben. Einzelheiten: design/tech/architecture.md, Abschnitt „Regionen-Raster“.

export type Grid = {
	size: number, -- Felder je Seite (quadratisch)
	cellSize: number, -- Studs je Feld
	regionCells: number, -- Felder je Regionsseite
	regionsPerSide: number,
	regionCount: number,
}

-- Die Rasterseite muss durch 4 teilbar sein (Kartenformate, feasibility.md 2.7).
local SIDE_DIVISOR = 4

local RegionGrid = {}

local function isPositiveInteger(value: any): boolean
	return type(value) == "number" and value >= 1 and value % 1 == 0
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Erzeugt das Raster aus den Balancing-Werten. Fehler: (nil, Meldung).
function RegionGrid.new(config: any): (Grid?, string?)
	if type(config) ~= "table" then
		return nil, "Konfiguration ist keine Tabelle"
	end
	local size, cellSize, regionCells = config.mapGridSize, config.cellSize, config.regionCells
	if not isPositiveInteger(size) or size % SIDE_DIVISOR ~= 0 then
		return nil,
			string.format(
				"mapGridSize muss eine ganze Zahl > 0 und durch %d teilbar sein",
				SIDE_DIVISOR
			)
	end
	if not isFiniteNumber(cellSize) or cellSize <= 0 then
		return nil, "cellSize muss eine Zahl > 0 sein"
	end
	if not isPositiveInteger(regionCells) or size % regionCells ~= 0 then
		return nil, "regionCells muss eine ganze Zahl > 0 sein und mapGridSize ohne Rest teilen"
	end
	local regionsPerSide = size // regionCells
	return {
		size = size,
		cellSize = cellSize,
		regionCells = regionCells,
		regionsPerSide = regionsPerSide,
		regionCount = regionsPerSide * regionsPerSide,
	},
		nil
end

-- True, wenn (column, row) ganze Zahlen im Raster sind.
function RegionGrid.isCell(grid: Grid, column: number, row: number): boolean
	return isPositiveInteger(column)
		and isPositiveInteger(row)
		and column <= grid.size
		and row <= grid.size
end

-- Feld unter der Weltposition (x, z). Außerhalb oder nicht endlich: nil.
function RegionGrid.worldToCell(grid: Grid, x: number, z: number): (number?, number?)
	if not isFiniteNumber(x) or not isFiniteNumber(z) then
		return nil, nil
	end
	local half = grid.size * grid.cellSize / 2
	local column = math.floor((x + half) / grid.cellSize) + 1
	local row = math.floor((z + half) / grid.cellSize) + 1
	if not RegionGrid.isCell(grid, column, row) then
		return nil, nil
	end
	return column, row
end

-- Weltposition (x, z) der Feldmitte.
function RegionGrid.cellCenter(grid: Grid, column: number, row: number): (number, number)
	local half = grid.size * grid.cellSize / 2
	return (column - 0.5) * grid.cellSize - half, (row - 0.5) * grid.cellSize - half
end

-- Laufende Nummer des Feldes (zeilenweise, 1 bis size²), z. B. für Bitfelder. Ungültig: nil.
function RegionGrid.cellIndex(grid: Grid, column: number, row: number): number?
	if not RegionGrid.isCell(grid, column, row) then
		return nil
	end
	return (row - 1) * grid.size + column
end

-- Umkehrung von cellIndex. Ungültig: nil.
function RegionGrid.indexToCell(grid: Grid, index: number): (number?, number?)
	if not isPositiveInteger(index) or index > grid.size * grid.size then
		return nil, nil
	end
	return (index - 1) % grid.size + 1, (index - 1) // grid.size + 1
end

-- Region, zu der das Feld gehört. Ungültig: nil.
function RegionGrid.regionOfCell(grid: Grid, column: number, row: number): number?
	if not RegionGrid.isCell(grid, column, row) then
		return nil
	end
	local regionColumn = (column - 1) // grid.regionCells
	local regionRow = (row - 1) // grid.regionCells
	return regionRow * grid.regionsPerSide + regionColumn + 1
end

-- Feldbereich einer Region: (Spalte0, Reihe0, Spalte1, Reihe1), jeweils einschließlich. Ungültig: nil.
function RegionGrid.regionBounds(grid: Grid, region: number): (number?, number?, number?, number?)
	if not isPositiveInteger(region) or region > grid.regionCount then
		return nil, nil, nil, nil
	end
	local regionColumn = (region - 1) % grid.regionsPerSide
	local regionRow = (region - 1) // grid.regionsPerSide
	local column0 = regionColumn * grid.regionCells + 1
	local row0 = regionRow * grid.regionCells + 1
	return column0, row0, column0 + grid.regionCells - 1, row0 + grid.regionCells - 1
end

return RegionGrid

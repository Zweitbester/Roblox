--!strict
-- CrownRules: Sperrkörper über den Wandkronen (T-0060, D-0037). Von einem Block mit zwei Stufen (6 Studs) reicht
-- ein Sprung auf eine Wand (12 Studs); ab der Oberkante jeder Wand steht deshalb ein Quader nach oben.
-- Er beginnt erst auf der Wandkrone, liegt also nie über begehbarem Boden oder Blöcken.
-- Baumfelder ohne Wand (isOpen) bekommen keinen: Dort sperrt der Stamm bis weit über Sprunghöhe.
-- Rein; gebaut von src/server/EdgeWalls.luau. Tests: tests/CrownRules.spec.luau.

local CellMerge = require(script.Parent.CellMerge)
local LevelParser = require(script.Parent.LevelParser)

export type Box = {
	column: number, -- linke obere Ecke
	row: number,
	width: number, -- Felder
	depth: number,
	center: Vector3, -- Studs relativ zur Levelmitte
	size: Vector3,
}

export type Config = {
	cellSize: number,
	wallHeight: number,
	crownHeight: number,
	mergeMaxCells: number,
}

local MERGE_KEY = "crown"

local CrownRules = {}

function CrownRules.boxes(
	level: LevelParser.Level,
	config: Config,
	isOpen: ((cell: LevelParser.Cell) -> boolean)?
): { Box }
	local items: { CellMerge.Item } = {}
	for _, cell in level.cells do
		if cell.kind == "wall" and not (isOpen ~= nil and isOpen(cell)) then
			table.insert(items, { column = cell.column, row = cell.row, key = MERGE_KEY })
		end
	end
	local boxes: { Box } = {}
	for _, rect in CellMerge.merge(items, config.mergeMaxCells) do
		table.insert(boxes, {
			column = rect.column,
			row = rect.row,
			width = rect.width,
			depth = rect.depth,
			center = Vector3.new(
				(rect.column + (rect.width - 1) / 2 - (level.width + 1) / 2) * config.cellSize,
				config.wallHeight + config.crownHeight / 2,
				(rect.row + (rect.depth - 1) / 2 - (level.height + 1) / 2) * config.cellSize
			),
			size = Vector3.new(
				rect.width * config.cellSize,
				config.crownHeight,
				rect.depth * config.cellSize
			),
		})
	end
	return boxes
end

return CrownRules

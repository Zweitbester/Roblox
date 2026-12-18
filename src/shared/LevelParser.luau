--!strict
-- LevelParser: wandelt ASCII-Level-Text in eine Liste von Feldern um.
-- Rein: keine Roblox-Dienste; Tests in tests/LevelParser.spec.luau (Studio-TestRunner).
-- Format und Legende: design/tech/architecture.md, Abschnitt „Level-Format“.

export type CellKind = "floor" | "wall" | "spawn" | "block"

export type Cell = {
	column: number, -- 1-basiert, von links
	row: number, -- 1-basiert, von oben
	kind: CellKind,
	steps: number, -- Stufen eines Blocks (1 bis 3), sonst 0
}

export type Level = {
	cells: { Cell }, -- alle Felder außer Leerzeichen, Reihe für Reihe
	width: number, -- größte Spalte mit einem Feld
	height: number, -- größte Reihe mit einem Feld
	spawn: Cell, -- das einzige Feld mit „P“
}

type LegendEntry = {
	kind: CellKind,
	steps: number,
}

local EMPTY_CHAR = " "
local UTF8_BOM = "\u{FEFF}"
local ALLOWED_CHARS = 'Leerzeichen, ".", "#", "P", "1", "2", "3"'

local LEGEND: { [string]: LegendEntry } = {
	["."] = { kind = "floor", steps = 0 },
	["#"] = { kind = "wall", steps = 0 },
	["P"] = { kind = "spawn", steps = 0 },
	["1"] = { kind = "block", steps = 1 },
	["2"] = { kind = "block", steps = 2 },
	["3"] = { kind = "block", steps = 3 },
}

local LevelParser = {}

local function describeCells(cells: { Cell }): string
	local parts: { string } = {}
	for _, cell in cells do
		table.insert(parts, string.format("Reihe %d, Spalte %d", cell.row, cell.column))
	end
	return table.concat(parts, "; ")
end

-- Liest einen Level-Text. Gibt bei Erfolg (level, nil) zurück, sonst (nil, Fehlermeldung).
-- Zeilenenden LF oder CRLF; eine führende UTF-8-BOM wird ignoriert.
function LevelParser.parse(text: string): (Level?, string?)
	local normalized = string.gsub(text, "\r", "")
	if string.sub(normalized, 1, #UTF8_BOM) == UTF8_BOM then
		normalized = string.sub(normalized, #UTF8_BOM + 1)
	end

	local cells: { Cell } = {}
	local spawns: { Cell } = {}
	local width = 0
	local height = 0

	for row, line in string.split(normalized, "\n") do
		local column = 0
		for char in string.gmatch(line, utf8.charpattern) do
			column += 1
			if char ~= EMPTY_CHAR then
				local entry = LEGEND[char]
				if entry == nil then
					local message = string.format(
						"Unbekanntes Zeichen %q in Reihe %d, Spalte %d. Erlaubt: %s.",
						char,
						row,
						column,
						ALLOWED_CHARS
					)
					return nil, message
				end

				local cell: Cell = {
					column = column,
					row = row,
					kind = entry.kind,
					steps = entry.steps,
				}
				table.insert(cells, cell)
				if entry.kind == "spawn" then
					table.insert(spawns, cell)
				end
				width = math.max(width, column)
				height = math.max(height, row)
			end
		end
	end

	if #spawns == 0 then
		return nil, 'Kein Spielerstart "P" gefunden. Genau ein "P" ist nötig.'
	end
	if #spawns > 1 then
		local message = string.format(
			'%d Spielerstarts "P" gefunden (%s). Genau ein "P" ist nötig.',
			#spawns,
			describeCells(spawns)
		)
		return nil, message
	end

	local level: Level = {
		cells = cells,
		width = width,
		height = height,
		spawn = spawns[1],
	}
	return level, nil
end

return LevelParser

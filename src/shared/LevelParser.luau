--!strict
-- LevelParser: wandelt ASCII-Level-Text in eine Liste von Feldern um und prüft die Ebenenregeln.
-- Rein: keine Roblox-Dienste; Tests in tests/LevelParser.spec.luau (Studio-TestRunner).
-- Format und Legende: design/levels/legend.md und design/tech/architecture.md, Abschnitt „Level-Format“.

export type CellKind =
	"floor"
	| "wall"
	| "spawn"
	| "block"
	| "water"
	| "returnPoint"
	| "waystone"
	| "monsterSpawn"
	| "hort"
	| "exitDown"
	| "exitUp"
	| "portal"
	| "themeGate"
	| "bossArena"
	| "gatherNode"

export type Cell = {
	column: number, -- 1-basiert, von links
	row: number, -- 1-basiert, von oben
	kind: CellKind,
	steps: number, -- Stufen eines Blocks (1 bis 9), sonst 0
}

export type Level = {
	cells: { Cell }, -- alle Felder außer Leerzeichen, Reihe für Reihe
	width: number, -- größte Spalte mit einem Feld
	height: number, -- größte Reihe mit einem Feld
	spawn: Cell, -- das einzige Feld mit „P“
	returnPoint: Cell?, -- das Feld mit „R“ (höchstens eines)
	waystone: Cell?, -- das Feld mit „W“ (höchstens eines)
	monsterSpawns: { Cell }, -- alle Felder mit „M“
	hortCells: { Cell }, -- alle Felder mit „H“ (ein zusammenhängender Bereich)
	exitsDown: { Cell }, -- alle Felder mit „<“ (Ausgang zur Ebene n-1, eine Gruppe)
	exitsUp: { Cell }, -- alle Felder mit „>“ (Ausgang zur Ebene n+1, eine Gruppe)
	portals: { Cell }, -- alle Felder mit „O“ (Portal der Hauptstadt, eine Gruppe)
	themeGates: { Cell }, -- alle Felder mit „T“ (Themen-Tor hinter der Boss-Arena, eine Gruppe)
	bossArenaCells: { Cell }, -- alle Felder mit „B“ (Boss-Arena, ein zusammenhängender Bereich)
	gatherNodes: { Cell }, -- alle Felder mit „G“ (Sammelstellen, beliebig viele, je Feld eine)
}

-- Ebenentypen für checkRules (design/levels/legend.md, Abschnitt „Regeln je Ebenentyp“).
export type LayerKind = "normal" | "waystone" | "village" | "capital" | "boss"

type Need = "required" | "forbidden" | "optional"

type Feature =
	"returnPoint"
	| "waystone"
	| "exitDown"
	| "exitUp"
	| "hort"
	| "portal"
	| "themeGate"
	| "bossArena"

type LayerRules = { [Feature]: Need }

type LegendEntry = {
	kind: CellKind,
	steps: number,
}

local EMPTY_CHAR = " "
local UTF8_BOM = "\u{FEFF}"
local MAX_BLOCK_STEPS = 9
local ALLOWED_CHARS =
	'Leerzeichen, ".", "#", "P", "R", "M", "H", "W", "G", "~", "<", ">", "O", "T", "B", "1" bis "9"'

-- Nachbarschaft für „zusammenhängend“: nur über Kanten, nicht diagonal.
local NEIGHBOURS = {
	{ dx = 1, dy = 0 },
	{ dx = -1, dy = 0 },
	{ dx = 0, dy = 1 },
	{ dx = 0, dy = -1 },
}
-- Schlüssel eines Feldes = Reihe * Faktor + Spalte; der Faktor liegt über jeder möglichen Spalte.
local CELL_KEY_STRIDE = 1000000

local LEGEND: { [string]: LegendEntry } = {
	["."] = { kind = "floor", steps = 0 },
	["#"] = { kind = "wall", steps = 0 },
	["P"] = { kind = "spawn", steps = 0 },
	["R"] = { kind = "returnPoint", steps = 0 },
	["M"] = { kind = "monsterSpawn", steps = 0 },
	["H"] = { kind = "hort", steps = 0 },
	["W"] = { kind = "waystone", steps = 0 },
	["~"] = { kind = "water", steps = 0 },
	["<"] = { kind = "exitDown", steps = 0 },
	[">"] = { kind = "exitUp", steps = 0 },
	["O"] = { kind = "portal", steps = 0 },
	["T"] = { kind = "themeGate", steps = 0 },
	["B"] = { kind = "bossArena", steps = 0 },
	["G"] = { kind = "gatherNode", steps = 0 },
}
for steps = 1, MAX_BLOCK_STEPS do
	LEGEND[tostring(steps)] = { kind = "block", steps = steps }
end

local FEATURE_ORDER: { Feature } = {
	"returnPoint",
	"waystone",
	"exitDown",
	"exitUp",
	"hort",
	"portal",
	"themeGate",
	"bossArena",
}

local FEATURE_LABELS: { [Feature]: string } = {
	returnPoint = 'Rückkehrpunkt "R"',
	waystone = 'Wegstein "W"',
	exitDown = 'Ausgang zur niedrigeren Ebene "<"',
	exitUp = 'Ausgang zur höheren Ebene ">"',
	hort = 'Hort-Bereich "H"',
	portal = 'Portal "O"',
	themeGate = 'Themen-Tor "T"',
	bossArena = 'Boss-Arena "B"',
}

-- Regeln je Ebenentyp (Quelle: design/levels/legend.md und design/world/world-plan.md).
local LAYER_RULES: { [string]: LayerRules } = {
	normal = {
		returnPoint = "forbidden",
		waystone = "forbidden",
		exitDown = "required",
		exitUp = "required",
		hort = "optional",
		portal = "forbidden",
		themeGate = "forbidden",
		bossArena = "forbidden",
	},
	-- Ebenen 5, 15 ... 95
	waystone = {
		returnPoint = "forbidden",
		waystone = "required",
		exitDown = "required",
		exitUp = "required",
		hort = "optional",
		portal = "forbidden",
		themeGate = "forbidden",
		bossArena = "forbidden",
	},
	-- Dorf-Ebene; der Hort-Bereich ist die Zone, die das Dorf bei Eroberung belegt.
	village = {
		returnPoint = "required",
		waystone = "forbidden",
		exitDown = "required",
		exitUp = "required",
		hort = "optional",
		portal = "forbidden",
		themeGate = "forbidden",
		bossArena = "forbidden",
	},
	-- Hauptstadt x1: Zugang von unten über das Themen-Tor bzw. Portal, daher "<" optional; das Portal
	-- steht nur hier.
	capital = {
		returnPoint = "forbidden",
		waystone = "required",
		exitDown = "optional",
		exitUp = "required",
		hort = "forbidden",
		portal = "required",
		themeGate = "forbidden",
		bossArena = "forbidden",
	},
	-- Boss-Ebene x0: kein Ausgang nach oben (das Themen-Tor "T" liegt hinter der Arena "B").
	boss = {
		returnPoint = "required",
		waystone = "forbidden",
		exitDown = "required",
		exitUp = "forbidden",
		hort = "forbidden",
		portal = "forbidden",
		themeGate = "required",
		bossArena = "required",
	},
}

local LAYER_KIND_NAMES = "normal, waystone, village, capital, boss"

local LevelParser = {}

local function describeCells(cells: { Cell }): string
	local parts: { string } = {}
	for _, cell in cells do
		table.insert(parts, string.format("Reihe %d, Spalte %d", cell.row, cell.column))
	end
	return table.concat(parts, "; ")
end

local function cellKey(column: number, row: number): number
	return row * CELL_KEY_STRIDE + column
end

-- Zerlegt die Felder in über Kanten zusammenhängende Gruppen. Je Gruppe steht das Feld zuerst, das
-- in cells zuerst kommt (bei Lesereihenfolge also das erste in Lesereihenfolge).
local function connectedGroups(cells: { Cell }): { { Cell } }
	local lookup: { [number]: Cell } = {}
	for _, cell in cells do
		lookup[cellKey(cell.column, cell.row)] = cell
	end

	local seen: { [number]: boolean } = {}
	local groups: { { Cell } } = {}
	for _, cell in cells do
		local key = cellKey(cell.column, cell.row)
		if not seen[key] then
			seen[key] = true
			local group: { Cell } = { cell }
			table.insert(groups, group)
			local stack: { Cell } = { cell }
			while #stack > 0 do
				local current = table.remove(stack) :: Cell
				for _, offset in NEIGHBOURS do
					local neighbourKey =
						cellKey(current.column + offset.dx, current.row + offset.dy)
					local neighbour = lookup[neighbourKey]
					if neighbour ~= nil and not seen[neighbourKey] then
						seen[neighbourKey] = true
						table.insert(stack, neighbour)
						table.insert(group, neighbour)
					end
				end
			end
		end
	end
	return groups
end

-- Je Gruppe das erste Feld.
local function groupStarts(cells: { Cell }): { Cell }
	local starts: { Cell } = {}
	for _, group in connectedGroups(cells) do
		table.insert(starts, group[1])
	end
	return starts
end

-- Meldung, wenn die Felder mehr als eine zusammenhängende Gruppe bilden, sonst nil.
local function splitGroupsMessage(cells: { Cell }, label: string, hint: string): string?
	local starts = groupStarts(cells)
	if #starts <= 1 then
		return nil
	end
	return string.format(
		"%s bildet %d getrennte Gruppen (jeweils beginnend bei %s). %s",
		label,
		#starts,
		describeCells(starts),
		hint
	)
end

-- Meldung, wenn ein Einzelzeichen öfter als einmal vorkommt, sonst nil.
local function duplicateMessage(cells: { Cell }, char: string, meaning: string): string?
	if #cells <= 1 then
		return nil
	end
	return string.format(
		'%d Mal %s "%s" gefunden (%s). Höchstens ein "%s" je Level.',
		#cells,
		meaning,
		char,
		describeCells(cells),
		char
	)
end

-- Über Kanten zusammenhängende Gruppen der Felder (der KitImporter setzt je Gruppe ein Bauteil).
function LevelParser.groups(cells: { Cell }): { { Cell } }
	return connectedGroups(cells)
end

-- Ist name ein bekannter Ebenentyp (normal, waystone, village, capital, boss)?
function LevelParser.isLayerKind(name: any): boolean
	return type(name) == "string" and LAYER_RULES[name] ~= nil
end

-- Liest einen Level-Text. Gibt bei Erfolg (level, nil) zurück, sonst (nil, Fehlermeldung).
-- Zeilenenden LF oder CRLF; eine führende UTF-8-BOM wird ignoriert.
function LevelParser.parse(text: string): (Level?, string?)
	local normalized = string.gsub(text, "\r", "")
	if string.sub(normalized, 1, #UTF8_BOM) == UTF8_BOM then
		normalized = string.sub(normalized, #UTF8_BOM + 1)
	end

	local cells: { Cell } = {}
	local byKind: { [CellKind]: { Cell } } = {
		spawn = {},
		returnPoint = {},
		waystone = {},
		monsterSpawn = {},
		hort = {},
		exitDown = {},
		exitUp = {},
		portal = {},
		themeGate = {},
		bossArena = {},
		gatherNode = {},
	}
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
				local list = byKind[entry.kind]
				if list ~= nil then
					table.insert(list, cell)
				end
				width = math.max(width, column)
				height = math.max(height, row)
			end
		end
	end

	local spawns = byKind.spawn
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

	local duplicate = duplicateMessage(byKind.returnPoint, "R", "Rückkehrpunkte")
		or duplicateMessage(byKind.waystone, "W", "Wegsteine")
	if duplicate ~= nil then
		return nil, duplicate
	end

	local split = splitGroupsMessage(
		byKind.hort,
		'Hort-Bereich "H"',
		"Ein Hort ist ein zusammenhängender Bereich (Felder berühren sich an den Kanten)."
	) or splitGroupsMessage(
		byKind.exitDown,
		'Ausgang "<"',
		"Ein Ausgang ist eine zusammenhängende Gruppe von Feldern (Tor, Treppe)."
	) or splitGroupsMessage(
		byKind.exitUp,
		'Ausgang ">"',
		"Ein Ausgang ist eine zusammenhängende Gruppe von Feldern (Tor, Treppe)."
	) or splitGroupsMessage(
		byKind.portal,
		'Portal "O"',
		"Ein Portal ist eine zusammenhängende Gruppe von Feldern."
	) or splitGroupsMessage(
		byKind.themeGate,
		'Themen-Tor "T"',
		"Ein Themen-Tor ist eine zusammenhängende Gruppe von Feldern."
	) or splitGroupsMessage(
		byKind.bossArena,
		'Boss-Arena "B"',
		"Eine Boss-Arena ist ein einziger zusammenhängender Bereich."
	)
	if split ~= nil then
		return nil, split
	end

	local level: Level = {
		cells = cells,
		width = width,
		height = height,
		spawn = spawns[1],
		returnPoint = byKind.returnPoint[1],
		waystone = byKind.waystone[1],
		monsterSpawns = byKind.monsterSpawn,
		hortCells = byKind.hort,
		exitsDown = byKind.exitDown,
		exitsUp = byKind.exitUp,
		portals = byKind.portal,
		themeGates = byKind.themeGate,
		bossArenaCells = byKind.bossArena,
		gatherNodes = byKind.gatherNode,
	}
	return level, nil
end

-- Prüft ein gelesenes Level gegen die Regeln seines Ebenentyps (normal, waystone, village, capital,
-- boss). Gibt (true, nil) oder (false, Meldung mit allen Verstößen) zurück.
function LevelParser.checkRules(level: Level, layerKind: string): (boolean, string?)
	local rules = LAYER_RULES[layerKind]
	if rules == nil then
		local message = string.format(
			"Unbekannter Ebenentyp %q. Erlaubt: %s.",
			tostring(layerKind),
			LAYER_KIND_NAMES
		)
		return false, message
	end

	local present: { [Feature]: boolean } = {
		returnPoint = level.returnPoint ~= nil,
		waystone = level.waystone ~= nil,
		exitDown = #level.exitsDown > 0,
		exitUp = #level.exitsUp > 0,
		hort = #level.hortCells > 0,
		portal = #level.portals > 0,
		themeGate = #level.themeGates > 0,
		bossArena = #level.bossArenaCells > 0,
	}

	local problems: { string } = {}
	for _, feature in FEATURE_ORDER do
		local need = rules[feature]
		if need == "required" and not present[feature] then
			table.insert(problems, string.format("%s fehlt.", FEATURE_LABELS[feature]))
		elseif need == "forbidden" and present[feature] then
			table.insert(
				problems,
				string.format("%s ist hier nicht erlaubt.", FEATURE_LABELS[feature])
			)
		end
	end

	if #problems > 0 then
		local message = string.format('Ebenentyp "%s": %s', layerKind, table.concat(problems, " "))
		return false, message
	end
	return true, nil
end

return LevelParser

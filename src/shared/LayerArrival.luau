--!strict
-- LayerArrival: auf welchem Feld eine Figur ankommt, wenn der Server sie in eine Ebene versetzt (T-0053).
-- Ziele: "start" (P), "returnPoint" (R, ohne R der Start), "exitDown" (neben `<`), "exitUp" (neben `>`).
-- Bei Ausgängen liegt die Ankunft nicht auf dem Ausgang selbst, sondern mindestens minCells Schritte davon
-- entfernt auf begehbarem Weg (sonst löste ein Auslöser am Ausgang sofort den Rückweg aus).
-- Rein (keine Roblox-Dienste); Tests: tests/LayerArrival.spec.luau.

local LevelParser = require(script.Parent.LevelParser)

export type Destination = "start" | "returnPoint" | "exitDown" | "exitUp"

export type Arrival = {
	column: number,
	row: number,
	lookColumn: number, -- Blickrichtung: auf dieses Feld zu (bei Ausgängen vom Ausgang weg)
	lookRow: number,
}

local DESTINATIONS: { [string]: boolean } = {
	start = true,
	returnPoint = true,
	exitDown = true,
	exitUp = true,
}

-- Felder, über die der Weg vom Ausgang führen darf (Boden auf Höhe 0).
local PASSABLE: { [string]: boolean } = {
	floor = true,
	spawn = true,
	returnPoint = true,
	waystone = true,
	monsterSpawn = true,
	hort = true,
	exitDown = true,
	exitUp = true,
	portal = true,
	bossArena = true,
}

-- Felder, auf denen man ankommen darf (nicht in Gegner-Spawns, Horten oder Auslösern).
local STANDABLE: { [string]: boolean } = {
	floor = true,
	spawn = true,
	returnPoint = true,
	waystone = true,
}

local NEIGHBOURS = { { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }

local LayerArrival = {}

function LayerArrival.isDestination(value: any): boolean
	return type(value) == "string" and DESTINATIONS[value] == true
end

local function atCell(cell: LevelParser.Cell, level: LevelParser.Level): Arrival
	return {
		column = cell.column,
		row = cell.row,
		lookColumn = (level.width + 1) / 2,
		lookRow = (level.height + 1) / 2,
	}
end

local function besideExit(
	level: LevelParser.Level,
	exits: { LevelParser.Cell },
	minCells: number
): (Arrival?, string?)
	local width = level.width
	local function keyOf(column: number, row: number): number
		return (row - 1) * width + column
	end

	local cells: { [number]: LevelParser.Cell } = {}
	for _, cell in level.cells do
		cells[keyOf(cell.column, cell.row)] = cell
	end

	local centerColumn, centerRow = 0, 0
	local seen: { [number]: boolean } = {}
	local frontier: { LevelParser.Cell } = {}
	for _, cell in exits do
		centerColumn += cell.column / #exits
		centerRow += cell.row / #exits
		seen[keyOf(cell.column, cell.row)] = true
		table.insert(frontier, cell)
	end

	-- Unter gleich weit entfernten Feldern das nächst der Ausgangsmitte, sonst das erste in Lesereihenfolge.
	local function better(a: LevelParser.Cell, b: LevelParser.Cell?): boolean
		if b == nil then
			return true
		end
		local first = (a.column - centerColumn) ^ 2 + (a.row - centerRow) ^ 2
		local second = (b.column - centerColumn) ^ 2 + (b.row - centerRow) ^ 2
		if first ~= second then
			return first < second
		end
		return keyOf(a.column, a.row) < keyOf(b.column, b.row)
	end

	-- Breitensuche Schritt für Schritt; `fallback` ist das am weitesten entfernte Ankunftsfeld.
	local distance = 0
	local fallback: LevelParser.Cell? = nil
	local found: LevelParser.Cell? = nil
	while #frontier > 0 and found == nil do
		distance += 1
		local nextFrontier: { LevelParser.Cell } = {}
		local standable: LevelParser.Cell? = nil
		for _, cell in frontier do
			for _, step in NEIGHBOURS do
				local column, row = cell.column + step[1], cell.row + step[2]
				if column < 1 or column > width or row < 1 then
					continue
				end
				local key = keyOf(column, row)
				local neighbour = cells[key]
				if neighbour == nil or seen[key] or not PASSABLE[neighbour.kind] then
					continue
				end
				seen[key] = true
				table.insert(nextFrontier, neighbour)
				if STANDABLE[neighbour.kind] and better(neighbour, standable) then
					standable = neighbour
				end
			end
		end
		if standable ~= nil then
			fallback = standable
			if distance >= minCells then
				found = standable
			end
		end
		frontier = nextFrontier
	end

	local cell = found or fallback
	if cell == nil then
		return nil, "kein begehbares Feld neben dem Ausgang"
	end
	return {
		column = cell.column,
		row = cell.row,
		lookColumn = 2 * cell.column - centerColumn,
		lookRow = 2 * cell.row - centerRow,
	},
		nil
end

-- Ankunftsfeld für das Ziel. Fehler: (nil, Meldung), z. B. eine Ebene ohne den verlangten Ausgang.
function LayerArrival.find(
	level: LevelParser.Level,
	destination: Destination,
	minCells: number
): (Arrival?, string?)
	if destination == "start" then
		return atCell(level.spawn, level), nil
	elseif destination == "returnPoint" then
		return atCell(level.returnPoint or level.spawn, level), nil
	elseif destination == "exitDown" or destination == "exitUp" then
		local exits = if destination == "exitDown" then level.exitsDown else level.exitsUp
		if #exits == 0 then
			return nil, string.format("das Level hat keinen Ausgang (%s)", destination)
		end
		return besideExit(level, exits, minCells)
	end
	return nil, "unbekanntes Ziel"
end

return LayerArrival

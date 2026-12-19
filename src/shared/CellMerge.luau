--!strict
-- CellMerge: fasst Felder gleicher Art zu möglichst wenigen Rechtecken zusammen (Greedy-Verfahren).
-- Rein: keine Roblox-Dienste; Tests in tests/CellMerge.spec.luau (T-0024).
-- Verwendet vom KitImporter, damit eine volle Ebene (64 x 64 Felder) unter dem Instanzbudget bleibt
-- (design/art-style.md, Abschnitt 8).

export type Item = {
	column: number, -- 1-basiert
	row: number, -- 1-basiert
	key: string, -- nur Felder mit gleichem Schlüssel werden zusammengefasst
}

export type Rect = {
	column: number, -- linke obere Ecke
	row: number,
	width: number, -- Felder in Spaltenrichtung (>= 1)
	depth: number, -- Felder in Reihenrichtung (>= 1)
	key: string,
}

-- Schlüssel eines Feldes = Reihe * Faktor + Spalte; der Faktor liegt über jeder möglichen Spalte.
local CELL_KEY_STRIDE = 1000000

local CellMerge = {}

local function cellKey(column: number, row: number): number
	return row * CELL_KEY_STRIDE + column
end

local function readingOrder(a: Item, b: Item): boolean
	if a.row ~= b.row then
		return a.row < b.row
	end
	return a.column < b.column
end

local function rectOrder(a: Rect, b: Rect): boolean
	if a.row ~= b.row then
		return a.row < b.row
	end
	if a.column ~= b.column then
		return a.column < b.column
	end
	return a.key < b.key
end

-- Zerlegt die Felder je Schlüssel in Rechtecke, jedes Feld liegt in genau einem Rechteck.
-- Kein Rechteck ist breiter oder tiefer als maxSpan Felder (maxSpan >= 1). Die Reihenfolge der
-- Rückgabe ist fest (Reihe, Spalte, Schlüssel). Doppelte Felder mit gleichem Schlüssel zählen einfach.
function CellMerge.merge(items: { Item }, maxSpan: number): { Rect }
	local span = math.max(1, math.floor(maxSpan))

	local groups: { [string]: { Item } } = {}
	for _, item in items do
		local list = groups[item.key]
		if list == nil then
			list = {}
			groups[item.key] = list
		end
		table.insert(list, item)
	end

	local rects: { Rect } = {}
	for key, list in groups do
		table.sort(list, readingOrder)
		local free: { [number]: boolean } = {}
		for _, item in list do
			free[cellKey(item.column, item.row)] = true
		end

		for _, item in list do
			if free[cellKey(item.column, item.row)] then
				local width = 1
				while width < span and free[cellKey(item.column + width, item.row)] do
					width += 1
				end

				local depth = 1
				local grows = true
				while grows and depth < span do
					for offset = 0, width - 1 do
						if not free[cellKey(item.column + offset, item.row + depth)] then
							grows = false
							break
						end
					end
					if grows then
						depth += 1
					end
				end

				for dRow = 0, depth - 1 do
					for dColumn = 0, width - 1 do
						free[cellKey(item.column + dColumn, item.row + dRow)] = nil
					end
				end
				table.insert(rects, {
					column = item.column,
					row = item.row,
					width = width,
					depth = depth,
					key = key,
				})
			end
		end
	end

	table.sort(rects, rectOrder)
	return rects
end

return CellMerge

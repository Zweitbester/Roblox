--!strict
-- Tests für ReplicatedStorage.Shared.CellMerge (Felder zu Rechtecken zusammenfassen, T-0024).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CellMerge = require(ReplicatedStorage.Shared.CellMerge)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local NO_LIMIT = 1000
local RANDOM_MULTIPLIER = 1103515245
local RANDOM_INCREMENT = 12345
local RANDOM_MODULUS = 2147483648

-- Felder aus einem Text: jedes Zeichen außer "." und Leerzeichen ist ein Schlüssel.
local function itemsFrom(text: string): { CellMerge.Item }
	local items: { CellMerge.Item } = {}
	for row, line in string.split(text, "\n") do
		for column = 1, #line do
			local char = string.sub(line, column, column)
			if char ~= "." and char ~= " " then
				table.insert(items, { column = column, row = row, key = char })
			end
		end
	end
	return items
end

-- Prüft: jedes Feld liegt in genau einem Rechteck mit passendem Schlüssel, nichts sonst.
local function expectExactCover(items: { CellMerge.Item }, rects: { CellMerge.Rect }, label: string)
	local expectedKey: { [string]: string } = {}
	for _, item in items do
		expectedKey[item.column .. "," .. item.row .. "," .. item.key] = item.key
	end
	local covered: { [string]: number } = {}
	for _, rect in rects do
		Expect.truthy(rect.width >= 1 and rect.depth >= 1, label .. ": Größe")
		for row = rect.row, rect.row + rect.depth - 1 do
			for column = rect.column, rect.column + rect.width - 1 do
				local id = column .. "," .. row .. "," .. rect.key
				covered[id] = (covered[id] or 0) + 1
			end
		end
	end
	for id in expectedKey do
		Expect.equal(covered[id], 1, label .. ": Feld " .. id .. " genau einmal")
	end
	for id in covered do
		Expect.truthy(expectedKey[id] ~= nil, label .. ": fremdes Feld " .. id)
	end
end

tests["ein Rechteck aus gleichen Feldern wird zu einem Rechteck"] = function()
	local items = itemsFrom("AAAA\nAAAA\nAAAA")
	local rects = CellMerge.merge(items, NO_LIMIT)
	Expect.equal(#rects, 1, "Anzahl Rechtecke")
	Expect.equal(rects[1].column, 1, "Spalte")
	Expect.equal(rects[1].row, 1, "Reihe")
	Expect.equal(rects[1].width, 4, "Breite")
	Expect.equal(rects[1].depth, 3, "Tiefe")
	Expect.equal(rects[1].key, "A", "Schlüssel")
end

tests["ein einzelnes Feld bleibt ein Rechteck der Größe 1"] = function()
	local rects = CellMerge.merge({ { column = 5, row = 7, key = "W" } }, NO_LIMIT)
	Expect.equal(#rects, 1, "Anzahl")
	Expect.equal(rects[1].width, 1, "Breite")
	Expect.equal(rects[1].depth, 1, "Tiefe")
	Expect.equal(#CellMerge.merge({}, NO_LIMIT), 0, "leere Liste")
end

tests["L-Form ergibt zwei Rechtecke ohne Überdeckung"] = function()
	local items = itemsFrom("AAA\nA..\nA..")
	local rects = CellMerge.merge(items, NO_LIMIT)
	Expect.equal(#rects, 2, "Anzahl")
	expectExactCover(items, rects, "L-Form")
	-- Greedy: erst die Reihe 1 (Breite 3), dann die Reste darunter.
	Expect.equal(rects[1].width, 3, "erstes Rechteck: Breite")
	Expect.equal(rects[1].depth, 1, "erstes Rechteck: Tiefe")
	Expect.equal(rects[2].row, 2, "zweites Rechteck: Reihe")
	Expect.equal(rects[2].depth, 2, "zweites Rechteck: Tiefe")
end

tests["verschiedene Schlüssel werden nicht zusammengefasst"] = function()
	local items = itemsFrom("AABB\nAABB")
	local rects = CellMerge.merge(items, NO_LIMIT)
	Expect.equal(#rects, 2, "Anzahl")
	expectExactCover(items, rects, "zwei Arten")
	Expect.equal(rects[1].key, "A", "erste Art")
	Expect.equal(rects[2].key, "B", "zweite Art")
end

tests["gleiche Position mit zwei Schlüsseln ergibt je ein Rechteck"] = function()
	-- Boden und Wand liegen auf demselben Feld.
	local items: { CellMerge.Item } = {
		{ column = 1, row = 1, key = "Floor" },
		{ column = 2, row = 1, key = "Floor" },
		{ column = 1, row = 1, key = "Wall" },
	}
	local rects = CellMerge.merge(items, NO_LIMIT)
	Expect.equal(#rects, 2, "Anzahl")
	expectExactCover(items, rects, "zwei Schichten")
end

tests["maxSpan begrenzt Breite und Tiefe"] = function()
	local line = string.rep("A", 10)
	local items = itemsFrom(string.rep(line .. "\n", 9) .. line)
	local rects = CellMerge.merge(items, 4)
	-- 10 Felder je Kante mit höchstens 4: 4 + 4 + 2 in beide Richtungen = 3 x 3 Rechtecke
	Expect.equal(#rects, 9, "Anzahl")
	expectExactCover(items, rects, "maxSpan")
	for _, rect in rects do
		Expect.truthy(rect.width <= 4 and rect.depth <= 4, "Kante höchstens 4")
	end

	local tiny = CellMerge.merge(itemsFrom("AA\nAA"), 1)
	Expect.equal(#tiny, 4, "maxSpan 1: jedes Feld einzeln")
	local fallback = CellMerge.merge(itemsFrom("AA\nAA"), 0)
	Expect.equal(#fallback, 4, "maxSpan 0 gilt wie 1")
end

tests["Ergebnis hängt nicht von der Reihenfolge der Eingabe ab"] = function()
	local items = itemsFrom("AAB.\nAAB.\n.BBA")
	local reversed: { CellMerge.Item } = {}
	for index = #items, 1, -1 do
		table.insert(reversed, items[index])
	end
	local first = CellMerge.merge(items, NO_LIMIT)
	local second = CellMerge.merge(reversed, NO_LIMIT)
	Expect.deepEqual(second, first, "gleiche Rechtecke in gleicher Reihenfolge")
end

tests["Zufallsraster: jedes Feld liegt in genau einem Rechteck"] = function()
	local seed = 24
	local function nextNumber(limit: number): number
		seed = (seed * RANDOM_MULTIPLIER + RANDOM_INCREMENT) % RANDOM_MODULUS
		return (seed // 65536) % limit + 1
	end
	local keys = { "A", "B", "C" }
	for round = 1, 5 do
		local items: { CellMerge.Item } = {}
		for row = 1, 24 do
			for column = 1, 24 do
				if nextNumber(4) > 1 then
					table.insert(
						items,
						{ column = column, row = row, key = keys[nextNumber(#keys)] }
					)
				end
			end
		end
		local span = round * 3
		local rects = CellMerge.merge(items, span)
		expectExactCover(items, rects, "Runde " .. round)
		Expect.truthy(#rects <= #items, "nie mehr Rechtecke als Felder")
		for _, rect in rects do
			Expect.truthy(rect.width <= span and rect.depth <= span, "Kante höchstens maxSpan")
		end
	end
end

return tests

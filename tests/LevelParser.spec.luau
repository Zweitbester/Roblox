--!strict
-- Tests für ReplicatedStorage.Shared.LevelParser (T-0002, erweitert in T-0020: Zeichen für Höhen, Wasser,
-- Spawns, Horte, Wegsteine, Rückkehrpunkt, Ausgänge und die Regeln je Ebenentyp).
-- Läuft in Studio über ServerScriptService.Server.TestRunner (Run oder Play).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

-- CRLF, Lücken und ungleiche Zeilenlängen.
tests["gültiges Level wird vollständig gelesen"] = function()
	local level, err = LevelParser.parse("#####\r\n#P.3#\r\n# 12\r\n#####\r\n")
	Expect.isNil(err, "Fehlermeldung")
	assert(level, "Level fehlt")

	Expect.equal(#level.cells, 18, "Anzahl Felder ohne Leerzeichen")
	Expect.equal(level.width, 5, "Breite")
	Expect.equal(level.height, 4, "Höhe")
	Expect.equal(level.spawn.row, 2, "Reihe des Spielerstarts")
	Expect.equal(level.spawn.column, 2, "Spalte des Spielerstarts")

	local block = level.cells[9] -- Reihe 2, Spalte 4: "3"
	Expect.equal(block.kind, "block", "Art des Feldes")
	Expect.equal(block.steps, 3, "Stufen des Blocks")
	Expect.equal(block.row, 2, "Reihe des Blocks")
	Expect.equal(block.column, 4, "Spalte des Blocks")
end

tests["unbekanntes Zeichen wird mit Position gemeldet"] = function()
	local level, err = LevelParser.parse("###\n#Px\n###")
	Expect.isNil(level, "Level")
	Expect.contains(err, "Reihe 2, Spalte 3", "Fehlermeldung")
end

tests["fehlendes oder doppeltes P wird gemeldet"] = function()
	local missingLevel, missingErr = LevelParser.parse("###\n#.#\n###")
	Expect.isNil(missingLevel, "Level ohne P")
	Expect.truthy(missingErr, "Fehlermeldung ohne P")

	local doubleLevel, doubleErr = LevelParser.parse("####\n#PP#\n####")
	Expect.isNil(doubleLevel, "Level mit zwei P")
	Expect.truthy(doubleErr, "Fehlermeldung mit zwei P")
end

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

local function cellAt(level: LevelParser.Level, column: number, row: number): LevelParser.Cell
	for _, cell in level.cells do
		if cell.column == column and cell.row == row then
			return cell
		end
	end
	error(string.format("kein Feld in Reihe %d, Spalte %d", row, column))
end

local function readDataLevel(name: string): string
	local levels = ReplicatedStorage.Data.levels
	local source = levels:FindFirstChild(name)
	assert(source and source:IsA("StringValue"), "Datei data/levels/" .. name .. ".txt fehlt")
	return source.Value
end

tests["alle neuen Zeichen werden als Feldart erkannt"] = function()
	local level = parseOk("#########\n#P.R~MHW#\n#<>123.#\n#456789.#\n#########")
	Expect.equal(#level.cells, 44, "Anzahl Felder")
	Expect.equal(cellAt(level, 4, 2).kind, "returnPoint", "R")
	Expect.equal(cellAt(level, 5, 2).kind, "water", "~")
	Expect.equal(cellAt(level, 6, 2).kind, "monsterSpawn", "M")
	Expect.equal(cellAt(level, 7, 2).kind, "hort", "H")
	Expect.equal(cellAt(level, 8, 2).kind, "waystone", "W")
	Expect.equal(cellAt(level, 2, 3).kind, "exitDown", "<")
	Expect.equal(cellAt(level, 3, 3).kind, "exitUp", ">")
	Expect.equal(level.returnPoint, cellAt(level, 4, 2), "Level.returnPoint")
	Expect.equal(level.waystone, cellAt(level, 8, 2), "Level.waystone")
	Expect.equal(#level.monsterSpawns, 1, "Monster-Spawns")
	Expect.equal(#level.hortCells, 1, "Hort-Felder")
	Expect.equal(#level.exitsDown, 1, "Ausgänge nach unten")
	Expect.equal(#level.exitsUp, 1, "Ausgänge nach oben")
end

tests["Blöcke von 1 bis 9 Stufen"] = function()
	local level = parseOk("P123456789")
	for steps = 1, 9 do
		local cell = cellAt(level, steps + 1, 1)
		Expect.equal(cell.kind, "block", "Art bei " .. steps)
		Expect.equal(cell.steps, steps, "Stufen bei " .. steps)
	end
	local _, err = LevelParser.parse("P0")
	Expect.contains(err, "Reihe 1, Spalte 2", "0 ist kein Zeichen")
end

tests["unbekanntes Zeichen nennt die erlaubten Zeichen"] = function()
	local level, err = LevelParser.parse("P.x")
	Expect.isNil(level, "Level")
	Expect.contains(err, "Reihe 1, Spalte 3", "Position")
	for _, char in { "R", "M", "H", "W", "~", "<", ">", "O", "T", "B" } do
		Expect.contains(err, '"' .. char .. '"', "erlaubtes Zeichen " .. char)
	end
end

tests["ohne neue Zeichen sind die neuen Felder leer"] = function()
	local level = parseOk("#P.#")
	Expect.isNil(level.returnPoint, "returnPoint")
	Expect.isNil(level.waystone, "waystone")
	Expect.equal(#level.monsterSpawns, 0, "monsterSpawns")
	Expect.equal(#level.hortCells, 0, "hortCells")
	Expect.equal(#level.exitsDown, 0, "exitsDown")
	Expect.equal(#level.exitsUp, 0, "exitsUp")
end

tests["mehr als ein R oder W wird mit Positionen gemeldet"] = function()
	local rLevel, rErr = LevelParser.parse("PR\n.R")
	Expect.isNil(rLevel, "Level mit zwei R")
	Expect.contains(rErr, "Reihe 1, Spalte 2", "erstes R")
	Expect.contains(rErr, "Reihe 2, Spalte 2", "zweites R")
	Expect.contains(rErr, '"R"', "Zeichen")

	local wLevel, wErr = LevelParser.parse("PWW")
	Expect.isNil(wLevel, "Level mit zwei W")
	Expect.contains(wErr, "Wegsteine", "Bezeichnung")
	Expect.contains(wErr, "Spalte 3", "Position")
end

tests["Hort-Bereich muss zusammenhängen"] = function()
	local ok = parseOk("PHH\n..H")
	Expect.equal(#ok.hortCells, 3, "zusammenhängender Hort")

	local split, err = LevelParser.parse("PH.H")
	Expect.isNil(split, "getrennter Hort")
	Expect.contains(err, "2 getrennte Gruppen", "Anzahl Gruppen")
	Expect.contains(err, "Spalte 2", "erste Gruppe")
	Expect.contains(err, "Spalte 4", "zweite Gruppe")

	local diagonal, diagonalErr = LevelParser.parse("PH.\n..H")
	Expect.isNil(diagonal, "diagonal ist nicht zusammenhängend")
	Expect.truthy(diagonalErr, "Meldung bei diagonalem Hort")
end

tests["Ausgänge sind je Richtung eine zusammenhängende Gruppe"] = function()
	local ok = parseOk("P<<\n.<>\n.>>")
	Expect.equal(#ok.exitsDown, 3, "Felder von <")
	Expect.equal(#ok.exitsUp, 3, "Felder von >")

	local downLevel, downErr = LevelParser.parse("P<.<")
	Expect.isNil(downLevel, "getrennte <")
	Expect.contains(downErr, '"<"', "Zeichen <")
	Expect.contains(downErr, "2 getrennte Gruppen", "Anzahl")

	local upLevel, upErr = LevelParser.parse("P>.>")
	Expect.isNil(upLevel, "getrennte >")
	Expect.contains(upErr, '">"', "Zeichen >")
end

tests["Testwelt und Probewelt lassen sich lesen"] = function()
	local testwelt = parseOk(readDataLevel("testwelt"))
	Expect.equal(testwelt.width, 24, "Testwelt Breite")
	Expect.equal(testwelt.height, 12, "Testwelt Höhe")
	Expect.isNil(testwelt.returnPoint, "Testwelt ohne R")
	Expect.equal(#testwelt.exitsUp, 0, "Testwelt ohne Ausgänge")

	local probe = parseOk(readDataLevel("probewelt"))
	Expect.equal(probe.width, 24, "Probewelt Breite")
	Expect.equal(probe.height, 14, "Probewelt Höhe")
	Expect.truthy(probe.returnPoint, "Probewelt hat R")
	Expect.truthy(probe.waystone, "Probewelt hat W")
	Expect.equal(#probe.monsterSpawns, 3, "Probewelt Monster-Spawns")
	-- 3 x 3 Hort, in der Mitte steht ein M (ersetzt ein H-Feld)
	Expect.equal(#probe.hortCells, 8, "Probewelt Hort-Felder")
	Expect.equal(#probe.exitsDown, 2, "Probewelt Ausgang <")
	Expect.equal(#probe.exitsUp, 2, "Probewelt Ausgang >")
end

-- Gültige Beispiele je Ebenentyp (P ist in jedem Level nötig).
local VALID_LAYERS: { [string]: string } = {
	normal = "#P<>#",
	waystone = "#PW<>#",
	village = "#PR<>#",
	capital = "#PWO>#",
	boss = "#PR<TB#",
}

tests["checkRules: je Ebenentyp ein gültiges Level"] = function()
	for layerKind, text in VALID_LAYERS do
		local ok, err = LevelParser.checkRules(parseOk(text), layerKind)
		Expect.equal(ok, true, layerKind .. " gültig")
		Expect.isNil(err, layerKind .. " Meldung")
	end
end

tests["checkRules: Verstöße werden benannt"] = function()
	local cases: { { kind: string, text: string, expected: string } } = {
		{
			kind = "normal",
			text = "#PR<>#",
			expected = 'Rückkehrpunkt "R" ist hier nicht erlaubt',
		},
		{ kind = "normal", text = "#PW<>#", expected = 'Wegstein "W" ist hier nicht erlaubt' },
		{ kind = "normal", text = "#P>#", expected = 'Ausgang zur niedrigeren Ebene "<" fehlt' },
		{ kind = "waystone", text = "#P<>#", expected = 'Wegstein "W" fehlt' },
		{ kind = "village", text = "#P<>#", expected = 'Rückkehrpunkt "R" fehlt' },
		{ kind = "village", text = "#PRW<>#", expected = 'Wegstein "W" ist hier nicht erlaubt' },
		{
			kind = "capital",
			text = "#PWR>#",
			expected = 'Rückkehrpunkt "R" ist hier nicht erlaubt',
		},
		{ kind = "capital", text = "#PWO<#", expected = 'Ausgang zur höheren Ebene ">" fehlt' },
		{ kind = "capital", text = "#PW>H#", expected = 'Hort-Bereich "H" ist hier nicht erlaubt' },
		{
			kind = "boss",
			text = "#PR<>#",
			expected = 'Ausgang zur höheren Ebene ">" ist hier nicht erlaubt',
		},
		{ kind = "boss", text = "#P<TB#", expected = 'Rückkehrpunkt "R" fehlt' },
		{ kind = "capital", text = "#PW>#", expected = 'Portal "O" fehlt' },
		{ kind = "normal", text = "#P<>O#", expected = 'Portal "O" ist hier nicht erlaubt' },
		{ kind = "village", text = "#PR<>O#", expected = 'Portal "O" ist hier nicht erlaubt' },
		{ kind = "waystone", text = "#PW<>O#", expected = 'Portal "O" ist hier nicht erlaubt' },
		{ kind = "boss", text = "#PR<TBO#", expected = 'Portal "O" ist hier nicht erlaubt' },
		{ kind = "boss", text = "#PR<B#", expected = 'Themen-Tor "T" fehlt' },
		{ kind = "boss", text = "#PR<T#", expected = 'Boss-Arena "B" fehlt' },
		{ kind = "normal", text = "#P<>T#", expected = 'Themen-Tor "T" ist hier nicht erlaubt' },
		{ kind = "capital", text = "#PWO>T#", expected = 'Themen-Tor "T" ist hier nicht erlaubt' },
		{ kind = "normal", text = "#P<>B#", expected = 'Boss-Arena "B" ist hier nicht erlaubt' },
		{ kind = "village", text = "#PR<>B#", expected = 'Boss-Arena "B" ist hier nicht erlaubt' },
		{ kind = "capital", text = "#PWO>B#", expected = 'Boss-Arena "B" ist hier nicht erlaubt' },
	}
	for _, case in cases do
		local ok, err = LevelParser.checkRules(parseOk(case.text), case.kind)
		local label = case.kind .. " " .. case.text
		Expect.equal(ok, false, label)
		Expect.contains(err, case.expected, label)
	end
end

tests["checkRules: Hort ist auf normalen Ebenen und im Dorf erlaubt, mehrere Verstöße in einer Meldung"] = function()
	Expect.equal(
		LevelParser.checkRules(parseOk("#P<>H#"), "normal"),
		true,
		"Hort auf normaler Ebene"
	)
	Expect.equal(LevelParser.checkRules(parseOk("#PR<>H#"), "village"), true, "Hort im Dorf")

	local ok, err = LevelParser.checkRules(parseOk("#PW#"), "village")
	Expect.equal(ok, false, "mehrere Verstöße")
	Expect.contains(err, 'Rückkehrpunkt "R" fehlt', "erster Verstoß")
	Expect.contains(err, 'Wegstein "W" ist hier nicht erlaubt', "zweiter Verstoß")
	Expect.contains(err, 'Ausgang zur höheren Ebene ">" fehlt', "dritter Verstoß")
end

tests["neue Zeichen: Portal O, Themen-Tor T und Boss-Arena B werden erkannt"] = function()
	local level = parseOk("#PWOO>\n#R<TB#\n....B")
	Expect.equal(cellAt(level, 4, 1).kind, "portal", "O")
	Expect.equal(cellAt(level, 4, 2).kind, "themeGate", "T")
	Expect.equal(cellAt(level, 5, 2).kind, "bossArena", "B")
	Expect.equal(#level.portals, 2, "Portal-Felder")
	Expect.equal(#level.themeGates, 1, "Themen-Tor-Felder")
	Expect.equal(#level.bossArenaCells, 2, "Arena-Felder")
	Expect.equal(cellAt(level, 5, 3).steps, 0, "Arena ohne Stufen")

	local plain = parseOk("#P.#")
	Expect.equal(#plain.portals, 0, "ohne O")
	Expect.equal(#plain.themeGates, 0, "ohne T")
	Expect.equal(#plain.bossArenaCells, 0, "ohne B")
end

tests["neue Zeichen: Portal, Themen-Tor und Arena sind je eine zusammenhängende Gruppe"] = function()
	local cases: { { char: string, label: string, ok: string, split: string } } = {
		{ char = "O", label = "Portal", ok = "PO\n.O", split = "PO.O" },
		{ char = "T", label = "Themen-Tor", ok = "PTT\n.T.", split = "PT\n..\nT" },
		{ char = "B", label = "Boss-Arena", ok = "PBB\n.BB", split = "PB.B" },
	}
	for _, case in cases do
		local good = LevelParser.parse(case.ok)
		Expect.truthy(good, case.label .. " zusammenhängend")
		local level, err = LevelParser.parse(case.split)
		Expect.isNil(level, case.label .. " getrennt")
		Expect.contains(err, '"' .. case.char .. '"', case.label .. " Zeichen")
		Expect.contains(err, "2 getrennte Gruppen", case.label .. " Anzahl")
	end
end

tests["checkRules: Hauptstadt mit Portal, Boss-Ebene mit Tor und Arena"] = function()
	Expect.equal(LevelParser.checkRules(parseOk("#PWOO>\n#...#"), "capital"), true, "Hauptstadt")
	local ok, err = LevelParser.checkRules(parseOk("#PW>#"), "capital")
	Expect.equal(ok, false, "Hauptstadt ohne Portal")
	Expect.contains(err, 'Portal "O" fehlt', "Meldung")

	local boss = parseOk("#PR<\n.TB")
	Expect.equal(LevelParser.checkRules(boss, "boss"), true, "Boss-Ebene")
end

tests["checkRules: unbekannter Ebenentyp"] = function()
	Expect.equal(LevelParser.isLayerKind("boss"), true, "boss ist ein Typ")
	Expect.equal(LevelParser.isLayerKind("dungeon"), false, "dungeon ist kein Typ")
	Expect.equal(LevelParser.isLayerKind(5), false, "Zahl ist kein Typ")
	local ok, err = LevelParser.checkRules(parseOk("#P#"), "dungeon")
	Expect.equal(ok, false, "Ergebnis")
	Expect.contains(err, "dungeon", "genannter Typ")
	Expect.contains(err, "village", "Liste der Typen")
end

tests["Sammelstelle G: Felder werden gelesen, beliebig viele, getrennt oder zusammen"] = function()
	local level = parseOk("#PG.G#\n#GG..#")
	Expect.equal(#level.gatherNodes, 4, "Sammelstellen")
	local first = cellAt(level, 3, 1)
	Expect.equal(first.kind, "gatherNode", "G")
	Expect.equal(first.steps, 0, "ohne Stufen")
	Expect.equal(level.gatherNodes[1].column, 3, "Lesereihenfolge: Spalte")
	Expect.equal(level.gatherNodes[1].row, 1, "Lesereihenfolge: Reihe")
	Expect.equal(level.gatherNodes[4].column, 3, "letztes Feld: Spalte")
	Expect.equal(level.gatherNodes[4].row, 2, "letztes Feld: Reihe")
	Expect.equal(#parseOk("#P.#").gatherNodes, 0, "ohne G")
end

tests["Sammelstelle G: in jedem Ebenentyp erlaubt, nie Pflicht"] = function()
	for layerKind, text in VALID_LAYERS do
		local withNode = parseOk(text .. "G")
		local ok, err = LevelParser.checkRules(withNode, layerKind)
		Expect.equal(ok, true, layerKind .. " mit G")
		Expect.isNil(err, layerKind .. " mit G: Meldung")
		Expect.equal(#parseOk(text).gatherNodes, 0, layerKind .. " ohne G bleibt gültig")
	end
end

tests["Sammelstelle G: die Testwelt hat sechs"] = function()
	local testwelt = parseOk(readDataLevel("testwelt"))
	Expect.equal(#testwelt.gatherNodes, 6, "Testwelt")
end

return tests

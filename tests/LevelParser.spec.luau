--!strict
-- Tests für ReplicatedStorage.Shared.LevelParser (T-0002).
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

return tests

--!strict
-- Tests für die Charakter-Remotes in ReplicatedStorage.Shared.RemoteDefinitions (T-0017):
-- Definitionen und Prüfung der Client-Argumente (RemoteValidator). Die Spielregeln dahinter prüft
-- CharacterRules (tests/CharacterRules.spec.luau); der Handler-Teil ist ein Playtest-Schritt.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local RemoteDefinitions = require(ReplicatedStorage.Shared.RemoteDefinitions)
local RemoteValidator = require(ReplicatedStorage.Shared.RemoteValidator)

local tests: { [string]: () -> () } = {}

local function find(name: string): RemoteValidator.RemoteDefinition
	for _, definition in RemoteDefinitions do
		if definition.name == name then
			return definition
		end
	end
	error("Remote fehlt: " .. name)
end

local function check(name: string, ...: any): (boolean, string?)
	local args = table.pack(...)
	return RemoteValidator.validateArgs(find(name).params, args, args.n)
end

tests["die vier Charakter-Remotes sind definiert und gültig"] = function()
	local expected = {
		CreateCharacter = "function",
		AllocateStats = "function",
		GetCharacter = "function",
		CharacterChanged = "event",
	}
	for name, kind in expected do
		local definition = find(name)
		Expect.equal(definition.kind, kind, name .. " Art")
		Expect.isNil(RemoteValidator.checkDefinition(definition), name .. " gültig")
	end
end

tests["AllocateStats hat je Attribut einen Parameter von 0 bis zur Obergrenze"] = function()
	local rules = CharacterTestData.rules()
	local params = find("AllocateStats").params
	Expect.equal(#params, #rules.stats.attributes, "Anzahl Parameter")
	for index, spec in params do
		Expect.equal(spec.kind, "integer", "Art " .. index)
		Expect.equal(spec.min, 0, "min " .. index)
		Expect.equal(spec.max, rules.stats.attributeCap, "max " .. index)
	end
end

tests["AllocateStats: gültige Aufrufe passieren, Fehlformen werden vom Gateway abgelehnt"] = function()
	Expect.truthy((check("AllocateStats", 1, 0, 0, 0, 0, 0)), "gültig")
	Expect.truthy((check("AllocateStats", 0, 0, 0, 0, 0, 150)), "Obergrenze")
	Expect.equal((check("AllocateStats", 1, 0, 0, 0, 0)), false, "zu wenige")
	Expect.equal((check("AllocateStats", 1, 0, 0, 0, 0, 0, 0)), false, "zu viele")
	Expect.equal((check("AllocateStats", -1, 0, 0, 0, 0, 0)), false, "negativ")
	Expect.equal((check("AllocateStats", 151, 0, 0, 0, 0, 0)), false, "über der Obergrenze")
	Expect.equal((check("AllocateStats", 1.5, 0, 0, 0, 0, 0)), false, "Kommazahl")
	Expect.equal((check("AllocateStats", 0 / 0, 0, 0, 0, 0, 0)), false, "NaN")
	Expect.equal((check("AllocateStats", math.huge, 0, 0, 0, 0, 0)), false, "inf")
	Expect.equal((check("AllocateStats", "1", 0, 0, 0, 0, 0)), false, "Text")
	Expect.equal((check("AllocateStats", { strength = 1 }, 0, 0, 0, 0, 0)), false, "Tabelle")
end

tests["CreateCharacter: zwei kurze Texte, alles andere wird abgelehnt"] = function()
	Expect.truthy((check("CreateCharacter", "elf", "magier")), "gültig")
	Expect.equal((check("CreateCharacter", "elf")), false, "Klasse fehlt")
	Expect.equal((check("CreateCharacter", "", "magier")), false, "leere Rasse")
	Expect.equal((check("CreateCharacter", "elf", string.rep("x", 33))), false, "zu lang")
	Expect.equal((check("CreateCharacter", 1, 2)), false, "Zahlen")
	Expect.equal(
		(check("CreateCharacter", "elf", "magier", "extra")),
		false,
		"zusätzliches Argument"
	)
	Expect.equal((check("CreateCharacter", "\255\254", "magier")), false, "ungültiges UTF-8")
end

tests["GetCharacter akzeptiert keine Argumente"] = function()
	Expect.truthy((check("GetCharacter")), "ohne Argumente")
	Expect.equal((check("GetCharacter", 1)), false, "mit Argument")
end

tests["Raten sind begrenzt (AllocateStats höchstens 2 je Sekunde)"] = function()
	local allocate = find("AllocateStats").rate
	Expect.truthy(allocate.perSecond <= 2, "AllocateStats perSecond")
	Expect.truthy(find("CreateCharacter").rate.perSecond <= 1, "CreateCharacter perSecond")
end

return tests

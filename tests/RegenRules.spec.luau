--!strict
-- Tests für ReplicatedStorage.Shared.RegenRules (T-0027): Regeneration statt Roblox-Standardheilung.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local RegenRules = require(ReplicatedStorage.Shared.RegenRules)

local tests: { [string]: () -> () } = {}

local function raw(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

local function config(): RegenRules.Config
	local loaded, err = RegenRules.load(raw("combat").regen, raw("skillCast"))
	return assert(loaded, err)
end

tests["load: echte Daten gültig; combatSeconds muss zu skillCast.json passen"] = function()
	local c = config()
	Expect.equal(c.combatSeconds, 5)
	local skillCast = raw("skillCast")
	skillCast.combatSeconds = 7
	Expect.truthy(select(2, RegenRules.load(raw("combat").regen, skillCast)), "ungleich")
	Expect.truthy(select(2, RegenRules.load(nil, skillCast)), "nil")
end

tests["Auslöser: Schaden verursacht, erlitten, Skill"] = function()
	local c = config()
	Expect.truthy(RegenRules.isTrigger(c, "damageDealt"))
	Expect.truthy(RegenRules.isTrigger(c, "damageTaken"))
	Expect.truthy(RegenRules.isTrigger(c, "skillUsed"))
	Expect.equal(RegenRules.isTrigger(c, "walking"), false)
end

tests["inCombat: 5 s nach dem letzten Anlass"] = function()
	local c = config()
	Expect.equal(RegenRules.inCombat(c, nil, 100), false, "nie im Kampf")
	Expect.truthy(RegenRules.inCombat(c, 100, 104.9), "knapp drin")
	Expect.equal(RegenRules.inCombat(c, 100, 105), false, "5 s vorbei")
end

tests["amount: im Kampf 0, danach 2 % der max. LP je Sekunde (Fake-Zeit)"] = function()
	local c = config()
	Expect.equal(RegenRules.amount(c, 1000, 100, 100, 104.9), 0, "im Kampf")
	Expect.equal(RegenRules.amount(c, 1000, 100, 100, 105), 0, "genau an der Grenze")
	Expect.near(RegenRules.amount(c, 1000, 100, 105, 106), 20, 1e-9, "1 s = 20")
	Expect.near(
		RegenRules.amount(c, 1000, 100, 104, 106),
		20,
		1e-9,
		"über die Grenze: nur die Zeit danach"
	)
	Expect.near(RegenRules.amount(c, 1000, nil, 0, 2), 40, 1e-9, "ohne Kampf immer")
	Expect.near(RegenRules.amount(c, 1000, 100, 105, 155), 1000, 1e-9, "volle Erholung nach 50 s")
end

tests["amount: Heilung gesenkt (Heilfluch) wirkt auch auf die Regeneration"] = function()
	local c = config()
	Expect.near(RegenRules.amount(c, 1000, nil, 0, 1, 0.5), 10, 1e-9)
end

return tests

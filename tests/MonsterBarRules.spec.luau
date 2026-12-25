--!strict
-- Tests für ReplicatedStorage.Shared.MonsterBarRules (T-0062): Sichtbarkeit der Lebensleisten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local MonsterBarRules = require(ReplicatedStorage.Shared.MonsterBarRules)

local tests: { [string]: () -> () } = {}

local function combat(): any
	return require(ReplicatedStorage.Data.balance.combat) :: any
end

local function config(): MonsterBarRules.Config
	return assert(MonsterBarRules.load(combat().healthBar))
end

tests["load: Radius deckt den Fernangriff mit Toleranz"] = function()
	local c = config()
	local basic = combat().basicAttack
	local longest = 0
	for _, range in basic.rangeByAttribute do
		longest = math.max(longest, range)
	end
	Expect.equal(c.radiusStuds >= longest + basic.rangeToleranceStuds, true)
	Expect.equal(MonsterBarRules.load(nil), nil)
end

tests["visible: normal nur im kleinen Umkreis"] = function()
	local c = config()
	Expect.equal(MonsterBarRules.visible(c, c.radiusStuds, false, false, nil, 0), true)
	Expect.equal(MonsterBarRules.visible(c, c.radiusStuds + 1, false, false, nil, 0), false)
end

tests["visible: selbst getroffene Gegner weiter, nur für kurze Zeit"] = function()
	local c = config()
	Expect.equal(MonsterBarRules.visible(c, 60, false, false, 10, 5), true)
	Expect.equal(MonsterBarRules.visible(c, 60, false, false, 10, 10), false, "abgelaufen")
	Expect.equal(MonsterBarRules.visible(c, c.engagedRadiusStuds + 1, false, false, 10, 5), false)
end

tests["visible: Boss in Arena-Weite, versteckte nie"] = function()
	local c = config()
	Expect.equal(MonsterBarRules.visible(c, c.bossRadiusStuds, true, false, nil, 0), true)
	Expect.equal(MonsterBarRules.visible(c, 5, false, true, 10, 0), false)
end

return tests

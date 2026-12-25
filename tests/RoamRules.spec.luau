--!strict
-- Tests für ReplicatedStorage.Shared.RoamRules (T-0062): Umherstreifen ruhender Gegner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local RoamRules = require(ReplicatedStorage.Shared.RoamRules)

local tests: { [string]: () -> () } = {}

local function config(): RoamRules.Config
	local data = require(ReplicatedStorage.Data.balance.encounters) :: any
	return assert(RoamRules.load(data.movement.wander))
end

tests["step: Pause, Gang, Ankunft, wieder Pause"] = function()
	local c = config()
	local state = RoamRules.newState()
	Expect.equal(RoamRules.step(c, state, false, 0, 0), nil, "erste Pause beginnt")
	Expect.equal(RoamRules.step(c, state, false, c.minPauseSeconds - 0.1, 0), nil)
	Expect.equal(RoamRules.step(c, state, false, c.minPauseSeconds, 0), "start")
	Expect.equal(RoamRules.isWalking(state), true)
	Expect.equal(RoamRules.step(c, state, false, c.minPauseSeconds + 1, 0), nil, "unterwegs")
	Expect.equal(RoamRules.step(c, state, true, c.minPauseSeconds + 2, 0), "stop")
	Expect.equal(RoamRules.isWalking(state), false)
end

tests["step: ein Gang endet spätestens nach walkSeconds"] = function()
	local c = config()
	local state = RoamRules.newState()
	RoamRules.step(c, state, false, 0, 0)
	RoamRules.step(c, state, false, c.minPauseSeconds, 0)
	Expect.equal(RoamRules.step(c, state, false, c.minPauseSeconds + c.walkSeconds, 0), "stop")
end

tests["point: bleibt im Umkreis des Heimatpunkts"] = function()
	local c = config()
	local home = Vector3.new(10, 3, -5)
	for _, roll in { 0, 0.3, 0.75, 0.999 } do
		local point = RoamRules.point(c, home, roll, roll)
		Expect.equal((point - home).Magnitude <= c.radiusStuds + 1e-4, true)
		Expect.equal(point.Y, home.Y)
	end
end

tests["load: speedFactor über 1 und vertauschte Pausen werden abgelehnt"] = function()
	local data = require(ReplicatedStorage.Data.balance.encounters) :: any
	local fast = table.clone(data.movement.wander)
	fast.speedFactor = 2
	Expect.equal(RoamRules.load(fast), nil)
	local swapped = table.clone(data.movement.wander)
	swapped.maxPauseSeconds = 0.5
	Expect.equal(RoamRules.load(swapped), nil)
end

return tests

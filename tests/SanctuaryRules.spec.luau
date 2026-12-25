--!strict
-- Tests für ReplicatedStorage.Shared.SanctuaryRules (T-0062): Schutzzonen an den Ankunftspunkten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SanctuaryRules = require(ReplicatedStorage.Shared.SanctuaryRules)

local tests: { [string]: () -> () } = {}

local points = { Vector3.new(0, 3, 0), Vector3.new(100, 3, 0) }

tests["contains: Radius zählt waagerecht um jeden Punkt"] = function()
	Expect.equal(SanctuaryRules.contains(points, Vector3.new(24, 50, 0), 24), true, "Höhe egal")
	Expect.equal(SanctuaryRules.contains(points, Vector3.new(90, 0, 0), 24), true, "zweiter Punkt")
	Expect.equal(SanctuaryRules.contains(points, Vector3.new(50, 3, 0), 24), false)
end

tests["contains: ohne Punkte nie"] = function()
	Expect.equal(SanctuaryRules.contains({}, Vector3.zero, 24), false)
end

return tests

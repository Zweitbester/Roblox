--!strict
-- Tests für ReplicatedStorage.Shared.ZonePick (T-0037, B-0002): kleinste Zone und Gleichstand.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local ZonePick = require(ReplicatedStorage.Shared.ZonePick)

local tests: { [string]: () -> () } = {}

tests["smallest: die kleinere Zone gewinnt ohne Gleichstand"] = function()
	local zones = {
		{ c0 = 1, r0 = 1, c1 = 10, r1 = 10, name = "gross" },
		{ c0 = 2, r0 = 2, c1 = 4, r1 = 4, name = "klein" },
	}
	local zone, ties = ZonePick.smallest(zones, 3, 3)
	Expect.equal(zone.name, "klein", "kleine Zone")
	Expect.equal(ties, 0, "kein Gleichstand")
	local outer, outerTies = ZonePick.smallest(zones, 8, 8)
	Expect.equal(outer.name, "gross", "nur die große enthält das Feld")
	Expect.equal(outerTies, 0, "kein Gleichstand außen")
end

tests["smallest: gleich große Zonen: erste gewinnt, Gleichstand wird gezählt"] = function()
	local zones = {
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "a" },
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "b" },
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "c" },
	}
	local zone, ties = ZonePick.smallest(zones, 2, 2)
	Expect.equal(zone.name, "a", "deterministisch die erste")
	Expect.equal(ties, 2, "zwei weitere")
end

tests["smallest: Gleichstand zählt nur Zonen, die das Feld enthalten"] = function()
	local zones = {
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "a" },
		{ c0 = 6, r0 = 1, c1 = 10, r1 = 5, name = "b" },
	}
	local _, ties = ZonePick.smallest(zones, 2, 2)
	Expect.equal(ties, 0, "b enthält das Feld nicht")
end

tests["smallest: kleinere spätere Zone setzt den Zähler zurück"] = function()
	local zones = {
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "a" },
		{ c0 = 1, r0 = 1, c1 = 5, r1 = 5, name = "b" },
		{ c0 = 2, r0 = 2, c1 = 3, r1 = 3, name = "klein" },
	}
	local zone, ties = ZonePick.smallest(zones, 2, 2)
	Expect.equal(zone.name, "klein", "kleinste")
	Expect.equal(ties, 0, "Zähler zurückgesetzt")
end

tests["smallest: kein Treffer"] = function()
	local zone, ties = ZonePick.smallest({ { c0 = 1, r0 = 1, c1 = 2, r1 = 2 } }, 9, 9)
	Expect.isNil(zone, "keine Zone")
	Expect.equal(ties, 0, "kein Gleichstand")
end

return tests

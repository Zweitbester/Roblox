--!strict
-- Tests für ReplicatedStorage.Shared.CombatTargeting (T-0018): Zielhilfe im Kegel vor der Figur.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatTargeting = require(ReplicatedStorage.Shared.CombatTargeting)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local ORIGIN = Vector3.new(0, 3, 0)
local LOOK = Vector3.new(0, 0, -1)
local CONE = 60

local function candidate(id: number, x: number, z: number): CombatTargeting.Candidate
	return { id = id, position = Vector3.new(x, 3, z), radius = 2 }
end

tests["Kein Ziel bei leerer Liste oder Blickrichtung 0"] = function()
	Expect.isNil(CombatTargeting.pick(ORIGIN, LOOK, {}, 10, CONE), "leer")
	Expect.isNil(
		CombatTargeting.pick(ORIGIN, Vector3.zero, { candidate(1, 0, -5) }, 10, CONE),
		"keine Richtung"
	)
end

tests["Wählt das nächste Ziel im Kegel"] = function()
	local list = { candidate(1, 0, -9), candidate(2, 0, -5), candidate(3, 0, -7) }
	Expect.equal(CombatTargeting.pick(ORIGIN, LOOK, list, 10, CONE), 2)
end

tests["Ziele außerhalb des Kegels und hinter der Figur zählen nicht"] = function()
	local behind = candidate(1, 0, 4)
	local side = candidate(2, 6, 0) -- 90 Grad zur Seite
	local ahead = candidate(3, 0, -8)
	Expect.equal(CombatTargeting.pick(ORIGIN, LOOK, { behind, side, ahead }, 12, CONE), 3)
	Expect.isNil(CombatTargeting.pick(ORIGIN, LOOK, { behind, side }, 12, CONE))
end

tests["Kegelgrenze: 30 Grad gelten noch, 31 Grad nicht"] = function()
	local function at(degrees: number, id: number): CombatTargeting.Candidate
		local rad = math.rad(degrees)
		return candidate(id, math.sin(rad) * 6, -math.cos(rad) * 6)
	end
	Expect.equal(CombatTargeting.pick(ORIGIN, LOOK, { at(30, 1) }, 10, CONE), 1, "30 Grad")
	Expect.isNil(CombatTargeting.pick(ORIGIN, LOOK, { at(31, 1) }, 10, CONE), "31 Grad")
end

tests["Reichweite zählt ab Körperrand"] = function()
	-- Mittelpunkt 12 Studs entfernt, Radius 2 -> Rand 10 Studs
	local list = { candidate(1, 0, -12) }
	Expect.equal(CombatTargeting.pick(ORIGIN, LOOK, list, 10, CONE), 1, "genau Reichweite")
	Expect.isNil(CombatTargeting.pick(ORIGIN, LOOK, list, 9.9, CONE), "knapp außerhalb")
end

tests["Gleicher Abstand: kleinere Id gewinnt; Blickhöhe wird ignoriert"] = function()
	local list = { candidate(7, 1, -6), candidate(4, -1, -6) }
	Expect.equal(CombatTargeting.pick(ORIGIN, LOOK, list, 10, CONE), 4, "stabile Wahl")
	Expect.equal(
		CombatTargeting.pick(ORIGIN, Vector3.new(0, -0.8, -1), { candidate(1, 0, -6) }, 10, CONE),
		1,
		"Blick nach unten"
	)
end

return tests

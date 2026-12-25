--!strict
-- Tests für ReplicatedStorage.Shared.PathRules (T-0062): Wege, Sprung und Aufgeben der Gegner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local PathRules = require(ReplicatedStorage.Shared.PathRules)

local tests: { [string]: () -> () } = {}

local function raw(): any
	local data = require(ReplicatedStorage.Data.balance.encounters) :: any
	return table.clone(data.movement.pathing)
end

local function config(): PathRules.Config
	return assert(PathRules.load(raw()))
end

tests["load: echte Daten gültig; fehlender Wert wird gemeldet; Sprung reicht für zwei Stufen"] = function()
	local c = config()
	local world = require(ReplicatedStorage.Data.balance.world) :: any
	Expect.equal(c.jumpHeightStuds >= 2 * world.stepHeight, true, "zwei Blockstufen")
	local broken = raw()
	broken.repathSeconds = nil
	Expect.contains(select(2, PathRules.load(broken)), "repathSeconds")
end

tests["wantsPath: nur bei versperrtem Weg oder Feststecken"] = function()
	local c = config()
	local state = PathRules.newState()
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, false, 100, 0), false, "frei")
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, true, 100, 0), true, "versperrt")
	state.stuck = true
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, false, 100, 0), true, "steckt fest")
end

tests["wantsPath: Abkühlzeit, Obergrenze und laufende Suche"] = function()
	local c = config()
	local state = PathRules.newState()
	state.requestedAt = 100
	local early = 100 + c.repathSeconds - 0.1
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, true, early, 0), false, "Abkühlzeit")
	local later = 100 + c.repathSeconds
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, true, later, 0), true)
	Expect.equal(
		PathRules.wantsPath(c, state, Vector3.zero, true, later, c.maxConcurrent),
		false,
		"Obergrenze"
	)
	state.computing = true
	Expect.equal(PathRules.wantsPath(c, state, Vector3.zero, true, later, 0), false, "läuft")
end

tests["wantsPath: gültiger Weg wird erst bei bewegtem Ziel erneuert"] = function()
	local c = config()
	local state = PathRules.newState()
	state.waypoints = { { position = Vector3.zero, jump = false } }
	state.goal = Vector3.zero
	Expect.equal(PathRules.wantsPath(c, state, Vector3.new(1, 0, 0), true, 100, 0), false)
	local moved = Vector3.new(c.goalMovedStuds + 1, 0, 0)
	Expect.equal(PathRules.wantsPath(c, state, moved, true, 100, 0), true)
end

tests["dropsPath: freier Strahl verwirft den Weg, außer beim Feststecken"] = function()
	local state = PathRules.newState()
	Expect.equal(PathRules.dropsPath(state, false), true)
	Expect.equal(PathRules.dropsPath(state, true), false)
	state.forced = true
	Expect.equal(PathRules.dropsPath(state, false), false, "Graben")
end

tests["observe: Feststecken nach der Messzeit erkannt"] = function()
	local c = config()
	local state = PathRules.newState()
	PathRules.observe(c, state, Vector3.zero, 10)
	Expect.equal(state.stuck, false)
	PathRules.observe(c, state, Vector3.zero, 10 + c.stuckSeconds)
	Expect.equal(state.stuck, true)
	PathRules.observe(c, state, Vector3.new(5, 0, 0), 10 + 2 * c.stuckSeconds)
	Expect.equal(state.stuck, false, "bewegt sich wieder")
end

tests["shouldGiveUp: ohne Fortschritt; Bewegung setzt die Uhr zurück"] = function()
	local c = config()
	local state = PathRules.newState()
	PathRules.observe(c, state, Vector3.zero, 0)
	Expect.equal(PathRules.shouldGiveUp(state, c.giveUpSeconds - 0.1, c.giveUpSeconds), false)
	Expect.equal(PathRules.shouldGiveUp(state, c.giveUpSeconds, c.giveUpSeconds), true)
	PathRules.observe(c, state, Vector3.new(c.progressStuds, 0, 0), 4)
	Expect.equal(PathRules.shouldGiveUp(state, c.giveUpSeconds, c.giveUpSeconds), false)
end

tests["shouldGiveUp: kein Weg zum Ziel, auch wenn der Gegner sich bewegt"] = function()
	local state = PathRules.newState()
	state.noPathSince = 10
	Expect.equal(PathRules.shouldGiveUp(state, 14.9, 5), false)
	Expect.equal(PathRules.shouldGiveUp(state, 15, 5), true)
end

tests["hold: verwirft Weg und Uhren, alte Ergebnisse verfallen, Abkühlzeit bleibt"] = function()
	local state = PathRules.newState()
	state.noPathSince = 1
	state.progressAt = 1
	state.requestedAt = 7
	state.waypoints = {}
	PathRules.hold(state)
	Expect.equal(state.waypoints, nil)
	Expect.equal(state.token, 1)
	Expect.equal(state.requestedAt, 7)
	Expect.equal(PathRules.shouldGiveUp(state, 1000, 5), false)
end

tests["chaseLimit: dasselbe unerreichbare Ziel wird schneller aufgegeben"] = function()
	local c = config()
	Expect.equal(PathRules.chaseLimit(c, false), c.giveUpSeconds)
	Expect.equal(PathRules.chaseLimit(c, true), c.retryGiveUpSeconds)
end

tests["waypoint: erreichte Punkte überspringen, höher liegende nicht"] = function()
	local c = config()
	local state = PathRules.newState()
	state.waypoints = {
		{ position = Vector3.new(1, 0, 0), jump = false },
		{ position = Vector3.new(1, 3, 0), jump = true },
	}
	state.index = 1
	local point = PathRules.waypoint(c, state, Vector3.zero)
	Expect.equal(point and point.position.Y, 3, "Kante bleibt Ziel")
	Expect.equal(PathRules.waypoint(c, state, Vector3.new(1, 3, 0)), nil, "Weg zu Ende")
	Expect.equal(state.waypoints, nil)
end

tests["needsJump: nah an einer Kante, nicht in der Abkühlzeit"] = function()
	local c = config()
	local state = PathRules.newState()
	local ledge = { position = Vector3.new(3, 3, 0), jump = false }
	Expect.equal(PathRules.needsJump(c, state, ledge, Vector3.zero, 10), true)
	local far = { position = Vector3.new(c.jumpTriggerStuds + 1, 3, 0), jump = true }
	Expect.equal(PathRules.needsJump(c, state, far, Vector3.zero, 10), false, "noch weit")
	local flat = { position = Vector3.new(3, 0, 0), jump = false }
	Expect.equal(PathRules.needsJump(c, state, flat, Vector3.zero, 10), false, "eben")
	state.jumpAt = 10
	Expect.equal(PathRules.needsJump(c, state, ledge, Vector3.zero, 10.5), false, "Abkühlzeit")
end

tests["jumpVelocity: Wurfformel"] = function()
	Expect.equal(PathRules.jumpVelocity(8, 100), 40)
	Expect.equal(PathRules.jumpVelocity(-1, 100), 0)
end

return tests

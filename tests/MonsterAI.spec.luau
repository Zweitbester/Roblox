--!strict
-- Tests für ReplicatedStorage.Shared.MonsterAI (T-0018): Zustandsautomat der Gegner.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local MonsterAI = require(ReplicatedStorage.Shared.MonsterAI)

local tests: { [string]: () -> () } = {}

local config: MonsterAI.Config = {
	aggroRange = 20,
	attackRange = 6,
	leashDistance = 45,
	attackIntervalSeconds = 1.5,
	returnReachedDistance = 3,
}

local function input(overrides: { [string]: any }): MonsterAI.Input
	local base: any = {
		state = "idle",
		targetDistance = nil,
		provoked = false,
		distanceFromHome = 0,
		now = 10,
		lastStrikeAt = nil,
	}
	for key, value in overrides do
		base[key] = value
	end
	return base
end

tests["idle: ohne Ziel oder außerhalb der Aggro-Reichweite bleibt der Gegner ruhig"] = function()
	local none = MonsterAI.step(config, input({}))
	Expect.equal(none.state, "idle")
	Expect.equal(none.action, "none")
	local far = MonsterAI.step(config, input({ targetDistance = 20.01 }))
	Expect.equal(far.state, "idle", "knapp außerhalb")
end

tests["idle: Ziel in Aggro-Reichweite -> verfolgen; nah genug -> angreifen"] = function()
	local chase = MonsterAI.step(config, input({ targetDistance = 20 }))
	Expect.equal(chase.state, "chase", "genau Aggro-Reichweite")
	Expect.equal(chase.action, "moveToTarget")
	local strike = MonsterAI.step(config, input({ targetDistance = 5 }))
	Expect.equal(strike.state, "attack")
	Expect.equal(strike.action, "strike")
end

tests["idle: getroffen (provoziert) -> verfolgen, auch außerhalb der Aggro-Reichweite"] = function()
	local out = MonsterAI.step(config, input({ targetDistance = 30, provoked = true }))
	Expect.equal(out.state, "chase")
end

tests["attack: Schlag nur nach Ablauf des Angriffsabstands"] = function()
	local wait = MonsterAI.step(
		config,
		input({ state = "attack", targetDistance = 3, now = 11.4, lastStrikeAt = 10 })
	)
	Expect.equal(wait.state, "attack")
	Expect.equal(wait.action, "none", "zu früh")
	local ready = MonsterAI.step(
		config,
		input({ state = "attack", targetDistance = 3, now = 11.5, lastStrikeAt = 10 })
	)
	Expect.equal(ready.action, "strike", "genau 1,5 s")
end

tests["attack: Ziel weicht aus -> wieder verfolgen"] = function()
	local out = MonsterAI.step(config, input({ state = "attack", targetDistance = 6.5 }))
	Expect.equal(out.state, "chase")
	Expect.equal(out.action, "moveToTarget")
end

tests["chase: Ziel verloren oder Leine überschritten -> zurück nach Hause"] = function()
	local lost = MonsterAI.step(config, input({ state = "chase", targetDistance = nil }))
	Expect.equal(lost.state, "return", "Ziel weg")
	Expect.equal(lost.action, "moveHome")
	local leash = MonsterAI.step(
		config,
		input({ state = "chase", targetDistance = 10, distanceFromHome = 45.01 })
	)
	Expect.equal(leash.state, "return", "Leine")
	local inside = MonsterAI.step(
		config,
		input({ state = "chase", targetDistance = 10, distanceFromHome = 45 })
	)
	Expect.equal(inside.state, "chase", "genau auf der Leine")
end

tests["return: ignoriert Ziele bis zur Ankunft, dann idle"] = function()
	local walking = MonsterAI.step(
		config,
		input({ state = "return", targetDistance = 2, distanceFromHome = 10 })
	)
	Expect.equal(walking.state, "return", "Ziel wird ignoriert")
	Expect.equal(walking.action, "moveHome")
	local arrived = MonsterAI.step(config, input({ state = "return", distanceFromHome = 3 }))
	Expect.equal(arrived.state, "idle", "angekommen")
	Expect.equal(arrived.action, "none")
end

return tests

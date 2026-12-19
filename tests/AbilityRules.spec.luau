--!strict
-- Tests für ReplicatedStorage.Shared.AbilityRules (T-0027): Abklingzeit, Zauberzeit, Unterbrechen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AbilityRules = require(ReplicatedStorage.Shared.AbilityRules)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function always(): boolean
	return true
end

tests["Abklingzeit: nach der Wirkung gesperrt bis now + cooldown"] = function()
	local state = AbilityRules.newState(0)
	Expect.truthy(AbilityRules.isReady(state, 0), "am Anfang bereit")
	AbilityRules.resolve(state, 10, 5)
	Expect.equal(AbilityRules.isReady(state, 14.9), false, "noch Abklingzeit")
	Expect.truthy(AbilityRules.isReady(state, 15), "bereit")
end

tests["startCast: Zauber sind unterbrechbar, Vorwarnungen nicht, Elite und Bosse nie"] = function()
	local spell = AbilityRules.startCast("mend", 1.2, true, false, 10)
	Expect.near(spell.resolveAt, 11.2, 1e-9)
	Expect.truthy(spell.interruptible, "Zauber")
	Expect.equal(
		AbilityRules.startCast("leap", 0.6, false, false, 10).interruptible,
		false,
		"Vorwarnung"
	)
	Expect.equal(
		AbilityRules.startCast("mend", 1.2, true, true, 10).interruptible,
		false,
		"Elite/Boss"
	)
	Expect.equal(AbilityRules.isDue(spell, 11.1), false)
	Expect.truthy(AbilityRules.isDue(spell, 11.2), "fällig")
end

tests["interrupt: sperrt lockSeconds, danach läuft die Abklingzeit"] = function()
	local state = AbilityRules.newState(0)
	local cast = AbilityRules.startCast("mend", 1.2, true, false, 10)
	Expect.truthy(AbilityRules.interrupt(cast, state, 8, 3, 10.5), "unterbrochen")
	Expect.equal(AbilityRules.isReady(state, 13.4), false, "gesperrt")
	Expect.equal(AbilityRules.isReady(state, 13.5 + 7.9), false, "Abklingzeit danach")
	Expect.truthy(AbilityRules.isReady(state, 13.5 + 8), "wieder bereit")
end

tests["interrupt: nicht nach Ablauf, nicht bei Vorwarnung, nicht ohne Cast"] = function()
	local state = AbilityRules.newState(0)
	local spell = AbilityRules.startCast("mend", 1.2, true, false, 10)
	Expect.equal(AbilityRules.interrupt(spell, state, 8, 3, 11.2), false, "zu spät")
	local telegraph = AbilityRules.startCast("leap", 0.6, false, false, 10)
	Expect.equal(AbilityRules.interrupt(telegraph, state, 8, 3, 10.1), false, "Vorwarnung")
	Expect.equal(AbilityRules.interrupt(nil, state, 8, 3, 10.1), false, "kein Cast")
	Expect.truthy(AbilityRules.isReady(state, 10.1), "Zustand unverändert")
end

tests["pick: erste bereite und passende Fähigkeit in der Reihenfolge"] = function()
	local states = { a = AbilityRules.newState(0), b = AbilityRules.newState(0) }
	local ids = { "a", "b" }
	Expect.equal(AbilityRules.pick(ids, states, 1, always), "a")
	AbilityRules.resolve(states.a, 10, 1)
	Expect.equal(AbilityRules.pick(ids, states, 2, always), "b", "a hat Abklingzeit")
	local onlyA = function(id: string): boolean
		return id == "a"
	end
	Expect.isNil(AbilityRules.pick(ids, states, 2, onlyA), "a nicht bereit, b nicht passend")
end

return tests

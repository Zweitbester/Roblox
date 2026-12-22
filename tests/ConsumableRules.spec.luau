--!strict
-- Tests für ReplicatedStorage.Shared.ConsumableRules (T-0055) mit den echten Daten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local ConsumableRules = require(ReplicatedStorage.Shared.ConsumableRules)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local NOW = 1000

local function config(): ConsumableRules.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("consumables")
	local raw = CharacterTestData.deepCopy(require(module :: ModuleScript))
	local loaded, err = ConsumableRules.load(raw)
	return assert(loaded, err)
end

local function request(overrides: { [string]: any }?): ConsumableRules.Request
	local base: any = {
		kind = "potion",
		id = "heal",
		itemLevel = 5,
		owned = 1,
		alive = true,
		playerLevel = 10,
		current = 100,
		max = 200,
		now = NOW,
	}
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

local function code(overrides: { [string]: any }): string
	local _, result = ConsumableRules.check(config(), request(overrides))
	return result
end

tests["Heiltrank: 35 % der max. LP, 30 s, Gruppe heal"] = function()
	local plan = assert(ConsumableRules.check(config(), request()))
	Expect.equal(plan.effect, "heal")
	Expect.equal(plan.group, "heal")
	Expect.equal(plan.cooldownSeconds, 30)
	Expect.equal(plan.amount, 70)
end

tests["Manatrank: Anteil des max. Manas, Heilfluch wirkt nicht"] = function()
	local plan =
		assert(ConsumableRules.check(config(), request({ id = "mana", healingFactor = 0.5 })))
	Expect.equal(plan.effect, "mana")
	Expect.equal(plan.group, "mana")
	Expect.equal(plan.amount, 80)
end

tests["Heilfluch senkt die Heilung"] = function()
	local plan = assert(ConsumableRules.check(config(), request({ healingFactor = 0.5 })))
	Expect.equal(plan.amount, 35)
end

tests["Veraltet: unter Spielerstufe − 10 wirkt der Trank halb"] = function()
	local fresh = assert(ConsumableRules.check(config(), request({ playerLevel = 15 })))
	local stale = assert(ConsumableRules.check(config(), request({ playerLevel = 16 })))
	Expect.equal(fresh.amount, 70)
	Expect.equal(stale.amount, 35)
end

tests["Ablehnungen mit Code"] = function()
	Expect.equal(code({ owned = 0 }), "notOwned")
	Expect.equal(code({ alive = false }), "dead")
	Expect.equal(code({ cooldownEndsAt = NOW + 1 }), "cooldown")
	Expect.equal(code({ cooldownEndsAt = NOW }), "ok")
	Expect.equal(code({ current = 200 }), "fullHealth")
	Expect.equal(code({ current = 199.5 }), "fullHealth")
	Expect.equal(code({ id = "mana", current = 200 }), "fullMana")
end

tests["Nicht beschriebene Verbrauchsgüter: notUsable"] = function()
	for _, id in { "stamina", "antidote", "unbekannt" } do
		Expect.equal(code({ id = id }), "notUsable", id)
	end
	Expect.equal(code({ kind = "oil", id = "oilI" }), "notUsable")
end

return tests

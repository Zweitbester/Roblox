--!strict
-- Tests für ReplicatedStorage.Shared.RateLimiter (Gateway-Rate-Limit, T-0016). Zeit als Zahl (Fake-Zeit).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)

local tests: { [string]: () -> () } = {}

tests["burst Aufrufe sofort, danach abgelehnt"] = function()
	local limiter = RateLimiter.new(3, 1)
	for call = 1, 3 do
		Expect.truthy(RateLimiter.allow(limiter, "a", 100), "Aufruf " .. call)
	end
	Expect.equal(RateLimiter.allow(limiter, "a", 100), false, "vierter Aufruf")
end

tests["füllt sich mit perSecond wieder auf, höchstens bis burst"] = function()
	local limiter = RateLimiter.new(2, 2)
	RateLimiter.allow(limiter, "a", 0)
	RateLimiter.allow(limiter, "a", 0)
	Expect.equal(RateLimiter.allow(limiter, "a", 0.25), false, "nach 0,25 s erst ein halber Aufruf")
	Expect.truthy(RateLimiter.allow(limiter, "a", 0.5), "nach 0,5 s wieder einer")
	-- Lange Pause: nicht mehr als burst.
	Expect.truthy(RateLimiter.allow(limiter, "a", 1000), "nach Pause 1")
	Expect.truthy(RateLimiter.allow(limiter, "a", 1000), "nach Pause 2")
	Expect.equal(RateLimiter.allow(limiter, "a", 1000), false, "nach Pause 3 über burst")
end

tests["Schlüssel sind getrennt, forget setzt zurück"] = function()
	local limiter = RateLimiter.new(1, 0.1)
	Expect.truthy(RateLimiter.allow(limiter, "a", 0), "a erster")
	Expect.truthy(RateLimiter.allow(limiter, "b", 0), "b unabhängig von a")
	Expect.equal(RateLimiter.allow(limiter, "a", 0), false, "a zweiter")
	RateLimiter.forget(limiter, "a")
	Expect.truthy(RateLimiter.allow(limiter, "a", 0), "a nach forget")
end

tests["rückwärts laufende Uhr füllt nichts auf"] = function()
	local limiter = RateLimiter.new(1, 1)
	Expect.truthy(RateLimiter.allow(limiter, "a", 50), "erster")
	Expect.equal(RateLimiter.allow(limiter, "a", 10), false, "Zeit zurück")
	Expect.equal(RateLimiter.allow(limiter, "a", 50.5), false, "noch nicht wieder voll")
	Expect.truthy(RateLimiter.allow(limiter, "a", 51), "nach 1 s ab dem letzten Stand")
end

return tests

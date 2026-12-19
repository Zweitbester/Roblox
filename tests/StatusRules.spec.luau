--!strict
-- Tests für ReplicatedStorage.Shared.StatusRules (T-0033): Statuswirkungen auf Zeit für Spieler und Gegner
-- (Stapeln, Ablauf, Reinigung, Schutz vor dem tödlichen Treffer, Spott- und Schwächungsdauer).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local StatusRules = require(ReplicatedStorage.Shared.StatusRules)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9

tests["apply/get: Wirkung gilt bis zum Ablauf, danach 0"] = function()
	local store = StatusRules.newStore()
	Expect.equal(StatusRules.get(store, "weaken", 0), 0, "ohne Eintrag")
	Expect.equal(StatusRules.apply(store, "weaken", 0.15, 8, 100), true, "gesetzt")
	Expect.near(StatusRules.get(store, "weaken", 100), 0.15, EPSILON, "sofort")
	Expect.near(StatusRules.get(store, "weaken", 107.9), 0.15, EPSILON, "kurz vor Ablauf")
	Expect.equal(StatusRules.get(store, "weaken", 108), 0, "genau beim Ablauf")
	Expect.equal(StatusRules.isActive(store, "weaken", 107), true, "aktiv")
	Expect.equal(StatusRules.isActive(store, "weaken", 109), false, "abgelaufen")
	Expect.near(StatusRules.remaining(store, "weaken", 103), 5, EPSILON, "Restdauer")
	Expect.equal(StatusRules.remaining(store, "weaken", 120), 0, "Restdauer nach Ablauf")
end

tests["apply: ungültige Werte werden ignoriert"] = function()
	local store = StatusRules.newStore()
	Expect.equal(StatusRules.apply(store, "haste", 0, 5, 0), false, "Stärke 0")
	Expect.equal(StatusRules.apply(store, "haste", -0.1, 5, 0), false, "negativ")
	Expect.equal(StatusRules.apply(store, "haste", 0.2, 0, 0), false, "Dauer 0")
	Expect.equal(StatusRules.apply(store, "haste", 0.2, -3, 0), false, "Dauer negativ")
	Expect.equal(StatusRules.apply(store, "haste", 0 / 0, 5, 0), false, "NaN")
	Expect.equal(StatusRules.apply(store, "haste", 0.2, math.huge, 0), false, "unendliche Dauer")
	Expect.isNil(next(store), "nichts gespeichert")
end

tests["apply: gleiche Wirkung stapelt nicht, die stärkere gewinnt, die Dauer reicht bis zum späteren Ablauf"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "lifesteal", 0.08, 8, 0)
	StatusRules.apply(store, "lifesteal", 0.05, 20, 1) -- schwächer, aber länger
	Expect.near(StatusRules.get(store, "lifesteal", 2), 0.08, EPSILON, "Stärke bleibt")
	Expect.near(StatusRules.remaining(store, "lifesteal", 2), 19, EPSILON, "Dauer verlängert")
	StatusRules.apply(store, "lifesteal", 0.2, 2, 3) -- stärker, aber kürzer
	Expect.near(StatusRules.get(store, "lifesteal", 4), 0.2, EPSILON, "Stärke steigt")
	Expect.near(StatusRules.remaining(store, "lifesteal", 4), 17, EPSILON, "Dauer nicht verkürzt")
end

tests["apply: abgelaufene Wirkung wird ersetzt statt verrechnet"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "vulnerable", 0.5, 2, 0)
	StatusRules.apply(store, "vulnerable", 0.1, 3, 10)
	Expect.near(StatusRules.get(store, "vulnerable", 11), 0.1, EPSILON, "neue, schwächere Wirkung")
end

tests["Arten sind unabhängig voneinander"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "weaken", 0.2, 5, 0)
	StatusRules.apply(store, "haste", 0.3, 5, 0)
	Expect.near(StatusRules.get(store, "weaken", 1), 0.2, EPSILON, "Schwäche")
	Expect.near(StatusRules.get(store, "haste", 1), 0.3, EPSILON, "Tempo")
	Expect.equal(StatusRules.get(store, "critBonus", 1), 0, "nicht gesetzt")
	Expect.equal(StatusRules.remove(store, "weaken"), true, "entfernt")
	Expect.equal(StatusRules.remove(store, "weaken"), false, "zweites Mal nichts")
	Expect.near(StatusRules.get(store, "haste", 1), 0.3, EPSILON, "Tempo bleibt")
end

tests["cleanse: entfernt nur schädliche Wirkungen und zählt die aktiven"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "weaken", 0.2, 5, 0)
	StatusRules.apply(store, "vulnerable", 0.15, 5, 0)
	StatusRules.apply(store, "lifesteal", 0.08, 5, 0)
	StatusRules.apply(store, "hidden", 1, 5, 0)
	Expect.equal(StatusRules.cleanse(store, 1), 2, "zwei schädliche aktiv")
	Expect.equal(StatusRules.get(store, "weaken", 1), 0, "Schwäche weg")
	Expect.equal(StatusRules.get(store, "vulnerable", 1), 0, "Verwundbarkeit weg")
	Expect.near(StatusRules.get(store, "lifesteal", 1), 0.08, EPSILON, "Lebensraub bleibt")
	Expect.equal(StatusRules.isActive(store, "hidden", 1), true, "verborgen bleibt")
	Expect.equal(StatusRules.cleanse(store, 1), 0, "nichts mehr zu entfernen")
end

tests["prune und clear räumen auf"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "haste", 0.2, 1, 0)
	StatusRules.apply(store, "weaken", 0.2, 10, 0)
	StatusRules.prune(store, 5)
	Expect.isNil(store.haste, "abgelaufen entfernt")
	Expect.truthy(store.weaken, "aktiv bleibt")
	StatusRules.clear(store)
	Expect.isNil(next(store), "leer")
end

tests["surviveLethal: tödlicher Treffer lässt 1 LP und verbraucht den Schutz"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "ward", 1, 10, 0)
	local damage, used = StatusRules.surviveLethal(store, 1, 30, 100)
	Expect.equal(damage, 30, "nicht tödlich: unverändert")
	Expect.equal(used, false, "nicht verbraucht")
	Expect.equal(StatusRules.isActive(store, "ward", 1), true, "Schutz bleibt")

	damage, used = StatusRules.surviveLethal(store, 1, 100, 100)
	Expect.equal(damage, 99, "genau tödlich: 1 LP bleibt")
	Expect.equal(used, true, "verbraucht")
	Expect.equal(StatusRules.isActive(store, "ward", 1), false, "Schutz weg")

	damage, used = StatusRules.surviveLethal(store, 1, 500, 100)
	Expect.equal(damage, 500, "ohne Schutz")
	Expect.equal(used, false, "nichts verbraucht")
end

tests["surviveLethal: abgelaufener Schutz wirkt nicht"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "ward", 1, 5, 0)
	local damage, used = StatusRules.surviveLethal(store, 6, 200, 100)
	Expect.equal(damage, 200, "unverändert")
	Expect.equal(used, false, "nicht verbraucht")
end

tests["surviveLethal: bei 1 LP und tödlichem Treffer bleibt der Schaden 0"] = function()
	local store = StatusRules.newStore()
	StatusRules.apply(store, "ward", 1, 5, 0)
	local damage, used = StatusRules.surviveLethal(store, 1, 10, 1)
	Expect.equal(damage, 0, "kein weiterer Schaden")
	Expect.equal(used, true, "verbraucht")
end

tests["incomingMultiplier und outgoingMultiplier"] = function()
	local store = StatusRules.newStore()
	Expect.equal(StatusRules.incomingMultiplier(store, 0), 1, "ohne Wirkung")
	Expect.equal(StatusRules.outgoingMultiplier(store, 0), 1, "ohne Wirkung")
	StatusRules.apply(store, "vulnerable", 0.15, 5, 0)
	StatusRules.apply(store, "weaken", 0.3, 5, 0)
	Expect.near(StatusRules.incomingMultiplier(store, 1), 1.15, EPSILON, "Amoklauf-Nachteil")
	Expect.near(StatusRules.outgoingMultiplier(store, 1), 0.7, EPSILON, "Schwäche")
	Expect.equal(StatusRules.incomingMultiplier(store, 6), 1, "abgelaufen")
	StatusRules.apply(store, "weaken", 1, 5, 10)
	Expect.equal(StatusRules.outgoingMultiplier(store, 11), 0, "nie unter 0")
end

tests["tauntSeconds: Bosse nehmen nur den Anteil der Dauer (Herausfordern 4 s, Faktor 0,5)"] = function()
	Expect.equal(StatusRules.tauntSeconds(4, 0.5, false), 4, "normal")
	Expect.equal(StatusRules.tauntSeconds(4, 0.5, true), 2, "Boss")
	Expect.equal(StatusRules.tauntSeconds(4, nil, true), 4, "ohne Faktor")
end

tests["debuffValue: Bosse nehmen nur den Anteil der Stärke (Misston 15 %, Faktor 0,5)"] = function()
	Expect.near(StatusRules.debuffValue(0.15, false, 0.5), 0.15, EPSILON, "normal")
	Expect.near(StatusRules.debuffValue(0.15, true, 0.5), 0.075, EPSILON, "Boss")
end

tests["Arten: Spieler- und Gegnerarten sind benannt"] = function()
	for _, kind in { "lifesteal", "critBonus", "haste", "weaken", "vulnerable", "hidden", "ward" } do
		Expect.truthy(StatusRules.PLAYER_KINDS[kind], kind .. " ist eine Spielerart")
	end
	for _, kind in { "weaken", "attackSlow", "blind" } do
		Expect.truthy(StatusRules.MONSTER_KINDS[kind], kind .. " ist eine Gegnerart")
	end
	Expect.isNil(StatusRules.PLAYER_KINDS.gibtEsNicht, "unbekannt")
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.CraftSession (T-0029): Ablauf der Schläge, Wertung M auf dem Server,
-- Abweisung manipulierter Anfragen (falsche Reihenfolge, Zeitlupe, Wiederholung), Ruhiger Modus, Verfall.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local CraftSession = require(ReplicatedStorage.Shared.CraftSession)
local CraftTestData = require(script.Parent.CraftTestData)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local items = CraftTestData.items()
local config = CraftTestData.config(items)
local recipe = assert(config.recipes["heavy.chest.t1.1"], "Rezept")

local PING = 0.04
local START = 100
local SAFE_REACTION_MS = 50

local function newSession(calm: boolean): CraftSession.Session
	return CraftSession.new(config, recipe, {
		id = 1,
		stationId = "schmied.esse",
		calm = calm,
		seed = 12345,
		now = START,
		catalystId = nil,
	})
end

-- Zeitpunkt (ms), an dem der Zeiger in der Zielzone steht (erster Hinweg, sonst Rückweg).
local function perfectPressMs(session: CraftSession.Session): number
	local zone = CraftSession.currentZone(config, session)
	local p = session.params.pendulumSeconds
	local t = zone * p
	if t * 1000 < config.minReactionMs + SAFE_REACTION_MS then
		t = (2 - zone) * p
	end
	return math.floor(t * 1000)
end

-- Spielt einen ehrlichen Schlag; liefert (Uhr danach, angenommen, Code, Ergebnis).
local function playHonest(
	session: CraftSession.Session,
	now: number,
	pressMs: number
): (number, boolean, string, CraftSession.RoundResult?)
	local at = now + pressMs / 1000 + PING * 2
	local ok, code, detail =
		CraftSession.submitRound(config, session, session.nextRound, pressMs, 1, at, PING)
	return at, ok, code, detail
end

tests["Sitzung: Start mit fünf Schlägen, Verfall nach 60 s, Seed bestimmt die Zonen"] = function()
	local s = newSession(false)
	Expect.equal(s.nextRound, 1, "erster Schlag")
	Expect.equal(s.params.strikes, 5, "fünf Schläge")
	Expect.equal(s.expiresAt, START + 60, "Verfall")
	Expect.equal(CraftSession.isExpired(s, START + 60), false, "gerade noch")
	Expect.equal(CraftSession.isExpired(s, START + 61), true, "verfallen")
	local other = newSession(false)
	Expect.equal(
		CraftSession.currentZone(config, s),
		CraftSession.currentZone(config, other),
		"gleicher Seed, gleiche Zone"
	)
end

tests["Sitzung: fünf perfekte Schläge ergeben M = 100 und danach ist die Sitzung zu"] = function()
	local s = newSession(false)
	local now = START
	local last: CraftSession.RoundResult? = nil
	for round = 1, 5 do
		local ok: boolean, code: string, detail: CraftSession.RoundResult?
		now, ok, code, detail = playHonest(s, now, perfectPressMs(s))
		Expect.truthy(ok, "Schlag " .. round .. ": " .. code)
		Expect.equal((detail :: CraftSession.RoundResult).judgement.hit, "core", "Kern " .. round)
		last = detail
	end
	Expect.equal(CraftSession.score(config, s), 100, "M")
	Expect.equal((last :: CraftSession.RoundResult).done, true, "fertig")
	Expect.isNil((last :: CraftSession.RoundResult).nextZone, "keine weitere Zone")
	local ok, code = CraftSession.submitRound(config, s, 6, 800, 1, now + 1, PING)
	Expect.equal(ok, false, "danach nichts mehr")
	Expect.equal(code, "noSession", "Code")
end

tests["Sitzung: die Antwort enthält die Zone des nächsten Schlags (gleich der aus dem Seed)"] = function()
	local s = newSession(false)
	local _clock, ok, _code, detail = playHonest(s, START, perfectPressMs(s))
	Expect.truthy(ok, "angenommen")
	local result = detail :: CraftSession.RoundResult
	Expect.equal(result.nextZone, CraftSession.currentZone(config, s), "nächste Zone")
	Expect.equal(
		result.nextZone,
		CraftRules.zoneCenter(config, s.seed, 2, s.params.zoneWidth),
		"Seed"
	)
end

tests["Manipulation: falsche Schlagnummer (überspringen oder wiederholen) wird abgewiesen, Zustand bleibt"] = function()
	local s = newSession(false)
	local ok, code = CraftSession.submitRound(config, s, 3, 800, 1, START + 1, PING)
	Expect.equal(ok, false, "überspringen")
	Expect.equal(code, "badRound", "Code")
	Expect.equal(s.nextRound, 1, "Zähler unverändert")
	Expect.equal(#s.points, 0, "keine Punkte")
	local _, firstOk = playHonest(s, START, perfectPressMs(s))
	Expect.truthy(firstOk, "Schlag 1")
	local again, againCode = CraftSession.submitRound(config, s, 1, 800, 1, START + 5, PING)
	Expect.equal(again, false, "wiederholen")
	Expect.equal(againCode, "badRound", "Code Wiederholung")
	Expect.equal(#s.points, 1, "nur ein Schlag gewertet")
end

tests["Manipulation: Zeitlupe (Schlag kurz gemeldet, 10 s Serverzeit) zählt 0 Punkte"] = function()
	local s = newSession(false)
	local pressMs = perfectPressMs(s)
	local ok, code, detail = CraftSession.submitRound(config, s, 1, pressMs, 1, START + 10, PING)
	Expect.truthy(ok, "angenommen: " .. code)
	local result = detail :: CraftSession.RoundResult
	Expect.equal(result.judgement.points, 0, "0 Punkte")
	Expect.equal(result.judgement.reason, "timing", "Grund")
	Expect.equal(s.implausible, 1, "als auffällig gezählt")
	Expect.equal(CraftSession.score(config, s), 0, "M bleibt 0")
end

tests["Manipulation: zu schnelle Reaktion und zu viele Eingaben bringen keine Punkte"] = function()
	local s = newSession(false)
	local ok, _, detail = CraftSession.submitRound(config, s, 1, 40, 1, START + 0.1, PING)
	Expect.truthy(ok, "angenommen")
	Expect.equal((detail :: CraftSession.RoundResult).judgement.points, 0, "zu schnell")
	local pressMs = perfectPressMs(s)
	local ok2, _, detail2 =
		CraftSession.submitRound(config, s, 2, pressMs, 500, START + 0.1 + pressMs / 1000, PING)
	Expect.truthy(ok2, "angenommen")
	Expect.equal((detail2 :: CraftSession.RoundResult).judgement.points, 0, "zu viele Eingaben")
	Expect.equal(CraftSession.score(config, s), 0, "M")
end

tests["Manipulation: M ist immer die Summe der Serverwertungen, fehlende Schläge zählen 0"] = function()
	local s = newSession(false)
	local now = START
	for _ = 1, 3 do
		now = playHonest(s, now, perfectPressMs(s))
	end
	Expect.equal(CraftSession.score(config, s), 60, "3 × 20")
	Expect.equal(#s.points, 3, "gewertete Schläge")
	Expect.truthy(CraftSession.score(config, s) <= 100, "Obergrenze")
end

tests["Sitzung: nach Verfall wird kein Schlag mehr angenommen"] = function()
	local s = newSession(false)
	local ok, code = CraftSession.submitRound(config, s, 1, 800, 1, START + 61, PING)
	Expect.equal(ok, false, "abgewiesen")
	Expect.equal(code, "expired", "Code")
	Expect.equal(#s.points, 0, "nichts gewertet")
end

tests["Sitzung: ohne Eingabe läuft der Schlag aus und zählt 0 (plausibel nur zur Schlagdauer)"] = function()
	local s = newSession(false)
	local ok, _, detail =
		CraftSession.submitRound(config, s, 1, nil, 0, START + s.params.roundSeconds + PING, PING)
	Expect.truthy(ok, "angenommen")
	local result = detail :: CraftSession.RoundResult
	Expect.equal(result.judgement.points, 0, "0 Punkte")
	Expect.equal(result.judgement.plausible, true, "plausibel")
end

tests["Ruhiger Modus: M ist fest 40, kein Schlag möglich, Abschluss erst nach der Dauer"] = function()
	local s = newSession(true)
	Expect.equal(CraftSession.score(config, s), config.calmScore, "M = 40")
	local ok, code = CraftSession.submitRound(config, s, 1, 800, 1, START + 1, PING)
	Expect.equal(ok, false, "Schläge nicht erlaubt")
	Expect.equal(code, "wrongMode", "Code")
	local early, earlyCode = CraftSession.finishCalm(config, s, START + 1)
	Expect.equal(early, false, "zu früh")
	Expect.equal(earlyCode, "tooEarly", "Code zu früh")
	local done = CraftSession.finishCalm(config, s, START + config.calmSeconds)
	Expect.equal(done, true, "nach 3 s")
	local twice, twiceCode = CraftSession.finishCalm(config, s, START + 4)
	Expect.equal(twice, false, "nicht doppelt")
	Expect.equal(twiceCode, "noSession", "Code doppelt")
end

tests["Normaler Modus: finishCalm wird abgewiesen, Ruhiger Modus nach Verfall ebenso"] = function()
	local s = newSession(false)
	local ok, code = CraftSession.finishCalm(config, s, START + 10)
	Expect.equal(ok, false, "abgewiesen")
	Expect.equal(code, "wrongMode", "Code")
	local calm = newSession(true)
	local expired, expiredCode = CraftSession.finishCalm(config, calm, START + 100)
	Expect.equal(expired, false, "verfallen")
	Expect.equal(expiredCode, "expired", "Code verfallen")
end

tests["Auffälligkeit: Kern-Treffer in Folge werden über Sitzungen gezählt, ein anderer Treffer setzt zurück"] = function()
	local s = newSession(false)
	s.hits = { "core", "core", "core", "core", "core" }
	Expect.equal(CraftSession.coreStreak(s, 16), 21, "Serie wächst")
	s.hits = { "core", "zone", "core", "core", "core" }
	Expect.equal(CraftSession.coreStreak(s, 16), 3, "Serie bricht ab")
end

return tests

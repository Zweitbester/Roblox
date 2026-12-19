--!strict
-- Tests für ReplicatedStorage.Shared.Progression (T-0017): XP-Tabelle, Aufstieg, Stufenunterschied.
-- Referenzwerte: data/balance/progression.json (referenceXpTable = Tabelle in stats.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local Progression = require(ReplicatedStorage.Shared.Progression)

local tests: { [string]: () -> () } = {}

local function config(): Progression.Config
	local raw = CharacterTestData.raw()
	local loaded, err = Progression.load(raw.progression, raw.stats)
	return assert(loaded, err)
end

tests["XP-Tabelle entspricht der Referenztabelle aus stats.md (9 Stufen)"] = function()
	local c = config()
	local reference: { { level: number, xpToNext: number, xpTotal: number } } =
		CharacterTestData.raw().progression.referenceXpTable
	Expect.equal(#reference, 9, "Anzahl Referenzzeilen")
	for _, row in reference do
		Expect.equal(
			Progression.xpToNext(c, row.level),
			row.xpToNext,
			"xpToNext Stufe " .. row.level
		)
		Expect.equal(
			Progression.xpCumulative(c, row.level),
			row.xpTotal,
			"xpTotal Stufe " .. row.level
		)
	end
end

tests["XP je Stufe wächst streng und ist auf 10 gerundet; auf Stufe 100 gibt es keine nächste"] = function()
	local c = config()
	local last = 0
	for level = 1, c.levelCap - 1 do
		local need = Progression.xpToNext(c, level) :: number
		Expect.equal(need % c.roundTo, 0, "gerundet bei Stufe " .. level)
		Expect.truthy(need > last, "wachsend bei Stufe " .. level)
		last = need
	end
	Expect.isNil(Progression.xpToNext(c, 100), "Stufe 100")
	Expect.isNil(Progression.xpToNext(c, 0), "Stufe 0")
	Expect.equal(Progression.totalXpToReach(c, 1), 0, "Stufe 1 braucht nichts")
	Expect.equal(Progression.totalXpToReach(c, 100), 25167940, "Stufe 100")
end

tests["Stufe aus Gesamterfahrung: Grenzen genau"] = function()
	local c = config()
	Expect.equal(Progression.levelFromTotal(c, 0), 1, "0")
	Expect.equal(Progression.levelFromTotal(c, 49), 1, "49")
	Expect.equal(Progression.levelFromTotal(c, 50), 2, "50")
	Expect.equal(Progression.levelFromTotal(c, 3149), 5, "knapp unter Stufe 6")
	Expect.equal(Progression.levelFromTotal(c, 3150), 6, "Stufe 6")
	Expect.equal(Progression.levelFromTotal(c, 25167939), 99, "knapp unter 100")
	Expect.equal(Progression.levelFromTotal(c, 25167940), 100, "Stufe 100")
	Expect.equal(Progression.levelFromTotal(c, 1e12), 100, "weit darüber")
	Expect.isNil(Progression.levelFromTotal(c, -1), "negativ")
	Expect.isNil(Progression.levelFromTotal(c, 1.5), "Kommazahl")
	Expect.isNil(Progression.levelFromTotal(c, 0 / 0), "NaN")
end

tests["Aufstieg: Überschuss bleibt erhalten"] = function()
	local c = config()
	local none = Progression.addXp(c, 1, 0, 49)
	assert(none, "Ergebnis fehlt")
	Expect.equal(none.level, 1, "noch Stufe 1")
	Expect.equal(none.xp, 49, "49 XP")
	Expect.equal(none.levelsGained, 0, "kein Aufstieg")

	local up = Progression.addXp(c, 1, 0, 70)
	assert(up, "Ergebnis fehlt")
	Expect.equal(up.level, 2, "Stufe 2")
	Expect.equal(up.xp, 20, "Überschuss 20")
	Expect.equal(up.levelsGained, 1, "ein Aufstieg")

	local onTop = Progression.addXp(c, 1, 40, 10)
	assert(onTop, "Ergebnis fehlt")
	Expect.equal(onTop.level, 2, "vorhandene XP zählen mit")
	Expect.equal(onTop.xp, 0, "genau 50")
end

tests["mehrere Aufstiege auf einmal werden nacheinander verrechnet"] = function()
	local c = config()
	local amount = (Progression.totalXpToReach(c, 10) :: number) + 5
	local result = Progression.addXp(c, 1, 0, amount)
	assert(result, "Ergebnis fehlt")
	Expect.equal(result.level, 10, "Stufe 10")
	Expect.equal(result.xp, 5, "Rest")
	Expect.equal(result.levelsGained, 9, "9 Aufstiege")
	Expect.equal(result.classPointsGained, 0, "kein Überlauf")
	-- Schrittweise gibt dasselbe Ergebnis.
	local level, xp = 1, 0
	local remaining = amount
	while remaining > 0 do
		local step = math.min(remaining, 777)
		local stepped = Progression.addXp(c, level, xp, step)
		assert(stepped, "Schritt fehlt")
		level, xp = stepped.level, stepped.xp
		remaining -= step
	end
	Expect.equal(level, 10, "schrittweise: Stufe")
	Expect.equal(xp, 5, "schrittweise: Rest")
end

tests["Höchststufe: Überschuss wird zu Klassenpunkten (1 je 5000), Rest bleibt"] = function()
	local c = config()
	local total = Progression.totalXpToReach(c, 100) :: number
	local reach = Progression.addXp(c, 1, 0, total + 12000)
	assert(reach, "Ergebnis fehlt")
	Expect.equal(reach.level, 100, "Stufe 100")
	Expect.equal(reach.classPointsGained, 2, "2 Klassenpunkte")
	Expect.equal(reach.xp, 2000, "Rest 2000")

	local more = Progression.addXp(c, 100, 2000, 3000)
	assert(more, "Ergebnis fehlt")
	Expect.equal(more.level, 100, "bleibt 100")
	Expect.equal(more.classPointsGained, 1, "ein weiterer Punkt")
	Expect.equal(more.xp, 0, "Rest 0")
	Expect.equal(more.levelsGained, 0, "kein Aufstieg")
end

tests["ungültige Eingaben für addXp werden abgelehnt"] = function()
	local c = config()
	local function code(level: number, xp: number, amount: number): string?
		local _, err = Progression.addXp(c, level, xp, amount)
		return err
	end
	Expect.equal(code(1, 0, -1), "invalid", "negative XP")
	Expect.equal(code(1, 0, 1.5), "invalid", "Kommazahl")
	Expect.equal(code(1, 0, 0 / 0), "invalid", "NaN")
	Expect.equal(code(1, 0, math.huge), "invalid", "inf")
	Expect.equal(code(0, 0, 10), "invalid", "Stufe 0")
	Expect.equal(code(101, 0, 10), "invalid", "Stufe 101")
	Expect.equal(code(1, -5, 10), "invalid", "negative vorhandene XP")
end

tests["Stufenunterschied: ±5 Stufen voll, danach −10 % je Stufe, mindestens 10 %, kein Bonus nach oben"] = function()
	local c = config()
	local function factor(player: number, enemy: number): number
		return Progression.levelDifferenceFactor(c, player, enemy)
	end
	Expect.near(factor(20, 20), 1, 1e-9, "gleich")
	Expect.near(factor(20, 15), 1, 1e-9, "5 darunter")
	Expect.near(factor(20, 14), 0.9, 1e-9, "6 darunter")
	Expect.near(factor(20, 10), 0.5, 1e-9, "10 darunter")
	Expect.near(factor(20, 6), 0.1, 1e-9, "14 darunter")
	Expect.near(factor(30, 1), 0.1, 1e-9, "weit darunter: Minimum")
	Expect.near(factor(20, 25), 1, 1e-9, "5 darüber")
	Expect.near(factor(20, 50), 1, 1e-9, "deutlich stärker: keine Zusatz-XP")
end

tests["Erfahrung für Kämpfe und Einstiegsbonus"] = function()
	local c = config()
	Expect.equal(Progression.xpForKill(c, 100, 20, 20), 100, "gleichstufig")
	Expect.equal(Progression.xpForKill(c, 100, 20, 10), 50, "10 darunter")
	Expect.equal(Progression.xpForKill(c, 100, 50, 1), 10, "Minimum 10 %")
	Expect.near(Progression.starterFactor(c, 1), 1.5, 1e-9, "Ebene 1")
	Expect.near(Progression.starterFactor(c, 5), 1 + 0.5 * 5 / 9, 1e-9, "Ebene 5 (1,2778)")
	Expect.near(Progression.starterFactor(c, 6), 1 + 0.5 * 4 / 9, 1e-9, "Ebene 6 (1,2222)")
	Expect.near(Progression.starterFactor(c, 10), 1, 1e-9, "Ebene 10")
	Expect.near(Progression.starterFactor(c, 11), 1, 1e-9, "Ebene 11")
	local hard = CharacterTestData.raw()
	hard.progression.starterBonus.fadeEndLayer = nil
	hard.progression.starterBonus.untilLayer = 5
	local hardConfig = assert(Progression.load(hard.progression, hard.stats))
	Expect.near(Progression.starterFactor(hardConfig, 5), 1.5, 1e-9, "ohne fadeEndLayer: Ebene 5")
	Expect.near(Progression.starterFactor(hardConfig, 6), 1, 1e-9, "ohne fadeEndLayer: hartes Ende")
end

tests["XP je Minute: 28 × L^1,1"] = function()
	local c = config()
	Expect.near(Progression.xpPerMinute(c, 1), 28, 1e-9, "Stufe 1")
	Expect.near(Progression.xpPerMinute(c, 50), 28 * 50 ^ 1.1, 1e-6, "Stufe 50")
end

tests["fehlerhafte Kurvendaten werden abgelehnt"] = function()
	local raw = CharacterTestData.raw()
	raw.progression.xpToNextLevel.exponent = nil
	Expect.truthy(select(2, Progression.load(raw.progression, raw.stats)), "Exponent fehlt")
	local noOverflow = CharacterTestData.raw()
	noOverflow.stats.overflow = nil
	Expect.truthy(
		select(2, Progression.load(noOverflow.progression, noOverflow.stats)),
		"overflow fehlt"
	)
	Expect.truthy(select(2, Progression.load(nil, nil)), "nil")
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.SkillProgress (T-0041): Rang aus Rang-XP, Zahlenrang, Gewicht der Abklingzeit,
-- Gegnerfaktor, Budget je Gegner, gültige Gegner (Schutz gegen Ausnutzen), Gedächtnis-Daten.
-- Regeln: design/systems/skills.md, Vertrag production/handoffs/T-0040.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillProgress = require(ReplicatedStorage.Shared.SkillProgress)
local SkillTestData = require(script.Parent.SkillTestData)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9
local MARGIN = 0.001

local function rankUse(): SkillProgress.RankUse
	local loaded, err = SkillProgress.loadRankUse(SkillTestData.raw().skills.rankUse)
	return assert(loaded, err)
end

tests["load: echte Daten sind gültig"] = function()
	local r = rankUse()
	Expect.equal(r.maxRank, 10, "10 Ränge")
	Expect.equal(#r.xpToRank, 10, "Schwellen")
	Expect.deepEqual(r.bonusRanks, { 5, 8, 10 }, "Bonus-Ränge")
	Expect.equal(r.supportThreatRadiusStuds, 40, "Umkreis für Support")
end

tests["load: fehlerhafte Daten werden abgelehnt"] = function()
	local function broken(mutate: (any) -> ()): string?
		local raw = SkillTestData.raw().skills.rankUse
		mutate(raw)
		local loaded, err = SkillProgress.loadRankUse(raw)
		Expect.isNil(loaded, "sollte abgelehnt werden")
		return err
	end
	Expect.truthy(
		broken(function(raw)
			raw.xpToRank = { 0, 12, 10 }
		end),
		"Schwellen müssen steigen"
	)
	Expect.truthy(
		broken(function(raw)
			raw.xpToRank[1] = 5
		end),
		"erste Schwelle 0"
	)
	Expect.truthy(
		broken(function(raw)
			raw.enemyBudgetXp = nil
		end),
		"Budget fehlt"
	)
	Expect.truthy(
		broken(function(raw)
			raw.enemy.zeroAtLevelDelta = 0
		end),
		"Null-Grenze über der vollen Grenze"
	)
	Expect.truthy(
		broken(function(raw)
			raw.minSecondsBetweenAwards = -1
		end),
		"negativer Abstand"
	)
	local nothing = SkillProgress.loadRankUse(nil)
	Expect.isNil(nothing, "nil")
end

tests["rankFromXp: Schwellen 0/12/40/110/300/750/1800/4200/9500/21000"] = function()
	local r = rankUse()
	local expected = { 0, 12, 40, 110, 300, 750, 1800, 4200, 9500, 21000 }
	Expect.deepEqual(r.xpToRank, expected, "Daten")
	Expect.equal(SkillProgress.rankFromXp(r, 0), 1, "0")
	Expect.equal(SkillProgress.rankFromXp(r, 11.99), 1, "11,99")
	Expect.equal(SkillProgress.rankFromXp(r, 12), 2, "12")
	Expect.equal(SkillProgress.rankFromXp(r, 299), 4, "299")
	Expect.equal(SkillProgress.rankFromXp(r, 300), 5, "300")
	Expect.equal(SkillProgress.rankFromXp(r, 21000), 10, "21000")
	Expect.equal(SkillProgress.rankFromXp(r, 1e9), 10, "weit darüber")
	Expect.equal(SkillProgress.nextRankXp(r, 1), 12, "nächster Rang nach 1")
	Expect.equal(SkillProgress.nextRankXp(r, 9), 21000, "nächster Rang nach 9")
	Expect.isNil(SkillProgress.nextRankXp(r, 10), "Rang 10 ist das Ende")
end

tests["Grundsatz: Ränge 1 bis 5 zusammen kosten weniger als Rang 10 allein, die Schritte wachsen"] = function()
	local r = rankUse()
	Expect.truthy(
		r.xpToRank[5] < r.xpToRank[10] - r.xpToRank[9],
		"Rang 5 kumuliert < letzter Schritt"
	)
	for rank = 3, 10 do
		local step = r.xpToRank[rank] - r.xpToRank[rank - 1]
		local before = r.xpToRank[rank - 1] - r.xpToRank[rank - 2]
		Expect.truthy(step > before, "Schritt zu Rang " .. rank .. " größer als der davor")
	end
end

tests["numericRank: bis Rang 5 gleich, danach halbe Schritte (Rang 10 = 7,5)"] = function()
	local r = rankUse()
	for rank = 1, 5 do
		Expect.equal(SkillProgress.numericRank(r, rank), rank, "Rang " .. rank)
	end
	Expect.near(SkillProgress.numericRank(r, 6), 5.5, EPSILON, "Rang 6")
	Expect.near(SkillProgress.numericRank(r, 8), 6.5, EPSILON, "Rang 8")
	Expect.near(SkillProgress.numericRank(r, 10), 7.5, EPSILON, "Rang 10")
end

tests["valueAtRank und classScale: Wuchtschlag 2,60 / 3,10, Klassen-Skill Faktor 2,0 wird 2,52"] = function()
	local r = rankUse()
	Expect.near(SkillProgress.valueAtRank(r, 1.8, 0.2, 1), 1.8, EPSILON, "Rang 1")
	Expect.near(SkillProgress.valueAtRank(r, 1.8, 0.2, 5), 2.6, EPSILON, "Rang 5")
	Expect.near(SkillProgress.valueAtRank(r, 1.8, 0.2, 10), 3.1, EPSILON, "Rang 10")
	Expect.near(SkillProgress.valueAtRank(r, 4, nil, 10), 4, EPSILON, "konstant")
	Expect.near(SkillProgress.classScale(r, 1), 1, EPSILON, "Rang 1")
	Expect.near(SkillProgress.classScale(r, 10), 1.26, EPSILON, "Rang 10")
	Expect.near(2.0 * SkillProgress.classScale(r, 10), 2.52, EPSILON, "Faktor 2,0 auf Rang 10")
end

tests["cooldownFloor: nie unter 50 % der Grundzeit"] = function()
	local r = rankUse()
	Expect.equal(SkillProgress.cooldownFloor(r, 12), 6, "12 s")
	Expect.equal(SkillProgress.cooldownFloor(r, 1.5), 0.75, "1,5 s")
end

tests["cooldownWeight: (Abklingzeit + 1,5) / 6, begrenzt auf 0,5 bis 20"] = function()
	local r = rankUse()
	Expect.near(SkillProgress.cooldownWeight(r, 4), 0.917, MARGIN, "4 s")
	Expect.near(SkillProgress.cooldownWeight(r, 1.5), 0.5, MARGIN, "1,5 s")
	Expect.near(SkillProgress.cooldownWeight(r, 0.1), 0.5, MARGIN, "Untergrenze")
	Expect.near(SkillProgress.cooldownWeight(r, 45), 7.75, MARGIN, "45 s")
	Expect.near(SkillProgress.cooldownWeight(r, 180), 20, MARGIN, "Obergrenze")
	Expect.near(SkillProgress.cooldownWeight(r, 5000), 20, MARGIN, "weit darüber")
end

tests["enemyFactor: 1 ab -2, 0 bei -8 und darunter, dazwischen linear, Elite × 1,5, Boss × 2"] = function()
	local r = rankUse()
	Expect.equal(SkillProgress.enemyFactor(r, 0, false, false), 1, "gleiche Stufe")
	Expect.equal(SkillProgress.enemyFactor(r, 5, false, false), 1, "stärkerer Gegner")
	Expect.equal(SkillProgress.enemyFactor(r, -2, false, false), 1, "-2")
	Expect.near(SkillProgress.enemyFactor(r, -5, false, false), 0.5, EPSILON, "-5")
	Expect.near(SkillProgress.enemyFactor(r, -3, false, false), 5 / 6, EPSILON, "-3")
	Expect.equal(SkillProgress.enemyFactor(r, -8, false, false), 0, "-8")
	Expect.equal(SkillProgress.enemyFactor(r, -30, false, false), 0, "weit darunter")
	Expect.near(SkillProgress.enemyFactor(r, 0, true, false), 1.5, EPSILON, "Elite")
	Expect.near(SkillProgress.enemyFactor(r, 0, false, true), 2, EPSILON, "Boss")
	Expect.near(SkillProgress.enemyFactor(r, -5, true, false), 0.75, EPSILON, "Elite -5")
	Expect.equal(SkillProgress.enemyFactor(r, -9, false, true), 0, "Boss weit unter dem Spieler")
end

tests["enemyBudget: 24 normal, 60 Elite, 180 Boss"] = function()
	local r = rankUse()
	Expect.equal(SkillProgress.enemyBudget(r, false, false), 24, "normal")
	Expect.equal(SkillProgress.enemyBudget(r, true, false), 60, "Elite")
	Expect.equal(SkillProgress.enemyBudget(r, false, true), 180, "Boss")
	Expect.equal(SkillProgress.enemyBudget(r, true, true), 180, "Boss geht vor")
end

tests["awardXp: Gewicht × Gegnerfaktor, durch das Restbudget gedeckelt"] = function()
	local r = rankUse()
	Expect.near(SkillProgress.awardXp(r, 45, 1, nil), 7.75, MARGIN, "ohne Budget")
	Expect.near(SkillProgress.awardXp(r, 45, 0.5, nil), 3.875, MARGIN, "halber Faktor")
	Expect.near(SkillProgress.awardXp(r, 45, 1, 3), 3, EPSILON, "Restbudget 3")
	Expect.equal(SkillProgress.awardXp(r, 45, 1, 0), 0, "Budget leer")
	Expect.equal(SkillProgress.awardXp(r, 45, 1, -4), 0, "negatives Budget")
	Expect.equal(SkillProgress.awardXp(r, 45, 0, nil), 0, "Faktor 0")
	-- Einen normalen Gegner kann man nicht über das Budget hinaus „melken“.
	local budget = SkillProgress.enemyBudget(r, false, false)
	local total = 0
	for _ = 1, 100 do
		total += SkillProgress.awardXp(r, 4, 1, budget - total)
	end
	Expect.near(total, budget, EPSILON, "Summe bleibt beim Budget")
end

tests["enemyValid: kann angreifen, Zustand chase/attack, Bedrohung auf dem Spieler; idle nur direkt nach dem Treffer"] = function()
	local r = rankUse()
	Expect.equal(SkillProgress.enemyValid(r, true, "chase", true, false), true, "chase")
	Expect.equal(SkillProgress.enemyValid(r, true, "attack", true, false), true, "attack")
	Expect.equal(
		SkillProgress.enemyValid(r, false, "attack", true, false),
		false,
		"kann nicht angreifen (Attrappe)"
	)
	Expect.equal(
		SkillProgress.enemyValid(r, true, "attack", false, false),
		false,
		"Bedrohung auf jemand anderem"
	)
	Expect.equal(SkillProgress.enemyValid(r, true, "idle", true, false), false, "idle ohne Treffer")
	Expect.equal(
		SkillProgress.enemyValid(r, true, "idle", true, true),
		true,
		"idle, gerade getroffen"
	)
	Expect.equal(SkillProgress.enemyValid(r, true, "return", true, false), false, "kehrt zurück")
	Expect.equal(SkillProgress.enemyValid(r, true, "dead", true, true), false, "tot")
end

tests["roundXp: auf 0,01 gerundet"] = function()
	Expect.equal(SkillProgress.roundXp(1.004), 1, "abgerundet")
	Expect.equal(SkillProgress.roundXp(1.006), 1.01, "aufgerundet")
	Expect.equal(SkillProgress.roundXp(0), 0, "null")
end

tests["loadMemory: Kosten 1/4/9/14, Vergessen 2 Gold je Stufe ab Stufe 11"] = function()
	local loaded, err = SkillProgress.loadMemory(SkillTestData.raw().skills.memory, 4)
	local memory = assert(loaded, err)
	Expect.deepEqual(memory.unlockCostByTier, { 1, 4, 9, 14 }, "Kosten")
	Expect.equal(memory.forgetGoldPerLevel, 2, "Gold je Stufe")
	Expect.equal(memory.forgetFreeUntilLevel, 10, "kostenlos bis Stufe 10")
	Expect.equal(memory.keepRankOnForget, true, "Rang bleibt")
	Expect.isNil(
		SkillProgress.loadMemory(SkillTestData.raw().skills.memory, 3),
		"falsche Tier-Anzahl"
	)
	Expect.isNil(SkillProgress.loadMemory(nil, 4), "nil")
end

return tests

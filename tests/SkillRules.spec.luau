--!strict
-- Tests für ReplicatedStorage.Shared.SkillRules (T-0019): Punkte, Ränge, Tiers, Affinität, Slots,
-- Zurücksetzen, Prüfung gespeicherter Stände. Regeln: design/systems/skills.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)
local SkillTestData = require(script.Parent.SkillTestData)

local tests: { [string]: () -> () } = {}

local function config(): SkillRules.Config
	return SkillTestData.config()
end

local ALL = { "melee", "ranged", "magic" }

-- Stand mit den angegebenen Rängen.
local function stateWith(ranks: { [string]: number }): SkillRules.State
	local state = SkillRules.newState()
	for id, rank in ranks do
		state.ranks[id] = rank
	end
	return state
end

tests["load: echte Daten sind gültig, drei Zweige mit je 8 Skills in 4 Tiers"] = function()
	local c = config()
	Expect.equal(c.maxSlots, 6, "höchstens 6 Slots")
	for _, branchId in c.branchIds do
		Expect.equal(#c.branches[branchId].skillIds, 8, "Skills in " .. branchId)
		for tier = 1, 4 do
			local count = 0
			for _, skillId in c.branches[branchId].skillIds do
				if c.skills[skillId].tier == tier then
					count += 1
				end
			end
			Expect.equal(count, 2, branchId .. " Tier " .. tier)
		end
	end
end

tests["load: fehlerhafte Daten werden abgelehnt"] = function()
	local raw = SkillTestData.raw()
	raw.skills.ranks.costPerRank = { 1, 1, 1 }
	local c, err = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Kosten je Rang unvollständig")
	Expect.contains(err, "costPerRank", "Meldung")

	raw = SkillTestData.raw()
	raw.skills.ranks.maxWithoutAffinity = raw.skills.ranks.max + 1
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Grenze ohne Affinität größer als Maximum")

	raw = SkillTestData.raw()
	raw.skills.branches.melee.skills.wuchtschlag = nil
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Skill fehlt (und steht noch in skillCast.json)")

	raw = SkillTestData.raw()
	raw.cast.skills.wuchtschlag = nil
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "skillCast.json ohne Eintrag")

	raw = SkillTestData.raw()
	raw.cast.skills.wuchtschlag.shape = "unbekannt"
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "unbekannte Ausführungsart")

	raw = SkillTestData.raw()
	raw.cast.input.keyboard = { "One", "Two" }
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "zu wenige Tasten")

	raw = SkillTestData.raw()
	raw.cast.skills.gezielterSchuss.rangeStuds = nil
	raw.skills.branches.ranged.skills.gezielterSchuss.rangeStuds = nil
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Zielskill ohne Reichweite")
end

tests["Skillpunkte: 1 je Aufstieg, +1 je 10. Stufe, +10 Aufgaben, 119 bei Stufe 100"] = function()
	local c = config()
	local function total(level: number, quest: number): number
		return SkillRules.totalPoints(c, SkillTestData.context(level, {}), quest)
	end
	Expect.equal(total(1, 0), 0, "Stufe 1")
	Expect.equal(total(2, 0), 1, "Stufe 2")
	Expect.equal(total(9, 0), 8, "Stufe 9")
	Expect.equal(total(10, 0), 10, "Stufe 10: 9 + 1 Bonus")
	Expect.equal(total(100, 0), 109, "Stufe 100 ohne Aufgaben: 99 + 10")
	Expect.equal(total(100, 10), 119, "Stufe 100 mit Aufgaben")
	Expect.equal(total(100, 50), 119, "Aufgabenpunkte sind gedeckelt")
end

tests["Skillpunkte: Rassenbonus (Mensch) +1 je 20 Stufen, höchstens 5"] = function()
	local c = config()
	local ctx: SkillRules.Context = {
		level = 100,
		affinities = {},
		extraPoints = { everyLevels = 20, max = 5 },
	}
	Expect.equal(SkillRules.totalPoints(c, ctx, 10), 124, "Stufe 100: 119 + 5")
	ctx.level = 39
	Expect.equal(SkillRules.totalPoints(c, ctx, 0), 38 + 3 + 1, "Stufe 39: ein Zusatzpunkt")
end

tests["Rangkosten: Rang 1-3 je 1, Rang 4-5 je 2, voller Skill 7, voller Zweig 56"] = function()
	local c = config()
	Expect.deepEqual(c.costPerRank, { 1, 1, 1, 2, 2 }, "Kosten je Rang")
	Expect.equal(SkillRules.pointsForRanks(c, 0), 0, "Rang 0")
	Expect.equal(SkillRules.pointsForRanks(c, 3), 3, "Rang 3")
	Expect.equal(SkillRules.pointsForRanks(c, 5), 7, "Rang 5")
	for _, branchId in ALL do
		Expect.equal(SkillRules.fullBranchCost(c, branchId), 56, branchId)
	end
end

tests["Mit 119 Punkten sind höchstens zwei Zweige voll ausbaubar"] = function()
	local c = config()
	local ctx = SkillTestData.context(100, ALL)
	local state = SkillRules.newState()
	state.questPoints = 10
	state = SkillTestData.fillBranch(c, state, ctx, "melee")
	state = SkillTestData.fillBranch(c, state, ctx, "ranged")
	Expect.equal(SkillRules.branchPoints(c, state, "melee"), 56, "Nahkampf voll")
	Expect.equal(SkillRules.branchPoints(c, state, "ranged"), 56, "Fernkampf voll")
	state = SkillTestData.fillBranch(c, state, ctx, "magic")
	Expect.truthy(SkillRules.branchPoints(c, state, "magic") < 56, "Magie bleibt unvollständig")
	Expect.equal(SkillRules.freePoints(c, state, ctx), 0, "alle 119 Punkte ausgegeben")
	Expect.equal(SkillRules.spentPoints(c, state), 119, "ausgegeben")
	Expect.truthy(2 * 56 <= 119 and 3 * 56 > 119, "Rechnung")
end

tests["canLearn: unbekannter Skill, Tier-Voraussetzung (Punkte), Tier-Voraussetzung (Stufe)"] = function()
	local c = config()
	local state = SkillRules.newState()
	local ctx = SkillTestData.context(20, { "melee" })
	local ok, code = SkillRules.canLearn(c, state, ctx, "gibtEsNicht")
	Expect.equal(ok, false)
	Expect.equal(code, "unknownSkill", "unbekannt")
	ok, code = SkillRules.canLearn(c, state, ctx, 5)
	Expect.equal(code, "unknownSkill", "keine Zeichenkette")

	ok, code = SkillRules.canLearn(c, state, ctx, "wuchtschlag")
	Expect.equal(ok, true, "Tier 1 ohne Voraussetzung")
	ok, code = SkillRules.canLearn(c, state, ctx, "wirbelhieb")
	Expect.equal(code, "tierPoints", "Tier 2 braucht 5 Punkte im Zweig")

	-- 5 Punkte in Nahkampf: Wuchtschlag Rang 1-4 (1 + 1 + 1 + 2).
	local five = stateWith({ wuchtschlag = 4 })
	local low = SkillTestData.context(9, { "melee" })
	ok, code = SkillRules.canLearn(c, five, low, "wirbelhieb")
	Expect.equal(code, "tierLevel", "Tier 2 braucht Stufe 10")
	local enough = SkillTestData.context(10, { "melee" })
	ok, code = SkillRules.canLearn(c, five, enough, "wirbelhieb")
	Expect.equal(ok, true, "Tier 2 mit 5 Punkten und Stufe 10")
	-- Punkte anderer Zweige zählen nicht.
	local other = stateWith({ funkenlanze = 4 })
	ok, code = SkillRules.canLearn(c, other, enough, "wirbelhieb")
	Expect.equal(code, "tierPoints", "andere Zweige zählen nicht")
end

tests["Tier-Schwellen aus den Daten: 0/5/12/20 Punkte, Stufe 1/10/25/40"] = function()
	local c = config()
	local points = { 0, 5, 12, 20 }
	local levels = { 1, 10, 25, 40 }
	for tier = 1, 4 do
		Expect.equal(c.tiers[tier].pointsInBranch, points[tier], "Punkte Tier " .. tier)
		Expect.equal(c.tiers[tier].minLevel, levels[tier], "Stufe Tier " .. tier)
	end
	-- Genau an der Grenze: 11 Punkte reichen nicht für Tier 3, 12 schon.
	local ctx = SkillTestData.context(100, ALL)
	local eleven = stateWith({ wuchtschlag = 5, fusstritt = 3, wirbelhieb = 1 }) -- 7 + 3 + 1
	Expect.equal(SkillRules.branchPoints(c, eleven, "melee"), 11, "Ausgangslage")
	local ok, code = SkillRules.tierStatus(c, eleven, ctx, "melee", 3)
	Expect.equal(ok, false, "11 Punkte")
	Expect.equal(code, "tierPoints")
	local twelve = stateWith({ wuchtschlag = 5, fusstritt = 3, wirbelhieb = 2 })
	ok = SkillRules.tierStatus(c, twelve, ctx, "melee", 3)
	Expect.equal(ok, true, "12 Punkte")
end

tests["Rang-Obergrenze: 5 mit Affinität, 3 ohne; Rang 4 und 5 kosten 2 Punkte"] = function()
	local c = config()
	local noAffinity = SkillTestData.context(100, { "ranged" })
	local state = stateWith({ wuchtschlag = 3 })
	local ok, code = SkillRules.canLearn(c, state, noAffinity, "wuchtschlag")
	Expect.equal(ok, false, "Rang 4 ohne Affinität")
	Expect.equal(code, "affinityCap")

	local withAffinity = SkillTestData.context(100, { "melee" })
	ok = SkillRules.canLearn(c, state, withAffinity, "wuchtschlag")
	Expect.equal(ok, true, "Rang 4 mit Affinität")
	local five = stateWith({ wuchtschlag = 5 })
	ok, code = SkillRules.canLearn(c, five, withAffinity, "wuchtschlag")
	Expect.equal(ok, false, "Rang 6")
	Expect.equal(code, "maxRank")

	-- Genau 1 freier Punkt reicht nicht für Rang 4 (kostet 2): Stufe 2 hat 1 Punkt.
	local poor = SkillTestData.context(2, { "melee" })
	local rank3 = stateWith({ wuchtschlag = 3 })
	ok, code = SkillRules.canLearn(c, rank3, poor, "wuchtschlag")
	Expect.equal(code, "noPoints", "zu wenig Punkte (ausgegeben 3 von 1)")
	local richer = SkillTestData.context(5, { "melee" }) -- 4 Punkte, 3 ausgegeben = 1 frei
	ok, code = SkillRules.canLearn(c, rank3, richer, "wuchtschlag")
	Expect.equal(code, "noPoints", "1 freier Punkt reicht nicht für Rang 4")
	local rich = SkillTestData.context(6, { "melee" }) -- 5 Punkte, 3 ausgegeben = 2 frei
	ok = SkillRules.canLearn(c, rank3, rich, "wuchtschlag")
	Expect.equal(ok, true, "2 freie Punkte reichen")
end

tests["learn: Rang +1, Eingabe unverändert, Punkte werden verbraucht"] = function()
	local c = config()
	local ctx = SkillTestData.context(5, { "melee" }) -- 4 Punkte
	local state = SkillRules.newState()
	local updated, err = SkillRules.learn(c, state, ctx, "wuchtschlag")
	Expect.isNil(err, "Fehler")
	assert(updated, "Stand fehlt")
	Expect.equal(updated.ranks.wuchtschlag, 1, "Rang 1")
	Expect.isNil(state.ranks.wuchtschlag, "Eingabe unverändert")
	Expect.equal(SkillRules.freePoints(c, updated, ctx), 3, "3 Punkte übrig")
	local again = SkillRules.learn(c, updated, ctx, "wuchtschlag")
	assert(again, "Rang 2")
	Expect.equal(again.ranks.wuchtschlag, 2, "Rang 2")
	local denied, code = SkillRules.learn(c, state, SkillTestData.context(1, ALL), "wuchtschlag")
	Expect.isNil(denied, "ohne Punkte")
	Expect.equal(code, "noPoints")
end

tests["effectiveRank: Klassenwechsel senkt die Obergrenze, Punkte bleiben"] = function()
	local c = config()
	local state = stateWith({ wuchtschlag = 5 })
	Expect.equal(
		SkillRules.effectiveRank(c, state, "wuchtschlag", { "melee" }),
		5,
		"mit Affinität"
	)
	Expect.equal(
		SkillRules.effectiveRank(c, state, "wuchtschlag", { "magic" }),
		3,
		"ohne Affinität"
	)
	Expect.equal(SkillRules.spentPoints(c, state), 7, "Punkte bleiben")
	Expect.equal(SkillRules.effectiveRank(c, state, "funkenlanze", { "magic" }), 0, "nicht gelernt")
	Expect.equal(SkillRules.effectiveRank(c, state, "gibtEsNicht", {}), 0, "unbekannt")
end

tests["assign: nie mehr als 6 Slots, nur gelernte Skills, ein Skill nur in einem Slot"] = function()
	local c = config()
	local ctx = SkillTestData.context(100, ALL)
	local state = stateWith({ wuchtschlag = 1, fusstritt = 1, funkenlanze = 1 })

	for _, bad in { 0, 7, -1, 1.5, "1" } do
		local result, code = SkillRules.assign(c, state, ctx, bad, "wuchtschlag")
		Expect.isNil(result, "Slot " .. tostring(bad))
		Expect.equal(code, "invalidSlot", "Code für " .. tostring(bad))
	end
	local _, unknown = SkillRules.assign(c, state, ctx, 1, "gibtEsNicht")
	Expect.equal(unknown, "unknownSkill")
	local _, notLearned = SkillRules.assign(c, state, ctx, 1, "kettenblitz")
	Expect.equal(notLearned, "notLearned")

	local one = SkillRules.assign(c, state, ctx, 1, "wuchtschlag")
	assert(one, "Slot 1")
	Expect.equal(SkillRules.slotSkill(one, 1), "wuchtschlag", "Slot 1 belegt")
	Expect.isNil(state.slots["1"], "Eingabe unverändert")
	local six = SkillRules.assign(c, one, ctx, 6, "funkenlanze")
	assert(six, "Slot 6")
	Expect.equal(SkillRules.slotSkill(six, 6), "funkenlanze", "Slot 6 belegt")

	-- Verschieben: derselbe Skill in Slot 3 verlässt Slot 1.
	local moved = SkillRules.assign(c, six, ctx, 3, "wuchtschlag")
	assert(moved, "verschoben")
	Expect.isNil(SkillRules.slotSkill(moved, 1), "alter Slot leer")
	Expect.equal(SkillRules.slotSkill(moved, 3), "wuchtschlag", "neuer Slot")
	Expect.equal(SkillRules.slotOf(moved, "wuchtschlag"), 3, "slotOf")

	-- Leeren mit nil und mit "".
	local cleared = SkillRules.assign(c, moved, ctx, 3, nil)
	assert(cleared, "geleert")
	Expect.isNil(SkillRules.slotSkill(cleared, 3), "mit nil geleert")
	local clearedEmpty = SkillRules.assign(c, moved, ctx, 3, "")
	assert(clearedEmpty, "geleert (Text)")
	Expect.isNil(SkillRules.slotSkill(clearedEmpty, 3), "mit leerem Text geleert")
end

tests["assign: Skill mit durch Affinität gedeckeltem Rang bleibt belegbar"] = function()
	local c = config()
	local state = stateWith({ wuchtschlag = 5 })
	local result = SkillRules.assign(c, state, SkillTestData.context(100, {}), 1, "wuchtschlag")
	assert(result, "Rang 3 genügt")
	Expect.equal(SkillRules.slotSkill(result, 1), "wuchtschlag", "Slot belegt")
end

tests["reset: erstes Mal kostenlos, danach 50 × Stufe Gold; Slots leer, Aufgabenpunkte bleiben"] = function()
	local c = config()
	local state = stateWith({ wuchtschlag = 2, funkenlanze = 1 })
	state.slots["1"] = "wuchtschlag"
	state.questPoints = 4
	Expect.equal(SkillRules.resetCost(c, state, 30), 0, "erstes Mal frei")
	local first = SkillRules.reset(c, state, 30, 0)
	assert(first, "erstes Zurücksetzen")
	Expect.equal(first.cost, 0, "kostenlos")
	Expect.deepEqual(first.state.ranks, {}, "Ränge weg")
	Expect.deepEqual(first.state.slots, {}, "Slots leer")
	Expect.equal(first.state.questPoints, 4, "Aufgabenpunkte bleiben")
	Expect.equal(first.state.resetUsed, true, "kostenlose Möglichkeit verbraucht")
	Expect.equal(state.ranks.wuchtschlag, 2, "Eingabe unverändert")

	local again = stateWith({ wuchtschlag = 1 })
	again.resetUsed = true
	Expect.equal(SkillRules.resetCost(c, again, 30), 1500, "50 × 30")
	local poor, code = SkillRules.reset(c, again, 30, 1499)
	Expect.isNil(poor, "zu wenig Gold")
	Expect.equal(code, "noGold")
	local paid = SkillRules.reset(c, again, 30, 1500)
	assert(paid, "bezahlt")
	Expect.equal(paid.cost, 1500, "Kosten")

	local empty, emptyCode = SkillRules.reset(c, SkillRules.newState(), 30, 99999)
	Expect.isNil(empty, "nichts zu tun")
	Expect.equal(emptyCode, "nothingToReset")
	local _, invalid = SkillRules.reset(c, again, 30, -1)
	Expect.equal(invalid, "invalid", "negatives Gold")
end

tests["grantQuestPoints: bis 10, danach questCap, ungültige Mengen abgelehnt"] = function()
	local c = config()
	local state = SkillRules.newState()
	local six = SkillRules.grantQuestPoints(c, state, 6)
	assert(six, "6 Punkte")
	Expect.equal(six.questPoints, 6, "6")
	local ten = SkillRules.grantQuestPoints(c, six, 9)
	assert(ten, "gedeckelt")
	Expect.equal(ten.questPoints, 10, "auf 10 gedeckelt")
	local full, code = SkillRules.grantQuestPoints(c, ten, 1)
	Expect.isNil(full, "voll")
	Expect.equal(code, "questCap")
	for _, bad in { 0, -2, 1.5, "3" } do
		local result, badCode = SkillRules.grantQuestPoints(c, state, bad)
		Expect.isNil(result, "Menge " .. tostring(bad))
		Expect.equal(badCode, "invalid")
	end
end

tests["validate: gültige Stände, beschädigte Stände werden gemeldet"] = function()
	local c = config()
	local ctx = SkillTestData.context(10, ALL) -- 10 Punkte
	Expect.isNil(SkillRules.validate(c, SkillRules.newState(), ctx), "leer")
	local good = stateWith({ wuchtschlag = 3, funkenlanze = 2 })
	good.slots["2"] = "wuchtschlag"
	Expect.isNil(SkillRules.validate(c, good, ctx), "gültig")

	local function problem(mutate: (SkillRules.State) -> ()): string?
		local state = stateWith({ wuchtschlag = 3 })
		state.slots["1"] = "wuchtschlag"
		mutate(state)
		return SkillRules.validate(c, state, ctx)
	end
	Expect.truthy(SkillRules.validate(c, "kaputt", ctx), "keine Tabelle")
	Expect.truthy(SkillRules.validate(c, {}, ctx), "ranks und slots fehlen")
	Expect.truthy(
		problem(function(s)
			s.ranks.gibtEsNicht = 1
		end),
		"unbekannter Skill"
	)
	Expect.truthy(
		problem(function(s)
			s.ranks.wuchtschlag = 6
		end),
		"Rang über 5"
	)
	Expect.truthy(
		problem(function(s)
			s.ranks.wuchtschlag = 0
		end),
		"Rang 0"
	)
	Expect.truthy(
		problem(function(s)
			s.ranks.wuchtschlag = 1.5
		end),
		"Rang mit Komma"
	)
	Expect.truthy(
		problem(function(s)
			s.ranks.wirbelhieb = 5
			s.ranks.sturmlauf = 5
		end),
		"mehr Punkte ausgegeben als vorhanden"
	)
	Expect.truthy(
		problem(function(s)
			s.slots["7"] = "wuchtschlag"
		end),
		"Slot 7"
	)
	Expect.truthy(
		problem(function(s)
			s.slots["2"] = "funkenlanze"
		end),
		"Slot mit nicht gelerntem Skill"
	)
	Expect.truthy(
		problem(function(s)
			s.slots["2"] = "wuchtschlag"
		end),
		"Skill in zwei Slots"
	)
	Expect.truthy(
		problem(function(s)
			s.questPoints = 11
		end),
		"zu viele Aufgabenpunkte"
	)
	Expect.truthy(
		problem(function(s)
			s.slots["01"] = "wuchtschlag"
		end),
		"unsauberer Slot-Schlüssel"
	)
end

tests["resourceCost: Ausdauer fest, Mana = Grundkosten × (1 + Stufe / 10), aufgerundet"] = function()
	local c = config()
	Expect.equal(SkillRules.resourceCost(c, "wuchtschlag", 1), 15, "Ausdauer Stufe 1")
	Expect.equal(SkillRules.resourceCost(c, "wuchtschlag", 99), 15, "Ausdauer Stufe 99")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 50), 36, "Mana Stufe 50: 6 × 6")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 1), 7, "Mana Stufe 1: 6,6 aufgerundet")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 10), 12, "Mana Stufe 10: 6 × 2")
end

tests["affinities: Klassen, Kombinationsklassen, Pfadklassen erben, unbekannt = leer"] = function()
	local c = config()
	Expect.deepEqual(SkillRules.affinities(c, "krieger"), { "melee" }, "Krieger")
	Expect.deepEqual(SkillRules.affinities(c, "magier"), { "magic" }, "Magier")
	Expect.deepEqual(SkillRules.affinities(c, "jaeger"), { "ranged" }, "Jäger")
	Expect.deepEqual(SkillRules.affinities(c, "templer"), { "melee", "magic" }, "Templer")
	Expect.deepEqual(SkillRules.affinities(c, "waechter"), { "melee" }, "Pfadklasse erbt")
	Expect.deepEqual(SkillRules.affinities(c, "gibtEsNicht"), {}, "unbekannt")
	Expect.deepEqual(SkillRules.affinities(c, 5), {}, "keine Zeichenkette")
end

return tests

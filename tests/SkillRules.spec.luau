--!strict
-- Tests für ReplicatedStorage.Shared.SkillRules (T-0019, umgestellt in T-0041): Gedächtnispunkte, Lernen und
-- Vergessen, Rang-XP, Tiers, Affinität, Slots, Zurücksetzen, Prüfung gespeicherter Stände.
-- Regeln: design/systems/skills.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)
local SkillTestData = require(script.Parent.SkillTestData)

local tests: { [string]: () -> () } = {}

local function config(): SkillRules.Config
	return SkillTestData.config()
end

local ALL = { "melee", "ranged", "magic" }

-- Stand mit gelernten Skills auf den angegebenen Rängen (Rang-XP = Schwelle des Rangs).
local function stateWith(ranks: { [string]: number }): SkillRules.State
	local c = config()
	local state = SkillRules.newState()
	for id, rank in ranks do
		state.ranks[id] = rank
		state.rankXp[id] = c.rankUse.xpToRank[rank]
		state.known[id] = true
	end
	return state
end

tests["load: echte Daten sind gültig, drei Zweige mit je 8 Skills in 4 Tiers"] = function()
	local c = config()
	Expect.equal(c.maxSlots, 6, "höchstens 6 Slots")
	Expect.equal(c.rankUse.maxRank, 10, "10 Ränge")
	Expect.equal(c.branches.melee.resource, "rage", "Nahkampf nutzt Wut")
	Expect.equal(c.branches.ranged.resource, "energy", "Fernkampf nutzt Energie")
	Expect.equal(c.branches.magic.resource, "mana", "Magie nutzt Mana")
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
	raw.skills.rankUse.xpToRank = { 0, 12 }
	local c, err = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Rang-XP unvollständig")
	Expect.contains(err, "xpToRank", "Meldung")

	raw = SkillTestData.raw()
	raw.skills.rankUse.maxRankWithoutAffinity = raw.skills.rankUse.maxRank + 1
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Grenze ohne Affinität größer als Maximum")

	raw = SkillTestData.raw()
	raw.skills.memory.unlockCostByTier = { 1, 4 }
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Gedächtniskosten je Tier fehlen")

	raw = SkillTestData.raw()
	raw.cast.resources.rage = nil
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Wut-Regeln fehlen")

	raw = SkillTestData.raw()
	raw.skills.branches.melee.resourceV2 = "energy"
	c = SkillRules.load(raw.skills, raw.cast, raw.classes)
	Expect.isNil(c, "Ressource des Zweigs weicht von resources.byBranch ab")

	raw = SkillTestData.raw()
	raw.bonuses.bonusRanks = { 5, 8 }
	c = SkillRules.load(raw.skills, raw.cast, raw.classes, nil, raw.bonuses)
	Expect.isNil(c, "Bonus-Ränge weichen ab")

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

tests["Gedächtnis: Kosten 1/4/9/14 je Tier, voller Zweig 56, Zusatz aus der Migration zählt"] = function()
	local c = config()
	Expect.deepEqual(c.memory.unlockCostByTier, { 1, 4, 9, 14 }, "Kosten je Tier")
	for _, branchId in ALL do
		Expect.equal(SkillRules.fullBranchCost(c, branchId), 56, branchId)
	end
	local state = SkillRules.newState()
	local ctx = SkillTestData.context(10, ALL) -- 10 Punkte
	Expect.equal(SkillRules.memoryTotal(c, state, ctx), 10, "ohne Zusatz")
	state.memoryBonus = 3
	Expect.equal(SkillRules.memoryTotal(c, state, ctx), 13, "mit Zusatz")
	state.known.wirbelhieb = true
	state.ranks.wirbelhieb = 1
	Expect.equal(SkillRules.memoryUsed(c, state), 4, "Tier 2 kostet 4")
	Expect.equal(SkillRules.memoryFree(c, state, ctx), 9, "frei")
end

tests["Mit 119 Punkten sind höchstens zwei Zweige voll lernbar"] = function()
	local c = config()
	local ctx = SkillTestData.context(100, ALL)
	local state = SkillRules.newState()
	state.questPoints = 10
	state = SkillTestData.fillBranch(c, state, ctx, "melee")
	state = SkillTestData.fillBranch(c, state, ctx, "ranged")
	Expect.equal(SkillRules.branchMemory(c, state, "melee"), 56, "Nahkampf voll")
	Expect.equal(SkillRules.branchMemory(c, state, "ranged"), 56, "Fernkampf voll")
	state = SkillTestData.fillBranch(c, state, ctx, "magic")
	Expect.truthy(SkillRules.branchMemory(c, state, "magic") < 56, "Magie bleibt unvollständig")
	Expect.truthy(SkillRules.memoryUsed(c, state) <= 119, "nie mehr als 119 belegt")
	Expect.equal(
		SkillRules.memoryFree(c, state, ctx),
		119 - SkillRules.memoryUsed(c, state),
		"Rest frei"
	)
	Expect.truthy(2 * 56 <= 119 and 3 * 56 > 119, "Rechnung")
end

tests["canLearn: unbekannt, Tier-Voraussetzung (Gedächtnis, Stufe), schon gelernt, zu wenig Gedächtnis"] = function()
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
	Expect.equal(code, "tierMemory", "Tier 2 braucht 1 Gedächtnispunkt im Zweig")

	local one = stateWith({ wuchtschlag = 1 })
	local low = SkillTestData.context(9, { "melee" })
	ok, code = SkillRules.canLearn(c, one, low, "wirbelhieb")
	Expect.equal(code, "tierLevel", "Tier 2 braucht Stufe 10")
	local enough = SkillTestData.context(10, { "melee" })
	ok = SkillRules.canLearn(c, one, enough, "wirbelhieb")
	Expect.equal(ok, true, "Tier 2 mit Wuchtschlag und Stufe 10")
	-- Skills anderer Zweige zählen nicht.
	local other = stateWith({ funkenlanze = 1 })
	ok, code = SkillRules.canLearn(c, other, enough, "wirbelhieb")
	Expect.equal(code, "tierMemory", "andere Zweige zählen nicht")

	ok, code = SkillRules.canLearn(c, one, enough, "wuchtschlag")
	Expect.equal(code, "alreadyKnown", "schon gelernt")

	-- Stufe 2 = 1 Gedächtnispunkt, Wuchtschlag belegt ihn.
	local poor = SkillTestData.context(2, { "melee" })
	ok, code = SkillRules.canLearn(c, one, poor, "fusstritt")
	Expect.equal(ok, false)
	Expect.equal(code, "noMemory", "kein freies Gedächtnis")
end

tests["Tier-Schwellen aus den Daten: 0/1/5/14 Gedächtnispunkte, Stufe 1/10/25/40"] = function()
	local c = config()
	local memory = { 0, 1, 5, 14 }
	local levels = { 1, 10, 25, 40 }
	for tier = 1, 4 do
		Expect.equal(c.tiers[tier].memoryInBranch, memory[tier], "Gedächtnis Tier " .. tier)
		Expect.equal(c.tiers[tier].minLevel, levels[tier], "Stufe Tier " .. tier)
	end
	local ctx = SkillTestData.context(100, ALL)
	-- Beide Tier-1-Skills belegen 2: Tier 3 (5) noch zu, mit Wirbelhieb (+4 = 6) auf.
	local two = stateWith({ wuchtschlag = 1, fusstritt = 1 })
	local ok, code = SkillRules.tierStatus(c, two, ctx, "melee", 3)
	Expect.equal(ok, false, "2 Punkte")
	Expect.equal(code, "tierMemory")
	local five = stateWith({ wuchtschlag = 1, wirbelhieb = 1 }) -- 1 + 4 = genau 5
	ok = SkillRules.tierStatus(c, five, ctx, "melee", 3)
	Expect.equal(ok, true, "genau 5")
	ok, code = SkillRules.tierStatus(c, five, ctx, "melee", 4)
	Expect.equal(ok, false, "5 von 14")
	local full = stateWith({ wuchtschlag = 1, wirbelhieb = 1, kampfschrei = 1 }) -- 1 + 4 + 9 = 14
	ok = SkillRules.tierStatus(c, full, ctx, "melee", 4)
	Expect.equal(ok, true, "genau 14")
end

tests["Rang-Obergrenze: 10 mit Affinität, 5 ohne; wirksamer Rang folgt der Obergrenze"] = function()
	local c = config()
	local melee = SkillTestData.context(100, { "melee" })
	local ranged = SkillTestData.context(100, { "ranged" })
	Expect.equal(SkillRules.skillRankCap(c, melee, "wuchtschlag"), 10, "mit Affinität")
	Expect.equal(SkillRules.skillRankCap(c, ranged, "wuchtschlag"), 5, "ohne Affinität")
	Expect.equal(SkillRules.skillRankCap(c, melee, "gibtEsNicht"), 0, "unbekannt")
	local state = stateWith({ wuchtschlag = 8 })
	Expect.equal(
		SkillRules.effectiveRank(c, state, "wuchtschlag", { "melee" }),
		8,
		"mit Affinität"
	)
	Expect.equal(
		SkillRules.effectiveRank(c, state, "wuchtschlag", { "magic" }),
		5,
		"ohne Affinität"
	)
	Expect.equal(SkillRules.effectiveRank(c, state, "funkenlanze", { "magic" }), 0, "nicht gelernt")
	Expect.equal(SkillRules.effectiveRank(c, state, "gibtEsNicht", {}), 0, "unbekannt")
	Expect.equal(SkillRules.xpCap(c, ranged, "wuchtschlag"), 300, "Rang-XP-Grenze ohne Affinität")
	Expect.equal(SkillRules.xpCap(c, melee, "wuchtschlag"), 21000, "Rang-XP-Grenze mit Affinität")
end

tests["rankFromXp: Schwellen 0/12/40/110/300/750/1800/4200/9500/21000"] = function()
	local c = config()
	Expect.equal(SkillRules.rankFromXp(c, 0), 1, "0")
	Expect.equal(SkillRules.rankFromXp(c, 11.99), 1, "11,99")
	Expect.equal(SkillRules.rankFromXp(c, 12), 2, "12")
	Expect.equal(SkillRules.rankFromXp(c, 299), 4, "299")
	Expect.equal(SkillRules.rankFromXp(c, 300), 5, "300")
	Expect.equal(SkillRules.rankFromXp(c, 21000), 10, "21000")
	Expect.equal(SkillRules.rankFromXp(c, 99999), 10, "darüber")
end

tests["learn: Skill gelernt, Rang 1, Gedächtnis belegt, Eingabe unverändert, früherer Rang bleibt"] = function()
	local c = config()
	local ctx = SkillTestData.context(5, { "melee" }) -- 4 Punkte
	local state = SkillRules.newState()
	local updated, err = SkillRules.learn(c, state, ctx, "wuchtschlag")
	Expect.isNil(err, "Fehler")
	assert(updated, "Stand fehlt")
	Expect.equal(updated.known.wuchtschlag, true, "gelernt")
	Expect.equal(updated.ranks.wuchtschlag, 1, "Rang 1")
	Expect.equal(updated.rankXp.wuchtschlag, 0, "Rang-XP 0")
	Expect.isNil(state.known.wuchtschlag, "Eingabe unverändert")
	Expect.equal(SkillRules.memoryFree(c, updated, ctx), 3, "3 Punkte übrig")
	local denied, code = SkillRules.learn(c, updated, ctx, "wuchtschlag")
	Expect.isNil(denied, "schon gelernt")
	Expect.equal(code, "alreadyKnown")
	local broke, brokeCode =
		SkillRules.learn(c, state, SkillTestData.context(1, ALL), "wuchtschlag")
	Expect.isNil(broke, "ohne Gedächtnis")
	Expect.equal(brokeCode, "noMemory")

	-- Rang bleibt nach dem Vergessen: erneutes Lernen setzt ihn nicht zurück.
	local forgotten = stateWith({ wuchtschlag = 3 })
	forgotten.known.wuchtschlag = nil
	local again = SkillRules.learn(c, forgotten, ctx, "wuchtschlag")
	assert(again, "erneut gelernt")
	Expect.equal(again.ranks.wuchtschlag, 3, "Rang bleibt")
	Expect.equal(again.rankXp.wuchtschlag, 40, "Rang-XP bleiben")
end

tests["forget: bis Stufe 10 kostenlos, danach 2 × Stufe Gold; Slot leer, Rang und Rang-XP bleiben"] = function()
	local c = config()
	local state = stateWith({ wuchtschlag = 4, fusstritt = 1 })
	state.slots["2"] = "wuchtschlag"
	Expect.equal(SkillRules.forgetCost(c, 10), 0, "Stufe 10 frei")
	Expect.equal(SkillRules.forgetCost(c, 11), 22, "Stufe 11")
	Expect.equal(SkillRules.forgetCost(c, 50), 100, "Stufe 50")
	local result = SkillRules.forget(c, state, 10, 0, "wuchtschlag")
	assert(result, "vergessen")
	Expect.equal(result.cost, 0, "kostenlos")
	Expect.isNil(result.state.known.wuchtschlag, "nicht mehr gelernt")
	Expect.equal(result.state.ranks.wuchtschlag, 4, "Rang bleibt")
	Expect.equal(result.state.rankXp.wuchtschlag, 110, "Rang-XP bleiben")
	Expect.isNil(result.state.slots["2"], "Slot leer")
	Expect.equal(result.state.known.fusstritt, true, "anderer Skill bleibt")
	Expect.equal(state.known.wuchtschlag, true, "Eingabe unverändert")
	Expect.equal(state.slots["2"], "wuchtschlag", "Eingabe: Slot unverändert")

	local poor, code = SkillRules.forget(c, state, 30, 59, "wuchtschlag")
	Expect.isNil(poor, "zu wenig Gold")
	Expect.equal(code, "noGold")
	local paid = SkillRules.forget(c, state, 30, 60, "wuchtschlag")
	assert(paid, "bezahlt")
	Expect.equal(paid.cost, 60, "2 × 30")
	local _, notKnown = SkillRules.forget(c, state, 30, 999, "funkenlanze")
	Expect.equal(notKnown, "notKnown")
	local _, unknown = SkillRules.forget(c, state, 30, 999, "gibtEsNicht")
	Expect.equal(unknown, "unknownSkill")
	local _, invalid = SkillRules.forget(c, state, 30, -1, "wuchtschlag")
	Expect.equal(invalid, "invalid")
end

tests["addRankXp: Gutschrift, Rang-Aufstieg, Obergrenze, Rundung, Eingabe unverändert"] = function()
	local c = config()
	local melee = SkillTestData.context(100, { "melee" })
	local ranged = SkillTestData.context(100, { "ranged" })
	local state = stateWith({ wuchtschlag = 1 })
	state.rankXp.wuchtschlag = 0
	local first = SkillRules.addRankXp(c, state, melee, "wuchtschlag", 5.004)
	assert(first, "Gutschrift")
	Expect.equal(first.xp, 5, "auf 0,01 gerundet")
	Expect.equal(first.rank, 1, "noch Rang 1")
	Expect.equal(first.state.rankXp.wuchtschlag, 5, "gespeichert")
	Expect.equal(state.rankXp.wuchtschlag, 0, "Eingabe unverändert")
	local up = SkillRules.addRankXp(c, first.state, melee, "wuchtschlag", 7)
	assert(up, "Aufstieg")
	Expect.equal(up.oldRank, 1, "vorher")
	Expect.equal(up.rank, 2, "Rang 2 bei 12 Rang-XP")
	Expect.equal(up.state.ranks.wuchtschlag, 2, "Rang und Rang-XP gemeinsam")
	Expect.equal(up.gained, 7, "gutgeschrieben")

	-- Ohne Affinität endet es bei 300 (Rang 5).
	local near = stateWith({ wuchtschlag = 4 })
	near.rankXp.wuchtschlag = 299
	local capped = SkillRules.addRankXp(c, near, ranged, "wuchtschlag", 50)
	assert(capped, "bis zur Grenze")
	Expect.equal(capped.xp, 300, "gedeckelt")
	Expect.equal(capped.gained, 1, "nur der Rest")
	Expect.equal(capped.rank, 5, "Rang 5")
	Expect.isNil(SkillRules.addRankXp(c, capped.state, ranged, "wuchtschlag", 1), "Grenze erreicht")
	local above = SkillRules.addRankXp(c, capped.state, melee, "wuchtschlag", 1)
	assert(above, "mit Affinität geht es weiter")
	Expect.equal(above.xp, 301, "weiter")

	Expect.isNil(SkillRules.addRankXp(c, state, melee, "funkenlanze", 5), "nicht gelernt")
	Expect.isNil(SkillRules.addRankXp(c, state, melee, "gibtEsNicht", 5), "unbekannt")
	Expect.isNil(SkillRules.addRankXp(c, state, melee, "wuchtschlag", 0), "nichts")
	Expect.isNil(SkillRules.addRankXp(c, state, melee, "wuchtschlag", -3), "negativ")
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

tests["reset: erstes Mal kostenlos, danach 50 × Stufe Gold; alles vergessen, Ränge und Aufgabenpunkte bleiben"] = function()
	local c = config()
	local state = stateWith({ wuchtschlag = 2, funkenlanze = 1 })
	state.slots["1"] = "wuchtschlag"
	state.questPoints = 4
	state.memoryBonus = 2
	Expect.equal(SkillRules.resetCost(c, state, 30), 0, "erstes Mal frei")
	local first = SkillRules.reset(c, state, 30, 0)
	assert(first, "erstes Zurücksetzen")
	Expect.equal(first.cost, 0, "kostenlos")
	Expect.deepEqual(first.state.known, {}, "nichts mehr gelernt")
	Expect.equal(first.state.ranks.wuchtschlag, 2, "Rang bleibt")
	Expect.equal(first.state.rankXp.wuchtschlag, 12, "Rang-XP bleiben")
	Expect.deepEqual(first.state.slots, {}, "Slots leer")
	Expect.equal(first.state.questPoints, 4, "Aufgabenpunkte bleiben")
	Expect.equal(first.state.memoryBonus, 2, "Zusatzgedächtnis bleibt")
	Expect.equal(first.state.resetUsed, true, "kostenlose Möglichkeit verbraucht")
	Expect.equal(state.known.wuchtschlag, true, "Eingabe unverändert")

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
	local forgotten = stateWith({ wuchtschlag = 3 })
	forgotten.known.wuchtschlag = nil
	Expect.isNil(SkillRules.validate(c, forgotten, ctx), "vergessener Skill mit Rang")

	local function problem(mutate: (SkillRules.State) -> ()): string?
		local state = stateWith({ wuchtschlag = 3 })
		state.slots["1"] = "wuchtschlag"
		mutate(state)
		return SkillRules.validate(c, state, ctx)
	end
	Expect.truthy(SkillRules.validate(c, "kaputt", ctx), "keine Tabelle")
	Expect.truthy(SkillRules.validate(c, {}, ctx), "Felder fehlen")
	Expect.truthy(
		problem(function(s)
			s.ranks.gibtEsNicht = 1
		end),
		"unbekannter Skill"
	)
	Expect.truthy(
		problem(function(s)
			s.ranks.wuchtschlag = 11
		end),
		"Rang über 10"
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
			s.ranks.wuchtschlag = 4
		end),
		"Rang passt nicht zur Rang-XP"
	)
	Expect.truthy(
		problem(function(s)
			s.rankXp.wuchtschlag = -1
		end),
		"negative Rang-XP"
	)
	Expect.truthy(
		problem(function(s)
			s.rankXp.funkenlanze = 5
		end),
		"Rang-XP ohne Rang"
	)
	Expect.truthy(
		problem(function(s)
			s.known.funkenlanze = true
		end),
		"gelernt ohne Rang"
	)
	Expect.truthy(
		problem(function(s)
			s.memoryBonus = -1
		end),
		"negatives Zusatzgedächtnis"
	)
	Expect.truthy(
		problem(function(s)
			for _, id in { "wirbelhieb", "sturmlauf", "kampfschrei" } do
				s.known[id] = true
				s.ranks[id] = 1
			end
		end),
		"mehr Gedächtnis belegt als vorhanden"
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

tests["resourceCost: Wut und Energie fest, Mana = Grundkosten × (1 + Stufe / 10), aufgerundet"] = function()
	local c = config()
	Expect.equal(SkillRules.resourceCost(c, "wuchtschlag", 1), 15, "Wut Stufe 1")
	Expect.equal(SkillRules.resourceCost(c, "wuchtschlag", 99), 15, "Wut Stufe 99")
	Expect.equal(SkillRules.resourceCost(c, "gezielterSchuss", 50), 15, "Energie fest")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 50), 36, "Mana Stufe 50: 6 × 6")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 1), 7, "Mana Stufe 1: 6,6 aufgerundet")
	Expect.equal(SkillRules.resourceCost(c, "funkenlanze", 10), 12, "Mana Stufe 10: 6 × 2")
	Expect.equal(
		SkillRules.resourceCost(c, "wuchtschlag", 1, -0.1),
		14,
		"Rang-Bonus: 13,5 aufgerundet"
	)
	Expect.equal(SkillRules.resourceCost(c, "wuchtschlag", 1, 0), 15, "Faktor 0")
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

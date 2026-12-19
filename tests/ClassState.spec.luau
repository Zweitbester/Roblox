--!strict
-- Tests für ReplicatedStorage.Shared.ClassState (T-0028): Klassenpunkte und Ränge, Aneignung, Haupt-/
-- Nebenklasse, Attributbonus, freigeschaltete Skills, Lernen beim Lehrer und auf dem Klassenpfad,
-- Prüfung gespeicherter Stände. Regeln: design/systems/classes.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function catalog(): ClassCatalog.Config
	return ClassTestData.catalog()
end

local function started(c: ClassCatalog.Config, classId: string): ClassState.State
	local state = assert(ClassState.withStarter(c, ClassState.newState(), classId))
	return state
end

tests["Startklasse: voll gelernt, Rang 1, Hauptklasse; nur Grundklassen"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	Expect.equal(state.main, "krieger", "Hauptklasse")
	Expect.equal(ClassState.rankOf(c, state, "krieger"), 1, "Rang")
	Expect.truthy(ClassState.isLearned(state, "krieger"), "voll gelernt")
	Expect.isNil(ClassState.validate(c, state), "gültiger Stand")
	local _, notStarter = ClassState.withStarter(c, ClassState.newState(), "ritter")
	Expect.equal(notStarter, "notStarter", "Pfadklasse")
	local _, unknown = ClassState.withStarter(c, ClassState.newState(), "gibtEsNicht")
	Expect.equal(unknown, "unknownClass", "unbekannt")
end

tests["addKp: Rang steigt an den Grenzen, höchstens bis zur Meisterschaft, Eingabe bleibt unverändert"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local after, progress = ClassState.addKp(c, state, "krieger", 49)
	assert(after and progress, "Ergebnis fehlt")
	Expect.equal(progress.rankAfter, 1, "49 KP: noch Rang 1")
	local second, up = ClassState.addKp(c, after, "krieger", 1)
	assert(second and up, "Ergebnis fehlt")
	Expect.equal(up.rankBefore, 1, "vorher")
	Expect.equal(up.rankAfter, 2, "50 KP: Rang 2")
	Expect.equal(state.owned.krieger.kp, 0, "Eingabe unverändert")
	local capped, last = ClassState.addKp(c, second, "krieger", 1e9)
	assert(capped and last, "Ergebnis fehlt")
	Expect.equal(last.rankAfter, 10, "Meisterschaft")
	Expect.equal(capped.owned.krieger.kp, 2250, "KP auf Meisterschaft gekürzt")
	Expect.isNil(ClassState.validate(c, capped), "gekürzter Stand ist gültig")
end

tests["addKp: ungültige Mengen und fremde Klassen werden abgelehnt"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	for _, bad in { -1, 0 / 0, math.huge } do
		local result, _, err = ClassState.addKp(c, state, "krieger", bad)
		Expect.isNil(result, "Menge " .. tostring(bad))
		Expect.equal(err, "invalid", "Code " .. tostring(bad))
	end
	local _, _, notOwned = ClassState.addKp(c, state, "magier", 5)
	Expect.equal(notOwned, "notOwned", "Klasse nicht in der Sammlung")
	local _, _, text = ClassState.addKp(c, state, "krieger", "5")
	Expect.equal(text, "invalid", "Text statt Zahl")
end

tests["grantActive: Hauptklasse voll, Nebenklasse 50 %"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger", "magier" })
	state.sub = "magier"
	local after, progress = ClassState.grantActive(c, state, 100)
	assert(after and progress, "Ergebnis fehlt")
	Expect.equal(after.owned.krieger.kp, 100, "Hauptklasse")
	Expect.equal(after.owned.magier.kp, 50, "Nebenklasse")
	Expect.equal(#progress, 2, "zwei Fortschritte")
	local alone = ClassState.grantActive(c, started(c, "krieger"), 10)
	assert(alone, "Ergebnis fehlt")
	Expect.equal(alone.owned.krieger.kp, 10, "ohne Nebenklasse")
end

tests["kpFor: Kill im Stufenfenster ±5, Aufgabe 10, Boss 25"] = function()
	local c = catalog()
	Expect.equal(ClassState.kpFor(c, "kill", 0), 1, "gleiche Stufe")
	Expect.equal(ClassState.kpFor(c, "kill", 5), 1, "+5")
	Expect.equal(ClassState.kpFor(c, "kill", -5), 1, "-5")
	Expect.equal(ClassState.kpFor(c, "kill", 6), 0, "+6")
	Expect.equal(ClassState.kpFor(c, "kill", -6), 0, "-6")
	Expect.equal(ClassState.kpFor(c, "task"), 10, "Aufgabe")
	Expect.equal(ClassState.kpFor(c, "boss"), 25, "Boss")
	Expect.equal(ClassState.kpFor(c, "unbekannt"), 0, "unbekannte Quelle")
end

tests["Aneignung: Anteil wächst mit erspielten KP, bei 100 % wird die Klasse voll, Überschuss wird KP"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger" })
	-- Beispiel aus classes.md: seltene Klasse, Buch „selten“ → 35 % Start; 4 000 × 65 % = 2 600 KP bis 100 %.
	state.owned.ritter = { kp = 0, acquiring = { transfer = 0.35, earnedKp = 0 } }
	Expect.isNil(ClassState.validate(c, state), "gültig")
	Expect.near(ClassState.share(c, state, "ritter"), 0.35, 1e-9, "Anfangsanteil")
	Expect.equal(ClassState.rankOf(c, state, "ritter"), 0, "in Aneignung: kein Rang")
	local half, progress = ClassState.addKp(c, state, "ritter", 1300)
	assert(half and progress, "Ergebnis fehlt")
	Expect.near(ClassState.share(c, half, "ritter"), 0.675, 1e-9, "35 % + 1300 / 4000")
	Expect.equal(progress.completed, false, "noch nicht fertig")
	local done, fin = ClassState.addKp(c, half, "ritter", 1299)
	assert(done and fin, "Ergebnis fehlt")
	Expect.equal(fin.completed, false, "1 KP fehlt")
	local complete, last = ClassState.addKp(c, done, "ritter", 1 + 100)
	assert(complete and last, "Ergebnis fehlt")
	Expect.equal(last.completed, true, "100 % erreicht")
	Expect.equal(last.rankAfter, 1, "danach Rang 1")
	Expect.near(complete.owned.ritter.kp, 100, 1e-6, "Überschuss wird zu Klassenpunkten")
	Expect.isNil(complete.owned.ritter.acquiring, "Aneignung beendet")
	Expect.isNil(ClassState.validate(c, complete), "Stand gültig")
end

tests["Aneignung fließt nur mit KP, wenn die Klasse aktiv ist (Haupt- oder Nebenklasse)"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger" })
	state.owned.magier = { kp = 0, acquiring = { transfer = 0.2, earnedKp = 0 } }
	local inactive = ClassState.grantActive(c, state, 100)
	assert(inactive, "Ergebnis fehlt")
	Expect.equal(
		inactive.owned.magier.acquiring and inactive.owned.magier.acquiring.earnedKp,
		0,
		"inaktiv"
	)
	state.sub = "magier"
	local active = ClassState.grantActive(c, state, 100)
	assert(active, "Ergebnis fehlt")
	Expect.equal(
		active.owned.magier.acquiring and active.owned.magier.acquiring.earnedKp,
		50,
		"als Nebenklasse 50 %"
	)
end

tests["setActive: Haupt- und Nebenklasse wählen, Fehlerfälle"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger", "magier", "jaeger" })
	local updated = ClassState.setActive(c, state, "magier", "jaeger")
	assert(updated, "Wechsel fehlt")
	Expect.equal(updated.main, "magier", "Hauptklasse")
	Expect.equal(updated.sub, "jaeger", "Nebenklasse")
	Expect.equal(state.main, "krieger", "Eingabe unverändert")
	local cleared = ClassState.setActive(c, updated, "magier", "")
	assert(cleared, "Wechsel fehlt")
	Expect.isNil(cleared.sub, "leere Nebenklasse")
	local _, same = ClassState.setActive(c, state, "magier", "magier")
	Expect.equal(same, "sameClass", "gleiche Klasse")
	local _, notOwned = ClassState.setActive(c, state, "barde", nil)
	Expect.equal(notOwned, "notOwned", "nicht in der Sammlung")
	local _, unknown = ClassState.setActive(c, state, "gibtEsNicht", nil)
	Expect.equal(unknown, "unknownClass", "unbekannt")
	local _, invalid = ClassState.setActive(c, state, 5, nil)
	Expect.equal(invalid, "invalid", "Zahl statt Text")
end

tests["attributeBonus: nach Seltenheit, Verhältnis 2 : 1, Summe bleibt der Bonus"] = function()
	local c = catalog()
	local function bonus(classId: string): { [string]: number }
		return ClassState.attributeBonus(c, classId, "strength", "constitution")
	end
	Expect.deepEqual(bonus("krieger"), {}, "gewöhnlich +0")
	Expect.deepEqual(bonus("waechter"), { strength = 2, constitution = 1 }, "ungewöhnlich +3")
	Expect.deepEqual(bonus("ritter"), { strength = 4, constitution = 2 }, "selten +6")
	Expect.deepEqual(bonus("templer"), { strength = 7, constitution = 3 }, "episch +10")
	Expect.deepEqual(bonus("weltenwanderer"), { strength = 10, constitution = 5 }, "legendär +15")
	Expect.deepEqual(
		ClassState.attributeBonus(c, "ritter", "strength", "strength"),
		{ strength = 6 },
		"gleiches Haupt- und Zweitattribut"
	)
	Expect.deepEqual(
		ClassState.attributeBonus(c, "gibtEsNicht", "strength", "constitution"),
		{},
		"unbekannt"
	)
end

tests["unlockedSkills: Rang schaltet frei, Nebenklasse nur als „sub“, Aneignung zählt nicht"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger", "magier" })
	local rank1 = ClassState.unlockedSkills(c, state)
	Expect.deepEqual(rank1, { herausfordern = "main" }, "Rang 1: nur der Kennzeichen-Skill")
	state.owned.krieger.kp = ClassCatalog.kpForRank(c, "krieger", 3)
	local rank3 = ClassState.unlockedSkills(c, state)
	Expect.deepEqual(rank3, { herausfordern = "main", schildwall = "main" }, "Rang 3")
	state.owned.krieger.kp = ClassCatalog.masteryKp(c, "krieger")
	local mastered = ClassState.unlockedSkills(c, state)
	for _, skillId in { "herausfordern", "schildwall", "schildschlag", "bollwerkRuf" } do
		Expect.equal(mastered[skillId], "main", skillId)
	end
	state.sub = "magier"
	local withSub = ClassState.unlockedSkills(c, state)
	Expect.equal(withSub.elementwahl, "sub", "Rang-1-Skill der Nebenklasse")
	Expect.isNil(withSub.funkenlanze, "Zweig-Skills gehören nicht dazu")
	state.owned.magier = { kp = 0, acquiring = { transfer = 0.2, earnedKp = 0 } }
	local acquiring = ClassState.unlockedSkills(c, state)
	Expect.isNil(acquiring.elementwahl, "Nebenklasse in Aneignung gibt nichts")
end

tests["unlockedSkills: gleicher Skill in Haupt- und Nebenklasse zählt als „main“"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "ritter", "krieger" })
	state.sub = "krieger"
	local unlocked = ClassState.unlockedSkills(c, state)
	Expect.equal(unlocked.herausfordern, "main", "Ritter und Krieger haben ihn beide")
end

tests["Passivfaktor: Hauptklasse 1, Nebenklasse 0,5"] = function()
	local c = catalog()
	Expect.equal(ClassState.passiveFactor(c, "main"), 1, "main")
	Expect.equal(ClassState.passiveFactor(c, "sub"), 0.5, "sub")
end

tests["checkLearn: gewöhnliche Klasse beim Lehrer (Stufe 5, 200 Gold, Aufgabe)"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local function check(level: number, gold: number, task: boolean): (boolean, string, number)
		return ClassState.checkLearn(
			c,
			state,
			"magier",
			{ level = level, gold = gold, taskDone = task }
		)
	end
	local _, lowLevel = check(4, 1000, true)
	Expect.equal(lowLevel, "tooLowLevel", "Stufe 4")
	local _, noTask = check(5, 1000, false)
	Expect.equal(noTask, "taskMissing", "Aufgabe offen")
	local _, noGold = check(5, 199, true)
	Expect.equal(noGold, "noGold", "199 Gold")
	local ok, code, cost = check(5, 200, true)
	Expect.truthy(ok, "Stufe 5, 200 Gold, Aufgabe")
	Expect.equal(code, "ok", "Code")
	Expect.equal(cost, 200, "Kosten")
	local _, known =
		ClassState.checkLearn(c, state, "krieger", { level = 50, gold = 1000, taskDone = true })
	Expect.equal(known, "alreadyKnown", "schon in der Sammlung")
end

tests["learn: Klasse kommt voll gelernt auf Rang 1, Gold wird gemeldet, Eingabe bleibt unverändert"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local updated, gold =
		ClassState.learn(c, state, "magier", { level = 5, gold = 500, taskDone = true })
	assert(updated, "Lernen fehlt")
	Expect.equal(gold, 200, "Gold")
	Expect.equal(ClassState.rankOf(c, updated, "magier"), 1, "Rang 1")
	Expect.equal(updated.main, "krieger", "Hauptklasse bleibt")
	Expect.isNil(state.owned.magier, "Eingabe unverändert")
end

tests["Klassenpfad: ungewöhnlich braucht Grundklasse Rang 5 und Stufe 15, selten die Vorstufe auf Rang 10 und Stufe 30"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local ctx = { level = 15, gold = 0, taskDone = true }
	local _, lowRank = ClassState.checkLearn(c, state, "waechter", ctx)
	Expect.equal(lowRank, "needsBase", "Rang 1")
	state.owned.krieger.kp = ClassCatalog.kpForRank(c, "krieger", 4)
	local _, stillLow = ClassState.checkLearn(c, state, "waechter", ctx)
	Expect.equal(stillLow, "needsBase", "Rang 4")
	state.owned.krieger.kp = ClassCatalog.kpForRank(c, "krieger", 5)
	local _, lowLevel =
		ClassState.checkLearn(c, state, "waechter", { level = 14, gold = 0, taskDone = true })
	Expect.equal(lowLevel, "tooLowLevel", "Stufe 14")
	local _, noTask =
		ClassState.checkLearn(c, state, "waechter", { level = 15, gold = 0, taskDone = false })
	Expect.equal(noTask, "taskMissing", "Trainingsaufgabe offen")
	local ok = ClassState.checkLearn(c, state, "waechter", ctx)
	Expect.truthy(ok, "Rang 5, Stufe 15, Aufgabe")

	local rare = ClassTestData.owning(c, { "krieger", "waechter" })
	rare.owned.waechter.kp = ClassCatalog.kpForRank(c, "waechter", 9)
	local _, notMaster =
		ClassState.checkLearn(c, rare, "ritter", { level = 30, gold = 0, taskDone = true })
	Expect.equal(notMaster, "needsPrevious", "Vorstufe Rang 9")
	rare.owned.waechter.kp = ClassCatalog.masteryKp(c, "waechter")
	local _, level29 =
		ClassState.checkLearn(c, rare, "ritter", { level = 29, gold = 0, taskDone = true })
	Expect.equal(level29, "tooLowLevel", "Stufe 29")
	local rareOk =
		ClassState.checkLearn(c, rare, "ritter", { level = 30, gold = 0, taskDone = true })
	Expect.truthy(rareOk, "Vorstufe Rang 10, Stufe 30, Prüfung")
end

tests["Kombinations- und legendäre Klassen lassen sich nicht einfach lernen"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local ctx = { level = 100, gold = 1e6, taskDone = true }
	local _, combination = ClassState.checkLearn(c, state, "templer", ctx)
	Expect.equal(combination, "needsRecipe", "Kombinationsklasse")
	local _, legendary = ClassState.checkLearn(c, state, "bollwerk", ctx)
	Expect.equal(legendary, "legendary", "legendäre Klasse")
	local _, unknown = ClassState.checkLearn(c, state, "gibtEsNicht", ctx)
	Expect.equal(unknown, "unknownClass", "unbekannt")
end

tests["learnRecipe: bekanntes Rezept wird gemerkt, unbekanntes abgelehnt"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	local updated = ClassState.learnRecipe(c, state, "templer")
	assert(updated, "Rezept fehlt")
	Expect.truthy(updated.recipes.templer, "bekannt")
	Expect.isNil(state.recipes.templer, "Eingabe unverändert")
	local _, err = ClassState.learnRecipe(c, state, "gibtEsNicht")
	Expect.equal(err, "unknownRecipe", "unbekannt")
end

tests["trainingFor: neuer Tag setzt Zähler zurück, die epische Sperre bleibt"] = function()
	local c = catalog()
	local state = started(c, "krieger")
	state.training = { day = 100, learned = { krieger = true }, taught = 2, lastEpicTaughtAt = 555 }
	local same = ClassState.trainingFor(state, 100)
	Expect.equal(same.taught, 2, "gleicher Tag")
	Expect.truthy(same.learned.krieger, "gleicher Tag: gelernt")
	local nextDay = ClassState.trainingFor(state, 101)
	Expect.equal(nextDay.day, 101, "neuer Tag")
	Expect.equal(nextDay.taught, 0, "Zähler zurückgesetzt")
	Expect.isNil(nextDay.learned.krieger, "gelernt zurückgesetzt")
	Expect.equal(nextDay.lastEpicTaughtAt, 555, "epische Sperre bleibt")
	Expect.equal(state.training.taught, 2, "Eingabe unverändert")
end

tests["describe: seltenste Klasse zuerst, Rang, Fortschritt und Aneignung"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger", "ritter" })
	state.owned.ritter.kp = ClassCatalog.kpForRank(c, "ritter", 2)
	state.owned.magier = { kp = 0, acquiring = { transfer = 0.5, earnedKp = 150 } }
	local view = ClassState.describe(c, state)
	Expect.equal(view.classes[1].id, "ritter", "selten vor gewöhnlich")
	Expect.equal(view.classes[1].rank, 2, "Rang")
	Expect.equal(view.classes[1].kpToNext, 400, "bis Rang 3: 200 × 2")
	Expect.equal(view.classes[2].id, "krieger", "alphabetisch bei gleicher Seltenheit")
	Expect.equal(view.classes[3].id, "magier", "Magier")
	Expect.equal(view.classes[3].acquiring, true, "in Aneignung")
	Expect.near(view.classes[3].share, 0.5 + 150 / 600, 1e-9, "Anteil: 50 % + 150 / 600")
	Expect.equal(view.classes[3].rank, 0, "kein Rang")
	Expect.equal(view.main, "krieger", "Hauptklasse")
end

tests["validate: beschädigte Stände werden erkannt"] = function()
	local c = catalog()
	local function broken(change: (any) -> ()): string?
		local state: any = started(c, "krieger")
		change(state)
		return ClassState.validate(c, state)
	end
	Expect.isNil(broken(function() end), "unveränderter Stand ist gültig")
	Expect.truthy(
		broken(function(s)
			s.owned.krieger.kp = -1
		end),
		"negative KP"
	)
	Expect.truthy(
		broken(function(s)
			s.owned.krieger.kp = 99999
		end),
		"KP über Meisterschaft"
	)
	Expect.truthy(
		broken(function(s)
			s.owned.gibtEsNicht = { kp = 0 }
		end),
		"unbekannte Klasse"
	)
	Expect.truthy(
		broken(function(s)
			s.main = "magier"
		end),
		"Hauptklasse nicht in der Sammlung"
	)
	Expect.truthy(
		broken(function(s)
			s.owned.magier = { kp = 0 }
			s.sub = "krieger"
		end),
		"Nebenklasse gleich Hauptklasse"
	)
	Expect.truthy(
		broken(function(s)
			s.owned.magier = { kp = 0, acquiring = { transfer = 0.9, earnedKp = 9999 } }
		end),
		"Aneignung über 100 %"
	)
	Expect.truthy(
		broken(function(s)
			s.owned.bollwerk = { kp = 0 }
			s.owned.hortbrecher = { kp = 0 }
		end),
		"zwei legendäre Klassen"
	)
	Expect.truthy(
		broken(function(s)
			s.recipes.gibtEsNicht = true
		end),
		"unbekanntes Rezept"
	)
	Expect.truthy(
		broken(function(s)
			s.training.taught = -1
		end),
		"Trainingszähler negativ"
	)
	Expect.truthy(
		broken(function(s)
			s.owned = nil
		end),
		"owned fehlt"
	)
	Expect.equal(ClassState.validate(c, "kaputt"), "classes ist keine Tabelle", "keine Tabelle")
end

tests["newState ist gültig, copy ist tief"] = function()
	local c = catalog()
	local state = ClassState.newState()
	Expect.isNil(ClassState.validate(c, state), "leere Sammlung")
	local seeded = started(c, "krieger")
	local copy = ClassState.copy(seeded)
	copy.owned.krieger.kp = 77
	copy.recipes.templer = true
	copy.training.learned.krieger = true
	Expect.equal(seeded.owned.krieger.kp, 0, "KP")
	Expect.isNil(seeded.recipes.templer, "Rezepte")
	Expect.isNil(seeded.training.learned.krieger, "Training")
end

return tests

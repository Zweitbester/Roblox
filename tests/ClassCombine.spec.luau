--!strict
-- Tests für ReplicatedStorage.Shared.ClassCombine (T-0028): Kombination nach Rezept (D-0008): Prüfungen
-- in fester Reihenfolge, Kosten je Seltenheit, Eingänge werden verbraucht. Regeln: classes.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassCombine = require(ReplicatedStorage.Shared.ClassCombine)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)

local SECONDS_PER_DAY = 86400
local NOW = 10000000

local tests: { [string]: () -> () } = {}

local function catalog(): ClassCatalog.Config
	return ClassTestData.catalog()
end

local function context(
	level: number,
	gold: number,
	met: { [string]: boolean }?
): ClassCombine.Context
	return { level = level, gold = gold, now = NOW, met = met or {} }
end

-- Alles, was eine epische Kombination verlangt.
local function epicContext(): ClassCombine.Context
	return context(60, 20000, { attunementStone = true, groupExam = true })
end

local function epicState(c: ClassCatalog.Config): ClassState.State
	return ClassTestData.mastered(c, { "ritter", "priester" })
end

tests["epische Kombination: Plan nennt Ergebnis, Seltenheit, Kosten und Anforderungen"] = function()
	local c = catalog()
	local plan, code =
		ClassCombine.check(c, epicState(c), "ritter", "priester", "templer", epicContext())
	assert(plan, tostring(code))
	Expect.equal(plan.result, "templer", "Ergebnis")
	Expect.equal(plan.resultRarity, "epic", "Seltenheit")
	Expect.equal(plan.cost.gold, 20000, "Gold")
	Expect.equal(plan.cost.minLevel, 60, "Stufe")
	Expect.equal(plan.cost.cooldownDays, 14, "Abklingzeit")
	Expect.deepEqual(plan.required, { "attunementStone", "groupExam" }, "Anforderungen")
	Expect.isNil(code, "kein Code")
end

tests["die Reihenfolge der gewählten Eingänge ist egal"] = function()
	local c = catalog()
	local plan = ClassCombine.check(c, epicState(c), "priester", "ritter", "templer", epicContext())
	Expect.truthy(plan, "umgekehrt")
end

tests["ungewöhnliche Kombination: nur Gold, keine Anforderungen"] = function()
	local c = catalog()
	local state = ClassTestData.mastered(c, { "krieger", "kleriker" })
	local plan, code =
		ClassCombine.check(c, state, "krieger", "kleriker", "feldkaplan", context(1, 500))
	assert(plan, tostring(code))
	Expect.equal(plan.resultRarity, "uncommon", "Seltenheit")
	Expect.equal(plan.cost.gold, 500, "Gold")
	Expect.equal(#plan.required, 0, "keine Anforderungen")
	local _, noGold =
		ClassCombine.check(c, state, "krieger", "kleriker", "feldkaplan", context(1, 499))
	Expect.equal(noGold, "noGold", "499 Gold")
end

tests["seltene Kombination: Themenmaterial und Einzelprüfung nachweisen, 3000 Gold"] = function()
	local c = catalog()
	local state = ClassTestData.mastered(c, { "waechter", "elementarist" })
	local function check(met: { [string]: boolean }, gold: number): (ClassCombine.Plan?, string?)
		return ClassCombine.check(
			c,
			state,
			"waechter",
			"elementarist",
			"zauberklinge",
			context(1, gold, met)
		)
	end
	local _, noGold = check({ themeMaterial = true, soloExam = true }, 2999)
	Expect.equal(noGold, "noGold", "2999 Gold")
	local _, noMaterial = check({ soloExam = true }, 3000)
	Expect.equal(noMaterial, "requirementMissing:themeMaterial", "Material fehlt")
	local _, noExam = check({ themeMaterial = true }, 3000)
	Expect.equal(noExam, "requirementMissing:soloExam", "Prüfung fehlt")
	local _, falseFlag = check({ themeMaterial = false, soloExam = true }, 3000)
	Expect.equal(falseFlag, "requirementMissing:themeMaterial", "false zählt nicht als erfüllt")
	local plan = check({ themeMaterial = true, soloExam = true }, 3000)
	assert(plan, "sollte gehen")
	Expect.deepEqual(plan.required, { "themeMaterial", "soloExam" }, "Anforderungen")
end

tests["epische Kombination: Einklangsstein und Gruppenprüfung, Stufe 60, 20000 Gold"] = function()
	local c = catalog()
	local state = epicState(c)
	local function check(level: number, gold: number, met: { [string]: boolean }): string?
		local _, code =
			ClassCombine.check(c, state, "ritter", "priester", "templer", context(level, gold, met))
		return code
	end
	Expect.equal(
		check(59, 20000, { attunementStone = true, groupExam = true }),
		"tooLowLevel",
		"Stufe 59"
	)
	Expect.equal(
		check(60, 19999, { attunementStone = true, groupExam = true }),
		"noGold",
		"19999 Gold"
	)
	Expect.equal(
		check(60, 20000, { groupExam = true }),
		"requirementMissing:attunementStone",
		"Einklangsstein fehlt"
	)
	Expect.equal(
		check(60, 20000, { attunementStone = true }),
		"requirementMissing:groupExam",
		"Gruppenprüfung fehlt"
	)
	Expect.isNil(check(60, 20000, { attunementStone = true, groupExam = true }), "alles erfüllt")
end

tests["check: ungültige Eingaben, unbekanntes Rezept, falsche Eingänge"] = function()
	local c = catalog()
	local state = epicState(c)
	local ctx = epicContext()
	local _, number = ClassCombine.check(c, state, 5, "priester", "templer", ctx)
	Expect.equal(number, "invalid", "Zahl als Klasse")
	local _, missing = ClassCombine.check(c, state, "ritter", "priester", nil, ctx)
	Expect.equal(missing, "invalid", "Rezept fehlt")
	local _, unknown = ClassCombine.check(c, state, "ritter", "priester", "gibtEsNicht", ctx)
	Expect.equal(unknown, "unknownRecipe", "unbekanntes Rezept")
	local _, mismatch = ClassCombine.check(c, state, "ritter", "krieger", "templer", ctx)
	Expect.equal(mismatch, "inputsMismatch", "falscher zweiter Eingang")
	local _, twice = ClassCombine.check(c, state, "ritter", "ritter", "templer", ctx)
	Expect.equal(twice, "inputsMismatch", "zweimal dieselbe Klasse")
end

tests["check: Rezept unbekannt, Klasse fehlt, nicht gemeistert, Ergebnis schon vorhanden"] = function()
	local c = catalog()
	local ctx = epicContext()

	local unknownRecipe = epicState(c)
	unknownRecipe.recipes.templer = nil
	local _, recipeUnknown =
		ClassCombine.check(c, unknownRecipe, "ritter", "priester", "templer", ctx)
	Expect.equal(recipeUnknown, "recipeUnknown", "Rezept nicht entdeckt")

	local missing = epicState(c)
	missing.owned.priester = nil
	local _, notOwned = ClassCombine.check(c, missing, "ritter", "priester", "templer", ctx)
	Expect.equal(notOwned, "notOwned", "Klasse fehlt")

	local rank9 = epicState(c)
	rank9.owned.priester.kp = ClassCatalog.kpForRank(c, "priester", 9)
	local _, notMastered = ClassCombine.check(c, rank9, "ritter", "priester", "templer", ctx)
	Expect.equal(notMastered, "notMastered", "Rang 9")

	local acquiring = epicState(c)
	acquiring.owned.priester = { kp = 0, acquiring = { transfer = 0.6, earnedKp = 0 } }
	local _, partial = ClassCombine.check(c, acquiring, "ritter", "priester", "templer", ctx)
	Expect.equal(partial, "notMastered", "noch in Aneignung")

	local owned = epicState(c)
	owned.owned.templer = { kp = 0 }
	local _, alreadyOwned = ClassCombine.check(c, owned, "ritter", "priester", "templer", ctx)
	Expect.equal(alreadyOwned, "alreadyOwned", "Ergebnis schon in der Sammlung")
end

tests["epische Abklingzeit: 14 Tage nach der letzten epischen Kombination"] = function()
	local c = catalog()
	local state = epicState(c)
	local ctx = epicContext()
	state.lastEpicCombineAt = NOW - 13 * SECONDS_PER_DAY
	local _, cooling = ClassCombine.check(c, state, "ritter", "priester", "templer", ctx)
	Expect.equal(cooling, "cooldown", "nach 13 Tagen")
	state.lastEpicCombineAt = NOW - 14 * SECONDS_PER_DAY
	local plan = ClassCombine.check(c, state, "ritter", "priester", "templer", ctx)
	Expect.truthy(plan, "nach genau 14 Tagen")
	-- Nicht-epische Kombinationen kennen keine Abklingzeit.
	local other = ClassTestData.mastered(c, { "krieger", "kleriker" })
	other.lastEpicCombineAt = NOW
	local free = ClassCombine.check(c, other, "krieger", "kleriker", "feldkaplan", context(1, 500))
	Expect.truthy(free, "ungewöhnlich ohne Abklingzeit")
end

tests["apply: Eingänge verlassen die Sammlung, Ergebnis kommt auf Rang 1, Eingabe bleibt unverändert"] = function()
	local c = catalog()
	local state = ClassTestData.mastered(c, { "krieger", "ritter", "priester" })
	local plan =
		assert(ClassCombine.check(c, state, "ritter", "priester", "templer", epicContext()))
	local updated = ClassCombine.apply(state, plan, NOW)
	Expect.isNil(updated.owned.ritter, "Eingang A verbraucht")
	Expect.isNil(updated.owned.priester, "Eingang B verbraucht")
	Expect.truthy(updated.owned.krieger, "andere Klassen bleiben")
	Expect.equal(ClassState.rankOf(c, updated, "templer"), 1, "Ergebnis Rang 1")
	Expect.equal(updated.owned.templer.kp, 0, "Ergebnis ohne Klassenpunkte")
	Expect.equal(updated.lastEpicCombineAt, NOW, "Abklingzeit beginnt")
	Expect.truthy(updated.recipes.templer, "Rezepte bleiben")
	Expect.truthy(state.owned.ritter, "Eingabe unverändert")
	Expect.isNil(state.lastEpicCombineAt, "Eingabe ohne Abklingzeit")
	Expect.isNil(ClassState.validate(c, updated), "Ergebnis ist ein gültiger Stand")
end

tests["apply: das Ergebnis übernimmt die Rolle als Haupt- oder Nebenklasse"] = function()
	local c = catalog()
	local both = ClassTestData.mastered(c, { "ritter", "priester" }, true)
	local plan = assert(ClassCombine.check(c, both, "ritter", "priester", "templer", epicContext()))
	local merged = ClassCombine.apply(both, plan, NOW)
	Expect.equal(merged.main, "templer", "Hauptklasse")
	Expect.isNil(merged.sub, "Nebenklasse entfällt")
	Expect.isNil(ClassState.validate(c, merged), "gültig")

	local subOnly = ClassTestData.mastered(c, { "krieger", "ritter", "priester" })
	subOnly.sub = "priester"
	local subPlan =
		assert(ClassCombine.check(c, subOnly, "ritter", "priester", "templer", epicContext()))
	local result = ClassCombine.apply(subOnly, subPlan, NOW)
	Expect.equal(result.main, "krieger", "Hauptklasse bleibt")
	Expect.equal(result.sub, "templer", "Nebenklasse")
	Expect.isNil(ClassState.validate(c, result), "gültig")

	local unrelated = ClassTestData.mastered(c, { "krieger", "ritter", "priester" })
	local plain = ClassCombine.apply(unrelated, subPlan, NOW)
	Expect.equal(plain.main, "krieger", "unbeteiligte Hauptklasse")
	Expect.isNil(plain.sub, "keine Nebenklasse")
end

tests["apply: nicht-epische Kombination setzt keine Abklingzeit"] = function()
	local c = catalog()
	local state = ClassTestData.mastered(c, { "krieger", "kleriker" })
	local plan =
		assert(ClassCombine.check(c, state, "krieger", "kleriker", "feldkaplan", context(1, 500)))
	local updated = ClassCombine.apply(state, plan, NOW)
	Expect.isNil(updated.lastEpicCombineAt, "keine Abklingzeit")
	Expect.truthy(updated.owned.feldkaplan, "Ergebnis")
end

tests["alle 16 Rezepte lassen sich mit erfüllten Voraussetzungen kombinieren"] = function()
	local c = catalog()
	local all = { themeMaterial = true, soloExam = true, attunementStone = true, groupExam = true }
	for _, recipeId in c.recipeIds do
		local recipe = c.recipes[recipeId]
		local state = ClassTestData.mastered(c, { recipe.inputs[1], recipe.inputs[2] })
		local plan, code = ClassCombine.check(
			c,
			state,
			recipe.inputs[1],
			recipe.inputs[2],
			recipeId,
			context(100, 1e9, all)
		)
		assert(plan, recipeId .. ": " .. tostring(code))
		Expect.equal(plan.result, recipe.result, recipeId)
		local updated = ClassCombine.apply(state, plan, NOW)
		Expect.isNil(ClassState.validate(c, updated), recipeId .. " gültig")
	end
end

tests["visible: Silhouette erst, wenn ein Eingang gemeistert ist; bekannte Rezepte immer"] = function()
	local c = catalog()
	local none = ClassTestData.owning(c, { "krieger" })
	Expect.equal(#ClassCombine.visible(c, none), 0, "nichts gemeistert, nichts bekannt")

	local state = ClassTestData.owning(c, { "ritter" })
	state.owned.ritter.kp = ClassCatalog.masteryKp(c, "ritter")
	local list = ClassCombine.visible(c, state)
	local ids: { string } = {}
	for _, view in list do
		table.insert(ids, view.recipeId)
		Expect.equal(view.known, false, view.recipeId .. " unbekannt")
		Expect.equal(view.ready, false, view.recipeId .. " nicht bereit")
	end
	Expect.deepEqual(
		ids,
		{ "klingenfuerst", "runenritter", "templer" },
		"Rezepte mit Ritter, nach Id"
	)

	state.recipes.templer = true
	state.owned.priester = { kp = ClassCatalog.masteryKp(c, "priester") }
	for _, view in ClassCombine.visible(c, state) do
		if view.recipeId == "templer" then
			Expect.truthy(view.known, "templer bekannt")
			Expect.truthy(view.ready, "beide Eingänge gemeistert")
			Expect.equal(view.result, "templer", "Ergebnis")
			Expect.deepEqual(view.inputs, { "ritter", "priester" }, "Eingänge")
		end
	end

	local known = ClassTestData.owning(c, { "krieger" })
	known.recipes.feldkaplan = true
	local knownList = ClassCombine.visible(c, known)
	Expect.equal(#knownList, 1, "bekanntes Rezept ohne Meisterschaft")
	Expect.equal(knownList[1].ready, false, "nicht bereit")
end

tests["requirementNames: vier Anforderungen, die Liste ist eine Kopie"] = function()
	local names = ClassCombine.requirementNames()
	Expect.deepEqual(
		names,
		{ "themeMaterial", "soloExam", "attunementStone", "groupExam" },
		"Namen"
	)
	table.insert(names, "x")
	Expect.equal(#ClassCombine.requirementNames(), 4, "Kopie")
end

return tests

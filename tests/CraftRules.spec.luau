--!strict
-- Tests für ReplicatedStorage.Shared.CraftRules (T-0029): Laden, Rezepte, Qualitätsformel, Berufs-XP,
-- Startprüfung, Tausch Zutaten -> Gegenstand, Minispiel Taktschmieden (Zeiger, Zone, Wertung, Plausibilität).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local CraftTestData = require(script.Parent.CraftTestData)
local Expect = require(script.Parent.Expect)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local tests: { [string]: () -> () } = {}

local items = CraftTestData.items()
local config = CraftTestData.config(items)

local function recipe(id: string): CraftRules.Recipe
	return assert(config.recipes[id], "Rezept fehlt: " .. id)
end

local function quality(overrides: { [string]: any }): CraftRules.QualityResult
	local input: { [string]: any } = {
		minigameScore = 0,
		professionLevel = 1,
		recipeLevel = 1,
		catalyst = nil,
		coreRecipe = false,
		isMain = true,
	}
	for key, value in overrides do
		input[key] = value
	end
	return CraftRules.quality(config, input :: any)
end

-- Laden und Rezepte --------------------------------------------------------------------------------------

tests["Laden: zwei Berufe, Stationen und Rezepte nur für Schmied und Lederer"] = function()
	Expect.deepEqual(config.professions, { "schmied", "lederer" }, "Berufe")
	Expect.truthy(next(config.stations) ~= nil, "Stationen")
	local count = 0
	for _, id in config.recipeOrder do
		local r = config.recipes[id]
		Expect.truthy(r.profession == "schmied" or r.profession == "lederer", "Beruf von " .. id)
		count += 1
	end
	Expect.truthy(count >= 20, "mindestens 20 Rezepte")
end

tests["Rezept: Stufen, Zutaten und Mindeststufe folgen recipes.json"] = function()
	local first = recipe("heavy.chest.t1.1")
	Expect.equal(first.recipeLevel, 2, "Rezeptstufe")
	Expect.equal(first.itemLevel, 4, "Gegenstandsstufe = 2 × Rezeptstufe")
	Expect.equal(first.profession, "schmied", "Beruf")
	Expect.equal(first.inputs["mid.bar.1"], 5, "Barren")
	Expect.equal(first.inputs["mid.leather.1"], 1, "Leder")
	Expect.equal(first.minProfessionLevel, config.startRecipeMinLevel, "Startrezept: Mindeststufe")
	local later = recipe("heavy.chest.t2.1")
	Expect.equal(later.recipeLevel, 7, "Stufe 7")
	Expect.equal(later.itemLevel, 14, "Gegenstandsstufe 14")
	Expect.equal(later.inputs["mid.bar.2"], 5, "Zutatenstufe folgt dem Thema")
	Expect.equal(later.minProfessionLevel, 7, "Mindeststufe = Rezeptstufe")
end

tests["Jedes Rezept erzeugt einen gültigen Gegenstand mit gültigen Zutaten-Ids"] = function()
	for _, id in config.recipeOrder do
		local r = config.recipes[id]
		local product, err = CraftRules.product(items, r, "common")
		Expect.truthy(product ~= nil, id .. ": " .. tostring(err))
		for stackId in r.inputs do
			Expect.truthy(ItemCatalog.info(items, stackId) ~= nil, id .. " Zutat " .. stackId)
		end
	end
end

tests["Bekannte Rezepte: Startrezepte (Stufe <= 4) ja, höhere erst nach dem Lernen"] = function()
	local crafting = CraftTestData.emptyCrafting()
	Expect.truthy(CraftRules.isKnown(config, crafting, recipe("heavy.chest.t1.2")), "Stufe 4")
	Expect.truthy(not CraftRules.isKnown(config, crafting, recipe("heavy.chest.t2.1")), "Stufe 7")
	crafting.recipes["heavy.chest.t2.1"] = true
	Expect.truthy(CraftRules.isKnown(config, crafting, recipe("heavy.chest.t2.1")), "gelernt")
end

-- Qualitätsformel ----------------------------------------------------------------------------------------

tests["Qualität: E = 0,8 × M + B + K"] = function()
	local r =
		quality({ minigameScore = 100, professionLevel = 17, recipeLevel = 7, catalyst = "II" })
	Expect.near(r.e, 80 + 10 + 10, 1e-9, "E")
	Expect.equal(r.bonus, 10, "B")
	Expect.equal(r.catalystBonus, 10, "K")
end

tests["Qualität: Stufengrenzen nach der Tabelle der Spec"] = function()
	Expect.equal(quality({ minigameScore = 0 }).tier, "poor", "E 0")
	Expect.equal(quality({ minigameScore = 24 }).tier, "poor", "E 19,2")
	Expect.equal(quality({ minigameScore = 25 }).tier, "common", "E 20")
	Expect.equal(quality({ minigameScore = 61 }).tier, "common", "E 48,8")
	Expect.equal(quality({ minigameScore = 63 }).tier, "uncommon", "E 50,4")
	Expect.equal(quality({ minigameScore = 87 }).tier, "uncommon", "E 69,6")
	Expect.equal(quality({ minigameScore = 88 }).tier, "rare", "E 70,4")
	Expect.equal(quality({ minigameScore = 100 }).tier, "rare", "E 80")
	local epic = quality({ minigameScore = 100, professionLevel = 11 })
	Expect.equal(epic.tier, "epic", "E 90")
	Expect.equal(epic.factor, 1.36, "Faktor Episch")
end

tests["Qualität: Berufsbonus ist min(10, Berufsstufe - Rezeptstufe) und nie negativ"] = function()
	Expect.equal(quality({ professionLevel = 40, recipeLevel = 7 }).bonus, 10, "Deckel")
	Expect.equal(quality({ professionLevel = 9, recipeLevel = 7 }).bonus, 2, "Differenz")
	Expect.equal(quality({ professionLevel = 1, recipeLevel = 4 }).bonus, 0, "Anfänger ohne Malus")
end

tests["Qualität: Katalysator I, II, III gibt +5, +10, +15 und hebt die Stufe"] = function()
	local function with(catalyst: string?): CraftRules.QualityResult
		return quality({
			minigameScore = 80,
			professionLevel = 11,
			recipeLevel = 1,
			catalyst = catalyst,
		})
	end
	Expect.near(with(nil).e, 74, 1e-9, "ohne")
	Expect.near(with("I").e, 79, 1e-9, "I")
	Expect.near(with("II").e, 84, 1e-9, "II")
	Expect.near(with("III").e, 89, 1e-9, "III")
	Expect.equal(with("II").tier, "rare", "II")
	Expect.equal(with("III").tier, "epic", "III")
end

tests["Ruhiger Modus: M = 40 ergibt ohne Katalysator immer gewöhnlich, höchstens ungewöhnlich mit allem"] = function()
	for bonusLevel = 0, 10 do
		local r = quality({
			minigameScore = config.calmScore,
			professionLevel = 1 + bonusLevel,
			recipeLevel = 1,
		})
		Expect.equal(r.tier, "common", "Bonus " .. bonusLevel)
	end
	local best = quality({
		minigameScore = config.calmScore,
		professionLevel = 20,
		recipeLevel = 1,
		catalyst = "III",
	})
	Expect.near(best.e, 57, 1e-9, "max. E = 32 + 10 + 15")
	Expect.equal(best.tier, "uncommon", "höchstens ungewöhnlich")
end

tests["Legendär nur bei Kernrezept: gleiche Eingaben, normales Rezept ergibt Episch"] = function()
	local function run(core: boolean): CraftRules.QualityResult
		return quality({
			minigameScore = 100,
			professionLevel = 50,
			recipeLevel = 40,
			catalyst = "III",
			isMain = true,
			coreRecipe = core,
		})
	end
	Expect.equal(run(false).tier, "epic", "normales Rezept")
	Expect.equal(run(true).tier, "legendary", "Kernrezept")
	Expect.equal(run(true).factor, 1.5, "Faktor Legendär")
end

tests["Legendär braucht zusätzlich M >= 95, Hauptberuf Stufe 50 und Katalysator >= II"] = function()
	local function legendary(overrides: { [string]: any }): string
		local o: { [string]: any } = {
			minigameScore = 100,
			professionLevel = 50,
			recipeLevel = 40,
			catalyst = "III",
			coreRecipe = true,
			isMain = true,
		}
		for key, value in overrides do
			o[key] = value
		end
		return quality(o).tier
	end
	Expect.equal(legendary({}), "legendary", "alles erfüllt")
	Expect.equal(legendary({ minigameScore = 94 }), "epic", "M < 95")
	Expect.equal(legendary({ isMain = false }), "epic", "kein Hauptberuf")
	Expect.equal(legendary({ professionLevel = 49 }), "epic", "Stufe 49")
	Expect.equal(legendary({ catalyst = "I" }), "epic", "Katalysator I")
	Expect.equal(legendary({ catalyst = "II" }), "legendary", "Katalysator II reicht")
end

-- Berufs-XP -----------------------------------------------------------------------------------------------

tests["Berufs-XP: 10 × Rezeptstufe, halbiert ab 10 Stufen darüber, 0 ab 20"] = function()
	Expect.equal(CraftRules.craftXp(config, 7, 7), 70, "gleich")
	Expect.equal(CraftRules.craftXp(config, 7, 16), 70, "9 darüber")
	Expect.equal(CraftRules.craftXp(config, 7, 17), 35, "10 darüber")
	Expect.equal(CraftRules.craftXp(config, 7, 26), 35, "19 darüber")
	Expect.equal(CraftRules.craftXp(config, 7, 27), 0, "20 darüber")
end

tests["Berufsstufen: s -> s + 1 kostet 100 × s XP, mehrere Stufen auf einmal möglich"] = function()
	local p: CraftRules.Progress = { level = 1, xp = 90, main = true }
	local up, gained = CraftRules.addXp(config, p, 20)
	Expect.equal(up.level, 2, "Stufe 2")
	Expect.equal(up.xp, 10, "Rest")
	Expect.equal(gained, 1, "eine Stufe")
	Expect.equal(p.level, 1, "Eingabe unverändert")
	local multi, gainedMulti = CraftRules.addXp(config, { level = 1, xp = 0, main = true }, 350)
	Expect.equal(multi.level, 3, "100 + 200 -> Stufe 3")
	Expect.equal(multi.xp, 50, "Rest 50")
	Expect.equal(gainedMulti, 2, "zwei Stufen")
end

tests["Berufsstufen: Nebenberuf endet bei 25, Hauptberuf bei 50, darüber verfällt XP"] = function()
	local side = CraftRules.addXp(config, { level = 24, xp = 0, main = false }, 100000)
	Expect.equal(side.level, 25, "Nebenberuf Obergrenze")
	Expect.equal(side.xp, 0, "XP verfällt")
	local main = CraftRules.addXp(config, { level = 49, xp = 0, main = true }, 100000)
	Expect.equal(main.level, 50, "Hauptberuf Obergrenze")
	Expect.equal(CraftRules.levelCap(config, true), 50, "cap main")
	Expect.equal(CraftRules.levelCap(config, false), 25, "cap side")
end

tests["Hauptberufe: die ersten zwei sind Hauptberuf, ein dritter nicht"] = function()
	local crafting = CraftTestData.emptyCrafting()
	Expect.equal(CraftRules.progressOf(config, crafting, "schmied").main, true, "erster")
	crafting.professions.schmied = { level = 3, xp = 0, main = true }
	crafting.professions.lederer = { level = 1, xp = 0, main = true }
	local third = CraftRules.progressOf(config, crafting, "alchemist")
	Expect.equal(third.main, false, "dritter")
	Expect.equal(third.level, config.startProfessionLevel, "Startstufe")
	Expect.equal(CraftRules.progressOf(config, crafting, "schmied").level, 3, "vorhandener Stand")
end

-- Startprüfung (Rezeptprüfung) ------------------------------------------------------------------------------

tests["Start: Rezept bekannt, Stufe und Zutaten reichen"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 1)
	local checked, code =
		CraftRules.checkStart(config, items, CraftTestData.emptyCrafting(), state, r.id, nil)
	Expect.equal(code, "ok", "Code")
	Expect.truthy(checked == r, "Rezept")
end

tests["Start: unbekanntes, nicht gelerntes Rezept und zu niedrige Berufsstufe werden abgelehnt"] = function()
	local state = CraftTestData.stateWithInputs(recipe("heavy.chest.t2.1"), 1)
	local crafting = CraftTestData.emptyCrafting()
	local _, unknown = CraftRules.checkStart(config, items, crafting, state, "nix.t1.1", nil)
	Expect.equal(unknown, "unknownRecipe", "unbekannt")
	local _, notKnown =
		CraftRules.checkStart(config, items, crafting, state, "heavy.chest.t2.1", nil)
	Expect.equal(notKnown, "notKnown", "nicht gelernt")
	crafting.recipes["heavy.chest.t2.1"] = true
	local _, low = CraftRules.checkStart(config, items, crafting, state, "heavy.chest.t2.1", nil)
	Expect.equal(low, "levelTooLow", "Stufe 1 < 7")
	crafting.professions.schmied = { level = 7, xp = 0, main = true }
	local ok, code = CraftRules.checkStart(config, items, crafting, state, "heavy.chest.t2.1", nil)
	Expect.truthy(ok ~= nil, "mit Stufe 7 geht es: " .. code)
end

tests["Start: fehlende Zutaten (auch nur eine Einheit) werden abgelehnt, nichts wird verändert"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 1)
	state.stacks["mid.bar.1"] = 4
	local checked, code =
		CraftRules.checkStart(config, items, CraftTestData.emptyCrafting(), state, r.id, nil)
	Expect.isNil(checked, "kein Rezept")
	Expect.equal(code, "notEnough", "Code")
	Expect.equal(state.stacks["mid.bar.1"], 4, "Zustand unverändert")
end

tests["Start: Katalysator muss ein Katalysator sein und im Inventar liegen"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 1)
	local crafting = CraftTestData.emptyCrafting()
	local _, notCatalyst = CraftRules.checkStart(config, items, crafting, state, r.id, "raw.herb.1")
	Expect.equal(notCatalyst, "badCatalyst", "Kraut ist kein Katalysator")
	local _, missing = CraftRules.checkStart(config, items, crafting, state, r.id, "catalyst.II.1")
	Expect.equal(missing, "notEnough", "nicht im Inventar")
	state.stacks["catalyst.II.1"] = 1
	local ok = CraftRules.checkStart(config, items, crafting, state, r.id, "catalyst.II.1")
	Expect.truthy(ok ~= nil, "vorhanden")
end

tests["Start: ohne Platz für das Ergebnis wird abgelehnt (noSpace)"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 2) -- Stapel bleiben nach dem Verbrauch belegt
	for _, line in { "ore", "wood", "herb", "hide" } do
		for tier = 1, 10 do
			if InventoryRules.slotsFree(items, state) > 0 then
				state.stacks[string.format("raw.%s.%d", line, tier)] = 1
			end
		end
	end
	Expect.equal(InventoryRules.slotsFree(items, state), 0, "Inventar voll")
	local checked, code =
		CraftRules.checkStart(config, items, CraftTestData.emptyCrafting(), state, r.id, nil)
	Expect.isNil(checked, "abgelehnt")
	Expect.equal(code, "noSpace", "Code")
end

-- Tausch --------------------------------------------------------------------------------------------------

tests["Tausch: Zutaten und Katalysator weg, genau ein Gegenstand dazu, Eingabe unverändert"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 2)
	state.stacks["catalyst.I.1"] = 1
	local product = assert(CraftRules.product(items, r, "uncommon"))
	local result, code, id = CraftRules.settle(items, state, r, "catalyst.I.1", product)
	Expect.equal(code, "ok", "Code")
	local settled = assert(result, "Ergebnis")
	Expect.equal(settled.stacks["mid.bar.1"], 5, "10 - 5 Barren")
	Expect.equal(settled.stacks["mid.leather.1"], 1, "2 - 1 Leder")
	Expect.isNil(settled.stacks["catalyst.I.1"], "Katalysator verbraucht")
	Expect.equal(#settled.items, 1, "ein Gegenstand")
	Expect.equal(settled.items[1].quality, "uncommon", "Qualität")
	Expect.equal(settled.items[1].itemLevel, 4, "Stufe")
	Expect.equal(settled.items[1].id, id, "Id")
	Expect.equal(state.stacks["mid.bar.1"], 10, "Eingabe unverändert")
	Expect.equal(#state.items, 0, "Eingabe ohne Gegenstand")
end

tests["Tausch: fehlt etwas, entsteht nichts (kein Gegenstand ohne Zutaten, kein Verbrauch ohne Ergebnis)"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 1)
	state.stacks["mid.leather.1"] = nil
	local product = assert(CraftRules.product(items, r, "common"))
	local result, code = CraftRules.settle(items, state, r, nil, product)
	Expect.isNil(result, "kein State")
	Expect.equal(code, "notEnough", "Code")
	Expect.equal(state.stacks["mid.bar.1"], 5, "Barren bleiben")
	local noCatalyst, catalystCode =
		CraftRules.settle(items, CraftTestData.stateWithInputs(r, 1), r, "catalyst.I.1", product)
	Expect.isNil(noCatalyst, "Katalysator fehlt")
	Expect.equal(catalystCode, "notEnough", "Katalysator-Code")
end

tests["Tausch: zweimal dieselben Zutaten ergeben nur einen Gegenstand (keine Duplikate)"] = function()
	local r = recipe("heavy.chest.t1.1")
	local state = CraftTestData.stateWithInputs(r, 1)
	local product = assert(CraftRules.product(items, r, "common"))
	local first = assert(CraftRules.settle(items, state, r, nil, product))
	local second, code = CraftRules.settle(items, first, r, nil, product)
	Expect.isNil(second, "zweiter Versuch")
	Expect.equal(code, "notEnough", "Code")
	Expect.equal(#first.items, 1, "genau ein Gegenstand")
end

-- Minispiel -----------------------------------------------------------------------------------------------

tests["Minispiel: Schwierigkeit steigt linear von Rezeptstufe 1 bis 50"] = function()
	local low = CraftRules.strikeParams(config, 1)
	Expect.near(low.pendulumSeconds, 1.6, 1e-9, "Pendel 1")
	Expect.near(low.zoneWidth, 0.22, 1e-9, "Zone 1")
	Expect.near(low.coreWidth, 0.06, 1e-9, "Kern 1")
	Expect.equal(low.strikes, 5, "Schläge")
	local high = CraftRules.strikeParams(config, 50)
	Expect.near(high.pendulumSeconds, 1.0, 1e-9, "Pendel 50")
	Expect.near(high.zoneWidth, 0.12, 1e-9, "Zone 50")
	Expect.near(high.coreWidth, 0.03, 1e-9, "Kern 50")
	local mid = CraftRules.strikeParams(config, 25.5)
	Expect.near(mid.pendulumSeconds, 1.3, 1e-9, "Pendel Mitte")
	Expect.near(low.roundSeconds, 1.6 * config.strike.roundSweeps, 1e-9, "Schlaglänge")
end

tests["Minispiel: der Zeiger pendelt gleichmäßig hin und her"] = function()
	local p = 1.6
	Expect.near(CraftRules.pointerPosition(p, 0), 0, 1e-9, "Start links")
	Expect.near(CraftRules.pointerPosition(p, p / 2), 0.5, 1e-9, "Mitte")
	Expect.near(CraftRules.pointerPosition(p, p), 1, 1e-9, "rechts")
	Expect.near(CraftRules.pointerPosition(p, 1.5 * p), 0.5, 1e-9, "zurück")
	Expect.near(CraftRules.pointerPosition(p, 2 * p), 0, 1e-9, "wieder links")
	Expect.near(CraftRules.pointerPosition(p, -1), 0, 1e-9, "negative Zeit")
end

tests["Minispiel: Zielzone liegt ganz im Balken, ist durch den Seed bestimmt und springt weiter"] = function()
	local width = 0.22
	for seed = 1, 40 do
		local previous: number? = nil
		for round = 1, 5 do
			local center = CraftRules.zoneCenter(config, seed, round, width)
			Expect.truthy(center >= width / 2 and center <= 1 - width / 2, "im Balken")
			Expect.equal(
				CraftRules.zoneCenter(config, seed, round, width),
				center,
				"deterministisch"
			)
			if previous ~= nil then
				Expect.truthy(
					math.abs(center - previous) >= config.strike.zoneMinGap - 1e-9,
					"neue Stelle"
				)
			end
			previous = center
		end
	end
end

tests["Minispiel: Wertung Kern 20, Zone 12, knapp daneben 5, sonst 0"] = function()
	local params = CraftRules.strikeParams(config, 1)
	local function score(position: number): (number, string)
		return CraftRules.scoreHit(config, params, 0.5, position)
	end
	local core, coreHit = score(0.52)
	Expect.equal(core, 20, "Kern")
	Expect.equal(coreHit, "core", "Kern-Art")
	local zone, zoneHit = score(0.55)
	Expect.equal(zone, 12, "Zone")
	Expect.equal(zoneHit, "zone", "Zonen-Art")
	local near, nearHit = score(0.64)
	Expect.equal(near, 5, "knapp daneben")
	Expect.equal(nearHit, "near", "Near-Art")
	local miss, missHit = score(0.8)
	Expect.equal(miss, 0, "daneben")
	Expect.equal(missHit, "miss", "Miss-Art")
	local left = score(0.45)
	Expect.equal(left, 12, "symmetrisch links")
end

-- Plausibilität (Spec: Ablauf und Prüfung gegen Schummeln) ---------------------------------------------------

local params = CraftRules.strikeParams(config, 1)

local function judge(
	press: number?,
	elapsed: number,
	ping: number,
	count: number?
): CraftRules.StrikeJudgement
	return CraftRules.judgeStrike(config, params, 0.5, {
		pressMs = press,
		pressCount = count or 1,
		serverElapsed = elapsed,
		ping = ping,
	})
end

tests["Plausibilität: ehrlicher Schlag im Kern zählt voll"] = function()
	local j = judge(800, 0.85, 0.05) -- Zeiger bei 0,5 nach 0,8 s
	Expect.equal(j.plausible, true, "plausibel")
	Expect.equal(j.hit, "core", "Treffer")
	Expect.equal(j.points, 20, "Punkte")
end

tests["Plausibilität: Reaktion unter 100 ms zählt als Fehler"] = function()
	local j = judge(50, 0.1, 0.05)
	Expect.equal(j.points, 0, "0 Punkte")
	Expect.equal(j.reason, "tooFast", "Grund")
	Expect.equal(j.plausible, false, "unplausibel")
end

tests["Plausibilität: Zeitlupe (Serverzeit viel länger als gemeldet) und Vorspulen werden verworfen"] = function()
	local slow = judge(800, 4.0, 0.05)
	Expect.equal(slow.points, 0, "Zeitlupe: 0 Punkte")
	Expect.equal(slow.reason, "timing", "Zeitlupe: Grund")
	local fast = judge(5000, 0.5, 0.05)
	Expect.equal(fast.points, 0, "Vorspulen: 0 Punkte")
	Expect.equal(fast.reason, "timing", "Vorspulen: Grund")
end

tests["Plausibilität: Toleranz ist 1 s + 2 × Ping"] = function()
	local ok = judge(800, 0.8 + 1.15, 0.1) -- Abweichung 1,15 s <= 1,2 s
	Expect.equal(ok.plausible, true, "innerhalb")
	local bad = judge(800, 0.8 + 1.15, 0)
	Expect.equal(bad.plausible, false, "ohne Ping außerhalb")
end

tests["Plausibilität: Zeitpunkt außerhalb des Schlags, negative oder zu viele Eingaben werden verworfen"] = function()
	Expect.equal(judge(-5, 0, 0, 1).reason, "range", "negativ")
	local tooLate = (params.roundSeconds + 5) * 1000
	Expect.equal(judge(tooLate, params.roundSeconds + 5, 0).reason, "range", "nach dem Schlag")
	Expect.equal(judge(800, 0.8, 0.05, 65).reason, "tooManyInputs", "zu viele Eingaben")
	Expect.equal(judge(800, 0.8, 0.05, 65).points, 0, "0 Punkte")
end

tests["Plausibilität: keine Eingabe ist plausibel, wenn der Schlag ausgelaufen ist, sonst nicht"] = function()
	local timeout = judge(nil, params.roundSeconds + 0.05, 0.05)
	Expect.equal(timeout.plausible, true, "Ablauf")
	Expect.equal(timeout.points, 0, "0 Punkte")
	local early = judge(nil, 0.2, 0.05)
	Expect.equal(early.plausible, false, "zu früh gemeldet")
	Expect.equal(early.reason, "timing", "Grund")
end

return tests

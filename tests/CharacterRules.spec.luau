--!strict
-- Tests für ReplicatedStorage.Shared.CharacterRules (T-0017): Erstellung, Startwerte, Verteilen, XP,
-- Umverteilen, Prüfung gespeicherter Datensätze. Spec-Tabellen: design/systems/stats.md und races.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local Expect = require(script.Parent.Expect)
local Progression = require(ReplicatedStorage.Shared.Progression)
local RaceRules = require(ReplicatedStorage.Shared.RaceRules)
local StatRules = require(ReplicatedStorage.Shared.StatRules)

local tests: { [string]: () -> () } = {}

local NOW = 1_765_000_000
local DAY = 24 * 60 * 60

local function rules(): CharacterRules.Rules
	return CharacterTestData.rules()
end

local function create(
	r: CharacterRules.Rules,
	race: string,
	class: string
): CharacterRules.CharacterData
	local character, err = CharacterRules.create(r, race, class, NOW)
	return assert(character, err)
end

-- Bringt einen Charakter auf die gewünschte Stufe (mit 0 XP in der Stufe).
local function atLevel(
	r: CharacterRules.Rules,
	character: CharacterRules.CharacterData,
	level: number
)
	local need = Progression.totalXpToReach(r.progression, level) :: number
		- (Progression.totalXpToReach(r.progression, character.level) :: number)
		- character.xp
	local result, err = CharacterRules.addXp(r, character, need)
	return assert(result, err).character
end

tests["alle Balancing-Daten laden zusammen"] = function()
	local r, err = CharacterRules.load(CharacterTestData.raw())
	Expect.isNil(err, "Fehler")
	assert(r, "Regeln fehlen")
	Expect.equal(#RaceRules.ids(r.races), 12, "Rassen")
	Expect.equal(#ClassRules.starterIds(r.classes), 10, "Startklassen")
	local broken = CharacterTestData.raw()
	broken.stats.derived = nil
	Expect.truthy(select(2, CharacterRules.load(broken)), "kaputte Daten")
end

tests["Erstellen: Stufe 1, keine Punkte, alle Attribute bei 0 verteilt"] = function()
	local r = rules()
	local character = create(r, "elf", "magier")
	Expect.equal(character.race, "elf", "Rasse")
	Expect.equal(character.startClass, "magier", "Klasse")
	Expect.equal(character.level, 1, "Stufe")
	Expect.equal(character.xp, 0, "XP")
	Expect.equal(character.freePoints, 0, "freie Punkte")
	Expect.equal(character.classPointsPending, 0, "Klassenpunkte")
	Expect.equal(character.createdAt, NOW, "Zeit")
	Expect.isNil(character.lastRespecAt, "kein Umverteilen bisher")
	Expect.equal(StatRules.sum(character.allocated), 0, "nichts verteilt")
	for _, id in r.stats.attributes do
		Expect.equal(character.allocated[id], 0, "allocated." .. id)
	end
	Expect.isNil(CharacterRules.validate(r, character), "gültig")
end

tests["Erstellen: unbekannte Rasse, Nicht-Startklassen und ungültige Zeit werden abgelehnt"] = function()
	local r = rules()
	local function code(race: any, class: any, now: number): string?
		local _, err = CharacterRules.create(r, race, class, now)
		return err
	end
	Expect.equal(code("drache", "krieger", NOW), "unknownRace", "Rasse")
	Expect.equal(code(5, "krieger", NOW), "unknownRace", "Rasse als Zahl")
	Expect.equal(code(nil, "krieger", NOW), "unknownRace", "Rasse nil")
	Expect.equal(code("elf", "gibtEsNicht", NOW), "unknownClass", "Klasse")
	Expect.equal(code("elf", "waechter", NOW), "unknownClass", "Pfad-Klasse")
	Expect.equal(code("elf", "feldkaplan", NOW), "unknownClass", "Kombinationsklasse")
	Expect.equal(code("elf", "weltenwanderer", NOW), "unknownClass", "legendäre Klasse")
	Expect.equal(code("elf", {}, NOW), "unknownClass", "Tabelle als Klasse")
	Expect.equal(code("elf", "krieger", -1), "invalidTime", "negative Zeit")
	Expect.equal(code("elf", "krieger", 0 / 0), "invalidTime", "NaN")
end

tests["Startwerte: Mensch-Krieger STÄ 13, übrige 11; Ork-Krieger STÄ 15, KON 12"] = function()
	local r = rules()
	local human = CharacterRules.attributes(r, create(r, "mensch", "krieger"))
	Expect.deepEqual(human, {
		strength = 13,
		dexterity = 11,
		constitution = 11,
		intelligence = 11,
		wisdom = 11,
		charisma = 11,
	}, "Mensch-Krieger")
	local ork = CharacterRules.attributes(r, create(r, "ork", "krieger"))
	Expect.equal(ork.strength, 15, "Ork STÄ")
	Expect.equal(ork.constitution, 12, "Ork KON")
	Expect.equal(ork.dexterity, 10, "Ork GES")
	local elfMage = CharacterRules.attributes(r, create(r, "elf", "magier"))
	Expect.equal(elfMage.intelligence, 14, "Elf-Magier INT: 10 + 2 + 2")
	Expect.equal(elfMage.dexterity, 12, "Elf-Magier GES")
	Expect.equal(elfMage.wisdom, 11, "Elf-Magier WEI")
end

tests["alle 120 Kombinationen aus Rasse und Startklasse: Summe 60 + Bonus + 2, gültig, unter der Obergrenze"] = function()
	local r = rules()
	local count = 0
	for _, race in RaceRules.ids(r.races) do
		for _, class in ClassRules.starterIds(r.classes) do
			local character = create(r, race, class)
			Expect.isNil(CharacterRules.validate(r, character), race .. "/" .. class)
			local attributes = CharacterRules.attributes(r, character)
			local expected = 6 * 10 + (if race == "mensch" then 6 else 5) + 2
			Expect.equal(StatRules.sum(attributes), expected, "Summe " .. race .. "/" .. class)
			count += 1
		end
	end
	Expect.equal(count, 120, "Kombinationen")
end

tests["empfohlene Klassen jeder Rasse sind Startklassen"] = function()
	local r = rules()
	for _, id in RaceRules.ids(r.races) do
		local race = assert(RaceRules.get(r.races, id))
		for _, class in race.recommendedClasses do
			Expect.truthy(ClassRules.isStarter(r.classes, class), id .. " empfiehlt " .. class)
		end
	end
end

tests["Verteilen: freie Punkte sinken, Gesamtwerte steigen, Eingabe bleibt unverändert"] = function()
	local r = rules()
	local character = atLevel(r, create(r, "ork", "krieger"), 3) -- 4 Punkte
	Expect.equal(character.freePoints, 4, "freie Punkte")
	local updated, err = CharacterRules.allocate(r, character, { strength = 3, wisdom = 1 })
	Expect.isNil(err, "Fehler")
	assert(updated, "Charakter fehlt")
	Expect.equal(updated.freePoints, 0, "alle verteilt")
	local attributes = CharacterRules.attributes(r, updated)
	Expect.equal(attributes.strength, 18, "STÄ 15 + 3")
	Expect.equal(attributes.wisdom, 11, "WEI 10 + 1")
	Expect.equal(character.freePoints, 4, "Eingabe: freie Punkte unverändert")
	Expect.equal(character.allocated.strength, 0, "Eingabe: verteilt unverändert")
	Expect.isNil(CharacterRules.validate(r, updated), "Ergebnis gültig")
end

tests["Verteilen: zu viele Punkte, Obergrenze 150 und ungültige Anfragen schlagen fehl, ohne etwas zu ändern"] = function()
	local r = rules()
	local character = atLevel(r, create(r, "ork", "krieger"), 3) -- 4 freie Punkte
	local function code(request: StatRules.Attributes): string?
		local _, err = CharacterRules.allocate(r, character, request)
		return err
	end
	Expect.equal(code({ strength = 5 }), "noPoints", "5 von 4")
	Expect.equal(code({ strength = -1, wisdom = 2 }), "invalidRequest", "negativ")
	Expect.equal(code({ strength = 0.5 }), "invalidRequest", "Kommazahl")
	Expect.equal(code({ unbekannt = 1 }), "invalidRequest", "unbekanntes Attribut")
	Expect.equal(code({}), "nothingToAllocate", "leer")

	local max = atLevel(r, create(r, "ork", "krieger"), 100) -- 228 Punkte, STÄ startet bei 15
	Expect.equal(max.freePoints, 228, "alle Punkte")
	local atCap, capErr = CharacterRules.allocate(r, max, { strength = 135 })
	Expect.isNil(capErr, "STÄ 150 erlaubt")
	assert(atCap, "Charakter fehlt")
	Expect.equal(CharacterRules.attributes(r, atCap).strength, 150, "genau 150")
	local _, over = CharacterRules.allocate(r, max, { strength = 136 })
	Expect.equal(over, "cap", "151")
end

tests["228 Statpunkte bis Stufe 100, alle verteilbar"] = function()
	local r = rules()
	local character = atLevel(r, create(r, "mensch", "magier"), 100)
	Expect.equal(character.level, 100, "Stufe")
	Expect.equal(character.freePoints, 228, "freie Punkte")
	local request: StatRules.Attributes = {}
	for _, id in r.stats.attributes do
		request[id] = 38
	end
	local done, err = CharacterRules.allocate(r, character, request)
	Expect.isNil(err, "Fehler")
	assert(done, "Charakter fehlt")
	Expect.equal(done.freePoints, 0, "nichts übrig")
	Expect.equal(StatRules.sum(done.allocated), 228, "verteilt")
	Expect.isNil(CharacterRules.validate(r, done), "gültig")
end

tests["XP: Aufstieg gibt 2 Punkte, Stufe 10 gibt 5, Überschuss bleibt"] = function()
	local r = rules()
	local character = create(r, "elf", "jaeger")
	local first = assert(CharacterRules.addXp(r, character, 70))
	Expect.equal(first.character.level, 2, "Stufe 2")
	Expect.equal(first.character.xp, 20, "Überschuss")
	Expect.equal(first.character.freePoints, 2, "2 Punkte")
	Expect.equal(first.levelsGained, 1, "ein Aufstieg")
	Expect.equal(first.pointsGained, 2, "pointsGained")
	Expect.equal(character.level, 1, "Eingabe unverändert")

	local nine = atLevel(r, character, 9)
	Expect.equal(nine.freePoints, 16, "Stufe 9")
	local need = Progression.xpToNext(r.progression, 9) :: number
	local ten = assert(CharacterRules.addXp(r, nine, need))
	Expect.equal(ten.character.level, 10, "Stufe 10")
	Expect.equal(ten.pointsGained, 5, "+5 auf Stufe 10")
	Expect.equal(ten.character.freePoints, 21, "gesamt 21")
end

tests["XP: mehrere Aufstiege auf einmal summieren die Punkte; unverteilte Punkte bleiben erhalten"] = function()
	local r = rules()
	local character = create(r, "zwerg", "krieger")
	local partly = assert(CharacterRules.addXp(r, character, 50 + 210 + 500)).character -- Stufe 4
	Expect.equal(partly.level, 4, "Stufe 4")
	Expect.equal(partly.freePoints, 6, "3 Aufstiege")
	local spent = assert(CharacterRules.allocate(r, partly, { strength = 2 }))
	local more = assert(CharacterRules.addXp(r, spent, 920)).character
	Expect.equal(more.level, 5, "Stufe 5")
	Expect.equal(more.freePoints, 6, "4 übrig + 2 neu")
	Expect.equal(more.allocated.strength, 2, "Verteiltes bleibt")
	Expect.isNil(CharacterRules.validate(r, more), "gültig")
end

tests["XP auf Stufe 100: Überlauf wird als Klassenpunkte vorgemerkt"] = function()
	local r = rules()
	local capped = atLevel(r, create(r, "ork", "berserker"), 100)
	local result = assert(CharacterRules.addXp(r, capped, 12000))
	Expect.equal(result.character.level, 100, "Stufe")
	Expect.equal(result.classPointsGained, 2, "2 Klassenpunkte")
	Expect.equal(result.character.classPointsPending, 2, "vorgemerkt")
	Expect.equal(result.character.xp, 2000, "Rest")
	Expect.equal(result.pointsGained, 0, "keine Statpunkte mehr")
	Expect.equal(result.character.freePoints, 228, "Statpunkte unverändert")
	Expect.isNil(CharacterRules.validate(r, result.character), "gültig")
end

tests["XP: ungültige Beträge werden abgelehnt"] = function()
	local r = rules()
	local character = create(r, "elf", "jaeger")
	for _, amount in { -1, 0.5, 0 / 0, math.huge } do
		local result, err = CharacterRules.addXp(r, character, amount)
		Expect.isNil(result, "Betrag " .. tostring(amount))
		Expect.equal(err, "invalid", "Code " .. tostring(amount))
	end
	local zero = assert(CharacterRules.addXp(r, character, 0))
	Expect.equal(zero.levelsGained, 0, "0 XP ist erlaubt")
end

tests["Umverteilen bis Stufe 10: kostenlos, beliebig oft, setzt alle Punkte zurück"] = function()
	local r = rules()
	local base = atLevel(r, create(r, "elf", "magier"), 10)
	local spent = assert(CharacterRules.allocate(r, base, { intelligence = 15, wisdom = 6 }))
	Expect.equal(spent.freePoints, 0, "alles verteilt")
	local first = assert(CharacterRules.respec(r, spent, 0, NOW))
	Expect.equal(first.cost, 0, "kostenlos")
	Expect.equal(first.character.freePoints, 21, "alle Punkte frei")
	Expect.equal(StatRules.sum(first.character.allocated), 0, "nichts verteilt")
	Expect.equal(first.character.lastRespecAt, NOW, "Zeitpunkt gemerkt")
	Expect.equal(spent.freePoints, 0, "Eingabe unverändert")
	local again = CharacterRules.respec(r, first.character, 0, NOW + 1)
	Expect.truthy(again, "sofort wieder erlaubt")
	Expect.isNil(CharacterRules.validate(r, first.character), "gültig")
end

tests["Umverteilen ab Stufe 11: 50 × Stufe Gold, höchstens einmal in 24 Stunden"] = function()
	local r = rules()
	local base = atLevel(r, create(r, "elf", "magier"), 20) -- Kosten 1000
	local spent = assert(CharacterRules.allocate(r, base, { intelligence = 10 }))
	local _, poor = CharacterRules.respec(r, spent, 999, NOW)
	Expect.equal(poor, "noGold", "999 Gold")
	local paid = assert(CharacterRules.respec(r, spent, 1000, NOW))
	Expect.equal(paid.cost, 1000, "1000 Gold")
	Expect.equal(
		paid.character.freePoints,
		StatRules.totalPointsAtLevel(r.stats, 20),
		"alle Punkte frei"
	)

	local _, tooSoon = CharacterRules.respec(r, paid.character, 5000, NOW + DAY - 1)
	Expect.equal(tooSoon, "cooldown", "eine Sekunde zu früh")
	local later = CharacterRules.respec(r, paid.character, 5000, NOW + DAY)
	Expect.truthy(later, "nach genau 24 Stunden")
	local _, invalid = CharacterRules.respec(r, spent, -1, NOW)
	Expect.equal(invalid, "invalid", "negatives Gold")
	local _, invalidTime = CharacterRules.respec(r, spent, 1000, 0 / 0)
	Expect.equal(invalidTime, "invalid", "NaN als Zeit")
end

tests["validate erkennt beschädigte Datensätze"] = function()
	local r = rules()
	local good = atLevel(r, create(r, "halbling", "schurke"), 12)
	Expect.isNil(CharacterRules.validate(r, good), "gültig")
	local function problem(change: (CharacterRules.CharacterData) -> ()): string?
		local copy = CharacterTestData.deepCopy(good)
		change(copy)
		return CharacterRules.validate(r, copy)
	end
	Expect.truthy(
		problem(function(c)
			c.race = "drache"
		end),
		"unbekannte Rasse"
	)
	Expect.truthy(
		problem(function(c)
			c.startClass = "waechter"
		end),
		"Nicht-Startklasse"
	)
	Expect.truthy(
		problem(function(c)
			c.level = 0
		end),
		"Stufe 0"
	)
	Expect.truthy(
		problem(function(c)
			c.level = 101
		end),
		"Stufe 101"
	)
	Expect.truthy(
		problem(function(c)
			c.level = 12.5
		end),
		"Kommastufe"
	)
	Expect.truthy(
		problem(function(c)
			c.xp = -1
		end),
		"negative XP"
	)
	Expect.truthy(
		problem(function(c)
			c.xp = 10 ^ 9
		end),
		"XP für Aufstieg offen"
	)
	Expect.truthy(
		problem(function(c)
			c.freePoints += 1
		end),
		"ein Punkt zu viel"
	)
	Expect.truthy(
		problem(function(c)
			c.freePoints -= 1
		end),
		"ein Punkt zu wenig"
	)
	Expect.truthy(
		problem(function(c)
			c.freePoints = 0 / 0
		end),
		"NaN"
	)
	Expect.truthy(
		problem(function(c)
			c.allocated.strength = -1
		end),
		"negative verteilte Punkte"
	)
	Expect.truthy(
		problem(function(c)
			c.allocated.luck = 1
		end),
		"unbekanntes Attribut"
	)
	Expect.truthy(
		problem(function(c)
			c.allocated.strength = nil :: any
		end),
		"fehlendes Attribut"
	)
	Expect.truthy(
		problem(function(c)
			c.allocated = nil :: any
		end),
		"allocated fehlt"
	)
	Expect.truthy(
		problem(function(c)
			c.classPointsPending = -1
		end),
		"negative Klassenpunkte"
	)
	Expect.truthy(
		problem(function(c)
			c.lastRespecAt = -5
		end),
		"negatives lastRespecAt"
	)
	Expect.truthy(CharacterRules.validate(r, nil), "nil")
	Expect.truthy(CharacterRules.validate(r, "Charakter"), "Text")

	-- Obergrenze: 12 Punkte für Stufe 12 reichen nie für 150, deshalb künstlich über die Summe hinaus.
	local over = CharacterTestData.deepCopy(good)
	over.allocated.strength = 200
	over.freePoints = StatRules.totalPointsAtLevel(r.stats, 12) - 200
	Expect.truthy(CharacterRules.validate(r, over), "über der Obergrenze")
end

tests["Zusammenfassung: Krieger Stufe 1 hat 172 LP (stats.md), Steinhünen tragen 25 % mehr"] = function()
	local r = rules()
	local human = CharacterRules.summary(r, create(r, "mensch", "krieger"))
	Expect.equal(human.hp, 172, "Mensch-Krieger LP: 50 + 110 + 12")
	Expect.equal(human.carryCapacity, 100 + 2 * 13, "Traglast")
	Expect.equal(human.attributes.strength, 13, "Attribute")
	local giant = CharacterRules.summary(r, create(r, "steinhuenen", "krieger"))
	Expect.near(giant.carryCapacity, (100 + 2 * 14) * 1.25, 1e-9, "Steinhünen")
	Expect.equal(giant.hp, 50 + 10 * 13 + 12, "Steinhünen KON 13")
	Expect.near(human.critChance, 0.05 + 0.0015, 1e-9, "Krit bei GES 11")
	Expect.near(human.merchantDiscount, 0.001, 1e-9, "Rabatt bei CHA 11")
end

tests["Zusammenfassung: Magier-Mana und Klassenwahl"] = function()
	local r = rules()
	local mage = create(r, "gnom", "magier") -- INT 10 + 2 + 2 = 14, WEI 10, GES 12, KON 11
	local summary = CharacterRules.summary(r, mage)
	Expect.equal(summary.mana, 30 + 5 * 14 + 3 * 10 + 2, "Mana")
	Expect.equal(summary.hp, 50 + 10 * 11 + 6, "LP mit Magier-Faktor 6")
	local asWarrior = CharacterRules.summary(r, mage, "krieger")
	Expect.equal(asWarrior.hp, 50 + 10 * 11 + 12, "LP mit Krieger-Faktor")
	Expect.near(summary.manaRegen, 0.01 * summary.mana + 0.1 * 10, 1e-9, "Mana-Regeneration")
end

return tests

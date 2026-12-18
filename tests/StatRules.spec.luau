--!strict
-- Tests für ReplicatedStorage.Shared.StatRules (T-0017): Attribute, Statpunkte, Obergrenze, Umverteilen.
-- Erwartungswerte stammen aus design/systems/stats.md (Regeln 1–4).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local StatRules = require(ReplicatedStorage.Shared.StatRules)

local tests: { [string]: () -> () } = {}

local function config(): StatRules.Config
	local loaded, err = StatRules.load(CharacterTestData.raw().stats)
	return assert(loaded, err)
end

tests["stats.json wird geladen: sechs Attribute, Grundwert 10, Obergrenze 150"] = function()
	local c = config()
	Expect.equal(#c.attributes, 6, "Anzahl Attribute")
	Expect.equal(c.baseAttribute, 10, "Grundwert")
	Expect.equal(c.attributeCap, 150, "Obergrenze")
	Expect.equal(c.levelCap, 100, "Stufenobergrenze")
	Expect.equal(c.startClassMainBonus, 2, "Bonus Hauptattribut")
end

tests["fehlerhafte stats.json wird abgelehnt"] = function()
	local noAttributes = CharacterTestData.raw().stats
	noAttributes.attributes = {}
	Expect.truthy(select(2, StatRules.load(noAttributes)), "keine Attribute")

	local duplicate = CharacterTestData.raw().stats
	duplicate.attributes = { "strength", "strength" }
	Expect.truthy(select(2, StatRules.load(duplicate)), "doppeltes Attribut")

	local badCap = CharacterTestData.raw().stats
	badCap.attributeCapWithoutEquipment = 5
	Expect.truthy(select(2, StatRules.load(badCap)), "Obergrenze unter Grundwert")

	local noRespec = CharacterTestData.raw().stats
	noRespec.respec = nil
	Expect.truthy(select(2, StatRules.load(noRespec)), "respec fehlt")
	Expect.isNil((StatRules.load(nil)), "nil")
end

tests["Statpunkte bis Stufe 100 sind 228, Stufe 1 gibt keine"] = function()
	local c = config()
	Expect.equal(StatRules.totalPointsAtLevel(c, 100), 228, "Stufe 100")
	Expect.equal(StatRules.totalPointsAtLevel(c, 1), 0, "Stufe 1")
	Expect.equal(StatRules.totalPointsAtLevel(c, 2), 2, "Stufe 2")
	Expect.equal(StatRules.totalPointsAtLevel(c, 9), 16, "Stufe 9")
	Expect.equal(StatRules.totalPointsAtLevel(c, 10), 21, "Stufe 10: 2 × 9 + 3")
	Expect.equal(StatRules.totalPointsAtLevel(c, 50), 2 * 49 + 3 * 5, "Stufe 50")
end

tests["Punkte je Aufstieg: 2, auf jeder 10. Stufe 5; Summe passt zur Gesamtformel"] = function()
	local c = config()
	Expect.equal(StatRules.pointsGainedAtLevel(c, 1), 0, "Stufe 1")
	Expect.equal(StatRules.pointsGainedAtLevel(c, 2), 2, "Stufe 2")
	Expect.equal(StatRules.pointsGainedAtLevel(c, 10), 5, "Stufe 10")
	Expect.equal(StatRules.pointsGainedAtLevel(c, 11), 2, "Stufe 11")
	Expect.equal(StatRules.pointsGainedAtLevel(c, 100), 5, "Stufe 100")
	local running = 0
	for level = 1, c.levelCap do
		running += StatRules.pointsGainedAtLevel(c, level)
		Expect.equal(running, StatRules.totalPointsAtLevel(c, level), "Summe bei Stufe " .. level)
	end
	Expect.equal(running, 228, "Summe Stufe 100")
end

tests["Startwerte: Grundwert 10 plus Rassenbonus plus 2 auf das Hauptattribut"] = function()
	local c = config()
	local start = StatRules.startAttributes(c, { strength = 3, constitution = 2 }, "strength")
	Expect.deepEqual(start, {
		strength = 15,
		dexterity = 10,
		constitution = 12,
		intelligence = 10,
		wisdom = 10,
		charisma = 10,
	}, "Ork-Krieger")
	local bare = StatRules.startAttributes(c, {}, "wisdom")
	Expect.equal(bare.wisdom, 12, "nur Klassenbonus")
	Expect.equal(bare.strength, 10, "Grundwert")
end

tests["Verteilen: gültige Anfrage senkt freie Punkte, Eingaben bleiben unverändert"] = function()
	local c = config()
	local start = StatRules.filled(c, 10)
	local allocated = StatRules.filled(c, 0)
	local result, err = StatRules.allocate(c, start, allocated, 5, { strength = 3, wisdom = 2 })
	Expect.isNil(err, "Fehler")
	assert(result, "Ergebnis fehlt")
	Expect.equal(result.freePoints, 0, "freie Punkte")
	Expect.equal(result.allocated.strength, 3, "Stärke")
	Expect.equal(result.allocated.wisdom, 2, "Weisheit")
	Expect.equal(result.allocated.dexterity, 0, "unverändertes Attribut")
	Expect.equal(allocated.strength, 0, "Eingabe unverändert")
end

tests["Verteilen: mehr als freie Punkte, leere Anfrage und ungültige Werte werden abgelehnt"] = function()
	local c = config()
	local start = StatRules.filled(c, 10)
	local allocated = StatRules.filled(c, 0)
	local function code(request: StatRules.Attributes, free: number): string?
		local _, err = StatRules.allocate(c, start, allocated, free, request)
		return err
	end
	Expect.equal(code({ strength = 6 }, 5), "noPoints", "Summe über freien Punkten")
	Expect.equal(code({ strength = 3, wisdom = 3 }, 5), "noPoints", "Summe aus zwei Attributen")
	Expect.equal(code({}, 5), "nothingToAllocate", "leer")
	Expect.equal(code({ strength = 0 }, 5), "nothingToAllocate", "nur Nullen")
	Expect.equal(code({ strength = -1, wisdom = 3 }, 5), "invalidRequest", "negativ")
	Expect.equal(code({ strength = 1.5 }, 5), "invalidRequest", "Kommazahl")
	Expect.equal(code({ strength = 0 / 0 }, 5), "invalidRequest", "NaN")
	Expect.equal(code({ strength = math.huge }, 5), "invalidRequest", "inf")
	Expect.equal(code({ luck = 1 }, 5), "invalidRequest", "unbekanntes Attribut")
	Expect.equal(code({ strength = 1 }, 0), "noPoints", "keine freien Punkte")
end

tests["Obergrenze 150 je Attribut gilt für Startwert plus verteilte Punkte"] = function()
	local c = config()
	local start = StatRules.filled(c, 12)
	local allocated = StatRules.filled(c, 0)
	local ok, err = StatRules.allocate(c, start, allocated, 200, { strength = 138 })
	Expect.isNil(err, "genau 150")
	assert(ok, "Ergebnis fehlt")
	Expect.equal(StatRules.totals(c, start, ok.allocated).strength, 150, "Summe 150")
	local _, over = StatRules.allocate(c, start, allocated, 200, { strength = 139 })
	Expect.equal(over, "cap", "151")
	local _, second = StatRules.allocate(c, start, ok.allocated, 200, { strength = 1 })
	Expect.equal(second, "cap", "ein weiterer Punkt auf vollem Attribut")
	local other, otherErr = StatRules.allocate(c, start, ok.allocated, 200, { wisdom = 1 })
	Expect.isNil(otherErr, "anderes Attribut")
	assert(other, "Ergebnis fehlt")
	Expect.equal(other.allocated.strength, 138, "Stärke bleibt")
end

tests["alle 228 Punkte lassen sich verteilen, ohne die Obergrenze zu verletzen"] = function()
	local c = config()
	local start = StatRules.filled(c, 10)
	local request: StatRules.Attributes = {}
	for _, id in c.attributes do
		request[id] = 38
	end
	local result, err = StatRules.allocate(c, start, StatRules.filled(c, 0), 228, request)
	Expect.isNil(err, "Fehler")
	assert(result, "Ergebnis fehlt")
	Expect.equal(result.freePoints, 0, "alles verteilt")
	Expect.equal(StatRules.sum(result.allocated), 228, "Summe")
end

tests["Umverteilen: bis Stufe 10 kostenlos, danach 50 × Stufe Gold, Sperre 24 Stunden"] = function()
	local c = config()
	Expect.equal(StatRules.respecCost(c, 1), 0, "Stufe 1")
	Expect.equal(StatRules.respecCost(c, 10), 0, "Stufe 10")
	Expect.equal(StatRules.respecCost(c, 11), 550, "Stufe 11")
	Expect.equal(StatRules.respecCost(c, 100), 5000, "Stufe 100")
	Expect.equal(StatRules.respecCooldownSeconds(c), 24 * 60 * 60, "Sperre in Sekunden")
end

return tests

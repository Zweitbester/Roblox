--!strict
-- Tests für ReplicatedStorage.Shared.DerivedStats (T-0017): alle Formeln aus design/systems/stats.md.
-- Erwartungswerte von Hand gerechnet bzw. aus den Simulationstabellen in stats.md (Krieger, Magier).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9

local function config(): DerivedStats.Config
	local loaded, err =
		DerivedStats.load(CharacterTestData.raw().stats, CharacterTestData.raw().skillCast)
	return assert(loaded, err)
end

tests["Lebenspunkte: 50 + 10 × KON + Klassenfaktor × Stufe (Tabelle Krieger und Magier)"] = function()
	local c = config()
	Expect.equal(DerivedStats.hp(c, 10, 12, 1), 162, "Beispiel")
	Expect.equal(DerivedStats.hp(c, 11, 12, 1), 172, "Krieger Stufe 1 (stats.md: 172)")
	Expect.equal(DerivedStats.hp(c, 91, 12, 100), 2160, "Krieger Stufe 100 (stats.md: 2160)")
	Expect.equal(DerivedStats.hp(c, 56, 6, 100), 1210, "Magier Stufe 100 (stats.md: 1210)")
end

tests["Mana, Mana-Regeneration, Energie"] = function()
	local c = config()
	Expect.equal(DerivedStats.mana(c, 20, 6, 1), 30 + 100 + 18 + 2, "Mana")
	Expect.near(DerivedStats.manaRegen(c, 150, 10, false), 1.5 + 1, EPSILON, "Regeneration")
	Expect.near(
		DerivedStats.manaRegen(c, 150, 10, true),
		(1.5 + 1) / 2,
		EPSILON,
		"im Kampf halbiert"
	)
	Expect.equal(DerivedStats.energy(c, 10, 10), 100 + 10 + 5, "Energie")
end

tests["Waffengrundschaden: 6 + 1,6 × Gegenstandsstufe"] = function()
	local c = config()
	Expect.near(DerivedStats.weaponDamage(c, 1), 7.6, EPSILON, "Stufe 1")
	Expect.near(DerivedStats.weaponDamage(c, 50), 86, EPSILON, "Stufe 50")
end

tests["Schaden je Treffer: Attribut, Faktoren, Krit, Streiftreffer, Schutz"] = function()
	local c = config()
	local base: DerivedStats.HitInput = { weaponDamage = 10, attribute = 40 }
	Expect.near(DerivedStats.hitDamage(c, base), 20, EPSILON, "W × (1 + A/40)")
	Expect.near(
		DerivedStats.hitDamage(
			c,
			{ weaponDamage = 10, attribute = 40, skillFactor = 1.5, qualityFactor = 1.2 }
		),
		36,
		EPSILON,
		"Skill- und Qualitätsfaktor"
	)
	Expect.near(
		DerivedStats.hitDamage(c, { weaponDamage = 10, attribute = 40, crit = true }),
		30,
		EPSILON,
		"Krit 150 %"
	)
	Expect.near(
		DerivedStats.hitDamage(c, { weaponDamage = 10, attribute = 40, graze = true }),
		6,
		EPSILON,
		"Streiftreffer 30 %"
	)
	Expect.near(
		DerivedStats.hitDamage(c, { weaponDamage = 10, attribute = 40, graze = true, crit = true }),
		6,
		EPSILON,
		"Streiftreffer kann nicht kritisch sein"
	)
	Expect.near(
		DerivedStats.hitDamage(c, { weaponDamage = 10, attribute = 40, protection = 0.5 }),
		10,
		EPSILON,
		"50 % Schutz"
	)
	Expect.near(
		DerivedStats.hitDamage(c, { weaponDamage = 10, attribute = 0 }),
		10,
		EPSILON,
		"Attribut 0"
	)
end

tests["Streiftreffer: ein Treffer macht immer Schaden"] = function()
	local c = config()
	local damage = DerivedStats.hitDamage(
		c,
		{ weaponDamage = 7.6, attribute = 10, graze = true, protection = 0.75 }
	)
	Expect.truthy(damage > 0, "Schaden > 0")
end

tests["Heilung: W × (1 + WEI/40) × Faktoren"] = function()
	local c = config()
	Expect.near(DerivedStats.healing(c, 20, 40), 40, EPSILON, "ohne Faktoren")
	Expect.near(DerivedStats.healing(c, 20, 40, 1.5, 2), 120, EPSILON, "mit Faktoren")
end

tests["Schutz: Rüstung / (Rüstung + 40 + 12 × Angreiferstufe), höchstens 75 %"] = function()
	local c = config()
	Expect.near(DerivedStats.protection(c, 60, 10), 60 / 220, EPSILON, "Beispiel")
	Expect.equal(DerivedStats.protection(c, 0, 10), 0, "ohne Rüstung")
	Expect.equal(DerivedStats.protection(c, -50, 10), 0, "negative Rüstung")
	Expect.equal(DerivedStats.protection(c, 1e6, 10), 0.75, "Obergrenze")
	Expect.truthy(
		DerivedStats.protection(c, 100, 50) < DerivedStats.protection(c, 100, 10),
		"stärkerer Angreifer"
	)
end

tests["Magieschutz: Magierüstung = 0,5 × WEI + Ausrüstung"] = function()
	local c = config()
	Expect.near(DerivedStats.magicArmor(c, 40, 10), 30, EPSILON, "Magierüstung")
	Expect.near(DerivedStats.magicProtection(c, 40, 0, 10), 20 / (20 + 40 + 120), EPSILON, "Schutz")
	Expect.equal(DerivedStats.magicProtection(c, 0, 0, 10), 0, "ohne WEI und Ausrüstung")
end

tests["Präzision und Ausweichen"] = function()
	local c = config()
	Expect.near(DerivedStats.accuracy(c, 1, 10, 12), 2 + 10 + 6, EPSILON, "Präzision")
	Expect.near(DerivedStats.evasion(c, 1, 10, 0), 12, EPSILON, "Ausweichen")
	Expect.near(DerivedStats.evasion(c, 10, 20, -15), 20 + 20 - 15, EPSILON, "schwere Rüstung")
end

tests["Trefferchance: 0,85 + 0,30 × (P − E)/(P + E), begrenzt auf 60–98 %"] = function()
	local c = config()
	Expect.near(DerivedStats.hitChance(c, 50, 50), 0.85, EPSILON, "gleich")
	Expect.near(DerivedStats.hitChance(c, 1, 3), 0.7, EPSILON, "(P−E)/(P+E) = −0,5")
	Expect.near(
		DerivedStats.hitChance(c, 3, 1),
		0.98,
		EPSILON,
		"+0,5 ergäbe 100 %: Obergrenze 98 %"
	)
	Expect.equal(DerivedStats.hitChance(c, 1e6, 0), 0.98, "Obergrenze")
	Expect.equal(DerivedStats.hitChance(c, 0, 1e6), 0.6, "Untergrenze (rechnerisch 55 %)")
	Expect.equal(DerivedStats.hitChance(c, 0, 0), 0.85, "beide 0: Grundwert")
	local weaker = DerivedStats.hitChance(c, 40, 60)
	Expect.truthy(weaker > 0.6 and weaker < 0.85, "dazwischen")
end

tests["Kritische Trefferchance: 5 % + 0,15 % × (GES − 10), höchstens 35 %"] = function()
	local c = config()
	Expect.near(DerivedStats.critChance(c, 10), 0.05, EPSILON, "GES 10")
	Expect.near(DerivedStats.critChance(c, 5), 0.05, EPSILON, "GES unter 10: Grundwert")
	Expect.near(DerivedStats.critChance(c, 110), 0.2, EPSILON, "GES 110")
	Expect.near(DerivedStats.critChance(c, 210), 0.35, EPSILON, "GES 210 = Obergrenze")
	Expect.equal(DerivedStats.critChance(c, 1000), 0.35, "Obergrenze")
	Expect.equal(DerivedStats.critDamageFactor(c), 1.5, "Kritischer Schaden")
end

tests["Händlerrabatt: 0,1 % × (CHA − 10), höchstens 10 %"] = function()
	local c = config()
	Expect.equal(DerivedStats.merchantDiscount(c, 10), 0, "CHA 10")
	Expect.equal(DerivedStats.merchantDiscount(c, 5), 0, "CHA unter 10")
	Expect.near(DerivedStats.merchantDiscount(c, 60), 0.05, EPSILON, "CHA 60")
	Expect.near(DerivedStats.merchantDiscount(c, 110), 0.1, EPSILON, "CHA 110 = Obergrenze")
	Expect.equal(DerivedStats.merchantDiscount(c, 1000), 0.1, "Obergrenze")
end

tests["Traglast: 100 + 2 × STÄ, mit Rassenzuschlag"] = function()
	local c = config()
	Expect.equal(DerivedStats.carryCapacity(c, 15), 130, "STÄ 15")
	Expect.near(DerivedStats.carryCapacity(c, 15, 0.25), 162.5, EPSILON, "Steinhünen")
end

tests["Gegner-Referenz: LP 30 + 9 L + 0,2 L², Schaden 8 + 2,4 L, Elite ×3 / ×1,5"] = function()
	local c = config()
	Expect.near(DerivedStats.monsterHp(c, 1), 39.2, EPSILON, "LP Stufe 1")
	Expect.near(DerivedStats.monsterHp(c, 50), 980, EPSILON, "LP Stufe 50")
	Expect.near(DerivedStats.monsterHp(c, 50, true), 2940, EPSILON, "Elite LP")
	Expect.near(DerivedStats.monsterDamage(c, 10), 32, EPSILON, "Schaden Stufe 10")
	Expect.near(DerivedStats.monsterDamage(c, 10, true), 48, EPSILON, "Elite Schaden")
end

tests["gleichstufiges Normal-Monster fällt nach 3–5 Treffern (Stufe 1, 50, 100)"] = function()
	-- Krieger-Beispiel aus stats.md: 55 % STÄ, Waffe gleicher Stufe, Qualität gewöhnlich, ohne Krit.
	local c = config()
	for _, level in { 1, 50, 100 } do
		local points = 2 * (level - 1) + 3 * (level // 10)
		local strength = 10 + math.floor(points * 0.55)
		local damage = DerivedStats.hitDamage(c, {
			weaponDamage = DerivedStats.weaponDamage(c, level),
			attribute = strength,
		})
		local hits = DerivedStats.monsterHp(c, level) / damage
		Expect.truthy(hits >= 3 and hits <= 5, string.format("Stufe %d: %.2f Treffer", level, hits))
	end
end

tests["fehlende oder ungültige Formelwerte werden abgelehnt"] = function()
	local noHp = CharacterTestData.raw().stats
	noHp.derived.hp = nil
	Expect.contains(
		select(2, DerivedStats.load(noHp, CharacterTestData.raw().skillCast)),
		"derived.hp.base",
		"hp fehlt"
	)

	local text = CharacterTestData.raw().stats
	text.derived.mana.base = "dreißig"
	Expect.contains(
		select(2, DerivedStats.load(text, CharacterTestData.raw().skillCast)),
		"derived.mana.base",
		"Text statt Zahl"
	)

	local noMonster = CharacterTestData.raw().stats
	noMonster.monster = nil
	Expect.truthy(
		select(2, DerivedStats.load(noMonster, CharacterTestData.raw().skillCast)),
		"monster fehlt"
	)

	local zeroDivisor = CharacterTestData.raw().stats
	zeroDivisor.derived.damage.attributeDivisor = 0
	Expect.truthy(
		select(2, DerivedStats.load(zeroDivisor, CharacterTestData.raw().skillCast)),
		"Teiler 0"
	)

	Expect.truthy(select(2, DerivedStats.load(nil, nil)), "nil")

	local noEnergy = CharacterTestData.raw().skillCast
	noEnergy.resources.energy = nil
	Expect.contains(
		select(2, DerivedStats.load(CharacterTestData.raw().stats, noEnergy)),
		"energy.base",
		"Energie-Höchstwert fehlt in skillCast.json"
	)
end

return tests

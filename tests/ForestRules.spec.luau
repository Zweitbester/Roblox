--!strict
-- Tests für ReplicatedStorage.Shared.ForestRules (T-0027): Wald-Gegner aus forestMonsters.json.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local Expect = require(script.Parent.Expect)
local ForestRules = require(ReplicatedStorage.Shared.ForestRules)

local tests: { [string]: () -> () } = {}

local function raw(): any
	local module = ReplicatedStorage:WaitForChild("Data")
		:WaitForChild("balance")
		:WaitForChild("forestMonsters")
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

local function config(): ForestRules.Config
	local loaded, err = ForestRules.load(raw())
	return assert(loaded, err)
end

local function def(id: string): ForestRules.MonsterDef
	return config().monsters[id]
end

local function derived(): DerivedStats.Config
	return CharacterTestData.rules().derived
end

tests["load: die 10 Wald-Gegner der echten Daten sind gültig"] = function()
	local c = config()
	Expect.equal(#c.ids, 10)
	Expect.truthy(c.monsters.hornkeiler.elite, "Hornkeiler ist Elite")
	Expect.equal(c.monsters.dornenhase.elite, false)
	Expect.equal(c.monsters.grauwolf.groupMin, 2)
	Expect.equal(c.monsters.grauwolf.groupMax, 3)
	Expect.equal(c.monsters.wurzelkriecher.groupMax, 1, "Standard: Einzelgänger")
	Expect.equal(c.monsters.wurzelkriecher.leashDistance, 55, "eigener Wert (Hinterhalt)")
	Expect.equal(c.monsters.grauwolf.leashDistance, 110, "Rudel verfolgt weit")
	Expect.equal(c.monsters.waldraeuber.attackKind, "ranged")
end

tests["load: unbekannte Fähigkeitsart, zu kurze Vorwarnung und zu kleine Leine werden abgelehnt"] = function()
	local unknown = raw()
	unknown.monsters.dornenhase.abilities[1].kind = "teleport"
	Expect.contains(select(2, ForestRules.load(unknown)), "unbekannte Art")
	local short = raw()
	short.monsters.dornenhase.abilities[1].telegraphSeconds = 0.3
	Expect.contains(select(2, ForestRules.load(short)), "telegraphSeconds")
	local leash = raw()
	leash.monsters.dornenhase.leashDistance = 10
	Expect.contains(select(2, ForestRules.load(leash)), "leashDistance")
	Expect.truthy(select(2, ForestRules.load(nil)), "nil")
end

tests["levelFor: Ebenennummer, mindestens levelMin, auf höheren Ebenen mitwachsend"] = function()
	local hare = def("dornenhase") -- 1..5
	Expect.equal(ForestRules.levelFor(hare, 1), 1)
	Expect.equal(ForestRules.levelFor(hare, 3), 3)
	Expect.equal(ForestRules.levelFor(hare, 8), 8, "niedrige Art auf höherer Ebene")
	Expect.equal(ForestRules.levelFor(def("waldraeuber"), 1), 2, "unter dem Bereich")
end

tests["armorAt: base + perLevel x Stufe (Rindenwächter 6 + 6 x Stufe)"] = function()
	Expect.equal(ForestRules.armorAt(def("rindenwaechter"), 8), 54)
	Expect.equal(ForestRules.armorAt(def("grauwolf"), 8), 0, "Standard: keine Rüstung")
end

tests["maxHp und weaponDamage: Referenz x Faktor, Elite zählt dazu"] = function()
	local d = derived()
	local hare = def("dornenhase")
	Expect.equal(
		ForestRules.maxHp(d, hare, 3),
		math.floor(DerivedStats.monsterHp(d, 3, false) * 0.7 + 0.5)
	)
	Expect.near(
		ForestRules.weaponDamage(d, hare, 3),
		DerivedStats.monsterDamage(d, 3, false) * 0.7,
		1e-9
	)
	local boar = def("hornkeiler")
	Expect.truthy(
		ForestRules.maxHp(d, boar, 5) > 2.9 * DerivedStats.monsterHp(d, 5, false),
		"Elite x 3 LP"
	)
	Expect.near(
		ForestRules.weaponDamage(d, boar, 5),
		DerivedStats.monsterDamage(d, 5, true) * 0.8,
		1e-9,
		"Elite x 1,5 Schaden"
	)
end

tests["groupSize: gleichverteilt zwischen min und max"] = function()
	local wolf = def("grauwolf") -- 2..3
	Expect.equal(ForestRules.groupSize(wolf, 0), 2)
	Expect.equal(ForestRules.groupSize(wolf, 0.49), 2)
	Expect.equal(ForestRules.groupSize(wolf, 0.5), 3)
	Expect.equal(ForestRules.groupSize(wolf, 0.9999), 3)
	Expect.equal(ForestRules.groupSize(def("wurzelkriecher"), 0.7), 1)
end

tests["pickFor: Art passend zur Ebene, Elite getrennt, sonst die nächste"] = function()
	local c = config()
	local layer1 = ForestRules.pickFor(c, 1, false, 0)
	Expect.truthy(layer1 == "dornenhase" or layer1 == "wurzelkriecher", "Ebene 1")
	Expect.equal(ForestRules.pickFor(c, 6, true, 0.5), "hornkeiler", "einzige Elite")
	local layer10 = ForestRules.pickFor(c, 10, false, 0.99)
	local def10 = c.monsters[layer10 :: string]
	Expect.truthy(def10.levelMin <= 10 and def10.levelMax >= 10, "Stufenbereich enthält 10")
	Expect.truthy(ForestRules.pickFor(c, 99, false, 0) ~= nil, "weit außerhalb: nächste Art")
end

tests["surroundAngle: Rudel verteilt sich gleichmäßig, mindestens der Mindestabstand"] = function()
	Expect.equal(ForestRules.surroundAngle(1, 3, 60, 0), 0)
	Expect.equal(ForestRules.surroundAngle(2, 3, 60, 0), 120)
	Expect.equal(ForestRules.surroundAngle(3, 3, 60, 0), 240)
	Expect.equal(ForestRules.surroundAngle(1, 1, 60, 45), 45, "allein: Startwinkel")
	-- 8 Mitglieder, 60 Grad Mindestabstand: nur 6 Plätze, das 7. teilt sich den 1.
	Expect.equal(ForestRules.surroundAngle(7, 8, 60, 0), ForestRules.surroundAngle(1, 8, 60, 0))
end

tests["Fähigkeiten: Zauberzeit, Vorwarnung, Abklingzeit, Unterbrechbarkeit"] = function()
	local mend = ForestRules.abilityOfKind(def("sporling"), "healAllies")
	Expect.truthy(mend ~= nil, "Sporling heilt")
	local ability = mend :: ForestRules.Ability
	Expect.equal(ForestRules.windupOf(ability), 1.2)
	Expect.truthy(ForestRules.isInterruptible(ability), "Zauber")
	Expect.equal(ForestRules.cooldownOf(ability), 8)
	local leap = ForestRules.abilityOfKind(def("dornenhase"), "leap") :: ForestRules.Ability
	Expect.equal(ForestRules.isInterruptible(leap), false, "Vorwarnung ist nicht unterbrechbar")
	local reposition =
		ForestRules.abilityOfKind(def("waldraeuber"), "reposition") :: ForestRules.Ability
	Expect.equal(ForestRules.cooldownOf(reposition), 6, "everySeconds")
	Expect.isNil(ForestRules.abilityOfKind(def("grauwolf"), "leap"), "keine Art")
end

tests["dummyDef: Test-Puppe mit Faktor 1 und ohne Fähigkeiten"] = function()
	local values: ForestRules.DummyValues = {
		aggroRange = 20,
		attackRange = 6,
		leashDistance = 45,
		attackIntervalSeconds = 1.5,
		moveSpeed = 12,
		respawnSeconds = 6,
		armor = 0,
	}
	local normal = ForestRules.dummyDef(values, false, "Combat.DummyName")
	local elite = ForestRules.dummyDef(values, true, "Combat.DummyName")
	Expect.equal(normal.id, "dummy")
	Expect.equal(elite.id, "dummyElite")
	Expect.equal(ForestRules.levelFor(normal, 40), 40)
	Expect.equal(#normal.abilities, 0)
	Expect.equal(normal.hpFactor, 1)
end

return tests

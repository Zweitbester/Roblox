--!strict
-- Tests für ReplicatedStorage.Shared.ClassRules (T-0017): Startklassen, Hauptattribut, LP-Faktor.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local Expect = require(script.Parent.Expect)
local StatRules = require(ReplicatedStorage.Shared.StatRules)

local tests: { [string]: () -> () } = {}

local function attributes(): { string }
	local stats = assert(StatRules.load(CharacterTestData.raw().stats))
	return stats.attributes
end

local function config(): ClassRules.Config
	local loaded, err = ClassRules.load(CharacterTestData.raw().classes, attributes())
	return assert(loaded, err)
end

tests["10 Startklassen (Grundklassen), keine Pfad-, Kombinations- oder legendären Klassen"] = function()
	local c = config()
	local ids = ClassRules.starterIds(c)
	Expect.equal(#ids, 10, "Anzahl")
	for _, id in
		{
			"krieger",
			"berserker",
			"faustkaempfer",
			"schurke",
			"jaeger",
			"bolzenschuetze",
			"magier",
			"kleriker",
			"druide",
			"barde",
		}
	do
		Expect.truthy(ClassRules.isStarter(c, id), id)
	end
	for _, id in { "waechter", "ritter", "feldkaplan", "weltenwanderer", "gibtEsNicht" } do
		Expect.equal(ClassRules.isStarter(c, id), false, id)
	end
	Expect.equal(ClassRules.isStarter(c, 5), false, "Zahl")
	Expect.equal(ClassRules.isStarter(c, nil), false, "nil")
end

tests["Hauptattribut und LP-Faktor der Grundklassen stimmen mit classes.md überein"] = function()
	local c = config()
	local krieger = assert(ClassRules.stats(c, "krieger"))
	Expect.equal(krieger.primaryAttribute, "strength", "Krieger Haupt")
	Expect.equal(krieger.secondaryAttribute, "constitution", "Krieger Zweit")
	Expect.equal(krieger.lpFactor, 12, "Krieger LP-Faktor")
	local magier = assert(ClassRules.stats(c, "magier"))
	Expect.equal(magier.primaryAttribute, "intelligence", "Magier Haupt")
	Expect.equal(magier.lpFactor, 6, "Magier LP-Faktor")
	local barde = assert(ClassRules.stats(c, "barde"))
	Expect.equal(barde.primaryAttribute, "charisma", "Barde Haupt")
end

tests["Pfad-Klassen übernehmen die Werte ihrer Grundklasse, Kombinationen tragen eigene; legendär hat keine"] = function()
	local c = config()
	local waechter = assert(ClassRules.stats(c, "waechter"))
	Expect.equal(waechter.primaryAttribute, "strength", "Wächter Haupt")
	Expect.equal(waechter.lpFactor, 12, "Wächter LP")
	local zauberschuetze = assert(ClassRules.stats(c, "zauberschuetze"))
	Expect.equal(zauberschuetze.primaryAttribute, "dexterity", "Zauberschütze Haupt")
	Expect.equal(zauberschuetze.lpFactor, 8, "Zauberschütze LP")
	Expect.isNil(ClassRules.stats(c, "weltenwanderer"), "legendär")
	Expect.isNil(ClassRules.stats(c, "gibtEsNicht"), "unbekannt")
	Expect.isNil(ClassRules.stats(c, nil), "nil")
end

tests["jede Klasse mit Werten nutzt nur bekannte Attribute"] = function()
	local c = config()
	local known: { [string]: boolean } = {}
	for _, id in attributes() do
		known[id] = true
	end
	for id, stats in c.stats do
		Expect.truthy(known[stats.primaryAttribute], id .. " Hauptattribut")
		Expect.truthy(known[stats.secondaryAttribute], id .. " Zweitattribut")
		Expect.truthy(stats.lpFactor > 0, id .. " LP-Faktor")
	end
end

tests["fehlerhafte Klassendaten werden abgelehnt"] = function()
	local unknownAttribute = CharacterTestData.raw()
	unknownAttribute.classes.classes.krieger.primaryAttribute = "luck"
	Expect.truthy(select(2, ClassRules.load(unknownAttribute.classes, attributes())), "Attribut")

	local noLp = CharacterTestData.raw()
	noLp.classes.classes.magier.lpFactor = 0
	Expect.truthy(select(2, ClassRules.load(noLp.classes, attributes())), "LP-Faktor 0")

	local brokenPath = CharacterTestData.raw()
	brokenPath.classes.classes.waechter.statsFrom = "gibtEsNicht"
	Expect.truthy(select(2, ClassRules.load(brokenPath.classes, attributes())), "statsFrom")

	Expect.truthy(select(2, ClassRules.load(nil, attributes())), "nil")
end

return tests

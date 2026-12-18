--!strict
-- Tests für ReplicatedStorage.Shared.RaceRules (T-0017): 12 Rassen, Boni, Merkmale, Zubehör-Haken.
-- Akzeptanzkriterien aus design/systems/races.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local RaceRules = require(ReplicatedStorage.Shared.RaceRules)
local StatRules = require(ReplicatedStorage.Shared.StatRules)

local tests: { [string]: () -> () } = {}

local function attributes(): { string }
	local stats = assert(StatRules.load(CharacterTestData.raw().stats))
	return stats.attributes
end

local function load(raw: any): (RaceRules.Config?, string?)
	return RaceRules.load(raw.races, raw.raceAccessories, attributes())
end

local function config(): RaceRules.Config
	local loaded, err = load(CharacterTestData.raw())
	return assert(loaded, err)
end

tests["genau 12 Rassen in der Reihenfolge der Spec, jede mit zwei Merkmalen"] = function()
	local c = config()
	local ids = RaceRules.ids(c)
	Expect.equal(#ids, 12, "Anzahl")
	Expect.equal(ids[1], "mensch", "erste Rasse")
	Expect.equal(ids[12], "felari", "letzte Rasse")
	for _, id in ids do
		local race = assert(RaceRules.get(c, id), id)
		local traitCount = 0
		for _ in race.traits do
			traitCount += 1
		end
		Expect.equal(traitCount, 2, "Merkmale von " .. id)
	end
end

tests["Bonus-Summe je Rasse +5, Mensch +6 (+1 auf alle)"] = function()
	local c = config()
	local stats = assert(StatRules.load(CharacterTestData.raw().stats))
	for _, id in RaceRules.ids(c) do
		local bonus = assert(RaceRules.attributeBonus(c, id), id)
		local sum = StatRules.sum(bonus)
		Expect.equal(sum, if id == "mensch" then 6 else 5, "Summe " .. id)
		for _, attribute in stats.attributes do
			Expect.truthy(bonus[attribute] ~= nil, id .. " hat Eintrag für " .. attribute)
		end
	end
	local ork = assert(RaceRules.attributeBonus(c, "ork"))
	Expect.equal(ork.strength, 3, "Ork STÄ")
	Expect.equal(ork.constitution, 2, "Ork KON")
	Expect.equal(ork.charisma, 0, "Ork CHA")
end

tests["attributeBonus liefert eine Kopie; unbekannte Rasse liefert nil"] = function()
	local c = config()
	local bonus = assert(RaceRules.attributeBonus(c, "elf"))
	bonus.dexterity = 99
	local again = assert(RaceRules.attributeBonus(c, "elf"))
	Expect.equal(again.dexterity, 2, "Original unverändert")
	Expect.isNil(RaceRules.attributeBonus(c, "drache"), "unbekannt")
	Expect.isNil(RaceRules.get(c, 5), "Zahl statt Text")
	Expect.isNil(RaceRules.get(c, nil), "nil")
end

tests["Merkmalswerte: Steinhünen Traglast +25 %, Katzenlandung ist erlaubt"] = function()
	local c = config()
	Expect.equal(RaceRules.traitValue(c, "steinhuenen", "carryCapacityBonus"), 0.25, "Lastträger")
	Expect.equal(
		RaceRules.traitValue(c, "felari", "fallDamageFreeHeightFactor"),
		2,
		"Katzenlandung"
	)
	Expect.isNil(RaceRules.traitValue(c, "elf", "carryCapacityBonus"), "Elf ohne Traglastbonus")
	Expect.isNil(RaceRules.traitValue(c, "drache", "carryCapacityBonus"), "unbekannte Rasse")
end

tests["Merkmal, das Sprunghöhe, Grundtempo oder Trefferfläche ändert, wird beim Laden abgelehnt"] = function()
	for _, key in
		{ "jumpHeightBonus", "hitboxScale", "baseSpeedBonus", "walkSpeedBonus", "bodySizeBonus" }
	do
		local raw = CharacterTestData.raw()
		raw.races.races.elf.traits.feineSinne[key] = 0.1
		local loaded, err = load(raw)
		Expect.isNil(loaded, "Rasse mit " .. key)
		Expect.contains(err, "Regel 3", "Meldung für " .. key)
	end
end

tests["fehlerhafte Rassendaten werden abgelehnt"] = function()
	local wrongSum = CharacterTestData.raw()
	wrongSum.races.races.elf.attributeBonus.strength = 1
	Expect.contains(select(2, load(wrongSum)), "Bonus-Summe", "Summe 6 außer Mensch")

	local unknownAttribute = CharacterTestData.raw()
	unknownAttribute.races.races.elf.attributeBonus.luck = 1
	Expect.contains(select(2, load(unknownAttribute)), "Attributbonus", "unbekanntes Attribut")

	local negative = CharacterTestData.raw()
	negative.races.races.ork.attributeBonus.charisma = -1
	negative.races.races.ork.attributeBonus.strength = 4
	Expect.contains(select(2, load(negative)), "Attributbonus", "negativer Bonus")

	local missingFromOrder = CharacterTestData.raw()
	table.remove(missingFromOrder.races.order)
	Expect.contains(select(2, load(missingFromOrder)), "fehlt in order", "Rasse nicht in order")

	local unknownInOrder = CharacterTestData.raw()
	table.insert(unknownInOrder.races.order, "drache")
	Expect.contains(select(2, load(unknownInOrder)), "order", "unbekannte Rasse in order")

	local doubled = CharacterTestData.raw()
	doubled.races.order[2] = "mensch"
	Expect.contains(select(2, load(doubled)), "order", "doppelt in order")

	local noTraits = CharacterTestData.raw()
	noTraits.races.races.gnom.traits = {}
	Expect.contains(select(2, load(noTraits)), "traits", "ohne Merkmale")

	Expect.truthy(select(2, RaceRules.load(nil, nil, attributes())), "nil")
end

tests["Zubehör-Haken: Elf hat Ohren am Kopf, Mensch keines, Kopien sind unabhängig"] = function()
	local c = config()
	local elf = assert(RaceRules.accessories(c, "elf"))
	Expect.equal(#elf, 1, "Elf: ein Teil")
	Expect.equal(elf[1].kind, "ears", "Art")
	Expect.equal(elf[1].attachment, "HatAttachment", "Befestigungspunkt")
	Expect.equal(elf[1].model, "", "noch kein Modell")
	elf[1].attachment = "verändert"
	local again = assert(RaceRules.accessories(c, "elf"))
	Expect.equal(again[1].attachment, "HatAttachment", "Original unverändert")
	local human = assert(RaceRules.accessories(c, "mensch"))
	Expect.equal(#human, 0, "Mensch ohne Zubehör")
	Expect.isNil(RaceRules.accessories(c, "drache"), "unbekannte Rasse")
end

tests["jede Rasse hat gültiges Zubehör (außer Mensch), Befestigungspunkte je Rasse eindeutig"] = function()
	local c = config()
	for _, id in RaceRules.ids(c) do
		local list = assert(RaceRules.accessories(c, id), id)
		if id ~= "mensch" then
			Expect.truthy(#list >= 1, "Zubehör für " .. id)
		end
		local used: { [string]: boolean } = {}
		for _, accessory in list do
			Expect.isNil(
				used[accessory.attachment],
				id .. " belegt doppelt " .. accessory.attachment
			)
			used[accessory.attachment] = true
		end
	end
	local sarn = assert(RaceRules.accessories(c, "sarn"))
	Expect.equal(#sarn, 2, "Sarn: Schuppen und Hörner")
end

tests["fehlerhafte Zubehördaten werden abgelehnt"] = function()
	local unknownAccessory = CharacterTestData.raw()
	table.insert(unknownAccessory.raceAccessories.byRace.elf, "gibtEsNicht")
	Expect.contains(
		select(2, load(unknownAccessory)),
		"unbekanntes Zubehör",
		"unbekanntes Zubehör"
	)

	local unknownRace = CharacterTestData.raw()
	unknownRace.raceAccessories.byRace.drache = {}
	Expect.contains(select(2, load(unknownRace)), "unbekannte Rasse", "Rasse unbekannt")

	local badAttachment = CharacterTestData.raw()
	badAttachment.raceAccessories.accessories.elfOhren.attachment = "NurEinName"
	Expect.contains(select(2, load(badAttachment)), "ungültig", "Befestigungspunkt unbekannt")

	local clash = CharacterTestData.raw()
	table.insert(clash.raceAccessories.byRace.sarn, "elfOhren") -- HatAttachment schon durch Hörner belegt
	Expect.contains(select(2, load(clash)), "doppelt", "gleicher Befestigungspunkt")
end

return tests

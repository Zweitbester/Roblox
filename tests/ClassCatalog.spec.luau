--!strict
-- Tests für ReplicatedStorage.Shared.ClassCatalog (T-0028): Daten laden, Ränge und Klassenpunkte,
-- Freischalt-Ränge der Klassen-Skills, Seltenheit der Kombination. Regeln: design/systems/classes.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function catalog(): ClassCatalog.Config
	return ClassTestData.catalog()
end

tests["load: echte Daten sind gültig, 51 Klassen (10 Grund, 20 Pfad, 16 Kombination, 5 legendär) und 16 Rezepte"] = function()
	local c = catalog()
	local counts: { [string]: number } = { base = 0, path = 0, combination = 0, legendary = 0 }
	local total = 0
	for _, info in c.classes do
		counts[info.kind] += 1
		total += 1
	end
	Expect.equal(total, 51, "Klassen")
	Expect.equal(counts.base, 10, "Grundklassen")
	Expect.equal(counts.path, 20, "Pfadklassen")
	Expect.equal(counts.combination, 16, "Kombinationsklassen")
	Expect.equal(counts.legendary, 5, "legendäre Klassen")
	Expect.equal(#c.recipeIds, 16, "Rezepte")
	Expect.equal(c.maxRank, 10, "Meisterschaft")
end

tests["Klassenpunkte je Rang: Basis × Rang, Summe bis Meisterschaft = 45 × Basis"] = function()
	local c = catalog()
	-- gewöhnlich 50, ungewöhnlich 100, selten 200, episch 400, legendär 400 (classes.md Regel 2)
	local samples = {
		krieger = 50,
		waechter = 100,
		ritter = 200,
		templer = 400,
		weltenwanderer = 400,
	}
	for classId, base in samples do
		Expect.equal(ClassCatalog.kpForRank(c, classId, 1), 0, classId .. " Rang 1")
		Expect.equal(ClassCatalog.kpForRank(c, classId, 2), base, classId .. " Rang 2 = Basis × 1")
		Expect.equal(
			ClassCatalog.kpForRank(c, classId, 3),
			base * 3,
			classId .. " Rang 3 = Basis × (1 + 2)"
		)
		Expect.equal(ClassCatalog.masteryKp(c, classId), 45 * base, classId .. " Meisterschaft")
	end
end

tests["rankForKp: Grenzen genau, Obergrenze Meisterschaft"] = function()
	local c = catalog()
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 0), 1, "0 KP")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 49.5), 1, "knapp unter Rang 2")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 50), 2, "genau Rang 2")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 149), 2, "knapp unter Rang 3")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 150), 3, "genau Rang 3")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 2249), 9, "knapp unter Meisterschaft")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 2250), 10, "Meisterschaft")
	Expect.equal(ClassCatalog.rankForKp(c, "krieger", 1e9), 10, "nie über Rang 10")
	Expect.equal(ClassCatalog.rankForKp(c, "ritter", 8999), 9, "Basis 200: knapp unter 9000")
	Expect.equal(ClassCatalog.rankForKp(c, "ritter", 9000), 10, "Basis 200: Meisterschaft")
end

tests["Freischalt-Ränge: Grundklasse 1/3/6/10, Pfadklasse erbt Rang 1 und 3"] = function()
	local c = catalog()
	local krieger = c.classes.krieger
	Expect.equal(krieger.unlockRank.herausfordern, 1, "Kennzeichen-Skill")
	Expect.equal(krieger.unlockRank.schildwall, 3, "zweiter Skill")
	Expect.equal(krieger.unlockRank.schildschlag, 6, "dritter Skill")
	Expect.equal(krieger.unlockRank.bollwerkRuf, 10, "vierter Skill")
	local ritter = c.classes.ritter
	Expect.equal(ritter.unlockRank.herausfordern, 1, "geerbt Rang 1")
	Expect.equal(ritter.unlockRank.schildwall, 3, "geerbt Rang 3")
	Expect.equal(ritter.unlockRank.lanzenangriff, 6, "eigener Skill Rang 6")
	Expect.equal(ritter.unlockRank.ehrenduell, 10, "eigener Skill Rang 10")
	Expect.equal(ritter.pathBase, "krieger", "Grundklasse")
	Expect.equal(ritter.pathPrevious, "waechter", "Vorstufe")
end

tests["Kombinationsklasse: alle Skills der Eingänge ab Rang 1, eigene Skills Rang 1 und 10"] = function()
	local c = catalog()
	local templer = c.classes.templer
	Expect.equal(#templer.skills, 10, "4 + 4 + 2 Skills")
	Expect.equal(templer.unlockRank.herausfordern, 1, "Skill von Ritter")
	Expect.equal(templer.unlockRank.ehrenduell, 1, "Rang-10-Skill von Ritter schon ab Rang 1")
	Expect.equal(templer.unlockRank.lichtsegen, 1, "Skill von Priester")
	Expect.equal(templer.unlockRank.lichtklinge, 1, "eigener Skill Rang 1")
	Expect.equal(templer.unlockRank.heiligerZorn, 10, "eigener Skill Rang 10")
	Expect.equal(templer.inputs and templer.inputs[1], "ritter", "Eingang A")
	Expect.equal(templer.inputs and templer.inputs[2], "priester", "Eingang B")
end

tests["Skill-Zahl je Klasse: 4 (Grund, Pfad, legendär), Kombination = Eingänge + 2"] = function()
	local c = catalog()
	for id, info in c.classes do
		if info.kind == "combination" then
			local inputs = assert(info.inputs, id)
			local expected = #c.classes[inputs[1]].skills + #c.classes[inputs[2]].skills + 2
			Expect.equal(#info.skills, expected, id .. " Skills")
		else
			Expect.equal(#info.skills, 4, id .. " Skills")
		end
	end
end

tests["kein Skill gehört zwei Klassen als eigener Skill"] = function()
	local raw = ClassTestData.raw()
	local owner: { [string]: string } = {}
	for id, entry in raw.classes.classes do
		local own: { string } = {}
		if entry.ownSkills ~= nil then
			for _, skillId in entry.ownSkills do
				table.insert(own, skillId)
			end
		elseif entry.pathBase == nil and entry.combination == nil then
			own = entry.skills -- Grund- und legendäre Klassen: alle 4 sind eigene Skills
		end
		for _, skillId in own do
			Expect.isNil(
				owner[skillId],
				skillId .. " gehört " .. tostring(owner[skillId]) .. " und " .. id
			)
			owner[skillId] = id
		end
	end
end

tests["combinedRarity: gleich + 1, verschieden = höhere, Episch ist die Obergrenze, Legendär nie"] = function()
	local c = catalog()
	Expect.equal(ClassCatalog.combinedRarity(c, "common", "common"), "uncommon", "gew + gew")
	Expect.equal(ClassCatalog.combinedRarity(c, "uncommon", "uncommon"), "rare", "ungew + ungew")
	Expect.equal(ClassCatalog.combinedRarity(c, "rare", "rare"), "epic", "selten + selten")
	Expect.equal(
		ClassCatalog.combinedRarity(c, "rare", "uncommon"),
		"rare",
		"höhere Eingangsstufe"
	)
	Expect.equal(
		ClassCatalog.combinedRarity(c, "uncommon", "common"),
		"uncommon",
		"höhere Eingangsstufe"
	)
	Expect.isNil(
		ClassCatalog.combinedRarity(c, "epic", "rare"),
		"episch ist nicht weiter kombinierbar"
	)
	Expect.isNil(ClassCatalog.combinedRarity(c, "epic", "epic"), "episch + episch")
	Expect.isNil(
		ClassCatalog.combinedRarity(c, "legendary", "common"),
		"legendär entsteht nie durch Kombination"
	)
	Expect.isNil(ClassCatalog.combinedRarity(c, "common", "unbekannt"), "unbekannt")
end

tests["alle 16 Rezepte: Ergebnis-Seltenheit folgt der Kombinationsregel"] = function()
	local c = catalog()
	for _, recipeId in c.recipeIds do
		local recipe = c.recipes[recipeId]
		local a = c.classes[recipe.inputs[1]]
		local b = c.classes[recipe.inputs[2]]
		Expect.equal(
			ClassCatalog.combinedRarity(c, a.rarity, b.rarity),
			c.classes[recipe.result].rarity,
			recipeId
		)
		Expect.truthy(c.combination.costs[c.classes[recipe.result].rarity], recipeId .. " Kosten")
	end
	Expect.equal(c.classes.templer.rarity, "epic", "Templer episch")
	Expect.equal(
		c.classes.runenritter.rarity,
		"rare",
		"Runenritter: selten + ungewöhnlich = selten"
	)
end

tests["load: fehlerhafte Daten werden abgelehnt"] = function()
	local raw = ClassTestData.raw()
	raw.classes.recipes[1].inputs = { "krieger", "kleriker" }
	local c, err = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "Rezept passt nicht zur Klasse")
	Expect.contains(err, "templer", "Meldung nennt das Rezept")

	raw = ClassTestData.raw()
	raw.classes.classes.templer.rarity = "rare"
	c = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "Seltenheit widerspricht der Kombinationsregel")

	raw = ClassTestData.raw()
	raw.classSkills.skills.herausfordern = nil
	c, err = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "Skill fehlt in classSkills.json")
	Expect.contains(err, "herausfordern", "Meldung nennt den Skill")

	raw = ClassTestData.raw()
	raw.classes.training.proximityStuds = nil
	c = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "Training ohne Reichweite")

	raw = ClassTestData.raw()
	raw.classes.classes.krieger.skills = { "herausfordern" }
	c = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "Grundklasse mit nur einem Skill")

	raw = ClassTestData.raw()
	raw.classes.rarities = nil
	c = ClassCatalog.load(raw.classes, raw.classSkills)
	Expect.isNil(c, "ohne Seltenheitsstufen")

	c = ClassCatalog.load("kaputt", raw.classSkills)
	Expect.isNil(c, "keine Tabelle")
end

return tests

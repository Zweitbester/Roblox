--!strict
-- Tests für ReplicatedStorage.Shared.ProfileMigrations (T-0016; Testliste aus architecture.md „Spielerprofil“).
-- Stand: Version 7 (v3 -> v4: Klassensammlung, T-0028; v4 -> v5: Inventar und xpDebt, T-0030; v5 -> v6: Crafting, T-0029;
-- v6 -> v7: Skill-Ränge durch Nutzung und Gedächtnis, T-0041).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)
local ProfileMigrations = require(ReplicatedStorage.Shared.ProfileMigrations)

local tests: { [string]: () -> () } = {}

-- Skill-Stand bis Version 6 (Eingabe älterer Profile).
local function emptySkillsV6(): { [string]: any }
	return { ranks = {}, slots = {}, questPoints = 0, resetUsed = false }
end

-- Skill-Stand ab Version 7 (T-0041): Ränge durch Nutzung, Gedächtnis.
local function emptySkills(): { [string]: any }
	return {
		ranks = {},
		rankXp = {},
		known = {},
		slots = {},
		questPoints = 0,
		resetUsed = false,
		memoryBonus = 0,
	}
end

local function emptyClasses(): { [string]: any }
	return { owned = {}, recipes = {}, training = { day = 0, learned = {}, taught = 0 } }
end

-- Felder, die v4 -> v5 (T-0030: equipment, inventory.nextId, xpDebt) und v5 -> v6 (T-0029: crafting) ergänzen.
local function addLatest(profile: { [string]: any }, nextId: number): { [string]: any }
	profile.v = 7
	profile.skills = emptySkills()
	profile.equipment = {}
	profile.inventory = { nextId = nextId }
	profile.xpDebt = 0
	profile.crafting = { professions = {}, recipes = {}, calm = false }
	return profile
end

local function profileV3(): { [string]: any }
	local profile = {
		v = 3,
		gold = 250,
		stacks = {},
		items = {},
		anwaerter = {},
		cooldowns = {},
		skills = emptySkillsV6(),
	}
	return profile
end

local function profileV1(): { [string]: any }
	return {
		v = 1,
		gold = 250,
		stacks = { ["mat.eisenerz"] = 12 },
		items = { { templateId = "eq.schwert", quality = 3 } },
		betreten = { lindenrast = 1765000000 },
	}
end

tests["aktuelle Version ist 7"] = function()
	Expect.equal(ProfileMigrations.CURRENT_VERSION, 7, "CURRENT_VERSION")
end

tests["v1 ohne neue Felder wird zu v4 mit leeren Tabellen, Skill-Stand und Klassensammlung, Rest unverändert"] = function()
	local migrated, err = ProfileMigrations.migrate(profileV1())
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	local expected = addLatest(profileV1(), 2)
	expected.items[1].id = "i1"
	expected.anwaerter = {}
	expected.cooldowns = {}
	expected.skills = emptySkills()
	expected.classes = emptyClasses()
	Expect.deepEqual(migrated, expected, "migriertes Profil")
end

tests["vorhandenes anwaerter bleibt unverändert"] = function()
	local input = profileV1()
	input.anwaerter = { ["leg.sturmherz"] = 1765000123 }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.anwaerter, { ["leg.sturmherz"] = 1765000123 }, "anwaerter")
	Expect.deepEqual(migrated.cooldowns, {}, "cooldowns")
end

tests["zweimal migrieren ergibt dasselbe (idempotent)"] = function()
	local once = ProfileMigrations.migrate(profileV1())
	assert(once, "erste Migration fehlt")
	local twice = ProfileMigrations.migrate(once)
	assert(twice, "zweite Migration fehlt")
	Expect.deepEqual(twice, once, "zweimal migriert")
	Expect.truthy(twice ~= once, "Ergebnis ist eine Kopie")
end

tests["v2 -> v3: leeres skills (Grundprofil v2) bekommt ranks, slots, questPoints, resetUsed"] = function()
	local input = profileV1()
	input.v = 2
	input.anwaerter = {}
	input.cooldowns = {}
	input.skills = {}
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.v, 7, "Version")
	Expect.deepEqual(migrated.skills, emptySkills(), "Skill-Stand")
	Expect.deepEqual(input.skills, {}, "Eingabe unverändert")
end

tests["v2 -> v3: vorhandene Skill-Einträge bleiben, nur Fehlendes wird ergänzt"] = function()
	local input = profileV1()
	input.v = 2
	input.skills = { ranks = { wuchtschlag = 2 }, questPoints = 4 }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.skills.ranks, { wuchtschlag = 2 }, "ranks bleibt")
	Expect.equal(migrated.skills.questPoints, 4, "questPoints bleibt")
	Expect.deepEqual(migrated.skills.slots, {}, "slots ergänzt")
	Expect.equal(migrated.skills.resetUsed, false, "resetUsed ergänzt")
	local used = profileV1()
	used.v = 2
	used.skills = { resetUsed = true }
	local keep = ProfileMigrations.migrate(used)
	assert(keep, "Profil fehlt")
	Expect.equal(keep.skills.resetUsed, true, "true bleibt true")
end

tests["v2 -> v3: beschädigtes skills (keine Tabelle) wird nicht überschrieben"] = function()
	local input = profileV1()
	input.v = 2
	input.skills = "kaputt"
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.skills, "kaputt", "unverändert, validate meldet es später")
	Expect.equal(migrated.v, 7, "Version trotzdem 7")
end

tests["v3 -> v4: leeres Profil bekommt eine leere Klassensammlung, nichts sonst ändert sich"] = function()
	local input = profileV3()
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.v, 7, "Version")
	Expect.deepEqual(migrated.classes, emptyClasses(), "Klassensammlung")
	local expected = profileV3()
	addLatest(expected, 1)
	expected.classes = emptyClasses()
	Expect.deepEqual(migrated, expected, "Rest unverändert")
	Expect.deepEqual(input, profileV3(), "Eingabe unverändert")
end

tests["v3 -> v4: Charakter mit Startklasse beginnt mit dieser Klasse als Hauptklasse (voll gelernt, Rang 1)"] = function()
	local input = profileV3()
	input.character =
		{ race = "mensch", startClass = "krieger", level = 7, experience = 40, freePoints = 0 }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.classes.owned, { krieger = { kp = 0 } }, "Sammlung")
	Expect.equal(migrated.classes.main, "krieger", "Hauptklasse")
	Expect.isNil(migrated.classes.sub, "keine Nebenklasse")
	Expect.deepEqual(migrated.character, input.character, "Charakter unverändert")
	local catalog = ClassTestData.catalog()
	Expect.isNil(ClassState.validate(catalog, migrated.classes), "gültiger Stand für ClassState")
	Expect.equal(ClassState.rankOf(catalog, migrated.classes, "krieger"), 1, "Rang 1")
end

tests["v3 -> v4: ohne Charakter oder mit ungültiger Startklasse wird nichts erfunden"] = function()
	local noCharacter = ProfileMigrations.migrate(profileV3())
	assert(noCharacter, "Profil fehlt")
	Expect.deepEqual(noCharacter.classes.owned, {}, "ohne Charakter")
	Expect.isNil(noCharacter.classes.main, "keine Hauptklasse")

	local broken = profileV3()
	broken.character = { startClass = 5 }
	local migratedBroken = ProfileMigrations.migrate(broken)
	assert(migratedBroken, "Profil fehlt")
	Expect.deepEqual(migratedBroken.classes.owned, {}, "Startklasse keine Zeichenkette")

	local brokenCharacter = profileV3()
	brokenCharacter.character = "kaputt"
	local migratedCharacter = ProfileMigrations.migrate(brokenCharacter)
	assert(migratedCharacter, "Profil fehlt")
	Expect.deepEqual(migratedCharacter.classes.owned, {}, "Charakter keine Tabelle")
	Expect.equal(migratedCharacter.character, "kaputt", "Charakter bleibt")
end

tests["v3 -> v4: vorhandene classes-Einträge bleiben, nur Fehlendes wird ergänzt"] = function()
	local input = profileV3()
	input.character = { startClass = "krieger" }
	input.classes = {
		owned = { magier = { kp = 120 } },
		main = "magier",
		training = { taught = 2 },
	}
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(
		migrated.classes.owned,
		{ magier = { kp = 120 } },
		"Sammlung nicht um die Startklasse ergänzt"
	)
	Expect.equal(migrated.classes.main, "magier", "Hauptklasse bleibt")
	Expect.deepEqual(migrated.classes.recipes, {}, "recipes ergänzt")
	Expect.deepEqual(
		migrated.classes.training,
		{ day = 0, learned = {}, taught = 2 },
		"training ergänzt, taught bleibt"
	)
	Expect.equal(input.classes.recipes, nil, "Eingabe unverändert")

	local withRecipes = profileV3()
	withRecipes.classes = { owned = {}, recipes = { templer = true }, lastEpicCombineAt = 123 }
	local kept = ProfileMigrations.migrate(withRecipes)
	assert(kept, "Profil fehlt")
	Expect.deepEqual(kept.classes.recipes, { templer = true }, "Rezepte bleiben")
	Expect.equal(kept.classes.lastEpicCombineAt, 123, "lastEpicCombineAt bleibt")
end

tests["v3 -> v4: leere Sammlung mit Hauptklasse wird nicht neu gesetzt"] = function()
	local input = profileV3()
	input.character = { startClass = "krieger" }
	input.classes = { owned = {}, main = "magier" }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.classes.owned, {}, "nichts ergänzt")
	Expect.equal(migrated.classes.main, "magier", "Hauptklasse bleibt")
end

tests["v3 -> v4: beschädigtes classes (keine Tabelle) wird nicht überschrieben"] = function()
	local input = profileV3()
	input.character = { startClass = "krieger" }
	input.classes = "kaputt"
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.classes, "kaputt", "unverändert, ClassState.validate meldet es später")
	Expect.equal(migrated.v, 7, "Version trotzdem 7")
end

tests["v4 -> v5: Klassensammlung bleibt, Startklasse wird nicht erneut eingetragen"] = function()
	local input = profileV3()
	input.v = 4
	input.character = { startClass = "krieger" }
	input.classes = emptyClasses()
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.classes, emptyClasses(), "Klassen unverändert")
	Expect.truthy(migrated ~= input, "Kopie")
end

tests["v4 -> v5: bekommt equipment, inventory.nextId und xpDebt, Rest bleibt, Eingabe unverändert"] = function()
	local input = profileV3()
	input.v = 4
	input.classes = emptyClasses()
	input.stacks = { ["raw.herb.1"] = 4 }
	input.uniques = { ["uid-1"] = true }
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	local expected = addLatest(profileV3(), 1)
	expected.classes = emptyClasses()
	expected.stacks = { ["raw.herb.1"] = 4 }
	expected.uniques = { ["uid-1"] = true }
	Expect.deepEqual(migrated, expected, "migriert")
	Expect.equal(migrated.gold, 250, "Gold bleibt")
	Expect.equal(migrated.xpDebt, 0, "xpDebt Standard 0")
	Expect.equal(input.v, 4, "Eingabe unverändert")
	Expect.isNil(input.equipment, "Eingabe ohne equipment")
end

tests["v4 -> v5: vorhandene Werte (xpDebt, equipment, nextId) werden nicht überschrieben"] = function()
	local input = profileV3()
	input.v = 4
	input.classes = emptyClasses()
	input.xpDebt = 12
	input.equipment = { mainHand = { id = "i3" } }
	input.inventory = { nextId = 9 }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.xpDebt, 12, "xpDebt")
	Expect.deepEqual(migrated.equipment, { mainHand = { id = "i3" } }, "equipment")
	Expect.equal(migrated.inventory.nextId, 9, "nextId")
end

tests["v4 -> v5: Einzelstücke ohne Id bekommen fortlaufende Ids, vorhandene Ids bleiben"] = function()
	local input = profileV3()
	input.v = 4
	input.classes = emptyClasses()
	input.inventory = { nextId = 5 }
	input.items = { { slot = "chest" }, { id = "i2", slot = "boots" }, { slot = "legs" } }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.items[1].id, "i5", "erste")
	Expect.equal(migrated.items[2].id, "i2", "vorhandene")
	Expect.equal(migrated.items[3].id, "i6", "dritte")
	Expect.equal(migrated.inventory.nextId, 7, "Zähler")
end

tests["v4 -> v5: beschädigtes inventory (keine Tabelle) bleibt unberührt, nichts geht verloren"] = function()
	local input = profileV3()
	input.v = 4
	input.classes = emptyClasses()
	input.inventory = "kaputt"
	input.items = { { slot = "chest" } }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.inventory, "kaputt", "unverändert")
	Expect.equal(migrated.v, 7, "Version")
	Expect.isNil(migrated.items[1].id, "Stück unberührt")
end

tests["Das Grundprofil-Template hat die v5-, v6- und v7-Felder (Falle: nil überschreibt keine Standardwerte)"] = function()
	local template = require(game:GetService("ServerScriptService").Server.ProfileTemplate)
	local profile: any = template.create()
	Expect.equal(profile.v, 7, "Version")
	Expect.equal(profile.xpDebt, 0, "xpDebt")
	Expect.deepEqual(profile.equipment, {}, "equipment")
	Expect.equal(profile.inventory.nextId, 1, "nextId")
	Expect.deepEqual(profile.crafting.professions, {}, "crafting.professions")
	Expect.deepEqual(profile.crafting.recipes, {}, "crafting.recipes")
	Expect.equal(profile.crafting.calm, false, "crafting.calm (false ist ein echter Standardwert)")
	Expect.deepEqual(profile.skills, emptySkills(), "Skill-Stand v7")
end

local function profileV5(): { [string]: any }
	return {
		v = 5,
		gold = 10,
		stacks = { ["mid.bar.1"] = 3 },
		items = {},
		uniques = {},
		equipment = {},
		inventory = { nextId = 1 },
		xpDebt = 0,
		skills = emptySkillsV6(),
		classes = emptyClasses(),
	}
end

tests["v5 -> v6: bekommt crafting mit leeren Berufen und Rezepten, Rest bleibt, Eingabe unverändert"] = function()
	local input = profileV5()
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.v, 7, "Version")
	Expect.deepEqual(
		migrated.crafting,
		{ professions = {}, recipes = {}, calm = false },
		"crafting"
	)
	Expect.equal(migrated.gold, 10, "Gold bleibt")
	Expect.equal(migrated.stacks["mid.bar.1"], 3, "Stapel bleibt")
	Expect.equal(input.v, 5, "Eingabe unverändert")
	Expect.isNil(input.crafting, "Eingabe ohne crafting")
end

tests["v5 -> v6: vorhandene Berufe, Rezepte und Ruhiger Modus werden nicht überschrieben"] = function()
	local input = profileV5()
	input.crafting = {
		professions = { schmied = { level = 7, xp = 12, main = true } },
		recipes = { ["heavy.chest.t2.1"] = true },
		calm = true,
	}
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.crafting.professions.schmied.level, 7, "Berufsstufe")
	Expect.equal(migrated.crafting.recipes["heavy.chest.t2.1"], true, "Rezept")
	Expect.equal(migrated.crafting.calm, true, "Ruhiger Modus bleibt an")
end

tests["v5 -> v6: fehlende Teile von crafting werden ergänzt, beschädigtes crafting bleibt unberührt"] = function()
	local partial = profileV5()
	partial.crafting = { calm = true }
	local migrated = ProfileMigrations.migrate(partial)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.crafting.professions, {}, "professions ergänzt")
	Expect.deepEqual(migrated.crafting.recipes, {}, "recipes ergänzt")
	Expect.equal(migrated.crafting.calm, true, "calm bleibt")

	local broken = profileV5()
	broken.crafting = "kaputt"
	local result = ProfileMigrations.migrate(broken)
	assert(result, "Profil fehlt")
	Expect.equal(result.crafting, "kaputt", "unverändert")
	Expect.equal(result.v, 7, "Version")
end

-- Testtabelle für v6 -> v7: zwei Skills je Tier-Beispiel, Kosten 1/4/9/14, Rang-XP-Schwellen wie in den Daten.
local SKILL_TABLES: ProfileMigrations.SkillTables = {
	tierOf = { wuchtschlag = 1, wirbelhieb = 2, kampfschrei = 3, erdspalter = 4, funkenlanze = 1 },
	unlockCostByTier = { 1, 4, 9, 14 },
	xpToRank = { 0, 12, 40, 110, 300, 750, 1800, 4200, 9500, 21000 },
}

local function profileV6(skills: { [string]: any }): { [string]: any }
	local profile = profileV5()
	profile.v = 6
	profile.crafting = { professions = {}, recipes = {}, calm = false }
	profile.skills = skills
	return profile
end

local function migrateV6(profile: { [string]: any }): { [string]: any }
	local migrated, err = ProfileMigrations.migrate(profile, { skills = SKILL_TABLES })
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	return migrated
end

tests["v6 -> v7: leeres Profil bekommt rankXp, known und memoryBonus"] = function()
	local migrated = migrateV6(profileV6(emptySkillsV6()))
	Expect.equal(migrated.v, 7, "Version")
	Expect.deepEqual(migrated.skills, emptySkills(), "Skill-Stand")
end

tests["v6 -> v7: Skill auf Rang 3 wird gelernt, rankXp = 40, memoryBonus 0"] = function()
	local input = emptySkillsV6()
	input.ranks = { wuchtschlag = 3 }
	local migrated = migrateV6(profileV6(input))
	Expect.deepEqual(migrated.skills.known, { wuchtschlag = true }, "gelernt")
	Expect.deepEqual(migrated.skills.rankXp, { wuchtschlag = 40 }, "Rang-XP des Rangs")
	Expect.deepEqual(migrated.skills.ranks, { wuchtschlag = 3 }, "Rang bleibt")
	-- alt: 1 + 1 + 1 = 3 Punkte, neu: 1 Gedächtnispunkt: nichts nachzuzahlen
	Expect.equal(migrated.skills.memoryBonus, 0, "kein Zusatz")
end

tests["v6 -> v7: Tier-4-Skill auf Rang 1 neben 20 Punkten: kein Verlust, memoryBonus nach Formel"] = function()
	local input = emptySkillsV6()
	-- alt: erdspalter Rang 1 (1) + wuchtschlag Rang 5 (7) + wirbelhieb Rang 5 (7) + kampfschrei Rang 5 (7) = 22
	input.ranks = { erdspalter = 1, wuchtschlag = 5, wirbelhieb = 5, kampfschrei = 5 }
	local migrated = migrateV6(profileV6(input))
	-- neu: 14 + 1 + 4 + 9 = 28; Zusatz = 28 - 22 = 6
	Expect.equal(migrated.skills.memoryBonus, 6, "memoryBonus")
	for skillId in input.ranks do
		Expect.equal(migrated.skills.known[skillId], true, skillId .. " gelernt")
	end
	Expect.equal(migrated.skills.rankXp.wuchtschlag, 300, "Rang 5 = 300 Rang-XP")
	Expect.equal(migrated.skills.rankXp.erdspalter, 0, "Rang 1 = 0 Rang-XP")
	-- Wer F = total - alt frei hatte, hat danach total + Zusatz - neu = F + 0 frei.
	local total = 30
	Expect.equal(total + migrated.skills.memoryBonus - 28, total - 22, "freie Punkte bleiben")
end

tests["v6 -> v7: unbekannte Skill-Id bleibt unverändert und kostet nichts"] = function()
	local input = emptySkillsV6()
	input.ranks = { gibtEsNicht = 2, wuchtschlag = 1 }
	local migrated = migrateV6(profileV6(input))
	Expect.equal(migrated.skills.ranks.gibtEsNicht, 2, "unbekannte Id bleibt")
	Expect.isNil(migrated.skills.known.gibtEsNicht, "nicht gelernt")
	Expect.isNil(migrated.skills.rankXp.gibtEsNicht, "ohne Rang-XP")
	Expect.equal(migrated.skills.memoryBonus, 0, "ohne Einfluss")
end

tests["v6 -> v7: ein Profil in v7 wird nicht erneut migriert"] = function()
	local input = emptySkills()
	input.ranks = { wuchtschlag = 3 }
	input.rankXp = { wuchtschlag = 40 }
	input.known = { wuchtschlag = true }
	input.memoryBonus = 5
	local profile = profileV6(input)
	profile.v = 7
	local migrated = migrateV6(profile)
	Expect.deepEqual(migrated.skills, input, "unverändert")
end

tests["v6 -> v7: Eingabe bleibt unverändert"] = function()
	local input = emptySkillsV6()
	input.ranks = { wuchtschlag = 3 }
	local profile = profileV6(input)
	migrateV6(profile)
	Expect.equal(profile.v, 6, "Version der Eingabe")
	Expect.isNil(profile.skills.known, "kein known in der Eingabe")
	Expect.isNil(profile.skills.rankXp, "kein rankXp in der Eingabe")
	Expect.isNil(profile.skills.memoryBonus, "kein memoryBonus in der Eingabe")
end

tests["v6 -> v7: Slots bleiben"] = function()
	local input = emptySkillsV6()
	input.ranks = { wuchtschlag = 2, funkenlanze = 1 }
	input.slots = { ["1"] = "wuchtschlag", ["4"] = "schildschlag" }
	local migrated = migrateV6(profileV6(input))
	Expect.deepEqual(
		migrated.skills.slots,
		{ ["1"] = "wuchtschlag", ["4"] = "schildschlag" },
		"Slots"
	)
end

tests["v6 -> v7: Klassen-Skill ohne Eintrag bleibt ohne Eintrag (gilt als Rang 1)"] = function()
	local input = emptySkillsV6()
	input.ranks = { wuchtschlag = 1 }
	local migrated = migrateV6(profileV6(input))
	Expect.isNil(migrated.skills.ranks.schildschlag, "kein Rang")
	Expect.isNil(migrated.skills.rankXp.schildschlag, "keine Rang-XP")
	Expect.isNil(migrated.skills.known.schildschlag, "kein known (Klassen-Skills tragen keins)")
end

tests["v6 -> v7: mit den echten Daten (ohne Testtabelle) lädt die Migration aus data/balance"] = function()
	local input = emptySkillsV6()
	input.ranks = { wuchtschlag = 5, wirbelhieb = 5 }
	local migrated, err = ProfileMigrations.migrate(profileV6(input))
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	Expect.equal(migrated.skills.known.wirbelhieb, true, "gelernt")
	Expect.equal(migrated.skills.rankXp.wirbelhieb, 300, "Rang 5 = 300")
	-- alt 7 + 7 = 14, neu 1 + 4 = 5: kein Zusatz nötig
	Expect.equal(migrated.skills.memoryBonus, 0, "kein Zusatz")
end

tests["Version größer als CURRENT_VERSION wird abgelehnt"] = function()
	local input = profileV1()
	input.v = ProfileMigrations.CURRENT_VERSION + 1
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(migrated, "Profil")
	assert(err, "Fehler fehlt")
	Expect.equal(err.code, "tooNew", "Fehlercode")
	Expect.equal(input.v, ProfileMigrations.CURRENT_VERSION + 1, "Eingabe unverändert")
end

tests["fehlende oder ungültige Version wird abgelehnt"] = function()
	local badProfiles: { any } =
		{ {}, { v = 0 }, { v = 1.5 }, { v = "1" }, { v = 0 / 0 }, { v = math.huge } }
	for _, bad in badProfiles do
		local migrated, err = ProfileMigrations.migrate(bad)
		Expect.isNil(migrated, "Profil mit v = " .. tostring(bad.v))
		Expect.equal(err and err.code, "invalid", "Fehlercode bei v = " .. tostring(bad.v))
	end
	local _, notTable = ProfileMigrations.migrate("kein Profil")
	Expect.equal(notTable and notTable.code, "invalid", "keine Tabelle")
end

tests["Eingabe wird nicht verändert"] = function()
	local input = profileV1()
	ProfileMigrations.migrate(input)
	Expect.deepEqual(input, profileV1(), "Eingabe")
end

tests["Migrationskette ist lückenlos"] = function()
	for version = 1, ProfileMigrations.CURRENT_VERSION - 1 do
		Expect.truthy(ProfileMigrations.hasMigration(version), "Migration ab v = " .. version)
	end
end

return tests

--!strict
-- Tests für ClassSkillView (T-0045): Klassen-Skills mit Freischalt-Rang, Rang, Rang-XP und Obergrenze für das
-- Klassenfenster, dazu der Weg in die Slots (SkillRules.assign mit Freischaltung aus ClassState).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassSkillView = require(ReplicatedStorage.Shared.ClassSkillView)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

local tests: { [string]: () -> () } = {}

local function skillView(overrides: { [string]: any }?): SkillRules.View
	local view: SkillRules.View = {
		level = 20,
		totalPoints = 0,
		freePoints = 0,
		memoryTotal = 0,
		memoryUsed = 0,
		memoryFree = 0,
		ranks = {},
		rankXp = {},
		known = {},
		effectiveRanks = {},
		nextRankXp = {},
		rankCaps = {},
		activeBonuses = {},
		slots = {},
		affinities = { "melee" },
		forgetCost = 0,
		resetCost = 0,
		classSkills = {},
	}
	if overrides then
		for key, value in overrides do
			(view :: any)[key] = value
		end
	end
	return view
end

local function rowOf(rows: { ClassSkillView.Row }, skillId: string): ClassSkillView.Row
	for _, row in rows do
		if row.skillId == skillId then
			return row
		end
	end
	error("Zeile fehlt: " .. skillId)
end

local function kriegerSkills(c: ClassCatalog.Config): { ClassState.SkillEntry }
	local state = ClassTestData.owning(c, { "krieger" })
	return ClassState.describe(c, state).classes[1].skills
end

tests["describe: Klassen-Skills mit Freischalt-Rang in Datenreihenfolge"] = function()
	local c = ClassTestData.catalog()
	local skills = kriegerSkills(c)
	Expect.equal(#skills, 4, "vier Skills")
	Expect.equal(skills[1].skillId, "herausfordern", "erster Skill")
	Expect.equal(skills[1].unlockRank, 1, "Rang 1")
	Expect.equal(skills[2].unlockRank, 3, "Rang 3")
	Expect.equal(skills[3].unlockRank, 6, "Rang 6")
	Expect.equal(skills[4].skillId, "bollwerkRuf", "letzter Skill")
	Expect.equal(skills[4].unlockRank, 10, "Rang 10")
end

tests["describe: Kombinationsklasse: geerbte Skills ab Eingangsrang, jeder Skill hat einen Rang"] = function()
	local c = ClassTestData.catalog()
	for id, info in c.classes do
		local state = ClassTestData.owning(c, { id })
		local entry = ClassState.describe(c, state).classes[1]
		Expect.equal(#entry.skills, #info.skills, id .. ": Zahl der Skills")
		for _, skill in entry.skills do
			Expect.truthy(skill.unlockRank >= 1, id .. "/" .. skill.skillId .. ": Rang vorhanden")
		end
	end
end

tests["build: Klassenrang 3: Skills 1 und 2 frei, Rest zeigt Freischalt-Rang"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local view = skillView({
		classSkills = { herausfordern = "main", schildwall = "main" },
		effectiveRanks = { herausfordern = 2, schildwall = 1 },
		rankCaps = { herausfordern = 10, schildwall = 10 },
		rankXp = { herausfordern = 30, schildwall = 0 },
		nextRankXp = { herausfordern = 60, schildwall = 20 },
		slots = { ["2"] = "herausfordern" },
	})
	local rows = ClassSkillView.build(config, kriegerSkills(c), 3, view)
	Expect.equal(#rows, 4, "vier Zeilen")
	local first = rowOf(rows, "herausfordern")
	Expect.equal(first.unlocked, true, "frei")
	Expect.equal(first.access, "main", "Hauptklasse")
	Expect.equal(first.rank, 2, "Rang")
	Expect.equal(first.rankXp, 30, "Rang-XP")
	Expect.equal(first.rankCap, 10, "Obergrenze")
	Expect.equal(first.nextRankXp, 60, "nächster Rang")
	Expect.equal(first.slot, 2, "Slot")
	Expect.equal(first.assignable, true, "belegbar")
	local locked = rowOf(rows, "schildschlag")
	Expect.equal(locked.unlocked, false, "gesperrt")
	Expect.equal(locked.unlockRank, 6, "ab Rang 6")
	Expect.equal(locked.classRankReached, false, "Klassenrang reicht nicht")
	Expect.equal(locked.rank, 0, "kein Rang")
	Expect.equal(locked.rankCap, 0, "keine Obergrenze")
	Expect.equal(locked.assignable, false, "nicht belegbar")
	Expect.isNil(locked.slot, "kein Slot")
	Expect.equal(rowOf(rows, "schildwall").classRankReached, true, "Rang 3 erreicht")
end

tests["build: Klasse nicht aktiv: Rang erreicht, aber nicht freigeschaltet"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local rows = ClassSkillView.build(config, kriegerSkills(c), 10, skillView())
	for _, row in rows do
		Expect.equal(row.classRankReached, true, row.skillId .. " Rang erreicht")
		Expect.equal(row.unlocked, false, row.skillId .. " nicht aktiv")
		Expect.equal(row.assignable, false, row.skillId .. " nicht belegbar")
	end
end

tests["build: Nebenklasse: Zugang sub, niedrigere Obergrenze kommt vom Server"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local view = skillView({
		classSkills = { herausfordern = "sub" },
		effectiveRanks = { herausfordern = 1 },
		rankCaps = { herausfordern = config.rankUse.classMaxRankSub },
	})
	local row = rowOf(ClassSkillView.build(config, kriegerSkills(c), 1, view), "herausfordern")
	Expect.equal(row.access, "sub", "Zugang")
	Expect.equal(row.rankCap, config.rankUse.classMaxRankSub, "Obergrenze Nebenklasse")
end

tests["build: Skill-Stand fehlt: alles gesperrt, keine Fehler"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local rows = ClassSkillView.build(config, kriegerSkills(c), 1, nil)
	Expect.equal(#rows, 4, "vier Zeilen")
	Expect.equal(rows[1].unlocked, false, "gesperrt")
	Expect.equal(rows[1].classRankReached, true, "Rang 1 erreicht")
end

tests["build: passiver Skill hat weder Rang noch Slot noch Belegbarkeit"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local passiveId: string? = nil
	local owner: string? = nil
	for id, info in c.classes do
		for _, skillId in info.skills do
			if config.classSkills[skillId].passive and passiveId == nil then
				passiveId, owner = skillId, id
			end
		end
	end
	local id = assert(passiveId, "es gibt passive Skills")
	local classId = assert(owner, "Klasse des Skills")
	local state = ClassTestData.owning(c, { classId })
	local skills = ClassState.describe(c, state).classes[1].skills
	local view = skillView({ classSkills = { [id] = "main" } })
	local row = rowOf(ClassSkillView.build(config, skills, 10, view), id)
	Expect.equal(row.passive, true, "passiv")
	Expect.equal(row.unlocked, true, "frei")
	Expect.equal(row.assignable, false, "nicht belegbar")
	Expect.equal(row.rank, 0, "kein Rang")
	Expect.isNil(row.slot, "kein Slot")
end

tests["Slot-Weg: freigeschalteter Klassen-Skill der Hauptklasse lässt sich belegen, gesperrter nicht"] = function()
	local c = ClassTestData.catalog()
	local config = ClassTestData.skillConfig()
	local state = ClassTestData.owning(c, { "krieger" }) -- Rang 1: nur herausfordern
	local unlocked = ClassState.unlockedSkills(c, state)
	local ctx = ClassTestData.skillContext(10, unlocked)
	local skillState = SkillRules.newState()
	local ok = SkillRules.assign(config, skillState, ctx, 1, "herausfordern")
	Expect.truthy(ok, "Rang 1: herausfordern belegbar")
	local blocked, code = SkillRules.assign(config, skillState, ctx, 1, "schildschlag")
	Expect.isNil(blocked, "Rang 6 fehlt")
	Expect.equal(code, "notLearned", "Code")
	-- Klasse nicht aktiv (weder Haupt- noch Nebenklasse): auch mit hohem Rang nichts frei.
	local other = ClassTestData.mastered(c, { "magier", "krieger" }, false)
	local none = ClassState.unlockedSkills(c, other)
	Expect.isNil(none.schildschlag, "inaktive Klasse")
end

tests["assign: Klassen-Skill ohne Server-Ausführung wird abgelehnt (unsupported), Slot bleibt unverändert"] = function()
	local config = ClassTestData.skillConfig()
	local unsupportedId: string? = nil
	for id, info in config.classSkills do
		if not info.supported and not info.passive then
			unsupportedId = id
			break
		end
	end
	local id = assert(unsupportedId, "es gibt nicht einsetzbare Skills")
	local ctx = ClassTestData.skillContext(10, { [id] = "main" })
	local state = SkillRules.newState()
	local result, code = SkillRules.assign(config, state, ctx, 1, id)
	Expect.isNil(result, "abgelehnt")
	Expect.equal(code, "unsupported", "Code")
	Expect.isNil(state.slots["1"], "Eingabe unverändert")
	local cleared = SkillRules.assign(config, state, ctx, 1, nil)
	Expect.truthy(cleared, "Slot leeren bleibt möglich")
end

return tests

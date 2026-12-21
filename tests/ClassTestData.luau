--!strict
-- ClassTestData: Balancing-Daten und Hilfen für die Klassen-Tests (T-0028). Kein Test (Name ohne .spec).
-- Liefert tiefe Kopien von classes.json und classSkills.json, damit Tests Werte verändern dürfen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

local ClassTestData = {}

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

-- Frische Kopien der Rohdaten.
function ClassTestData.raw(): { classes: any, classSkills: any }
	return { classes = balance("classes"), classSkills = balance("classSkills") }
end

-- Geprüfter Katalog aus den echten Daten (Fehler beim Laden = Testfehler).
function ClassTestData.catalog(): ClassCatalog.Config
	local raw = ClassTestData.raw()
	local loaded, err = ClassCatalog.load(raw.classes, raw.classSkills)
	return assert(loaded, err)
end

-- Rohdaten für SkillRules.load: skills, cast, classes, classSkills (frische Kopien).
function ClassTestData.skillRaw(): {
	skills: any,
	cast: any,
	classes: any,
	classSkills: any,
	bonuses: any,
}
	return {
		skills = balance("skills"),
		cast = balance("skillCast"),
		classes = balance("classes"),
		classSkills = balance("classSkills"),
		bonuses = balance("skillBonuses"),
	}
end

-- Skill-Konfiguration mit Zweig- und Klassen-Skills aus den echten Daten.
function ClassTestData.skillConfig(): SkillRules.Config
	local raw = ClassTestData.skillRaw()
	local config, err =
		SkillRules.load(raw.skills, raw.cast, raw.classes, raw.classSkills, raw.bonuses)
	return assert(config, err)
end

-- Kontext einer Figur auf Stufe level mit freigeschalteten Klassen-Skills ([skillId] = "main" | "sub").
function ClassTestData.skillContext(
	level: number,
	unlocked: { [string]: string }?
): SkillRules.Context
	return { level = level, affinities = { "melee" }, extraPoints = nil, classSkills = unlocked }
end

-- Sammlung, in der jede Klasse in `ids` Meisterschaft hat; die erste ist die Hauptklasse (die zweite, falls
-- withSub, die Nebenklasse). Alle Rezepte sind bekannt.
function ClassTestData.mastered(
	catalog: ClassCatalog.Config,
	ids: { string },
	withSub: boolean?
): ClassState.State
	local state = ClassState.newState()
	for index, id in ids do
		state.owned[id] = { kp = ClassCatalog.masteryKp(catalog, id) }
		if index == 1 then
			state.main = id
		elseif index == 2 and withSub then
			state.sub = id
		end
	end
	for recipeId in catalog.recipes do
		state.recipes[recipeId] = true
	end
	return state
end

-- Sammlung mit genau diesen Klassen voll gelernt und kp = 0, Hauptklasse = die erste.
function ClassTestData.owning(catalog: ClassCatalog.Config, ids: { string }): ClassState.State
	local state = ClassState.newState()
	for index, id in ids do
		assert(catalog.classes[id], "unbekannte Klasse " .. id)
		state.owned[id] = { kp = 0 }
		if index == 1 then
			state.main = id
		end
	end
	return state
end

return ClassTestData

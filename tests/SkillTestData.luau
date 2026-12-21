--!strict
-- SkillTestData: Balancing-Daten für die Skill-Tests (T-0019). Kein Test (Name ohne .spec).
-- Liefert tiefe Kopien von skills.json, skillCast.json und classes.json, damit Tests Werte verändern dürfen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

local SkillTestData = {}

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

-- Frische Kopien der Rohdaten.
function SkillTestData.raw(): { skills: any, cast: any, classes: any, bonuses: any }
	return {
		skills = balance("skills"),
		cast = balance("skillCast"),
		classes = balance("classes"),
		bonuses = balance("skillBonuses"),
	}
end

-- Geprüfte Konfiguration aus den echten Daten (Fehler beim Laden = Testfehler).
function SkillTestData.config(): SkillRules.Config
	local raw = SkillTestData.raw()
	local config, err = SkillRules.load(raw.skills, raw.cast, raw.classes, nil, raw.bonuses)
	return assert(config, err)
end

-- Kontext einer Figur auf Stufe level mit Affinität in den angegebenen Zweigen.
function SkillTestData.context(level: number, affinities: { string }): SkillRules.Context
	return { level = level, affinities = affinities, extraPoints = nil }
end

-- Lernt einen Zweig so weit wie möglich (Tiers aufsteigend, Skills in Reihenfolge der Ids).
function SkillTestData.fillBranch(
	config: SkillRules.Config,
	state: SkillRules.State,
	ctx: SkillRules.Context,
	branchId: string
): SkillRules.State
	local current = state
	for tier = 1, #config.tiers do
		for _, skillId in config.branches[branchId].skillIds do
			if config.skills[skillId].tier == tier then
				while true do
					local updated = SkillRules.learn(config, current, ctx, skillId)
					if updated == nil then
						break
					end
					current = updated
				end
			end
		end
	end
	return current
end

return SkillTestData

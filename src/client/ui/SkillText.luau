--!strict
-- SkillText: Texte der Skill-Oberfläche, die aus Daten zusammengesetzt werden (T-0041, UI-Teil): Skillname mit
-- Ersatz, Text eines Rang-Bonus. Alle Texte über UiText (data/localization/skills.json); die Zahlenaufbereitung
-- steht rein in SkillView.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillRules = require(ReplicatedStorage.Shared.SkillRules)
local SkillView = require(script.Parent.SkillView)
local UiText = require(script.Parent.UiText)

local SkillText = {}

function SkillText.skillName(skillId: string): string
	local key = "skill." .. skillId .. ".name"
	return SkillView.displayName(UiText.get(key), key, skillId)
end

-- Text der Wirkung eines Bonus ("Krit-Chance +5 %").
function SkillText.effect(row: SkillView.BonusRow): string
	return UiText.get(
		"skill.bonus." .. row.effectId,
		SkillView.bonusParams(row.effectId, row.params)
	)
end

-- Text des Bonus auf Platz `bonusIndex` (1..3) eines Skills; leer, wenn es ihn nicht gibt.
function SkillText.bonusLine(cfg: SkillRules.Config, skillId: string, bonusIndex: number): string
	local rank = cfg.bonuses and cfg.bonuses.bonusRanks[bonusIndex] or 0
	for _, row in SkillView.bonusRows(cfg.bonuses, skillId, rank, rank) do
		if row.index == bonusIndex then
			return SkillText.effect(row)
		end
	end
	return ""
end

return SkillText

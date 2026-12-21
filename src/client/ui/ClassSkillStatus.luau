--!strict
-- ClassSkillStatus: reine Anzeigeentscheidung für die Klassen-Skills im Klassenfenster (T-0045).
-- Keine Texte und keine Roblox-Dienste (Texte kommen über UiText); Tests: tests/ClassSkillStatus.spec.luau.

export type RowLike = {
	unlockRank: number,
	classRankReached: boolean,
	unlocked: boolean,
	passive: boolean,
	supported: boolean,
	assignable: boolean,
	slot: number?,
}

local ClassSkillStatus = {}

-- "locked"   Klassenrang reicht noch nicht      -> "ab Rang n"
-- "inactive" Rang reicht, Klasse nicht aktiv    -> "Klasse nicht aktiv"
-- "passive"  frei, ohne Rang und Slot
-- "ranked"   frei, mit Rang und Rang-XP
function ClassSkillStatus.kind(row: RowLike): string
	if not row.unlocked then
		return if row.classRankReached then "inactive" else "locked"
	elseif row.passive then
		return "passive"
	end
	return "ranked"
end

-- Antwortcodes von SkillClient.assign -> Textschlüssel (Ersatz: skill.answer.unknown).
local ANSWER_CODES: { [string]: boolean } = {
	invalidSlot = true,
	unknownSkill = true,
	passive = true,
	notLearned = true,
	subLimit = true,
	unsupported = true,
	noCharacter = true,
	notLoaded = true,
	noAnswer = true,
}

function ClassSkillStatus.answerKey(code: string): string
	if ANSWER_CODES[code] then
		return "skill.answer." .. code
	end
	return "skill.answer.unknown"
end

return ClassSkillStatus

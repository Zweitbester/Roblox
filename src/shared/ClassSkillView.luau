--!strict
-- ClassSkillView: Ansichtsdaten der Klassen-Skills einer Klasse für das Klassenfenster (T-0045).
-- Verbindet die statischen Angaben der Klasse (Freischalt-Rang je Skill, ClassState.EntryView.skills) mit dem
-- Skill-Stand des Spielers (SkillRules.View: Rang, Rang-XP, Obergrenze, Slots). Rein, keine Roblox-Dienste;
-- Tests: tests/ClassSkillView.spec.luau.
--
-- Zustand je Skill (Vertrag für die UI):
--   passive          kein Slot, kein Rang (Wirkung immer an, sobald freigeschaltet)
--   unlocked         Klassenrang reicht UND die Klasse ist Haupt- oder Nebenklasse (Server: SkillView.classSkills)
--   classRankReached Klassenrang der Klasse >= unlockRank (false => Anzeige "ab Rang n")
--   assignable       unlocked, nicht passiv, im Server einsetzbar: kann per AssignSkillSlot in einen Slot

local SkillRules = require(script.Parent.SkillRules)

export type Row = {
	skillId: string,
	unlockRank: number, -- Klassenrang, ab dem der Skill frei ist
	passive: boolean,
	supported: boolean, -- Server kann den Einsatz ausführen
	classRankReached: boolean,
	unlocked: boolean,
	access: string?, -- "main" | "sub" | nil (nicht freigeschaltet)
	assignable: boolean,
	slot: number?, -- Slot, in dem der Skill liegt (nil = in keinem)
	rank: number, -- wirksamer Rang (0 = gesperrt oder passiv)
	rankXp: number, -- kumulierte Rang-XP (0 ohne Fortschritt)
	rankCap: number, -- Obergrenze nach Zugang (0 = gesperrt oder passiv)
	nextRankXp: number?, -- Rang-XP des nächsten Rangs; nil bei Obergrenze, gesperrt oder passiv
}

local ClassSkillView = {}

local function slotOf(view: SkillRules.View?, skillId: string): number?
	if view == nil then
		return nil
	end
	for key, id in view.slots do
		if id == skillId then
			return tonumber(key)
		end
	end
	return nil
end

-- skills: Klassen-Skills der Klasse (Datenreihenfolge, mit unlockRank); classRank: Rang der Klasse in der
-- Sammlung (0 = nicht gelernt oder in Aneignung); view: Skill-Stand (nil = noch nicht geladen).
function ClassSkillView.build(
	config: SkillRules.Config,
	skills: { { skillId: string, unlockRank: number } },
	classRank: number,
	view: SkillRules.View?
): { Row }
	local rows: { Row } = {}
	for _, entry in skills do
		local id = entry.skillId
		local info = config.classSkills[id]
		local passive = info ~= nil and info.passive
		local supported = info ~= nil and info.supported
		local access: string? = if view then view.classSkills[id] else nil
		local unlocked = access ~= nil
		local rank = 0
		local cap = 0
		local nextXp: number? = nil
		local xp = 0
		if view and not passive then
			rank = if unlocked then view.effectiveRanks[id] or 0 else 0
			cap = if unlocked then view.rankCaps[id] or 0 else 0
			nextXp = if unlocked then view.nextRankXp[id] else nil
			xp = view.rankXp[id] or 0
		end
		table.insert(rows, {
			skillId = id,
			unlockRank = entry.unlockRank,
			passive = passive,
			supported = supported,
			classRankReached = classRank >= entry.unlockRank,
			unlocked = unlocked,
			access = access,
			assignable = unlocked and not passive and supported,
			slot = if passive then nil else slotOf(view, id),
			rank = rank,
			rankXp = xp,
			rankCap = cap,
			nextRankXp = nextXp,
		})
	end
	return rows
end

return ClassSkillView

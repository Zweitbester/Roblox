--!strict
-- SkillView: reine Anzeigelogik der Skill-Oberfläche (T-0041, UI-Teil): welche Ressourcenbalken sichtbar sind,
-- Rang-XP-Fortschritt, Bonus-Zeilen (erreicht, offen, gedeckelt, bald verfügbar) und die Zahlen für die
-- Bonus-Texte (data/localization/skills.json, Schlüssel skill.bonus.<Wirkung>). Keine Roblox-Dienste und keine
-- fertigen Texte (die kommen über UiText), damit alles in Studio-Tests prüfbar ist (tests/SkillView.spec.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)

export type BonusRow = {
	index: number, -- Platz 1..3
	effectId: string,
	requiredRank: number,
	state: string, -- "reached" (erreicht) | "open" (erreichbar) | "capped" (über der Rangobergrenze)
	implemented: boolean, -- false = "bald verfügbar"
	params: { [string]: number },
}

export type Progress = { fraction: number, xp: number, nextXp: number? }

local SkillView = {}

SkillView.RESOURCES = { "rage", "energy", "mana" }

local PERCENT = 100
local DECIMALS = 10

-- Zahl als Text: höchstens eine Nachkommastelle, ohne ".0".
function SkillView.numberText(value: number): string
	local rounded = math.floor(value * DECIMALS + 0.5) / DECIMALS
	if rounded % 1 == 0 then
		return string.format("%d", rounded)
	end
	return string.format("%.1f", rounded)
end

-- Ersatzname aus der Skill-Id ("bollwerkRuf" -> "Bollwerk Ruf"), solange der Text in der Lokalisierung fehlt.
function SkillView.fallbackName(skillId: string): string
	local spaced = string.gsub(skillId, "(%l)(%u)", "%1 %2")
	return string.upper(string.sub(spaced, 1, 1)) .. string.sub(spaced, 2)
end

-- Anzeigename: der übersetzte Text, bei fehlendem Eintrag (UiText liefert den Schlüssel) der Ersatzname.
function SkillView.displayName(text: string, key: string, skillId: string): string
	if text == key then
		return SkillView.fallbackName(skillId)
	end
	return text
end

-- Welche Balken zeigt die Leiste? `used` = Ressourcen der belegten Slots. Ohne belegte Slots erscheinen alle
-- Balken mit Höchstwert größer 0, sonst nur die benutzten (mit Höchstwert größer 0). Reihenfolge fest.
function SkillView.visibleResources(
	used: { [string]: boolean },
	maxima: { [string]: number }
): { string }
	local anyUsed = next(used) ~= nil
	local result: { string } = {}
	for _, resource in SkillView.RESOURCES do
		local maximum = maxima[resource] or 0
		if maximum > 0 and (used[resource] == true or not anyUsed) then
			table.insert(result, resource)
		end
	end
	return result
end

-- Ressourcen, die ein belegter Slot gerade nicht bezahlen kann: [resource] = true.
function SkillView.lacking(
	slotStates: { { resource: string?, state: string } }
): { [string]: boolean }
	local result: { [string]: boolean } = {}
	for _, slot in slotStates do
		if slot.resource and slot.state == "noResource" then
			result[slot.resource] = true
		end
	end
	return result
end

-- Fortschritt zum nächsten Rang: Anteil zwischen der Schwelle des aktuellen und des nächsten Rangs.
-- xpToRank: Index r = kumulierte Rang-XP für Rang r. Ohne nextXp (Obergrenze): Anteil 1.
function SkillView.progress(
	xpToRank: { number },
	rank: number,
	xp: number,
	nextXp: number?
): Progress
	if nextXp == nil then
		return { fraction = 1, xp = math.floor(xp), nextXp = nil }
	end
	local start = xpToRank[rank] or 0
	local span = nextXp - start
	local fraction = if span > 0 then math.clamp((xp - start) / span, 0, 1) else 0
	return { fraction = fraction, xp = math.floor(xp), nextXp = math.ceil(nextXp) }
end

-- Rang für die Anzeige: gespeicherter Rang (bleibt nach dem Vergessen), gelernt ohne Eintrag = 1, sonst 0.
function SkillView.displayRank(
	ranks: { [string]: number },
	known: { [string]: boolean },
	skillId: string
): number
	local stored = ranks[skillId]
	if stored and stored >= 1 then
		return stored
	end
	return if known[skillId] then 1 else 0
end

-- Zeilen für die drei Boni eines Skills (Platz 1..3) bei Rang `rank` und Obergrenze `cap`.
function SkillView.bonusRows(
	data: SkillBonus.Data?,
	skillId: string,
	rank: number,
	cap: number
): { BonusRow }
	local rows: { BonusRow } = {}
	if data == nil then
		return rows
	end
	local ids = data.skills[skillId]
	if ids == nil then
		return rows
	end
	for index, effectId in ids do
		local required = data.bonusRanks[index]
		local effect = data.effects[effectId]
		if required ~= nil and effect ~= nil then
			local params: { [string]: number } = {}
			local raw = effect.values[tostring(required)]
			if raw then
				for key, value in raw do
					if type(value) == "number" then
						params[key] = value
					end
				end
			end
			local state = "open"
			if rank >= required then
				state = "reached"
			elseif required > cap then
				state = "capped"
			end
			table.insert(rows, {
				index = index,
				effectId = effectId,
				requiredRank = required,
				state = state,
				implemented = SkillBonus.IMPLEMENTED[effectId] == true,
				params = params,
			})
		end
	end
	return rows
end

local function percentOf(value: number?): string
	return SkillView.numberText((value or 0) * PERCENT)
end

-- Platzhalter für den Text skill.bonus.<Wirkung>: Anteile werden zu Prozent, die übrigen Zahlen bleiben.
function SkillView.bonusParams(effectId: string, params: { [string]: number }): { [string]: string }
	local result: { [string]: string } = {}
	for key, value in params do
		result[key] = SkillView.numberText(value)
	end
	if effectId == "slowOnHit" then
		result.percent = percentOf(params.slow)
	elseif effectId == "armorBreak" or effectId == "selfShield" then
		result.percent = percentOf(params.fraction)
	elseif effectId == "bonusVsLowHp" then
		result.percent = percentOf(params.bonus)
		result.hpPercent = percentOf(params.hpBelow)
	elseif effectId == "echo" then
		result.percent = percentOf(params.factor)
	elseif params.value ~= nil then
		result.percent = percentOf(params.value)
	end
	return result
end

-- Schlüssel der Statuszeile eines Bonus. "Bald verfügbar" (nicht umgesetzte Wirkung) kommt zusätzlich
-- über row.implemented.
function SkillView.bonusStatusKey(row: BonusRow): string
	if row.state == "reached" then
		return "skill.bonus.reached"
	elseif row.state == "capped" then
		return "skill.bonus.needsAffinity"
	end
	return "skill.bonus.locked"
end

return SkillView

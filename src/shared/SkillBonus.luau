--!strict
-- SkillBonus: Rang-Boni der Skills (T-0041, D-0027, data/balance/skillBonuses.json, erzeugt von
-- tools/balance/gen_skill_bonuses.py). Rein: lädt die Datei, liefert je Skill und Rang die freigeschalteten Boni.
-- Der i-te Eintrag von skills[id] gilt ab dem wirksamen Rang bonusRanks[i]; seine Zahlen stehen in
-- effects[effectId].values[tostring(bonusRanks[i])]. Wie die Wirkung ausgeführt wird, steht in SkillCast
-- (Plan, Kosten, Abklingzeit) und im SkillService (Kampfwirkungen). Tests: tests/SkillBonus.spec.luau.

export type Bonus = {
	index: number, -- 1..3 (Platz im Skill)
	effectId: string,
	params: { [string]: any }, -- Zahlen der Wirkung (value, studs, seconds, ...) bzw. Listen (removes)
	implemented: boolean, -- Server wertet die Wirkung aus (sonst ignoriert, nicht als aktiv anzeigen)
}

export type Data = {
	bonusRanks: { number },
	skills: { [string]: { string } },
	effects: { [string]: { values: { [string]: { [string]: any } } } },
	branchKinds: { [string]: string },
}

local SkillBonus = {}

-- Wirkungen, die der Server heute auswertet. Alle anderen (echo, stunOnHit, cooldownResetChance, lifeSteal,
-- bonusVsLowHp, alliesShare, selfCleanse) sind Platzhalter: sie stehen in der Datei, bleiben aber ohne Wirkung.
SkillBonus.IMPLEMENTED = {
	costFactor = true,
	cooldownFactor = true,
	distanceAdd = true,
	radiusAdd = true,
	durationFactor = true,
	extraTargets = true,
	slowOnHit = true,
	armorBreak = true,
	critAdd = true,
	dotAdd = true,
	resourceRefund = true,
	selfShield = true,
	moveSpeedOnUse = true,
	damageReductionOnUse = true,
	knockbackAdd = true,
	chargeFactor = true,
	rageOnHit = true,
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Prüft skillBonuses.json gegen die Bonus-Ränge aus skills.json. Fehler: (nil, Meldung).
function SkillBonus.load(raw: any, bonusRanks: { number }): (Data?, string?)
	if type(raw) ~= "table" then
		return nil, "skillBonuses.json: keine Tabelle"
	end
	if type(raw.bonusRanks) ~= "table" or #raw.bonusRanks ~= #bonusRanks then
		return nil, "skillBonuses.json: bonusRanks fehlt"
	end
	for index, rank in bonusRanks do
		if raw.bonusRanks[index] ~= rank then
			return nil, "skillBonuses.json: bonusRanks weicht von skills.json ab"
		end
	end
	if type(raw.effects) ~= "table" or type(raw.skills) ~= "table" then
		return nil, "skillBonuses.json: effects oder skills fehlt"
	end
	local effects: { [string]: { values: { [string]: { [string]: any } } } } = {}
	for effectId, effect in raw.effects do
		if
			type(effectId) ~= "string"
			or type(effect) ~= "table"
			or type(effect.values) ~= "table"
		then
			return nil, "skillBonuses.json: Wirkung ohne values"
		end
		local values: { [string]: { [string]: any } } = {}
		for rank, params in effect.values do
			if type(rank) ~= "string" or type(params) ~= "table" then
				return nil, string.format("skillBonuses.json: %s hat ungültige Zahlen", effectId)
			end
			local copy: { [string]: any } = {}
			for key, value in params do
				if type(key) ~= "string" then
					return nil,
						string.format(
							"skillBonuses.json: %s hat einen ungültigen Schlüssel",
							effectId
						)
				end
				if type(value) == "table" then
					copy[key] = table.clone(value)
				elseif isFiniteNumber(value) then
					copy[key] = value
				else
					return nil,
						string.format("skillBonuses.json: %s.%s ist keine Zahl", effectId, key)
				end
			end
			values[rank] = copy
		end
		effects[effectId] = { values = values }
	end
	local skills: { [string]: { string } } = {}
	for skillId, list in raw.skills do
		if type(skillId) ~= "string" or type(list) ~= "table" or #list ~= #bonusRanks then
			return nil, "skillBonuses.json: skills enthält einen ungültigen Eintrag"
		end
		local ids: { string } = {}
		for index, effectId in list do
			local effect = if type(effectId) == "string" then effects[effectId] else nil
			if effect == nil or effect.values[tostring(bonusRanks[index])] == nil then
				return nil,
					string.format(
						"skillBonuses.json: %s verweist auf eine unbekannte Wirkung oder fehlende Zahlen",
						skillId
					)
			end
			table.insert(ids, effectId)
		end
		skills[skillId] = ids
	end
	local kinds: { [string]: string } = {}
	if type(raw.branchKinds) == "table" then
		for skillId, kind in raw.branchKinds do
			if type(skillId) == "string" and type(kind) == "string" then
				kinds[skillId] = kind
			end
		end
	end
	return {
		bonusRanks = table.clone(bonusRanks),
		skills = skills,
		effects = effects,
		branchKinds = kinds,
	},
		nil
end

-- Freigeschaltete Boni eines Skills bei wirksamem Rang `rank` (aufsteigend nach Platz). Unbekannter Skill: leer.
function SkillBonus.unlocked(data: Data?, skillId: string, rank: number): { Bonus }
	local list: { Bonus } = {}
	if data == nil then
		return list
	end
	local ids = data.skills[skillId]
	if ids == nil then
		return list
	end
	for index, effectId in ids do
		local needed = data.bonusRanks[index]
		if needed ~= nil and rank >= needed then
			local effect = data.effects[effectId]
			local params = effect.values[tostring(needed)]
			table.insert(list, {
				index = index,
				effectId = effectId,
				params = table.clone(params),
				implemented = SkillBonus.IMPLEMENTED[effectId] == true,
			})
		end
	end
	return list
end

-- Anzahl freigeschalteter Boni (nach Rang, einschließlich noch nicht umgesetzter Wirkungen).
function SkillBonus.countUnlocked(data: Data?, skillId: string, rank: number): number
	return #SkillBonus.unlocked(data, skillId, rank)
end

-- Platz (1..n) des Bonus, den genau dieser Rang freischaltet; nil, wenn der Rang kein Bonus-Rang ist.
function SkillBonus.indexAtRank(data: Data?, rank: number): number?
	if data == nil then
		return nil
	end
	return table.find(data.bonusRanks, rank)
end

-- Zahl eines Bonus als number (0, wenn nicht vorhanden).
function SkillBonus.number(bonus: Bonus, key: string): number
	local value = bonus.params[key]
	return if type(value) == "number" then value else 0
end

-- Alle umgesetzten Boni einer Wirkung (höchstens einer je Skill) oder nil.
function SkillBonus.find(bonuses: { Bonus }, effectId: string): Bonus?
	for _, bonus in bonuses do
		if bonus.effectId == effectId and bonus.implemented then
			return bonus
		end
	end
	return nil
end

return SkillBonus

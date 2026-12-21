--!strict
-- SkillProgress: Rang durch Nutzung (T-0041, D-0026/D-0027, design/systems/skills.md „Ränge und Kurve“).
-- Rein: keine Roblox-Dienste, keine Zeit. Alle Zahlen kommen aus data/balance/skills.json (rankUse, memory);
-- diese Datei lädt und prüft sie und rechnet Rang-XP, Zahlenrang, Gewicht je Einsatz und Gegnerfaktor.
-- Die Zuordnung zum Spielerstand (Profil, Obergrenzen je Zugang) steht in SkillRules, der gültige Einsatz und das
-- Gegner-Budget im SkillService. Tests: tests/SkillProgress.spec.luau.

export type CooldownWeight = {
	referenceSeconds: number,
	offsetSeconds: number,
	min: number,
	max: number,
}

export type EnemyRule = {
	fullFromLevelDelta: number,
	zeroAtLevelDelta: number,
	eliteFactor: number,
	bossFactor: number,
}

export type RankUse = {
	maxRank: number,
	maxRankWithoutAffinity: number,
	xpToRank: { number }, -- Index r = Rang-XP, ab der Rang r erreicht ist (kumuliert)
	numericFullUntilRank: number,
	numericStep: number,
	minCooldownFraction: number,
	bonusRanks: { number },
	classScalePerNumericRank: number,
	classPrimaryFields: { string },
	classMaxRankMain: number,
	classMaxRankSub: number,
	classMaxRankForeign: number,
	cooldownWeight: CooldownWeight,
	enemy: EnemyRule,
	enemyBudgetXp: { normal: number, elite: number, boss: number },
	minSecondsBetweenAwards: number,
	engagedStates: { string },
	needsThreatOnPlayer: boolean,
	supportWindowSeconds: number,
	supportMinMissingHpFraction: number,
	supportThreatRadiusStuds: number, -- Gegner in diesem Umkreis zählen für Support-Einsätze
}

export type Memory = {
	unlockCostByTier: { number },
	forgetGoldPerLevel: number,
	forgetFreeUntilLevel: number,
	keepRankOnForget: boolean,
}

local SkillProgress = {}

local XP_DECIMALS = 100 -- Rang-XP werden auf 0,01 gerundet

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function isWhole(value: any): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

local function stringList(value: any): { string }?
	if type(value) ~= "table" then
		return nil
	end
	local list: { string } = {}
	for _, item in value do
		if type(item) ~= "string" then
			return nil
		end
		table.insert(list, item)
	end
	return list
end

-- Prüft skills.json → rankUse und liefert die Zahlen. Fehler: (nil, Meldung).
function SkillProgress.loadRankUse(raw: any): (RankUse?, string?)
	if type(raw) ~= "table" then
		return nil, "skills.json: rankUse fehlt"
	end
	if not isWhole(raw.maxRank) or raw.maxRank < 1 then
		return nil, "skills.json: rankUse.maxRank fehlt"
	end
	if
		not isWhole(raw.maxRankWithoutAffinity)
		or raw.maxRankWithoutAffinity < 1
		or raw.maxRankWithoutAffinity > raw.maxRank
	then
		return nil, "skills.json: rankUse.maxRankWithoutAffinity ist ungültig"
	end
	local xp = raw.xpToRank
	if type(xp) ~= "table" or #xp ~= raw.maxRank or xp[1] ~= 0 then
		return nil, "skills.json: rankUse.xpToRank braucht einen Eintrag je Rang und beginnt bei 0"
	end
	for index = 2, #xp do
		if not isFiniteNumber(xp[index]) or xp[index] <= xp[index - 1] then
			return nil, "skills.json: rankUse.xpToRank muss aufsteigen"
		end
	end
	local numeric = raw.numericRank
	if
		type(numeric) ~= "table"
		or not isWhole(numeric.fullUntilRank)
		or numeric.fullUntilRank < 1
		or not isPositive(numeric.stepAfter)
	then
		return nil, "skills.json: rankUse.numericRank ist ungültig"
	end
	if
		not isFiniteNumber(raw.minCooldownFraction)
		or raw.minCooldownFraction <= 0
		or raw.minCooldownFraction > 1
	then
		return nil, "skills.json: rankUse.minCooldownFraction ist ungültig"
	end
	local bonusRanks = raw.bonusRanks
	if type(bonusRanks) ~= "table" or #bonusRanks == 0 then
		return nil, "skills.json: rankUse.bonusRanks fehlt"
	end
	for index, rank in bonusRanks do
		if not isWhole(rank) or rank < 1 or rank > raw.maxRank then
			return nil, "skills.json: rankUse.bonusRanks enthält einen ungültigen Rang"
		end
		if index > 1 and rank <= bonusRanks[index - 1] then
			return nil, "skills.json: rankUse.bonusRanks muss aufsteigen"
		end
	end
	local class = raw.classSkills
	local access = if type(class) == "table" then class.maxRankByAccess else nil
	local fields = if type(class) == "table" then stringList(class.primaryFields) else nil
	if
		type(class) ~= "table"
		or not isFiniteNumber(class.scalePerNumericRank)
		or class.scalePerNumericRank < 0
		or fields == nil
		or type(access) ~= "table"
		or not isWhole(access.main)
		or not isWhole(access.sub)
		or not isWhole(access.foreign)
		or access.main > raw.maxRank
		or access.sub < 1
		or access.foreign < 1
	then
		return nil, "skills.json: rankUse.classSkills ist ungültig"
	end
	local weight = raw.cooldownWeight
	if
		type(weight) ~= "table"
		or not isPositive(weight.referenceSeconds)
		or not isFiniteNumber(weight.offsetSeconds)
		or not isPositive(weight.min)
		or not isFiniteNumber(weight.max)
		or weight.max < weight.min
	then
		return nil, "skills.json: rankUse.cooldownWeight ist ungültig"
	end
	local enemy = raw.enemy
	if
		type(enemy) ~= "table"
		or not isFiniteNumber(enemy.fullFromLevelDelta)
		or not isFiniteNumber(enemy.zeroAtLevelDelta)
		or enemy.zeroAtLevelDelta >= enemy.fullFromLevelDelta
		or not isPositive(enemy.eliteFactor)
		or not isPositive(enemy.bossFactor)
	then
		return nil, "skills.json: rankUse.enemy ist ungültig"
	end
	local budget = raw.enemyBudgetXp
	if
		type(budget) ~= "table"
		or not isPositive(budget.normal)
		or not isPositive(budget.elite)
		or not isPositive(budget.boss)
	then
		return nil, "skills.json: rankUse.enemyBudgetXp ist ungültig"
	end
	local engaged = stringList(raw.engagedStates)
	if engaged == nil or #engaged == 0 then
		return nil, "skills.json: rankUse.engagedStates fehlt"
	end
	local support = raw.support
	if
		not isFiniteNumber(raw.minSecondsBetweenAwards)
		or raw.minSecondsBetweenAwards < 0
		or type(raw.needsThreatOnPlayer) ~= "boolean"
		or type(support) ~= "table"
		or not isPositive(support.windowSeconds)
		or not isFiniteNumber(support.minMissingHpFraction)
		or support.minMissingHpFraction < 0
		or not isPositive(support.threatRadiusStuds)
	then
		return nil, "skills.json: rankUse (Abstand, Bedrohung, support) ist ungültig"
	end
	return {
		maxRank = raw.maxRank,
		maxRankWithoutAffinity = raw.maxRankWithoutAffinity,
		xpToRank = table.clone(xp),
		numericFullUntilRank = numeric.fullUntilRank,
		numericStep = numeric.stepAfter,
		minCooldownFraction = raw.minCooldownFraction,
		bonusRanks = table.clone(bonusRanks),
		classScalePerNumericRank = class.scalePerNumericRank,
		classPrimaryFields = fields,
		classMaxRankMain = access.main,
		classMaxRankSub = access.sub,
		classMaxRankForeign = access.foreign,
		cooldownWeight = {
			referenceSeconds = weight.referenceSeconds,
			offsetSeconds = weight.offsetSeconds,
			min = weight.min,
			max = weight.max,
		},
		enemy = {
			fullFromLevelDelta = enemy.fullFromLevelDelta,
			zeroAtLevelDelta = enemy.zeroAtLevelDelta,
			eliteFactor = enemy.eliteFactor,
			bossFactor = enemy.bossFactor,
		},
		enemyBudgetXp = { normal = budget.normal, elite = budget.elite, boss = budget.boss },
		minSecondsBetweenAwards = raw.minSecondsBetweenAwards,
		engagedStates = engaged,
		needsThreatOnPlayer = raw.needsThreatOnPlayer,
		supportWindowSeconds = support.windowSeconds,
		supportMinMissingHpFraction = support.minMissingHpFraction,
		supportThreatRadiusStuds = support.threatRadiusStuds,
	},
		nil
end

-- Prüft skills.json → memory (Gedächtnispunkte). tierCount = Zahl der Tiers. Fehler: (nil, Meldung).
function SkillProgress.loadMemory(raw: any, tierCount: number): (Memory?, string?)
	if type(raw) ~= "table" then
		return nil, "skills.json: memory fehlt"
	end
	local costs = raw.unlockCostByTier
	if type(costs) ~= "table" or #costs ~= tierCount then
		return nil, "skills.json: memory.unlockCostByTier braucht einen Eintrag je Tier"
	end
	for index, cost in costs do
		if not isWhole(cost) or cost < 1 then
			return nil,
				string.format("skills.json: memory.unlockCostByTier[%d] ist ungültig", index)
		end
	end
	local forget = raw.forget
	if
		type(forget) ~= "table"
		or not isFiniteNumber(forget.goldPerLevel)
		or forget.goldPerLevel < 0
		or not isWhole(forget.freeUntilLevel)
		or forget.freeUntilLevel < 0
		or type(raw.keepRankOnForget) ~= "boolean"
	then
		return nil, "skills.json: memory.forget ist ungültig"
	end
	return {
		unlockCostByTier = table.clone(costs),
		forgetGoldPerLevel = forget.goldPerLevel,
		forgetFreeUntilLevel = forget.freeUntilLevel,
		keepRankOnForget = raw.keepRankOnForget,
	},
		nil
end

-- Höchster Rang r mit xp >= xpToRank[r] (mindestens 1).
function SkillProgress.rankFromXp(rankUse: RankUse, xp: number): number
	local rank = 1
	for index, needed in rankUse.xpToRank do
		if xp >= needed then
			rank = index
		else
			break
		end
	end
	return rank
end

-- Rang-XP, ab der der nächste Rang erreicht ist; nil bei maxRank (oder darüber).
function SkillProgress.nextRankXp(rankUse: RankUse, rank: number): number?
	return rankUse.xpToRank[rank + 1]
end

-- Zahlenrang n(r): r bis fullUntilRank, danach fullUntilRank + (r - fullUntilRank) × stepAfter.
function SkillProgress.numericRank(rankUse: RankUse, rank: number): number
	local full = rankUse.numericFullUntilRank
	if rank <= full then
		return rank
	end
	return full + (rank - full) * rankUse.numericStep
end

-- Wert eines Skills bei einem Rang: base + (n(r) - 1) × perRank. perRank nil = konstant.
function SkillProgress.valueAtRank(
	rankUse: RankUse,
	base: number,
	perRank: number?,
	rank: number
): number
	return base + (SkillProgress.numericRank(rankUse, rank) - 1) * (perRank or 0)
end

-- Faktor für den Primärwert eines Klassen-Skills: 1 + scale × (n(r) - 1).
function SkillProgress.classScale(rankUse: RankUse, rank: number): number
	return 1 + rankUse.classScalePerNumericRank * (SkillProgress.numericRank(rankUse, rank) - 1)
end

-- Abklingzeit nie unter minCooldownFraction × Grundwert.
function SkillProgress.cooldownFloor(rankUse: RankUse, baseSeconds: number): number
	return baseSeconds * rankUse.minCooldownFraction
end

-- Gewicht eines Einsatzes: clamp((Abklingzeit + offset) / reference, min, max).
function SkillProgress.cooldownWeight(rankUse: RankUse, cooldownSeconds: number): number
	local w = rankUse.cooldownWeight
	return math.clamp((cooldownSeconds + w.offsetSeconds) / w.referenceSeconds, w.min, w.max)
end

-- Gegnerfaktor aus Stufe des Gegners minus Stufe des Spielers; Elite und Boss mit Zuschlag.
function SkillProgress.enemyFactor(
	rankUse: RankUse,
	levelDelta: number,
	elite: boolean,
	boss: boolean
): number
	local e = rankUse.enemy
	local factor: number
	if levelDelta >= e.fullFromLevelDelta then
		factor = 1
	elseif levelDelta <= e.zeroAtLevelDelta then
		factor = 0
	else
		factor = (levelDelta - e.zeroAtLevelDelta) / (e.fullFromLevelDelta - e.zeroAtLevelDelta)
	end
	if boss then
		factor *= e.bossFactor
	elseif elite then
		factor *= e.eliteFactor
	end
	return factor
end

-- Höchstmenge Rang-XP je Spieler und Gegner-Instanz (Budget).
function SkillProgress.enemyBudget(rankUse: RankUse, elite: boolean, boss: boolean): number
	local budget = rankUse.enemyBudgetXp
	if boss then
		return budget.boss
	elseif elite then
		return budget.elite
	end
	return budget.normal
end

-- Rang-XP eines Einsatzes: Gewicht × Gegnerfaktor, höchstens das, was das Budget des Gegners noch hergibt.
function SkillProgress.awardXp(
	rankUse: RankUse,
	cooldownSeconds: number,
	enemyFactor: number,
	budgetLeft: number?
): number
	local xp = SkillProgress.cooldownWeight(rankUse, cooldownSeconds) * enemyFactor
	if budgetLeft ~= nil then
		xp = math.min(xp, math.max(0, budgetLeft))
	end
	return math.max(0, xp)
end

-- Ist der Gegner „gültig“ (Schutz gegen Ausnutzen)? canAttack: Angriffsintervall und Schadensfaktor > 0;
-- state: KI-Zustand; threatOnPlayer: Spieler steht in der Bedrohungstabelle; provokedNow: der Gegner wurde gerade
-- erst getroffen (Zustand wechselt erst im nächsten Takt von idle auf chase).
function SkillProgress.enemyValid(
	rankUse: RankUse,
	canAttack: boolean,
	state: string,
	threatOnPlayer: boolean,
	provokedNow: boolean
): boolean
	if not canAttack then
		return false
	end
	if rankUse.needsThreatOnPlayer and not threatOnPlayer then
		return false
	end
	if table.find(rankUse.engagedStates, state) ~= nil then
		return true
	end
	return state == "idle" and provokedNow
end

-- Rundet Rang-XP auf 0,01.
function SkillProgress.roundXp(xp: number): number
	return math.floor(xp * XP_DECIMALS + 0.5) / XP_DECIMALS
end

return SkillProgress

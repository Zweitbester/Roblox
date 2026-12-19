--!strict
-- Progression: Stufen und Erfahrung (design/systems/stats.md, Abschnitt „Level-Kurve“, Regel 6, Randfälle).
-- Rein: keine Roblox-Dienste; Zahlen aus data/balance/progression.json und stats.json (Progression.load).
-- Tests: tests/Progression.spec.luau.
-- Begriffe: xp = Erfahrung innerhalb der aktuellen Stufe (Überschuss bleibt erhalten); total = Summe aller
-- bisher gesammelten Erfahrung. Die Stufe ist aus total ableitbar (Randfall „Serverneustart“).

export type Config = {
	factor: number,
	exponent: number,
	roundTo: number,
	levelCap: number,
	xpPerMinuteFactor: number,
	xpPerMinuteExponent: number,
	starterUntilLayer: number,
	starterXpBonus: number,
	starterFadeEndLayer: number?, -- ab dieser Ebene kein Bonus mehr (linear auslaufend); nil = hartes Ende
	fullWithinLevels: number,
	penaltyPerLevelBelow: number,
	minimumFactor: number,
	bonusForStrongerEnemies: number,
	xpPerClassPointAtCap: number,
	toNext: { number }, -- toNext[l] = Erfahrung von Stufe l zu l + 1 (l = 1 bis levelCap - 1)
	cumulative: { number }, -- cumulative[l] = Summe toNext[1..l]
}

export type AddXpResult = {
	level: number,
	xp: number, -- Rest in der neuen Stufe (auf Stufe levelCap: Rest unter xpPerClassPointAtCap)
	levelsGained: number,
	classPointsGained: number, -- Überlauf auf der Höchststufe, 1 je xpPerClassPointAtCap
}

local Progression = {}

local function isPositiveNumber(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

local function isNonNegativeNumber(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function isPositiveWhole(value: any): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 1
end

-- Prüft progression.json (und levelCap, Stufenunterschied, Überlauf aus stats.json).
-- Fehler: (nil, Meldung).
function Progression.load(progressionRaw: any, statsRaw: any): (Config?, string?)
	if type(progressionRaw) ~= "table" or type(statsRaw) ~= "table" then
		return nil, "progression.json oder stats.json: keine Tabelle"
	end
	local curve = progressionRaw.xpToNextLevel
	local perMinute = progressionRaw.xpPerMinute
	local starter = progressionRaw.starterBonus
	local difference = statsRaw.xpLevelDifference
	local overflow = statsRaw.overflow
	if
		type(curve) ~= "table"
		or type(perMinute) ~= "table"
		or type(starter) ~= "table"
		or type(difference) ~= "table"
		or type(overflow) ~= "table"
	then
		return nil,
			"progression.json/stats.json: Abschnitt fehlt (xpToNextLevel, xpPerMinute, starterBonus, xpLevelDifference, overflow)"
	end
	if
		not isPositiveNumber(curve.factor)
		or not isPositiveNumber(curve.exponent)
		or not isPositiveWhole(curve.roundTo)
		or not isPositiveNumber(perMinute.factor)
		or not isPositiveNumber(perMinute.exponent)
		or not isNonNegativeNumber(starter.untilLayer)
		or not isNonNegativeNumber(starter.xpBonus)
		or (starter.fadeEndLayer ~= nil and not isNonNegativeNumber(starter.fadeEndLayer))
		or not isPositiveWhole(statsRaw.levelCap)
		or not isNonNegativeNumber(difference.fullWithinLevels)
		or not isNonNegativeNumber(difference.penaltyPerLevelBelow)
		or not isNonNegativeNumber(difference.minimumFactor)
		or not isNonNegativeNumber(difference.bonusForStrongerEnemies)
		or not isPositiveWhole(overflow.xpPerClassPointAtLevelCap)
	then
		return nil,
			"progression.json/stats.json: Kurven- oder Stufenwerte fehlen oder sind ungültig"
	end

	local levelCap: number = statsRaw.levelCap
	local toNext: { number } = {}
	local cumulative: { number } = {}
	local total = 0
	for level = 1, levelCap - 1 do
		local exact = curve.factor * level ^ curve.exponent
		local need = math.floor(exact / curve.roundTo + 0.5) * curve.roundTo
		total += need
		toNext[level] = need
		cumulative[level] = total
	end

	return {
		factor = curve.factor,
		exponent = curve.exponent,
		roundTo = curve.roundTo,
		levelCap = levelCap,
		xpPerMinuteFactor = perMinute.factor,
		xpPerMinuteExponent = perMinute.exponent,
		starterUntilLayer = starter.untilLayer,
		starterXpBonus = starter.xpBonus,
		starterFadeEndLayer = starter.fadeEndLayer,
		fullWithinLevels = difference.fullWithinLevels,
		penaltyPerLevelBelow = difference.penaltyPerLevelBelow,
		minimumFactor = difference.minimumFactor,
		bonusForStrongerEnemies = difference.bonusForStrongerEnemies,
		xpPerClassPointAtCap = overflow.xpPerClassPointAtLevelCap,
		toNext = toNext,
		cumulative = cumulative,
	},
		nil
end

-- Erfahrung von Stufe level bis level + 1; nil auf der Höchststufe oder bei ungültiger Stufe.
function Progression.xpToNext(config: Config, level: number): number?
	return config.toNext[level]
end

-- Gesamterfahrung, die nötig ist, um Stufe level abzuschließen (Tabelle „XP gesamt“ in stats.md);
-- nil auf der Höchststufe oder bei ungültiger Stufe.
function Progression.xpCumulative(config: Config, level: number): number?
	return config.cumulative[level]
end

-- Gesamterfahrung, die man mindestens braucht, um Stufe level zu erreichen (Stufe 1 = 0).
function Progression.totalXpToReach(config: Config, level: number): number?
	if level == 1 then
		return 0
	end
	return config.cumulative[level - 1]
end

-- Stufe zu einer Gesamterfahrung (ganze Zahl >= 0). Ungültige Werte: nil.
function Progression.levelFromTotal(config: Config, totalXp: number): number?
	if type(totalXp) ~= "number" or totalXp ~= totalXp or totalXp < 0 or totalXp % 1 ~= 0 then
		return nil
	end
	local level = 1
	while level < config.levelCap and totalXp >= (config.cumulative[level] :: number) do
		level += 1
	end
	return level
end

-- Fügt Erfahrung hinzu: alle Aufstiege nacheinander, Überschuss bleibt. Auf der Höchststufe wird
-- Überschuss in Klassenpunkte umgewandelt (1 je xpPerClassPointAtCap, Rest bleibt in xp).
-- level: 1..levelCap, xp: ganze Zahl >= 0, amount: ganze Zahl >= 0. Fehler: (nil, "invalid").
function Progression.addXp(
	config: Config,
	level: number,
	xp: number,
	amount: number
): (AddXpResult?, string?)
	if
		not isPositiveWhole(level)
		or level > config.levelCap
		or not isNonNegativeNumber(xp)
		or xp % 1 ~= 0
		or not isNonNegativeNumber(amount)
		or amount % 1 ~= 0
	then
		return nil, "invalid"
	end

	local newLevel = level
	local pool = xp + amount
	while newLevel < config.levelCap do
		local need = config.toNext[newLevel] :: number
		if pool < need then
			break
		end
		pool -= need
		newLevel += 1
	end

	local classPoints = 0
	if newLevel >= config.levelCap then
		classPoints = pool // config.xpPerClassPointAtCap
		pool = pool % config.xpPerClassPointAtCap
	end
	return {
		level = newLevel,
		xp = pool,
		levelsGained = newLevel - level,
		classPointsGained = classPoints,
	},
		nil
end

-- Erfahrungsfaktor nach Stufenunterschied (Regel 6): bis fullWithinLevels Stufen unter dem Spieler 1,0,
-- danach -penaltyPerLevelBelow je weitere Stufe (mindestens minimumFactor); stärkere Gegner geben
-- 1,0 + bonusForStrongerEnemies (Startwert 0 = keine Zusatz-XP).
function Progression.levelDifferenceFactor(
	config: Config,
	playerLevel: number,
	enemyLevel: number
): number
	local difference = playerLevel - enemyLevel -- positiv: Gegner schwächer
	if difference < -config.fullWithinLevels then
		return 1 + config.bonusForStrongerEnemies
	end
	if difference <= config.fullWithinLevels then
		return 1
	end
	local penalty = config.penaltyPerLevelBelow * (difference - config.fullWithinLevels)
	return math.max(config.minimumFactor, 1 - penalty)
end

-- Erfahrung für einen Kampf: Grundwert × Stufenfaktor, auf ganze Erfahrung gerundet (ab 0,5 auf).
function Progression.xpForKill(
	config: Config,
	baseXp: number,
	playerLevel: number,
	enemyLevel: number
): number
	local factor = Progression.levelDifferenceFactor(config, playerLevel, enemyLevel)
	return math.floor(baseXp * factor + 0.5)
end

-- Zusatzfaktor für den Einstieg (nach der Ebene, nicht der Stufe): bis untilLayer 1 + xpBonus, danach linear
-- fallend auf 1,0 bei fadeEndLayer (D-0021). Ohne fadeEndLayer hartes Ende nach untilLayer.
function Progression.starterFactor(config: Config, layer: number): number
	if layer <= config.starterUntilLayer then
		return 1 + config.starterXpBonus
	end
	local fadeEnd = config.starterFadeEndLayer
	if fadeEnd == nil or fadeEnd <= config.starterUntilLayer or layer >= fadeEnd then
		return 1
	end
	local share = (fadeEnd - layer) / (fadeEnd - config.starterUntilLayer)
	return 1 + config.starterXpBonus * share
end

-- Erwartete Erfahrung je Spielminute bei gleichstufigen Gegnern (Grundlage der Boss-Belohnung).
function Progression.xpPerMinute(config: Config, level: number): number
	return config.xpPerMinuteFactor * level ^ config.xpPerMinuteExponent
end

return Progression

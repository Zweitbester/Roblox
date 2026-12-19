--!strict
-- RegenRules: Regeneration der Lebenspunkte des Spielers (T-0027, design/systems/combat.md, Abschnitt
-- „Regeneration des Spielers“). Rein: Zeit kommt als Argument. Werte: data/balance/combat.json -> regen.
-- Im Kampf (Schaden verursacht, erlitten oder Skill eingesetzt in den letzten combatSeconds) keine Regeneration,
-- danach nach delayAfterCombatSeconds fractionOfMaxPerSecond der max. LP je Sekunde. Tests: tests/RegenRules.spec.luau.

export type Config = {
	combatSeconds: number,
	delayAfterCombatSeconds: number,
	fractionOfMaxPerSecond: number,
	combatTriggers: { string },
}

local RegenRules = {}

local TRIGGERS: { [string]: boolean } = { damageDealt = true, damageTaken = true, skillUsed = true }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Prüft combat.json -> regen gegen skillCast.json (combatSeconds und combatTriggers müssen gleich sein).
function RegenRules.load(regenRaw: any, skillCastRaw: any): (Config?, string?)
	if type(regenRaw) ~= "table" then
		return nil, "combat.json: regen fehlt"
	end
	for _, key in { "combatSeconds", "delayAfterCombatSeconds", "fractionOfMaxPerSecond" } do
		if not isFiniteNumber(regenRaw[key]) or regenRaw[key] < 0 then
			return nil, string.format("combat.json: regen.%s fehlt oder ist negativ", key)
		end
	end
	if type(regenRaw.combatTriggers) ~= "table" or #regenRaw.combatTriggers == 0 then
		return nil, "combat.json: regen.combatTriggers fehlt"
	end
	for _, name in regenRaw.combatTriggers do
		if type(name) ~= "string" or not TRIGGERS[name] then
			return nil, "combat.json: regen.combatTriggers enthält einen unbekannten Auslöser"
		end
	end
	if type(skillCastRaw) == "table" and skillCastRaw.combatSeconds ~= regenRaw.combatSeconds then
		return nil,
			"combat.json regen.combatSeconds und skillCast.json combatSeconds müssen gleich sein"
	end
	return regenRaw :: any, nil
end

-- Löst dieser Anlass „im Kampf“ aus? (damageDealt, damageTaken, skillUsed)
function RegenRules.isTrigger(config: Config, name: string): boolean
	return table.find(config.combatTriggers, name) ~= nil
end

-- Im Kampf: letzter Anlass liegt weniger als combatSeconds zurück.
function RegenRules.inCombat(config: Config, lastCombatAt: number?, now: number): boolean
	return lastCombatAt ~= nil and now - lastCombatAt < config.combatSeconds
end

-- Sekunden im Zeitraum (from, to], in denen regeneriert wird (nach Ablauf der Wartezeit).
function RegenRules.regenSeconds(
	config: Config,
	lastCombatAt: number?,
	from: number,
	to: number
): number
	local start = from
	if lastCombatAt ~= nil then
		start = math.max(from, lastCombatAt + config.delayAfterCombatSeconds)
	end
	return math.max(0, to - start)
end

-- Lebenspunkte, die im Zeitraum (from, to] dazukommen (nicht ganzzahlig; der Aufrufer sammelt den Rest).
-- healingFactor: Heilung gesenkt (1 = normal).
function RegenRules.amount(
	config: Config,
	maxHp: number,
	lastCombatAt: number?,
	from: number,
	to: number,
	healingFactor: number?
): number
	local seconds = RegenRules.regenSeconds(config, lastCombatAt, from, to)
	return seconds * config.fractionOfMaxPerSecond * maxHp * (healingFactor or 1)
end

return RegenRules

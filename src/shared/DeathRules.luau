--!strict
-- DeathRules: Todesregeln (D-0021, T-0027). Rein. Werte: data/balance/combat.json -> death.
-- Ebenen 1 bis freeUntilLayer ohne Strafe. Danach kostet jeder Tod eine Erfahrungsschuld (xpDebt):
-- debtFractionOfLevelXp der Erfahrung der aktuellen Stufe, gedeckelt auf maxDebtFractionOfLevelXp.
-- Bei jedem Erfahrungsgewinn fließen repayShare in die Schuld, der Rest wird normal vergeben.
-- Nie Stufenverlust, nie Verlust von Gold oder Gegenständen. Tests: tests/DeathRules.spec.luau.

export type Config = {
	freeUntilLayer: number,
	debtFractionOfLevelXp: number,
	maxDebtFractionOfLevelXp: number,
	repayShare: number,
	respawnAt: string,
}

local DeathRules = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

function DeathRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "combat.json: death fehlt"
	end
	for _, key in
		{ "freeUntilLayer", "debtFractionOfLevelXp", "maxDebtFractionOfLevelXp", "repayShare" }
	do
		if not isFiniteNumber(raw[key]) or raw[key] < 0 then
			return nil, string.format("combat.json: death.%s fehlt oder ist negativ", key)
		end
	end
	if raw.repayShare > 1 then
		return nil, "combat.json: death.repayShare darf höchstens 1 sein"
	end
	if raw.maxDebtFractionOfLevelXp < raw.debtFractionOfLevelXp then
		return nil,
			"combat.json: death.maxDebtFractionOfLevelXp ist kleiner als debtFractionOfLevelXp"
	end
	if type(raw.respawnAt) ~= "string" then
		return nil, "combat.json: death.respawnAt fehlt"
	end
	return raw :: any, nil
end

-- Gilt auf dieser Ebene eine Strafe?
function DeathRules.penaltyApplies(config: Config, layer: number): boolean
	return layer > config.freeUntilLayer
end

-- Neue Schuld nach einem Tod. levelXp = Erfahrung der aktuellen Stufe (auf der Höchststufe: die der
-- vorletzten, das entscheidet der Aufrufer). Auf freien Ebenen unverändert.
function DeathRules.debtAfterDeath(
	config: Config,
	layer: number,
	levelXp: number,
	currentDebt: number
): number
	if not DeathRules.penaltyApplies(config, layer) or levelXp <= 0 then
		return currentDebt
	end
	local add = math.max(1, math.ceil(levelXp * config.debtFractionOfLevelXp))
	local cap = math.ceil(levelXp * config.maxDebtFractionOfLevelXp)
	if currentDebt >= cap then
		return currentDebt
	end
	return math.min(cap, currentDebt + add)
end

-- Erfahrungsgewinn gain mit Schuld: Rückgabe (vergebene Erfahrung, Rest der Schuld).
function DeathRules.applyGain(config: Config, debt: number, gain: number): (number, number)
	if debt <= 0 or gain <= 0 then
		return gain, math.max(0, debt)
	end
	local pay = math.min(debt, math.floor(gain * config.repayShare))
	return gain - pay, debt - pay
end

return DeathRules

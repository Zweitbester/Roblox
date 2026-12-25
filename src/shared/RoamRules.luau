--!strict
-- RoamRules: ruhende Gegner streifen in kleinem Umkreis um ihren Heimatpunkt (T-0062). Rein; Werte:
-- data/balance/encounters.json -> movement.wander. Tests: tests/RoamRules.spec.luau.

export type Config = {
	radiusStuds: number,
	minPauseSeconds: number,
	maxPauseSeconds: number,
	walkSeconds: number, -- längster Gang, danach steht der Gegner wieder
	speedFactor: number, -- Anteil des Lauftempos
	groundToleranceStuds: number, -- Ziel nur, wenn der Boden dort etwa so hoch ist wie zu Hause
}

export type State = {
	nextAt: number?, -- Ende der Pause
	walkUntil: number?, -- nicht nil: unterwegs
}

local RoamRules = {}

function RoamRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "encounters.json: movement.wander fehlt"
	end
	for _, key in
		{
			"radiusStuds",
			"minPauseSeconds",
			"maxPauseSeconds",
			"walkSeconds",
			"speedFactor",
			"groundToleranceStuds",
		}
	do
		local value = raw[key]
		if type(value) ~= "number" or not (value > 0 and value < math.huge) then
			return nil,
				string.format("encounters.json: movement.wander.%s muss größer 0 sein", key)
		end
	end
	if raw.maxPauseSeconds < raw.minPauseSeconds or raw.speedFactor > 1 then
		return nil, "encounters.json: movement.wander: Pause oder speedFactor ungültig"
	end
	return raw :: any, nil
end

function RoamRules.newState(): State
	return { nextAt = nil, walkUntil = nil }
end

function RoamRules.isWalking(state: State): boolean
	return state.walkUntil ~= nil
end

function RoamRules.stop(state: State): ()
	state.nextAt = nil
	state.walkUntil = nil
end

local function pause(config: Config, state: State, now: number, roll: number)
	state.walkUntil = nil
	state.nextAt = now
		+ config.minPauseSeconds
		+ roll * (config.maxPauseSeconds - config.minPauseSeconds)
end

-- Ein Schritt: "start" (neues Ziel wählen), "stop" (stehen bleiben) oder nil. roll in [0, 1).
function RoamRules.step(
	config: Config,
	state: State,
	arrived: boolean,
	now: number,
	roll: number
): string?
	local walkUntil = state.walkUntil
	if walkUntil ~= nil then
		if arrived or now >= walkUntil then
			pause(config, state, now, roll)
			return "stop"
		end
		return nil
	end
	local nextAt = state.nextAt
	if nextAt == nil then
		pause(config, state, now, roll)
		return nil
	end
	if now >= nextAt then
		state.walkUntil = now + config.walkSeconds
		return "start"
	end
	return nil
end

-- Punkt im Kreis um home, gleichmäßig in der Fläche. Rolls in [0, 1).
function RoamRules.point(
	config: Config,
	home: Vector3,
	angleRoll: number,
	radiusRoll: number
): Vector3
	local angle = angleRoll * math.pi * 2
	local radius = math.sqrt(radiusRoll) * config.radiusStuds
	return home + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

return RoamRules

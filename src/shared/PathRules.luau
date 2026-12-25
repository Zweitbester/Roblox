--!strict
-- PathRules: Wann ein Gegner einen Weg sucht, springt oder aufgibt (T-0062). Rein: keine Roblox-Dienste;
-- die Anbindung (Raycasts, PathfindingService) steht in Server.MonsterMovement. Werte:
-- data/balance/encounters.json -> movement.pathing. Tests: tests/PathRules.spec.luau.

export type Config = {
	jumpHeightStuds: number, -- Humanoid.JumpHeight der Gegner
	jumpRiseStuds: number, -- ab diesem Höhenunterschied wird gesprungen
	jumpTriggerStuds: number, -- waagerechter Abstand zum Wegpunkt, ab dem gesprungen wird
	jumpClearanceStuds: number, -- Zuschlag über die Kante beim Nachhelfen
	jumpCooldownSeconds: number,
	waypointReachStuds: number,
	waypointSpacingStuds: number,
	probeLengthStuds: number, -- so weit voraus wird der gerade Weg geprüft
	probeHeightStuds: number, -- Höhe des Prüfstrahls über den Füßen
	repathSeconds: number, -- Abkühlzeit je Gegner zwischen zwei Wegsuchen
	maxConcurrent: number, -- gleichzeitige Wegsuchen je Server
	goalMovedStuds: number, -- ab dieser Zielbewegung ist der Weg veraltet
	stuckSeconds: number,
	stuckMoveStuds: number,
	progressStuds: number, -- wer diesen Kreis nicht verlässt, kommt nicht voran
	giveUpSeconds: number, -- Verfolgung: ohne Fortschritt oder ohne Weg heimkehren
	retryGiveUpSeconds: number, -- dasselbe Ziel kurz danach noch einmal
	retryMemorySeconds: number,
	returnGiveUpSeconds: number, -- Heimweg: danach wird der Gegner versetzt
}

export type Waypoint = { position: Vector3, jump: boolean }

export type State = {
	waypoints: { Waypoint }?,
	index: number,
	goal: Vector3?, -- Ziel des aktuellen Wegs bzw. der laufenden Suche
	computing: boolean,
	forced: boolean, -- Weg wegen Feststeckens: nicht verwerfen, nur weil der Strahl frei ist
	token: number, -- zählt beim Verwerfen hoch: ältere Ergebnisse verfallen
	requestedAt: number,
	noPathSince: number?,
	sampleAt: number?,
	samplePosition: Vector3,
	stuck: boolean,
	progressAt: number?,
	progressPosition: Vector3,
	jumpAt: number,
	jumpFromY: number?, -- gesetzt, solange ein Sprung noch nicht abgehoben hat
	jumpRise: number,
}

local KEYS: { string } = {
	"jumpHeightStuds",
	"jumpRiseStuds",
	"jumpTriggerStuds",
	"jumpClearanceStuds",
	"jumpCooldownSeconds",
	"waypointReachStuds",
	"waypointSpacingStuds",
	"probeLengthStuds",
	"probeHeightStuds",
	"repathSeconds",
	"maxConcurrent",
	"goalMovedStuds",
	"stuckSeconds",
	"stuckMoveStuds",
	"progressStuds",
	"giveUpSeconds",
	"retryGiveUpSeconds",
	"retryMemorySeconds",
	"returnGiveUpSeconds",
}

local PathRules = {}

function PathRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "encounters.json: movement.pathing fehlt"
	end
	for _, key in KEYS do
		local value = raw[key]
		if type(value) ~= "number" or not (value > 0 and value < math.huge) then
			return nil,
				string.format("encounters.json: movement.pathing.%s muss größer 0 sein", key)
		end
	end
	return raw :: any, nil
end

function PathRules.newState(): State
	return {
		waypoints = nil,
		index = 0,
		goal = nil,
		computing = false,
		forced = false,
		token = 0,
		requestedAt = -math.huge,
		noPathSince = nil,
		sampleAt = nil,
		samplePosition = Vector3.zero,
		stuck = false,
		progressAt = nil,
		progressPosition = Vector3.zero,
		jumpAt = -math.huge,
		jumpFromY = nil,
		jumpRise = 0,
	}
end

-- Weg und Messungen verwerfen (Gegner steht, greift an, zaubert). Die Abkühlzeit bleibt.
function PathRules.hold(state: State): ()
	state.waypoints = nil
	state.index = 0
	state.goal = nil
	state.forced = false
	state.token += 1
	state.noPathSince = nil
	state.sampleAt = nil
	state.stuck = false
	state.progressAt = nil
	state.jumpFromY = nil
end

-- Misst, ob der Gegner sich bewegt (stecken geblieben) und vorankommt. Einmal je Takt, solange er laufen will.
function PathRules.observe(config: Config, state: State, position: Vector3, now: number): ()
	local sampleAt = state.sampleAt
	if sampleAt == nil then
		state.sampleAt = now
		state.samplePosition = position
		state.stuck = false
	elseif now - sampleAt >= config.stuckSeconds then
		state.stuck = (position - state.samplePosition).Magnitude < config.stuckMoveStuds
		state.sampleAt = now
		state.samplePosition = position
	end
	if
		state.progressAt == nil
		or (position - state.progressPosition).Magnitude >= config.progressStuds
	then
		state.progressAt = now
		state.progressPosition = position
	end
end

-- Aufgeben: seit limit Sekunden kein Weg zum Ziel oder kein Fortschritt.
function PathRules.shouldGiveUp(state: State, now: number, limit: number): boolean
	local noPath = state.noPathSince
	if noPath ~= nil and now - noPath >= limit then
		return true
	end
	local progress = state.progressAt
	return progress ~= nil and now - progress >= limit
end

function PathRules.chaseLimit(config: Config, recentlyGaveUp: boolean): number
	return if recentlyGaveUp then config.retryGiveUpSeconds else config.giveUpSeconds
end

-- Ist der Weg veraltet, weil sich das Ziel bewegt hat?
function PathRules.isStale(config: Config, state: State, goal: Vector3): boolean
	local old = state.goal
	return old == nil or (goal - old).Magnitude > config.goalMovedStuds
end

-- Neue Wegsuche nur bei versperrtem Weg oder Feststecken, mit Abkühlzeit und Obergrenze.
function PathRules.wantsPath(
	config: Config,
	state: State,
	goal: Vector3,
	blocked: boolean,
	now: number,
	active: number
): boolean
	if state.computing or active >= config.maxConcurrent then
		return false
	end
	if now - state.requestedAt < config.repathSeconds then
		return false
	end
	if not (blocked or state.stuck) then
		return false
	end
	return state.waypoints == nil or state.stuck or PathRules.isStale(config, state, goal)
end

-- Freier Strahl: den Weg verwerfen und geradeaus laufen? Nicht bei Wegen wegen Feststeckens (Graben, Wasser:
-- der Strahl sieht keine Lücke im Boden).
function PathRules.dropsPath(state: State, blocked: boolean): boolean
	return not blocked and not state.stuck and not state.forced
end

-- Aktueller Wegpunkt; erreichte werden übersprungen. feet = Fußpunkt des Gegners. nil: Weg zu Ende.
function PathRules.waypoint(config: Config, state: State, feet: Vector3): Waypoint?
	local waypoints = state.waypoints
	if waypoints == nil then
		return nil
	end
	while true do
		local point = waypoints[state.index]
		if point == nil then
			state.waypoints = nil
			state.forced = false
			return nil
		end
		local delta = point.position - feet
		if
			Vector3.new(delta.X, 0, delta.Z).Magnitude > config.waypointReachStuds
			or delta.Y > config.jumpRiseStuds
		then
			return point
		end
		state.index += 1
	end
end

function PathRules.needsJump(
	config: Config,
	state: State,
	point: Waypoint,
	feet: Vector3,
	now: number
): boolean
	if now - state.jumpAt < config.jumpCooldownSeconds then
		return false
	end
	local delta = point.position - feet
	if Vector3.new(delta.X, 0, delta.Z).Magnitude > config.jumpTriggerStuds then
		return false
	end
	return point.jump or delta.Y > config.jumpRiseStuds
end

-- Anfangsgeschwindigkeit nach oben für eine Sprunghöhe.
function PathRules.jumpVelocity(height: number, gravity: number): number
	return math.sqrt(2 * gravity * math.max(0, height))
end

return PathRules

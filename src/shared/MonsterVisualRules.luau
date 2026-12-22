--!strict
-- MonsterVisualRules: reine Regeln für Modelle und Animationen der Gegner (T-0051d). Liest
-- data/world/monsterVisuals.json; entscheidet Clip, Abspieltempo, Trefferzeitpunkt, Drehung und Sichtweite.
-- Server: MonsterView (Ankündigung der Angriffe, Leichen). Client: MonsterViews (Modell, Animation).
-- Tests: tests/MonsterVisualRules.spec.luau. Details: design/tech/architecture.md, „Gegner-Modelle“.

export type Clip = {
	id: number?, -- Asset-ID; nil = noch nicht hochgeladen, der Clip bleibt aus
	lengthSeconds: number,
	hitSeconds: number?, -- nur angreifen: Zeitpunkt des Markers „Hit“
	studsPerSecond: number?, -- nur laufen: Lauftempo bei Abspieltempo 1
}

export type Visual = {
	model: string, -- Name in ReplicatedStorage.Kit.enemies
	scale: number,
	clips: { [string]: Clip },
}

export type Settings = {
	showWithinStuds: number,
	animateWithinStuds: number,
	rangeHysteresisStuds: number,
	moveStartStudsPerSecond: number,
	moveStopStudsPerSecond: number,
	maxMoveStudsPerSecond: number, -- schneller = Versetzen, keine Bewegung
	walkRateMin: number,
	walkRateMax: number,
	attackRateMin: number,
	attackRateMax: number,
	turnDegreesPerSecond: number,
	fadeSeconds: number,
	corpseHoldSeconds: number,
	revealedTransparency: number,
	auraColor: { number },
}

export type Config = { settings: Settings, visuals: { [string]: Visual } }

export type Detail = "none" | "still" | "animated"

-- Ablauf eines Angriffs: nach delaySeconds ab startAt (Zeit im Clip) mit speed abspielen.
export type AttackPlan = { speed: number, delaySeconds: number, startAt: number }

local MonsterVisualRules = {}

MonsterVisualRules.CLIPS = { "idle", "laufen", "angreifen", "sterben" }
MonsterVisualRules.PHASE_CLIP = "phasenwechsel"

local FILE = "monsterVisuals.json"
local POSITIVE_SETTINGS = {
	"showWithinStuds",
	"animateWithinStuds",
	"rangeHysteresisStuds",
	"moveStartStudsPerSecond",
	"moveStopStudsPerSecond",
	"maxMoveStudsPerSecond",
	"walkRateMin",
	"walkRateMax",
	"attackRateMin",
	"attackRateMax",
	"turnDegreesPerSecond",
	"fadeSeconds",
	"corpseHoldSeconds",
	"revealedTransparency",
}
-- Rundung bei Takten: 1,0 s sind genau vier Takte zu 0,25 s, nicht fünf.
local TICK_EPSILON = 1e-3

local function isPositive(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

local function readClip(name: string, raw: any): (Clip?, string?)
	if type(raw) ~= "table" or not isPositive(raw.lengthSeconds) then
		return nil, "lengthSeconds fehlt"
	end
	if raw.id ~= nil and not (isPositive(raw.id) and raw.id % 1 == 0) then
		return nil, "id ist keine Asset-ID"
	end
	if name == "angreifen" then
		if not isPositive(raw.hitSeconds) or raw.hitSeconds >= raw.lengthSeconds then
			return nil, "hitSeconds fehlt oder liegt hinter dem Ende"
		end
	elseif name == "laufen" and not isPositive(raw.studsPerSecond) then
		return nil, "studsPerSecond fehlt"
	end
	return {
		id = raw.id,
		lengthSeconds = raw.lengthSeconds,
		hitSeconds = raw.hitSeconds,
		studsPerSecond = raw.studsPerSecond,
	},
		nil
end

-- Prüft und liest monsterVisuals.json. Fehler: (nil, Meldung).
function MonsterVisualRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" or type(raw.settings) ~= "table" or type(raw.monsters) ~= "table" then
		return nil, FILE .. ": settings oder monsters fehlt"
	end
	for _, key in POSITIVE_SETTINGS do
		if not isPositive(raw.settings[key]) then
			return nil, string.format("%s: settings.%s fehlt", FILE, key)
		end
	end
	local color = raw.settings.auraColor
	if type(color) ~= "table" or #color ~= 3 then
		return nil, FILE .. ": settings.auraColor fehlt"
	end
	local visuals: { [string]: Visual } = {}
	for id, entry in raw.monsters do
		if
			type(entry) ~= "table"
			or type(entry.model) ~= "string"
			or not isPositive(entry.scale)
			or type(entry.clips) ~= "table"
		then
			return nil, string.format("%s: %s: model, scale oder clips fehlt", FILE, tostring(id))
		end
		local clips: { [string]: Clip } = {}
		for _, name in MonsterVisualRules.CLIPS do
			if entry.clips[name] == nil then
				return nil, string.format("%s: %s: Clip %s fehlt", FILE, tostring(id), name)
			end
		end
		for name, rawClip in entry.clips do
			local clip, message = readClip(name, rawClip)
			if clip == nil then
				return nil,
					string.format("%s: %s.%s: %s", FILE, tostring(id), name, tostring(message))
			end
			clips[name] = clip
		end
		visuals[id] = { model = entry.model, scale = entry.scale, clips = clips }
	end
	return { settings = raw.settings, visuals = visuals }, nil
end

-- Clips ohne Asset-ID, nach Namen sortiert.
function MonsterVisualRules.missingClips(visual: Visual): { string }
	local missing: { string } = {}
	for name, clip in visual.clips do
		if clip.id == nil then
			table.insert(missing, name)
		end
	end
	table.sort(missing)
	return missing
end

-- Wie lange die Leiche liegen bleibt; 0 = sofort entfernen (kein Sterbe-Clip vorhanden).
function MonsterVisualRules.corpseSeconds(visual: Visual, settings: Settings): number
	local clip = visual.clips.sterben
	if clip == nil or clip.id == nil then
		return 0
	end
	return clip.lengthSeconds + settings.corpseHoldSeconds
end

-- Darstellung nach Entfernung zur Kamera, mit Hysterese gegen Flackern an der Grenze.
function MonsterVisualRules.detail(distance: number, current: Detail, settings: Settings): Detail
	local extra = settings.rangeHysteresisStuds
	local animate = settings.animateWithinStuds + (if current == "animated" then extra else 0)
	if distance <= animate then
		return "animated"
	end
	local show = settings.showWithinStuds + (if current ~= "none" then extra else 0)
	return if distance <= show then "still" else "none"
end

-- Tempo aus zwei Messungen; Sprünge (Versetzen, Rückstoß) zählen nicht als Bewegung.
function MonsterVisualRules.speedOf(delta: Vector3, seconds: number, settings: Settings): number
	if seconds <= 0 then
		return 0
	end
	local speed = Vector3.new(delta.X, 0, delta.Z).Magnitude / seconds
	return if speed > settings.maxMoveStudsPerSecond then 0 else speed
end

-- Bewegt sich der Gegner? Zwei Schwellen gegen Zittern.
function MonsterVisualRules.isMoving(speed: number, wasMoving: boolean, settings: Settings): boolean
	local threshold = if wasMoving
		then settings.moveStopStudsPerSecond
		else settings.moveStartStudsPerSecond
	return speed >= threshold
end

-- Grund-Clip: laufen oder idle. Fehlt die ID des Lauf-Clips, bleibt es bei idle; fehlt auch die: nil.
function MonsterVisualRules.baseClip(visual: Visual, moving: boolean): string?
	if moving and visual.clips.laufen.id ~= nil then
		return "laufen"
	end
	return if visual.clips.idle.id ~= nil then "idle" else nil
end

function MonsterVisualRules.walkRate(clip: Clip, speed: number, settings: Settings): number
	local reference = clip.studsPerSecond
	if reference == nil then
		return 1
	end
	return math.clamp(speed / reference, settings.walkRateMin, settings.walkRateMax)
end

-- Abspielplan, bei dem „Hit“ genau windup Sekunden nach jetzt liegt. Lange Vorwarnung: langsamer, ab
-- attackRateMin beginnt der Clip später. Kurze Vorwarnung: schneller, ab attackRateMax beginnt er mittendrin.
function MonsterVisualRules.attackPlan(
	hitSeconds: number,
	windup: number,
	settings: Settings
): AttackPlan
	local time = math.max(0, windup)
	if time * settings.attackRateMax <= hitSeconds then
		local speed = settings.attackRateMax
		return { speed = speed, delaySeconds = 0, startAt = hitSeconds - time * speed }
	end
	local speed = math.max(settings.attackRateMin, hitSeconds / time)
	return { speed = speed, delaySeconds = math.max(0, time - hitSeconds / speed), startAt = 0 }
end

-- Erster KI-Takt, der mindestens seconds in der Zukunft liegt (der Server wirkt nur im Takt).
function MonsterVisualRules.atTick(seconds: number, tick: number): number
	return math.max(0, math.ceil(seconds / tick - TICK_EPSILON)) * tick
end

-- Der Basisschlag hat keine Vorwarnung. Damit „Hit“ trotzdem passt, wird er aus der Pause vorhergesagt.
-- Rückgabe: Sekunden bis zum Schlag, sobald der nächste Takt für die Ankündigung zu spät wäre; sonst nil.
function MonsterVisualRules.anticipate(
	sinceLastStrike: number,
	intervalSeconds: number,
	hitSeconds: number,
	tick: number
): number?
	local remaining = intervalSeconds - sinceLastStrike
	if remaining <= 0 then
		return nil
	end
	local untilStrike = MonsterVisualRules.atTick(remaining, tick)
	return if untilStrike - tick < hitSeconds then untilStrike else nil
end

-- Drehung um Y, mit der die Vorderseite des Modells (+Z, D-0031) in die Richtung zeigt; nil ohne Richtung.
function MonsterVisualRules.yawFor(direction: Vector3): number?
	if Vector3.new(direction.X, 0, direction.Z).Magnitude < 1e-3 then
		return nil
	end
	return math.atan2(direction.X, direction.Z)
end

-- Dreht von current nach goal auf dem kurzen Weg, höchstens maxStep (Bogenmaß).
function MonsterVisualRules.turn(current: number, goal: number, maxStep: number): number
	local delta = (goal - current + math.pi) % (math.pi * 2) - math.pi
	if math.abs(delta) <= maxStep then
		return goal
	end
	return current + math.sign(delta) * maxStep
end

return MonsterVisualRules

--!strict
-- Tests für ReplicatedStorage.Shared.MonsterVisualRules und data/world/monsterVisuals.json (T-0051d).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local MonsterVisualRules = require(ReplicatedStorage.Shared.MonsterVisualRules)

local tests: { [string]: () -> () } = {}

local BOSS_ID = "knorrmahd"
local TICK = 0.25

local function data(folder: string, name: string): any
	return require((ReplicatedStorage.Data :: any)[folder][name]) :: any
end

local function loaded(): MonsterVisualRules.Config
	local config, message = MonsterVisualRules.load(data("world", "monsterVisuals"))
	return assert(config, message)
end

tests["Daten: jede Wald-Art hat Modell und vier Asset-IDs"] = function()
	local config = loaded()
	local species: { [string]: boolean } = {}
	for id in data("balance", "forestMonsters").monsters do
		species[id] = true
	end
	for _, layer in data("world", "layerMonsters").layers do
		for _, zone in layer.zones do
			for _, id in zone.species do
				species[id] = true
			end
		end
		for _, id in layer.hortSpecies do
			species[id] = true
		end
	end
	local seen: { [number]: string } = {}
	for id in species do
		local visual = config.visuals[id]
		assert(visual, "kein Eintrag für " .. id)
		for _, name in MonsterVisualRules.CLIPS do
			local assetId = visual.clips[name].id
			assert(assetId, string.format("%s.%s ohne Asset-ID", id, name))
			Expect.isNil(seen[assetId], string.format("ID doppelt: %s.%s", id, name))
			seen[assetId] = id
		end
	end
end

tests["Daten: Knorrmahd hat Modell und fünf Clips, IDs dürfen fehlen"] = function()
	local visual = loaded().visuals[BOSS_ID]
	assert(visual, "kein Eintrag")
	for _, name in MonsterVisualRules.CLIPS do
		Expect.truthy(visual.clips[name], name)
	end
	local phase = visual.clips[MonsterVisualRules.PHASE_CLIP]
	assert(phase, "phasenwechsel")
	local invulnerable = data("balance", "bosses").profiles[BOSS_ID].phaseChange.invulnerableSeconds
	Expect.near(phase.lengthSeconds, invulnerable, 0.01, "Clip so lang wie die Unverwundbarkeit")
end

tests["Daten: zu jedem Eintrag liegt ein Kit-Modell mit Mesh und Animator"] = function()
	local folder = (ReplicatedStorage :: any).Kit.enemies
	for id, visual in loaded().visuals do
		local template = folder:FindFirstChild(visual.model)
		assert(template and template:IsA("Model"), "Kit-Modell fehlt: " .. id)
		Expect.truthy(template:FindFirstChildWhichIsA("MeshPart", true), id .. ": MeshPart")
		Expect.truthy(template:FindFirstChildWhichIsA("Animator", true), id .. ": Animator")
	end
end

tests["load: Fehler in den Daten werden benannt"] = function()
	local function broken(change: (raw: any) -> ()): string?
		local raw: any = {
			settings = data("world", "monsterVisuals").settings,
			monsters = {
				wolf = {
					model = "Wolf",
					scale = 1,
					clips = {
						idle = { lengthSeconds = 1 },
						laufen = { lengthSeconds = 1, studsPerSecond = 10 },
						angreifen = { lengthSeconds = 1, hitSeconds = 0.5 },
						sterben = { lengthSeconds = 1 },
					},
				},
			},
		}
		change(raw)
		local _, message = MonsterVisualRules.load(raw)
		return message
	end
	Expect.isNil(broken(function() end), "ohne IDs gültig")
	Expect.contains(
		broken(function(raw)
			raw.monsters.wolf.clips.sterben = nil
		end),
		"Clip sterben fehlt"
	)
	Expect.contains(
		broken(function(raw)
			raw.monsters.wolf.clips.angreifen.hitSeconds = 2
		end),
		"hitSeconds"
	)
	Expect.contains(
		broken(function(raw)
			raw.monsters.wolf.clips.idle.id = 1.5
		end),
		"Asset-ID"
	)
	Expect.contains(
		broken(function(raw)
			raw.settings = {}
		end),
		"settings."
	)
end

tests["baseClip: laufen bei Bewegung, sonst idle; fehlende IDs fallen aus"] = function()
	local config = loaded()
	local wolf = config.visuals.grauwolf
	Expect.equal(MonsterVisualRules.baseClip(wolf, true), "laufen")
	Expect.equal(MonsterVisualRules.baseClip(wolf, false), "idle")
	local clip: MonsterVisualRules.Clip = { lengthSeconds = 1 }
	local bare: MonsterVisualRules.Visual = {
		model = "X",
		scale = 1,
		clips = { idle = clip, laufen = clip, angreifen = clip, sterben = clip },
	}
	Expect.isNil(MonsterVisualRules.baseClip(bare, true), "ohne IDs kein Clip")
	Expect.equal(#MonsterVisualRules.missingClips(bare), 4)
	Expect.equal(MonsterVisualRules.corpseSeconds(bare, config.settings), 0, "keine Leiche")
	bare.clips.idle = { id = 1, lengthSeconds = 1 }
	Expect.equal(MonsterVisualRules.baseClip(bare, true), "idle", "Ersatz für laufen")
end

tests["Leiche: Clip-Länge plus Haltezeit"] = function()
	local config = loaded()
	Expect.near(
		MonsterVisualRules.corpseSeconds(config.visuals.grauwolf, config.settings),
		config.visuals.grauwolf.clips.sterben.lengthSeconds + config.settings.corpseHoldSeconds,
		1e-6
	)
end

tests["Bewegung: zwei Schwellen, Versetzen zählt nicht"] = function()
	local settings = loaded().settings
	local between = (settings.moveStartStudsPerSecond + settings.moveStopStudsPerSecond) / 2
	Expect.equal(MonsterVisualRules.isMoving(between, false, settings), false, "steht weiter")
	Expect.equal(MonsterVisualRules.isMoving(between, true, settings), true, "läuft weiter")
	Expect.near(MonsterVisualRules.speedOf(Vector3.new(3, 9, 4), 0.5, settings), 10, 1e-4)
	Expect.equal(MonsterVisualRules.speedOf(Vector3.new(14, 0, 0), 0.1, settings), 0, "Sprung")
	Expect.equal(MonsterVisualRules.speedOf(Vector3.new(1, 0, 0), 0, settings), 0, "ohne Zeit")
end

tests["walkRate: folgt der Geschwindigkeit in Grenzen"] = function()
	local settings = loaded().settings
	local clip: MonsterVisualRules.Clip = { lengthSeconds = 1, studsPerSecond = 10 }
	Expect.near(MonsterVisualRules.walkRate(clip, 10, settings), 1, 1e-6)
	Expect.near(MonsterVisualRules.walkRate(clip, 7, settings), 0.7, 1e-6, "verlangsamt")
	Expect.equal(MonsterVisualRules.walkRate(clip, 0.1, settings), settings.walkRateMin)
	Expect.equal(MonsterVisualRules.walkRate(clip, 40, settings), settings.walkRateMax, "Ansturm")
end

tests["attackPlan: Hit fällt für jede Art und Vorwarnzeit auf den Schadenszeitpunkt"] = function()
	local config = loaded()
	for id, visual in config.visuals do
		local hit = visual.clips.angreifen.hitSeconds :: number
		for _, windup in { 0, 0.1, 0.25, 0.6, 0.8, 1, 1.25, 1.5, 3 } do
			local plan = MonsterVisualRules.attackPlan(hit, windup, config.settings)
			local label = string.format("%s, %.2f s", id, windup)
			Expect.near(plan.delaySeconds + (hit - plan.startAt) / plan.speed, windup, 1e-6, label)
			Expect.truthy(plan.startAt >= 0 and plan.delaySeconds >= 0, label .. ": Grenzen")
			Expect.truthy(
				plan.speed >= config.settings.attackRateMin
					and plan.speed <= config.settings.attackRateMax,
				label .. ": Tempo"
			)
		end
	end
end

tests["atTick: Wirkung im ersten Takt nach Ablauf"] = function()
	Expect.near(MonsterVisualRules.atTick(0.6, TICK), 0.75, 1e-6)
	Expect.near(MonsterVisualRules.atTick(1, TICK), 1, 1e-6, "genau vier Takte")
	Expect.near(MonsterVisualRules.atTick(0, TICK), 0, 1e-6)
end

tests["anticipate: rechtzeitig und nicht zu früh"] = function()
	-- Pause 1,5 s, Treffer 0,33 s nach Clip-Beginn.
	Expect.isNil(MonsterVisualRules.anticipate(0.75, 1.5, 0.33, TICK), "0,75 s vorher: noch Zeit")
	local seconds = MonsterVisualRules.anticipate(1, 1.5, 0.33, TICK)
	assert(seconds, "0,5 s vorher: jetzt ankündigen")
	Expect.near(seconds, 0.5, 1e-6)
	Expect.isNil(MonsterVisualRules.anticipate(1.5, 1.5, 0.33, TICK), "Schlag ist schon fällig")
end

tests["yawFor: die Vorderseite +Z zeigt in die Richtung"] = function()
	for _, direction in
		{
			Vector3.new(0, 0, 1),
			Vector3.new(0, 0, -1),
			Vector3.new(1, 0, 0),
			Vector3.new(-0.6, 0, 0.8),
		}
	do
		local yaw = MonsterVisualRules.yawFor(direction)
		assert(yaw, "Richtung")
		local front = CFrame.Angles(0, yaw, 0):VectorToWorldSpace(Vector3.new(0, 0, 1))
		Expect.near((front - direction).Magnitude, 0, 1e-4, tostring(direction))
	end
	Expect.isNil(MonsterVisualRules.yawFor(Vector3.new(0, 5, 0)), "senkrecht")
end

tests["turn: kurzer Weg, höchstens ein Schritt"] = function()
	Expect.near(MonsterVisualRules.turn(0, 1, 0.25), 0.25, 1e-6)
	Expect.near(MonsterVisualRules.turn(0, 0.1, 0.25), 0.1, 1e-6, "Ziel erreicht")
	local across = MonsterVisualRules.turn(math.rad(170), math.rad(-170), math.rad(5))
	Expect.near(math.deg(across), 175, 1e-3, "über 180 Grad hinweg")
end

tests["detail: Sichtweiten mit Hysterese"] = function()
	local settings = loaded().settings
	local animate = settings.animateWithinStuds
	local show = settings.showWithinStuds
	Expect.equal(MonsterVisualRules.detail(animate - 1, "none", settings), "animated")
	Expect.equal(MonsterVisualRules.detail(animate + 1, "still", settings), "still")
	Expect.equal(MonsterVisualRules.detail(animate + 1, "animated", settings), "animated")
	Expect.equal(MonsterVisualRules.detail(show + 1, "none", settings), "none")
	Expect.equal(MonsterVisualRules.detail(show + 1, "still", settings), "still")
	Expect.equal(MonsterVisualRules.detail(show + 100, "still", settings), "none")
end

return tests

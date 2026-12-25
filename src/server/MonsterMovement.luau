--!strict
-- MonsterMovement: Roblox-Anbindung der Gegner-Wege (T-0062). Geradeaus (MoveTo), solange der Weg frei ist;
-- sonst sucht PathfindingService einen Weg (sparsam: Abkühlzeit je Gegner, Obergrenze je Server) und der
-- Gegner springt an Kanten. Regeln: Shared.PathRules; ruhendes Umherstreifen: Shared.RoamRules.

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local PathRules = require(ReplicatedStorage.Shared.PathRules)
local RoamRules = require(ReplicatedStorage.Shared.RoamRules)
local MonsterTypes = require(script.Parent.MonsterTypes)

type Monster = MonsterTypes.Monster

local LOG_PREFIX = "[MonsterMovement]"
local AIRBORNE_STUDS = 0.5 -- so viel höher: der Sprung hat abgehoben
local LIFTOFF_SECONDS = 0.2 -- erst danach wird nachgeholfen

local MonsterMovement = {}

local pathing: PathRules.Config? = nil
local wander: RoamRules.Config? = nil
local monsterFolder: Instance? = nil
local active = 0 -- laufende Wegsuchen auf diesem Server
local random = Random.new()

local function getPathing(): PathRules.Config
	return assert(pathing, "MonsterMovement.start wurde nicht aufgerufen")
end

local function getWander(): RoamRules.Config
	return assert(wander, "MonsterMovement.start wurde nicht aufgerufen")
end

-- Prüft encounters.movement. Fehlerhafte Daten brechen den Serverstart ab.
function MonsterMovement.start(raw: any, folder: Instance): ()
	local loadedPathing, pathError = PathRules.load(if raw then raw.pathing else nil)
	if loadedPathing == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(pathError)), 0)
	end
	local loadedWander, wanderError = RoamRules.load(if raw then raw.wander else nil)
	if loadedWander == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(wanderError)), 0)
	end
	pathing = loadedPathing
	wander = loadedWander
	monsterFolder = folder
end

-- Sprungfähigkeit der Figur; Bosse springen nicht (sie bleiben in der Arena).
function MonsterMovement.setup(humanoid: Humanoid, boss: boolean): ()
	humanoid.UseJumpPower = false
	humanoid.JumpHeight = if boss then 0 else getPathing().jumpHeightStuds
end

local function feetOf(monster: Monster): Vector3
	return monster.root.Position - Vector3.new(0, monster.root.Size.Y / 2, 0)
end

-- Versperrt etwas (Wand, Stufe, Stamm) den geraden Weg oder liegt das Ziel höher als eine Schwelle?
function MonsterMovement.blocked(monster: Monster, goal: Vector3): boolean
	local config = getPathing()
	local feet = feetOf(monster)
	local delta = goal - monster.root.Position
	local flat = Vector3.new(delta.X, 0, delta.Z)
	local distance = flat.Magnitude
	if distance < 1e-3 then
		return false
	end
	if delta.Y > config.jumpRiseStuds and distance <= config.probeLengthStuds then
		return true
	end
	local excluded: { Instance } = {}
	if monsterFolder then
		table.insert(excluded, monsterFolder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(excluded, player.Character)
		end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excluded
	params.RespectCanCollide = true
	local direction = flat.Unit
	local side = Vector3.new(-direction.Z, 0, direction.X) * (monster.root.Size.X / 2)
	local origin = feet + Vector3.new(0, config.probeHeightStuds, 0)
	local ray = direction * math.min(distance, config.probeLengthStuds)
	return Workspace:Raycast(origin + side, ray, params) ~= nil
		or Workspace:Raycast(origin - side, ray, params) ~= nil
end

local function compute(monster: Monster, goal: Vector3, now: number)
	local config = getPathing()
	local nav = monster.nav
	nav.computing = true
	nav.requestedAt = now
	nav.goal = goal
	local token = nav.token
	local start = monster.root.Position
	active += 1
	task.spawn(function()
		local ok, result = pcall(function(): { PathWaypoint }?
			local path = PathfindingService:CreatePath({
				AgentRadius = monster.root.Size.X / 2,
				AgentHeight = monster.root.Size.Y,
				AgentCanJump = true,
				AgentCanClimb = false,
				WaypointSpacing = config.waypointSpacingStuds,
			})
			path:ComputeAsync(start, goal)
			return if path.Status == Enum.PathStatus.Success then path:GetWaypoints() else nil
		end)
		active -= 1
		nav.computing = false
		if nav.token ~= token or not monster.alive then
			return
		end
		if not ok then
			warn(string.format("%s Wegsuche: %s", LOG_PREFIX, tostring(result)))
		end
		local found = if ok then result :: { PathWaypoint }? else nil
		if found == nil then
			nav.noPathSince = nav.noPathSince or now
			nav.waypoints = nil
			return
		end
		local waypoints: { PathRules.Waypoint } = {}
		for _, waypoint in found do
			table.insert(waypoints, {
				position = waypoint.Position,
				jump = waypoint.Action == Enum.PathWaypointAction.Jump,
			})
		end
		nav.noPathSince = nil
		nav.waypoints = waypoints
		nav.index = 2 -- der erste Punkt ist der eigene Standort
		local first = PathRules.waypoint(config, nav, feetOf(monster))
		if first then
			monster.humanoid:MoveTo(first.position)
		end
	end)
end

-- Hebt ein Sprung nicht ab (Figur ohne Beine), gibt der nächste Takt die Geschwindigkeit selbst.
local function assistJump(monster: Monster)
	local nav = monster.nav
	local fromY = nav.jumpFromY
	if fromY == nil or os.clock() - nav.jumpAt < LIFTOFF_SECONDS then
		return
	end
	nav.jumpFromY = nil
	if monster.root.Position.Y >= fromY + AIRBORNE_STUDS then
		return
	end
	local velocity = monster.root.AssemblyLinearVelocity
	local up =
		PathRules.jumpVelocity(nav.jumpRise + getPathing().jumpClearanceStuds, Workspace.Gravity)
	monster.humanoid:ChangeState(Enum.HumanoidStateType.Jumping)
	monster.root.AssemblyLinearVelocity = Vector3.new(velocity.X, up, velocity.Z)
end

local function follow(monster: Monster, now: number): boolean
	local config = getPathing()
	local nav = monster.nav
	local feet = feetOf(monster)
	local point = PathRules.waypoint(config, nav, feet)
	if point == nil then
		return false
	end
	assistJump(monster)
	if PathRules.needsJump(config, nav, point, feet, now) then
		nav.jumpAt = now
		nav.jumpFromY = monster.root.Position.Y
		nav.jumpRise = math.max(config.jumpRiseStuds, point.position.Y - feet.Y)
		monster.humanoid.Jump = true
	end
	monster.humanoid:MoveTo(point.position)
	return true
end

-- Ein Takt Richtung goal. false: seit limit Sekunden kein Weg oder Fortschritt (Aufrufer bricht ab).
function MonsterMovement.moveTo(
	monster: Monster,
	goal: Vector3,
	limit: number,
	now: number
): boolean
	local config = getPathing()
	local nav = monster.nav
	if monster.humanoid.WalkSpeed <= 0 then
		PathRules.hold(nav) -- festgehalten: zählt nicht als Feststecken
		return true
	end
	PathRules.observe(config, nav, monster.root.Position, now)
	if PathRules.shouldGiveUp(nav, now, limit) then
		return false
	end
	local blocked = MonsterMovement.blocked(monster, goal)
	if PathRules.dropsPath(nav, blocked) then
		nav.noPathSince = nil
		if nav.waypoints ~= nil or nav.computing then
			nav.waypoints = nil
			nav.token += 1
		end
	elseif PathRules.wantsPath(config, nav, goal, blocked, now, active) then
		nav.forced = not blocked
		compute(monster, goal, now)
	end
	if not follow(monster, now) then
		monster.humanoid:MoveTo(goal)
	end
	return true
end

-- Am Wegpunkt angekommen gleich zum nächsten (sonst stockt der Gegner bis zum nächsten Takt).
function MonsterMovement.watch(monster: Monster): ()
	monster.humanoid.MoveToFinished:Connect(function(reached: boolean)
		if reached and monster.alive and monster.nav.waypoints ~= nil then
			follow(monster, os.clock())
		end
	end)
end

-- Gegner steht oder wird anders bewegt (Angriff, Zauber, Flucht).
function MonsterMovement.hold(monster: Monster): ()
	PathRules.hold(monster.nav)
end

-- Ruhender Gegner: ab und zu ein paar Schritte um den Heimatpunkt.
function MonsterMovement.roam(
	monster: Monster,
	groundHeight: (number, number) -> number,
	now: number
): ()
	local config = getWander()
	local target = monster.roamTarget
	local arrived = target ~= nil
		and (Vector3.new(target.X, monster.root.Position.Y, target.Z) - monster.root.Position).Magnitude
			<= getPathing().waypointReachStuds
	local action = RoamRules.step(config, monster.roam, arrived, now, random:NextNumber())
	if action == "stop" then
		monster.roamTarget = nil
		monster.humanoid:MoveTo(monster.root.Position)
	elseif action == "start" then
		local point =
			RoamRules.point(config, monster.home, random:NextNumber(), random:NextNumber())
		local homeGround = monster.home.Y - monster.root.Size.Y / 2
		if
			math.abs(groundHeight(point.X, point.Z) - homeGround) <= config.groundToleranceStuds
			and not MonsterMovement.blocked(monster, point)
		then
			monster.roamTarget = point
			monster.humanoid:MoveTo(point)
		else
			RoamRules.stop(monster.roam)
		end
	end
end

function MonsterMovement.stopRoaming(monster: Monster): ()
	RoamRules.stop(monster.roam)
	monster.roamTarget = nil
end

-- Lauftempo-Faktor (langsam beim Umherstreifen).
function MonsterMovement.speedFactor(monster: Monster): number
	return if monster.roamTarget then getWander().speedFactor else 1
end

return MonsterMovement

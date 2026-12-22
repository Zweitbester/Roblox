--!strict
-- MonsterViews: stellt auf jeden Gegner (Workspace.Monsters) das Modell aus Kit.enemies und spielt die
-- Animationen (T-0051d). Alles läuft auf dem Client: keine Bones und Spuren im Netz, nur in Sichtweite.
-- Der Server sagt über Attribute, was zu sehen sein soll (Server.MonsterView); entschieden wird hier nichts.
-- Das Modell ist verankert und folgt dem unsichtbaren Wurzelteil je Bild; die Vorderseite (+Z, D-0031) zeigt in
-- Laufrichtung, im Stand zum Ziel. Regeln: Shared.MonsterVisualRules; Werte: data/world/monsterVisuals.json.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local MonsterVisualRules = require(ReplicatedStorage.Shared.MonsterVisualRules)

local MONSTER_FOLDER_NAME = "Monsters"
local VIEW_FOLDER_NAME = "MonsterVisuals"
local ID_ATTRIBUTE = "CombatId"
local HIT_ATTRIBUTE = "AttackHitAt"
local REVEAL_HIGHLIGHT_NAME = "RevealHighlight"
local BAR_NAME = "HealthBar"
local SCAN_SECONDS = 0.25 -- Sichtweite, neue Gegner, Aufdecken
local SAMPLE_SECONDS = 0.1 -- Messung der Bewegung
local MOVING_SAMPLES = 2 -- so viele Messungen in Folge gelten erst als Laufrichtung (Rückstoß dreht nicht)
local POSE_MARGIN_SECONDS = 0.08 -- Endpose kurz vor dem Clip-Ende anhalten
local STALE_HIT_SECONDS = 0.4 -- älter gemeldete Treffer spielt der Client nicht mehr nach
local GLIDE_FROM_STUDS = 2.5 -- größere Sprünge des Wurzelteils werden ausgeglichen ...
local GLIDE_TO_STUDS = 40 -- ... bis zu dieser Weite (weiter = versetzt)
local GLIDE_TIME = 0.06
local LABEL_TOP_MARGIN = 40 -- Bildpunkte: Abstand des Boss-Balkens zum oberen Bildrand
local LABEL_STEPS = 6

type Attack = {
	startAt: number, -- Serverzeit, zu der der Clip beginnt
	hitAt: number,
	speed: number,
	timePosition: number,
	state: string, -- waiting | windup | follow
}

type View = {
	source: Model,
	root: BasePart,
	visual: Model,
	mesh: BasePart,
	meshOffset: CFrame, -- Lage des Meshs zum Pivot des Modells
	footOffset: Vector3,
	animator: Animator,
	data: MonsterVisualRules.Visual,
	tracks: { [string]: AnimationTrack },
	detail: MonsterVisualRules.Detail,
	base: string?, -- laufender Grund-Clip
	attack: Attack?,
	holdAt: number?, -- os.clock(): Endpose des Sterbe-Clips anhalten
	dead: boolean,
	foot: Vector3,
	glide: Vector3,
	yaw: number,
	goalYaw: number,
	placed: boolean,
	samplePosition: Vector3,
	sampleAt: number,
	speed: number,
	moving: boolean,
	movingSamples: number,
	phase: number,
	aura: Highlight?,
	label: BillboardGui?, -- nur Boss
	labelHeight: number,
	connections: { RBXScriptConnection },
}

local MonsterViews = {}

local views: { [Model]: View } = {}
local animations: { [string]: Animation } = {}
local preloaded: { [string]: boolean } = {}
local viewFolder: Folder? = nil
local config: MonsterVisualRules.Config? = nil

local function getConfig(): MonsterVisualRules.Config
	return assert(config, "MonsterViews.start wurde nicht aufgerufen")
end

local function animationOf(id: number): Animation
	local contentId = string.format("rbxassetid://%.0f", id)
	local animation = animations[contentId]
	if animation == nil then
		animation = Instance.new("Animation")
		animation.AnimationId = contentId
		animations[contentId] = animation
	end
	return animation
end

-- Lädt die Clips einer Art einmal vor, damit der erste Angriff nicht zu spät kommt.
local function preload(monsterId: string, data: MonsterVisualRules.Visual)
	if preloaded[monsterId] then
		return
	end
	preloaded[monsterId] = true
	local list: { Instance } = {}
	for _, clip in data.clips do
		if clip.id ~= nil then
			table.insert(list, animationOf(clip.id))
		end
	end
	if #list > 0 then
		task.spawn(function()
			ContentProvider:PreloadAsync(list)
		end)
	end
end

-- Spur eines Clips (erst bei Bedarf geladen); nil ohne Asset-ID.
local function trackOf(view: View, name: string): AnimationTrack?
	local track = view.tracks[name]
	if track ~= nil then
		return track
	end
	local clip = view.data.clips[name]
	if clip == nil or clip.id == nil then
		return nil
	end
	track = view.animator:LoadAnimation(animationOf(clip.id))
	view.tracks[name] = track
	return track
end

local function stopTracks(view: View, fade: number)
	for _, track in view.tracks do
		track:Stop(fade)
	end
	view.base = nil
	view.attack = nil
end

local function holdEndPose(view: View)
	local track = trackOf(view, "sterben")
	if track == nil then
		return
	end
	if not track.IsPlaying then
		track:Play(0, 1, 0)
	end
	track:AdjustSpeed(0)
	track.TimePosition = view.data.clips.sterben.lengthSeconds - POSE_MARGIN_SECONDS
end

-- Aussehen: Hinterhalt unsichtbar, aufgedeckt durchscheinend; Aura für Elite und Boss.
local function refreshLook(view: View)
	local settings = getConfig().settings
	local reveal = view.source:FindFirstChild(REVEAL_HIGHLIGHT_NAME)
	local hidden = view.source:GetAttribute("Hidden") == true
	local transparency = 0
	if hidden then
		transparency = if reveal then settings.revealedTransparency else 1
	end
	view.mesh.Transparency = transparency
	view.mesh.CanQuery = not hidden and not view.dead
	if reveal and reveal:IsA("Highlight") and reveal.Adornee ~= view.visual then
		reveal.Adornee = view.visual
	end

	local special = view.source:GetAttribute("Elite") == true
		or view.source:GetAttribute("Boss") == true
	local wanted = special
		and view.detail == "animated"
		and reveal == nil
		and not hidden
		and not view.dead
	local aura = view.aura
	if wanted and aura == nil then
		local color = settings.auraColor
		local created = Instance.new("Highlight")
		created.Name = "Aura"
		created.FillTransparency = 1
		created.OutlineColor = Color3.fromRGB(color[1], color[2], color[3])
		created.DepthMode = Enum.HighlightDepthMode.Occluded
		created.Adornee = view.visual
		created.Parent = view.visual
		view.aura = created
	elseif not wanted and aura ~= nil then
		aura:Destroy()
		view.aura = nil
	end
end

local function playDeath(view: View)
	stopTracks(view, getConfig().settings.fadeSeconds)
	view.dead = true
	view.visual:SetAttribute(ID_ATTRIBUTE, nil)
	refreshLook(view)
	if view.detail ~= "animated" then
		return
	end
	local track = trackOf(view, "sterben")
	if track then
		track:Play(getConfig().settings.fadeSeconds)
		view.holdAt = os.clock() + view.data.clips.sterben.lengthSeconds - POSE_MARGIN_SECONDS
	end
end

-- Neuer Trefferzeitpunkt vom Server (nil = Schlag fällt aus).
local function onHitAnnounced(view: View)
	local settings = getConfig().settings
	local hitAt = view.source:GetAttribute(HIT_ATTRIBUTE)
	local track = view.tracks.angreifen
	if type(hitAt) ~= "number" then
		if view.attack ~= nil and view.attack.state ~= "follow" then
			view.attack = nil
			if track then
				track:Stop(settings.fadeSeconds)
			end
		end
		return
	end
	local hitSeconds = view.data.clips.angreifen.hitSeconds
	if view.dead or view.detail ~= "animated" or hitSeconds == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if now - hitAt > STALE_HIT_SECONDS then
		return
	end
	local plan = MonsterVisualRules.attackPlan(hitSeconds, hitAt - now, settings)
	view.attack = {
		startAt = now + plan.delaySeconds,
		hitAt = hitAt,
		speed = plan.speed,
		timePosition = plan.startAt,
		state = "waiting",
	}
end

local function onPhaseChanged(view: View)
	local phase = view.source:GetAttribute("Phase")
	if type(phase) ~= "number" then
		return
	end
	local rises = phase > view.phase
	view.phase = phase
	if rises and not view.dead and view.detail == "animated" then
		local track = trackOf(view, MonsterVisualRules.PHASE_CLIP)
		if track then
			track:Play(getConfig().settings.fadeSeconds)
		end
	end
end

local function updateAttack(view: View)
	local attack = view.attack
	if attack == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	if attack.state == "waiting" and now >= attack.startAt then
		local track = trackOf(view, "angreifen")
		if track == nil then
			view.attack = nil
			return
		end
		track:Stop(0)
		track:Play(math.min(getConfig().settings.fadeSeconds, 0.1), 1, attack.speed)
		if attack.timePosition > 0 then
			track.TimePosition = attack.timePosition
		end
		attack.state = "windup"
	elseif attack.state == "windup" and now >= attack.hitAt then
		-- Ab dem Treffer läuft der Rest im normalen Tempo aus.
		local track = view.tracks.angreifen
		if track then
			track:AdjustSpeed(1)
		end
		attack.state = "follow"
	end
end

local function updateBase(view: View)
	local settings = getConfig().settings
	local wanted = MonsterVisualRules.baseClip(view.data, view.moving)
	if wanted ~= view.base then
		local old = if view.base then view.tracks[view.base] else nil
		if old then
			old:Stop(settings.fadeSeconds)
		end
		view.base = wanted
		local track = if wanted then trackOf(view, wanted) else nil
		if track then
			track:Play(settings.fadeSeconds)
		end
	end
	if wanted == "laufen" then
		local track = view.tracks.laufen
		if track then
			track:AdjustSpeed(
				MonsterVisualRules.walkRate(view.data.clips.laufen, view.speed, settings)
			)
		end
	end
end

local function targetPosition(view: View): Vector3?
	local userId = view.source:GetAttribute("Target")
	local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else nil
	local character = if player then player.Character else nil
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Bewegung messen, Grund-Clip und Blickrichtung wählen.
local function sample(view: View, now: number)
	local seconds = now - view.sampleAt
	if seconds < SAMPLE_SECONDS then
		return
	end
	local settings = getConfig().settings
	local position = view.root.Position
	local delta = position - view.samplePosition
	local measured = MonsterVisualRules.speedOf(delta, seconds, settings)
	view.samplePosition = position
	view.sampleAt = now
	view.speed = (view.speed + measured) / 2
	view.moving = MonsterVisualRules.isMoving(measured, view.moving, settings)
	view.movingSamples = if view.moving then view.movingSamples + 1 else 0

	local direction: Vector3? = nil
	if view.movingSamples >= MOVING_SAMPLES then
		direction = delta
	elseif view.movingSamples == 0 then
		local target = targetPosition(view)
		direction = if target then target - position else nil
	end
	local yaw = if direction then MonsterVisualRules.yawFor(direction) else nil
	if yaw then
		view.goalYaw = yaw
	end
	if view.detail == "animated" then
		updateBase(view)
	end
end

-- Balken des Bosses: über dem Kopf, im Nahkampf so weit tiefer, dass er im Bild bleibt.
local function fitLabel(view: View, camera: Camera)
	local label = view.label
	if label == nil then
		return
	end
	local low, high = view.root.Size.Y / 2, view.labelHeight
	local function fits(height: number): boolean
		local point = camera:WorldToViewportPoint(view.root.Position + Vector3.new(0, height, 0))
		return point.Z > 0 and point.Y >= LABEL_TOP_MARGIN
	end
	local height = high
	if not fits(high) then
		for _ = 1, LABEL_STEPS do
			local middle = (low + high) / 2
			if fits(middle) then
				low = middle
			else
				high = middle
			end
		end
		height = low
	end
	label.StudsOffsetWorldSpace = Vector3.new(0, height, 0)
end

local function removeView(view: View)
	views[view.source] = nil
	for _, connection in view.connections do
		connection:Disconnect()
	end
	for _, track in view.tracks do
		track:Stop(0)
		track:Destroy()
	end
	view.visual:Destroy()
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function createView(source: Model, root: BasePart): View?
	local monsterId = source:GetAttribute("MonsterId")
	local modelName = source:GetAttribute("Visual")
	local scale = source:GetAttribute("VisualScale")
	if type(monsterId) ~= "string" or type(modelName) ~= "string" or type(scale) ~= "number" then
		return nil -- Platzhalter
	end
	local data = getConfig().visuals[monsterId]
	local kit = ReplicatedStorage:FindFirstChild("Kit")
	local folder = if kit then kit:FindFirstChild("enemies") else nil
	local template = if folder then folder:FindFirstChild(modelName) else nil
	if data == nil or template == nil or not template:IsA("Model") then
		return nil
	end
	local visual = template:Clone()
	local mesh = visual:FindFirstChildWhichIsA("BasePart", true)
	local animator = visual:FindFirstChildWhichIsA("Animator", true)
	if mesh == nil or animator == nil then
		visual:Destroy()
		return nil
	end
	visual.Name = source.Name
	visual:ScaleTo(scale)
	mesh.Anchored = true
	mesh.CanCollide = false
	mesh.CanTouch = false
	-- Mausziel: Ein Klick auf das Modell zählt wie einer auf das Wurzelteil (nur ein Vorschlag des Clients).
	visual:SetAttribute(ID_ATTRIBUTE, source:GetAttribute(ID_ATTRIBUTE))

	local footOffset = Vector3.new(0, -root.Size.Y / 2, 0)
	local yaw = MonsterVisualRules.yawFor(root.CFrame.LookVector) or 0
	local phase = source:GetAttribute("Phase")
	local bar = source:FindFirstChild(BAR_NAME)
	local isBoss = source:GetAttribute("Boss") == true
	local label = if isBoss and bar and bar:IsA("BillboardGui") then bar else nil
	local view: View = {
		source = source,
		root = root,
		visual = visual,
		mesh = mesh,
		meshOffset = visual:GetPivot():ToObjectSpace(mesh.CFrame),
		footOffset = footOffset,
		animator = animator,
		data = data,
		tracks = {},
		detail = "still",
		base = nil,
		attack = nil,
		holdAt = nil,
		dead = source:GetAttribute("Died") == true,
		foot = root.Position + footOffset,
		glide = Vector3.zero,
		yaw = yaw,
		goalYaw = yaw,
		placed = false,
		samplePosition = root.Position,
		sampleAt = os.clock(),
		speed = 0,
		moving = false,
		movingSamples = 0,
		phase = if type(phase) == "number" then phase else 1,
		aura = nil,
		label = label,
		labelHeight = if label then label.StudsOffsetWorldSpace.Y else 0,
		connections = {},
	}
	mesh.CFrame = CFrame.new(view.foot) * CFrame.Angles(0, yaw, 0) * view.meshOffset
	refreshLook(view)
	visual.Parent = viewFolder
	view.connections = {
		source:GetAttributeChangedSignal(HIT_ATTRIBUTE):Connect(function()
			onHitAnnounced(view)
		end),
		source:GetAttributeChangedSignal("Hidden"):Connect(function()
			refreshLook(view)
		end),
		source:GetAttributeChangedSignal("Phase"):Connect(function()
			onPhaseChanged(view)
		end),
		source:GetAttributeChangedSignal("Died"):Connect(function()
			if source:GetAttribute("Died") == true and not view.dead then
				playDeath(view)
			end
		end),
	}
	views[source] = view
	preload(monsterId, data)
	return view
end

local function setDetail(view: View, detail: MonsterVisualRules.Detail)
	if detail == view.detail then
		return
	end
	view.detail = detail
	if detail == "animated" then
		if view.dead then
			holdEndPose(view)
		else
			updateBase(view)
			onHitAnnounced(view) -- laufende Vorwarnung noch mitnehmen
		end
	elseif not view.dead then
		stopTracks(view, 0)
	end
end

local function scan(folder: Instance)
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	local origin = camera.CFrame.Position
	local settings = getConfig().settings
	for _, source in folder:GetChildren() do
		if not source:IsA("Model") then
			continue
		end
		local view = views[source]
		local root = rootOf(source)
		if root == nil or (view and view.root ~= root) then
			-- Wurzelteil ausgeblendet (Streaming): Modell weg, beim nächsten Mal neu.
			if view then
				removeView(view)
			end
			continue
		end
		local current: MonsterVisualRules.Detail = if view then view.detail else "none"
		local distance = (root.Position - origin).Magnitude
		local detail = MonsterVisualRules.detail(distance, current, settings)
		if detail == "none" then
			if view then
				removeView(view)
			end
			continue
		end
		view = view or createView(source, root)
		if view then
			setDetail(view, detail)
			refreshLook(view)
		end
	end
end

-- Neue Lage eines Modells; nil, wenn sich nichts geändert hat.
local function place(view: View, dt: number): CFrame?
	local foot = view.root.Position + view.footOffset
	local jump = view.foot - foot
	local distance = jump.Magnitude
	if distance > GLIDE_FROM_STUDS and distance < GLIDE_TO_STUDS then
		view.glide += jump
	end
	local settings = getConfig().settings
	local yaw = if view.dead
		then view.yaw
		else MonsterVisualRules.turn(
			view.yaw,
			view.goalYaw,
			math.rad(settings.turnDegreesPerSecond) * dt
		)
	local gliding = view.glide ~= Vector3.zero
	if view.placed and not gliding and distance < 1e-3 and yaw == view.yaw then
		return nil
	end
	if gliding then
		view.glide *= math.exp(-dt / GLIDE_TIME)
		if view.glide.Magnitude < 0.02 then
			view.glide = Vector3.zero
		end
	end
	view.foot = foot
	view.yaw = yaw
	view.placed = true
	return CFrame.new(foot + view.glide) * CFrame.Angles(0, yaw, 0) * view.meshOffset
end

local function onFrame(dt: number)
	local now = os.clock()
	local camera = Workspace.CurrentCamera
	local parts: { BasePart } = {}
	local frames: { CFrame } = {}
	for _, view in views do
		if not view.dead then
			sample(view, now)
			updateAttack(view)
			if camera then
				fitLabel(view, camera)
			end
		elseif view.holdAt and now >= view.holdAt then
			view.holdAt = nil
			holdEndPose(view)
		end
		local frame = place(view, dt)
		if frame then
			table.insert(parts, view.mesh)
			table.insert(frames, frame)
		end
	end
	if #parts > 0 then
		Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end
end

-- Lädt die Daten und startet die Anzeige. Einmal aus MonsterVisuals.client aufrufen.
function MonsterViews.start(): ()
	assert(config == nil, "MonsterViews.start wurde zweimal aufgerufen")
	local module = ReplicatedStorage:WaitForChild("Data")
		:WaitForChild("world")
		:WaitForChild("monsterVisuals") :: ModuleScript
	local loaded = MonsterVisualRules.load(require(module) :: any)
	if loaded == nil then
		return -- Der Server hat schon gewarnt und zeigt Platzhalter.
	end
	config = loaded
	local created = Instance.new("Folder")
	created.Name = VIEW_FOLDER_NAME
	created.Parent = Workspace
	viewFolder = created

	local folder = Workspace:WaitForChild(MONSTER_FOLDER_NAME)
	folder.ChildRemoved:Connect(function(child: Instance)
		local view = views[child :: Model]
		if view then
			removeView(view)
		end
	end)
	RunService.PreRender:Connect(onFrame)
	while true do
		scan(folder)
		task.wait(SCAN_SECONDS)
	end
end

return MonsterViews

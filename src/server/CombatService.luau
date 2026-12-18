--!strict
-- CombatService: Kampf-Kern auf dem Server (T-0018). Der Client schickt nur die Absicht „Basisangriff auf
-- Ziel“ (AttackIntent). Der Server prüft Charakter, Abklingzeit, Reichweite und Sichtlinie, würfelt Treffer
-- und Krit, zieht Leben ab und vergibt über CharacterService die Erfahrung. Dazu: Platzhalter-Gegner
-- (Übungspuppen, Werte aus data/balance/combat.json) mit Zustandsautomat (MonsterAI) und Server-Physik.
-- Regeln liegen in ReplicatedStorage.Shared.CombatRules/MonsterAI/CombatTargeting (getestet);
-- dieses Modul ist die dünne Roblox-Anbindung. Details: design/tech/architecture.md, Abschnitt „Kampf“.
--
-- Juice-Hooks: CombatService.onEvent(listener) meldet HitLanded, TargetDied, PlayerHurt, PlayerDied,
-- LevelUp, AttackRejected an Effekte, Sound und UI; zusätzlich geht jedes Ereignis als CombatFeedback
-- an den betroffenen Client.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local MonsterAI = require(ReplicatedStorage.Shared.MonsterAI)
local CharacterService = require(script.Parent.CharacterService)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[CombatService]"
local MONSTER_FOLDER_NAME = "Monsters"
local LEVEL_FOLDER_NAME = "Level"
local LEVEL_WAIT_SECONDS = 10
local RAY_START_HEIGHT = 100
local RAY_LENGTH = 300
local ATTACK_RANGE_ATTRIBUTE = "AttackRange" -- am Player: Reichweite für die Zielhilfe des Clients
local ID_ATTRIBUTE = "CombatId"
local ELITE_COLOR = Color3.fromRGB(214, 168, 46)
local NORMAL_COLOR = Color3.fromRGB(150, 150, 160)
local BAR_BACK_COLOR = Color3.fromRGB(30, 30, 30)
local BAR_FILL_COLOR = Color3.fromRGB(200, 60, 60)
local BAR_SIZE = Vector2.new(4, 0.5)
local ELITE_SCALE = 1.25
local NAME_KEY = "Combat.DummyName"

type Monster = {
	id: number,
	spawn: CombatRules.DummySpawn,
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	barFill: Frame,
	level: number,
	elite: boolean,
	hp: number,
	maxHp: number,
	home: Vector3,
	state: MonsterAI.State,
	target: Player?,
	provoked: boolean,
	lastStrikeAt: number?,
	alive: boolean,
}

type Listener = (eventName: string, data: { [string]: any }) -> ()

local CombatService = {}

local rules: CharacterRules.Rules? = nil
local combat: CombatRules.Config? = nil
local started = false
local random = Random.new()
local nextId = 1
local monstersById: { [number]: Monster } = {}
local monsterFolder: Folder? = nil
local lastAttackAt: { [Player]: number } = {}
local syncedMaxHp: { [Player]: number } = {}
local listeners: { Listener } = {}

local function balanceModule(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getRules(): CharacterRules.Rules
	return assert(rules, "CombatService.start wurde nicht aufgerufen")
end

local function getCombat(): CombatRules.Config
	return assert(combat, "CombatService.start wurde nicht aufgerufen")
end

-- Meldet ein Ereignis an alle Hook-Nutzer (Fehler eines Nutzers stören den Kampf nie).
local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

-- Registriert einen Hook (Effekte, Sound, UI). listener(eventName, data); data enthält je nach Ereignis
-- player, targetId, amount, outcome, position.
function CombatService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function feedback(
	player: Player,
	eventName: string,
	targetId: number,
	amount: number,
	outcome: string
)
	RemoteGateway.fireClient("CombatFeedback", player, eventName, targetId, amount, outcome)
end

-- Lebender Avatar eines Spielers: (Figur, Wurzelteil, Humanoid) oder nil.
local function avatarOf(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- Gleicht Lebenspunkte und Reichweite am Spieler mit dem Charakter ab (billig, wird im Takt aufgerufen).
-- Neue Maximalwerte (Erstellung, Aufstieg) gelten sofort; bei der ersten Anwendung ist die Figur voll.
local function syncPlayer(player: Player)
	local character = CharacterService.get(player)
	local _, _, humanoid = avatarOf(player)
	if character == nil or humanoid == nil then
		return
	end
	local summary = CharacterRules.summary(getRules(), character)
	if syncedMaxHp[player] ~= summary.hp then
		local first = syncedMaxHp[player] == nil
		syncedMaxHp[player] = summary.hp
		humanoid.MaxHealth = summary.hp
		if first then
			humanoid.Health = summary.hp
		end
	end
	local classStats = ClassRules.stats(getRules().classes, character.startClass)
	if classStats then
		local range = CombatRules.attackRange(getCombat(), classStats.primaryAttribute)
		if range and player:GetAttribute(ATTACK_RANGE_ATTRIBUTE) ~= range then
			player:SetAttribute(ATTACK_RANGE_ATTRIBUTE, range)
		end
	end
end

-- Heilt den Spieler voll (nach Stufenaufstieg).
local function healFull(player: Player)
	local _, _, humanoid = avatarOf(player)
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function groundHeight(x: number, z: number): number
	local level = Workspace:FindFirstChild(LEVEL_FOLDER_NAME)
	if level == nil then
		return 0
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	local hit = Workspace:Raycast(
		Vector3.new(x, RAY_START_HEIGHT, z),
		Vector3.new(0, -RAY_LENGTH, 0),
		params
	)
	return if hit then hit.Position.Y else 0
end

-- Sichtlinie von a nach b: frei, wenn das Level (Wände) nichts dazwischen hat.
local function hasLineOfSight(from: Vector3, to: Vector3): boolean
	local level = Workspace:FindFirstChild(LEVEL_FOLDER_NAME)
	if level == nil then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	return Workspace:Raycast(from, to - from, params) == nil
end

local function updateBar(monster: Monster)
	local fraction = math.clamp(monster.hp / monster.maxHp, 0, 1)
	monster.barFill.Size = UDim2.fromScale(fraction, 1)
end

local function buildModel(
	def: CombatRules.DummySpawn,
	id: number
): (Model, BasePart, Humanoid, Frame)
	local m = getCombat().monster
	local scale = if def.elite then ELITE_SCALE else 1

	local model = Instance.new("Model")
	model.Name = string.format("Dummy_%d", id)
	model:SetAttribute(ID_ATTRIBUTE, id)
	model:SetAttribute("Level", def.level)
	model:SetAttribute("Elite", def.elite)
	model:SetAttribute("NameKey", NAME_KEY)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(m.bodyWidth * scale, m.bodyHeight * scale, m.bodyWidth * scale)
	root.Color = if def.elite then ELITE_COLOR else NORMAL_COLOR
	root.Material = Enum.Material.SmoothPlastic
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model

	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.HipHeight = 0
	humanoid.WalkSpeed = m.moveSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.Parent = model

	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	gui.Size = UDim2.fromOffset(60, 8)
	gui.StudsOffsetWorldSpace = Vector3.new(0, m.bodyHeight * scale / 2 + BAR_SIZE.Y + 1, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = root
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = BAR_BACK_COLOR
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = BAR_FILL_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = model

	model.PrimaryPart = root
	return model, root, humanoid, fill
end

local function spawnMonster(def: CombatRules.DummySpawn)
	local folder = monsterFolder
	if folder == nil then
		return
	end
	local derived = getRules().derived
	local id = nextId
	nextId += 1
	local model, root, humanoid, fill = buildModel(def, id)
	local groundY = groundHeight(def.x, def.z)
	local home = Vector3.new(def.x, groundY + root.Size.Y / 2, def.z)
	model:PivotTo(CFrame.new(home))
	local maxHp = DerivedStats.monsterHp(derived, def.level, def.elite)
	local monster: Monster = {
		id = id,
		spawn = def,
		model = model,
		root = root,
		humanoid = humanoid,
		barFill = fill,
		level = def.level,
		elite = def.elite,
		hp = maxHp,
		maxHp = maxHp,
		home = home,
		state = "idle",
		target = nil,
		provoked = false,
		lastStrikeAt = nil,
		alive = true,
	}
	monstersById[id] = monster
	model.Parent = folder
	-- Der Server rechnet die Physik des Gegners selbst (kein Client-Besitzer).
	root:SetNetworkOwner(nil)
end

local function scheduleRespawn(def: CombatRules.DummySpawn)
	task.delay(getCombat().monster.respawnSeconds, function()
		spawnMonster(def)
	end)
end

local function killMonster(monster: Monster, killer: Player?)
	if not monster.alive then
		return
	end
	monster.alive = false
	monstersById[monster.id] = nil
	local position = monster.root.Position
	emit("TargetDied", { targetId = monster.id, player = killer, position = position })
	if killer then
		feedback(killer, "TargetDied", monster.id, 0, "")
		local character = CharacterService.get(killer)
		if character then
			local xp = CombatRules.monsterXp(
				getRules().progression,
				getCombat(),
				character.level,
				monster.level,
				monster.elite
			)
			local result = CharacterService.grantXp(killer, xp)
			if result and result.levelsGained > 0 then
				healFull(killer)
				emit("LevelUp", { player = killer, level = result.character.level })
			end
		end
	end
	monster.model:Destroy()
	scheduleRespawn(monster.spawn)
end

local function damageMonster(monster: Monster, damage: number, attacker: Player)
	monster.hp = math.max(0, monster.hp - damage)
	monster.target = attacker
	monster.provoked = true
	updateBar(monster)
	if monster.hp <= 0 then
		killMonster(monster, attacker)
	end
end

-- Verarbeitet die Absicht „Basisangriff auf Ziel“. Alles Wichtige entscheidet der Server.
local function onAttackIntent(player: Player, ...: any)
	local targetId: number = ...
	local now = os.clock()
	local character = CharacterService.get(player)
	if character == nil then
		return
	end
	syncPlayer(player)
	local _, root, humanoid = avatarOf(player)
	local monster = monstersById[targetId]
	local attacker, range = CombatRules.playerAttacker(getRules(), getCombat(), character)

	local distance: number? = nil
	if monster and monster.alive and root then
		distance = math.max(
			0,
			(root.Position - monster.root.Position).Magnitude - getCombat().monster.bodyRadius
		)
	end
	local ok, code = CombatRules.checkAttack(getCombat(), {
		attackerAlive = humanoid ~= nil,
		targetExists = monster ~= nil,
		targetAlive = monster ~= nil and monster.alive,
		distance = distance,
		range = range,
		now = now,
		lastAttackAt = lastAttackAt[player],
		lineOfSight = function(): boolean
			return root ~= nil
				and monster ~= nil
				and hasLineOfSight(root.Position, monster.root.Position)
		end,
	})
	if not ok or monster == nil then
		if code ~= "cooldown" then
			emit("AttackRejected", { player = player, targetId = targetId, outcome = code })
			feedback(player, "AttackRejected", targetId, 0, code)
		end
		return
	end

	lastAttackAt[player] = now
	local result = CombatRules.resolveHit(
		getRules().derived,
		attacker,
		CombatRules.monsterDefender(getRules().derived, getCombat(), monster.level),
		{ hit = random:NextNumber(), crit = random:NextNumber() },
		getCombat().basicAttack.skillFactor
	)
	emit("HitLanded", {
		player = player,
		targetId = monster.id,
		amount = result.damage,
		outcome = result.outcome,
		position = monster.root.Position,
	})
	feedback(player, "HitLanded", monster.id, result.damage, result.outcome)
	damageMonster(monster, result.damage, player)
end

-- Nächster lebender Spieler mit Charakter im Umkreis; nil wenn keiner.
local function nearestPlayer(monster: Monster, within: number): Player?
	local best: Player? = nil
	local bestDistance = within
	local radius = getCombat().monster.bodyRadius
	for _, player in Players:GetPlayers() do
		local _, root = avatarOf(player)
		if root and CharacterService.get(player) then
			local distance = math.max(0, (root.Position - monster.root.Position).Magnitude - radius)
			if distance <= bestDistance then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

local function strikePlayer(monster: Monster, player: Player)
	local character = CharacterService.get(player)
	local _, root, humanoid = avatarOf(player)
	if character == nil or root == nil or humanoid == nil then
		return
	end
	syncPlayer(player)
	local derived = getRules().derived
	local result = CombatRules.resolveHit(
		derived,
		CombatRules.monsterAttacker(derived, getCombat(), monster.level, monster.elite),
		CombatRules.playerDefender(getRules(), character),
		{ hit = random:NextNumber(), crit = random:NextNumber() },
		nil
	)
	humanoid:TakeDamage(result.damage)
	emit("PlayerHurt", {
		player = player,
		amount = result.damage,
		outcome = result.outcome,
		sourceId = monster.id,
		position = root.Position,
	})
	feedback(player, "PlayerHurt", 0, result.damage, result.outcome)
end

local function stepMonster(monster: Monster, now: number)
	local m = getCombat().monster
	-- Ziel gültig halten: lebt der Spieler noch, ist er noch da?
	local target = monster.target
	if target ~= nil then
		local _, root = avatarOf(target)
		if root == nil or target.Parent == nil then
			target = nil
			monster.target = nil
			monster.provoked = false
		end
	end
	if target == nil and monster.state ~= "return" then
		target = nearestPlayer(monster, m.aggroRange)
		monster.target = target
	end

	local targetDistance: number? = nil
	local targetRoot: BasePart? = nil
	if target then
		local _, root = avatarOf(target)
		targetRoot = root
		if root then
			targetDistance =
				math.max(0, (root.Position - monster.root.Position).Magnitude - m.bodyRadius)
		end
	end

	local output = MonsterAI.step(m, {
		state = monster.state,
		targetDistance = targetDistance,
		provoked = monster.provoked,
		distanceFromHome = (monster.root.Position - monster.home).Magnitude,
		now = now,
		lastStrikeAt = monster.lastStrikeAt,
	})
	if output.state == "return" and monster.state ~= "return" then
		monster.target = nil
		monster.provoked = false
	end
	if output.state == "idle" and monster.state == "return" then
		-- Zu Hause angekommen: wieder voll heilen.
		monster.hp = monster.maxHp
		updateBar(monster)
	end
	monster.state = output.state

	if output.action == "moveToTarget" and targetRoot then
		monster.humanoid:MoveTo(targetRoot.Position)
	elseif output.action == "moveHome" then
		monster.humanoid:MoveTo(monster.home)
	elseif output.action == "strike" and target then
		monster.lastStrikeAt = now
		monster.humanoid:MoveTo(monster.root.Position)
		strikePlayer(monster, target)
	end
end

local function thinkLoop()
	local interval = getCombat().monster.thinkIntervalSeconds
	while true do
		task.wait(interval)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(syncPlayer, player)
			if not ok then
				warn(string.format("%s Spieler-Abgleich: %s", LOG_PREFIX, tostring(err)))
			end
		end
		for _, monster in monstersById do
			if monster.alive then
				local ok, err = pcall(stepMonster, monster, now)
				if not ok then
					warn(string.format("%s Gegner %d: %s", LOG_PREFIX, monster.id, tostring(err)))
				end
			end
		end
	end
end

local function onCharacterAdded(player: Player, avatar: Model)
	syncedMaxHp[player] = nil
	local humanoid = avatar:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			emit("PlayerDied", { player = player })
			feedback(player, "PlayerDied", 0, 0, "")
		end)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(avatar: Model)
		onCharacterAdded(player, avatar)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

-- Lädt und prüft combat.json, legt die Handler und die Platzhalter-Gegner an. Einmal aus Bootstrap
-- aufrufen, nach CharacterService.start. Fehlerhafte Daten brechen den Serverstart ab.
function CombatService.start(): ()
	assert(not started, "CombatService.start wurde zweimal aufgerufen")
	started = true

	local loadedRules, rulesError = CharacterRules.load({
		stats = balanceModule("stats"),
		progression = balanceModule("progression"),
		races = balanceModule("races"),
		raceAccessories = balanceModule("raceAccessories"),
		classes = balanceModule("classes"),
	})
	if loadedRules == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(rulesError)), 0)
	end
	rules = loadedRules
	local loadedCombat, combatError = CombatRules.load(
		balanceModule("combat"),
		CombatRules.primaryAttributes(loadedRules.classes)
	)
	if loadedCombat == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(combatError)), 0)
	end
	combat = loadedCombat

	RemoteGateway.on("AttackIntent", onAttackIntent)

	local folder = Instance.new("Folder")
	folder.Name = MONSTER_FOLDER_NAME
	folder.Parent = Workspace
	monsterFolder = folder

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAttackAt[player] = nil
		syncedMaxHp[player] = nil
	end)

	-- Gegner erst setzen, wenn das Level steht (LevelBuilder läuft parallel).
	task.spawn(function()
		Workspace:WaitForChild(LEVEL_FOLDER_NAME, LEVEL_WAIT_SECONDS)
		for _, def in loadedCombat.dummies do
			spawnMonster(def)
		end
	end)
	task.spawn(thinkLoop)
end

return CombatService

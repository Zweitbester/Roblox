--!strict
-- DeathService: Todesregeln (D-0021, T-0027). Regeln: Shared.DeathRules (getestet), Werte: combat.json -> death.
--  * Ebenen 1 bis freeUntilLayer: keine Strafe. Wiedererscheinen am Rückkehrpunkt (Tag `ReturnPoint`, Zeichen R)
--    der Ebene; ohne Rückkehrpunkt (Test-Level) am normalen Startpunkt.
--  * Ab der nächsten Ebene: Erfahrungsschuld (Profilfeld xpDebt), die bei jedem Erfahrungsgewinn teilweise
--    abgearbeitet wird (Filter auf die Kill-Erfahrung). Nie Stufenverlust.
-- Die Schuld steht im Profil (data.xpDebt, Standard 0, T-0030 Profilversion 5) und als Attribut `XpDebt` am
-- Spieler (für die UI). Hook: DeathService.onEvent(listener) meldet DebtChanged { player, debt }.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local DeathRules = require(ReplicatedStorage.Shared.DeathRules)
local Progression = require(ReplicatedStorage.Shared.Progression)
local CharacterService = require(script.Parent.CharacterService)
local CombatService = require(script.Parent.CombatService)
local PlayerData = require(script.Parent.PlayerData)
local WorldLayer = require(script.Parent.WorldLayer)

local LOG_PREFIX = "[DeathService]"
local TAG_RETURN = "ReturnPoint"
local DEBT_ATTRIBUTE = "XpDebt"
local ROOT_WAIT_SECONDS = 10

type Listener = (eventName: string, data: { [string]: any }) -> ()

local DeathService = {}

local config: DeathRules.Config? = nil
local encounters: any = nil
local started = false
local listeners: { Listener } = {}
local diedAt: { [Player]: Vector3 } = {}

local function getConfig(): DeathRules.Config
	return assert(config, "DeathService.start wurde nicht aufgerufen")
end

function DeathService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

-- Aktuelle Erfahrungsschuld (0 ohne Profil).
function DeathService.getDebt(player: Player): number
	local data = PlayerData.get(player)
	if data == nil then
		return 0
	end
	local debt: number? = data.xpDebt
	return if type(debt) == "number" and debt > 0 then debt else 0
end

local function setDebt(player: Player, debt: number)
	local data = PlayerData.get(player)
	if data == nil then
		return
	end
	data.xpDebt = debt
	player:SetAttribute(DEBT_ATTRIBUTE, debt)
	emit("DebtChanged", { player = player, debt = debt })
end

-- Erfahrung, die nach Abzug für die Schuld wirklich vergeben wird (auch für Boss-Belohnungen).
function DeathService.filterXp(player: Player, xp: number): number
	local debt = DeathService.getDebt(player)
	if debt <= 0 then
		return xp
	end
	local granted, remaining = DeathRules.applyGain(getConfig(), debt, xp)
	if remaining ~= debt then
		setDebt(player, remaining)
	end
	return granted
end

-- Erfahrung der aktuellen Stufe als Grundlage der Schuld (auf der Höchststufe die der vorletzten).
local function levelXpOf(character: CharacterRules.CharacterData): number
	local rules = CombatService.rules()
	local level = math.min(character.level, rules.progression.levelCap - 1)
	return Progression.xpToNext(rules.progression, level) or 0
end

local function onDied(player: Player)
	local avatar = player.Character
	local part = if avatar then avatar:FindFirstChild("HumanoidRootPart") else nil
	local root = if part and part:IsA("BasePart") then part else nil
	if root then
		diedAt[player] = root.Position
	end
	local layer = WorldLayer.current()
	if not DeathRules.penaltyApplies(getConfig(), layer) then
		return
	end
	local character = CharacterService.get(player)
	if character == nil then
		return
	end
	local current = DeathService.getDebt(player)
	local updated = DeathRules.debtAfterDeath(getConfig(), layer, levelXpOf(character), current)
	if updated ~= current then
		setDebt(player, updated)
	end
end

-- Rückkehrpunkt, der dem Ort des Todes am nächsten liegt; nil, wenn die Ebene keinen hat.
local function returnPointNear(position: Vector3?): BasePart?
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, instance in CollectionService:GetTagged(TAG_RETURN) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(game) then
			local distance = if position then (instance.Position - position).Magnitude else 0
			if distance < bestDistance then
				best = instance
				bestDistance = distance
			end
		end
	end
	return best
end

local function onCharacterAdded(player: Player, avatar: Model)
	local death = diedAt[player]
	if death == nil then
		return -- erster Start in diesem Server: normaler Startpunkt
	end
	diedAt[player] = nil
	local point = returnPointNear(death)
	if point == nil then
		return
	end
	local root = avatar:WaitForChild("HumanoidRootPart", ROOT_WAIT_SECONDS)
	if root and root:IsA("BasePart") then
		avatar:PivotTo(
			CFrame.new(
				point.Position
					+ Vector3.new(0, point.Size.Y / 2 + encounters.player.returnLiftStuds, 0)
			)
		)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(avatar: Model)
		onCharacterAdded(player, avatar)
	end)
end

-- Einmal aus Bootstrap aufrufen, nach CombatService.start.
function DeathService.start(): ()
	assert(not started, "DeathService.start wurde zweimal aufgerufen")
	started = true
	local combatRaw: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat") :: ModuleScript
	)
	encounters = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("encounters") :: ModuleScript
	)
	local loaded, err = DeathRules.load(combatRaw.death)
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(err)), 0)
	end
	config = loaded

	CombatService.setXpFilter(DeathService.filterXp)
	CombatService.onEvent(function(eventName: string, data: { [string]: any })
		if eventName == "PlayerDied" and typeof(data.player) == "Instance" then
			onDied(data.player :: Player)
		end
	end)
	PlayerData.onLoaded(function(player: Player)
		player:SetAttribute(DEBT_ATTRIBUTE, DeathService.getDebt(player))
	end)
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		diedAt[player] = nil
	end)
end

return DeathService

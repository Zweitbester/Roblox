--!strict
-- ExitService: macht Ausgänge, Portal und Themen-Tor benutzbar und sichert den Rand (T-0053 Teil b).
-- Alles entscheidet der Server aus der Lage der Figur; der Client meldet nichts.
--  * Wer lebend im Bereich eines Ausgangs seiner Ebene steht, wird über LayerWorld.travel versetzt
--    (`>`: Ebene n+1, `<`: n-1). Zu Fuß ist der Weg innerhalb eines Themas immer frei (D-0034).
--  * Portal, offenes Themen-Tor und Wege ohne Ziel: nur ein Hinweis (Attribut `TravelHint` am Player,
--    je Hinweis hochgezählt; den Text zeigt LayerNotice.client). Kein TeleportService.
--  * Randwände (EdgeWalls) und Sicherheitsnetz: Wer unter die Welt fällt, wird an den Rückkehrpunkt gesetzt.
-- Regeln (rein, getestet): Shared.LayerExits. Werte: data/balance/world.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LayerExits = require(ReplicatedStorage.Shared.LayerExits)
local BossService = require(script.Parent.BossService)
local EdgeWalls = require(script.Parent.EdgeWalls)
local LayerWorld = require(script.Parent.LayerWorld)

local LOG_PREFIX = "[ExitService]"
local HINT_ATTRIBUTE = "TravelHint"

local ExitService = {}

local started = false
local states: { [Player]: LayerExits.State } = {}
local busy: { [Player]: boolean } = {}
local zones: { [number]: { LayerExits.Zone } } = {}

local function showHint(player: Player)
	local count = player:GetAttribute(HINT_ATTRIBUTE)
	player:SetAttribute(HINT_ATTRIBUTE, (if type(count) == "number" then count else 0) + 1)
end

local function livingRoot(player: Player): BasePart?
	local avatar = player.Character
	local root = if avatar then avatar:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if avatar then avatar:FindFirstChildOfClass("Humanoid") else nil
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root
	end
	return nil
end

local function useExit(
	player: Player,
	kind: LayerExits.ZoneKind,
	layer: number,
	state: LayerExits.State,
	config: LayerExits.Config
)
	local target, destination = LayerExits.target(kind, layer)
	if target == nil or destination == nil then
		return
	end
	busy[player] = true
	local ok, code = LayerWorld.travel(player, target, destination)
	busy[player] = nil
	state.travelReadyAt = os.clock() + config.travelCooldownSeconds
	-- Einzelebene oder Testwelt: Der Ausgang führt nirgends hin.
	if not ok and (code == "unknownLayer" or code == "noDestination") then
		if os.clock() >= state.hintReadyAt then
			state.hintReadyAt = os.clock() + config.hintCooldownSeconds
			showHint(player)
		end
	end
end

-- Gefallene Figur festhalten (travel wartet auf das Streaming) und lebend zurücksetzen.
local function rescue(player: Player, root: BasePart, layer: number)
	busy[player] = true
	root.Anchored = true
	local ok, code = LayerWorld.travel(player, layer, "returnPoint")
	root.Anchored = false
	busy[player] = nil
	warn(
		string.format(
			"%s Figur von %d unter der Welt (Ebene %d): %s",
			LOG_PREFIX,
			player.UserId,
			layer,
			if ok then "zurückgesetzt" else code
		)
	)
end

local function tick(player: Player, config: LayerExits.Config)
	if busy[player] then
		return
	end
	local root = livingRoot(player)
	if root == nil then
		return
	end
	local layer = LayerWorld.layerOfPlayer(player)
	local position = root.Position
	if position.Y < config.fallRescueY then
		task.spawn(rescue, player, root, layer)
		return
	end

	local state = states[player]
	if state == nil then
		state = LayerExits.newState()
		states[player] = state
	end
	local kind = LayerExits.zoneAt(zones[layer] or {}, position)
	-- Ein geschlossenes Themen-Tor ist kein Weg: kein Hinweis.
	if kind == "themeGate" and BossService.gateState() == "closed" then
		kind = nil
	end
	local action = LayerExits.step(state, kind, os.clock(), config)
	if action == "travel" and kind then
		task.spawn(useExit, player, kind, layer, state, config)
	elseif action == "hint" then
		showHint(player)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(EdgeWalls.assignCharacter)
	if player.Character then
		EdgeWalls.assignCharacter(player.Character)
	end
end

-- Einmal aus Bootstrap aufrufen, nach LayerWorld.start und BossService.start.
function ExitService.start(): ()
	assert(not started, "ExitService.start wurde zweimal aufgerufen")
	started = true
	local raw: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("world") :: ModuleScript
	)
	local config, err = LayerExits.readConfig(raw)
	if config == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(err)), 0)
	end

	EdgeWalls.setupGroups()
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		busy[player] = nil
	end)

	task.spawn(function()
		LayerWorld.awaitBuilt()
		local plan = assert(LayerWorld.plan(), "Welt ohne Plan")
		local edges = Instance.new("Folder")
		edges.Name = EdgeWalls.FOLDER_NAME
		for _, number in plan.order do
			local info = plan.layers[number]
			zones[number] = LayerExits.zones(info.level, plan.cellSize, info.offset, config)
			local map = LayerExits.mapBounds(info.level, plan.cellSize, info.offset)
			EdgeWalls.build(map, config, LayerWorld.folderName(number)).Parent = edges
		end
		edges.Parent = Workspace

		while true do
			task.wait(config.pollSeconds)
			for _, player in Players:GetPlayers() do
				local ok, tickError = pcall(tick, player, config)
				if not ok then
					warn(string.format("%s Takt: %s", LOG_PREFIX, tostring(tickError)))
				end
			end
		end
	end)
end

return ExitService

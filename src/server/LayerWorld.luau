--!strict
-- LayerWorld: welche Ebenen dieser Server hat, wo sie liegen und in welcher Ebene jeder Spieler ist (T-0053,
-- ersetzt WorldLayer). Der Server ist Autorität: Die Ebene eines Spielers ändert sich nur durch LayerWorld.travel
-- (bzw. den Wiedereinstieg); steht seine Figur woanders, wird sie zurückversetzt.
--  * Plan (ohne Warten, aus data/): ein Thema, eine Ebene oder das Entwicklungs-Level; Raster: LayerSpace.
--    Der LevelBuilder baut danach und meldet die Ordner mit publish; Dienste warten mit awaitBuilt.
--  * Spieler: Start in der untersten Ebene, Attribut `Layer`, Wiedereinstieg, Versetzen mit Streaming-Anfrage.
-- Für Ebenenübergänge (T-0053 Teil b): LayerWorld.travel(player, ebene, ziel). Freischaltung, Abstand zum
-- Ausgang und Kampf-Sperren prüft der Aufrufer; travel prüft nur, ob das Versetzen möglich ist.
-- Nur in Studio: Attribut `DevTravelLayer` (Zahl) am Player versetzt ihn zum Testen (Ziel: `DevTravelTarget`).
-- Details: design/tech/architecture.md, Abschnitt „Ebenen im selben Server“.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LayerActivity = require(ReplicatedStorage.Shared.LayerActivity)
local LayerArrival = require(ReplicatedStorage.Shared.LayerArrival)
local LayerPlan = require(ReplicatedStorage.Shared.LayerPlan)
local LayerSpace = require(ReplicatedStorage.Shared.LayerSpace)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local NpcPlacement = require(ReplicatedStorage.Shared.NpcPlacement)
local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)
local LevelLoader = require(script.Parent.LevelLoader)

local LOG_PREFIX = "[LayerWorld]"
local DATA_WAIT_SECONDS = 10
local AVATAR_WAIT_SECONDS = 10
local LAYER_ATTRIBUTE = "Layer" -- am Player: aktuelle Ebene (Anzeigen im Client)
local DEV_LAYER_ATTRIBUTE = "DevTravelLayer"
local DEV_TARGET_ATTRIBUTE = "DevTravelTarget"

export type Destination = LayerArrival.Destination

export type Layer = {
	layer: number, -- Ebenennummer (Entwicklungs-Level: encounters.json devLayer)
	entryLayer: number?, -- Nummer aus layers.json; nil beim Entwicklungs-Level
	levelName: string,
	kind: LevelParser.LayerKind?,
	level: LevelParser.Level,
	offset: Vector3,
}

export type Plan = {
	mode: LayerPlan.Mode,
	theme: number?,
	order: { number }, -- Ebenennummern aufsteigend
	layers: { [number]: Layer },
	startLayer: number,
	space: LayerSpace.Space,
	config: LayerSpace.Config,
	cellSize: number,
}

type Listener = (player: Player, layer: number, previous: number) -> ()

local LayerWorld = {}

local cachedPlan: Plan? = nil
local planError: string? = nil
local planned = false
local folders: { [number]: Folder } = {}
local built = false
local builtSignal = Instance.new("BindableEvent")

local activity: LayerActivity.Config? = nil
local liftStuds = 0
local started = false
local listeners: { Listener } = {}
local assigned: { [Player]: number } = {} -- Ebene je Spieler (Serverwahrheit)
local pending: { [Player]: Destination } = {} -- Ziel der nächsten Figur (Wiedereinstieg)
local placing: { [Player]: Model } = {} -- Figur wird gerade an ihren Platz gebracht
local moves: { [Player]: number } = {} -- laufende Nummer: ein neuer Auftrag ersetzt den alten
local moving: { [Player]: boolean } = {}
local hadCharacter: { [Player]: boolean } = {}

-- Plan ------------------------------------------------------------------------------------------------------

local function child(parent: Instance, name: string): Instance
	local found = parent:WaitForChild(name, DATA_WAIT_SECONDS)
	if found == nil then
		error(string.format("%s.%s fehlt", parent:GetFullName(), name), 0)
	end
	return found
end

local function makePlan(): (Plan?, string?)
	local data = child(ReplicatedStorage, "Data")
	local worldData = child(data, "world")
	local balance = child(data, "balance")
	local function readModule(parent: Instance, name: string): any
		return require(child(parent, name) :: ModuleScript)
	end

	local worldRaw = readModule(balance, "world")
	local kitConfig, kitError = KitMapping.readConfig(worldRaw)
	if kitConfig == nil then
		return nil, kitError
	end
	local spaceConfig, spaceError = LayerSpace.readConfig(worldRaw)
	if spaceConfig == nil then
		return nil, spaceError
	end
	local placesRaw = readModule(worldData, "places")
	local placeTable, placeError = PlaceRules.load(placesRaw)
	if placeTable == nil then
		return nil, placeError
	end
	local place = PlaceRules.resolve(placeTable, game.PlaceId)

	local world, worldError = LevelLoader.loadWorld({
		layersRaw = readModule(worldData, "layers"),
		settlementsRaw = readModule(worldData, "settlements"),
		placesRaw = placesRaw,
		levels = child(data, "levels"),
	}, place.theme)
	if world == nil then
		return nil, worldError
	end

	local order: { number } = {}
	local layers: { [number]: Layer } = {}
	for _, loaded in world.layers do
		local number: number = loaded.layer or readModule(balance, "encounters").devLayer
		table.insert(order, number)
		layers[number] = {
			layer = number,
			entryLayer = loaded.layer,
			levelName = loaded.levelName,
			kind = loaded.kind,
			level = loaded.level,
			offset = Vector3.zero,
		}
		local extent = math.max(loaded.level.width, loaded.level.height) * kitConfig.cellSize
		if #world.layers > 1 and extent >= spaceConfig.spacingStuds then
			return nil,
				string.format(
					"data/balance/world.json: layerSpacingStuds %d ist kleiner als Ebene %d (%d Studs)",
					spaceConfig.spacingStuds,
					number,
					extent
				)
		end
	end
	table.sort(order)

	local space = if #order == 1
		then LayerSpace.single(order[1])
		else LayerSpace.grid(order, spaceConfig)
	for number, layer in layers do
		layer.offset = LayerSpace.offsetOf(space, number) or Vector3.zero
	end

	return {
		mode = world.mode,
		theme = world.theme,
		order = order,
		layers = layers,
		startLayer = order[1],
		space = space,
		config = spaceConfig,
		cellSize = kitConfig.cellSize,
	},
		nil
end

-- Was dieser Server baut. Einmal berechnet, ohne auf den Aufbau zu warten. Fehler: (nil, Meldung).
function LayerWorld.plan(): (Plan?, string?)
	if not planned then
		local ok, result, err = pcall(makePlan)
		if ok then
			cachedPlan, planError = result, err
		else
			planError = tostring(result)
		end
		planned = true
	end
	return cachedPlan, planError
end

function LayerWorld.folderName(layer: number): string
	return string.format("Layer_%02d", layer)
end

-- Ebenennummern dieses Servers, aufsteigend (leer bei fehlerhaften Daten).
function LayerWorld.layers(): { number }
	local plan = LayerWorld.plan()
	return if plan then table.clone(plan.order) else {}
end

function LayerWorld.startLayer(): number
	local plan = LayerWorld.plan()
	return if plan then plan.startLayer else 1
end

-- true: ein Entwicklungs-Level (testwelt) ohne Ebenenregeln; dort bleiben die Test-Puppen.
function LayerWorld.isDevelopment(): boolean
	local plan = LayerWorld.plan()
	return plan ~= nil and plan.mode == "dev"
end

function LayerWorld.offsetOf(layer: number): Vector3?
	local plan = LayerWorld.plan()
	return if plan then LayerSpace.offsetOf(plan.space, layer) else nil
end

-- Ebene an einer Weltposition; nil zwischen den Ebenen.
function LayerWorld.layerAt(position: Vector3): number?
	local plan = LayerWorld.plan()
	return if plan then LayerSpace.layerAt(plan.space, position) else nil
end

-- Weltposition der Feldmitte (Bodenoberkante, Y = 0) in einer Ebene.
function LayerWorld.cellPosition(layer: number, column: number, row: number): Vector3?
	local plan = LayerWorld.plan()
	local info = if plan then plan.layers[layer] else nil
	if plan == nil or info == nil then
		return nil
	end
	local x, y, z =
		NpcPlacement.worldPosition(column, row, info.level.width, info.level.height, plan.cellSize)
	return info.offset + Vector3.new(x, y, z)
end

-- Aufbau ----------------------------------------------------------------------------------------------------

-- Vom LevelBuilder, nachdem alle Ebenen in Workspace hängen: Ordner je Ebene.
function LayerWorld.publish(layerFolders: { [number]: Folder }): ()
	folders = table.clone(layerFolders)
	built = true
	builtSignal:Fire()
end

function LayerWorld.isBuilt(): boolean
	return built
end

-- Wartet, bis die Welt steht (wartet ewig, wenn der Aufbau mit Fehler abgebrochen ist: dann gibt es keine Welt).
function LayerWorld.awaitBuilt(): ()
	while not built do
		builtSignal.Event:Wait()
	end
end

-- Ordner der Ebene unter Workspace.Level; nil vor dem Aufbau oder für fremde Ebenen.
function LayerWorld.folderOf(layer: number): Folder?
	return folders[layer]
end

-- Spieler ---------------------------------------------------------------------------------------------------

-- Ebene, in der der Spieler ist (vor seinem Beitritt: die Start-Ebene).
function LayerWorld.layerOfPlayer(player: Player): number
	return assigned[player] or LayerWorld.startLayer()
end

-- [Ebene] = true für jede Ebene mit mindestens einem Spieler.
function LayerWorld.occupied(): { [number]: boolean }
	local result: { [number]: boolean } = {}
	for _, player in Players:GetPlayers() do
		result[LayerWorld.layerOfPlayer(player)] = true
	end
	return result
end

-- Meldet jeden Ebenenwechsel eines Spielers (vor dem Versetzen der Figur; listener darf nicht yielden).
function LayerWorld.onLayerChanged(listener: Listener): ()
	table.insert(listeners, listener)
end

local function setLayer(player: Player, layer: number)
	local previous = LayerWorld.layerOfPlayer(player)
	assigned[player] = layer
	player:SetAttribute(LAYER_ATTRIBUTE, layer)
	if previous == layer then
		return
	end
	for _, listener in listeners do
		local ok, err = pcall(listener, player, layer, previous)
		if not ok then
			warn(string.format("%s Hook: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

-- Lage und Blickrichtung einer ankommenden Figur (Wurzelteil). Fehler: (nil, Meldung).
function LayerWorld.arrival(layer: number, destination: Destination): (CFrame?, string?)
	local plan = LayerWorld.plan()
	local info = if plan then plan.layers[layer] else nil
	if plan == nil or info == nil then
		return nil, "unbekannte Ebene"
	end
	local spot, err = LayerArrival.find(info.level, destination, plan.config.arrivalDistanceCells)
	if spot == nil then
		return nil, err
	end
	local lift = Vector3.new(0, liftStuds, 0)
	local position = (LayerWorld.cellPosition(layer, spot.column, spot.row) :: Vector3) + lift
	local look = (LayerWorld.cellPosition(layer, spot.lookColumn, spot.lookRow) :: Vector3) + lift
	if (look - position).Magnitude < 1e-3 then
		return CFrame.new(position), nil
	end
	return CFrame.lookAt(position, look), nil
end

local function livingAvatar(player: Player): (Model?, BasePart?)
	local avatar = player.Character
	if avatar == nil then
		return nil, nil
	end
	local root = avatar:FindFirstChild("HumanoidRootPart")
	local humanoid = avatar:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil
	end
	return avatar, root
end

-- Versetzt die lebende Figur. Fragt vorher das Streaming an (yield); ein neuerer Auftrag oder eine neue Figur
-- währenddessen verwirft diesen.
local function move(player: Player, layer: number, destination: Destination): (boolean, string)
	local target = LayerWorld.arrival(layer, destination)
	if target == nil then
		return false, "noDestination"
	end
	local avatar = livingAvatar(player)
	if avatar == nil then
		return false, "noCharacter"
	end
	local token = (moves[player] or 0) + 1
	moves[player] = token
	moving[player] = true
	local ok, err = pcall(function()
		player:RequestStreamAroundAsync(
			target.Position,
			if activity then activity.streamTimeoutSeconds else 0
		)
	end)
	if not ok then
		warn(string.format("%s Streaming-Anfrage: %s", LOG_PREFIX, tostring(err)))
	end
	if moves[player] ~= token then
		return false, "superseded"
	end
	moving[player] = nil
	local current, root = livingAvatar(player)
	if current ~= avatar or root == nil or player.Parent == nil then
		return false, "noCharacter"
	end
	-- Ebene und Figur ohne yield dazwischen ändern (die Positionsprüfung darf nichts Halbes sehen).
	setLayer(player, layer)
	current:PivotTo(target)
	root.AssemblyLinearVelocity = Vector3.zero
	return true, "ok"
end

-- Versetzt einen Spieler sicher in die Ebene an das Ziel. Yield (Streaming). Rückgabe: (ok, code); Codes:
-- ok, notBuilt, unknownLayer, noDestination, noCharacter, busy, superseded.
function LayerWorld.travel(
	player: Player,
	layer: number,
	destination: Destination
): (boolean, string)
	if not built then
		return false, "notBuilt"
	end
	local plan = LayerWorld.plan()
	if plan == nil or plan.layers[layer] == nil then
		return false, "unknownLayer"
	end
	if not LayerArrival.isDestination(destination) then
		return false, "noDestination"
	end
	if moving[player] or placing[player] then
		return false, "busy"
	end
	return move(player, layer, destination)
end

-- Ziel der nächsten Figur des Spielers in seiner aktuellen Ebene (DeathService: Rückkehrpunkt).
function LayerWorld.setRespawn(player: Player, destination: Destination): ()
	pending[player] = destination
	-- Die Umgebung schon während der Wartezeit streamen.
	local target = LayerWorld.arrival(LayerWorld.layerOfPlayer(player), destination)
	if target then
		task.spawn(function()
			pcall(function()
				player:RequestStreamAroundAsync(
					target.Position,
					if activity then activity.streamTimeoutSeconds else 0
				)
			end)
		end)
	end
end

-- Neue Figur: an den Platz ihrer Ebene. Roblox setzt jede Figur an die einzige aktive SpawnLocation (Start der
-- untersten Ebene); nur wenn das nicht stimmt, versetzt der Server.
local function onCharacterAdded(player: Player, avatar: Model)
	local early = not built
	local respawn = hadCharacter[player] == true
	hadCharacter[player] = true
	moves[player] = (moves[player] or 0) + 1 -- ein laufendes Versetzen der alten Figur verfällt
	moving[player] = nil
	placing[player] = avatar
	LayerWorld.awaitBuilt()
	if player.Character ~= avatar or player.Parent == nil then
		return -- die Behandlung der neueren Figur übernimmt
	end
	local layer = LayerWorld.layerOfPlayer(player)
	local destination: Destination? = if respawn then pending[player] else nil
	pending[player] = nil
	if destination == nil and (early or layer ~= LayerWorld.startLayer()) then
		destination = "start"
	end
	if destination ~= nil then
		local deadline = os.clock() + AVATAR_WAIT_SECONDS
		while not avatar:IsDescendantOf(Workspace) and os.clock() < deadline do
			task.wait()
		end
		avatar:WaitForChild("HumanoidRootPart", AVATAR_WAIT_SECONDS)
		avatar:WaitForChild("Humanoid", AVATAR_WAIT_SECONDS)
		task.wait() -- Roblox hat die Figur dann an die SpawnLocation gesetzt
		if player.Character ~= avatar then
			return
		end
		move(player, layer, destination)
	end
	if placing[player] == avatar then
		placing[player] = nil
	end
end

local function watchPlayer(player: Player)
	setLayer(player, LayerWorld.layerOfPlayer(player))
	player.CharacterAdded:Connect(function(avatar: Model)
		onCharacterAdded(player, avatar)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
	if RunService:IsStudio() then
		player:GetAttributeChangedSignal(DEV_LAYER_ATTRIBUTE):Connect(function()
			local layer = player:GetAttribute(DEV_LAYER_ATTRIBUTE)
			if type(layer) ~= "number" then
				return
			end
			local raw = player:GetAttribute(DEV_TARGET_ATTRIBUTE)
			local destination: Destination = if LayerArrival.isDestination(raw)
				then raw :: any
				else "start"
			local ok, code = LayerWorld.travel(player, layer, destination)
			print(
				string.format(
					"%s Studio-Test: Ebene %d, %s: %s",
					LOG_PREFIX,
					layer,
					destination,
					code
				)
			)
			if ok then
				-- Zurücksetzen, damit derselbe Wert erneut wirkt.
				player:SetAttribute(DEV_LAYER_ATTRIBUTE, nil)
			end
		end)
	end
end

-- Steht eine Figur nicht in der Ebene ihres Spielers (Ausbruch, Manipulation), kommt sie an den Start zurück.
local function guardLoop(intervalSeconds: number)
	while true do
		task.wait(intervalSeconds)
		if not built then
			continue
		end
		for _, player in Players:GetPlayers() do
			if moving[player] or placing[player] then
				continue
			end
			local _, root = livingAvatar(player)
			local layer = LayerWorld.layerOfPlayer(player)
			if root and LayerWorld.layerAt(root.Position) ~= layer then
				warn(
					string.format(
						"%s Figur von %d außerhalb der Ebene %d, zurück zum Start",
						LOG_PREFIX,
						player.UserId,
						layer
					)
				)
				task.spawn(move, player, layer, "start")
			end
		end
	end
end

-- Lebenslauf der Spieler. Einmal aus Bootstrap aufrufen, vor CombatService.start.
function LayerWorld.start(): ()
	assert(not started, "LayerWorld.start wurde zweimal aufgerufen")
	started = true
	local plan, err = LayerWorld.plan()
	if plan == nil then
		warn(string.format("%s %s", LOG_PREFIX, tostring(err)))
		return
	end
	local encounters: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("encounters") :: ModuleScript
	)
	local config, configError = LayerActivity.readConfig(encounters.layers)
	if config == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(configError)), 0)
	end
	activity = config
	liftStuds = encounters.player.returnLiftStuds

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		assigned[player] = nil
		pending[player] = nil
		placing[player] = nil
		moves[player] = nil
		moving[player] = nil
		hadCharacter[player] = nil
	end)
	task.spawn(guardLoop, config.guardSeconds)
end

-- Zeiten und Mengen für das Wachhalten der Ebenen (SpawnService); nil vor start.
function LayerWorld.activityConfig(): LayerActivity.Config?
	return activity
end

return LayerWorld

--!strict
-- GatherService: Sammeln und Veredeln (T-0036 Teil b). Der Server entscheidet alles: Nähe, Rate, Haltedauer,
-- Werkzeugstufe, Ertrag, Erneuerung und Haltbarkeit. Der Client hält nur den ProximityPrompt (Touch, Maus/Tastatur,
-- Gamepad sind dort eingebaut) und zeigt die Rückmeldung an. Es gibt keine eigene Eingabe-Remote: ausgelöst wird
-- über ProximityPrompt.Triggered (Server-Ereignis), dazu prüft der Server die Haltedauer selbst.
-- Regeln: GatherActionRules (rein), Inventar: InventoryService.transact (ein Commit je Vorgang).
-- Sammelstellen: Parts in Workspace.GatherNodes mit den Attributen Line (string) und Tier (number); der
-- LevelBuilder (Teil a) erzeugt sie, hier werden auch später hinzugefügte Parts übernommen (DescendantAdded).
-- Veredeln: zweiter Prompt „ProcessPrompt“ an jeder Berufsstation (Workspace.CraftStations); wandelt alle
-- Rohstoffe 1 : 1 in das Zwischenprodukt derselben Stufe.
-- Rückmeldung (Remote GatherFeedback, Server -> Client): (eventName, code, a: string, b: number).
--   "Gathered"  code "ok",  a = Rohstoff-Stapel-Id, b = Menge
--   "Processed" code "ok",  a = "", b = Anzahl veredelter Stücke
--   "Rejected"  code = Grund (noTool, toolTooLow: a = Werkzeug-Id, b = nötige Stufe; depleted, tooFar,
--               noSpace, nothing), nicht gemeldet werden tooSoon, notLoaded, invalidNode (Spam, Fehlbedienung)
-- Ereignisse (onEvent) für Effekte, Ton und UI: "Gathered" { player, node, line, tier, amount, stackId },
-- "Depleted" { node }, "Respawned" { node }, "Processed" { player, station, total }, "Rejected" { player, code }.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local GatherActionRules = require(ReplicatedStorage.Shared.GatherActionRules)
local CharacterService = require(script.Parent.CharacterService)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryService = require(script.Parent.InventoryService)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[GatherService]"
local LINE_ATTRIBUTE = "Line"
local TIER_ATTRIBUTE = "Tier"
local DEPLETED_ATTRIBUTE = "Depleted"

export type Listener = (eventName: string, data: { [string]: any }) -> ()

type Hold = { prompt: ProximityPrompt, beganAt: number, endedAt: number? }

local GatherService = {}

local config: GatherActionRules.Config? = nil
local extra: any = nil
local started = false
local listeners: { Listener } = {}
local random = Random.new()
local readyAt: { [BasePart]: number } = setmetatable({}, { __mode = "k" }) :: any
local bound: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local holds: { [Player]: Hold } = {}
local lastGather: { [Player]: number } = {}
local lastProcess: { [Player]: number } = {}
local lastNotice: { [Player]: number } = {}

local function dataModule(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getConfig(): GatherActionRules.Config
	return assert(config, "GatherService.start wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in table.clone(listeners) do
		task.spawn(listener, eventName, data)
	end
end

local function feedback(player: Player, eventName: string, code: string, a: string, b: number)
	RemoteGateway.fireClient("GatherFeedback", player, eventName, code, a, b)
end

-- Codes, die der Spieler sehen soll (Spam und Fehlbedienung bleiben still).
local SILENT_CODES: { [string]: boolean } = { tooSoon = true, notLoaded = true, invalidNode = true }

local function reject(player: Player, code: string, a: string?, b: number?)
	emit("Rejected", { player = player, code = code })
	if not SILENT_CODES[code] then
		feedback(player, "Rejected", code, a or "", b or 0)
	end
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

local function isNear(player: Player, part: BasePart, reach: number): boolean
	local position = rootPosition(player)
	return position ~= nil and (position - part.Position).Magnitude <= reach
end

-- Haltedauer erfassen: PromptButtonHoldBegan/Ended melden den Spieler (Server-Ereignisse des Prompts).
local function trackHold(prompt: ProximityPrompt)
	prompt.PromptButtonHoldBegan:Connect(function(player: Player)
		holds[player] = { prompt = prompt, beganAt = os.clock(), endedAt = nil }
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player: Player)
		local hold = holds[player]
		if hold and hold.prompt == prompt and hold.endedAt == nil then
			hold.endedAt = os.clock()
		end
	end)
end

-- Sammelstellen -----------------------------------------------------------------------------------------------

local function setDepleted(part: BasePart, prompt: ProximityPrompt?, depleted: boolean)
	part:SetAttribute(DEPLETED_ATTRIBUTE, depleted)
	if prompt then
		prompt.Enabled = not depleted
	end
end

-- Werkzeug-Attribute am Spieler (T-0039): je Werkzeugart die höchste Stufe, 0 = keines. Nur Anzeige für den
-- Client; beim Start und beim Abschluss des Haltens prüft der Server selbst über pickTool.
local function publishTools(player: Player, state: InventoryRules.State)
	local cfg = getConfig()
	local tiers = GatherActionRules.toolTiers(state)
	for _, def in cfg.lines do
		player:SetAttribute(extra.tool.attributePrefix .. def.toolId, tiers[def.toolId] or 0)
	end
end

-- Beginnt das Halten ohne passendes Werkzeug, meldet der Server es sofort (Rückfall, falls der Client es nicht
-- schon selbst verhindert hat).
local function checkToolAtHoldStart(player: Player, part: BasePart)
	local cfg = getConfig()
	local line = part:GetAttribute(LINE_ATTRIBUTE)
	local tier = part:GetAttribute(TIER_ATTRIBUTE)
	local state = InventoryService.getState(player)
	if state == nil or not GatherActionRules.validNode(cfg, line, tier) then
		return
	end
	local tool, code = GatherActionRules.pickTool(cfg, state, line :: string, tier :: number)
	if tool == nil then
		local now = os.clock()
		if GatherActionRules.rateOk(cfg, lastNotice[player], now) then
			lastNotice[player] = now
			local def = cfg.lines[line :: string]
			reject(player, code, def and def.toolId, tier :: number)
		end
	end
end

local function onGather(player: Player, part: BasePart, prompt: ProximityPrompt)
	local cfg = getConfig()
	local now = os.clock()
	local hold = holds[player]
	holds[player] = nil

	local line = part:GetAttribute(LINE_ATTRIBUTE)
	local tier = part:GetAttribute(TIER_ATTRIBUTE)
	if not GatherActionRules.validNode(cfg, line, tier) or not part:IsDescendantOf(Workspace) then
		return reject(player, "invalidNode")
	end
	if CharacterService.get(player) == nil or InventoryService.getState(player) == nil then
		return reject(player, "notLoaded")
	end
	if not isNear(player, part, extra.nodes.reachStuds) then
		return reject(player, "tooFar")
	end
	if not GatherActionRules.isReady(readyAt[part], now) then
		return reject(player, "depleted")
	end
	local heldOk = hold ~= nil
		and hold.prompt == prompt
		and GatherActionRules.holdOk(cfg, hold.beganAt, hold.endedAt, now)
	if not heldOk then
		return reject(player, "tooSoon")
	end
	if not GatherActionRules.rateOk(cfg, lastGather[player], now) then
		return reject(player, "tooSoon")
	end

	local amount = 0
	local stackId = ""
	local ok, code = InventoryService.transact(player, function(state, items)
		local result, resultCode, gained, id = GatherActionRules.gather(
			cfg,
			items,
			state,
			line :: string,
			tier :: number,
			random:NextNumber()
		)
		amount = gained or 0
		stackId = id or ""
		return result, resultCode
	end)
	if not ok then
		local def = cfg.lines[line :: string]
		return reject(player, code, def and def.toolId, tier :: number)
	end

	lastGather[player] = now
	readyAt[part] = GatherActionRules.respawnAt(cfg, now)
	setDepleted(part, prompt, true)
	emit("Gathered", {
		player = player,
		node = part,
		line = line,
		tier = tier,
		amount = amount,
		stackId = stackId,
	})
	emit("Depleted", { node = part })
	feedback(player, "Gathered", "ok", stackId, amount)
	task.delay(cfg.respawnSeconds, function()
		if part.Parent ~= nil then
			readyAt[part] = nil
			setDepleted(part, prompt, false)
			emit("Respawned", { node = part })
		end
	end)
end

local function bindNode(part: BasePart)
	if bound[part] then
		return
	end
	bound[part] = true
	local cfg = getConfig()
	local nodes = extra.nodes
	local prompt = part:FindFirstChild(nodes.promptName)
	if prompt == nil or not prompt:IsA("ProximityPrompt") then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = nodes.promptName
	end
	local nodePrompt = prompt :: ProximityPrompt
	nodePrompt.ActionText = "" -- Beschriftung setzt der Client (UiText)
	nodePrompt.HoldDuration = cfg.secondsPerNode
	nodePrompt.MaxActivationDistance = nodes.promptDistanceStuds
	nodePrompt.RequiresLineOfSight = false
	nodePrompt.Enabled = GatherActionRules.isReady(readyAt[part], os.clock())
	trackHold(nodePrompt)
	nodePrompt.PromptButtonHoldBegan:Connect(function(player: Player)
		checkToolAtHoldStart(player, part)
	end)
	nodePrompt.Triggered:Connect(function(player: Player)
		onGather(player, part, nodePrompt)
	end)
	nodePrompt.Parent = part
	part:SetAttribute(DEPLETED_ATTRIBUTE, not nodePrompt.Enabled)
end

-- Übernimmt einen Part, sobald Line und Tier gültig sind (der Builder setzt die Attribute eventuell erst nach
-- dem Einfügen).
local function considerNode(instance: Instance)
	if not instance:IsA("BasePart") or bound[instance] then
		return
	end
	local part: BasePart = instance
	local function tryBind(): boolean
		if
			GatherActionRules.validNode(
				getConfig(),
				part:GetAttribute(LINE_ATTRIBUTE),
				part:GetAttribute(TIER_ATTRIBUTE)
			)
		then
			bindNode(part)
			return true
		end
		return false
	end
	if part:GetAttribute(LINE_ATTRIBUTE) == nil and part:GetAttribute(TIER_ATTRIBUTE) == nil then
		return -- kein Sammelstellen-Part (z. B. Dekoration im selben Ordner)
	end
	if tryBind() then
		return
	end
	local connection: RBXScriptConnection? = nil
	local function onChanged()
		if tryBind() and connection then
			connection:Disconnect()
		end
	end
	connection = part.AttributeChanged:Connect(onChanged)
	task.delay(extra.nodes.attributeWaitSeconds, function()
		if connection and connection.Connected then
			connection:Disconnect()
			if not bound[part] then
				warn(
					string.format(
						"%s %s hat ungültige Attribute Line/Tier und wird ignoriert",
						LOG_PREFIX,
						part:GetFullName()
					)
				)
			end
		end
	end)
end

-- Veredeln ----------------------------------------------------------------------------------------------------

local function onProcess(player: Player, part: BasePart)
	local cfg = getConfig()
	local now = os.clock()
	if CharacterService.get(player) == nil or InventoryService.getState(player) == nil then
		return reject(player, "notLoaded")
	end
	if
		not part:IsDescendantOf(Workspace) or not isNear(player, part, extra.processing.reachStuds)
	then
		return reject(player, "tooFar")
	end
	local last = lastProcess[player]
	if last ~= nil and now - last < cfg.minSecondsBetweenProcessing then
		return reject(player, "tooSoon")
	end
	lastProcess[player] = now
	local total = 0
	local ok, code = InventoryService.transact(player, function(state, items)
		local result, resultCode, info = GatherActionRules.processAll(cfg, items, state)
		total = if info then info.total else 0
		return result, resultCode
	end)
	if not ok then
		return reject(player, code)
	end
	emit("Processed", { player = player, station = part, total = total })
	feedback(player, "Processed", "ok", "", total)
end

local function bindStation(instance: Instance)
	if not instance:IsA("Model") or instance:GetAttribute("StationId") == nil then
		return
	end
	local part = instance.PrimaryPart or instance:FindFirstChildWhichIsA("BasePart", true)
	if part == nil or part:FindFirstChild(extra.processing.promptName) then
		return
	end
	local settings = extra.processing
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = settings.promptName
	prompt.ActionText = "" -- Beschriftung setzt der Client (UiText)
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = settings.promptDistanceStuds
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode[settings.keyboardKey]
	prompt.GamepadKeyCode = Enum.KeyCode[settings.gamepadKey]
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
	prompt.UIOffset = Vector2.new(0, settings.uiOffsetY)
	prompt.Triggered:Connect(function(player: Player)
		onProcess(player, part)
	end)
	prompt.Parent = part
end

-- Beobachtet einen Ordner in Workspace (auch wenn er später entsteht oder neu gebaut wird).
local function watchFolder(name: string, handler: (Instance) -> ())
	local function attach(folder: Instance)
		folder.DescendantAdded:Connect(handler)
		for _, descendant in folder:GetDescendants() do
			handler(descendant)
		end
	end
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == name then
			attach(child)
		end
	end)
	local existing = Workspace:FindFirstChild(name)
	if existing then
		attach(existing)
	end
end

-- Öffentliche API ---------------------------------------------------------------------------------------------

function GatherService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

-- Sekunden bis zur Erneuerung einer Sammelstelle (0 = bereit).
function GatherService.secondsUntilReady(part: BasePart): number
	local at = readyAt[part]
	return if at then math.max(0, at - os.clock()) else 0
end

-- Lädt und prüft die Daten, legt die Beobachter an. Einmal aus Bootstrap aufrufen, nach CraftService (die
-- Stationen müssen schon stehen). Fehlerhafte Daten brechen den Serverstart ab.
function GatherService.start(): ()
	assert(not started, "GatherService.start wurde zweimal aufgerufen")
	started = true
	extra = dataModule("balance", "gathering")
	local loaded, loadError = GatherActionRules.load({
		materials = dataModule("items", "materials"),
		gathering = extra,
	}, InventoryService.getItemConfig())
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(loadError)), 0)
	end
	config = loaded

	Players.PlayerRemoving:Connect(function(player: Player)
		holds[player] = nil
		lastGather[player] = nil
		lastProcess[player] = nil
		lastNotice[player] = nil
	end)
	InventoryService.onEvent(function(eventName: string, data: { [string]: any })
		if eventName == "Changed" then
			publishTools(data.player, data.state)
		end
	end)

	watchFolder(extra.nodes.folder, considerNode)
	watchFolder(extra.processing.stationFolder, bindStation)
end

return GatherService

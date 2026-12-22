--!strict
-- Gathering: Anzeige für Sammeln und Veredeln (T-0036 Teil b). Beschriftet die ProximityPrompts der Sammelstellen
-- (Workspace.GatherNodes, Attribute Line/Tier) und den Veredeln-Prompt der Werkbänke (Workspace.CraftStations)
-- und zeigt die Rückmeldung des Servers (Remote GatherFeedback) als kurzen Hinweis. Die Prompts bringen
-- Touch (Antippen und Halten), Maus/Tastatur (E halten) und Gamepad (X halten) selbst mit. Nur Darstellung:
-- Nähe, Haltedauer, Werkzeug und Ertrag entscheidet der Server. Texte: data/localization/gathering.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local GatherActionRules = require(ReplicatedStorage.Shared.GatherActionRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local ItemText = require(script.Parent.ui.ItemText)
local UiKit = require(script.Parent.ui.UiKit)
local UiText = require(script.Parent.ui.UiText)
local UiTheme = require(script.Parent.ui.UiTheme)

local gatherSettings: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("gathering") :: ModuleScript
)

local materialData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("materials") :: ModuleScript
)

local TOOL_ATTRIBUTE_PREFIX: string = gatherSettings.tool.attributePrefix
local MUST_REACH_TIER: boolean = materialData.gathering.toolTierMustBeAtLeastMaterialTier
local NODE_PROMPT_NAME: string = gatherSettings.nodes.promptName
local PROCESS_PROMPT_NAME: string = gatherSettings.processing.promptName
local NODE_FOLDER_NAME: string = gatherSettings.nodes.folder
local STATION_FOLDER_NAME: string = gatherSettings.processing.stationFolder
local TOAST_SECONDS: number = gatherSettings.feedback.toastSeconds
local HOLD_CANCEL_SECONDS = 0.3 -- so lange bleibt der Prompt nach dem Abbruch aus
local GUI_NAME = "GatherNotice"
local DISPLAY_ORDER = 6
local TOAST_WIDTH = 420
local TOAST_BOTTOM_OFFSET = 150 -- Pixel über dem unteren Rand (über Skill-Leiste und Touch-Knöpfen)
local TOAST_HEIGHT = 44

-- Prompts beschriften ---------------------------------------------------------------------------------------

-- Werkzeug-Vorabprüfung (T-0039): der Server veröffentlicht je Werkzeugart die beste Stufe als Spieler-Attribut.
-- Fehlt das Attribut (noch nicht geladen), bleibt der Prompt normal; der Server prüft immer selbst.
local function toolProblem(line: string, tier: number): (string?, string)
	local def = materialData.lines[line]
	if def == nil then
		return nil, ""
	end
	local toolId: string = def.gatherTool
	local best = Players.LocalPlayer:GetAttribute(TOOL_ATTRIBUTE_PREFIX .. toolId)
	if type(best) ~= "number" then
		return nil, toolId
	end
	local code = GatherActionRules.checkTool(MUST_REACH_TIER, best, tier)
	return if code == "ok" then nil else code, toolId
end

local function toolName(toolId: string): string
	local key = "inv.name.tool." .. toolId
	local text = UiText.get(key)
	return if text == key then toolId else text
end
local showToast: (text: string, isError: boolean) -> () -- unten definiert

local function labelNode(prompt: ProximityPrompt)
	local part = prompt.Parent
	if part == nil then
		return
	end
	local function refresh()
		local line = part:GetAttribute("Line")
		local tier = part:GetAttribute("Tier")
		if type(line) ~= "string" or type(tier) ~= "number" then
			return
		end
		local problem, toolId = toolProblem(line, tier)
		if problem then
			prompt.ActionText =
				UiText.get("gather.prompt." .. problem, { tool = toolName(toolId), tier = tier })
		else
			prompt.ActionText = UiText.get("gather.prompt." .. line)
		end
		prompt.ClickablePrompt = problem == nil
		prompt.ObjectText = ItemText.stackName(ItemCatalog.stackId("raw", line, tier))
	end
	refresh()
	part:GetAttributeChangedSignal("Line"):Connect(refresh)
	part:GetAttributeChangedSignal("Tier"):Connect(refresh)
	Players.LocalPlayer.AttributeChanged:Connect(function(name: string)
		if string.sub(name, 1, #TOOL_ATTRIBUTE_PREFIX) == TOOL_ATTRIBUTE_PREFIX then
			refresh()
		end
	end)
	-- Halten ohne Werkzeug: sofort abbrechen (Prompt kurz aus) und den Grund zeigen.
	prompt.PromptButtonHoldBegan:Connect(function()
		local line = part:GetAttribute("Line")
		local tier = part:GetAttribute("Tier")
		if type(line) ~= "string" or type(tier) ~= "number" then
			return
		end
		local problem, toolId = toolProblem(line, tier)
		if problem == nil then
			return
		end
		prompt.Enabled = false
		showToast(
			UiText.get("gather.fail." .. problem, { tool = toolName(toolId), tier = tier }),
			true
		)
		task.delay(HOLD_CANCEL_SECONDS, function()
			if part:GetAttribute("Depleted") ~= true then
				prompt.Enabled = true
			end
		end)
	end)
end

local function labelProcess(prompt: ProximityPrompt)
	prompt.ActionText = UiText.get("gather.prompt.process")
	local model = prompt:FindFirstAncestorOfClass("Model")
	local nameKey = if model then model:GetAttribute("NameKey") else nil
	if type(nameKey) == "string" then
		prompt.ObjectText = UiText.get(nameKey)
	end
end

local function watch(folderName: string, promptName: string, label: (ProximityPrompt) -> ())
	-- Ein Prompt kann mit Streaming erneut im Ordner erscheinen: nur einmal verbinden.
	local bound: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any
	local function consider(instance: Instance)
		if
			instance:IsA("ProximityPrompt")
			and instance.Name == promptName
			and not bound[instance]
		then
			bound[instance] = true
			label(instance)
		end
	end
	local function attach(folder: Instance)
		folder.DescendantAdded:Connect(consider)
		for _, descendant in folder:GetDescendants() do
			consider(descendant)
		end
	end
	Workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == folderName then
			attach(child)
		end
	end)
	local existing = Workspace:FindFirstChild(folderName)
	if existing then
		attach(existing)
	end
end

watch(NODE_FOLDER_NAME, NODE_PROMPT_NAME, labelNode)
watch(STATION_FOLDER_NAME, PROCESS_PROMPT_NAME, labelProcess)

-- Hinweis (Toast) ------------------------------------------------------------------------------------------

local gui: ScreenGui = UiKit.new("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	DisplayOrder = DISPLAY_ORDER,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local toast: Frame = UiKit.new("Frame", {
	Name = "Toast",
	AnchorPoint = Vector2.new(0.5, 1),
	Position = UDim2.new(0.5, 0, 1, -TOAST_BOTTOM_OFFSET),
	Size = UDim2.new(0.92, 0, 0, TOAST_HEIGHT),
	BackgroundColor3 = UiTheme.colors.surface,
	BackgroundTransparency = UiTheme.surfaceTransparency,
	Visible = false,
}, gui)
UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(TOAST_WIDTH, math.huge) }, toast)
UiKit.addCorner(toast)
UiKit.addStroke(toast, UiTheme.colors.gold, UiTheme.size.stroke)
UiKit.addPadding(toast, UiTheme.size.gap / 2)
local toastLabel = UiKit.label({
	Size = UDim2.fromScale(1, 1),
	Font = UiTheme.fontBold,
	TextXAlignment = Enum.TextXAlignment.Center,
	Text = "",
}, toast)
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local toastUntil = 0

function showToast(text: string, isError: boolean)
	toastLabel.Text = text
	toastLabel.TextColor3 = if isError then UiTheme.colors.error else UiTheme.colors.text
	toast.Visible = true
	toastUntil = os.clock() + TOAST_SECONDS
end

RunService.Heartbeat:Connect(function()
	if toast.Visible and os.clock() >= toastUntil then
		toast.Visible = false
	end
end)

local function rejectedText(code: string, a: string, b: number): string
	if code == "noTool" then
		return UiText.get("gather.fail.noTool", { tool = toolName(a) })
	elseif code == "toolTooLow" then
		return UiText.get("gather.fail.toolTooLow", { tool = toolName(a), tier = b })
	end
	local key = "gather.fail." .. code
	local text = UiText.get(key)
	return if text == key then UiText.get("gather.fail.other") else text
end

local remote =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("GatherFeedback") :: RemoteEvent
remote.OnClientEvent:Connect(function(eventName: string, code: string, a: string, b: number)
	if eventName == "Gathered" then
		showToast(UiText.get("gather.ok", { amount = b, name = ItemText.stackName(a) }), false)
	elseif eventName == "Processed" then
		showToast(UiText.get("gather.processed", { amount = b }), false)
	elseif eventName == "Rejected" then
		showToast(rejectedText(code, a, b), true)
	end
end)

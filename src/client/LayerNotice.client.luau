--!strict
-- LayerNotice: kurze Einblendung beim Ebenenwechsel (Nummer und Name) und der Hinweis an noch geschlossenen
-- Wegen (T-0053 Teil b). Hört nur auf die Attribute `Layer` und `TravelHint` am Player, die der Server setzt.
-- Keine Eingabe; liegt oben in der Mitte, frei von Leisten und Knöpfen. Außerdem übersieht der Mauszeiger die
-- unsichtbaren Randwände. Texte: data/localization/world.json (level.*) und hud.json (hud.travel.*).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local UiKit = require(script.Parent.ui.UiKit)
local UiText = require(script.Parent.ui.UiText)
local UiTheme = require(script.Parent.ui.UiTheme)

local worldSettings: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("world") :: ModuleScript
)
local SHOW_SECONDS: number = worldSettings.layerBannerSeconds

local LAYER_ATTRIBUTE = "Layer"
local HINT_ATTRIBUTE = "TravelHint"
local EDGE_FOLDER_NAME = "LayerEdges"
local GUI_NAME = "LayerNotice"
local DISPLAY_ORDER = 6
local TOP_FRACTION = 0.18
local WIDTH_FRACTION = 0.7
local MAX_WIDTH = 420

local player = Players.LocalPlayer

local gui: ScreenGui = UiKit.new("ScreenGui", {
	Name = GUI_NAME,
	ResetOnSpawn = false,
	DisplayOrder = DISPLAY_ORDER,
	ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
	ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
})
local card: Frame = UiKit.new("Frame", {
	Name = "Card",
	AnchorPoint = Vector2.new(0.5, 0),
	Position = UDim2.fromScale(0.5, TOP_FRACTION),
	Size = UDim2.fromScale(WIDTH_FRACTION, 0),
	AutomaticSize = Enum.AutomaticSize.Y,
	BackgroundColor3 = UiTheme.colors.surface,
	BackgroundTransparency = UiTheme.surfaceTransparency,
	Visible = false,
}, gui)
UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, math.huge) }, card)
UiKit.addCorner(card)
UiKit.addStroke(card, UiTheme.colors.gold, UiTheme.size.stroke)
UiKit.addPadding(card, UiTheme.size.gap)
UiKit.new("UIListLayout", { SortOrder = Enum.SortOrder.LayoutOrder }, card)

local function line(order: number): TextLabel
	return UiKit.label({
		LayoutOrder = order,
		Size = UDim2.fromScale(1, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
	}, card)
end
local caption = line(1)
local title = line(2)
title.Font = UiTheme.fontBold
gui.Parent = player:WaitForChild("PlayerGui")

local serial = 0

local function show(captionText: string?, titleText: string)
	serial += 1
	local mine = serial
	caption.Visible = captionText ~= nil
	caption.Text = captionText or ""
	title.Text = titleText
	title.TextSize = if captionText then UiTheme.textSize.title else UiTheme.textSize.body
	card.Visible = true
	task.delay(SHOW_SECONDS, function()
		if serial == mine then
			card.Visible = false
		end
	end)
end

-- Der erste Stand beim Beitritt ist kein Wechsel.
local shownLayer: number? = player:GetAttribute(LAYER_ATTRIBUTE) :: number?

player:GetAttributeChangedSignal(LAYER_ATTRIBUTE):Connect(function()
	local layer = player:GetAttribute(LAYER_ATTRIBUTE)
	if type(layer) ~= "number" then
		return
	end
	local previous = shownLayer
	shownLayer = layer
	if previous == nil or previous == layer then
		return
	end
	local label = UiText.get("level.label", { n = layer })
	local key = "level." .. layer .. ".name"
	local name = UiText.get(key)
	if name == key then
		show(nil, label)
	else
		show(label, name)
	end
end)

player:GetAttributeChangedSignal(HINT_ATTRIBUTE):Connect(function()
	show(nil, UiText.get("hud.travel.notOpen"))
end)

local mouse = player:GetMouse()
local function ignoreEdges(child: Instance)
	if child.Name == EDGE_FOLDER_NAME then
		mouse.TargetFilter = child
	end
end
Workspace.ChildAdded:Connect(ignoreEdges)
local existing = Workspace:FindFirstChild(EDGE_FOLDER_NAME)
if existing then
	ignoreEdges(existing)
end

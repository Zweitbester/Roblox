--!strict
-- SideBar: gemeinsame Menü-Knopfleiste am linken Rand (T-0056): Inventar und Werte. Die Trank-Knöpfe liegen
-- an der Skill-Leiste (ui/PotionView), weil der linke Daumen im Kampf am Joystick ist. Die Knöpfe stapeln sich nach order und bleiben mittig; rechts unten (Angriff,
-- Sprung) und unten Mitte (Skills, EXP) bleiben frei. Nur Darstellung.

local Players = game:GetService("Players")

local UiKit = require(script.Parent.UiKit)
local UiTheme = require(script.Parent.UiTheme)

local GUI_NAME = "SideBar"
local DISPLAY_ORDER = 4
local WIDTH = 120
local EDGE = 8
local GAP = 8
local CENTER_Y = 0.45 -- etwas über der Mitte: Abstand zum Daumen-Joystick auf dem Handy

local SideBar = {}

-- Reihenfolge von oben nach unten.
SideBar.order = { inventory = 1, stats = 2 }

local column: Frame? = nil

local function getColumn(): Frame
	if column then
		return column
	end
	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local frame: Frame = UiKit.new("Frame", {
		Name = "Column",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, EDGE, CENTER_Y, 0),
		Size = UDim2.fromOffset(WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	UiKit.new("UIListLayout", {
		Padding = UDim.new(0, GAP),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, frame)
	column = frame -- vor dem Warten merken: zwei Skripte dürfen nicht zwei Leisten anlegen
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return frame
end

-- Neuer Knopf; Beschriftung und Sichtbarkeit setzt der Aufrufer.
function SideBar.add(name: string, order: number, onActivated: () -> ()): TextButton
	local button = UiKit.button(name, getColumn())
	button.LayoutOrder = order
	button.Size = UDim2.fromOffset(WIDTH, UiTheme.size.touchTarget)
	button.TextSize = UiTheme.textSize.body
	button.Activated:Connect(onActivated)
	return button
end

return SideBar

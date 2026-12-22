--!strict
-- StatHintView: Hinweise auf freie Statpunkte (T-0056): Zahl am Knopf der Seitenleiste (pulsiert, solange
-- Punkte übrig sind) und eine kurze Einblendung beim Stufenaufstieg. Keine Eingabe. Nur Darstellung.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

local GUI_NAME = "StatHint"
local DISPLAY_ORDER = 6
local TOP_FRACTION = 0.3 -- unter der Ebenen-Einblendung (LayerNotice)
local WIDTH_FRACTION = 0.7
local MAX_WIDTH = 420
local SHOW_SECONDS = 5
local BADGE_SIZE = 28
local PULSE_SECONDS = 0.8
local PULSE_SCALE = 1.2

local colors = UiTheme.colors

export type View = {
	setPoints: (points: number) -> (),
	levelUp: (level: number, points: number) -> (),
}

local StatHintView = {}

function StatHintView.new(button: TextButton): View
	local badge: TextLabel = UiKit.label({
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -BADGE_SIZE / 4, 0, BADGE_SIZE / 4),
		Size = UDim2.fromOffset(BADGE_SIZE, BADGE_SIZE),
		BackgroundColor3 = colors.gold,
		BackgroundTransparency = 0,
		TextColor3 = colors.onGold,
		TextSize = UiTheme.textSize.small,
		Font = UiTheme.fontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		Visible = false,
		ZIndex = 2,
	}, button)
	UiKit.new("UICorner", { CornerRadius = UDim.new(1, 0) }, badge)
	local scale: UIScale = UiKit.new("UIScale", { Scale = 1 }, badge)
	local pulse = TweenService:Create(
		scale,
		TweenInfo.new(PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = PULSE_SCALE }
	)

	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local toast: TextLabel = UiKit.label({
		Name = "LevelUp",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, TOP_FRACTION),
		Size = UDim2.fromScale(WIDTH_FRACTION, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = UiTheme.surfaceTransparency,
		Font = UiTheme.fontBold,
		TextXAlignment = Enum.TextXAlignment.Center,
		Visible = false,
	}, gui)
	UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, math.huge) }, toast)
	UiKit.addCorner(toast)
	UiKit.addStroke(toast, colors.gold, UiTheme.size.stroke)
	UiKit.addPadding(toast, UiTheme.size.gap)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local toastToken = 0
	local view = {} :: View

	function view.setPoints(points: number)
		badge.Visible = points > 0
		badge.Text = tostring(points)
		if points > 0 and not GuiService.ReducedMotionEnabled then
			pulse:Play()
		else
			pulse:Cancel()
			scale.Scale = 1
		end
	end

	function view.levelUp(level: number, points: number)
		toastToken += 1
		local token = toastToken
		toast.Text = UiText.get("ui.stats.levelUp", { level = level, points = points })
		toast.Visible = true
		task.delay(SHOW_SECONDS, function()
			if token == toastToken then
				toast.Visible = false
			end
		end)
	end

	return view
end

return StatHintView

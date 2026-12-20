--!strict
-- ExpBarView: EXP-Leiste am unteren Bildrand (T-0038): Stufe, Erfahrung in der Stufe, Erfahrungsschuld (D-0021).
-- Nur Darstellung; die Zahlen kommen vom Server (ExpBar.client). Farbe nie allein: Text nennt Stufe, EP und
-- Schuld; die Schuld erscheint zusätzlich als Streifen am unteren Rand der Leiste. Keine Eingaben, nimmt
-- keine Auswahl (Gamepad) und blockiert keine Berührung. Wireframe: design/ui/hud.md.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpBarRules = require(ReplicatedStorage.Shared.ExpBarRules)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

export type View = {
	update: (model: ExpBarRules.Model?) -> (),
	destroy: () -> (),
}

local GUI_NAME = "ExpBar"
local DISPLAY_ORDER = 6 -- über der Skill-Leiste (5), unter den Fenstern (15 und 20)
local WIDTH_FRACTION = 0.5
local MAX_WIDTH = 560
local BOTTOM_GAP = 2
local DEBT_STRIPE_HEIGHT = 4
local FILL_TRANSPARENCY = 0.1

local colors = UiTheme.colors
local sizes = UiTheme.size

local ExpBarView = {}

function ExpBarView.new(): View
	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		Enabled = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local holder: Frame = UiKit.new("Frame", {
		Name = "Holder",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -BOTTOM_GAP),
		Size = UDim2.new(WIDTH_FRACTION, 0, 0, sizes.expBar),
		BackgroundColor3 = colors.barBack,
		BackgroundTransparency = 0.2,
		Active = false,
	}, gui)
	UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(MAX_WIDTH, sizes.expBar) }, holder)
	UiKit.addCorner(holder)
	UiKit.addStroke(holder, colors.textMuted, 1)
	local fill: Frame = UiKit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.gold,
		BackgroundTransparency = FILL_TRANSPARENCY,
		BorderSizePixel = 0,
	}, holder)
	UiKit.addCorner(fill)
	local debtStripe: Frame = UiKit.new("Frame", {
		Name = "DebtStripe",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(0, 0, 0, DEBT_STRIPE_HEIGHT),
		BackgroundColor3 = colors.error,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, holder)
	local label = UiKit.label({
		Name = "Text",
		Size = UDim2.fromScale(1, 1),
		TextSize = UiTheme.textSize.small,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
		TextTruncate = Enum.TextTruncate.AtEnd,
		Font = UiTheme.fontBold,
		TextStrokeColor3 = colors.barBack,
		TextStrokeTransparency = 0.2,
		ZIndex = 3,
	}, holder)

	local view = {} :: View

	function view.update(model: ExpBarRules.Model?)
		if model == nil then
			gui.Enabled = false
			return
		end
		local parts = { UiText.get("hud.exp.level", { level = model.level }) }
		if model.maxLevel or model.xpToNext == nil then
			table.insert(parts, UiText.get("hud.exp.max"))
		else
			table.insert(
				parts,
				UiText.get("hud.exp.progress", { xp = model.xp, next = model.xpToNext })
			)
		end
		if model.debt > 0 then
			table.insert(parts, UiText.get("hud.exp.debt", { debt = model.debt }))
		end
		label.Text = table.concat(parts, "  ·  ")
		UiKit.set(fill, "Size", UDim2.fromScale(model.fraction, 1))
		UiKit.set(debtStripe, "Size", UDim2.new(model.debtFraction, 0, 0, DEBT_STRIPE_HEIGHT))
		debtStripe.Visible = model.debt > 0
		gui.Enabled = true
	end

	function view.destroy()
		gui:Destroy()
	end

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return view
end

return ExpBarView

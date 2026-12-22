--!strict
-- PotionView: Heil- und Manatrank-Knopf an der Skill-Leiste (T-0055): Anzahl, Abklingzeit, ausgegraut ohne
-- Trank, Taste Q / F, Gamepad LT / LB+LT. Die Lage bestimmt SkillBarView. Welcher Trank genommen wird, steht
-- in Shared.PotionChoice; ob er wirkt, entscheidet der Server. Der Manatrank-Knopf erscheint nur, wenn man
-- Manatränke besitzt. Texte: data/localization/consumables.json.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local KeyBindings = require(ReplicatedStorage.Shared.KeyBindings)
local PotionChoice = require(ReplicatedStorage.Shared.PotionChoice)
local ConsumableClient = require(script.Parent.Parent.ConsumableClient)
local InventoryClient = require(script.Parent.Parent.InventoryClient)
local SkillClient = require(script.Parent.Parent.SkillClient)
local InputPriority = require(script.Parent.InputPriority)
local SkillFormat = require(script.Parent.SkillFormat)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

local KEYS: { [string]: Enum.KeyCode } =
	{ heal = KeyBindings.potions.heal, mana = KeyBindings.potions.mana }
local PAD_KEY = KeyBindings.potions.gamepad
local PAD_MODIFIER = KeyBindings.potions.gamepadModifier -- wie bei den Skill-Slots 4 bis 6
local KEY_ACTION_PREFIX = "PotionKey_"
local PAD_ACTION = "PotionPad"
local SYMBOLS: { [string]: string } = { heal = "✚", mana = "◆" }
local ACCENTS: { [string]: Color3 } = { heal = UiTheme.colors.ranged, mana = UiTheme.colors.mana }
local DIM_TRANSPARENCY = 0.5
local SHADE_TRANSPARENCY = 0.35
local SYMBOL_TEXT_SIZE = 26

local colors = UiTheme.colors
local sizes = UiTheme.size

export type Slot = {
	group: string,
	button: TextButton,
	update: (touch: boolean, gamepad: boolean) -> (),
}

export type View = {
	heal: Slot,
	mana: Slot,
	destroy: () -> (),
}

local PotionView = {}

local function stacks(): { PotionChoice.Stack }
	local view = InventoryClient.getView()
	return if view then view.stacks else {}
end

local function currentAndMax(group: string): (number, number)
	if group == "mana" then
		return SkillClient.resourceAmount(SkillClient.getResources(), "mana")
	end
	local character = Players.LocalPlayer.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if humanoid then
		return humanoid.Health, humanoid.MaxHealth
	end
	return 0, 0
end

local function modifierHeld(): boolean
	for _, pad in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(pad, PAD_MODIFIER) then
			return true
		end
	end
	return false
end

-- say: Meldung in der Hinweiszeile der Skill-Leiste.
function PotionView.new(say: (text: string, isError: boolean) -> ()): View
	local function activate(group: string)
		local skills = SkillClient.getView()
		if skills == nil then
			return -- noch kein Charakter
		end
		local current, max = currentAndMax(group)
		local stackId = PotionChoice.choose(
			ConsumableClient.getConfig(),
			stacks(),
			group,
			skills.level,
			current,
			max
		)
		if stackId == nil then
			say(UiText.get("item.use.none." .. group), false)
			return
		end
		local ok, code, amount = ConsumableClient.use(stackId)
		local key = PotionChoice.messageKey(ok, code, group)
		if key then
			say(UiText.get(key, { amount = amount or 0 }), not ok)
		end
	end

	local function build(group: string): Slot
		local button = UiKit.button("Potion_" .. group)
		button.Size = UDim2.fromOffset(sizes.slot, sizes.slot)
		button.Selectable = false -- Gamepad nutzt LT, nicht die Auswahl
		button.AutoButtonColor = false
		button.Text = ""
		local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = ACCENTS[group]
		local fill: Frame = UiKit.new("Frame", {
			Name = "CooldownFill",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = colors.barBack,
			BackgroundTransparency = SHADE_TRANSPARENCY,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, button)
		UiKit.addCorner(fill)
		local function text(name: string, props: { [string]: any }): TextLabel
			props.Name = name
			props.TextWrapped = false
			props.Font = UiTheme.fontBold
			props.TextStrokeColor3 = colors.barBack
			props.TextStrokeTransparency = 0.2
			props.ZIndex = props.ZIndex or 3
			return UiKit.label(props, button)
		end
		local symbol = text("Symbol", {
			Size = UDim2.fromScale(1, 1),
			Text = SYMBOLS[group],
			TextSize = SYMBOL_TEXT_SIZE,
			TextColor3 = ACCENTS[group],
			TextXAlignment = Enum.TextXAlignment.Center,
		})
		local count = text("Count", {
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -3, 1, 0),
			Size = UDim2.fromScale(0.7, 0.35),
			TextSize = UiTheme.textSize.small,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		local keyLabel = text("Key", {
			Position = UDim2.fromOffset(3, 0),
			Size = UDim2.fromScale(0.9, 0.35),
			TextSize = UiTheme.textSize.small,
			TextColor3 = colors.textMuted,
		})
		local time = text("Time", {
			Size = UDim2.fromScale(1, 1),
			TextSize = UiTheme.textSize.button,
			TextXAlignment = Enum.TextXAlignment.Center,
			ZIndex = 4,
		})
		button.Activated:Connect(function()
			activate(group)
		end)

		local function update(touch: boolean, gamepad: boolean)
			local amount = PotionChoice.count(ConsumableClient.getConfig(), stacks(), group)
			local remaining, total = ConsumableClient.cooldown(group)
			local empty = amount == 0
			local hint = ""
			if gamepad then
				hint = SkillFormat.keyLabel(PAD_KEY.Name)
				if group == "mana" then
					hint = SkillFormat.keyLabel(PAD_MODIFIER.Name) .. "+" .. hint
				end
			elseif not touch then
				hint = SkillFormat.keyLabel(KEYS[group].Name)
			end
			UiKit.set(keyLabel, "Text", hint)
			UiKit.set(count, "Text", UiText.get("item.use.count", { amount = amount }))
			UiKit.set(button, "BackgroundTransparency", if empty then DIM_TRANSPARENCY else 0)
			UiKit.set(
				symbol,
				"TextTransparency",
				if empty or remaining > 0 then DIM_TRANSPARENCY else 0
			)
			UiKit.set(stroke, "Color", if empty then colors.textMuted else ACCENTS[group])
			fill.Size = UDim2.fromScale(1, SkillFormat.cooldownFraction(remaining, total))
			UiKit.set(time, "Text", SkillFormat.cooldownText(remaining))
		end

		return { group = group, button = button, update = update }
	end

	local view: View
	local heal = build("heal")
	local mana = build("mana")

	for group, key in KEYS do
		ContextActionService:BindActionAtPriority(
			KEY_ACTION_PREFIX .. group,
			function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
				if state == Enum.UserInputState.Begin then
					task.spawn(activate, group)
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			InputPriority.value,
			key
		)
	end
	ContextActionService:BindActionAtPriority(
		PAD_ACTION,
		function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
			if state == Enum.UserInputState.Begin then
				task.spawn(activate, if modifierHeld() then "mana" else "heal")
			end
			return Enum.ContextActionResult.Sink
		end,
		false,
		InputPriority.value,
		PAD_KEY
	)

	view = {
		heal = heal,
		mana = mana,
		destroy = function()
			for group in KEYS do
				ContextActionService:UnbindAction(KEY_ACTION_PREFIX .. group)
			end
			ContextActionService:UnbindAction(PAD_ACTION)
			heal.button:Destroy()
			mana.button:Destroy()
		end,
	}
	return view
end

return PotionView

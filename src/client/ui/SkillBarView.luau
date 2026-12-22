--!strict
-- SkillBarView: Skill-Leiste im Spielbild (T-0019, UI-Teil): sechs Slots mit Zustand (leer, bereit, Abklingzeit,
-- keine Ressource, lädt auf), Tastenhinweis je Gerät, Ressourcenbalken Wut/Energie/Mana, Knopf zum Skillbaum und
-- eine Hinweiszeile für Ablehnungen, daneben die Trank-Knöpfe (ui/PotionView, T-0055). Nur Darstellung: die Daten kommen von SkillClient, ein Tippen ruft
-- SkillClient.activate auf (der Server entscheidet).
-- Touch: Knöpfe im Bogen links über dem Angriffsknopf aus CombatInput (Roblox-UI-Knopf der
-- ContextActionService); Daumenfelder von Joystick und Sprungknopf bleiben frei. PC/Gamepad: Leiste unten Mitte.
-- Wireframe und Maße: design/ui/skills.md. Alle Texte über UiText.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PotionChoice = require(game:GetService("ReplicatedStorage").Shared.PotionChoice)
local ConsumableClient = require(script.Parent.Parent.ConsumableClient)
local InventoryClient = require(script.Parent.Parent.InventoryClient)
local SkillClient = require(script.Parent.Parent.SkillClient)
local PotionView = require(script.Parent.PotionView)
local SkillFormat = require(script.Parent.SkillFormat)
local SkillText = require(script.Parent.SkillText)
local SkillView = require(script.Parent.SkillView)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

export type View = {
	destroy: () -> (),
}

-- Kurzname der Taste/des Knopfs, die den Skillbaum öffnen (nur für die Beschriftung des Knopfs).
export type TreeKeys = { keyboard: string, gamepad: string }

-- Knopf "Klassen" neben dem Skillbaum-Knopf (T-0034): Rückruf zum Öffnen und Tastenhinweise.
export type ClassesButton = { onOpen: () -> (), keys: TreeKeys }

local GUI_NAME = "SkillBar"
local DISPLAY_ORDER = 5 -- unter Skillbaum (20) und Charaktererstellung (10)
local ATTACK_ACTION = "CombatBasicAttack" -- Name der Aktion in CombatInput.client.luau
local ATTACK_SIZE_FALLBACK = 100
local ATTACK_CENTER_FALLBACK = Vector2.new(70, 100) -- Abstand der Mitte von rechts unten
local SLOT_GAP = 8
local PER_RING = 3
local RINGS = 2
local ARC_START_LANDSCAPE = 180
local ARC_SPAN_LANDSCAPE = 90
local ARC_START_PORTRAIT = 135
local ARC_SPAN_PORTRAIT = 45
-- Trank-Knöpfe: angehoben, damit sie über den Ressourcenbalken (quer) bzw. neben der Seitenleiste (hoch) liegen
local POTION_ANGLE_LANDSCAPE = 160
local POTION_ANGLE_PORTRAIT = 112
local TOP_MARGIN = 8
local TREE_BUTTON_WIDTH = 120
local TREE_BUTTON_HEIGHT = 56
local EDGE = 8
local BAR_WIDTH = 280
local INFO_WIDTH = 340
local INFO_HEIGHT = 44
local MESSAGE_SECONDS = 2.5
local RANK_UP_SECONDS = 4
local RANK_UP_HEIGHT = 44
local DIM_TRANSPARENCY = 0.5
local COOLDOWN_SHADE_TRANSPARENCY = 0.35
local SYMBOL_TEXT_SIZE = 22
local TIME_TEXT_SIZE = 20

local colors = UiTheme.colors
local sizes = UiTheme.size

type SlotWidgets = {
	button: TextButton,
	stroke: UIStroke,
	fill: Frame,
	symbol: TextLabel,
	time: TextLabel,
	key: TextLabel,
	branch: TextLabel,
	rank: TextLabel,
	warn: TextLabel,
}

type BarWidgets = {
	root: Frame,
	fill: Frame,
	text: TextLabel,
	resource: string,
	stroke: UIStroke,
}

local SkillBarView = {}

local function isTouchMode(): boolean
	if not UserInputService.TouchEnabled then
		return false
	end
	local last = UserInputService:GetLastInputType()
	if last == Enum.UserInputType.Touch then
		return true
	end
	local name = last.Name
	if
		string.sub(name, 1, 5) == "Mouse"
		or string.sub(name, 1, 7) == "Gamepad"
		or last == Enum.UserInputType.Keyboard
	then
		return false
	end
	return not UserInputService.KeyboardEnabled -- noch keine Eingabe: Gerät entscheidet
end

local function branchColor(branch: string?): Color3
	if branch == "melee" then
		return colors.melee
	elseif branch == "ranged" then
		return colors.ranged
	elseif branch == "magic" then
		return colors.magic
	end
	return colors.textMuted
end

function SkillBarView.new(
	onOpenTree: () -> (),
	treeKeys: TreeKeys,
	classesButtonInfo: ClassesButton?
): View
	local config = SkillClient.getConfig()
	local keyboardKeys = config.cast.input.keyboard
	local padBase = config.cast.input.gamepad.base
	local padModifier = config.cast.input.gamepad.modifier
	local slotCount = config.maxSlots

	local nameCache: { [string]: string } = {}
	local function skillName(skillId: string): string
		local cached = nameCache[skillId]
		if cached then
			return cached
		end
		local text = SkillText.skillName(skillId)
		nameCache[skillId] = text
		return text
	end

	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		Enabled = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})

	-- Unten Mitte: Hinweiszeile, Balken, Slot-Leiste (skaliert über UIScale) -------------------------
	local bottom: Frame = UiKit.new("Frame", {
		Name = "Bottom",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -(EDGE + sizes.expBar)), -- unter der Leiste liegt die EXP-Leiste (T-0038)
		Size = UDim2.fromOffset(BAR_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, gui)
	local uiScale: UIScale = UiKit.new("UIScale", { Scale = 1 }, bottom)
	UiKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Vertical,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Bottom,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, sizes.gap / 3),
	}, bottom)

	local infoLabel = UiKit.label({
		Name = "Info",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(INFO_WIDTH, INFO_HEIGHT),
		TextSize = UiTheme.textSize.small,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeColor3 = colors.barBack,
		TextStrokeTransparency = 0.4,
		Text = "",
	}, bottom)

	-- Meldung bei Rang-Aufstieg (Gold, über der Hinweiszeile)
	local rankUpLabel = UiKit.label({
		Name = "RankUp",
		LayoutOrder = 0,
		Size = UDim2.fromOffset(INFO_WIDTH, RANK_UP_HEIGHT),
		TextSize = UiTheme.textSize.body,
		Font = UiTheme.fontBold,
		TextColor3 = colors.gold,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		TextStrokeColor3 = colors.barBack,
		TextStrokeTransparency = 0.2,
		Text = "",
		Visible = false,
	}, bottom)
	local rankUpUntil = 0

	local bars: { BarWidgets } = {}
	local function makeBar(resource: string, order: number, color: Color3)
		local root: Frame = UiKit.new("Frame", {
			Name = "Bar_" .. resource,
			LayoutOrder = order,
			Size = UDim2.fromOffset(BAR_WIDTH, sizes.bar),
			BackgroundColor3 = colors.barBack,
			BackgroundTransparency = 0.2,
		}, bottom)
		UiKit.addCorner(root)
		local barStroke = UiKit.addStroke(root, colors.textMuted, 1)
		local fill: Frame = UiKit.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
		}, root)
		UiKit.addCorner(fill)
		local text = UiKit.label({
			Name = "Text",
			Size = UDim2.fromScale(1, 1),
			TextSize = UiTheme.textSize.small,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			TextStrokeColor3 = colors.barBack,
			TextStrokeTransparency = 0.2,
			Font = UiTheme.fontBold,
		}, root)
		table.insert(
			bars,
			{ root = root, fill = fill, text = text, resource = resource, stroke = barStroke }
		)
	end
	makeBar("rage", 1, colors.rage)
	makeBar("energy", 2, colors.energy)
	makeBar("mana", 3, colors.mana)

	local slotBar: Frame = UiKit.new("Frame", {
		Name = "SlotBar",
		LayoutOrder = 4,
		Size = UDim2.fromOffset(slotCount * sizes.slot + (slotCount - 1) * SLOT_GAP, sizes.slot),
		BackgroundTransparency = 1,
	}, bottom)
	UiKit.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, SLOT_GAP),
	}, slotBar)

	-- Skillbaum-Knopf ------------------------------------------------------------------------------
	local treeButton = UiKit.button("OpenTree", gui)
	treeButton.Size = UDim2.fromOffset(TREE_BUTTON_WIDTH, TREE_BUTTON_HEIGHT)
	treeButton.Selectable = false
	treeButton.Text = UiText.get("ui.skill.open")
	treeButton.Activated:Connect(onOpenTree)

	-- Klassen-Knopf (links neben dem Skillbaum-Knopf, gleiche Größe)
	local classesButton: TextButton? = nil
	if classesButtonInfo then
		local created = UiKit.button("OpenClasses", gui)
		created.Size = UDim2.fromOffset(TREE_BUTTON_WIDTH, TREE_BUTTON_HEIGHT)
		created.Selectable = false
		created.Text = UiText.get("ui.class.open")
		created.Activated:Connect(classesButtonInfo.onOpen)
		classesButton = created
	end

	-- Slots ----------------------------------------------------------------------------------------
	local slots: { SlotWidgets } = {}
	local hoverSlot: number? = nil
	local messageText = ""
	local messageUntil = 0
	local messageIsError = false

	local function showMessage(text: string, isError: boolean)
		messageText = text
		messageIsError = isError
		messageUntil = os.clock() + MESSAGE_SECONDS
	end

	-- "Nicht genug Wut/Energie/Mana." für den Skill im Slot (allgemeiner Text, wenn die Ressource unbekannt ist).
	local function noResourceText(slot: number): string
		local state = SkillClient.getSlots()[slot]
		local resource = if state then state.resource else nil
		if resource == nil then
			return UiText.get("skill.reject.noResource")
		end
		return UiText.get("skill.reject.noResource." .. resource)
	end

	local function onSlotActivated(slot: number)
		local ok, reason = SkillClient.activate(slot)
		if ok or reason == "cooldown" then
			return -- Abklingzeit sieht man am Knopf, keine Meldung
		end
		if reason == "emptySlot" then
			showMessage(UiText.get("ui.skill.emptyHint"), false)
		elseif reason == "noResource" then
			showMessage(noResourceText(slot), true)
		else
			showMessage(UiText.get("skill.answer." .. reason), true)
		end
	end

	for slot = 1, slotCount do
		local button = UiKit.button("Slot" .. slot, slotBar)
		button.LayoutOrder = slot
		button.Size = UDim2.fromOffset(sizes.slot, sizes.slot)
		button.Selectable = false -- Gamepad nutzt X, Y, RB (SkillInput), nicht die Auswahl
		button.Text = ""
		button.AutoButtonColor = false
		local stroke = button:FindFirstChildOfClass("UIStroke") :: UIStroke
		local fill: Frame = UiKit.new("Frame", {
			Name = "CooldownFill",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromScale(0, 1),
			Size = UDim2.fromScale(1, 0),
			BackgroundColor3 = colors.barBack,
			BackgroundTransparency = COOLDOWN_SHADE_TRANSPARENCY,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, button)
		UiKit.addCorner(fill)
		local function corner(name: string, anchor: Vector2, textSize: number): TextLabel
			return UiKit.label({
				Name = name,
				AnchorPoint = anchor,
				Position = UDim2.fromScale(anchor.X, anchor.Y),
				Size = UDim2.fromScale(0.6, 0.4),
				TextSize = textSize,
				TextWrapped = false,
				Font = UiTheme.fontBold,
				TextXAlignment = if anchor.X == 0
					then Enum.TextXAlignment.Left
					else Enum.TextXAlignment.Right,
				TextYAlignment = if anchor.Y == 0
					then Enum.TextYAlignment.Top
					else Enum.TextYAlignment.Bottom,
				ZIndex = 3,
			}, button)
		end
		local symbol = UiKit.label({
			Name = "Symbol",
			Size = UDim2.fromScale(1, 1),
			TextSize = SYMBOL_TEXT_SIZE,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Font = UiTheme.fontBold,
			ZIndex = 3,
		}, button)
		local timeLabel = UiKit.label({
			Name = "Time",
			Size = UDim2.fromScale(1, 1),
			TextSize = TIME_TEXT_SIZE,
			TextXAlignment = Enum.TextXAlignment.Center,
			TextWrapped = false,
			Font = UiTheme.fontBold,
			TextStrokeColor3 = colors.barBack,
			TextStrokeTransparency = 0.2,
			ZIndex = 4,
		}, button)
		local keyLabel = corner("Key", Vector2.new(0, 0), UiTheme.textSize.small)
		keyLabel.TextColor3 = colors.textMuted
		local branchLabel = corner("Branch", Vector2.new(1, 0), UiTheme.textSize.small)
		local rankLabel = corner("Rank", Vector2.new(1, 1), UiTheme.textSize.small)
		local warnLabel = corner("Warn", Vector2.new(0, 1), UiTheme.textSize.small)
		warnLabel.TextColor3 = colors.error
		warnLabel.Text = "!"
		button.Activated:Connect(function()
			onSlotActivated(slot)
		end)
		button.MouseEnter:Connect(function()
			hoverSlot = slot
		end)
		button.MouseLeave:Connect(function()
			if hoverSlot == slot then
				hoverSlot = nil
			end
		end)
		slots[slot] = {
			button = button,
			stroke = stroke,
			fill = fill,
			symbol = symbol,
			time = timeLabel,
			key = keyLabel,
			branch = branchLabel,
			rank = rankLabel,
			warn = warnLabel,
		}
	end

	-- Trank-Knöpfe (T-0055): am PC und Gamepad hinter den Slots, auf Touch außen neben dem Bogen.
	local potions = PotionView.new(showMessage)
	local manaPotionShown = false

	local function hasManaPotion(): boolean
		local inventory = InventoryClient.getView()
		return inventory ~= nil
			and PotionChoice.count(ConsumableClient.getConfig(), inventory.stacks, "mana") > 0
	end

	-- Lage ----------------------------------------------------------------------------------------
	local lastLayoutKey = ""
	local touchMode = false
	local gamepadMode = false

	local function attackButton(): GuiObject?
		local button = ContextActionService:GetButton(ATTACK_ACTION)
		if button and button:IsDescendantOf(game) then
			return button :: GuiObject
		end
		return nil
	end

	local function layoutSlots(layoutKey: string)
		lastLayoutKey = layoutKey
		local viewport = gui.AbsoluteSize
		local scale = UiTheme.scaleFor(viewport.Y)
		uiScale.Scale = scale
		treeButton.AnchorPoint = if touchMode then Vector2.new(1, 0) else Vector2.new(1, 1)
		treeButton.Position = if touchMode
			then UDim2.new(1, -EDGE, 0, EDGE)
			else UDim2.new(1, -EDGE, 1, -EDGE)
		if classesButton then
			classesButton.AnchorPoint = treeButton.AnchorPoint
			classesButton.Position = if touchMode
				then UDim2.new(1, -(2 * EDGE + TREE_BUTTON_WIDTH), 0, EDGE)
				else UDim2.new(1, -(2 * EDGE + TREE_BUTTON_WIDTH), 1, -EDGE)
		end

		-- Balken nur mit Ressource (Wut, Energie, Mana)
		slotBar.Visible = not touchMode
		manaPotionShown = hasManaPotion()
		potions.mana.button.Visible = manaPotionShown
		if not touchMode then
			local barSlots = slotCount + (if manaPotionShown then 2 else 1)
			local barWidth = barSlots * sizes.slot + (barSlots - 1) * SLOT_GAP
			slotBar.Size = UDim2.fromOffset(barWidth, sizes.slot)
			for index, potion in { potions.heal, potions.mana } do
				potion.button.Parent = slotBar
				potion.button.LayoutOrder = slotCount + index
				potion.button.AnchorPoint = Vector2.zero
				potion.button.Size = UDim2.fromOffset(sizes.slot, sizes.slot)
			end
			-- Schmale Fenster: Menü-Knöpfe rücken über die Leiste, statt sie zu verdecken.
			local menuLeft = viewport.X - (3 * EDGE + 2 * TREE_BUTTON_WIDTH)
			if (viewport.X + barWidth * scale) / 2 > menuLeft then
				local y = -(EDGE + sizes.expBar + sizes.slot * scale + sizes.gap)
				treeButton.Position = UDim2.new(1, -EDGE, 1, y)
				if classesButton then
					classesButton.Position = UDim2.new(1, -(2 * EDGE + TREE_BUTTON_WIDTH), 1, y)
				end
			end
			for _, widgets in slots do
				widgets.button.Parent = slotBar
				widgets.button.AnchorPoint = Vector2.zero
				widgets.button.Size = UDim2.fromOffset(sizes.slot, sizes.slot)
			end
			return
		end

		local attack = attackButton()
		local attackSize = ATTACK_SIZE_FALLBACK
		local center = Vector2.new(viewport.X, viewport.Y) - ATTACK_CENTER_FALLBACK
		if attack then
			attackSize = math.max(attack.AbsoluteSize.X, 1)
			center = attack.AbsolutePosition - gui.AbsolutePosition + attack.AbsoluteSize / 2
		end
		local portrait = viewport.X < viewport.Y
		local topLimit = TOP_MARGIN + TREE_BUTTON_HEIGHT + TOP_MARGIN
		local layout = SkillFormat.arcLayout(
			attackSize,
			sizes.slot * math.max(1, scale),
			SLOT_GAP,
			PER_RING,
			RINGS,
			center.Y - topLimit,
			if portrait then ARC_START_PORTRAIT else ARC_START_LANDSCAPE,
			if portrait then ARC_SPAN_PORTRAIT else ARC_SPAN_LANDSCAPE
		)
		for slot, widgets in slots do
			local point = layout.positions[slot]
			widgets.button.Parent = gui
			widgets.button.AnchorPoint = Vector2.new(0.5, 0.5)
			widgets.button.Size = UDim2.fromOffset(layout.slotSize, layout.slotSize)
			widgets.button.Position = UDim2.fromOffset(center.X + point.x, center.Y + point.y)
		end
		local healPoint, manaPoint = PotionChoice.touchPoints(
			layout.positions,
			layout.slotSize,
			SLOT_GAP,
			if portrait then POTION_ANGLE_PORTRAIT else POTION_ANGLE_LANDSCAPE
		)
		local potionPoints = { healPoint, manaPoint }
		for index, potion in { potions.heal, potions.mana } do
			local point = potionPoints[index]
			potion.button.Parent = gui
			potion.button.AnchorPoint = Vector2.new(0.5, 0.5)
			potion.button.Size = UDim2.fromOffset(layout.slotSize, layout.slotSize)
			potion.button.Position = UDim2.fromOffset(center.X + point.x, center.Y + point.y)
		end
	end

	local function hintFor(slot: number): string
		if touchMode then
			return ""
		elseif gamepadMode then
			return SkillFormat.padLabel(slot, padBase, padModifier)
		end
		return SkillFormat.keyboardLabel(slot, keyboardKeys)
	end

	-- Zeichnen (jedes Bild) -------------------------------------------------------------------------
	local function updateSlot(widgets: SlotWidgets, state: SkillClient.SlotState)
		local hasSkill = state.skillId ~= nil
		local branch = state.branch
		local accent = branchColor(branch)
		UiKit.set(widgets.key, "Text", hintFor(state.slot))
		UiKit.set(widgets.key, "Visible", not touchMode)

		if not hasSkill then
			UiKit.set(widgets.symbol, "Text", UiText.get("skill.slot.empty"))
			UiKit.set(widgets.symbol, "TextSize", UiTheme.textSize.small)
			UiKit.set(widgets.symbol, "TextColor3", colors.textMuted)
			UiKit.set(widgets.symbol, "TextTransparency", 0)
			UiKit.set(widgets.button, "BackgroundTransparency", DIM_TRANSPARENCY)
			UiKit.set(widgets.stroke, "Color", colors.textMuted)
			UiKit.set(widgets.stroke, "Thickness", 1)
			UiKit.set(widgets.branch, "Text", "")
			UiKit.set(widgets.rank, "Text", "")
			UiKit.set(widgets.warn, "Visible", false)
			UiKit.set(widgets.time, "Text", "")
			UiKit.set(widgets.fill, "Size", UDim2.fromScale(1, 0))
			return
		end

		local skillId = state.skillId :: string
		local isCooldown = state.state == "cooldown"
		local isNoResource = state.state == "noResource"
		local isCharging = state.state == "charging"
		UiKit.set(
			widgets.symbol,
			"Text",
			if isCharging then "…" else SkillFormat.abbreviation(skillName(skillId))
		)
		UiKit.set(widgets.symbol, "TextSize", SYMBOL_TEXT_SIZE)
		UiKit.set(widgets.symbol, "TextColor3", colors.text)
		UiKit.set(
			widgets.symbol,
			"TextTransparency",
			if isCooldown or isNoResource then DIM_TRANSPARENCY else 0
		)
		UiKit.set(widgets.button, "BackgroundTransparency", 0)
		UiKit.set(
			widgets.stroke,
			"Color",
			if isNoResource then colors.error elseif isCharging then colors.gold else accent
		)
		UiKit.set(
			widgets.stroke,
			"Thickness",
			if isCharging then sizes.strokeFocus else sizes.stroke
		)
		UiKit.set(widgets.branch, "Text", UiTheme.branchSymbol[branch or ""] or "")
		UiKit.set(widgets.branch, "TextColor3", accent)
		UiKit.set(widgets.rank, "Text", UiText.get("skill.rank.short", { rank = state.rank }))
		UiKit.set(widgets.warn, "Visible", isNoResource)

		local fraction = if isCooldown
			then SkillFormat.cooldownFraction(state.cooldownRemaining, state.cooldownTotal)
			else 0
		widgets.fill.Size = UDim2.fromScale(1, fraction)
		UiKit.set(
			widgets.time,
			"Text",
			if isCooldown then SkillFormat.cooldownText(state.cooldownRemaining) else ""
		)
	end

	local function updateBars()
		local resources = SkillClient.getResources()
		-- Nur Balken für Ressourcen, die ein belegter Skill braucht (ohne Skills: alle mit Höchstwert).
		local states = SkillClient.getSlots()
		local used: { [string]: boolean } = {}
		for _, state in states do
			if state.resource then
				used[state.resource] = true
			end
		end
		local maxima: { [string]: number } = {}
		for _, name in SkillView.RESOURCES do
			local _, maximum = SkillClient.resourceAmount(resources, name)
			maxima[name] = maximum
		end
		local visible: { [string]: boolean } = {}
		for _, name in SkillView.visibleResources(used, maxima) do
			visible[name] = true
		end
		local lacking = SkillView.lacking(states)
		for _, bar in bars do
			local current, maximum = SkillClient.resourceAmount(resources, bar.resource)
			local isLacking = lacking[bar.resource] == true
			UiKit.set(bar.root, "Visible", visible[bar.resource] == true)
			bar.fill.Size = UDim2.fromScale(SkillFormat.barFraction(current, maximum), 1)
			UiKit.set(bar.stroke, "Color", if isLacking then colors.error else colors.textMuted)
			UiKit.set(bar.stroke, "Thickness", if isLacking then sizes.strokeFocus else 1)
			local valueText = UiText.get("ui.skill.resource.value", {
				name = UiText.get("ui.skill.resource." .. bar.resource),
				current = math.floor(current),
				max = math.floor(maximum),
			})
			UiKit.set(bar.text, "Text", if isLacking then "! " .. valueText else valueText)
		end
	end

	local function infoFor(states: { SkillClient.SlotState }): (string, Color3)
		if os.clock() < messageUntil then
			return messageText, if messageIsError then colors.error else colors.text
		end
		local hovered = if hoverSlot then states[hoverSlot] else nil
		if hovered and hovered.skillId then
			local costKey = "skill.cost." .. (hovered.resource or "energy")
			local cooldownText = UiText.get("skill.cooldown", {
				seconds = SkillFormat.cooldownText(hovered.cooldownTotal),
			})
			return UiText.get("ui.skill.infoLine", {
				name = skillName(hovered.skillId),
				rank = hovered.rank,
				cost = UiText.get(costKey, { cost = hovered.cost }),
				cooldown = cooldownText,
			}),
				colors.text
		end
		return "", colors.text
	end

	local function currentLayoutKey(): string
		local attack = if touchMode then attackButton() else nil
		local position = if attack then attack.AbsolutePosition else Vector2.zero
		local size = if attack then attack.AbsoluteSize else Vector2.zero
		local viewport = gui.AbsoluteSize
		return string.format(
			"%s|%s|%.0f|%.0f|%.0f|%.0f|%.0f|%.0f",
			tostring(touchMode),
			tostring(hasManaPotion()),
			viewport.X,
			viewport.Y,
			position.X,
			position.Y,
			size.X,
			size.Y
		)
	end

	local function update()
		local visible = SkillClient.getView() ~= nil
		if gui.Enabled ~= visible then
			gui.Enabled = visible
		end
		if not visible then
			return
		end
		gamepadMode = UiKit.isGamepadInput(UserInputService:GetLastInputType())
		touchMode = isTouchMode()
		local key = currentLayoutKey()
		if key ~= lastLayoutKey then
			layoutSlots(key)
		end
		local treeKey = if touchMode
			then nil
			elseif gamepadMode then treeKeys.gamepad
			else treeKeys.keyboard
		UiKit.set(
			treeButton,
			"Text",
			if treeKey
				then UiText.get("ui.skill.openKey", { key = treeKey })
				else UiText.get("ui.skill.open")
		)
		if classesButton and classesButtonInfo then
			local classKey = if touchMode
				then nil
				elseif gamepadMode then classesButtonInfo.keys.gamepad
				else classesButtonInfo.keys.keyboard
			UiKit.set(
				classesButton,
				"Text",
				if classKey
					then UiText.get("ui.class.openKey", { key = classKey })
					else UiText.get("ui.class.open")
			)
		end
		local states = SkillClient.getSlots()
		for index, widgets in slots do
			updateSlot(widgets, states[index])
		end
		potions.heal.update(touchMode, gamepadMode)
		potions.mana.update(touchMode, gamepadMode)
		updateBars()
		UiKit.set(rankUpLabel, "Visible", os.clock() < rankUpUntil)
		local text, color = infoFor(states)
		UiKit.set(infoLabel, "Text", text)
		UiKit.set(infoLabel, "TextColor3", color)
	end

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local renderConnection = RunService.RenderStepped:Connect(update)
	local unsubscribe = SkillClient.onFeedback(
		function(eventName: string, _slot: number, _skillId: string, _value: number, code: string)
			if eventName == "Rejected" or eventName == "Cancelled" then
				local key = "skill.reject." .. code
				local text = UiText.get(key)
				if text ~= key then
					showMessage(text, true)
				end
			elseif eventName == "Charging" then
				showMessage(UiText.get("ui.skill.charging"), false)
			end
		end
	)

	local unsubscribeRankUp = SkillClient.onRankUp(
		function(skillId: string, rank: number, bonusIndex: number?)
			local line = UiText.get("skill.rankUp", { skill = skillName(skillId), rank = rank })
			if bonusIndex ~= nil then
				line ..= "\n" .. UiText.get(
					"skill.rankUp.bonus",
					{ bonus = SkillText.bonusLine(SkillClient.getConfig(), skillId, bonusIndex) }
				)
			end
			rankUpLabel.Text = line
			rankUpUntil = os.clock() + RANK_UP_SECONDS
		end
	)

	local view = {} :: View

	function view.destroy()
		renderConnection:Disconnect()
		unsubscribe()
		unsubscribeRankUp()
		potions.destroy()
		gui:Destroy()
	end

	return view
end

return SkillBarView

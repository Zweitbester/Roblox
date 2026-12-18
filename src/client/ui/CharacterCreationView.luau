--!strict
-- CharacterCreationView: Bildschirm "Charakter erschaffen" (T-0017, UI-Teil). Nur Darstellung und Navigation:
-- Schritt 1 Rasse, Schritt 2 Startklasse, Schritt 3 Bestätigen. Die Vorschau rechnet mit denselben
-- Regelmodulen wie der Server (CharacterPreview); entschieden wird erst durch den Server (onConfirm).
-- Bedienung: Touch und Maus (Schaltflächen), Gamepad (GuiService-Auswahl, B = zurück).
-- Wireframe und Ablauf: design/ui/character-creation.md. Alle Texte über UiText (Schlüssel).

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterPreview = require(ReplicatedStorage.Shared.CharacterPreview)
local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

export type ConfirmHandler = (raceId: string, classId: string) -> (boolean, string)

export type View = {
	show: () -> (),
	hide: () -> (),
	destroy: () -> (),
	isShown: () -> boolean,
}

local BACK_ACTION = "CharacterCreationBack"
local GUI_NAME = "CharacterCreation"
local DISPLAY_ORDER = 10
local STEP_COUNT = 3
local STEP_CONFIRM = 3
local PORTRAIT_LIST_FRACTION = 0.42
local WIDE_LIST_FRACTION = 0.38
local PANEL_FRACTION = UDim2.fromScale(0.96, 0.94)
local TITLE_HEIGHT = 36
local STEPS_HEIGHT = 32
local ROW_MIN_HEIGHT = 26
local ERROR_HEIGHT = 40
local DISABLED_TRANSPARENCY = 0.5

local STEP_KEYS = { "ui.char.step1", "ui.char.step2", "ui.char.step3" }
local STEP_HEADER_KEYS = {
	"ui.char.stepHeader.race",
	"ui.char.stepHeader.class",
	"ui.char.stepHeader.confirm",
}

local colors = UiTheme.colors
local sizes = UiTheme.size

local function new(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for name, value in props do
		instance[name] = value
	end
	if parent then
		instance.Parent = parent -- Parent zuletzt
	end
	return instance
end

local function addCorner(parent: Instance)
	new("UICorner", { CornerRadius = UDim.new(0, sizes.corner) }, parent)
end

local function addStroke(parent: Instance, color: Color3, thickness: number): UIStroke
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	}, parent)
end

local function sortedKeys(source: { [string]: any }): { string }
	local keys = {}
	for key in source do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local CharacterCreationView = {}

-- Baut den Bildschirm (zunächst verborgen). startRace/startClass sind die Vorauswahl.
function CharacterCreationView.new(rules: CharacterRules.Rules, onConfirm: ConfirmHandler): View
	local raceIds: { string } = table.clone(rules.races.order)
	local classIds: { string } = ClassRules.starterIds(rules.classes)
	table.sort(classIds, function(a: string, b: string): boolean
		return UiText.get("class." .. a .. ".name") < UiText.get("class." .. b .. ".name")
	end)

	local step = 1
	local selectedRace: string = raceIds[1]
	local selectedClass: string = classIds[1]
	local busy = false
	local errorKey: string? = nil
	local shown = false
	local itemButtons: { [string]: TextButton } = {}

	-- Gerüst ---------------------------------------------------------------------------------------
	local gui: ScreenGui = new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		Enabled = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local dim: Frame = new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = 0.35,
		Active = true, -- fängt Eingaben ab
	}, gui)
	local scaleHolder: Frame = new("Frame", {
		Name = "ScaleHolder",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, dim)
	local uiScale: UIScale = new("UIScale", { Scale = 1 }, scaleHolder)
	local panel: Frame = new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = PANEL_FRACTION,
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = UiTheme.surfaceTransparency,
	}, scaleHolder)
	addCorner(panel)
	addStroke(panel, colors.gold, sizes.stroke)
	new("UISizeConstraint", {
		MaxSize = Vector2.new(sizes.panelMaxWidth, sizes.panelMaxHeight),
	}, panel)
	new("UIPadding", {
		PaddingTop = UDim.new(0, sizes.padding),
		PaddingBottom = UDim.new(0, sizes.padding),
		PaddingLeft = UDim.new(0, sizes.padding),
		PaddingRight = UDim.new(0, sizes.padding),
	}, panel)

	local headerHeight = TITLE_HEIGHT + STEPS_HEIGHT
	local footerHeight = ERROR_HEIGHT + sizes.touchTarget

	local function label(props: { [string]: any }, parent: Instance): TextLabel
		local base: { [string]: any } = {
			BackgroundTransparency = 1,
			Font = UiTheme.font,
			TextColor3 = colors.text,
			TextSize = UiTheme.textSize.body,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextWrapped = true,
		}
		for key, value in props do
			base[key] = value
		end
		return new("TextLabel", base, parent)
	end

	-- Kopfzeile: Titel, Gamepad-Hinweis, Schrittanzeige
	local header: Frame = new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, headerHeight),
		BackgroundTransparency = 1,
	}, panel)
	label({
		Name = "Title",
		Size = UDim2.new(0.6, 0, 0, TITLE_HEIGHT),
		Text = UiText.get("ui.char.title"),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
		TextWrapped = false,
	}, header)
	local hint = label({
		Name = "GamepadHint",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.4, 0, 0, TITLE_HEIGHT),
		Text = UiText.get("ui.char.hintGamepad"),
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
	}, header)
	local stepLabels: { TextLabel } = {}
	local stepsRow: Frame = new("Frame", {
		Name = "Steps",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 0, STEPS_HEIGHT),
		BackgroundTransparency = 1,
	}, header)
	for index = 1, STEP_COUNT do
		stepLabels[index] = label({
			Name = "Step" .. index,
			Position = UDim2.fromScale((index - 1) / STEP_COUNT, 0),
			Size = UDim2.fromScale(1 / STEP_COUNT, 1),
			Text = UiText.get(STEP_KEYS[index]),
			TextSize = UiTheme.textSize.body,
		}, stepsRow)
	end

	-- Inhalt: Liste links, Details rechts (Hochformat: Liste oben)
	local body: Frame = new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, headerHeight + sizes.gap),
		Size = UDim2.new(1, 0, 1, -(headerHeight + footerHeight + 2 * sizes.gap)),
		BackgroundTransparency = 1,
	}, panel)

	local function scrollPane(name: string): ScrollingFrame
		local pane: ScrollingFrame = new("ScrollingFrame", {
			Name = name,
			BackgroundColor3 = colors.surfaceRaised,
			BackgroundTransparency = 0.3,
			BorderSizePixel = 0,
			AutomaticCanvasSize = Enum.AutomaticSize.Y,
			CanvasSize = UDim2.new(),
			ScrollBarThickness = sizes.gap / 2,
			ScrollingDirection = Enum.ScrollingDirection.Y,
			SelectionGroup = true,
		}, body)
		addCorner(pane)
		new("UIPadding", {
			PaddingTop = UDim.new(0, sizes.gap / 2),
			PaddingBottom = UDim.new(0, sizes.gap / 2),
			PaddingLeft = UDim.new(0, sizes.gap / 2),
			PaddingRight = UDim.new(0, sizes.gap),
		}, pane)
		new("UIListLayout", {
			Padding = UDim.new(0, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, pane)
		return pane
	end
	local listPane = scrollPane("List")
	local detailPane = scrollPane("Detail")

	-- Fußzeile: Fehlertext, Zurück, Weiter/Bestätigen
	local footer: Frame = new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, footerHeight),
		BackgroundTransparency = 1,
		SelectionGroup = true,
	}, panel)
	local errorLabel = label({
		Name = "Error",
		Size = UDim2.new(1, 0, 0, ERROR_HEIGHT),
		Text = "",
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.error,
	}, footer)

	local function button(name: string, parent: Instance): TextButton
		local b: TextButton = new("TextButton", {
			Name = name,
			AutoButtonColor = true,
			BackgroundColor3 = colors.surfaceRaised,
			Font = UiTheme.fontBold,
			TextSize = UiTheme.textSize.button,
			TextColor3 = colors.text,
			TextWrapped = true,
		}, parent)
		addCorner(b)
		addStroke(b, colors.textMuted, sizes.stroke)
		return b
	end

	local backButton = button("Back", footer)
	backButton.AnchorPoint = Vector2.new(0, 1)
	backButton.Position = UDim2.fromScale(0, 1)
	backButton.Size = UDim2.new(0.3, 0, 0, sizes.touchTarget)
	backButton.Text = UiText.get("ui.char.back")

	local nextButton = button("Next", footer)
	nextButton.AnchorPoint = Vector2.new(1, 1)
	nextButton.Position = UDim2.fromScale(1, 1)
	nextButton.Size = UDim2.new(0.6, 0, 0, sizes.touchTarget)
	nextButton.BackgroundColor3 = colors.gold
	nextButton.TextColor3 = colors.onGold

	-- Hilfen für Inhalte ----------------------------------------------------------------------------
	local function clear(pane: ScrollingFrame)
		for _, child in pane:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function text(pane: ScrollingFrame, content: string, props: { [string]: any }?): TextLabel
		local all: { [string]: any } = {
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = content,
			LayoutOrder = nextOrder(),
		}
		if props then
			for key, value in props do
				all[key] = value
			end
		end
		return label(all, pane)
	end

	local function sectionTitle(pane: ScrollingFrame, key: string)
		text(pane, UiText.get(key), {
			Font = UiTheme.fontBold,
			TextColor3 = colors.gold,
			TextSize = UiTheme.textSize.button,
		})
	end

	local function row(pane: ScrollingFrame, left: string, right: string)
		local frame: Frame = new("Frame", {
			Size = UDim2.new(1, 0, 0, ROW_MIN_HEIGHT),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, pane)
		label({
			Size = UDim2.fromScale(0.42, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = left,
		}, frame)
		label({
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.fromScale(0.58, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = right,
			TextXAlignment = Enum.TextXAlignment.Right,
		}, frame)
	end

	local function attrName(id: string): string
		return UiText.get("attr." .. id)
	end

	local function addPreview(pane: ScrollingFrame)
		local preview = CharacterPreview.build(rules, selectedRace, selectedClass)
		if preview == nil then
			return
		end
		sectionTitle(pane, "ui.char.attributes")
		for _, attribute in preview.attributes do
			local parts: { string } = {}
			if attribute.raceBonus ~= 0 then
				table.insert(parts, UiText.get("ui.char.fromRace", { n = attribute.raceBonus }))
			end
			if attribute.classBonus ~= 0 then
				table.insert(parts, UiText.get("ui.char.fromClass", { n = attribute.classBonus }))
			end
			local value = tostring(attribute.value)
			if #parts > 0 then
				value ..= "  (" .. table.concat(parts, ", ") .. ")"
			end
			row(pane, attrName(attribute.id), value)
		end
		sectionTitle(pane, "ui.char.derived")
		for _, derived in preview.derived do
			row(pane, UiText.get("derived." .. derived.id), derived.display)
		end
		text(pane, UiText.get("ui.char.statsNote"), {
			TextSize = UiTheme.textSize.small,
			TextColor3 = colors.textMuted,
		})
	end

	local function bigName(pane: ScrollingFrame, key: string)
		text(pane, UiText.get(key), {
			Font = UiTheme.fontBold,
			TextSize = UiTheme.textSize.title,
			TextColor3 = colors.gold,
		})
	end

	local function raceDetail(pane: ScrollingFrame)
		local race = rules.races.races[selectedRace]
		bigName(pane, "race." .. selectedRace .. ".name")
		text(pane, UiText.get("race." .. selectedRace .. ".desc"))
		sectionTitle(pane, "ui.char.bonuses")
		local bonuses: { string } = {}
		for _, id in rules.stats.attributes do
			local amount = race.attributeBonus[id]
			if amount and amount ~= 0 then
				table.insert(
					bonuses,
					UiText.get("ui.char.bonusEntry", { attr = attrName(id), n = amount })
				)
			end
		end
		text(pane, table.concat(bonuses, "  ·  "))
		sectionTitle(pane, "ui.char.traits")
		for _, traitId in sortedKeys(race.traits) do
			text(pane, UiText.get("race." .. selectedRace .. ".trait." .. traitId))
		end
		local recommended: { string } = {}
		for _, classId in race.recommendedClasses do
			if ClassRules.isStarter(rules.classes, classId) then
				table.insert(recommended, UiText.get("class." .. classId .. ".name"))
			end
		end
		if #recommended > 0 then
			text(
				pane,
				UiText.get("ui.char.recommended", { classes = table.concat(recommended, ", ") }),
				{
					TextSize = UiTheme.textSize.small,
					TextColor3 = colors.textMuted,
				}
			)
		end
	end

	local function classDetail(pane: ScrollingFrame)
		bigName(pane, "class." .. selectedClass .. ".name")
		text(pane, UiText.get("class." .. selectedClass .. ".desc"))
		local stats = ClassRules.stats(rules.classes, selectedClass)
		if stats then
			text(pane, UiText.get("ui.char.mainAttr", { attr = attrName(stats.primaryAttribute) }))
			text(
				pane,
				UiText.get("ui.char.secondAttr", { attr = attrName(stats.secondaryAttribute) })
			)
		end
		text(pane, UiText.get("ui.char.hintSkillNote"), {
			TextSize = UiTheme.textSize.small,
			TextColor3 = colors.textMuted,
		})
		addPreview(pane)
	end

	local function confirmDetail(pane: ScrollingFrame)
		text(
			pane,
			UiText.get("ui.char.summaryLine", {
				race = UiText.get("race." .. selectedRace .. ".name"),
				class = UiText.get("class." .. selectedClass .. ".name"),
			}),
			{
				Font = UiTheme.fontBold,
				TextSize = UiTheme.textSize.title,
				TextColor3 = colors.gold,
			}
		)
		addPreview(pane)
	end

	-- Listeneinträge ----------------------------------------------------------------------------------
	local render: () -> ()

	local function styleItem(b: TextButton, id: string, baseName: string, isSelected: boolean)
		local stroke: UIStroke = b:FindFirstChildOfClass("UIStroke") :: UIStroke
		b.Text = (if isSelected then "✓ " else "") .. baseName
		b.BackgroundColor3 = if isSelected then colors.gold else colors.surfaceRaised
		b.TextColor3 = if isSelected then colors.onGold else colors.text
		stroke.Color = if isSelected then colors.text else colors.textMuted
		stroke.Thickness = if isSelected then sizes.strokeFocus else sizes.stroke
		b.Name = id
	end

	local function buildList()
		clear(listPane)
		itemButtons = {}
		order = 0
		text(listPane, UiText.get(STEP_HEADER_KEYS[step]), {
			Font = UiTheme.fontBold,
			TextSize = UiTheme.textSize.button,
			TextColor3 = colors.gold,
		})
		local ids = if step == 1 then raceIds else classIds
		local prefix = if step == 1 then "race." else "class."
		for _, id in ids do
			local b = button(id, listPane)
			b.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
			b.LayoutOrder = nextOrder()
			b.TextXAlignment = Enum.TextXAlignment.Left
			new("UIPadding", { PaddingLeft = UDim.new(0, sizes.padding) }, b)
			local baseName = UiText.get(prefix .. id .. ".name")
			styleItem(b, id, baseName, false)
			b.Activated:Connect(function()
				if busy then
					return
				end
				if step == 1 then
					selectedRace = id
				else
					selectedClass = id
				end
				errorKey = nil
				render()
			end)
			itemButtons[id] = b
		end
	end

	local function refreshSelection()
		local selectedId = if step == 1 then selectedRace else selectedClass
		local prefix = if step == 1 then "race." else "class."
		for id, b in itemButtons do
			styleItem(b, id, UiText.get(prefix .. id .. ".name"), id == selectedId)
		end
		nextButton.NextSelectionUp = itemButtons[selectedId]
		backButton.NextSelectionUp = itemButtons[selectedId]
		for _, b in itemButtons do
			b.NextSelectionRight = nextButton
		end
	end

	local function layout()
		local size = panel.AbsoluteSize / uiScale.Scale
		local gap = sizes.gap
		local showList = step ~= STEP_CONFIRM
		listPane.Visible = showList
		if not showList then
			detailPane.Position = UDim2.fromScale(0, 0)
			detailPane.Size = UDim2.fromScale(1, 1)
		elseif size.X < size.Y then -- Hochformat: Liste oben, Details darunter
			listPane.Position = UDim2.fromScale(0, 0)
			listPane.Size = UDim2.new(1, 0, PORTRAIT_LIST_FRACTION, -gap / 2)
			detailPane.Position = UDim2.new(0, 0, PORTRAIT_LIST_FRACTION, gap / 2)
			detailPane.Size = UDim2.new(1, 0, 1 - PORTRAIT_LIST_FRACTION, -gap / 2)
		else
			listPane.Position = UDim2.fromScale(0, 0)
			listPane.Size = UDim2.new(WIDE_LIST_FRACTION, -gap / 2, 1, 0)
			detailPane.Position = UDim2.new(WIDE_LIST_FRACTION, gap / 2, 0, 0)
			detailPane.Size = UDim2.new(1 - WIDE_LIST_FRACTION, -gap / 2, 1, 0)
		end
	end

	local function focusFirst()
		if not shown or not UserInputService.GamepadEnabled then
			return
		end
		local selectedId = if step == 1 then selectedRace else selectedClass
		GuiService.SelectedObject = if step == STEP_CONFIRM
			then nextButton
			else itemButtons[selectedId]
	end

	local lastBuiltStep = 0
	render = function()
		for index, stepLabel in stepLabels do
			local active = index == step
			stepLabel.Font = if active then UiTheme.fontBold else UiTheme.font
			stepLabel.TextColor3 = if active then colors.gold else colors.textMuted
			stepLabel.Text = (if index < step then "✓ " else "") .. UiText.get(STEP_KEYS[index])
		end

		local stepChanged = lastBuiltStep ~= step
		if step ~= STEP_CONFIRM and stepChanged then
			buildList()
		end
		lastBuiltStep = step
		if step ~= STEP_CONFIRM then
			refreshSelection()
		end

		clear(detailPane)
		order = 0
		if step == 1 then
			raceDetail(detailPane)
		elseif step == 2 then
			classDetail(detailPane)
		else
			confirmDetail(detailPane)
		end
		detailPane.CanvasPosition = Vector2.zero

		backButton.Visible = step > 1 and not busy
		local nextKey = if step == STEP_CONFIRM
			then (if errorKey then "ui.char.retry" else "ui.char.confirm")
			else "ui.char.next"
		nextButton.Text = UiText.get(if busy then "ui.char.working" else nextKey)
		nextButton.Active = not busy
		nextButton.BackgroundTransparency = if busy then DISABLED_TRANSPARENCY else 0
		nextButton.NextSelectionLeft = if step > 1 then backButton else nil
		backButton.NextSelectionRight = nextButton
		errorLabel.Text = if errorKey then UiText.get("ui.char.error." .. errorKey) else ""

		layout()
		if stepChanged then
			focusFirst()
		end
	end

	-- Bedienung -------------------------------------------------------------------------------------
	local function goBack()
		if busy or step <= 1 then
			return
		end
		step -= 1
		errorKey = nil
		render()
	end

	backButton.Activated:Connect(goBack)

	nextButton.Activated:Connect(function()
		if busy then
			return
		end
		if step < STEP_CONFIRM then
			step += 1
			errorKey = nil
			render()
			return
		end
		busy = true
		errorKey = nil
		render()
		task.spawn(function()
			local ok, code = onConfirm(selectedRace, selectedClass)
			busy = false
			if not ok then
				local known = UiText.get("ui.char.error." .. code)
				errorKey = if known ~= "ui.char.error." .. code then code else "unknown"
			end
			if gui.Parent then
				render()
			end
		end)
	end)

	local function onBackAction(
		_: string,
		state: Enum.UserInputState,
		_input: InputObject
	): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin and step > 1 and not busy then
			goBack()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end

	local function updateHint()
		local lastInput = UserInputService:GetLastInputType()
		hint.Visible = shown
			and UserInputService.GamepadEnabled
			and (lastInput.Name:sub(1, 7) == "Gamepad")
	end

	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		UserInputService.LastInputTypeChanged:Connect(function()
			updateHint()
			if shown and UserInputService:GetLastInputType().Name:sub(1, 7) == "Gamepad" then
				if GuiService.SelectedObject == nil then
					focusFirst()
				end
			end
		end)
	)
	local function rescale()
		local viewport = gui.AbsoluteSize
		local scale = UiTheme.scaleFor(viewport.Y)
		uiScale.Scale = scale
		scaleHolder.Size = UDim2.fromScale(1 / scale, 1 / scale)
		layout()
	end
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale))
	table.insert(connections, panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))

	-- Öffentliche Schnittstelle --------------------------------------------------------------------
	local view = {} :: View

	function view.show()
		if shown then
			return
		end
		shown = true
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		gui.Enabled = true
		ContextActionService:BindAction(BACK_ACTION, onBackAction, false, Enum.KeyCode.ButtonB)
		rescale()
		lastBuiltStep = 0
		render()
		updateHint()
		focusFirst()
	end

	function view.hide()
		if not shown then
			return
		end
		shown = false
		ContextActionService:UnbindAction(BACK_ACTION)
		gui.Enabled = false
		hint.Visible = false
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end

	function view.destroy()
		view.hide()
		for _, connection in connections do
			connection:Disconnect()
		end
		gui:Destroy()
	end

	function view.isShown(): boolean
		return shown
	end

	return view
end

return CharacterCreationView

--!strict
-- ListWindow: schlichtes Listenfenster für Inventar und Händler (T-0030): Titel, Infozeile, optionale Reiter,
-- scrollbare Liste aus Abschnitten und Zeilen mit Knöpfen, Meldungszeile, Schließen-Knopf. Bedienung: Touch und
-- Maus (Knöpfe), Gamepad (Auswahl über GuiService, B schließt). Große Käufe: Knopf mit hold = true verlangt auf
-- Maus und Touch 1 s Halten, auf dem Gamepad zweimal Drücken (market.md „Eingaben“). Alle Texte kommen vom Aufrufer.
-- Nur Darstellung; was ein Knopf bewirkt, entscheidet der Aufrufer (Server fragt er selbst).

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiKit = require(script.Parent.UiKit)
local UiTheme = require(script.Parent.UiTheme)
local WindowArea = require(script.Parent.WindowArea)
local WindowManager = require(script.Parent.WindowManager)

export type ButtonSpec = {
	text: string,
	onActivated: () -> (),
	enabled: boolean?,
	hold: boolean?, -- große Handlung: Halten (Maus/Touch) bzw. zweimal Drücken (Gamepad)
	holdHint: string?, -- Beschriftung während "hold" (z. B. "Halten zum Kaufen")
	confirmHint: string?, -- Beschriftung nach dem ersten Druck auf dem Gamepad
	width: number?, -- schmalere Knöpfe (z. B. Plus/Minus); Standard 150
}

export type RowSpec = {
	title: string,
	detail: string?,
	note: string?, -- zweite Zeile rechts neben dem Text (z. B. Preis)
	buttons: { ButtonSpec },
	noteWidth: number?, -- Breite der rechten Spalte; Standard 150
}

-- Zum Ändern einer Zeile ohne Neuaufbau (die Gamepad-Auswahl bleibt stehen, T-0056).
export type Row = {
	setTitle: (text: string) -> (),
	setDetail: (text: string) -> (),
	setNote: (text: string) -> (),
	setButtonEnabled: (index: number, enabled: boolean) -> (),
}

-- Knopf unten links neben "Schließen".
export type Action = {
	setText: (text: string) -> (),
	setEnabled: (enabled: boolean) -> (),
}

export type Config = {
	name: string,
	displayOrder: number,
	backAction: string, -- nicht mehr genutzt: Esc/B laufen über WindowManager (T-0038)
	onHidden: (() -> ())?,
}

export type Window = {
	show: () -> (),
	hide: () -> (),
	toggle: () -> (),
	isShown: () -> boolean,
	setTitle: (text: string) -> (),
	setInfo: (text: string) -> (),
	setMessage: (text: string, isError: boolean) -> (),
	setTabs: (
		tabs: { { id: string, text: string } },
		selected: string,
		onSelect: (id: string) -> ()
	) -> (),
	clear: () -> (),
	addSection: (text: string) -> (),
	addEmpty: (text: string) -> (),
	addRow: (spec: RowSpec) -> Row,
	setSummary: (text: string) -> (), -- feste Zeile(n) über der Liste
	addAction: (text: string, onActivated: () -> ()) -> Action,
	setCloseText: (text: string) -> (),
	destroy: () -> (),
}

local PANEL_FRACTION = UDim2.fromScale(0.94, 0.9)
local TITLE_HEIGHT = 36
local INFO_HEIGHT = 28
local TABS_HEIGHT = 48
local MESSAGE_HEIGHT = 32
local SUMMARY_HEIGHT = 40 -- zwei Zeilen in kleiner Schrift
local ACTION_MAX_WIDTH = 200
local ACTION_FRACTION = 0.26 -- zwei Knöpfe passen auch auf schmalen Schirmen neben "Schließen"
local ACTION_MIN_TEXT = 12
local ROW_HEIGHT = 76
local SECTION_HEIGHT = 32
local BUTTON_WIDTH = 150
local NOTE_WIDTH = 150
local HOLD_SECONDS = 1
local CONFIRM_SECONDS = 3
local DISABLED_TRANSPARENCY = 0.5
local PANEL_MAX_WIDTH = 900
local DIM_TRANSPARENCY = 0.35
local MIN_VISIBLE = 100

local colors = UiTheme.colors
local sizes = UiTheme.size

local ListWindow = {}

local function setEnabledLook(button: TextButton, enabled: boolean)
	button.Active = enabled
	button.AutoButtonColor = enabled
	button.BackgroundTransparency = if enabled then 0 else DISABLED_TRANSPARENCY
	button.TextTransparency = if enabled then 0 else DISABLED_TRANSPARENCY
end

local function isGamepadMode(): boolean
	return UiKit.isGamepadInput(UserInputService:GetLastInputType())
end

function ListWindow.new(config: Config): Window
	local shown = false
	local rowCount = 0
	local onSelectTab: ((string) -> ())? = nil
	local tabButtons: { TextButton } = {}

	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = config.name,
		ResetOnSpawn = false,
		DisplayOrder = config.displayOrder,
		Enabled = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local dim: Frame = UiKit.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = DIM_TRANSPARENCY,
		Active = true,
	}, gui)
	local area, refreshArea = WindowArea.attach(gui, dim)
	local scaleHolder: Frame = UiKit.new("Frame", {
		Name = "ScaleHolder",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, area)
	local uiScale: UIScale = UiKit.new("UIScale", { Scale = 1 }, scaleHolder)
	local panel: Frame = UiKit.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = PANEL_FRACTION,
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = UiTheme.surfaceTransparency,
	}, scaleHolder)
	UiKit.addCorner(panel)
	UiKit.addStroke(panel, colors.gold, sizes.stroke)
	UiKit.new("UISizeConstraint", {
		MaxSize = Vector2.new(PANEL_MAX_WIDTH, sizes.panelMaxHeight),
	}, panel)
	UiKit.addPadding(panel, sizes.padding)

	local header: Frame = UiKit.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, TITLE_HEIGHT + INFO_HEIGHT),
		BackgroundTransparency = 1,
	}, panel)
	local titleLabel = UiKit.label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
		TextWrapped = false,
	}, header)
	local infoLabel = UiKit.label({
		Name = "Info",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 0, INFO_HEIGHT),
		Font = UiTheme.fontBold,
		TextWrapped = false,
	}, header)

	local tabsRow: Frame = UiKit.new("Frame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT + INFO_HEIGHT + sizes.gap),
		Size = UDim2.new(1, 0, 0, TABS_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		SelectionGroup = true,
	}, panel)

	local footerHeight = MESSAGE_HEIGHT + sizes.touchTarget + sizes.gap
	local list: ScrollingFrame = UiKit.new("ScrollingFrame", {
		Name = "List",
		BackgroundColor3 = colors.surfaceRaised,
		BackgroundTransparency = 0.3,
		BorderSizePixel = 0,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollBarThickness = sizes.gap / 2,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		SelectionGroup = true,
	}, panel)
	UiKit.addCorner(list)
	UiKit.new("UIListLayout", {
		Padding = UDim.new(0, sizes.gap / 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, list)
	UiKit.addPadding(list, sizes.gap / 2)

	local messageLabel = UiKit.label({
		Name = "Message",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 0, 1, -(sizes.touchTarget + sizes.gap)),
		Size = UDim2.new(1, 0, 0, MESSAGE_HEIGHT),
		TextSize = UiTheme.textSize.body,
		TextWrapped = false,
	}, panel)
	local closeButton = UiKit.button("Close", panel)
	closeButton.AnchorPoint = Vector2.new(1, 1)
	closeButton.Position = UDim2.fromScale(1, 1)
	closeButton.Size = UDim2.fromOffset(BUTTON_WIDTH, sizes.touchTarget)

	local summaryLabel: TextLabel? = nil
	local actionCount = 0

	local function layoutList(withTabs: boolean)
		local top = TITLE_HEIGHT + INFO_HEIGHT + sizes.gap
		if withTabs then
			top += TABS_HEIGHT + sizes.gap
		end
		if summaryLabel then
			summaryLabel.Position = UDim2.fromOffset(0, top)
			top += SUMMARY_HEIGHT + sizes.gap / 2
		end
		list.Position = UDim2.fromOffset(0, top)
		list.Size = UDim2.new(1, 0, 1, -(top + footerHeight))
	end
	layoutList(false)

	local function updateScale()
		local camera = Workspace.CurrentCamera
		if camera then
			local scale = UiTheme.scaleFor(camera.ViewportSize.Y)
			uiScale.Scale = scale
			scaleHolder.Size = UDim2.fromScale(1 / scale, 1 / scale)
		end
		refreshArea()
	end

	local window = {} :: Window

	function window.setTitle(text: string)
		titleLabel.Text = text
	end

	function window.setInfo(text: string)
		infoLabel.Text = text
	end

	function window.setCloseText(text: string)
		closeButton.Text = text
	end

	function window.setMessage(text: string, isError: boolean)
		messageLabel.Text = text
		messageLabel.TextColor3 = if isError then colors.error else colors.text
	end

	function window.setTabs(
		tabs: { { id: string, text: string } },
		selected: string,
		choose: (id: string) -> ()
	)
		onSelectTab = choose
		for _, button in tabButtons do
			button:Destroy()
		end
		table.clear(tabButtons)
		tabsRow.Visible = #tabs > 0
		layoutList(#tabs > 0)
		for index, tab in tabs do
			local button = UiKit.button("Tab_" .. tab.id, tabsRow)
			button.Position = UDim2.fromScale((index - 1) / #tabs, 0)
			button.Size = UDim2.new(1 / #tabs, -sizes.gap / 2, 1, 0)
			button.TextSize = UiTheme.textSize.body
			button.Text = tab.text
			if tab.id == selected then
				button.BackgroundColor3 = colors.gold
				button.TextColor3 = colors.onGold
			end
			button.Activated:Connect(function()
				if onSelectTab then
					onSelectTab(tab.id)
				end
			end)
			table.insert(tabButtons, button)
		end
	end

	function window.clear()
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		rowCount = 0
	end

	function window.setSummary(text: string)
		local label = summaryLabel
		if label == nil then
			label = UiKit.label({
				Name = "Summary",
				Size = UDim2.new(1, 0, 0, SUMMARY_HEIGHT),
				TextSize = UiTheme.textSize.small,
				Font = UiTheme.fontBold,
			}, panel)
			summaryLabel = label
			layoutList(tabsRow.Visible)
		end
		assert(label).Text = text
	end

	function window.addAction(text: string, onActivated: () -> ()): Action
		actionCount += 1
		local button = UiKit.button("FooterAction" .. actionCount, panel)
		button.AnchorPoint = Vector2.new(0, 1)
		button.Position = UDim2.new((actionCount - 1) * (ACTION_FRACTION + 0.01), 0, 1, 0)
		button.Size = UDim2.new(ACTION_FRACTION, 0, 0, sizes.touchTarget)
		button.TextScaled = true
		UiKit.new("UITextSizeConstraint", {
			MaxTextSize = UiTheme.textSize.body,
			MinTextSize = ACTION_MIN_TEXT,
		}, button)
		UiKit.new("UISizeConstraint", {
			MaxSize = Vector2.new(ACTION_MAX_WIDTH, sizes.touchTarget),
		}, button)
		button.Text = text
		button.Activated:Connect(function()
			if button.Active then
				onActivated()
			end
		end)
		return {
			setText = function(newText: string)
				button.Text = newText
			end,
			setEnabled = function(enabled: boolean)
				setEnabledLook(button, enabled)
			end,
		}
	end

	function window.addSection(text: string)
		rowCount += 1
		UiKit.label({
			Name = "Section",
			LayoutOrder = rowCount,
			Size = UDim2.new(1, 0, 0, SECTION_HEIGHT),
			Text = text,
			Font = UiTheme.fontBold,
			TextColor3 = colors.gold,
			TextWrapped = false,
		}, list)
	end

	function window.addEmpty(text: string)
		rowCount += 1
		UiKit.label({
			Name = "Empty",
			LayoutOrder = rowCount,
			Size = UDim2.new(1, 0, 0, SECTION_HEIGHT),
			Text = text,
			TextColor3 = colors.textMuted,
			TextWrapped = false,
		}, list)
	end

	-- Knopf mit Absicht; hold siehe ButtonSpec.
	local function buildButton(spec: ButtonSpec, parent: Instance, order: number): TextButton
		local button = UiKit.button("Action", parent)
		button.LayoutOrder = order
		button.Size = UDim2.new(0, spec.width or BUTTON_WIDTH, 1, 0)
		button.TextSize = UiTheme.textSize.body
		button.Text = if spec.hold
				and spec.holdHint
				and not isGamepadMode()
			then spec.holdHint
			else spec.text
		local enabled = spec.enabled ~= false
		setEnabledLook(button, enabled)
		if not spec.hold then
			button.Activated:Connect(function()
				if button.Active then
					spec.onActivated()
				end
			end)
			return button
		end
		if not enabled then
			return button
		end
		local pressedAt: number? = nil
		local armedAt: number? = nil
		button.MouseButton1Down:Connect(function()
			pressedAt = os.clock()
		end)
		button.MouseButton1Up:Connect(function()
			local started = pressedAt
			pressedAt = nil
			if started and os.clock() - started >= HOLD_SECONDS then
				spec.onActivated()
			end
		end)
		button.Activated:Connect(function(input: InputObject)
			if not UiKit.isGamepadInput(input.UserInputType) then
				return -- Maus und Touch: Halten zählt (MouseButton1Up)
			end
			local now = os.clock()
			if armedAt and now - armedAt <= CONFIRM_SECONDS then
				armedAt = nil
				button.Text = spec.text
				spec.onActivated()
			else
				armedAt = now
				button.Text = spec.confirmHint or spec.text
				task.delay(CONFIRM_SECONDS, function()
					if armedAt == now and button.Parent then
						armedAt = nil
						button.Text = spec.text
					end
				end)
			end
		end)
		return button
	end

	function window.addRow(spec: RowSpec): Row
		rowCount += 1
		local row: Frame = UiKit.new("Frame", {
			Name = "Row",
			LayoutOrder = rowCount,
			Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
			BackgroundColor3 = colors.surface,
			BackgroundTransparency = 0.2,
		}, list)
		UiKit.addCorner(row)
		local buttonsWidth = 0
		for _, button in spec.buttons do
			buttonsWidth += (button.width or BUTTON_WIDTH) + sizes.gap / 2
		end
		local noteWidth = if spec.note then spec.noteWidth or NOTE_WIDTH else 0
		local textFrame: Frame = UiKit.new("Frame", {
			Name = "Text",
			Position = UDim2.fromOffset(sizes.gap, 0),
			Size = UDim2.new(1, -(buttonsWidth + noteWidth + 2 * sizes.gap), 1, 0),
			BackgroundTransparency = 1,
		}, row)
		local rowTitle = UiKit.label({
			Name = "Title",
			Size = UDim2.new(1, 0, 0.5, 0),
			Text = spec.title,
			Font = UiTheme.fontBold,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, textFrame)
		local rowDetail = UiKit.label({
			Name = "Detail",
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0.5, 0),
			Text = spec.detail or "",
			TextSize = UiTheme.textSize.small,
			TextColor3 = colors.textMuted,
			TextWrapped = false,
			TextTruncate = Enum.TextTruncate.AtEnd,
		}, textFrame)
		local rowNote: TextLabel? = nil
		if spec.note then
			rowNote = UiKit.label({
				Name = "Note",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -(buttonsWidth + sizes.gap), 0, 0),
				Size = UDim2.new(0, noteWidth, 1, 0),
				Text = spec.note,
				Font = UiTheme.fontBold,
				TextColor3 = colors.gold,
				TextXAlignment = Enum.TextXAlignment.Right,
				TextWrapped = false,
			}, row)
		end
		local buttonRow: Frame = UiKit.new("Frame", {
			Name = "Buttons",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -sizes.gap / 2, 0.5, 0),
			Size = UDim2.new(0, buttonsWidth, 0, sizes.touchTarget),
			BackgroundTransparency = 1,
		}, row)
		UiKit.new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, buttonRow)
		local built: { TextButton } = {}
		for index, button in spec.buttons do
			built[index] = buildButton(button, buttonRow, index)
		end
		return {
			setTitle = function(text: string)
				rowTitle.Text = text
			end,
			setDetail = function(text: string)
				rowDetail.Text = text
			end,
			setNote = function(text: string)
				if rowNote then
					rowNote.Text = text
				end
			end,
			setButtonEnabled = function(index: number, enabled: boolean)
				local button = built[index]
				if button then
					setEnabledLook(button, enabled)
				end
			end,
		}
	end

	local function selectFirst()
		if not isGamepadMode() then
			return
		end
		for _, descendant in list:GetDescendants() do
			if descendant:IsA("TextButton") and descendant.Active then
				GuiService.SelectedObject = descendant
				return
			end
		end
		GuiService.SelectedObject = closeButton
	end

	function window.hide()
		if not shown then
			return
		end
		shown = false
		gui.Enabled = false
		WindowManager.closed(config.name)
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
		if config.onHidden then
			config.onHidden()
		end
	end

	function window.show()
		if shown and gui.Enabled then
			return -- läuft schon; war "shown" gesetzt, das Gui aber aus, wird neu geöffnet
		end
		shown = true
		gui.Enabled = true -- zuerst: Fehler in Layout oder Fensterstapel dürfen das Öffnen nie verhindern
		local ok, err = pcall(function()
			updateScale()
			refreshArea()
			WindowManager.opened(config.name, window.hide) -- Esc und B über den Fensterstapel
		end)
		if not ok then
			warn("[ListWindow] " .. config.name .. ": " .. tostring(err))
		end
		gui.Enabled = true
		task.defer(function()
			-- Diagnose: unsichtbar kleine Fläche sofort im Output sichtbar machen
			if
				shown and (panel.AbsoluteSize.X < MIN_VISIBLE or panel.AbsoluteSize.Y < MIN_VISIBLE)
			then
				warn(
					string.format(
						"[ListWindow] %s: Fenster zu klein (Panel %s, Fläche %s, Gui %s)",
						config.name,
						tostring(panel.AbsoluteSize),
						tostring(area.AbsoluteSize),
						tostring(gui.AbsoluteSize)
					)
				)
			end
		end)
		task.defer(selectFirst)
	end

	function window.toggle()
		if shown then
			window.hide()
		else
			window.show()
		end
	end

	function window.isShown(): boolean
		return shown
	end

	function window.destroy()
		window.hide()
		gui:Destroy()
	end

	closeButton.Activated:Connect(window.hide)

	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
	local player = game:GetService("Players").LocalPlayer
	gui.Parent = player:WaitForChild("PlayerGui")
	return window
end

return ListWindow

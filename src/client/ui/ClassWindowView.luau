--!strict
-- ClassWindowView: Fenster "Klassen" (T-0034): drei Reiter. Sammlung (Haupt-/Nebenklasse wählen, Rang,
-- Klassenpunkte, Aneignung), Kombinieren (Rezeptliste mit Vorschau und Bestätigung durch Halten; die
-- Eingangsklassen gehen verloren) und Weitergabe (Buch lesen, Training anbieten, annehmen, beenden).
-- Nur Darstellung und Navigation: gewählt, kombiniert und gelesen wird über ClassClient (der Server
-- entscheidet; jeder Antwortcode erscheint als Text). Die Vorprüfungen (Wahl möglich? Rezept bekannt?)
-- rechnen nur Vorschau; Grund steht dauerhaft unter der Schaltfläche.
-- Bedienung: Touch und Maus (Schaltflächen), Gamepad (GuiService-Auswahl, B = zu, LB/RB = Reiter).
-- Klassen-Skills der gewählten Klasse zeigen Freischalt-Rang, Rang und Rang-XP (T-0041, T-0045) und lassen sich
-- hier auf einen Skill-Slot legen (SkillClient.assign; der Server entscheidet).
-- Wireframe: design/ui/classes.md. Alle Texte über UiText.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClassClient = require(script.Parent.Parent.ClassClient)
local ClassFormat = require(script.Parent.ClassFormat)
local ClassSkillStatus = require(script.Parent.ClassSkillStatus)
local ClassSkillView = require(ReplicatedStorage.Shared.ClassSkillView)
local ClassText = require(script.Parent.ClassText)
local SkillClient = require(script.Parent.Parent.SkillClient)
local SkillText = require(script.Parent.SkillText)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)
local WindowArea = require(script.Parent.WindowArea)
local WindowManager = require(script.Parent.WindowManager)

export type View = {
	show: () -> (),
	hide: () -> (),
	toggle: () -> (),
	isShown: () -> boolean,
	destroy: () -> (),
}

local GUI_NAME = "ClassWindow"
local DISPLAY_ORDER = 21 -- über Skillbaum (20); beide Fenster schließen einander (ClassUi)
local BACK_ACTION = "ClassWindowBack"
local TAB_ACTION = "ClassWindowTab"
local SINK_ACTION = "ClassWindowSink"
local PANEL_FRACTION = UDim2.fromScale(0.96, 0.94)
local TITLE_HEIGHT = 36
local INFO_HEIGHT = 28
local TABS_HEIGHT = 56
local MESSAGE_HEIGHT = 40
local LIST_FRACTION_WIDE = 0.42
local LIST_FRACTION_PORTRAIT = 0.45
local ROW_HEIGHT = 72
local DIALOG_MAX_WIDTH = 460
local DISABLED_TRANSPARENCY = 0.5
local BAR_HEIGHT = 20
local REFRESH_SECONDS = 0.5
local TABS = { "collection", "combine", "transfer" }
local SINK_KEYS: { Enum.KeyCode } = {
	Enum.KeyCode.One,
	Enum.KeyCode.Two,
	Enum.KeyCode.Three,
	Enum.KeyCode.Four,
	Enum.KeyCode.Five,
	Enum.KeyCode.Six,
	Enum.KeyCode.ButtonX,
	Enum.KeyCode.ButtonY,
	Enum.KeyCode.ButtonR2,
}
local HOLD_KEYS: { Enum.KeyCode } = { Enum.KeyCode.ButtonA, Enum.KeyCode.Return }

local colors = UiTheme.colors
local sizes = UiTheme.size

local ClassWindowView = {}

local function rarityColor(rarity: string): Color3
	return UiTheme.rarity[rarity] or colors.textMuted
end

type Row = { button: TextButton, stroke: UIStroke }

function ClassWindowView.new(): View
	local shown = false
	local busy = false
	local confirmOpen = false
	local selectedTab = "collection"
	local selectedClass: string? = nil
	local selectedRecipe: string? = nil
	local selectedTeachClass: string? = nil
	local rendering = false

	-- Gerüst ---------------------------------------------------------------------------------------
	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		Enabled = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local dim: Frame = UiKit.new("Frame", {
		Name = "Dim",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = 0.35,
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
		MaxSize = Vector2.new(sizes.panelMaxWidth, sizes.panelMaxHeight),
	}, panel)
	UiKit.addPadding(panel, sizes.padding)

	local main: Frame = UiKit.new("Frame", {
		Name = "Main",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, panel)

	local headerHeight = TITLE_HEIGHT + INFO_HEIGHT
	local footerHeight = MESSAGE_HEIGHT + sizes.touchTarget
	local topHeight = headerHeight + sizes.gap + TABS_HEIGHT

	local header: Frame = UiKit.new("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, headerHeight),
		BackgroundTransparency = 1,
	}, main)
	UiKit.label({
		Name = "Title",
		Size = UDim2.new(0.5, 0, 0, TITLE_HEIGHT),
		Text = UiText.get("ui.class.title"),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
		TextWrapped = false,
	}, header)
	local hint = UiKit.label({
		Name = "GamepadHint",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0.5, 0, 0, TITLE_HEIGHT),
		Text = UiText.get("ui.class.hintGamepad"),
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
	}, header)
	local infoLabel = UiKit.label({
		Name = "Info",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 0, INFO_HEIGHT),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.body,
		TextWrapped = false,
	}, header)

	local tabsRow: Frame = UiKit.new("Frame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(0, headerHeight + sizes.gap),
		Size = UDim2.new(1, 0, 0, TABS_HEIGHT),
		BackgroundTransparency = 1,
		SelectionGroup = true,
	}, main)
	local tabButtons: { [string]: TextButton } = {}
	for index, tabId in TABS do
		local tab = UiKit.button("Tab_" .. tabId, tabsRow)
		tab.Position = UDim2.fromScale((index - 1) / #TABS, 0)
		tab.Size = UDim2.new(1 / #TABS, -sizes.gap / 2, 1, 0)
		tab.TextSize = UiTheme.textSize.body
		tabButtons[tabId] = tab
	end

	local body: Frame = UiKit.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(0, topHeight + sizes.gap),
		Size = UDim2.new(1, 0, 1, -(topHeight + footerHeight + 2 * sizes.gap)),
		BackgroundTransparency = 1,
	}, main)

	local function scrollPane(name: string): ScrollingFrame
		local pane: ScrollingFrame = UiKit.new("ScrollingFrame", {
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
		UiKit.addCorner(pane)
		UiKit.new("UIPadding", {
			PaddingTop = UDim.new(0, sizes.gap / 2),
			PaddingBottom = UDim.new(0, sizes.gap / 2),
			PaddingLeft = UDim.new(0, sizes.gap / 2),
			PaddingRight = UDim.new(0, sizes.gap),
		}, pane)
		UiKit.new("UIListLayout", {
			Padding = UDim.new(0, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, pane)
		return pane
	end
	local listPane = scrollPane("List")
	local detailPane = scrollPane("Detail")

	local footer: Frame = UiKit.new("Frame", {
		Name = "Footer",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, 0, 0, footerHeight),
		BackgroundTransparency = 1,
		SelectionGroup = true,
	}, main)
	local messageLabel = UiKit.label({
		Name = "Message",
		Size = UDim2.new(1, 0, 0, MESSAGE_HEIGHT),
		Text = "",
		TextSize = UiTheme.textSize.small,
	}, footer)
	local closeButton = UiKit.button("Close", footer)
	closeButton.AnchorPoint = Vector2.new(1, 1)
	closeButton.Position = UDim2.fromScale(1, 1)
	closeButton.Size = UDim2.new(0.4, 0, 0, sizes.touchTarget)
	closeButton.Text = UiText.get("ui.class.close")
	closeButton.BackgroundColor3 = colors.gold
	closeButton.TextColor3 = colors.onGold

	-- Bestätigungsdialog (Kombinieren) ----------------------------------------------------------------
	local dialog: Frame = UiKit.new("Frame", {
		Name = "CombineDialog",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = colors.barBack,
		BackgroundTransparency = 0.3,
		Active = true,
		Visible = false,
		ZIndex = 10,
	}, panel)
	local box: Frame = UiKit.new("Frame", {
		Name = "Box",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0.92, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = colors.surface,
		ZIndex = 11,
		SelectionGroup = true,
	}, dialog)
	UiKit.addCorner(box)
	UiKit.addStroke(box, colors.gold, sizes.strokeFocus)
	UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(DIALOG_MAX_WIDTH, math.huge) }, box)
	UiKit.addPadding(box, sizes.padding)
	UiKit.new("UIListLayout", {
		Padding = UDim.new(0, sizes.gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, box)
	local function dialogLabel(order: number, props: { [string]: any }): TextLabel
		props.LayoutOrder = order
		props.Size = UDim2.fromScale(1, 0)
		props.AutomaticSize = Enum.AutomaticSize.Y
		props.ZIndex = 12
		return UiKit.label(props, box)
	end
	dialogLabel(1, {
		Text = UiText.get("ui.class.combineTitle"),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
	})
	local dialogBody = dialogLabel(2, { Text = "" })
	local dialogLoss =
		dialogLabel(3, { Text = "", Font = UiTheme.fontBold, TextColor3 = colors.error })
	local dialogCost = dialogLabel(4, { Text = "", Font = UiTheme.fontBold })
	local cancelButton = UiKit.button("Cancel", box)
	cancelButton.LayoutOrder = 5
	cancelButton.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
	cancelButton.Text = UiText.get("ui.class.cancel")
	cancelButton.ZIndex = 12
	local holdButton = UiKit.button("ConfirmCombine", box)
	holdButton.LayoutOrder = 6
	holdButton.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
	holdButton.Text = UiText.get("ui.class.combineHold")
	holdButton.ZIndex = 12
	holdButton.ClipsDescendants = true
	local holdFill: Frame = UiKit.new("Frame", {
		Name = "HoldFill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.gold,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 13,
	}, holdButton)
	cancelButton.NextSelectionDown = holdButton
	holdButton.NextSelectionUp = cancelButton

	-- Hilfen ---------------------------------------------------------------------------------------
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end

	local function clear(pane: ScrollingFrame)
		for _, child in pane:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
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
		return UiKit.label(all, pane)
	end

	local function mutedText(pane: ScrollingFrame, content: string): TextLabel
		return text(pane, content, {
			TextSize = UiTheme.textSize.small,
			TextColor3 = colors.textMuted,
		})
	end

	local function heading(pane: ScrollingFrame, content: string): TextLabel
		return text(pane, content, {
			Font = UiTheme.fontBold,
			TextColor3 = colors.gold,
			TextSize = UiTheme.textSize.button,
		})
	end

	local function setMessage(content: string, isError: boolean)
		messageLabel.Text = content
		messageLabel.TextColor3 = if isError then colors.error else colors.text
	end

	local function styleSelectable(
		b: TextButton,
		isSelected: boolean,
		accent: Color3?,
		muted: boolean?
	)
		local stroke = b:FindFirstChildOfClass("UIStroke") :: UIStroke
		b.BackgroundColor3 = if isSelected then colors.gold else colors.surfaceRaised
		b.TextColor3 = if isSelected
			then colors.onGold
			elseif muted then colors.textMuted
			else colors.text
		stroke.Color = if isSelected then colors.text else (accent or colors.textMuted)
		stroke.Thickness = if isSelected then sizes.strokeFocus else sizes.stroke
	end

	local function actionButton(
		pane: ScrollingFrame,
		name: string,
		label: string,
		enabled: boolean,
		primary: boolean
	): TextButton
		local b = UiKit.button(name, pane)
		b.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
		b.LayoutOrder = nextOrder()
		b.Text = label
		b.BackgroundColor3 = if enabled and primary then colors.gold else colors.surfaceRaised
		b.TextColor3 = if enabled and primary then colors.onGold else colors.textMuted
		return b
	end

	local function progressBar(pane: ScrollingFrame, fraction: number, label: string)
		local back: Frame = UiKit.new("Frame", {
			Name = "Progress",
			LayoutOrder = nextOrder(),
			Size = UDim2.new(1, 0, 0, BAR_HEIGHT),
			BackgroundColor3 = colors.barBack,
		}, pane)
		UiKit.addCorner(back)
		UiKit.addStroke(back, colors.textMuted, 1)
		local fill: Frame = UiKit.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
			BackgroundColor3 = colors.gold,
			BorderSizePixel = 0,
		}, back)
		UiKit.addCorner(fill)
		text(pane, label, { TextSize = UiTheme.textSize.small, TextColor3 = colors.textMuted })
	end

	local render: () -> ()
	local function runAction(call: () -> (boolean, string), successKey: string?)
		if busy then
			return
		end
		busy = true
		setMessage(UiText.get("ui.class.working"), false)
		task.spawn(function()
			local ok, code = call()
			busy = false
			if ok then
				setMessage(UiText.get(successKey or "ui.class.done"), false)
			else
				setMessage(ClassText.answer(code), true)
			end
			if shown then
				render()
			end
		end)
	end

	-- Reiter Sammlung ---------------------------------------------------------------------------------
	local function viewOrNil(): ClassClient.ClassView?
		return ClassClient.getView()
	end

	local function entryRowText(
		entry: ClassClient.EntryView,
		current: ClassClient.ClassView,
		selected: boolean
	): string
		local first = (if selected then "✓ " else "") .. ClassText.className(entry.id)
		if current.main == entry.id then
			first ..= "  · " .. UiText.get("ui.class.badgeMain")
		elseif current.sub == entry.id then
			first ..= "  · " .. UiText.get("ui.class.badgeSub")
		end
		local second = ClassText.rarity(entry.rarity) .. " · "
		if entry.acquiring then
			second ..= UiText.get(
				"ui.class.acquiring",
				{ percent = ClassFormat.percent(entry.share) }
			)
		elseif entry.rank >= ClassClient.getMasteryRank() then
			second ..= UiText.get("ui.class.rankMastery", { rank = entry.rank })
		else
			second ..= UiText.get("ui.class.rank", { rank = entry.rank })
		end
		return first .. "\n" .. second
	end

	local function listButton(name: string): TextButton
		local b = UiKit.button(name, listPane)
		b.Size = UDim2.new(1, 0, 0, ROW_HEIGHT)
		b.LayoutOrder = nextOrder()
		b.TextXAlignment = Enum.TextXAlignment.Left
		b.TextSize = UiTheme.textSize.body
		UiKit.new("UIPadding", {
			PaddingLeft = UDim.new(0, sizes.padding),
			PaddingRight = UDim.new(0, sizes.padding),
		}, b)
		return b
	end

	local function buildCollectionList(current: ClassClient.ClassView)
		if #current.classes == 0 then
			text(listPane, UiText.get("ui.class.emptyCollection"))
			return
		end
		for _, entry in current.classes do
			local isSelected = entry.id == selectedClass
			local b = listButton("Row_" .. entry.id)
			b.Text = entryRowText(entry, current, isSelected)
			styleSelectable(b, isSelected, rarityColor(entry.rarity), entry.acquiring)
			b.Activated:Connect(function()
				selectedClass = entry.id
				render()
			end)
		end
	end

	-- Skill auf einen Slot legen (oder Slot leeren); der Server entscheidet, jeder Code erscheint als Text.
	local function assignSkill(slot: number, skillId: string?, skillName: string)
		if busy then
			return
		end
		busy = true
		setMessage(UiText.get("ui.class.working"), false)
		task.spawn(function()
			local ok, code = SkillClient.assign(slot, skillId)
			busy = false
			if ok then
				setMessage(
					if skillId
						then UiText.get(
							"ui.class.skillAssigned",
							{ skill = skillName, slot = slot }
						)
						else UiText.get("ui.class.skillCleared", { slot = slot }),
					false
				)
			else
				setMessage(UiText.get(ClassSkillStatus.answerKey(code)), true)
			end
			if shown then
				render()
			end
		end)
	end

	local function buildSlotPicker(row: ClassSkillView.Row, name: string)
		local skillState = SkillClient.getView()
		local slotCount = SkillClient.getConfig().maxSlots
		local grid: Frame = UiKit.new("Frame", {
			Name = "Slots_" .. row.skillId,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, detailPane)
		UiKit.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(sizes.touchTarget, sizes.touchTarget),
			CellPadding = UDim2.fromOffset(sizes.gap / 2, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, grid)
		for slot = 1, slotCount do
			local occupant = if skillState then skillState.slots[tostring(slot)] else nil
			local b = UiKit.button("Slot_" .. row.skillId .. "_" .. slot, grid)
			b.LayoutOrder = slot
			b.TextSize = UiTheme.textSize.small
			local mine = row.slot == slot
			b.Text = (if mine then "✓ " else "") .. slot
			styleSelectable(b, mine, nil, occupant ~= nil and not mine)
			b.Activated:Connect(function()
				assignSkill(slot, row.skillId, name)
			end)
		end
		local currentSlot = row.slot
		if currentSlot then
			local clearButton = actionButton(
				detailPane,
				"ClearSlot_" .. row.skillId,
				UiText.get("ui.skill.slotClear"),
				true,
				false
			)
			clearButton.Activated:Connect(function()
				assignSkill(currentSlot, nil, name)
			end)
		end
	end

	-- Klassen-Skills der Klasse: "ab Rang n", "Klasse nicht aktiv", Rang und Rang-XP, passive ohne Rang;
	-- freigeschaltete lassen sich hier auf einen Slot legen (T-0045).
	local function buildClassSkills(classId: string)
		local rows = ClassClient.getClassSkills(classId)
		if #rows == 0 then
			return
		end
		heading(detailPane, UiText.get("ui.class.skillsHeading"))
		for _, row in rows do
			local name = SkillText.skillName(row.skillId)
			local kind = ClassSkillStatus.kind(row)
			if kind == "locked" then
				text(
					detailPane,
					"• "
						.. name
						.. " · "
						.. UiText.get("ui.class.skillUnlockRank", { rank = row.unlockRank }),
					{ TextColor3 = colors.textMuted }
				)
			elseif kind == "inactive" then
				text(
					detailPane,
					"• " .. name .. " · " .. UiText.get("ui.class.skillInactiveClass"),
					{ TextColor3 = colors.textMuted }
				)
			elseif kind == "passive" then
				text(detailPane, "• " .. name .. " · " .. UiText.get("ui.class.skillPassive"))
			else
				text(
					detailPane,
					"• "
						.. name
						.. " · "
						.. UiText.get("ui.class.skillRank", { rank = row.rank, max = row.rankCap }),
					{ Font = UiTheme.fontBold }
				)
				if row.nextRankXp then
					mutedText(
						detailPane,
						UiText.get("skill.rank.progress", {
							rank = row.rank,
							xp = math.floor(row.rankXp),
							next = math.ceil(row.nextRankXp),
						})
					)
				end
				if not row.supported then
					mutedText(detailPane, UiText.get("ui.class.skillUnsupported"))
				elseif row.assignable then
					mutedText(
						detailPane,
						if row.slot
							then UiText.get("ui.skill.inSlot", { slot = row.slot })
							else UiText.get("ui.skill.assign")
					)
					buildSlotPicker(row, name)
				end
			end
		end
	end

	local function buildCollectionDetail(current: ClassClient.ClassView)
		local classId = selectedClass
		local entry = if classId then ClassClient.getEntry(classId) else nil
		if classId == nil or entry == nil then
			text(detailPane, UiText.get("ui.class.selectHint"))
			return
		end
		text(detailPane, ClassText.className(classId), {
			Font = UiTheme.fontBold,
			TextSize = UiTheme.textSize.title,
			TextColor3 = colors.gold,
		})
		text(detailPane, ClassText.rarity(entry.rarity), {
			Font = UiTheme.fontBold,
			TextColor3 = rarityColor(entry.rarity),
		})
		local affinity = ClassText.affinity(classId, UiTheme.branchSymbol)
		if affinity ~= "" then
			mutedText(detailPane, UiText.get("ui.class.affinity", { branches = affinity }))
		end
		local desc = ClassText.classDesc(classId)
		if desc then
			text(detailPane, desc)
		end

		if entry.acquiring then
			text(detailPane, UiText.get("ui.class.acquiringLine"), { Font = UiTheme.fontBold })
			progressBar(
				detailPane,
				entry.share,
				UiText.get("ui.class.acquiring", { percent = ClassFormat.percent(entry.share) })
			)
			mutedText(detailPane, UiText.get("ui.class.acquiringHint"))
		else
			local mastery = ClassClient.getMasteryRank()
			text(detailPane, UiText.get("ui.class.rankOf", { rank = entry.rank, max = mastery }), {
				Font = UiTheme.fontBold,
			})
			local rarityInfo = ClassClient.getRarityInfo(entry.rarity)
			local kpBase = if rarityInfo then rarityInfo.kpBase else 0
			local fraction = ClassFormat.rankFraction(kpBase, entry.rank, entry.kpToNext)
			local label = if entry.kpToNext
				then UiText.get(
					"ui.class.kpToNext",
					{ kp = entry.kpToNext, rank = entry.rank + 1, total = entry.kp }
				)
				else UiText.get("ui.class.kpMastered", { total = entry.kp })
			progressBar(detailPane, fraction, label)
		end

		if current.main == classId and next(current.attributeBonus) ~= nil then
			local parts: { string } = {}
			for attribute, bonus in current.attributeBonus do
				table.insert(parts, UiText.get("attr." .. attribute) .. " +" .. bonus)
			end
			table.sort(parts)
			mutedText(
				detailPane,
				UiText.get("ui.class.attributeBonus", { list = table.concat(parts, ", ") })
			)
		end

		buildClassSkills(classId)

		heading(detailPane, UiText.get("ui.class.chooseHeading"))
		local choice = ClassFormat.choice(current, classId)
		local function choiceButton(
			name: string,
			label: string,
			ok: boolean,
			reason: string?,
			run: () -> ()
		)
			local b = actionButton(detailPane, name, label, ok, true)
			b.Activated:Connect(function()
				if busy then
					return
				end
				if not ok then
					setMessage(ClassText.answer(reason or "unknown"), true)
					return
				end
				run()
			end)
			if reason then
				text(detailPane, ClassText.answer(reason), {
					TextSize = UiTheme.textSize.small,
					TextColor3 = colors.textMuted,
				})
			end
		end
		choiceButton(
			"SetMain",
			UiText.get("ui.class.setMain"),
			choice.canMain,
			choice.reasonMain,
			function()
				runAction(function()
					return ClassClient.choose(classId, current.sub)
				end, "ui.class.doneMain")
			end
		)
		choiceButton(
			"SetSub",
			UiText.get("ui.class.setSub"),
			choice.canSub,
			choice.reasonSub,
			function()
				local mainId = current.main
				if mainId == nil then
					setMessage(ClassText.answer("noMain"), true)
					return
				end
				runAction(function()
					return ClassClient.choose(mainId, classId)
				end, "ui.class.doneSub")
			end
		)
		if current.sub == classId and current.main then
			local mainId = current.main
			local clearButton =
				actionButton(detailPane, "ClearSub", UiText.get("ui.class.clearSub"), true, false)
			clearButton.Activated:Connect(function()
				runAction(function()
					return ClassClient.choose(mainId, nil)
				end, "ui.class.doneClearSub")
			end)
		end
		mutedText(detailPane, UiText.get("ui.class.chooseNote"))
	end

	-- Reiter Kombinieren ------------------------------------------------------------------------------
	local function inputLine(classId: string): string
		local entry = ClassClient.getEntry(classId)
		local name = ClassText.className(classId)
		if entry == nil then
			return name .. " · " .. UiText.get("ui.class.inputMissing")
		elseif entry.acquiring then
			return name
				.. " · "
				.. UiText.get("ui.class.acquiring", { percent = ClassFormat.percent(entry.share) })
		end
		local mastery = ClassClient.getMasteryRank()
		local state = if entry.rank >= mastery
			then UiText.get("ui.class.inputMastered")
			else UiText.get("ui.class.inputNotMastered", { rank = entry.rank, max = mastery })
		return name .. " · " .. state
	end

	local function recipeStatus(recipe: ClassClient.RecipeView): string
		if not recipe.known then
			return UiText.get("ui.class.recipeUnknownShort")
		elseif recipe.ready then
			return UiText.get("ui.class.recipeReady")
		end
		return UiText.get("ui.class.recipeNotReady")
	end

	local function sortedRecipes(current: ClassClient.ClassView): { ClassClient.RecipeView }
		return ClassFormat.sortRecipes(current.recipes :: any, ClassClient.rarityOrder) :: any
	end

	local function recipeById(current: ClassClient.ClassView, id: string?): ClassClient.RecipeView?
		for _, recipe in current.recipes do
			if recipe.recipeId == id then
				return recipe
			end
		end
		return nil
	end

	local function buildCombineList(current: ClassClient.ClassView)
		if #current.recipes == 0 then
			text(listPane, UiText.get("ui.class.noRecipes"))
			return
		end
		for _, recipe in sortedRecipes(current) do
			local isSelected = recipe.recipeId == selectedRecipe
			local b = listButton("Recipe_" .. recipe.recipeId)
			local resultName = if recipe.known then ClassText.className(recipe.result) else "?"
			b.Text = (if isSelected then "✓ " else "")
				.. ClassText.className(recipe.inputs[1])
				.. " + "
				.. ClassText.className(recipe.inputs[2])
				.. " → "
				.. resultName
				.. "\n"
				.. recipeStatus(recipe)
			local info = ClassClient.getClassInfo(recipe.result)
			local accent = if recipe.known and info then rarityColor(info.rarity) else nil
			styleSelectable(b, isSelected, accent, not recipe.ready)
			b.Activated:Connect(function()
				selectedRecipe = recipe.recipeId
				render()
			end)
		end
	end

	local requirementOrder = { "themeMaterial", "soloExam", "attunementStone", "groupExam" }

	local function costLines(resultId: string): { string }
		local lines: { string } = {}
		local cost = ClassClient.getCombineCost(resultId)
		if cost == nil then
			return lines
		end
		table.insert(lines, UiText.get("ui.class.costGold", { gold = cost.gold }))
		if type(cost.minLevel) == "number" and cost.minLevel > 1 then
			table.insert(lines, UiText.get("ui.class.costLevel", { level = cost.minLevel }))
		end
		local needs: { string } = {}
		for _, name in requirementOrder do
			if cost[name] then
				table.insert(needs, UiText.get("class.requirement." .. name))
			end
		end
		if #needs > 0 then
			table.insert(
				lines,
				UiText.get("ui.class.costNeeds", { list = table.concat(needs, ", ") })
			)
		end
		if type(cost.cooldownDays) == "number" and cost.cooldownDays > 0 then
			table.insert(lines, UiText.get("ui.class.costCooldown", { days = cost.cooldownDays }))
		end
		return lines
	end

	local function openCombineDialog(recipe: ClassClient.RecipeView)
		local nameA = ClassText.className(recipe.inputs[1])
		local nameB = ClassText.className(recipe.inputs[2])
		dialogBody.Text = UiText.get("ui.class.combineBody", {
			a = nameA,
			b = nameB,
			result = ClassText.className(recipe.result),
		})
		dialogLoss.Text = UiText.get("ui.class.combineLoss", { a = nameA, b = nameB })
		dialogCost.Text = table.concat(costLines(recipe.result), "\n")
		confirmOpen = true
		dialog.Visible = true
		main.Interactable = false
		if
			UserInputService.GamepadEnabled
			and UiKit.isGamepadInput(UserInputService:GetLastInputType())
		then
			GuiService.SelectedObject = cancelButton -- Voreinstellung: nicht kombinieren
		end
	end

	local function buildCombineDetail(current: ClassClient.ClassView)
		local recipe = recipeById(current, selectedRecipe)
		if recipe == nil then
			text(detailPane, UiText.get("ui.class.selectRecipeHint"))
			return
		end
		local info = ClassClient.getClassInfo(recipe.result)
		local rarity = if info then info.rarity else "common"

		heading(detailPane, UiText.get("ui.class.youGive"))
		for _, inputId in recipe.inputs do
			text(detailPane, "• " .. inputLine(inputId))
		end
		heading(detailPane, UiText.get("ui.class.youGet"))
		if recipe.known then
			text(detailPane, ClassText.className(recipe.result), {
				Font = UiTheme.fontBold,
				TextSize = UiTheme.textSize.title,
				TextColor3 = colors.gold,
			})
			text(detailPane, ClassText.rarity(rarity), {
				Font = UiTheme.fontBold,
				TextColor3 = rarityColor(rarity),
			})
			local affinity = ClassText.affinity(recipe.result, UiTheme.branchSymbol)
			if affinity ~= "" then
				mutedText(detailPane, UiText.get("ui.class.affinity", { branches = affinity }))
			end
			local desc = ClassText.classDesc(recipe.result)
			if desc then
				text(detailPane, desc)
			end
			heading(detailPane, UiText.get("ui.class.costHeading"))
			for _, line in costLines(recipe.result) do
				text(detailPane, "• " .. line)
			end
		else
			text(detailPane, "?", {
				Font = UiTheme.fontBold,
				TextSize = UiTheme.textSize.title,
				TextColor3 = colors.textMuted,
			})
			mutedText(detailPane, UiText.get("ui.class.silhouetteHint"))
		end

		local warning = text(
			detailPane,
			UiText.get("ui.class.combineLoss", {
				a = ClassText.className(recipe.inputs[1]),
				b = ClassText.className(recipe.inputs[2]),
			}),
			{ Font = UiTheme.fontBold, TextColor3 = colors.error }
		)
		warning.Name = "Warning"

		local reason: string? = nil
		if not recipe.known then
			reason = "recipeUnknown"
		elseif not recipe.ready then
			reason = "notMastered"
		end
		local ok = reason == nil
		local b = actionButton(detailPane, "Combine", UiText.get("ui.class.combine"), ok, true)
		b.Activated:Connect(function()
			if busy then
				return
			end
			if reason then
				setMessage(ClassText.answer(reason), true)
				return
			end
			openCombineDialog(recipe)
		end)
		if reason then
			text(detailPane, ClassText.answer(reason), {
				TextSize = UiTheme.textSize.small,
				TextColor3 = colors.textMuted,
			})
		end
	end

	-- Reiter Weitergabe -------------------------------------------------------------------------------
	local dynamicUpdates: { () -> () } = {}

	local function distanceTo(other: Player): number?
		local mine = Players.LocalPlayer.Character
		local theirs = other.Character
		local a = if mine then mine:FindFirstChild("HumanoidRootPart") else nil
		local b = if theirs then theirs:FindFirstChild("HumanoidRootPart") else nil
		if a and b and a:IsA("BasePart") and b:IsA("BasePart") then
			return (a.Position - b.Position).Magnitude
		end
		return nil
	end

	local function buildTransfer(current: ClassClient.ClassView)
		dynamicUpdates = {}
		local training = ClassClient.getTraining()
		local trainingConfig = ClassClient.getTrainingConfig()

		-- Buch
		heading(detailPane, UiText.get("ui.class.bookHeading"))
		text(detailPane, UiText.get("ui.class.bookBody"))
		local books = ClassClient.getBooks()
		if #books == 0 then
			mutedText(detailPane, UiText.get("ui.class.bookNone"))
		else
			for _, book in books do
				mutedText(detailPane, "• " .. (book.label or book.itemId))
			end
		end
		local read =
			actionButton(detailPane, "ReadBook", UiText.get("ui.class.bookRead"), true, true)
		read.Activated:Connect(function()
			runAction(function()
				return ClassClient.readBook(nil)
			end, "ui.class.doneBook")
		end)

		-- Angebot an mich
		heading(detailPane, UiText.get("ui.class.offerHeading"))
		local offer = training.incoming
		if offer then
			local line = text(detailPane, "", { Font = UiTheme.fontBold })
			local function updateOffer()
				local live = ClassClient.getTraining().incoming
				if live then
					line.Text = UiText.get("ui.class.offerLine", {
						teacher = ClassText.playerName(live.teacherUserId),
						class = ClassText.className(live.classId),
						time = ClassFormat.duration(live.expiresAt - os.clock()),
					})
				end
			end
			updateOffer()
			table.insert(dynamicUpdates, updateOffer)
			local accept = actionButton(
				detailPane,
				"AcceptOffer",
				UiText.get("ui.class.offerAccept"),
				true,
				true
			)
			accept.Activated:Connect(function()
				runAction(function()
					return ClassClient.acceptOffer()
				end, "ui.class.doneAccept")
			end)
		else
			mutedText(detailPane, UiText.get("ui.class.offerNone"))
		end

		-- laufende Sitzung
		heading(detailPane, UiText.get("ui.class.sessionHeading"))
		local session = training.session
		if session then
			text(
				detailPane,
				UiText.get("ui.class.sessionText", {
					partner = ClassText.playerName(session.partnerUserId),
					class = ClassText.className(session.classId),
				}),
				{ Font = UiTheme.fontBold }
			)
			local back: Frame = UiKit.new("Frame", {
				Name = "SessionBar",
				LayoutOrder = nextOrder(),
				Size = UDim2.new(1, 0, 0, BAR_HEIGHT),
				BackgroundColor3 = colors.barBack,
			}, detailPane)
			UiKit.addCorner(back)
			UiKit.addStroke(back, colors.textMuted, 1)
			local fill: Frame = UiKit.new("Frame", {
				Name = "Fill",
				Size = UDim2.fromScale(0, 1),
				BackgroundColor3 = colors.gold,
				BorderSizePixel = 0,
			}, back)
			UiKit.addCorner(fill)
			local timeLabel = mutedText(detailPane, "")
			local function updateSession()
				local live = ClassClient.getTraining().session
				if live then
					local left = ClassFormat.remaining(live.startedAt, os.clock(), live.total)
					fill.Size =
						UDim2.fromScale(ClassFormat.holdFraction(live.total - left, live.total), 1)
					timeLabel.Text = UiText.get("ui.class.sessionTime", {
						time = ClassFormat.duration(left),
						total = ClassFormat.duration(live.total),
					})
				end
			end
			updateSession()
			table.insert(dynamicUpdates, updateSession)
			local stop = actionButton(
				detailPane,
				"StopTraining",
				UiText.get("ui.class.trainingStop"),
				true,
				false
			)
			stop.Activated:Connect(function()
				runAction(function()
					return ClassClient.stopTraining()
				end, "ui.class.doneStop")
			end)
		else
			mutedText(detailPane, UiText.get("ui.class.sessionNone"))
		end

		-- Training anbieten
		heading(detailPane, UiText.get("ui.class.teachHeading"))
		mutedText(
			detailPane,
			UiText.get("ui.class.teachBody", {
				studs = trainingConfig.proximityStuds,
				minutes = trainingConfig.sessionMinutes,
			})
		)
		local teachable = ClassFormat.teachable(current, ClassClient.getMasteryRank())
		if selectedTeachClass == nil or table.find(teachable, selectedTeachClass) == nil then
			selectedTeachClass = teachable[1]
		end
		if #teachable == 0 then
			mutedText(detailPane, UiText.get("ui.class.teachNone"))
			return
		end
		text(detailPane, UiText.get("ui.class.teachPickClass"), { Font = UiTheme.fontBold })
		for _, classId in teachable do
			local isSelected = classId == selectedTeachClass
			local b = actionButton(
				detailPane,
				"Teach_" .. classId,
				(if isSelected then "✓ " else "") .. ClassText.className(classId),
				true,
				false
			)
			styleSelectable(b, isSelected, nil, nil)
			b.Activated:Connect(function()
				selectedTeachClass = classId
				render()
			end)
		end
		text(detailPane, UiText.get("ui.class.teachPickPlayer"), { Font = UiTheme.fontBold })
		local others: { Player } = {}
		for _, other in Players:GetPlayers() do
			if other ~= Players.LocalPlayer then
				table.insert(others, other)
			end
		end
		table.sort(others, function(a: Player, b: Player): boolean
			return a.DisplayName < b.DisplayName
		end)
		if #others == 0 then
			mutedText(detailPane, UiText.get("ui.class.teachNoPlayers"))
		end
		for _, other in others do
			local b =
				actionButton(detailPane, "Offer_" .. other.UserId, other.DisplayName, true, false)
			local function updateDistance()
				local distance = distanceTo(other)
				local near = distance ~= nil and distance <= trainingConfig.proximityStuds
				b.Text = other.DisplayName
					.. " · "
					.. UiText.get(if near then "ui.class.near" else "ui.class.far")
				b.TextColor3 = if near then colors.text else colors.textMuted
			end
			updateDistance()
			table.insert(dynamicUpdates, updateDistance)
			b.Activated:Connect(function()
				local classId = selectedTeachClass
				if classId == nil then
					return
				end
				runAction(function()
					return ClassClient.offerTraining(other.UserId, classId)
				end, "ui.class.doneOffer")
			end)
		end
		local outgoing = training.outgoing
		if outgoing then
			local line = mutedText(detailPane, "")
			local function updateOutgoing()
				local live = ClassClient.getTraining().outgoing
				line.Text = if live
					then UiText.get("ui.class.outgoingLine", {
						student = ClassText.playerName(live.studentUserId),
						class = ClassText.className(live.classId),
						time = ClassFormat.duration(live.expiresAt - os.clock()),
					})
					else ""
			end
			updateOutgoing()
			table.insert(dynamicUpdates, updateOutgoing)
		end
	end

	-- Reiter, Kopf, Layout -------------------------------------------------------------------------------
	local function refreshTabs()
		for tabId, tab in tabButtons do
			local isSelected = tabId == selectedTab
			tab.Text = (if isSelected then "✓ " else "") .. UiText.get("ui.class.tab." .. tabId)
			styleSelectable(tab, isSelected, nil, nil)
		end
	end

	local function layout()
		local size = panel.AbsoluteSize / uiScale.Scale
		local gap = sizes.gap
		local single = selectedTab == "transfer"
		listPane.Visible = not single
		if single then
			detailPane.Position = UDim2.fromScale(0, 0)
			detailPane.Size = UDim2.fromScale(1, 1)
		elseif size.X < size.Y then
			listPane.Position = UDim2.fromScale(0, 0)
			listPane.Size = UDim2.new(1, 0, LIST_FRACTION_PORTRAIT, -gap / 2)
			detailPane.Position = UDim2.new(0, 0, LIST_FRACTION_PORTRAIT, gap / 2)
			detailPane.Size = UDim2.new(1, 0, 1 - LIST_FRACTION_PORTRAIT, -gap / 2)
		else
			listPane.Position = UDim2.fromScale(0, 0)
			listPane.Size = UDim2.new(LIST_FRACTION_WIDE, -gap / 2, 1, 0)
			detailPane.Position = UDim2.new(LIST_FRACTION_WIDE, gap / 2, 0, 0)
			detailPane.Size = UDim2.new(1 - LIST_FRACTION_WIDE, -gap / 2, 1, 0)
		end
	end

	local function isGamepadActive(): boolean
		return UserInputService.GamepadEnabled
			and UiKit.isGamepadInput(UserInputService:GetLastInputType())
	end

	local function focusFirst()
		if not shown or not isGamepadActive() then
			return
		end
		local target: GuiObject? = nil
		if selectedTab == "collection" and selectedClass then
			target = listPane:FindFirstChild("Row_" .. selectedClass) :: GuiObject?
		elseif selectedTab == "combine" and selectedRecipe then
			target = listPane:FindFirstChild("Recipe_" .. selectedRecipe) :: GuiObject?
		end
		GuiService.SelectedObject = target or tabButtons[selectedTab]
	end

	render = function()
		if rendering then
			return
		end
		rendering = true
		local current = viewOrNil()

		local focusName: string? = nil
		local focusInList = false
		local selectedObject = GuiService.SelectedObject
		if selectedObject and selectedObject:IsDescendantOf(body) then
			focusName = selectedObject.Name
			focusInList = selectedObject:IsDescendantOf(listPane)
		end
		local listScroll = listPane.CanvasPosition
		local detailScroll = detailPane.CanvasPosition

		refreshTabs()
		clear(listPane)
		clear(detailPane)
		dynamicUpdates = {}
		order = 0
		if current == nil then
			text(detailPane, UiText.get("ui.class.noData"))
			infoLabel.Text = ""
		else
			if selectedClass == nil or ClassClient.getEntry(selectedClass) == nil then
				selectedClass = if current.main
					then current.main
					else (if current.classes[1] then current.classes[1].id else nil)
			end
			infoLabel.Text = UiText.get("ui.class.infoLine", {
				main = if current.main
					then ClassText.className(current.main)
					else UiText.get("ui.class.none"),
				sub = if current.sub
					then ClassText.className(current.sub)
					else UiText.get("ui.class.none"),
			})
			if selectedTab == "collection" then
				buildCollectionList(current)
				order = 0
				buildCollectionDetail(current)
			elseif selectedTab == "combine" then
				buildCombineList(current)
				order = 0
				buildCombineDetail(current)
			else
				buildTransfer(current)
			end
		end
		closeButton.BackgroundTransparency = if busy then DISABLED_TRANSPARENCY else 0
		layout()

		if focusName and isGamepadActive() and not confirmOpen then
			local pane = if focusInList then listPane else detailPane
			local again = pane:FindFirstChild(focusName, true)
			if again and again:IsA("GuiObject") then
				GuiService.SelectedObject = again
			end
		end
		task.defer(function()
			listPane.CanvasPosition = listScroll
			detailPane.CanvasPosition = detailScroll
		end)
		rendering = false
	end

	-- Dialog -------------------------------------------------------------------------------------------
	local holdStart: number? = nil
	local holdConnection: RBXScriptConnection? = nil
	local holdSeconds = ClassClient.getCombineConfig().confirmHoldSeconds

	local function holdCancel()
		holdStart = nil
		if holdConnection then
			holdConnection:Disconnect()
			holdConnection = nil
		end
		holdFill.Size = UDim2.fromScale(0, 1)
	end

	local function setConfirm(open: boolean)
		holdCancel()
		confirmOpen = open
		dialog.Visible = open
		main.Interactable = not open
		if not open and shown and isGamepadActive() then
			focusFirst()
		end
	end

	local function holdFinished()
		holdCancel()
		local current = viewOrNil()
		local recipe = if current then recipeById(current, selectedRecipe) else nil
		setConfirm(false)
		if recipe == nil then
			return
		end
		runAction(function()
			return ClassClient.combine(recipe.inputs[1], recipe.inputs[2], recipe.recipeId)
		end, "ui.class.doneCombine")
	end

	local function holdBegin()
		if holdStart ~= nil or busy or not confirmOpen then
			return
		end
		local started = os.clock()
		holdStart = started
		holdConnection = RunService.Heartbeat:Connect(function()
			local fraction = ClassFormat.holdFraction(os.clock() - started, holdSeconds)
			holdFill.Size = UDim2.fromScale(fraction, 1)
			if fraction >= 1 then
				holdFinished()
			end
		end)
	end

	local function isPointer(input: InputObject): boolean
		return input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
	end

	local function isHoldKey(input: InputObject): boolean
		return table.find(HOLD_KEYS, input.KeyCode) ~= nil
	end

	-- Bedienung ----------------------------------------------------------------------------------------
	for tabId, tab in tabButtons do
		tab.Activated:Connect(function()
			if selectedTab ~= tabId then
				selectedTab = tabId
				render()
			end
		end)
	end

	local function nextTab(step: number)
		local index = table.find(TABS, selectedTab) or 1
		selectedTab = TABS[(index - 1 + step) % #TABS + 1]
		render()
		focusFirst()
	end

	cancelButton.Activated:Connect(function()
		setConfirm(false)
	end)
	holdButton.InputBegan:Connect(function(input: InputObject)
		if isPointer(input) then
			holdBegin()
		end
	end)
	local view = {} :: View

	-- Esc/B: zuerst die offene Rückfrage abbrechen, sonst das Fenster schließen.
	local function closeOrCancel()
		if confirmOpen then
			setConfirm(false)
		else
			view.hide()
		end
	end

	local function onTabKey(
		_: string,
		state: Enum.UserInputState,
		input: InputObject
	): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin and not confirmOpen then
			nextTab(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
		end
		return Enum.ContextActionResult.Sink
	end

	local function onSink(
		_: string,
		_state: Enum.UserInputState,
		_input: InputObject
	): Enum.ContextActionResult
		return Enum.ContextActionResult.Sink -- keine Skills und kein Angriff bei offenem Fenster
	end

	closeButton.Activated:Connect(function()
		view.hide()
	end)

	local connections: { RBXScriptConnection } = {}
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject)
			-- Tastatur/Gamepad: Halten mit A bzw. Eingabe, solange der Knopf gewählt ist
			if confirmOpen and isHoldKey(input) and GuiService.SelectedObject == holdButton then
				holdBegin()
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if holdStart ~= nil and (isPointer(input) or isHoldKey(input)) then
				holdCancel()
			end
		end)
	)
	local function updateHint()
		hint.Visible = shown and isGamepadActive()
	end
	table.insert(
		connections,
		UserInputService.LastInputTypeChanged:Connect(function()
			updateHint()
			if shown and isGamepadActive() and GuiService.SelectedObject == nil then
				if confirmOpen then
					GuiService.SelectedObject = cancelButton
				else
					focusFirst()
				end
			end
		end)
	)
	local function rescale()
		local scale = UiTheme.scaleFor(gui.AbsoluteSize.Y)
		uiScale.Scale = scale
		scaleHolder.Size = UDim2.fromScale(1 / scale, 1 / scale)
		refreshArea()
		layout()
	end
	table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale))
	table.insert(connections, panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout))
	local unsubscribeChanged = ClassClient.onChanged(function()
		if shown and not busy then
			render()
		end
	end)
	local unsubscribeSkills = SkillClient.onChanged(function()
		if shown and not busy and selectedTab == "collection" then
			render()
		end
	end)
	-- Zeiten und Abstände im Reiter Weitergabe laufen weiter, ohne die Liste neu zu bauen
	local sinceRefresh = 0
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			if not shown or selectedTab ~= "transfer" then
				return
			end
			sinceRefresh += dt
			if sinceRefresh < REFRESH_SECONDS then
				return
			end
			sinceRefresh = 0
			for _, update in dynamicUpdates do
				update()
			end
		end)
	)
	table.insert(
		connections,
		Players.PlayerAdded:Connect(function()
			if shown and selectedTab == "transfer" then
				render()
			end
		end)
	)
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function()
			if shown and selectedTab == "transfer" then
				task.defer(render)
			end
		end)
	)

	-- Öffentliche Schnittstelle ------------------------------------------------------------------------
	function view.show()
		if shown or ClassClient.getView() == nil then
			return
		end
		shown = true
		setConfirm(false)
		setMessage("", false)
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		gui.Enabled = true
		local high = Enum.ContextActionPriority.High.Value
		WindowManager.opened(BACK_ACTION, closeOrCancel) -- Esc und B über den Fensterstapel (T-0038)
		ContextActionService:BindActionAtPriority(
			TAB_ACTION,
			onTabKey,
			false,
			high,
			Enum.KeyCode.ButtonL1,
			Enum.KeyCode.ButtonR1
		)
		ContextActionService:BindActionAtPriority(
			SINK_ACTION,
			onSink,
			false,
			high,
			table.unpack(SINK_KEYS)
		)
		rescale()
		render()
		updateHint()
		focusFirst()
	end

	function view.hide()
		if not shown then
			return
		end
		shown = false
		setConfirm(false)
		WindowManager.closed(BACK_ACTION)
		ContextActionService:UnbindAction(TAB_ACTION)
		ContextActionService:UnbindAction(SINK_ACTION)
		gui.Enabled = false
		hint.Visible = false
		if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	end

	function view.toggle()
		if shown then
			view.hide()
		else
			view.show()
		end
	end

	function view.isShown(): boolean
		return shown
	end

	function view.destroy()
		view.hide()
		holdCancel()
		for _, connection in connections do
			connection:Disconnect()
		end
		unsubscribeChanged()
		unsubscribeSkills()
		gui:Destroy()
	end

	return view
end

return ClassWindowView

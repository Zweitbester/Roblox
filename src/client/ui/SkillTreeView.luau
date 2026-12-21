--!strict
-- SkillTreeView: Fenster "Skills" (T-0019, UI-Teil): drei Zweige als Reiter, je vier Reihen (Tiers) mit Skills,
-- Rang und Freischaltung, Details mit Rang-XP, Rang-Boni (5/8/10), Lernen (Gedächtnis), Vergessen und
-- Zurücksetzen mit Rückfrage, Slot belegen/leeren.
-- Nur Darstellung und Navigation: gelernt, belegt und zurückgesetzt wird über SkillClient (Server entscheidet;
-- Ablehnungscodes erscheinen als Text). Vorschau (canLearn) rechnet mit denselben Regeln wie der Server.
-- Bedienung: Touch und Maus (Schaltflächen), Gamepad (GuiService-Auswahl, B = schließen/Dialog zu,
-- LB/RB = Zweig wechseln). Wireframe: design/ui/skills.md. Alle Texte über UiText.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local SkillCast = require(game:GetService("ReplicatedStorage").Shared.SkillCast)
local SkillClient = require(script.Parent.Parent.SkillClient)
local SkillFormat = require(script.Parent.SkillFormat)
local SkillText = require(script.Parent.SkillText)
local SkillView = require(script.Parent.SkillView)
local SkillRules = require(game:GetService("ReplicatedStorage").Shared.SkillRules)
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

local GUI_NAME = "SkillTree"
local DISPLAY_ORDER = 20
local BAR_HEIGHT = 20
local BACK_ACTION = "SkillTreeBack"
local TAB_ACTION = "SkillTreeBranch"
local SINK_ACTION = "SkillTreeSink"
local PANEL_FRACTION = UDim2.fromScale(0.96, 0.94)
local TITLE_HEIGHT = 36
local POINTS_HEIGHT = 28
local TABS_HEIGHT = 64
local MESSAGE_HEIGHT = 40
local LIST_FRACTION_WIDE = 0.45
local LIST_FRACTION_PORTRAIT = 0.5
local DOTS_WIDTH = 110
local DIALOG_MAX_WIDTH = 460
local DISABLED_TRANSPARENCY = 0.5
local SLOT_CELL = 56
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

local colors = UiTheme.colors
local sizes = UiTheme.size

local SkillTreeView = {}

local function branchColor(branch: string): Color3
	if branch == "melee" then
		return colors.melee
	elseif branch == "ranged" then
		return colors.ranged
	end
	return colors.magic
end

local function answerText(code: string): string
	local key = "skill.answer." .. code
	local text = UiText.get(key)
	if text == key then
		return UiText.get("skill.answer.unknown")
	end
	return text
end

function SkillTreeView.new(): View
	local cfg = SkillClient.getConfig()
	local branchIds = cfg.branchIds

	local shown = false
	local busy = false
	local confirmOpen = false
	local dialogMode = "reset" -- "reset" | "forget"
	local forgetTarget: string? = nil
	local selectedBranch: string = branchIds[1]
	local selectedSkill: string? = nil
	local firstShow = true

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

	-- main: alles außer dem Bestätigungsdialog (wird bei offenem Dialog gesperrt)
	local main: Frame = UiKit.new("Frame", {
		Name = "Main",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, panel)

	local headerHeight = TITLE_HEIGHT + POINTS_HEIGHT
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
		Text = UiText.get("ui.skill.title"),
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
		Text = UiText.get("ui.skill.hintGamepad"),
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
	}, header)
	local pointsLabel = UiKit.label({
		Name = "Points",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 0, POINTS_HEIGHT),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.body,
		TextColor3 = colors.text,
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
	for index, branchId in branchIds do
		local tab = UiKit.button("Tab_" .. branchId, tabsRow)
		tab.Position = UDim2.fromScale((index - 1) / #branchIds, 0)
		tab.Size = UDim2.new(1 / #branchIds, -sizes.gap / 2, 1, 0)
		tab.TextSize = UiTheme.textSize.body
		tabButtons[branchId] = tab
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
	local resetButton = UiKit.button("Reset", footer)
	resetButton.AnchorPoint = Vector2.new(0, 1)
	resetButton.Position = UDim2.fromScale(0, 1)
	resetButton.Size = UDim2.new(0.4, 0, 0, sizes.touchTarget)
	resetButton.Text = UiText.get("ui.skill.reset")
	local closeButton = UiKit.button("Close", footer)
	closeButton.AnchorPoint = Vector2.new(1, 1)
	closeButton.Position = UDim2.fromScale(1, 1)
	closeButton.Size = UDim2.new(0.4, 0, 0, sizes.touchTarget)
	closeButton.Text = UiText.get("ui.skill.close")
	closeButton.BackgroundColor3 = colors.gold
	closeButton.TextColor3 = colors.onGold
	resetButton.NextSelectionRight = closeButton
	closeButton.NextSelectionLeft = resetButton

	-- Bestätigungsdialog (Zurücksetzen) --------------------------------------------------------------
	local dialog: Frame = UiKit.new("Frame", {
		Name = "ResetDialog",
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
	local dialogTitle = dialogLabel(1, {
		Text = UiText.get("ui.skill.resetTitle"),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
	})
	local dialogBody = dialogLabel(2, { Text = UiText.get("ui.skill.resetBody") })
	local dialogCost = dialogLabel(3, { Text = "", Font = UiTheme.fontBold })
	local dialogButtons: Frame = UiKit.new("Frame", {
		Name = "Buttons",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, sizes.touchTarget),
		BackgroundTransparency = 1,
		ZIndex = 12,
	}, box)
	local cancelButton = UiKit.button("Cancel", dialogButtons)
	cancelButton.Size = UDim2.new(0.48, 0, 1, 0)
	cancelButton.Text = UiText.get("ui.skill.cancel")
	cancelButton.ZIndex = 12
	local confirmButton = UiKit.button("ConfirmReset", dialogButtons)
	confirmButton.AnchorPoint = Vector2.new(1, 0)
	confirmButton.Position = UDim2.fromScale(1, 0)
	confirmButton.Size = UDim2.new(0.48, 0, 1, 0)
	confirmButton.Text = UiText.get("ui.skill.resetConfirm")
	confirmButton.ZIndex = 12
	cancelButton.NextSelectionRight = confirmButton
	confirmButton.NextSelectionLeft = cancelButton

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

	local skillName = SkillText.skillName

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

	local function setMessage(content: string, isError: boolean)
		messageLabel.Text = content
		messageLabel.TextColor3 = if isError then colors.error else colors.text
	end

	-- Daten aus dem Stand des Servers (nur Anzeige und Vorschau)
	local function currentState(): (SkillRules.State?, SkillRules.Context?)
		local current = SkillClient.getView()
		if current == nil then
			return nil, nil
		end
		local state: SkillRules.State = {
			ranks = current.ranks,
			rankXp = current.rankXp,
			known = current.known,
			slots = current.slots,
			questPoints = 0,
			resetUsed = false,
			memoryBonus = 0,
		}
		local ctx: SkillRules.Context = {
			level = current.level,
			affinities = current.affinities,
			extraPoints = nil,
		}
		return state, ctx
	end

	-- Rang für die Anzeige (bleibt nach dem Vergessen); 0 = nie gelernt.
	local function rankOf(skillId: string): number
		local current = SkillClient.getView()
		return if current then SkillView.displayRank(current.ranks, current.known, skillId) else 0
	end

	local function isLearned(skillId: string): boolean
		local current = SkillClient.getView()
		return current ~= nil and current.known[skillId] == true
	end

	local function slotOf(skillId: string): number?
		local current = SkillClient.getView()
		if current == nil then
			return nil
		end
		for slot = 1, cfg.maxSlots do
			if current.slots[tostring(slot)] == skillId then
				return slot
			end
		end
		return nil
	end

	-- Ist die Reihe `tier` im Zweig frei? (Anzeige "gesperrt" / "frei")
	local function tierOpen(branchId: string, tier: number): boolean
		local state, ctx = currentState()
		if state == nil or ctx == nil then
			return false
		end
		return (SkillRules.tierStatus(cfg, state, ctx, branchId, tier))
	end

	-- Listen und Details -----------------------------------------------------------------------------
	local rowButtons: { [string]: { button: TextButton, dots: TextLabel } } = {}
	local tierHeaders: { [number]: TextLabel } = {}
	local builtBranch: string? = nil
	local render: () -> ()
	local setConfirm: (boolean, string?) -> ()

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

	local function buildList()
		clear(listPane)
		rowButtons = {}
		tierHeaders = {}
		order = 0
		local branchInfo = cfg.branches[selectedBranch]
		if branchInfo == nil then
			return
		end
		local rows = SkillFormat.tierRows(cfg, selectedBranch)
		for tier, ids in rows do
			tierHeaders[tier] = text(listPane, "", {
				Font = UiTheme.fontBold,
				TextSize = UiTheme.textSize.small,
			})
			for _, skillId in ids do
				local b = UiKit.button(skillId, listPane)
				b.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
				b.LayoutOrder = nextOrder()
				b.TextXAlignment = Enum.TextXAlignment.Left
				b.TextSize = UiTheme.textSize.body
				UiKit.new("UIPadding", {
					PaddingLeft = UDim.new(0, sizes.padding),
					PaddingRight = UDim.new(0, DOTS_WIDTH + sizes.gap),
				}, b)
				local dots = UiKit.label({
					Name = "Dots",
					AnchorPoint = Vector2.new(0, 0),
					Position = UDim2.new(1, sizes.gap, 0, 0),
					Size = UDim2.new(0, DOTS_WIDTH, 1, 0),
					TextXAlignment = Enum.TextXAlignment.Right,
					TextWrapped = false,
					TextSize = UiTheme.textSize.body,
				}, b)
				b.Activated:Connect(function()
					selectedSkill = skillId
					render()
				end)
				rowButtons[skillId] = { button = b, dots = dots }
			end
		end
		builtBranch = selectedBranch
	end

	local function refreshList()
		local state, ctx = currentState()
		for tier, tierLabel in tierHeaders do
			local rule = cfg.tiers[tier]
			local open = tierOpen(selectedBranch, tier)
			local requirement = if rule.memoryInBranch == 0 and rule.minLevel <= 1
				then UiText.get("ui.skill.tierFree", { tier = tier })
				else UiText.get("ui.skill.tier", {
					tier = tier,
					points = rule.memoryInBranch,
					level = rule.minLevel,
				})
			if rule.memoryInBranch > 0 or rule.minLevel > 1 then
				requirement ..= " – " .. UiText.get(
					if open then "ui.skill.tierOpen" else "ui.skill.tierLocked"
				)
			end
			tierLabel.Text = requirement
			tierLabel.TextColor3 = if open then colors.gold else colors.textMuted
		end
		local cap = if ctx
			then SkillRules.rankCap(cfg, selectedBranch, ctx.affinities)
			else cfg.maxRank
		for skillId, row in rowButtons do
			local rank = rankOf(skillId)
			local slot = slotOf(skillId)
			local info = cfg.skills[skillId]
			local locked = not isLearned(skillId)
				and rank == 0
				and state ~= nil
				and ctx ~= nil
				and not tierOpen(info.branch, info.tier)
			local isSelected = skillId == selectedSkill
			row.button.Text = (if isSelected then "✓ " else "")
				.. skillName(skillId)
				.. (if slot then "  [" .. slot .. "]" else "")
			row.dots.Text = SkillFormat.rankDots(rank, cap, cfg.maxRank)
			row.dots.TextColor3 = if isSelected then colors.onGold else colors.text
			styleSelectable(
				row.button,
				isSelected,
				if rank > 0 then branchColor(info.branch) else nil,
				locked
			)
		end
	end

	local function learnInfo(skillId: string): (string, boolean, string?)
		-- Rückgabe: Text der Schaltfläche, darf gekauft werden, Grund (Antwortcode) wenn nicht
		local ok, code = SkillClient.canLearn(skillId)
		if code == "alreadyKnown" then
			return answerText("alreadyKnown"), false, nil
		end
		local info = cfg.skills[skillId]
		local cost = SkillRules.unlockCost(cfg, info.tier) or 0
		local label = UiText.get("skill.learn.cost", { cost = cost })
		return label, ok, if ok then nil else code
	end

	local function runAction(action: () -> (boolean, string), afterOk: (() -> ())?)
		if busy then
			return
		end
		busy = true
		setMessage(UiText.get("ui.skill.working"), false)
		task.spawn(function()
			local ok, code = action()
			busy = false
			setMessage(answerText(code), not ok)
			if ok and afterOk then
				afterOk()
			end
			if gui.Parent and shown then
				render()
			end
		end)
	end

	local function detail()
		local current = SkillClient.getView()
		if current == nil then
			text(detailPane, UiText.get("ui.skill.noData"))
			return
		end
		local skillId = selectedSkill
		if skillId == nil then
			text(detailPane, UiText.get("ui.skill.selectHint"))
			return
		end
		local info = cfg.skills[skillId]
		local rank = rankOf(skillId)
		local effective = current.effectiveRanks[skillId] or 0
		local ctxAffinities = current.affinities
		local cap = SkillRules.rankCap(cfg, info.branch, ctxAffinities)

		text(detailPane, skillName(skillId), {
			Font = UiTheme.fontBold,
			TextSize = UiTheme.textSize.title,
			TextColor3 = colors.gold,
		})
		text(
			detailPane,
			UiText.get("ui.skill.branchLine", {
				symbol = UiTheme.branchSymbol[info.branch] or "",
				branch = UiText.get("skill.branch." .. info.branch),
				tier = info.tier,
			}),
			{ TextColor3 = branchColor(info.branch), Font = UiTheme.fontBold }
		)
		text(detailPane, UiText.get("skill." .. skillId .. ".desc"))

		local learned = isLearned(skillId)
		local rankText: string
		if rank == 0 then
			rankText = UiText.get("ui.skill.notLearned")
		elseif learned then
			rankText = UiText.get("ui.skill.rankOf", { rank = rank, max = cfg.maxRank })
		else
			rankText = UiText.get("ui.skill.notLearnedRank", { rank = rank })
		end
		text(
			detailPane,
			rankText .. "   " .. SkillFormat.rankDots(rank, cap, cfg.maxRank),
			{ Font = UiTheme.fontBold }
		)
		if rank > 0 then
			local progress = SkillView.progress(
				cfg.rankUse.xpToRank,
				rank,
				current.rankXp[skillId] or 0,
				current.nextRankXp[skillId]
			)
			progressBar(
				detailPane,
				progress.fraction,
				if progress.nextXp
					then UiText.get(
						"skill.rank.progress",
						{ rank = rank, xp = progress.xp, next = progress.nextXp }
					)
					else UiText.get("skill.rank.max")
			)
		end
		if rank > 0 and effective < rank then
			mutedText(detailPane, UiText.get("ui.skill.effectiveRank", { rank = effective }))
		end
		local affinityKey = if table.find(ctxAffinities, info.branch)
			then "ui.skill.affinityYes"
			else "ui.skill.affinityNo"
		mutedText(detailPane, UiText.get(affinityKey, { max = cap }))

		local resource = SkillCast.resourceOf(cfg, skillId)
		local cost = SkillRules.resourceCost(cfg, skillId, current.level)
		local cooldown = SkillCast.cooldownSeconds(cfg, skillId, math.max(1, effective))
		mutedText(
			detailPane,
			UiText.get("skill.cost." .. resource, { cost = cost })
				.. "  ·  "
				.. UiText.get("skill.cooldown", { seconds = SkillFormat.cooldownText(cooldown) })
		)

		-- Rang-Boni (Rang 5, 8, 10)
		text(detailPane, UiText.get("skill.bonus.heading"), {
			Font = UiTheme.fontBold,
			TextColor3 = colors.gold,
			TextSize = UiTheme.textSize.button,
		})
		for _, row in SkillView.bonusRows(cfg.bonuses, skillId, rank, cap) do
			local active = row.state == "reached" and row.implemented
			local status = UiText.get(SkillView.bonusStatusKey(row), { rank = row.requiredRank })
			if not row.implemented then
				status ..= " · " .. UiText.get("skill.bonus.soon")
			end
			text(detailPane, status, {
				Name = "BonusStatus" .. row.index,
				Font = UiTheme.fontBold,
				TextSize = UiTheme.textSize.small,
				TextColor3 = if active then colors.gold else colors.textMuted,
			})
			text(detailPane, SkillText.effect(row), {
				Name = "BonusText" .. row.index,
				TextSize = UiTheme.textSize.small,
				TextColor3 = if active then colors.text else colors.textMuted,
			})
		end

		-- Lernen (Gedächtnis) / Vergessen (Rückfrage)
		if learned then
			local forget = UiKit.button("Forget", detailPane)
			forget.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
			forget.LayoutOrder = nextOrder()
			forget.Text = UiText.get("skill.forget.button")
			forget.Activated:Connect(function()
				if busy then
					return
				end
				forgetTarget = skillId
				setConfirm(true, "forget")
			end)
			mutedText(
				detailPane,
				if current.forgetCost <= 0
					then UiText.get("skill.forget.free")
					else UiText.get("skill.forget.cost", { gold = current.forgetCost })
			)
		else
			local label, canBuy, reason = learnInfo(skillId)
			local learn = UiKit.button("Learn", detailPane)
			learn.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
			learn.LayoutOrder = nextOrder()
			learn.Text = label
			learn.BackgroundColor3 = if canBuy then colors.gold else colors.surfaceRaised
			learn.TextColor3 = if canBuy then colors.onGold else colors.textMuted
			learn.Activated:Connect(function()
				if busy then
					return
				end
				if not canBuy then
					setMessage(answerText(reason or "unknown"), true)
					return
				end
				runAction(function()
					return SkillClient.learn(skillId)
				end)
			end)
			if reason then
				text(detailPane, answerText(reason), {
					TextSize = UiTheme.textSize.small,
					TextColor3 = colors.error,
				})
			end
		end

		-- Slot belegen
		text(detailPane, UiText.get("ui.skill.assign"), {
			Font = UiTheme.fontBold,
			TextColor3 = colors.gold,
			TextSize = UiTheme.textSize.button,
		})
		local grid: Frame = UiKit.new("Frame", {
			Name = "Slots",
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			LayoutOrder = nextOrder(),
		}, detailPane)
		UiKit.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(SLOT_CELL, SLOT_CELL),
			CellPadding = UDim2.fromOffset(sizes.gap / 2, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, grid)
		local currentSlot = slotOf(skillId)
		for slot = 1, cfg.maxSlots do
			local occupant = current.slots[tostring(slot)]
			local b = UiKit.button("Slot" .. slot, grid)
			b.LayoutOrder = slot
			b.TextSize = UiTheme.textSize.small
			local mark = if slot == currentSlot then "✓ " else ""
			local second = if occupant and slot ~= currentSlot
				then "\n" .. SkillFormat.abbreviation(skillName(occupant))
				else ""
			b.Text = mark .. slot .. second
			styleSelectable(b, slot == currentSlot, nil, not learned)
			b.Activated:Connect(function()
				if busy then
					return
				end
				if not learned then
					setMessage(UiText.get("skill.reject.notLearned"), true)
					return
				end
				runAction(function()
					return SkillClient.assign(slot, skillId)
				end)
			end)
		end
		if currentSlot then
			local assignedSlot: number = currentSlot
			local clearButton = UiKit.button("Clear", detailPane)
			clearButton.Size = UDim2.new(1, 0, 0, sizes.touchTarget)
			clearButton.LayoutOrder = nextOrder()
			clearButton.Text = UiText.get("ui.skill.slotClear")
			clearButton.Activated:Connect(function()
				runAction(function()
					return SkillClient.assign(assignedSlot, nil)
				end)
			end)
		end
	end

	-- Tabs, Kopf, Layout ------------------------------------------------------------------------------
	local function refreshTabs()
		local state, ctx = currentState()
		for branchId, tab in tabButtons do
			local isSelected = branchId == selectedBranch
			local points = if state then SkillRules.branchMemory(cfg, state, branchId) else 0
			local affinity = ctx ~= nil and table.find(ctx.affinities, branchId) ~= nil
			tab.Text = (if isSelected then "✓ " else "")
				.. (if affinity then "★ " else "")
				.. (UiTheme.branchSymbol[branchId] or "")
				.. " "
				.. UiText.get("skill.branch." .. branchId)
				.. "\n"
				.. UiText.get("ui.skill.branchPoints", { points = points })
			styleSelectable(tab, isSelected, branchColor(branchId), nil)
		end
	end

	local function layout()
		local size = panel.AbsoluteSize / uiScale.Scale
		local gap = sizes.gap
		if size.X < size.Y then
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
		local selected = selectedSkill
		local row = if selected then rowButtons[selected] else nil
		GuiService.SelectedObject = if row then row.button else tabButtons[selectedBranch]
	end

	render = function()
		local current = SkillClient.getView()
		-- Fokus im Detailbereich merken (der Bereich wird neu gebaut)
		local focusName: string? = nil
		local selectedObject = GuiService.SelectedObject
		if selectedObject and selectedObject:IsDescendantOf(detailPane) then
			focusName = selectedObject.Name
		end

		if
			selectedSkill == nil
			or cfg.skills[selectedSkill] == nil
			or cfg.skills[selectedSkill].branch ~= selectedBranch
		then
			local rows = SkillFormat.tierRows(cfg, selectedBranch)
			selectedSkill = if rows[1] then rows[1][1] else nil
		end
		if builtBranch ~= selectedBranch then
			buildList()
			listPane.CanvasPosition = Vector2.zero
		end
		refreshTabs()
		refreshList()
		clear(detailPane)
		order = 0
		detail()
		if focusName == nil then
			detailPane.CanvasPosition = Vector2.zero
		else
			local again = detailPane:FindFirstChild(focusName, true)
			if again and again:IsA("GuiObject") and isGamepadActive() then
				GuiService.SelectedObject = again
			end
		end

		if current then
			pointsLabel.Text = UiText.get(
				"skill.memory.points",
				{ used = current.memoryUsed, total = current.memoryTotal }
			) .. "   ·   " .. UiText.get("skill.memory.free", { free = current.memoryFree }) .. "   ·   " .. UiText.get(
				"ui.skill.level",
				{ level = current.level }
			)
		else
			pointsLabel.Text = UiText.get("ui.skill.noData")
		end
		resetButton.BackgroundTransparency = if busy then DISABLED_TRANSPARENCY else 0
		closeButton.BackgroundTransparency = if busy then DISABLED_TRANSPARENCY else 0
		layout()
	end

	-- Dialog -------------------------------------------------------------------------------------------
	setConfirm = function(open: boolean, mode: string?)
		confirmOpen = open
		dialog.Visible = open
		main.Interactable = not open
		if open then
			local current = SkillClient.getView()
			dialogMode = mode or "reset"
			local cost: number
			if dialogMode == "forget" and forgetTarget then
				local info = cfg.skills[forgetTarget]
				cost = if current then current.forgetCost else 0
				dialogTitle.Text = UiText.get("skill.forget.title")
				local forgetBody = UiText.get("skill.forget.body", {
					skill = skillName(forgetTarget),
					cost = if info then SkillRules.unlockCost(cfg, info.tier) or 0 else 0,
				}) .. "\n" .. UiText.get("skill.forget.keepsRank")
				if slotOf(forgetTarget) then
					forgetBody ..= "\n" .. UiText.get("skill.forget.slotCleared")
				end
				dialogBody.Text = forgetBody
				confirmButton.Text = UiText.get("skill.forget.confirm")
				dialogCost.Text = if cost <= 0
					then UiText.get("skill.forget.free")
					else UiText.get("skill.forget.cost", { gold = cost })
			else
				cost = if current then current.resetCost else 0
				dialogTitle.Text = UiText.get("ui.skill.resetTitle")
				dialogBody.Text = UiText.get("ui.skill.resetBody")
				confirmButton.Text = UiText.get("ui.skill.resetConfirm")
				dialogCost.Text = if cost <= 0
					then UiText.get("ui.skill.resetCostFree")
					else UiText.get("ui.skill.resetCostGold", { gold = cost })
			end
			if isGamepadActive() then
				GuiService.SelectedObject = cancelButton -- Voreinstellung: nicht ausführen
			end
		elseif shown and isGamepadActive() then
			GuiService.SelectedObject = resetButton
		end
	end

	-- Bedienung ----------------------------------------------------------------------------------------
	for branchId, tab in tabButtons do
		tab.Activated:Connect(function()
			if selectedBranch ~= branchId then
				selectedBranch = branchId
				selectedSkill = nil
				render()
			end
		end)
	end

	local function nextBranch(step: number)
		local index = table.find(branchIds, selectedBranch) or 1
		local target = branchIds[(index - 1 + step) % #branchIds + 1]
		selectedBranch = target
		selectedSkill = nil
		render()
		focusFirst()
	end

	resetButton.Activated:Connect(function()
		if busy then
			return
		end
		local current = SkillClient.getView()
		if current == nil then
			return
		end
		if next(current.known) == nil and next(current.slots) == nil then
			setMessage(answerText("nothingToReset"), true)
			return
		end
		setConfirm(true, "reset")
	end)
	cancelButton.Activated:Connect(function()
		setConfirm(false)
	end)
	confirmButton.Activated:Connect(function()
		if busy then
			return
		end
		setConfirm(false)
		local target = forgetTarget
		if dialogMode == "forget" and target then
			runAction(function()
				return SkillClient.forget(target)
			end)
			return
		end
		runAction(function()
			return SkillClient.reset()
		end)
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

	local function onBranchKey(
		_: string,
		state: Enum.UserInputState,
		input: InputObject
	): Enum.ContextActionResult
		if state == Enum.UserInputState.Begin and not confirmOpen then
			nextBranch(if input.KeyCode == Enum.KeyCode.ButtonL1 then -1 else 1)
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
	local unsubscribeChanged = SkillClient.onChanged(function()
		if shown then
			render()
		end
	end)

	-- Öffentliche Schnittstelle ------------------------------------------------------------------------
	function view.show()
		if shown or SkillClient.getView() == nil then
			return
		end
		shown = true
		if firstShow then
			firstShow = false
			local current = SkillClient.getView()
			if current and current.affinities[1] then
				selectedBranch = current.affinities[1]
			end
		end
		setConfirm(false)
		setMessage("", false)
		gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		gui.Enabled = true
		local high = Enum.ContextActionPriority.High.Value
		WindowManager.opened(BACK_ACTION, closeOrCancel) -- Esc und B über den Fensterstapel (T-0038)
		ContextActionService:BindActionAtPriority(
			TAB_ACTION,
			onBranchKey,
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
		for _, connection in connections do
			connection:Disconnect()
		end
		unsubscribeChanged()
		gui:Destroy()
	end

	return view
end

return SkillTreeView

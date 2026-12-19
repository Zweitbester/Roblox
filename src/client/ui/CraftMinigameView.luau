--!strict
-- CraftMinigameView: Minispiel Taktschmieden und Ruhiger Modus (T-0029). Zeigt den Balken mit pendelndem Zeiger und
-- Zielzone; jede Eingabe wird sofort als Zeitpunkt (ms seit Schlagbeginn) an den Server gemeldet
-- (CraftClient.round). Wertung, Qualität und Ergebnis kommen vom Server; hier steht nur Anzeige.
-- Eingabe (ein Finger genügt): Touch und Maus: irgendwo auf das Feld tippen/klicken · Tastatur: Leertaste ·
-- Gamepad: A. Abbrechen: Knopf oder Gamepad B (offene Schläge zählen 0; ohne gewerteten Schlag verfällt alles
-- ohne Verbrauch). Ruhiger Modus: Fortschrittsbalken (feste Dauer), kein Minispiel.
-- Rückmeldung nie nur über Farbe: Treffer als Text mit Symbol (✦ Kern, ◆ Zone, ◇ knapp, ✕ daneben).
-- Wireframe: design/ui/crafting.md. Texte: data/localization/crafting.json.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CraftClient = require(script.Parent.Parent.CraftClient)
local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local CraftText = require(script.Parent.CraftText)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

export type Minigame = {
	run: (info: CraftClient.StartInfo, recipe: CraftRules.Recipe, onClosed: () -> ()) -> (),
	isRunning: () -> boolean,
}

local DISPLAY_ORDER = 30
local STRIKE_ACTION = "CraftStrike"
local CANCEL_ACTION = "CraftCancel"
local ACTION_PRIORITY = Enum.ContextActionPriority.High.Value
local PANEL_SIZE = UDim2.fromScale(0.94, 0.9)
local PANEL_MAX = Vector2.new(900, 640)
local TITLE_HEIGHT = 36
local STATUS_HEIGHT = 28
local BAR_TOP = 84
local BAR_HEIGHT = 72
local POINTER_WIDTH = 8
local POINTER_OVERHANG = 10
local FEEDBACK_HEIGHT = 32
local FOOTER_HEIGHT = 56
local BUTTON_WIDTH = 170
local DIM_TRANSPARENCY = 0.35
local MS_PER_SECOND = 1000
local CALM_RETRIES = 6
local CALM_RETRY_SECONDS = 0.15

local colors = UiTheme.colors
local sizes = UiTheme.size

local CraftMinigameView = {}

function CraftMinigameView.new(): Minigame
	local token = 0 -- zählt Läufe, damit späte Antworten eines alten Laufs verworfen werden
	local running = false
	local phase = "idle" -- "strike", "calm", "result"
	local info: CraftClient.StartInfo? = nil
	local currentRecipe: CraftRules.Recipe? = nil
	local onClosed: (() -> ())? = nil
	local round = 1
	local zoneCenter = 0.5
	local strikeStart = 0
	local calmStart = 0
	local awaiting = false -- Antwort des Servers steht aus
	local frozenPosition: number? = nil
	local totalPoints = 0
	local heartbeat: RBXScriptConnection? = nil

	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = "CraftMinigame",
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
		BackgroundTransparency = DIM_TRANSPARENCY,
		Active = true,
	}, gui)
	local panel: Frame = UiKit.new("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = PANEL_SIZE,
		BackgroundColor3 = colors.surface,
		BackgroundTransparency = UiTheme.surfaceTransparency,
	}, dim)
	UiKit.addCorner(panel)
	UiKit.addStroke(panel, colors.gold, sizes.stroke)
	UiKit.new("UISizeConstraint", { MaxSize = PANEL_MAX }, panel)
	UiKit.addPadding(panel, sizes.padding)

	local titleLabel = UiKit.label({
		Name = "Title",
		Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.title,
		TextColor3 = colors.gold,
		TextWrapped = false,
	}, panel)
	local statusLabel = UiKit.label({
		Name = "Status",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT),
		Size = UDim2.new(1, 0, 0, STATUS_HEIGHT),
		Font = UiTheme.fontBold,
		TextWrapped = false,
	}, panel)

	-- Balken mit Zielzone, Kern und Zeiger
	local bar: Frame = UiKit.new("Frame", {
		Name = "Bar",
		Position = UDim2.fromOffset(0, BAR_TOP),
		Size = UDim2.new(1, 0, 0, BAR_HEIGHT),
		BackgroundColor3 = colors.barBack,
		BorderSizePixel = 0,
		ClipsDescendants = false,
	}, panel)
	UiKit.addCorner(bar)
	UiKit.addStroke(bar, colors.textMuted, sizes.stroke)
	local zoneFrame: Frame = UiKit.new("Frame", {
		Name = "Zone",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.2, 1),
		BackgroundColor3 = colors.magic,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
	}, bar)
	UiKit.addStroke(zoneFrame, colors.magic, sizes.stroke)
	local coreFrame: Frame = UiKit.new("Frame", {
		Name = "Core",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.3, 1),
		BackgroundColor3 = colors.gold,
		BorderSizePixel = 0,
	}, zoneFrame)
	UiKit.addStroke(coreFrame, colors.onGold, sizes.stroke)
	local pointer: Frame = UiKit.new("Frame", {
		Name = "Pointer",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 0, 0.5, 0),
		Size = UDim2.new(0, POINTER_WIDTH, 1, 2 * POINTER_OVERHANG),
		BackgroundColor3 = colors.text,
		BorderSizePixel = 0,
		ZIndex = 3,
	}, bar)
	UiKit.addStroke(pointer, colors.surface, sizes.stroke)

	-- Ruhiger Modus: Fortschrittsbalken statt Minispiel
	local progressBack: Frame = UiKit.new("Frame", {
		Name = "Progress",
		Position = UDim2.fromOffset(0, BAR_TOP),
		Size = UDim2.new(1, 0, 0, BAR_HEIGHT),
		BackgroundColor3 = colors.barBack,
		BorderSizePixel = 0,
		Visible = false,
	}, panel)
	UiKit.addCorner(progressBack)
	UiKit.addStroke(progressBack, colors.textMuted, sizes.stroke)
	local progressFill: Frame = UiKit.new("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = colors.gold,
		BorderSizePixel = 0,
	}, progressBack)
	UiKit.addCorner(progressFill)

	local feedbackLabel = UiKit.label({
		Name = "Feedback",
		Position = UDim2.fromOffset(0, BAR_TOP + BAR_HEIGHT + POINTER_OVERHANG + sizes.gap / 2),
		Size = UDim2.new(1, 0, 0, FEEDBACK_HEIGHT),
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.button,
		TextXAlignment = Enum.TextXAlignment.Center,
		TextWrapped = false,
	}, panel)

	local fieldTop = BAR_TOP + BAR_HEIGHT + POINTER_OVERHANG + sizes.gap + FEEDBACK_HEIGHT
	-- Das Feld: irgendwo tippen oder klicken (Touch, Maus). Leertaste und A laufen über ContextActionService.
	local field: TextButton = UiKit.new("TextButton", {
		Name = "Field",
		Position = UDim2.fromOffset(0, fieldTop),
		Size = UDim2.new(1, 0, 1, -(fieldTop + FOOTER_HEIGHT + sizes.gap)),
		BackgroundColor3 = colors.surfaceRaised,
		BackgroundTransparency = 0.2,
		AutoButtonColor = true,
		Font = UiTheme.fontBold,
		TextSize = UiTheme.textSize.button,
		TextColor3 = colors.text,
		TextWrapped = true,
		Selectable = false,
		Text = "",
	}, panel)
	UiKit.addCorner(field)
	UiKit.addStroke(field, colors.gold, sizes.stroke)

	-- Ergebnis (nach dem letzten Schlag bzw. nach dem Ruhigen Modus)
	local resultFrame: Frame = UiKit.new("Frame", {
		Name = "Result",
		Position = UDim2.fromOffset(0, TITLE_HEIGHT + STATUS_HEIGHT + sizes.gap),
		Size = UDim2.new(1, 0, 1, -(TITLE_HEIGHT + STATUS_HEIGHT + FOOTER_HEIGHT + 2 * sizes.gap)),
		BackgroundTransparency = 1,
		Visible = false,
	}, panel)
	UiKit.new("UIListLayout", {
		Padding = UDim.new(0, sizes.gap),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, resultFrame)
	local resultLabels: { TextLabel } = {}
	for index = 1, 4 do
		table.insert(
			resultLabels,
			UiKit.label({
				Name = "Line" .. index,
				LayoutOrder = index,
				Size = UDim2.new(1, 0, 0, if index == 1 then TITLE_HEIGHT else STATUS_HEIGHT),
				Font = if index <= 2 then UiTheme.fontBold else UiTheme.font,
				TextSize = if index == 1 then UiTheme.textSize.title else UiTheme.textSize.body,
				TextWrapped = false,
			}, resultFrame)
		)
	end

	local noteLabel = UiKit.label({
		Name = "Note",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.fromScale(0, 1),
		Size = UDim2.new(1, -(BUTTON_WIDTH + sizes.gap), 0, FOOTER_HEIGHT),
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
	}, panel)
	local actionButton = UiKit.button("Action", panel)
	actionButton.AnchorPoint = Vector2.new(1, 1)
	actionButton.Position = UDim2.fromScale(1, 1)
	actionButton.Size = UDim2.fromOffset(BUTTON_WIDTH, sizes.touchTarget)
	actionButton.TextSize = UiTheme.textSize.body

	local function showMode(mode: string)
		phase = mode
		local strike = mode == "strike"
		local calm = mode == "calm"
		local result = mode == "result"
		bar.Visible = strike
		field.Visible = strike
		progressBack.Visible = calm
		feedbackLabel.Visible = strike
		statusLabel.Visible = not result
		resultFrame.Visible = result
	end

	local function updateStatus()
		local current = info
		if current == nil then
			return
		end
		if phase == "strike" then
			statusLabel.Text = UiText.get("craft.mg.strike", { n = round, total = current.strikes })
				.. "   "
				.. UiText.get("craft.mg.points", { points = totalPoints })
		elseif phase == "calm" then
			statusLabel.Text = UiText.get("craft.mg.calm.progress")
		end
	end

	local function placeZone()
		local current = info
		if current == nil then
			return
		end
		zoneFrame.Position = UDim2.fromScale(zoneCenter, 0.5)
		zoneFrame.Size = UDim2.fromScale(current.zoneWidth, 1)
		coreFrame.Size = UDim2.fromScale(current.coreWidth / current.zoneWidth, 1)
	end

	local function beginStrike()
		strikeStart = os.clock()
		awaiting = false
		frozenPosition = nil
		placeZone()
		updateStatus()
	end

	local stopRun: () -> ()

	local function close()
		local callback = onClosed
		stopRun()
		if callback then
			callback()
		end
	end

	stopRun = function()
		running = false
		phase = "idle"
		token += 1
		if heartbeat then
			heartbeat:Disconnect()
			heartbeat = nil
		end
		ContextActionService:UnbindAction(STRIKE_ACTION)
		ContextActionService:UnbindAction(CANCEL_ACTION)
		gui.Enabled = false
		info = nil
		onClosed = nil
	end

	local function showResult(result: CraftClient.Result, aborted: boolean)
		local rules = CraftClient.getRules()
		local recipe = currentRecipe
		phase = "result"
		showMode("result")
		titleLabel.Text = UiText.get("craft.result.title")
		local name = if recipe then CraftText.recipeName(recipe) else result.recipeId
		resultLabels[1].Text = name
		resultLabels[1].TextColor3 = colors.text
		resultLabels[2].Text =
			UiText.get("craft.result.quality", { quality = CraftText.quality(result.quality) })
		resultLabels[2].TextColor3 = UiTheme.rarity[result.quality] or colors.text
		local current = info
		resultLabels[3].Text = if current and current.calm
			then UiText.get("craft.result.calm")
			else UiText.get("craft.result.score", { score = result.score })
		local professionName = if rules and recipe
			then CraftText.profession(recipe.profession)
			else ""
		local line = UiText.get("craft.result.xp", { xp = result.xp })
		if result.levelsGained > 0 then
			line ..= "   " .. UiText.get(
				"craft.result.levelUp",
				{ profession = professionName, level = result.level }
			)
		end
		resultLabels[4].Text = line
		noteLabel.Text = if aborted then UiText.get("craft.result.abortedNote") else ""
		actionButton.Text = UiText.get("craft.result.continue")
	end

	local function showFailure(code: string)
		phase = "result"
		showMode("result")
		titleLabel.Text = UiText.get("craft.result.failed")
		resultLabels[1].Text = CraftText.answer(code)
		resultLabels[1].TextColor3 = colors.error
		for index = 2, 4 do
			resultLabels[index].Text = ""
		end
		noteLabel.Text = ""
		actionButton.Text = UiText.get("craft.result.continue")
	end

	-- Sendet den Schlag (pressMs nil = ausgelaufen) und verarbeitet die Antwort des Servers.
	local function submit(pressMs: number?)
		local current = info
		if current == nil or awaiting then
			return
		end
		awaiting = true
		local myToken = token
		local submittedRound = round
		task.spawn(function()
			local ok, code, detail = CraftClient.round(
				current.sessionId,
				submittedRound,
				pressMs,
				if pressMs then 1 else 0
			)
			if myToken ~= token then
				return
			end
			if not ok or detail == nil then
				showFailure(code)
				return
			end
			totalPoints += detail.points
			local feedbackKey = "craft.mg.hit." .. detail.hit
			feedbackLabel.Text = UiText.get(feedbackKey, { points = detail.points })
			if detail.done then
				if detail.result then
					showResult(detail.result, false)
				else
					showFailure("noSession")
				end
				return
			end
			round += 1
			zoneCenter = detail.nextZone or zoneCenter
			beginStrike()
		end)
	end

	local function press()
		local current = info
		if phase ~= "strike" or current == nil or awaiting then
			return
		end
		local elapsed = os.clock() - strikeStart
		frozenPosition = CraftRules.pointerPosition(current.pendulumSeconds, elapsed)
		local pressMs = math.floor(elapsed * MS_PER_SECOND)
		submit(pressMs)
	end

	local function cancel()
		local current = info
		if current == nil then
			return
		end
		if phase == "result" then
			close()
			return
		end
		if awaiting then
			return
		end
		awaiting = true
		local myToken = token
		task.spawn(function()
			local _, code, result = CraftClient.finish(current.sessionId, true)
			if myToken ~= token then
				return
			end
			if result then
				showResult(result, true)
			elseif code == "aborted" then
				close()
			else
				showFailure(code)
			end
		end)
	end

	local function finishCalm()
		local current = info
		if current == nil then
			return
		end
		awaiting = true
		local myToken = token
		task.spawn(function()
			for _ = 1, CALM_RETRIES do
				local ok, code, result = CraftClient.finish(current.sessionId, false)
				if myToken ~= token then
					return
				end
				if ok and result then
					showResult(result, false)
					return
				end
				if code ~= "tooEarly" then
					showFailure(code)
					return
				end
				task.wait(CALM_RETRY_SECONDS)
			end
			showFailure("tooEarly")
		end)
	end

	local function onFrame()
		local current = info
		if current == nil then
			return
		end
		if phase == "strike" then
			local elapsed = os.clock() - strikeStart
			local position = frozenPosition
				or CraftRules.pointerPosition(
					current.pendulumSeconds,
					math.min(elapsed, current.roundSeconds)
				)
			pointer.Position = UDim2.new(position, 0, 0.5, 0)
			if not awaiting and elapsed >= current.roundSeconds then
				submit(nil)
			end
		elseif phase == "calm" then
			local fraction = math.clamp((os.clock() - calmStart) / current.calmSeconds, 0, 1)
			progressFill.Size = UDim2.fromScale(fraction, 1)
			if fraction >= 1 and not awaiting then
				finishCalm()
			end
		end
	end

	field.Activated:Connect(press)
	actionButton.Activated:Connect(function()
		if phase == "result" then
			close()
		else
			cancel()
		end
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local minigame = {} :: Minigame

	function minigame.isRunning(): boolean
		return running
	end

	function minigame.run(
		startInfo: CraftClient.StartInfo,
		recipe: CraftRules.Recipe,
		closed: () -> ()
	)
		if running then
			return
		end
		running = true
		token += 1
		info = startInfo
		currentRecipe = recipe
		onClosed = closed
		round = 1
		zoneCenter = startInfo.firstZone
		totalPoints = 0
		awaiting = false
		frozenPosition = nil
		titleLabel.Text = CraftText.recipeName(recipe)
		feedbackLabel.Text = ""
		field.Text = UiText.get("craft.mg.hint")
		noteLabel.Text = UiText.get("craft.mg.cancelHint")
		actionButton.Text = UiText.get("craft.mg.cancel")
		progressFill.Size = UDim2.fromScale(0, 1)
		pointer.Position = UDim2.new(0, 0, 0.5, 0)
		if startInfo.calm then
			showMode("calm")
			calmStart = os.clock()
			noteLabel.Text = UiText.get("craft.mg.calm.note")
		else
			showMode("strike")
			beginStrike()
		end
		updateStatus()
		ContextActionService:BindActionAtPriority(
			STRIKE_ACTION,
			function(_name: string, state: Enum.UserInputState, _input: InputObject)
				if state == Enum.UserInputState.Begin then
					if phase == "result" then
						close()
					else
						press()
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			ACTION_PRIORITY,
			Enum.KeyCode.Space,
			Enum.KeyCode.ButtonA
		)
		ContextActionService:BindActionAtPriority(
			CANCEL_ACTION,
			function(_name: string, state: Enum.UserInputState, _input: InputObject)
				if state == Enum.UserInputState.Begin then
					if phase == "result" then
						close()
					else
						cancel()
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			ACTION_PRIORITY,
			Enum.KeyCode.ButtonB
		)
		heartbeat = RunService.RenderStepped:Connect(onFrame)
		gui.Enabled = true
	end

	return minigame
end

return CraftMinigameView

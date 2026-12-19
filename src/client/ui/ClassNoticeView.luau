--!strict
-- ClassNoticeView: kleine Hinweise der Klassen im Spielbild (T-0034): Rückmeldungen (Rang erreicht,
-- Kombination, Buch gelesen, Training zu Ende), ein Trainingsangebot zum Annehmen und die laufende
-- Trainingssitzung mit Zeit. Oben Mitte unter der Roblox-Leiste, links und rechts bleibt Platz für
-- Knöpfe. Nur Darstellung: Annehmen/Abbrechen laufen über ClassClient (der Server entscheidet).
-- Gamepad: die Knöpfe sind nicht wählbar (sie stören die Auswahl im Spiel); stattdessen steht der Hinweis
-- auf das Klassenfenster da, in dem das Angebot angenommen wird. Wireframe: design/ui/classes.md.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ClassClient = require(script.Parent.Parent.ClassClient)
local ClassFormat = require(script.Parent.ClassFormat)
local ClassText = require(script.Parent.ClassText)
local UiKit = require(script.Parent.UiKit)
local UiText = require(script.Parent.UiText)
local UiTheme = require(script.Parent.UiTheme)

export type View = {
	destroy: () -> (),
}

local GUI_NAME = "ClassNotice"
local DISPLAY_ORDER = 6 -- über der Skill-Leiste (5), unter Fenstern (20/21)
local CARD_MAX_WIDTH = 460
local CARD_FRACTION = 0.92
local TOP_MARGIN = 8
local TOAST_SECONDS = 4
local BAR_HEIGHT = 12
local BUTTON_HEIGHT = 48 -- Untergrenze der Vorgabe für Touch-Ziele

local colors = UiTheme.colors
local sizes = UiTheme.size

local ClassNoticeView = {}

local function percentText(share: number): string
	return tostring(ClassFormat.percent(share))
end

-- Text der Rückmeldung oder nil (ohne eigene Meldung).
local function feedbackText(
	eventName: string,
	classId: string,
	value: number,
	code: string
): string?
	local className = ClassText.className(classId)
	if eventName == "RankUp" then
		return UiText.get("ui.class.feedback.RankUp", { class = className, rank = value })
	elseif eventName == "AcquisitionComplete" then
		return UiText.get("ui.class.feedback.AcquisitionComplete", { class = className })
	elseif eventName == "Combined" then
		return UiText.get("ui.class.feedback.Combined", { class = className })
	elseif eventName == "BookRead" then
		return UiText.get(
			"ui.class.feedback.BookRead",
			{ class = className, percent = percentText(value) }
		)
	elseif eventName == "TrainingStarted" then
		return UiText.get("ui.class.feedback.TrainingStarted", { class = className })
	elseif eventName == "TrainingEnded" then
		local key = "ui.class.training." .. code
		local text = UiText.get(key)
		if text == key then
			key = "ui.class.training.done"
		end
		return UiText.get(key, { class = className, percent = percentText(value) })
	end
	return nil
end

function ClassNoticeView.new(openKeys: { keyboard: string, gamepad: string }): View
	local gui: ScreenGui = UiKit.new("ScreenGui", {
		Name = GUI_NAME,
		ResetOnSpawn = false,
		DisplayOrder = DISPLAY_ORDER,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	})
	local holder: Frame = UiKit.new("Frame", {
		Name = "ScaleHolder",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, gui)
	local uiScale: UIScale = UiKit.new("UIScale", { Scale = 1 }, holder)
	local column: Frame = UiKit.new("Frame", {
		Name = "Column",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, TOP_MARGIN),
		Size = UDim2.fromScale(CARD_FRACTION, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
	}, holder)
	UiKit.new("UISizeConstraint", { MaxSize = Vector2.new(CARD_MAX_WIDTH, math.huge) }, column)
	UiKit.new("UIListLayout", {
		Padding = UDim.new(0, sizes.gap / 2),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
	}, column)

	local function card(name: string, order: number): Frame
		local frame: Frame = UiKit.new("Frame", {
			Name = name,
			LayoutOrder = order,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundColor3 = colors.surface,
			BackgroundTransparency = UiTheme.surfaceTransparency,
			Visible = false,
		}, column)
		UiKit.addCorner(frame)
		UiKit.addStroke(frame, colors.gold, sizes.stroke)
		UiKit.addPadding(frame, sizes.gap)
		UiKit.new("UIListLayout", {
			Padding = UDim.new(0, sizes.gap / 2),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, frame)
		return frame
	end
	local function cardLabel(parent: Frame, order: number, props: { [string]: any }?): TextLabel
		local all: { [string]: any } = {
			LayoutOrder = order,
			Size = UDim2.fromScale(1, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			Text = "",
		}
		if props then
			for key, value in props do
				all[key] = value
			end
		end
		return UiKit.label(all, parent)
	end
	local function cardButton(parent: Frame, name: string, text: string): TextButton
		local button = UiKit.button(name, parent)
		button.Selectable = false
		button.Size = UDim2.new(0.48, 0, 0, BUTTON_HEIGHT)
		button.Text = text
		return button
	end
	local function bar(parent: Frame, order: number): Frame
		local back: Frame = UiKit.new("Frame", {
			Name = "Bar",
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, BAR_HEIGHT),
			BackgroundColor3 = colors.barBack,
		}, parent)
		UiKit.addCorner(back)
		local fill: Frame = UiKit.new("Frame", {
			Name = "Fill",
			Size = UDim2.fromScale(0, 1),
			BackgroundColor3 = colors.gold,
			BorderSizePixel = 0,
		}, back)
		UiKit.addCorner(fill)
		return fill
	end

	-- Rückmeldung (Toast)
	local toastCard = card("Toast", 1)
	local toastLabel = cardLabel(toastCard, 1, { Font = UiTheme.fontBold })

	-- Angebot
	local offerCard = card("Offer", 2)
	local offerText = cardLabel(offerCard, 1, { Font = UiTheme.fontBold })
	local offerTime = cardLabel(offerCard, 2, {
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
	})
	local offerHint = cardLabel(offerCard, 3, {
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
	})
	local offerButtons: Frame = UiKit.new("Frame", {
		Name = "Buttons",
		LayoutOrder = 4,
		Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT),
		BackgroundTransparency = 1,
	}, offerCard)
	local acceptButton = cardButton(offerButtons, "Accept", UiText.get("ui.class.offerAccept"))
	acceptButton.BackgroundColor3 = colors.gold
	acceptButton.TextColor3 = colors.onGold
	local laterButton = cardButton(offerButtons, "Later", UiText.get("ui.class.offerLater"))
	laterButton.AnchorPoint = Vector2.new(1, 0)
	laterButton.Position = UDim2.fromScale(1, 0)
	local offerMessage = cardLabel(offerCard, 5, {
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.error,
	})

	-- Sitzung
	local sessionCard = card("Session", 3)
	local sessionText = cardLabel(sessionCard, 1, { Font = UiTheme.fontBold })
	local sessionFill = bar(sessionCard, 2)
	local sessionTime = cardLabel(sessionCard, 3, {
		TextSize = UiTheme.textSize.small,
		TextColor3 = colors.textMuted,
	})
	local stopButton = cardButton(sessionCard, "Stop", UiText.get("ui.class.trainingStop"))
	stopButton.LayoutOrder = 4
	stopButton.Size = UDim2.new(1, 0, 0, BUTTON_HEIGHT)

	local toastUntil = 0
	local working = false

	local function showToast(text: string)
		toastLabel.Text = text
		toastCard.Visible = true
		toastUntil = os.clock() + TOAST_SECONDS
	end

	local function gamepadActive(): boolean
		return UserInputService.GamepadEnabled
			and UiKit.isGamepadInput(UserInputService:GetLastInputType())
	end

	acceptButton.Activated:Connect(function()
		if working then
			return
		end
		working = true
		offerMessage.Text = UiText.get("ui.class.working")
		local _, code = ClassClient.acceptOffer()
		working = false
		offerMessage.Text = if code == "ok" then "" else ClassText.answer(code)
	end)
	laterButton.Activated:Connect(function()
		ClassClient.dismissOffer()
	end)
	stopButton.Activated:Connect(function()
		if working then
			return
		end
		working = true
		local _, code = ClassClient.stopTraining()
		working = false
		if code ~= "ok" then
			showToast(ClassText.answer(code))
		end
	end)

	local function update()
		local training = ClassClient.getTraining()
		local now = os.clock()
		local scale = UiTheme.scaleFor(gui.AbsoluteSize.Y)
		if uiScale.Scale ~= scale then
			uiScale.Scale = scale
			holder.Size = UDim2.fromScale(1 / scale, 1 / scale)
		end

		if toastCard.Visible and now >= toastUntil then
			toastCard.Visible = false
		end

		local offer = training.incoming
		offerCard.Visible = offer ~= nil
		if offer then
			UiKit.set(
				offerText,
				"Text",
				UiText.get("ui.class.offerText", {
					teacher = ClassText.playerName(offer.teacherUserId),
					class = ClassText.className(offer.classId),
				})
			)
			UiKit.set(
				offerTime,
				"Text",
				UiText.get(
					"ui.class.offerTime",
					{ time = ClassFormat.duration(offer.expiresAt - now) }
				)
			)
			local pad = gamepadActive()
			offerButtons.Visible = not pad
			offerHint.Visible = pad
			UiKit.set(
				offerHint,
				"Text",
				UiText.get("ui.class.offerGamepad", { key = openKeys.gamepad })
			)
		else
			UiKit.set(offerMessage, "Text", "")
		end

		local current = training.session
		sessionCard.Visible = current ~= nil
		if current then
			local left = ClassFormat.remaining(current.startedAt, now, current.total)
			UiKit.set(
				sessionText,
				"Text",
				UiText.get("ui.class.sessionText", {
					partner = ClassText.playerName(current.partnerUserId),
					class = ClassText.className(current.classId),
				})
			)
			sessionFill.Size =
				UDim2.fromScale(ClassFormat.holdFraction(current.total - left, current.total), 1)
			UiKit.set(
				sessionTime,
				"Text",
				UiText.get("ui.class.sessionTime", {
					time = ClassFormat.duration(left),
					total = ClassFormat.duration(current.total),
				})
			)
		end
	end

	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	local connection = RunService.Heartbeat:Connect(update)
	local unsubscribe = ClassClient.onFeedback(
		function(eventName: string, classId: string, value: number, code: string)
			local text = feedbackText(eventName, classId, value, code)
			if text then
				showToast(text)
			end
		end
	)

	local view = {} :: View
	function view.destroy()
		connection:Disconnect()
		unsubscribe()
		gui:Destroy()
	end
	return view
end

return ClassNoticeView

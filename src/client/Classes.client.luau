--!strict
-- Classes: Steuerung der Klassen-Oberfläche (T-0034). Baut das Klassenfenster (ui/ClassWindowView) und die
-- Hinweise im Spielbild (ui/ClassNoticeView) und öffnet das Fenster mit Taste C, Gamepad Steuerkreuz unten
-- oder dem Knopf neben dem Skillbaum-Knopf (SkillBar.client). Nur Darstellung und Navigation; Wahl,
-- Kombination, Buch und Training entscheidet der Server über ClassClient. Wireframe: design/ui/classes.md.

local ContextActionService = game:GetService("ContextActionService")

local KeyBindings = require(game:GetService("ReplicatedStorage").Shared.KeyBindings)
local InputPriority = require(script.Parent.ui.InputPriority)
local WindowManager = require(script.Parent.ui.WindowManager)
local ClassWindowView = require(script.Parent.ui.ClassWindowView)
local ClassNoticeView = require(script.Parent.ui.ClassNoticeView)
local ClassUi = require(script.Parent.ui.ClassUi)
local SkillFormat = require(script.Parent.ui.SkillFormat)

local TOGGLE_ACTION = "ClassWindowToggle"
local KEYBOARD_KEY = KeyBindings.windows.classes.keyboard
local GAMEPAD_KEY = KeyBindings.windows.classes.gamepad

local window = ClassWindowView.new()
ClassUi.register(window.toggle, window.hide)

ClassNoticeView.new({
	keyboard = SkillFormat.keyLabel(KEYBOARD_KEY.Name),
	gamepad = SkillFormat.keyLabel(GAMEPAD_KEY.Name),
})

ContextActionService:BindActionAtPriority(
	TOGGLE_ACTION,
	function(_actionName: string, state: Enum.UserInputState, input: InputObject)
		if WindowManager.isNavigating(input.KeyCode) then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			ClassUi.toggle()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	InputPriority.value,
	KEYBOARD_KEY,
	GAMEPAD_KEY
)

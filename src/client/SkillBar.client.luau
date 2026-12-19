--!strict
-- SkillBar: Steuerung der Skill-Oberfläche (T-0019, UI-Teil). Baut die Skill-Leiste (ui/SkillBarView) und
-- das Skillbaum-Fenster (ui/SkillTreeView) und öffnet den Skillbaum mit Taste K, Gamepad Steuerkreuz oben
-- oder dem Knopf der Leiste. Nur Darstellung und Navigation; Lernen, Slots und Einsatz entscheidet der
-- Server über SkillClient. Wireframe und Ablauf: design/ui/skills.md.

local ContextActionService = game:GetService("ContextActionService")

local SkillBarView = require(script.Parent.ui.SkillBarView)
local SkillFormat = require(script.Parent.ui.SkillFormat)
local SkillTreeView = require(script.Parent.ui.SkillTreeView)

local TOGGLE_ACTION = "SkillTreeToggle"
local KEYBOARD_KEY = Enum.KeyCode.K
local GAMEPAD_KEY = Enum.KeyCode.DPadUp

local tree = SkillTreeView.new()

SkillBarView.new(function()
	tree.toggle()
end, {
	keyboard = SkillFormat.keyLabel(KEYBOARD_KEY.Name),
	gamepad = SkillFormat.keyLabel(GAMEPAD_KEY.Name),
})

ContextActionService:BindAction(
	TOGGLE_ACTION,
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if state == Enum.UserInputState.Begin then
			tree.toggle()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	KEYBOARD_KEY,
	GAMEPAD_KEY
)

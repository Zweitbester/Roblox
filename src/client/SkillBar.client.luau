--!strict
-- SkillBar: Steuerung der Skill-Oberfläche (T-0019, UI-Teil). Baut die Skill-Leiste (ui/SkillBarView) und
-- das Skillbaum-Fenster (ui/SkillTreeView) und öffnet den Skillbaum mit Taste K, Gamepad Steuerkreuz oben
-- oder dem Knopf der Leiste. Nur Darstellung und Navigation; Lernen, Slots und Einsatz entscheidet der
-- Server über SkillClient. Wireframe und Ablauf: design/ui/skills.md.

local ContextActionService = game:GetService("ContextActionService")

local ClassUi = require(script.Parent.ui.ClassUi)
local InputPriority = require(script.Parent.ui.InputPriority)
local SkillBarView = require(script.Parent.ui.SkillBarView)
local SkillFormat = require(script.Parent.ui.SkillFormat)
local SkillTreeView = require(script.Parent.ui.SkillTreeView)

local TOGGLE_ACTION = "SkillTreeToggle"
local KEYBOARD_KEY = Enum.KeyCode.K
local GAMEPAD_KEY = Enum.KeyCode.DPadUp

local CLASS_KEYBOARD_KEY = Enum.KeyCode.C -- Taste des Klassenfensters (Classes.client)
local CLASS_GAMEPAD_KEY = Enum.KeyCode.DPadDown

local tree = SkillTreeView.new()
ClassUi.registerOther(tree.hide)

-- Skillbaum und Klassenfenster schließen einander (T-0034).
local function toggleTree()
	ClassUi.hide()
	tree.toggle()
end

SkillBarView.new(toggleTree, {
	keyboard = SkillFormat.keyLabel(KEYBOARD_KEY.Name),
	gamepad = SkillFormat.keyLabel(GAMEPAD_KEY.Name),
}, {
	onOpen = ClassUi.toggle,
	keys = {
		keyboard = SkillFormat.keyLabel(CLASS_KEYBOARD_KEY.Name),
		gamepad = SkillFormat.keyLabel(CLASS_GAMEPAD_KEY.Name),
	},
})

ContextActionService:BindActionAtPriority(
	TOGGLE_ACTION,
	function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
		if state == Enum.UserInputState.Begin then
			toggleTree()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	InputPriority.value,
	KEYBOARD_KEY,
	GAMEPAD_KEY
)

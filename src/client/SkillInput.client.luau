--!strict
-- SkillInput: Tasten für die Skill-Slots (T-0019, skills.md „Steuerung“). Die Belegung steht als Daten in
-- data/balance/skillCast.json (input): Tastatur 1 bis 6; Gamepad X, Y, RB für Slot 1 bis 3, mit gehaltenem
-- LB für Slot 4 bis 6. Der Touch-Teil ist die sichtbare Skill-Leiste der UI: ihre Knöpfe rufen
-- SkillClient.activate(slot, aimPosition?) auf (kein eigener Knopf hier, damit nichts doppelt erscheint).
-- Hier wird nur eine Absicht ausgelöst; der Server entscheidet (SkillService).
-- Alle Tasten sollen später in den Einstellungen änderbar sein (noch nicht gebaut).

local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")

local InputPriority = require(script.Parent.ui.InputPriority)
local SkillClient = require(script.Parent.SkillClient)

local LOG_PREFIX = "[SkillInput]"
local KEY_ACTION_PREFIX = "SkillSlotKey"
local PAD_ACTION_PREFIX = "SkillSlotPad"

local config = SkillClient.getConfig()

local function keyCode(name: string): Enum.KeyCode?
	local ok, value = pcall(function(): any
		return (Enum.KeyCode :: any)[name]
	end)
	if ok and typeof(value) == "EnumItem" then
		return value :: Enum.KeyCode
	end
	warn(string.format("%s Unbekannte Taste in skillCast.json: %s", LOG_PREFIX, name))
	return nil
end

-- Ist der Modifikator (LB) an irgendeinem Gamepad gedrückt?
local function modifierHeld(modifier: Enum.KeyCode): boolean
	for _, pad in UserInputService:GetConnectedGamepads() do
		if UserInputService:IsGamepadButtonDown(pad, modifier) then
			return true
		end
	end
	return false
end

for slot, name in config.cast.input.keyboard do
	local key = keyCode(name)
	if key then
		ContextActionService:BindActionAtPriority(
			KEY_ACTION_PREFIX .. slot,
			function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
				if state == Enum.UserInputState.Begin then
					SkillClient.activate(slot)
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			InputPriority.value,
			key
		)
	end
end

local padKeys = config.cast.input.gamepad.base
local modifierKey = keyCode(config.cast.input.gamepad.modifier)
for index, name in padKeys do
	local key = keyCode(name)
	if key and modifierKey then
		local modifier: Enum.KeyCode = modifierKey
		ContextActionService:BindActionAtPriority(
			PAD_ACTION_PREFIX .. index,
			function(_actionName: string, state: Enum.UserInputState, _input: InputObject)
				if state == Enum.UserInputState.Begin then
					local slot = index + (if modifierHeld(modifier) then #padKeys else 0)
					if slot <= config.maxSlots then
						SkillClient.activate(slot)
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			InputPriority.value,
			key
		)
	end
end

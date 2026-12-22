--!strict
-- KeyBindings: die festen Tasten der Oberfläche (Fenster und Tränke) an einer Stelle, damit
-- tests/KeyBindings.spec.luau Doppelbelegungen erkennt. Skill-Slots stehen in data/balance/skillCast.json,
-- der Veredeln-Prompt in data/balance/gathering.json. Neue Tasten hier eintragen.

export type Binding = { keyboard: Enum.KeyCode, gamepad: Enum.KeyCode }

local KeyBindings = {}

KeyBindings.windows = {
	inventory = { keyboard = Enum.KeyCode.I, gamepad = Enum.KeyCode.DPadLeft },
	skills = { keyboard = Enum.KeyCode.K, gamepad = Enum.KeyCode.DPadUp },
	classes = { keyboard = Enum.KeyCode.C, gamepad = Enum.KeyCode.DPadDown },
	stats = { keyboard = Enum.KeyCode.P, gamepad = Enum.KeyCode.DPadRight },
} :: { [string]: Binding }

-- Gamepad: LT = Heiltrank, gehaltenes LB + LT = Manatrank.
KeyBindings.potions = {
	heal = Enum.KeyCode.Q,
	mana = Enum.KeyCode.F,
	gamepad = Enum.KeyCode.ButtonL2,
	gamepadModifier = Enum.KeyCode.ButtonL1,
}

return KeyBindings

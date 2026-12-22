--!strict
-- Tests für ReplicatedStorage.Shared.KeyBindings: keine Doppelbelegung zwischen Tränken, Skills, Fenstern,
-- ProximityPrompts, Kampf und den Roblox-Standardtasten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local KeyBindings = require(ReplicatedStorage.Shared.KeyBindings)

local tests: { [string]: () -> () } = {}

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

-- Tastenname -> Besitzer. Belegt durch alles außer Fenstern und Tränken.
local function taken(): { [string]: string }
	local result: { [string]: string } = {}
	-- Roblox-Standard (Bewegung, Kamera, Chat, Menü, Liste)
	for _, name in
		{
			"W",
			"A",
			"S",
			"D",
			"Up",
			"Down",
			"Left",
			"Right",
			"Space",
			"LeftShift",
			"RightShift",
			"O",
			"Tab",
			"Escape",
			"Slash",
			"Backquote",
			"ButtonA",
			"ButtonR3",
			"ButtonStart",
			"ButtonSelect",
		}
	do
		result[name] = "Roblox"
	end
	result.Backspace = "Zurück"
	result.ButtonB = "Zurück"
	result.ButtonR2 = "Angriff"
	-- ProximityPrompts: Standardtasten (Händler, Werkbank, Sammeln) und Veredeln
	result.E = "Prompt"
	result.ButtonX = "Prompt"
	local processing = balance("gathering").processing
	result[processing.keyboardKey] = "Veredeln"
	result[processing.gamepadKey] = "Veredeln"
	local input = balance("skillCast").input
	for _, name in input.keyboard do
		result[name] = "Skill"
	end
	-- X und Y teilen sich Skills und Prompts schon länger (eigenes Ticket); hier zählt nur "belegt".
	for _, name in input.gamepad.base do
		result[name] = "Skill"
	end
	return result
end

local function claim(used: { [string]: string }, key: Enum.KeyCode, owner: string)
	Expect.isNil(used[key.Name], owner .. " auf " .. key.Name)
	used[key.Name] = owner
end

tests["Fenster und Tränke belegen keine Taste doppelt"] = function()
	local used = taken()
	for id, binding in KeyBindings.windows do
		claim(used, binding.keyboard, "Fenster " .. id)
		claim(used, binding.gamepad, "Fenster " .. id)
	end
	claim(used, KeyBindings.potions.heal, "Heiltrank")
	claim(used, KeyBindings.potions.mana, "Manatrank")
	claim(used, KeyBindings.potions.gamepad, "Trank (Gamepad)")
end

tests["Trank-Modifikator ist der Skill-Modifikator"] = function()
	Expect.equal(
		KeyBindings.potions.gamepadModifier.Name,
		balance("skillCast").input.gamepad.modifier,
		"LB"
	)
end

return tests

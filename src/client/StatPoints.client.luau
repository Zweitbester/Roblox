--!strict
-- StatPoints: Steuerung des Statpunkte-Fensters (T-0056). Hört auf CharacterChanged (und fragt den ersten
-- Stand mit GetCharacter ab, falls er verpasst wurde), öffnet das Fenster mit Taste P, Gamepad Steuerkreuz
-- rechts oder dem Knopf "Werte" und sendet die bestätigte Verteilung mit AllocateStats. Der Server prüft
-- und entscheidet alles. Wireframe: design/ui/stats.md.

local ContextActionService = game:GetService("ContextActionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local KeyBindings = require(game:GetService("ReplicatedStorage").Shared.KeyBindings)
local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local StatPlan = require(ReplicatedStorage.Shared.StatPlan)
local ClassClient = require(script.Parent.ClassClient)
local InventoryClient = require(script.Parent.InventoryClient)
local InputPriority = require(script.Parent.ui.InputPriority)
local SideBar = require(script.Parent.ui.SideBar)
local SkillFormat = require(script.Parent.ui.SkillFormat)
local StatHintView = require(script.Parent.ui.StatHintView)
local StatWindowView = require(script.Parent.ui.StatWindowView)
local UiKit = require(script.Parent.ui.UiKit)
local UiText = require(script.Parent.ui.UiText)
local WindowManager = require(script.Parent.ui.WindowManager)

local LOG_PREFIX = "[StatPoints]"
local TOGGLE_ACTION = "StatWindowToggle"
local KEYBOARD_KEY = KeyBindings.windows.stats.keyboard
local GAMEPAD_KEY = KeyBindings.windows.stats.gamepad
local LOOKUP_ATTEMPTS = 4
local LOOKUP_PAUSE_SECONDS = 3

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local loaded, loadError = CharacterRules.load({
	stats = balance("stats"),
	progression = balance("progression"),
	races = balance("races"),
	raceAccessories = balance("raceAccessories"),
	classes = balance("classes"),
	skillCast = balance("skillCast"),
})
if loaded == nil then
	warn(string.format("%s Balancing-Daten ungültig: %s", LOG_PREFIX, tostring(loadError)))
	return
end
local rules: CharacterRules.Rules = loaded

local combat, combatError =
	CombatRules.load(balance("combat"), CombatRules.primaryAttributes(rules.classes))
if combat == nil then
	warn(string.format("%s ohne Schadensvorschau: %s", LOG_PREFIX, tostring(combatError)))
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getCharacter = remotes:WaitForChild("GetCharacter") :: RemoteFunction
local allocateStats = remotes:WaitForChild("AllocateStats") :: RemoteFunction
local characterChanged = remotes:WaitForChild("CharacterChanged") :: RemoteEvent

local character: StatPlan.CharacterInfo? = nil

local function submit(args: { number }): (boolean, string)
	local invoked, ok, code = pcall(function(): (any, any)
		return allocateStats:InvokeServer(table.unpack(args))
	end)
	if not invoked or type(ok) ~= "boolean" or type(code) ~= "string" then
		return false, "noResponse"
	end
	return ok, code
end

local function itemData(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local gearConfig, gearError = EquipmentStats.load(
	itemData("items", "equipment"),
	balance("crafting"),
	itemData("items", "uniques")
)
if gearConfig == nil then
	warn(string.format("%s Vorschau ohne Ausrüstung: %s", LOG_PREFIX, tostring(gearError)))
end

-- Werte der angelegten Ausrüstung aus dem Inventar-Stand des Servers (nur für die Vorschau).
local function gearFor(classId: string): EquipmentStats.Gear?
	local inventory = InventoryClient.getView()
	if gearConfig == nil or inventory == nil then
		return nil
	end
	return EquipmentStats.compute(gearConfig, rules.derived, inventory.equipment, classId)
end

local window = StatWindowView.new(rules, combat, submit, gearFor)

local function toggle()
	if character then -- ohne Charakter gibt es nichts zu verteilen
		window.toggle()
	end
end

local button = SideBar.add("Stats", SideBar.order.stats, toggle)
button.Visible = false
local hint = StatHintView.new(button)

local function updateButtonText()
	local last = UserInputService:GetLastInputType()
	local key: string? = nil
	if UiKit.isGamepadInput(last) then
		key = SkillFormat.keyLabel(GAMEPAD_KEY.Name)
	elseif last ~= Enum.UserInputType.Touch and UserInputService.KeyboardEnabled then
		key = SkillFormat.keyLabel(KEYBOARD_KEY.Name)
	end
	button.Text = if key
		then UiText.get("ui.stats.buttonKey", { key = key })
		else UiText.get("ui.stats.button")
end
updateButtonText()
UserInputService.LastInputTypeChanged:Connect(updateButtonText)

local function refresh()
	window.setData(character, ClassClient.getView())
end

local function apply(newView: any)
	if type(newView) ~= "table" then
		return
	end
	local info = newView :: StatPlan.CharacterInfo
	local gained = StatPlan.levelUpPoints(character, info)
	character = info
	button.Visible = true
	hint.setPoints(info.freePoints)
	if gained > 0 then
		hint.levelUp(info.level, gained)
	end
	refresh()
end

characterChanged.OnClientEvent:Connect(apply)
ClassClient.onChanged(refresh)
InventoryClient.onChanged(refresh)

ContextActionService:BindActionAtPriority(
	TOGGLE_ACTION,
	function(_actionName: string, state: Enum.UserInputState, input: InputObject)
		if WindowManager.isNavigating(input.KeyCode) then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			toggle()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	InputPriority.value,
	KEYBOARD_KEY,
	GAMEPAD_KEY
)

task.spawn(function()
	for _ = 1, LOOKUP_ATTEMPTS do
		task.wait(LOOKUP_PAUSE_SECONDS)
		if character ~= nil then
			return
		end
		local invoked, answer = pcall(function(): any
			return getCharacter:InvokeServer()
		end)
		if invoked and answer ~= nil and character == nil then
			apply(answer)
			return
		end
	end
end)

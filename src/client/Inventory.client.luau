--!strict
-- Inventory: Steuerung von Inventar und Händler (T-0030, UI-Teil). Baut das Inventar-Fenster
-- (ui/InventoryWindowView) und den Händler-Dialog (ui/VendorWindowView). Inventar: Taste I, Gamepad
-- Steuerkreuz links oder der Knopf am linken Rand (Touch). Händler: ProximityPrompt an der Händlerfigur
-- (E, Antippen, Gamepad X). Nur Darstellung und Navigation; alles Weitere entscheidet der Server.
-- Wireframe: design/ui/inventory.md. Texte: data/localization/inventory.json und world.json.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

require(script.Parent.InventoryClient) -- lädt den Stand und meldet die Klassenbücher
local KeyBindings = require(game:GetService("ReplicatedStorage").Shared.KeyBindings)
local InputPriority = require(script.Parent.ui.InputPriority)
local WindowManager = require(script.Parent.ui.WindowManager)
local InventoryWindowView = require(script.Parent.ui.InventoryWindowView)
local SideBar = require(script.Parent.ui.SideBar)
local UiText = require(script.Parent.ui.UiText)
local VendorWindowView = require(script.Parent.ui.VendorWindowView)

local TOGGLE_ACTION = "InventoryToggle"
local KEYBOARD_KEY = KeyBindings.windows.inventory.keyboard
local GAMEPAD_KEY = KeyBindings.windows.inventory.gamepad
local VENDOR_FOLDER_NAME = "Vendors"
local PROMPT_NAME = "VendorPrompt"
local VENDOR_ID_ATTRIBUTE = "VendorId"
local NAME_KEY_ATTRIBUTE = "NameKey"

local inventory = InventoryWindowView.new()
local vendor = VendorWindowView.new()

-- Ebenenwechsel (T-0053): Der Händler bleibt zurück.
Players.LocalPlayer:GetAttributeChangedSignal("Layer"):Connect(function()
	vendor.hide()
end)

local function toggleInventory()
	if vendor.isShown() then
		vendor.hide()
	end
	inventory.toggle()
end

-- Knopf in der Leiste am linken Rand: Touch-Ziel, auch mit Maus und Gamepad-Auswahl erreichbar.
local button = SideBar.add("Inventory", SideBar.order.inventory, toggleInventory)
button.Text = UiText.get("inv.open") .. " [" .. KEYBOARD_KEY.Name .. "]"

ContextActionService:BindActionAtPriority(
	TOGGLE_ACTION,
	function(_actionName: string, state: Enum.UserInputState, input: InputObject)
		if WindowManager.isNavigating(input.KeyCode) then
			return Enum.ContextActionResult.Pass
		end
		if state == Enum.UserInputState.Begin then
			toggleInventory()
		end
		return Enum.ContextActionResult.Sink
	end,
	false,
	InputPriority.value, -- höher als die Standardkamera (I zoomt sonst)
	KEYBOARD_KEY,
	GAMEPAD_KEY
)

-- Ein Prompt kann mit Streaming erneut im Ordner erscheinen: nur einmal verbinden.
local bound: { [ProximityPrompt]: boolean } = setmetatable({}, { __mode = "k" }) :: any

-- Händlerfiguren: Prompt beschriften und den Dialog öffnen.
local function bindPrompt(prompt: ProximityPrompt)
	if bound[prompt] then
		return
	end
	local model = prompt:FindFirstAncestorOfClass("Model")
	if model == nil then
		return
	end
	local vendorId = model:GetAttribute(VENDOR_ID_ATTRIBUTE)
	if type(vendorId) ~= "string" then
		return
	end
	bound[prompt] = true
	prompt.ActionText = UiText.get("vendor.prompt")
	local nameKey = model:GetAttribute(NAME_KEY_ATTRIBUTE)
	if type(nameKey) == "string" then
		prompt.ObjectText = UiText.get(nameKey)
	end
	prompt.Triggered:Connect(function()
		inventory.hide()
		vendor.open(vendorId)
	end)
end

task.spawn(function()
	local folder = Workspace:WaitForChild(VENDOR_FOLDER_NAME)
	local function consider(instance: Instance)
		if instance:IsA("ProximityPrompt") and instance.Name == PROMPT_NAME then
			bindPrompt(instance)
		end
	end
	folder.DescendantAdded:Connect(consider)
	for _, descendant in folder:GetDescendants() do
		consider(descendant)
	end
end)

--!strict
-- Crafting: Steuerung der Werkbänke (T-0029, UI-Teil). Beschriftet die ProximityPrompts der Platzhalter-Stationen
-- (Workspace.CraftStations, vom Server gebaut) und öffnet das Werkbank-Fenster (ui/CraftWindowView). Prompt:
-- E, Antippen, Gamepad X. Das Minispiel bedient ui/CraftMinigameView. Nur Darstellung und Navigation; alles
-- Weitere entscheidet der Server. Wireframe: design/ui/crafting.md. Texte: data/localization/crafting.json.

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CraftWindowView = require(script.Parent.ui.CraftWindowView)
local InventoryClient = require(script.Parent.InventoryClient)
local UiText = require(script.Parent.ui.UiText)

local STATION_FOLDER_NAME = "CraftStations"
local PROMPT_NAME = "CraftPrompt"
local STATION_ID_ATTRIBUTE = "StationId"
local NAME_KEY_ATTRIBUTE = "NameKey"

local craftWindow = CraftWindowView.new()

-- Ebenenwechsel (T-0053): Die Werkbank bleibt zurück.
Players.LocalPlayer:GetAttributeChangedSignal("Layer"):Connect(function()
	craftWindow.hide()
end)

-- Ein Prompt kann mit Streaming erneut im Ordner erscheinen: nur einmal verbinden.
local bound: { [ProximityPrompt]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function bindPrompt(prompt: ProximityPrompt)
	if bound[prompt] then
		return
	end
	local model = prompt:FindFirstAncestorOfClass("Model")
	if model == nil then
		return
	end
	local stationId = model:GetAttribute(STATION_ID_ATTRIBUTE)
	if type(stationId) ~= "string" then
		return
	end
	bound[prompt] = true
	prompt.ActionText = UiText.get("craft.prompt")
	local nameKey = model:GetAttribute(NAME_KEY_ATTRIBUTE)
	if type(nameKey) == "string" then
		prompt.ObjectText = UiText.get(nameKey)
	end
	prompt.Triggered:Connect(function()
		if InventoryClient.getView() == nil then
			return -- Inventar noch nicht geladen
		end
		craftWindow.open(stationId)
	end)
end

task.spawn(function()
	local folder = Workspace:WaitForChild(STATION_FOLDER_NAME)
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

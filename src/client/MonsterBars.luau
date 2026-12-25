--!strict
-- MonsterBars: Beschriftung und Sichtbarkeit der Lebensleisten über den Gegnern (T-0062). Name und Stufe in
-- der Sprache des Spielers; Leisten nur in der Nähe, für selbst getroffene Gegner weiter, Boss in der Arena.
-- Nur Anzeige. Regeln: Shared.MonsterBarRules; Werte: data/balance/combat.json -> healthBar.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MonsterBarRules = require(ReplicatedStorage.Shared.MonsterBarRules)
local UiText = require(script.Parent.ui.UiText)

local MONSTER_FOLDER_NAME = "Monsters"
local BAR_NAME = "HealthBar"
local LABEL_NAME = "NameLabel"
local ID_ATTRIBUTE = "CombatId"
local SCAN_SECONDS = 0.2

local MonsterBars = {}

local engagedUntil: { [number]: number } = {} -- Gegner-Id -> os.clock()

local function update(model: Instance, config: MonsterBarRules.Config, origin: Vector3, now: number)
	local root = model:FindFirstChild("HumanoidRootPart")
	local gui = model:FindFirstChild(BAR_NAME)
	if not (root and root:IsA("BasePart") and gui and gui:IsA("BillboardGui")) then
		return
	end
	local label = gui:FindFirstChild(LABEL_NAME)
	local nameKey = model:GetAttribute("NameKey")
	if label and label:IsA("TextLabel") and label.Text == "" and type(nameKey) == "string" then
		label.Text = string.format(
			"%s · %s",
			UiText.get(nameKey),
			UiText.get("enemy.level", { level = model:GetAttribute("Level") })
		)
	end
	local id = model:GetAttribute(ID_ATTRIBUTE)
	gui.Enabled = MonsterBarRules.visible(
		config,
		(root.Position - origin).Magnitude,
		model:GetAttribute("Boss") == true,
		model:GetAttribute("Hidden") == true,
		if type(id) == "number" then engagedUntil[id] else nil,
		now
	)
end

-- Einmal aus MonsterVisuals.client aufrufen (läuft dauerhaft).
function MonsterBars.start(): ()
	local module = ReplicatedStorage:WaitForChild("Data")
		:WaitForChild("balance")
		:WaitForChild("combat") :: ModuleScript
	local config, message = MonsterBarRules.load((require(module) :: any).healthBar)
	if config == nil then
		warn(string.format("[MonsterBars] %s", tostring(message)))
		return
	end
	local remote =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFeedback") :: RemoteEvent
	remote.OnClientEvent:Connect(function(eventName: any, targetId: any)
		if eventName == "HitLanded" and type(targetId) == "number" then
			engagedUntil[targetId] = os.clock() + config.engagedSeconds
		end
	end)
	local folder = Workspace:WaitForChild(MONSTER_FOLDER_NAME)
	while true do
		local character = Players.LocalPlayer.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			local now = os.clock()
			for id, untilAt in engagedUntil do
				if now >= untilAt then
					engagedUntil[id] = nil
				end
			end
			for _, model in folder:GetChildren() do
				update(model, config, root.Position, now)
			end
		end
		task.wait(SCAN_SECONDS)
	end
end

return MonsterBars

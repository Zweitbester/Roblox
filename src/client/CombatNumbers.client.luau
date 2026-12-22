--!strict
-- CombatNumbers: Schadenszahlen aus den Server-Rückmeldungen (CombatFeedback), T-0018.
-- Nach stats.md: Streiftreffer = graue Zahl, Krit = große gelbe Zahl (zusätzlich Ausrufezeichen, damit
-- nicht nur die Farbe unterscheidet), eigener erlittener Schaden = rote Zahl über der eigenen Figur.
-- Nur Anzeige; Effekte und Sound hängen Art und Audio später an dieselbe Remote.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MONSTER_FOLDER_NAME = "Monsters"
local ID_ATTRIBUTE = "CombatId"
local LIFETIME = 0.9
local RISE_STUDS = 3
local HEAD_OFFSET = 3.5
local HEAD_ATTRIBUTE = "HeadOffset" -- Kopfhöhe des Gegner-Modells über der Mitte des Wurzelteils (MonsterView)
local SIZE_NORMAL = 22
local SIZE_GRAZE = 16
local SIZE_CRIT = 32
local COLOR_NORMAL = Color3.fromRGB(255, 255, 255)
local COLOR_GRAZE = Color3.fromRGB(160, 160, 160)
local COLOR_CRIT = Color3.fromRGB(255, 220, 40)
local COLOR_HURT = Color3.fromRGB(230, 70, 70)
local CRIT_SUFFIX = "!"

local feedbackRemote =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("CombatFeedback") :: RemoteEvent
local player = Players.LocalPlayer

local function findMonsterRoot(targetId: number): BasePart?
	local folder = Workspace:FindFirstChild(MONSTER_FOLDER_NAME)
	if folder == nil then
		return nil
	end
	for _, model in folder:GetChildren() do
		if model:GetAttribute(ID_ATTRIBUTE) == targetId and model:IsA("Model") then
			return model.PrimaryPart
		end
	end
	return nil
end

-- Höhe der Zahl über der Mitte des Wurzelteils. Beim Boss auf Brusthöhe: der Kopf ist im Nahkampf nicht im Bild.
local function headHeight(root: BasePart): number
	local model = root.Parent
	local head = if model then model:GetAttribute(HEAD_ATTRIBUTE) else nil
	if model == nil or type(head) ~= "number" or model:GetAttribute("Boss") == true then
		return root.Size.Y / 2
	end
	return head
end

local function showNumber(adornee: BasePart, amount: number, outcome: string, hurt: boolean)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(100, 40)
	gui.StudsOffsetWorldSpace = Vector3.new(0, headHeight(adornee) + HEAD_OFFSET, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = adornee

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextStrokeTransparency = 0.4
	label.Text = tostring(math.floor(amount + 0.5))
	label.TextColor3 = COLOR_NORMAL
	label.TextSize = SIZE_NORMAL
	if hurt then
		label.TextColor3 = COLOR_HURT
	elseif outcome == "graze" then
		label.TextColor3 = COLOR_GRAZE
		label.TextSize = SIZE_GRAZE
	elseif outcome == "crit" then
		label.TextColor3 = COLOR_CRIT
		label.TextSize = SIZE_CRIT
		label.Text ..= CRIT_SUFFIX
	end
	label.Parent = gui
	gui.Parent = adornee

	local info = TweenInfo.new(LIFETIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(gui, info, {
		StudsOffsetWorldSpace = gui.StudsOffsetWorldSpace + Vector3.new(0, RISE_STUDS, 0),
	}):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	Debris:AddItem(gui, LIFETIME + 0.1)
end

feedbackRemote.OnClientEvent:Connect(
	function(eventName: any, targetId: any, amount: any, outcome: any)
		if type(eventName) ~= "string" or type(amount) ~= "number" then
			return
		end
		local outcomeText = if type(outcome) == "string" then outcome else ""
		if eventName == "HitLanded" and type(targetId) == "number" then
			local root = findMonsterRoot(targetId)
			if root then
				showNumber(root, amount, outcomeText, false)
			end
		elseif eventName == "PlayerHurt" then
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if root and root:IsA("BasePart") then
				showNumber(root, amount, outcomeText, true)
			end
		end
	end
)

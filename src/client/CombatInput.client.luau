--!strict
-- CombatInput: Steuerung des Basisangriffs für Touch, Maus/Tastatur und Gamepad (T-0018, skills.md
-- „Steuerung“): Linksklick, Gamepad RT, großer Knopf rechts unten auf dem Handy; Halten wiederholt den
-- Angriff im Takt der Abklingzeit. Der Client sendet nur die Absicht (AttackIntent mit Ziel-Id); Treffer,
-- Schaden und Reichweite entscheidet der Server. Die Zielhilfe (CombatTargeting) ist nur ein Vorschlag.
-- Der Touch-Knopf trägt die Beschriftung "Angriff" (UiText); die Skill-Knöpfe liegen im Bogen darum
-- (ui/SkillBarView, design/ui/skills.md). Ein Bildsymbol folgt, sobald der pixel-artist es liefert.

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatTargeting = require(ReplicatedStorage.Shared.CombatTargeting)
local UiText = require(script.Parent.ui.UiText)
local UiTheme = require(script.Parent.ui.UiTheme)

local ACTION_NAME = "CombatBasicAttack"
local MONSTER_FOLDER_NAME = "Monsters"
local ID_ATTRIBUTE = "CombatId"
local RANGE_ATTRIBUTE = "AttackRange"
local SPEED_ATTRIBUTE = "AttackSpeedBonus" -- vom Server gesetzt, solange ein Tempo-Skill wirkt (T-0019)
local BODY_RADIUS_FALLBACK = 2
local TOUCH_POSITION = UDim2.new(1, -120, 1, -150)
local TOUCH_SIZE = UDim2.fromOffset(100, 100)
local MOUSE_TARGET_EXTRA_RANGE = 2 -- Zielhilfe darf den Mausziel-Gegner etwas großzügiger sehen

local combatData: any = require(ReplicatedStorage.Data.balance.combat)
local baseCooldown: number = combatData.basicAttack.cooldownSeconds
local coneDegrees: number = combatData.targeting.coneDegrees
local bodyRadius: number = combatData.monster.bodyRadius or BODY_RADIUS_FALLBACK

local player = Players.LocalPlayer
local attackIntent =
	ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("AttackIntent") :: RemoteEvent

local holding = false
local looping = false
local lastSentAt = -math.huge

-- Abklingzeit des Basisangriffs, verkürzt durch Angriffstempo-Boni (Skills).
local function currentCooldown(): number
	local bonus = player:GetAttribute(SPEED_ATTRIBUTE)
	if type(bonus) == "number" and bonus > 0 then
		return baseCooldown / (1 + bonus)
	end
	return baseCooldown
end

local function monsterFolder(): Instance?
	return Workspace:FindFirstChild(MONSTER_FOLDER_NAME)
end

local function usesMouse(): boolean
	local last = UserInputService:GetLastInputType()
	return last == Enum.UserInputType.MouseButton1
		or last == Enum.UserInputType.MouseMovement
		or last == Enum.UserInputType.Keyboard
end

-- Ziel unter dem Mauszeiger (nur Gegner-Modelle), sonst nil.
local function mouseTargetId(): number?
	local target = player:GetMouse().Target
	local model = if target then target:FindFirstAncestorOfClass("Model") else nil
	local id = if model then model:GetAttribute(ID_ATTRIBUTE) else nil
	return if type(id) == "number" then id else nil
end

local function candidates(): { CombatTargeting.Candidate }
	local list: { CombatTargeting.Candidate } = {}
	local folder = monsterFolder()
	if folder == nil then
		return list
	end
	for _, model in folder:GetChildren() do
		local id = model:GetAttribute(ID_ATTRIBUTE)
		if type(id) == "number" and model:IsA("Model") and model.PrimaryPart then
			table.insert(
				list,
				{ id = id, position = model.PrimaryPart.Position, radius = bodyRadius }
			)
		end
	end
	return list
end

-- Wählt das Ziel: Maus/Tastatur zuerst der Gegner unter dem Zeiger, sonst (und auf Touch/Gamepad) die Zielhilfe.
local function chooseTarget(root: BasePart): number?
	if usesMouse() then
		local id = mouseTargetId()
		if id then
			return id
		end
	end
	-- Reichweite vom Server (Attribut am Spieler); fehlt sie noch, gibt es kein Ziel.
	local range = player:GetAttribute(RANGE_ATTRIBUTE)
	if type(range) ~= "number" then
		return nil
	end
	return CombatTargeting.pick(
		root.Position,
		root.CFrame.LookVector,
		candidates(),
		range + MOUSE_TARGET_EXTRA_RANGE,
		coneDegrees
	)
end

local function tryAttack()
	local now = os.clock()
	if now - lastSentAt < currentCooldown() then
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return
	end
	local targetId = chooseTarget(root)
	if targetId == nil then
		return
	end
	lastSentAt = now
	attackIntent:FireServer(targetId)
end

local function attackLoop()
	if looping then
		return
	end
	looping = true
	while holding do
		tryAttack()
		task.wait(currentCooldown())
	end
	looping = false
end

local function onAction(
	_actionName: string,
	state: Enum.UserInputState,
	_input: InputObject
): Enum.ContextActionResult?
	if state == Enum.UserInputState.Begin then
		holding = true
		task.spawn(attackLoop)
	else
		holding = false
	end
	return Enum.ContextActionResult.Sink
end

ContextActionService:BindAction(
	ACTION_NAME,
	onAction,
	true,
	Enum.UserInputType.MouseButton1,
	Enum.KeyCode.ButtonR2
)
ContextActionService:SetPosition(ACTION_NAME, TOUCH_POSITION)
local touchButton = ContextActionService:GetButton(ACTION_NAME)
if touchButton then
	touchButton.Size = TOUCH_SIZE
end
-- Aussehen: Beschriftung statt leerem Kreis, gut lesbare Schrift (Roblox-Knopf der ContextActionService).
ContextActionService:SetTitle(ACTION_NAME, UiText.get("ui.combat.attack"))
local titleLabel = if touchButton then touchButton:FindFirstChild("ActionTitle") else nil
if titleLabel and titleLabel:IsA("TextLabel") then
	titleLabel.TextScaled = false
	titleLabel.TextSize = UiTheme.textSize.button
	titleLabel.Font = UiTheme.fontBold
	titleLabel.TextColor3 = UiTheme.colors.text
end

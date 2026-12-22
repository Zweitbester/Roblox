--!strict
-- ClassEffects: Dinge, die ein Klassen-Skill in die Welt stellt und die eine Weile selbst wirken (T-0033):
-- Diener (Beschwörung: Tierruf, Geschütz …) und Fallen (Dornenfalle, Klemmfalle, Minenfeld). Dünne
-- Roblox-Anbindung: Platzhalter-Teile (einfache Parts, bis Art Modelle liefert), Lebensdauer, Obergrenze
-- gleichzeitiger Exemplare je Skill und Besitzer, Aufräumen beim Verlassen oder Tod des Besitzers.
-- Was ein Angriff oder Auslösen bewirkt, entscheidet der Aufrufer (SkillService) über Rückrufe: Schaden,
-- Festhalten und Bedrohung laufen so über dieselben Regeln wie alle Skills (CombatService.hitMonster).
-- Zahlen aus data/balance/classSkills.json -> cast (ClassSkillCast.Effects).
--
-- Juice-Hooks: ClassEffects.onEvent(listener) meldet SummonSpawned, SummonAttack, SummonEnded, TrapPlaced,
-- TrapTriggered, TrapExpired an Effekte und Sound (data: player, skillId, position).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ClassSkillCast = require(ReplicatedStorage.Shared.ClassSkillCast)
local SkillGeometry = require(ReplicatedStorage.Shared.SkillGeometry)
local CombatService = require(script.Parent.CombatService)
local LayerWorld = require(script.Parent.LayerWorld)

local LOG_PREFIX = "[ClassEffects]"
local FOLDER_NAME = "ClassEffects"
local SUMMON_SIZE = Vector3.new(1.5, 1.5, 1.5)
local SUMMON_COLOR = Color3.fromRGB(120, 200, 140)
local SUMMON_HEIGHT = 1.5
local TRAP_THICKNESS = 0.2
local TRAP_COLOR = Color3.fromRGB(200, 150, 70)
local TRAP_TRANSPARENCY = 0.5
local TRAP_LIFT = 0.15
local IDLE_STEP_SECONDS = 0.25

export type SummonSpec = {
	hits: number, -- Angriffe insgesamt
	seconds: number, -- Lebensdauer
	interval: number, -- Abstand der Angriffe
	maxActive: number, -- gleichzeitig höchstens (je Skill und Besitzer)
}

export type TrapSpec = {
	radius: number,
	seconds: number,
	maxActive: number,
}

type Listener = (eventName: string, data: { [string]: any }) -> ()

type Entry = {
	part: Part,
	cancelled: boolean,
}

local ClassEffects = {}

local effects: ClassSkillCast.Effects? = nil
local folder: Folder? = nil
local listeners: { Listener } = {}
-- [Besitzer][Art .. skillId] = Liste der laufenden Exemplare (ältestes zuerst)
local active: { [Player]: { [string]: { Entry } } } = {}

local function getEffects(): ClassSkillCast.Effects
	return assert(effects, "ClassEffects.configure wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

-- Registriert einen Hook (Effekte, Sound). listener(eventName, data).
function ClassEffects.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

-- Setzt die Zahlen (aus SkillRules.Config.classEffects). Einmal beim Start des SkillService.
function ClassEffects.configure(config: ClassSkillCast.Effects): ()
	effects = config
end

local function container(): Folder
	local existing = folder
	if existing and existing.Parent ~= nil then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = Workspace
	folder = created
	return created
end

local function ownerRoot(owner: Player): BasePart?
	local character = owner.Character
	if character == nil then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return root
end

local function listOf(owner: Player, key: string): { Entry }
	local byKey = active[owner]
	if byKey == nil then
		byKey = {}
		active[owner] = byKey
	end
	local list = byKey[key]
	if list == nil then
		list = {}
		byKey[key] = list
	end
	return list
end

local function release(owner: Player, key: string, entry: Entry)
	entry.cancelled = true
	entry.part:Destroy()
	local byKey = active[owner]
	local list = if byKey then byKey[key] else nil
	if list then
		local index = table.find(list, entry)
		if index then
			table.remove(list, index)
		end
	end
end

-- Macht Platz für ein neues Exemplar: Das älteste wird entfernt, wenn die Obergrenze erreicht ist.
local function makeRoom(
	owner: Player,
	key: string,
	maxActive: number,
	endEvent: string,
	skillId: string
)
	local list = listOf(owner, key)
	while #list >= maxActive do
		local oldest = list[1]
		emit(endEvent, {
			player = owner,
			skillId = skillId,
			position = oldest.part.Position,
			reason = "replaced",
		})
		release(owner, key, oldest)
	end
end

-- Zahl der laufenden Diener bzw. Fallen eines Skills (für Tests und Anzeige).
function ClassEffects.count(owner: Player, kind: string, skillId: string): number
	local byKey = active[owner]
	local list = if byKey then byKey[kind .. skillId] else nil
	return if list then #list else 0
end

-- Diener --------------------------------------------------------------------------------------------

local function nearestMonster(from: Vector3, radius: number): CombatService.MonsterInfo?
	local best: CombatService.MonsterInfo? = nil
	local bestDistance = math.huge
	for _, monster in CombatService.monstersWithin(from, radius) do
		local delta = monster.position - from
		local distance = Vector3.new(delta.X, 0, delta.Z).Magnitude
		if distance < bestDistance then
			best = monster
			bestDistance = distance
		end
	end
	return best
end

-- Stellt einen Diener neben den Besitzer. Er greift alle spec.interval Sekunden den nächsten Gegner im Umkreis
-- des Besitzers an (attack(monsterId) macht den Treffer) und endet nach spec.hits Angriffen, nach spec.seconds
-- oder wenn der Besitzer geht oder fällt. Rückgabe: false, wenn der Besitzer keine Figur hat.
function ClassEffects.summon(
	owner: Player,
	skillId: string,
	spec: SummonSpec,
	attack: (monsterId: number) -> ()
): boolean
	local root = ownerRoot(owner)
	if root == nil then
		return false
	end
	local cfg = getEffects()
	local key = "summon" .. skillId
	makeRoom(owner, key, spec.maxActive, "SummonEnded", skillId)

	local part = Instance.new("Part")
	part.Name = "Summon_" .. skillId
	part.Size = SUMMON_SIZE
	part.Color = SUMMON_COLOR
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CFrame = root.CFrame * CFrame.new(cfg.summonSideStuds, SUMMON_HEIGHT - root.Size.Y / 2, 0)
	part.Parent = container()
	local entry: Entry = { part = part, cancelled = false }
	table.insert(listOf(owner, key), entry)
	emit("SummonSpawned", { player = owner, skillId = skillId, position = part.Position })

	task.spawn(function()
		local remaining = spec.hits
		local endAt = os.clock() + spec.seconds
		local nextAttackAt = os.clock() + spec.interval
		local reason = "expired"
		while true do
			task.wait(IDLE_STEP_SECONDS)
			if entry.cancelled then
				return -- ersetzt: schon aufgeräumt und gemeldet
			end
			local currentRoot = ownerRoot(owner)
			if owner.Parent == nil or currentRoot == nil then
				reason = "ownerGone"
				break
			end
			local now = os.clock()
			if remaining <= 0 then
				reason = "done"
				break
			end
			if now >= endAt then
				break
			end
			local target = nearestMonster(currentRoot.Position, cfg.summonSearchStuds)
			-- Platzhalter: neben dem Ziel, sonst neben dem Besitzer.
			local anchorPoint = if target then target.position else currentRoot.Position
			part.Position = anchorPoint + Vector3.new(cfg.summonSideStuds, SUMMON_HEIGHT, 0)
			if target and now >= nextAttackAt then
				nextAttackAt = now + spec.interval
				remaining -= 1
				attack(target.id)
				emit(
					"SummonAttack",
					{ player = owner, skillId = skillId, position = target.position }
				)
			end
		end
		if not entry.cancelled then
			emit(
				"SummonEnded",
				{ player = owner, skillId = skillId, position = part.Position, reason = reason }
			)
			release(owner, key, entry)
		end
	end)
	return true
end

-- Fallen ---------------------------------------------------------------------------------------------

-- Legt eine Falle in den Kreis (center, spec.radius). Sie wartet bis spec.seconds; betritt ein Gegner den Kreis,
-- löst sie einmal aus (onTrigger bekommt alle Gegner im Kreis) und verschwindet. Rückgabe: false ohne Besitzer.
function ClassEffects.trap(
	owner: Player,
	skillId: string,
	center: Vector3,
	spec: TrapSpec,
	onTrigger: (monsters: { CombatService.MonsterInfo }) -> ()
): boolean
	if owner.Parent == nil then
		return false
	end
	local cfg = getEffects()
	local key = "trap" .. skillId
	makeRoom(owner, key, spec.maxActive, "TrapExpired", skillId)

	local ground = CombatService.groundHeight(center.X, center.Z)
	local part = Instance.new("Part")
	part.Name = "Trap_" .. skillId
	part.Size = Vector3.new(spec.radius * 2, TRAP_THICKNESS, spec.radius * 2)
	part.Color = TRAP_COLOR
	part.Transparency = TRAP_TRANSPARENCY
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Position = Vector3.new(center.X, ground + TRAP_LIFT, center.Z)
	part.Parent = container()
	local entry: Entry = { part = part, cancelled = false }
	table.insert(listOf(owner, key), entry)
	emit("TrapPlaced", { player = owner, skillId = skillId, position = part.Position })

	task.spawn(function()
		local endAt = os.clock() + spec.seconds
		while true do
			task.wait(cfg.trapPollSeconds)
			if entry.cancelled then
				return
			end
			if owner.Parent == nil then
				release(owner, key, entry)
				return
			end
			local inside: { CombatService.MonsterInfo } = {}
			for _, monster in CombatService.monstersWithin(center, spec.radius) do
				if
					SkillGeometry.inCircle(center, spec.radius, monster.position, monster.radius)
				then
					table.insert(inside, monster)
				end
			end
			if #inside > 0 then
				emit(
					"TrapTriggered",
					{ player = owner, skillId = skillId, position = part.Position }
				)
				release(owner, key, entry)
				onTrigger(inside)
				return
			end
			if os.clock() >= endAt then
				emit("TrapExpired", {
					player = owner,
					skillId = skillId,
					position = part.Position,
					reason = "expired",
				})
				release(owner, key, entry)
				return
			end
		end
	end)
	return true
end

-- Räumt alle Diener und Fallen eines Besitzers weg (Verlassen, neuer Charakter).
function ClassEffects.clearPlayer(owner: Player): ()
	local byKey = active[owner]
	if byKey == nil then
		return
	end
	for key, list in byKey do
		for _, entry in table.clone(list) do
			release(owner, key, entry)
		end
	end
	active[owner] = nil
end

Players.PlayerRemoving:Connect(function(player: Player)
	ClassEffects.clearPlayer(player)
end)

-- Diener und Fallen wechseln nicht mit in eine andere Ebene (T-0053).
LayerWorld.onLayerChanged(function(player: Player)
	ClassEffects.clearPlayer(player)
end)

return ClassEffects

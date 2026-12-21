--!strict
-- SkillClient: Client-Schnittstelle der Skills (T-0019) für die Skill-Leiste der UI und die Eingabe.
-- Hält den Stand, den der Server schickt (SkillsChanged), und die Abklingzeiten nach Server-Rückmeldung
-- (SkillFeedback); rechnet Anzeige-Werte mit denselben reinen Modulen wie der Server (SkillRules, SkillCast).
-- Nur Anzeige und Absichten: Lernen, Slots, Einsatz und alle Prüfungen entscheidet der Server.
--
-- Für die UI (ui-ux-designer):
--   SkillClient.getSlots(): { SlotState }       -- immer maxSlots (6) Einträge, Index = Slot
--   SkillClient.getResources(): Resources       -- Wut, Energie und Mana (Attribute am Spieler)
--   SkillClient.resourceAmount(resources, name) -- (aktuell, Höchstwert) für "rage" | "energy" | "mana"
--   SkillClient.activate(slot, aimPosition?)    -- Einsatz anfragen (Taste, Tippen); aimPosition: Zielpunkt
--                                               -- beim Ziehen/Zielen (Flächen-Skills), sonst automatisch
--   SkillClient.onChanged(fn) / onFeedback(fn)  -- Stand geändert / Rückmeldung (Cast, Rejected …)
--   SkillClient.learn / forget / assign / reset -- Skillbaum-Aktionen (Antwort: ok, Code)
--   SkillClient.onRankUp(fn)                    -- Rang-Aufstieg (skillId, rank, bonusIndex?)
--   SkillClient.canLearn(skillId), getView(), getConfig(), getSkillInfo(skillId)
-- Texte: Schlüssel Skill.<id>.Name / .Desc, Skill.Branch.<zweig>, Skill.Reject.<code> in client.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatTargeting = require(ReplicatedStorage.Shared.CombatTargeting)
local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)
local SkillCast = require(ReplicatedStorage.Shared.SkillCast)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

local LOG_PREFIX = "[SkillClient]"
local MONSTER_FOLDER_NAME = "Monsters"
local ID_ATTRIBUTE = "CombatId"
local RANGE_ATTRIBUTE = "AttackRange"
local BODY_RADIUS_FALLBACK = 2
local AIM_EXTRA_RANGE = 2 -- Zielhilfe sieht Gegner etwas großzügiger als der Server prüft (Toleranz dort +4)
local VIEW_RETRY_SECONDS = 1.5 -- über der Rate-Grenze von GetSkills (1/s)
local VIEW_RETRIES = 3

export type SlotState = {
	slot: number,
	skillId: string?, -- nil = Slot leer
	rank: number, -- wirksamer Rang (0 bei leerem Slot)
	branch: string?, -- melee | ranged | magic (für Farbe und Form)
	targeting: string?, -- target | self | direction | ground
	resource: string?, -- rage | energy | mana
	cost: number, -- Kosten in Ressource bei der aktuellen Stufe
	cooldownTotal: number, -- Abklingzeit des Skills bei diesem Rang (Sekunden)
	cooldownRemaining: number, -- verbleibend (Skill oder global), 0 = bereit
	affordable: boolean, -- genug Ressource
	charging: boolean, -- Aufladung läuft (Gezielter Schuss)
	state: string, -- "empty" | "ready" | "cooldown" | "noResource" | "charging"
}

export type Resources = {
	rage: number,
	maxRage: number,
	energy: number,
	maxEnergy: number,
	mana: number,
	maxMana: number,
}

type Listener = () -> ()
type RankUpListener = (skillId: string, rank: number, bonusIndex: number?) -> ()
type FeedbackListener = (
	eventName: string,
	slot: number,
	skillId: string,
	value: number,
	code: string
) -> ()

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local config, loadError = SkillRules.load(
	balance("skills"),
	balance("skillCast"),
	balance("classes"),
	balance("classSkills"),
	balance("skillBonuses")
)
if config == nil then
	error(string.format("%s Balancing-Daten ungültig: %s", LOG_PREFIX, tostring(loadError)), 0)
end
local cfg: SkillRules.Config = config
local combatData: any = balance("combat")
local coneDegrees: number = combatData.targeting.coneDegrees
local bodyRadius: number = combatData.monster.bodyRadius or BODY_RADIUS_FALLBACK

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local useSkill = remotes:WaitForChild("UseSkill") :: RemoteEvent
local getSkills = remotes:WaitForChild("GetSkills") :: RemoteFunction
local learnSkill = remotes:WaitForChild("LearnSkill") :: RemoteFunction
local assignSkillSlot = remotes:WaitForChild("AssignSkillSlot") :: RemoteFunction
local forgetSkill = remotes:WaitForChild("ForgetSkill") :: RemoteFunction
local resetSkills = remotes:WaitForChild("ResetSkills") :: RemoteFunction
local skillRankUp = remotes:WaitForChild("SkillRankUp") :: RemoteEvent
local skillsChanged = remotes:WaitForChild("SkillsChanged") :: RemoteEvent
local skillFeedback = remotes:WaitForChild("SkillFeedback") :: RemoteEvent
local characterChanged = remotes:WaitForChild("CharacterChanged") :: RemoteEvent

local SkillClient = {}

local view: SkillRules.View? = nil
local skillReadyAt: { [string]: number } = {}
local globalReadyAt = 0
local chargingUntil = 0
local changedListeners: { Listener } = {}
local feedbackListeners: { FeedbackListener } = {}
local rankUpListeners: { RankUpListener } = {}
local fetching = false

local function notifyChanged()
	for _, listener in changedListeners do
		local ok, err = pcall(listener)
		if not ok then
			warn(string.format("%s Listener: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

-- Einsatzdaten eines Skills (Zweig-Skill aus skillCast.json, Klassen-Skill abgeleitet).
local function castOf(skillId: string): SkillRules.CastSkill
	return assert(SkillRules.castOf(cfg, skillId), "keine Einsatzdaten für " .. skillId)
end

-- Aktuelle Konfiguration (Zweige, Skills, Tiers, Kosten) für Anzeige und Skillbaum.
function SkillClient.getConfig(): SkillRules.Config
	return cfg
end

-- Zuletzt vom Server gemeldeter Stand oder nil (noch kein Charakter oder nicht geladen).
function SkillClient.getView(): SkillRules.View?
	return view
end

-- Statische Daten eines Skills (Zweig, Tier, Rohwerte aus skills.json) oder nil.
function SkillClient.getSkillInfo(skillId: string): SkillRules.SkillInfo?
	return SkillRules.skillInfo(cfg, skillId)
end

-- Ressourcen aus den Attributen am Spieler (der Server setzt sie im Takt).
function SkillClient.getResources(): Resources
	local function readNumber(name: string): number
		local value = player:GetAttribute(name)
		return if type(value) == "number" then value else 0
	end
	return {
		rage = readNumber("Rage"),
		maxRage = readNumber("MaxRage"),
		energy = readNumber("Energy"),
		maxEnergy = readNumber("MaxEnergy"),
		mana = readNumber("Mana"),
		maxMana = readNumber("MaxMana"),
	}
end

-- (aktuell, Höchstwert) einer Ressource ("rage", "energy", "mana").
function SkillClient.resourceAmount(resources: Resources, name: string): (number, number)
	if name == "rage" then
		return resources.rage, resources.maxRage
	elseif name == "energy" then
		return resources.energy, resources.maxEnergy
	end
	return resources.mana, resources.maxMana
end

-- Stand der Slots mit Abklingzeit und Kostenprüfung (zum Zeichnen der Leiste; jedes Bild aufrufbar).
function SkillClient.getSlots(): { SlotState }
	local now = os.clock()
	local resources = SkillClient.getResources()
	local level = if view then view.level else 1
	local slots: { SlotState } = {}
	for slot = 1, cfg.maxSlots do
		local skillId = if view then view.slots[tostring(slot)] else nil
		local rank = 0
		if view and skillId then
			rank = view.effectiveRanks[skillId] or 0
		end
		if skillId == nil or rank < 1 then
			table.insert(slots, {
				slot = slot,
				skillId = nil,
				rank = 0,
				branch = nil,
				targeting = nil,
				resource = nil,
				cost = 0,
				cooldownTotal = 0,
				cooldownRemaining = 0,
				affordable = false,
				charging = false,
				state = "empty",
			})
		else
			local info = assert(SkillRules.skillInfo(cfg, skillId), "unbekannter Skill")
			local resource = SkillCast.resourceOf(cfg, skillId)
			local bonuses = SkillBonus.unlocked(cfg.bonuses, skillId, rank)
			local costFactor, cooldownFactor = SkillCast.bonusFactors(bonuses)
			local cost = SkillRules.resourceCost(cfg, skillId, level, costFactor)
			local available = SkillClient.resourceAmount(resources, resource)
			local remaining = math.max(0, (skillReadyAt[skillId] or 0) - now, globalReadyAt - now)
			local charging = chargingUntil > now
			local affordable = available >= cost
			local state = "ready"
			if charging then
				state = "charging"
			elseif remaining > 0 then
				state = "cooldown"
			elseif not affordable then
				state = "noResource"
			end
			table.insert(slots, {
				slot = slot,
				skillId = skillId,
				rank = rank,
				branch = info.branch,
				targeting = castOf(skillId).targeting,
				resource = resource,
				cost = cost,
				cooldownTotal = SkillCast.cooldownSeconds(cfg, skillId, rank, cooldownFactor),
				cooldownRemaining = remaining,
				affordable = affordable,
				charging = charging,
				state = state,
			})
		end
	end
	return slots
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

-- Position eines Gegners (Anzeige/Zielpunkt) oder nil.
local function monsterPosition(id: number): Vector3?
	for _, candidate in candidates() do
		if candidate.id == id then
			return candidate.position
		end
	end
	return nil
end

-- Wählt Ziel und Zielpunkt für einen Skill. Maus: Gegner unter dem Zeiger und Zeigerposition; Touch und
-- Gamepad: Zielhilfe (nächster Gegner im Kegel vor der Figur, in Reichweite des Skills).
local function aim(root: BasePart, skillId: string, aimPosition: Vector3?): (number?, Vector3?)
	local targeting = castOf(skillId).targeting
	if targeting == "self" then
		return nil, nil
	end
	local range = SkillCast.rangeOf(cfg, skillId)
	local mouse = usesMouse()
	local targetId: number? = nil
	if targeting == "target" or targeting == "direction" then
		if mouse then
			targetId = mouseTargetId()
		end
		if targetId == nil then
			local reach = if range > 0 then range else player:GetAttribute(RANGE_ATTRIBUTE)
			if type(reach) == "number" then
				targetId = CombatTargeting.pick(
					root.Position,
					root.CFrame.LookVector,
					candidates(),
					reach + AIM_EXTRA_RANGE,
					coneDegrees
				)
			end
		end
	end
	local position = aimPosition
	if position == nil and (targeting == "ground" or targeting == "direction") then
		if mouse then
			position = player:GetMouse().Hit.Position
		elseif targetId then
			position = monsterPosition(targetId)
		end
		if position == nil and targeting == "ground" then
			position = root.Position + root.CFrame.LookVector * math.max(range, 1)
		end
	end
	return targetId, position
end

-- Fragt den Einsatz des Skills in Slot `slot` an. Rückgabe (gesendet, Grund): "ok", "emptySlot", "cooldown",
-- "noResource", "noCharacter". Der Server prüft ohnehin alles noch einmal; die Vorprüfung spart nur
-- Anfragen und liefert der UI sofort einen Grund (z. B. Knopf grau, Ton).
function SkillClient.activate(slot: number, aimPosition: Vector3?): (boolean, string)
	local slots = SkillClient.getSlots()
	local state = slots[slot]
	local skillId = if state then state.skillId else nil
	if state == nil or skillId == nil then
		return false, "emptySlot"
	end
	if state.state == "cooldown" or state.state == "charging" then
		return false, "cooldown"
	end
	if not state.affordable then
		return false, "noResource"
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root == nil or not root:IsA("BasePart") then
		return false, "noCharacter"
	end
	local targetId, position = aim(root, skillId, aimPosition)
	useSkill:FireServer(slot, targetId, position)
	return true, "ok"
end

-- Lernt einen Skill oder wertet ihn um einen Rang auf. Antwort (ok, Code), Codes: architecture.md „Skills“.
function SkillClient.learn(skillId: string): (boolean, string)
	local ok, code = learnSkill:InvokeServer(skillId)
	return ok == true, if type(code) == "string" then code else "noAnswer"
end

-- Belegt einen Slot (skillId nil leert ihn).
function SkillClient.assign(slot: number, skillId: string?): (boolean, string)
	local ok, code = assignSkillSlot:InvokeServer(slot, skillId)
	return ok == true, if type(code) == "string" then code else "noAnswer"
end

-- Vergisst einen gelernten Skill (gibt Gedächtnis frei; Rang und Rang-XP bleiben; Gold: getView().forgetCost).
function SkillClient.forget(skillId: string): (boolean, string)
	local ok, code = forgetSkill:InvokeServer(skillId)
	return ok == true, if type(code) == "string" then code else "noAnswer"
end

-- Meldet Rang-Aufstiege (skillId, rank, bonusIndex 1..3 bei Bonus-Rang). Liefert eine Abmeldefunktion.
function SkillClient.onRankUp(listener: RankUpListener): () -> ()
	table.insert(rankUpListeners, listener)
	return function()
		local index = table.find(rankUpListeners, listener)
		if index then
			table.remove(rankUpListeners, index)
		end
	end
end

-- Vergisst alle Skills (erstes Mal kostenlos, danach Gold; Kosten: getView().resetCost).
-- Die UI fragt vorher nach Bestätigung.
function SkillClient.reset(): (boolean, string)
	local ok, code = resetSkills:InvokeServer()
	return ok == true, if type(code) == "string" then code else "noAnswer"
end

-- Vorschau für die UI: darf der Skill gelernt werden? Codes wie SkillRules.canLearnWithPoints ("ok",
-- "unknownSkill", "alreadyKnown", "tierLevel", "tierMemory", "noMemory"); "noCharacter" ohne Stand.
-- Das freie Gedächtnis kommt vom Server (Aufgaben- und Rassenpunkte stecken schon darin).
function SkillClient.canLearn(skillId: string): (boolean, string)
	local current = view
	if current == nil then
		return false, "noCharacter"
	end
	local state: SkillRules.State = {
		ranks = current.ranks,
		rankXp = current.rankXp,
		known = current.known,
		slots = current.slots,
		questPoints = 0,
		resetUsed = false,
		memoryBonus = 0,
	}
	local ctx: SkillRules.Context = {
		level = current.level,
		affinities = current.affinities,
		extraPoints = nil,
	}
	return SkillRules.canLearnWithPoints(cfg, state, ctx, current.memoryFree, skillId)
end

-- Meldet jede Änderung des Skill-Stands (nach Lernen, Slot, Aufstieg, Zurücksetzen).
function SkillClient.onChanged(listener: Listener): () -> ()
	table.insert(changedListeners, listener)
	return function()
		local index = table.find(changedListeners, listener)
		if index then
			table.remove(changedListeners, index)
		end
	end
end

-- Meldet Rückmeldungen des Servers: Cast (value = Abklingzeit), Charging, Cancelled, Rejected (code), Healed.
function SkillClient.onFeedback(listener: FeedbackListener): () -> ()
	table.insert(feedbackListeners, listener)
	return function()
		local index = table.find(feedbackListeners, listener)
		if index then
			table.remove(feedbackListeners, index)
		end
	end
end

-- Stand beim Server holen (nil, solange kein Charakter da ist oder das Profil lädt).
local function fetchView()
	if fetching then
		return
	end
	fetching = true
	for attempt = 1, VIEW_RETRIES do
		local ok, result = pcall(function(): any
			return getSkills:InvokeServer()
		end)
		if ok and type(result) == "table" then
			view = result :: SkillRules.View
			notifyChanged()
			break
		end
		if attempt < VIEW_RETRIES then
			task.wait(VIEW_RETRY_SECONDS)
		end
	end
	fetching = false
end

skillsChanged.OnClientEvent:Connect(function(newView: any)
	if type(newView) == "table" then
		view = newView :: SkillRules.View
		notifyChanged()
	end
end)

skillFeedback.OnClientEvent:Connect(
	function(eventName: string, slot: number, skillId: string, value: number, code: string)
		local now = os.clock()
		if eventName == "Cast" then
			skillReadyAt[skillId] = now + value
			globalReadyAt = now + cfg.globalCooldownSeconds
			chargingUntil = 0
		elseif eventName == "Charging" then
			chargingUntil = now + value
		elseif eventName == "Cancelled" then
			chargingUntil = 0
		end
		for _, listener in feedbackListeners do
			local ok, err = pcall(listener, eventName, slot, skillId, value, code)
			if not ok then
				warn(string.format("%s Rückmeldung: %s", LOG_PREFIX, tostring(err)))
			end
		end
	end
)

skillRankUp.OnClientEvent:Connect(function(skillId: string, rank: number, bonusIndex: number?)
	for _, listener in rankUpListeners do
		local ok, err = pcall(listener, skillId, rank, bonusIndex)
		if not ok then
			warn(string.format("%s Rang-Aufstieg: %s", LOG_PREFIX, tostring(err)))
		end
	end
end)

-- Ein neuer oder geänderter Charakter (Erstellung, Aufstieg) kann den Skill-Stand erst verfügbar machen.
characterChanged.OnClientEvent:Connect(function()
	if view == nil then
		task.spawn(fetchView)
	end
end)
task.spawn(fetchView)

return SkillClient

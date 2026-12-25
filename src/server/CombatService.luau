--!strict
-- CombatService: Kampf-Kern auf dem Server (T-0018, erweitert in T-0027). Der Client schickt nur die Absicht
-- „Basisangriff auf Ziel“ (AttackIntent). Der Server prüft Charakter, Abklingzeit, Reichweite und Sichtlinie,
-- würfelt Treffer und Krit, zieht Leben ab und vergibt über CharacterService die Erfahrung.
-- T-0027: Gegner (Wald-Gegner und Test-Puppen) mit Aggro-Tabelle (ThreatTable), Gruppen-Aggro, Fähigkeiten
-- (MonsterAbilities), Unterbrechen, Regeneration statt Roblox-Standardheilung, Statuswirkungen auf Spieler.
-- Spawns (Marker, Horte, Test-Puppen): SpawnService; Boss: BossService; Tod und Schuld: DeathService.
-- Regeln liegen in ReplicatedStorage.Shared (ThreatTable, RegenRules, ForestRules, AbilityRules, CombatRules,
-- MonsterAI; alle getestet); dieses Modul ist die dünne Roblox-Anbindung. Spec: design/systems/combat.md.
--
-- Juice-Hooks: CombatService.onEvent(listener) meldet HitLanded, TargetDied, PlayerHurt, PlayerStruck (Schaden vor
-- Schild), PlayerDied,
-- LevelUp, AttackRejected, Telegraph, Interrupted, Immune an Effekte, Sound und UI; zusätzlich geht ein Teil
-- als CombatFeedback an den betroffenen Client.
--
-- Schnittstelle für Skills (T-0019, SkillService): getMonster, monstersWithin, hitMonster, applyStatus,
-- push, lineOfSight, wallDistance, setModifiers, interrupt, markCombat, healingFactor, taunt,
-- addHealingThreat. T-0033: Hauptklasse in den Kampfwerten (CharacterService.classProfile), Statuswirkungen
-- auf Spieler und Gegner (applyPlayerStatus, applyMonsterStatus; StatusRules), tauntFor, hidePlayer,
-- revealWithin, cleansePlayer – auch für Gegnerfähigkeiten nutzbar.
-- Schnittstelle für Spawns und Boss: spawnMonster, despawn, monsterState, hurtPlayer,
-- playersWithin, applyPlayerSlow, setMaxHp, healMonster, setXpFilter, announceAttack, cancelAttack, setLookTarget.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local ClassBonus = require(ReplicatedStorage.Shared.ClassBonus)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local MonsterAI = require(ReplicatedStorage.Shared.MonsterAI)
local MonsterBarRules = require(ReplicatedStorage.Shared.MonsterBarRules)
local PathRules = require(ReplicatedStorage.Shared.PathRules)
local RegenRules = require(ReplicatedStorage.Shared.RegenRules)
local RoamRules = require(ReplicatedStorage.Shared.RoamRules)
local SanctuaryRules = require(ReplicatedStorage.Shared.SanctuaryRules)
local StatusRules = require(ReplicatedStorage.Shared.StatusRules)
local ThreatTable = require(ReplicatedStorage.Shared.ThreatTable)
local CharacterService = require(script.Parent.CharacterService)
local LayerWorld = require(script.Parent.LayerWorld)
local MonsterAbilities = require(script.Parent.MonsterAbilities)
local MonsterMovement = require(script.Parent.MonsterMovement)
local MonsterTypes = require(script.Parent.MonsterTypes)
local MonsterView = require(script.Parent.MonsterView)
local RemoteGateway = require(script.Parent.RemoteGateway)

type Monster = MonsterTypes.Monster
type Spawn = MonsterTypes.Spawn

local LOG_PREFIX = "[CombatService]"
local MONSTER_FOLDER_NAME = "Monsters"
local LEVEL_FOLDER_NAME = "Level"
local RAY_START_HEIGHT = 100
local RAY_LENGTH = 300
local ATTACK_RANGE_ATTRIBUTE = "AttackRange" -- am Player: Reichweite für die Zielhilfe des Clients
local ID_ATTRIBUTE = "CombatId"
local DEFAULT_HEALTH_SCRIPT = "Health" -- Standard-Heilskript von Roblox in der Spielerfigur
local HIDDEN_ATTRIBUTE = "Hidden" -- am Player: verborgen; am Gegner-Modell: Hinterhalt (für Art und UI)
local REVEAL_ATTRIBUTE = "RevealedUntil" -- am Gegner-Modell: Serverzeit (GetServerTimeNow), bis zu der er sichtbar ist
local REVEAL_HIGHLIGHT_NAME = "RevealHighlight"
local REVEAL_COLOR = Color3.fromRGB(255, 220, 90)
local BAR_BACK_COLOR = Color3.fromRGB(30, 30, 30)
local BAR_FILL_COLOR = Color3.fromRGB(200, 60, 60)
local BAR_SIZE = Vector2.new(4, 0.5)
local LABEL_COLOR = Color3.fromRGB(255, 255, 255)
local LABEL_HEIGHT = 16
local BAR_WIDTH = 60
local LABEL_WIDTH = 180 -- Name und Stufe
local BAR_HEIGHT = 8
local HIDDEN_TRANSPARENCY = 1

-- Gegner für die Skills (nur lesen).
export type MonsterInfo = {
	id: number,
	position: Vector3,
	radius: number,
	level: number,
	elite: boolean,
	boss: boolean,
	monsterId: string,
}

-- Zusatzwerte des Spielers aus Skills (Buffs, Schilde); setzt der SkillService.
export type Modifiers = {
	outgoingMultiplier: (player: Player) -> number, -- Schadensbonus des Spielers (1 = keiner)
	attackSpeedBonus: (player: Player) -> number, -- 0.4 = 40 % schneller
	-- Schaden, der nach Schild/Haltung am Spieler ankommt (amount = Rohschaden, sourceId = Gegner-Id).
	absorb: (player: Player, amount: number, sourceId: number) -> number,
}

-- Wie ein Gegner für Rang-XP zählt (T-0041, SkillProgress.enemyValid): Gegenwehr, KI-Zustand, Bedrohung.
export type Engagement = {
	id: number,
	level: number,
	elite: boolean,
	boss: boolean,
	canAttack: boolean, -- Angriffsintervall und Schadensfaktor > 0 (keine Übungsziele)
	state: string, -- KI-Zustand idle | chase | attack | return
	threatOnPlayer: boolean, -- Spieler steht in der Bedrohungstabelle
}

-- Ergebnis eines Treffers für den Aufrufer (HitOptions.onResolved): Schaden nach Abzug und Gegnerzustand.
export type HitInfo = {
	damage: number,
	outcome: string,
	engagement: Engagement,
}

export type HitOptions = {
	critAdd: number?, -- zusätzliche Krit-Chance dieses Treffers (Rang-Bonus)
	onResolved: ((info: HitInfo) -> ())?, -- nach dem Treffer, auch wenn der Gegner dabei stirbt
	attribute: string?, -- maßgebliches Attribut statt dem der Startklasse
	multiplier: number?, -- zusätzlicher Schadensfaktor (Kettenblitz: Verlust je Sprung)
	guaranteedHit: boolean?, -- Schaden über Zeit: immer Treffer, nie Krit
	skillId: string?, -- fürs Feedback und die Hooks
	basicIndex: number?, -- Zähler des Basisangriffs (Passive Schlagserie, Schwerer Bolzen); nil bei Skills
	indirect: boolean?, -- Diener/Falle: kein Lebensraub, beendet das Verborgensein nicht, keine Passive
}

-- Zustand eines Gegners für den BossService (nur lesen).
export type MonsterState = {
	id: number,
	position: Vector3,
	hp: number,
	maxHp: number,
	alive: boolean,
	level: number,
	targetUserId: number?, -- Spieler mit der höchsten gültigen Bedrohung
}

type Listener = (eventName: string, data: { [string]: any }) -> ()
type Slow = { factor: number, untilAt: number }

local CombatService = {}

local rules: CharacterRules.Rules? = nil
local combat: CombatRules.Config? = nil
local forest: ForestRules.Config? = nil
local threatConfig: ThreatTable.Config? = nil
local regenConfig: RegenRules.Config? = nil
local encounters: any = nil
local barConfig: MonsterBarRules.Config? = nil
local sanctuaries: { [number]: { Vector3 } } = {} -- Ankunftspunkte je Ebene
local started = false
local random = Random.new()
local nextId = 1
local monstersById: { [number]: Monster } = {}
local monsterFolder: Folder? = nil
local lastAttackAt: { [Player]: number } = {}
local lastCombatAt: { [Player]: number } = {}
local lastRegenAt: { [Player]: number } = {}
local syncedMaxHp: { [Player]: number } = {}
local baseWalkSpeed: { [Player]: number } = {}
local playerSlow: { [Player]: Slow } = {}
local healCurse: { [Player]: Slow } = {}
local listeners: { Listener } = {}
local modifiers: Modifiers? = nil
local xpFilter: ((player: Player, xp: number) -> number)? = nil
local host: MonsterTypes.Host? = nil
local bossSlowMultiplier = 1 -- Verlangsamung wirkt auf Bosse nur zu diesem Anteil (bosses.json control)
local playerStatus: { [Player]: StatusRules.Store } = {} -- Statuswirkungen auf Spieler (StatusRules)
local monsterStatus: { [number]: StatusRules.Store } = {} -- Statuswirkungen auf Gegner nach Id
local hitsTaken: { [Player]: number } = {} -- erlittene Treffer im laufenden Kampf (Passiv Wutstau)
local basicCount: { [Player]: number } = {} -- angenommene Basisangriffe (Passive Schlagserie, Schwerer Bolzen)
local taunts: { [number]: { userId: number, untilAt: number } } = {} -- Spott nach Gegner-Id

local function balanceModule(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getRules(): CharacterRules.Rules
	return assert(rules, "CombatService.start wurde nicht aufgerufen")
end

local function getCombat(): CombatRules.Config
	return assert(combat, "CombatService.start wurde nicht aufgerufen")
end

local function getThreat(): ThreatTable.Config
	return assert(threatConfig, "CombatService.start wurde nicht aufgerufen")
end

local function getRegen(): RegenRules.Config
	return assert(regenConfig, "CombatService.start wurde nicht aufgerufen")
end

local function getHost(): MonsterTypes.Host
	return assert(host, "CombatService.start wurde nicht aufgerufen")
end

-- Meldet ein Ereignis an alle Hook-Nutzer (Fehler eines Nutzers stören den Kampf nie).
local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

local function playerStore(player: Player): StatusRules.Store
	local store = playerStatus[player]
	if store == nil then
		store = StatusRules.newStore()
		playerStatus[player] = store
	end
	return store
end

local function monsterStore(id: number): StatusRules.Store
	local store = monsterStatus[id]
	if store == nil then
		store = StatusRules.newStore()
		monsterStatus[id] = store
	end
	return store
end

local function setHiddenAttribute(player: Player, hidden: boolean)
	if player:GetAttribute(HIDDEN_ATTRIBUTE) ~= hidden then
		player:SetAttribute(HIDDEN_ATTRIBUTE, hidden)
	end
end

local function isHiddenPlayer(player: Player): boolean
	local store = playerStatus[player]
	return store ~= nil and StatusRules.isActive(store, "hidden", os.clock())
end

-- Registriert einen Hook (Effekte, Sound, UI). listener(eventName, data); data enthält je nach Ereignis
-- player, targetId, amount, outcome, position.
function CombatService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function feedback(
	player: Player,
	eventName: string,
	targetId: number,
	amount: number,
	outcome: string
)
	RemoteGateway.fireClient("CombatFeedback", player, eventName, targetId, amount, outcome)
end

-- Lebender Avatar eines Spielers: (Figur, Wurzelteil, Humanoid) oder nil.
local function avatarOf(player: Player): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil, nil
	end
	return character, root, humanoid
end

-- Kampf-Zustand des Spielers (Regeneration, Mana): Anlass name (damageDealt, damageTaken, skillUsed).
function CombatService.markCombat(player: Player, trigger: string): ()
	if RegenRules.isTrigger(getRegen(), trigger) then
		lastCombatAt[player] = os.clock()
	end
end

-- Im Kampf: in den letzten combatSeconds Schaden verursacht, erlitten oder Skill eingesetzt.
function CombatService.inCombat(player: Player): boolean
	return RegenRules.inCombat(getRegen(), lastCombatAt[player], os.clock())
end

-- Faktor auf Heilung (Heilfluch der Baumhexe: < 1), 1 = normal.
function CombatService.healingFactor(player: Player): number
	local curse = healCurse[player]
	if curse and curse.untilAt > os.clock() then
		return curse.factor
	end
	return 1
end

-- Gleicht Lebenspunkte und Reichweite am Spieler mit dem Charakter ab (billig, wird im Takt aufgerufen).
-- Neue Maximalwerte (Erstellung, Aufstieg) gelten sofort; bei der ersten Anwendung ist die Figur voll.
local function syncPlayer(player: Player)
	local character = CharacterService.get(player)
	local _, _, humanoid = avatarOf(player)
	if character == nil or humanoid == nil then
		return
	end
	local profile = CharacterService.classProfile(player)
	local summary = CharacterRules.summary(getRules(), character, nil, profile)
	-- Mehr maximale LP (Ausrüstung) füllen nichts auf; bei weniger kürzt der Humanoid die LP selbst.
	local maxHp = EquipmentStats.maxHp(summary.hp, CharacterService.gear(player))
	if syncedMaxHp[player] ~= maxHp then
		local first = syncedMaxHp[player] == nil
		syncedMaxHp[player] = maxHp
		humanoid.MaxHealth = maxHp
		if first then
			humanoid.Health = maxHp
		end
	end
	local classStats = ClassRules.stats(
		getRules().classes,
		if profile then profile.classId else character.startClass
	)
	if classStats then
		local range = CombatRules.attackRange(getCombat(), classStats.primaryAttribute)
		if range and player:GetAttribute(ATTACK_RANGE_ATTRIBUTE) ~= range then
			player:SetAttribute(ATTACK_RANGE_ATTRIBUTE, range)
		end
	end
end

-- Heilt den Spieler voll (nach Stufenaufstieg).
local function healFull(player: Player)
	syncPlayer(player) -- erst die neuen Höchstwerte, dann auffüllen
	local _, _, humanoid = avatarOf(player)
	if humanoid then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function levelFolder(): Instance?
	return Workspace:FindFirstChild(LEVEL_FOLDER_NAME)
end

local function groundHeight(x: number, z: number): number
	local level = levelFolder()
	if level == nil then
		return 0
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	local hit = Workspace:Raycast(
		Vector3.new(x, RAY_START_HEIGHT, z),
		Vector3.new(0, -RAY_LENGTH, 0),
		params
	)
	return if hit then hit.Position.Y else 0
end

-- Sichtlinie von a nach b: frei, wenn das Level (Wände) nichts dazwischen hat.
local function hasLineOfSight(from: Vector3, to: Vector3): boolean
	local level = levelFolder()
	if level == nil then
		return true
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	return Workspace:Raycast(from, to - from, params) == nil
end

local function updateBar(monster: Monster)
	local fill = monster.barFill
	if fill then
		fill.Size = UDim2.fromScale(math.clamp(monster.hp / monster.maxHp, 0, 1), 1)
	end
end

local function colorOf(key: string): Color3
	local rgb = encounters.model[key]
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function familyColor(def: ForestRules.MonsterDef): Color3
	if def.elite then
		return colorOf("eliteColor")
	end
	local rgb = encounters.model.colors[def.family]
	if rgb == nil then
		return colorOf("defaultColor")
	end
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

-- Wurzelteil (Bewegung, Treffer, Zielwahl) mit Humanoid und Lebensbalken. Gibt es ein Kit-Modell, ist das Teil
-- unsichtbar und der Client stellt das Modell darauf (MonsterView); sonst ist es der sichtbare Platzhalter.
local function buildModel(
	spec: Spawn,
	id: number
): (Model, BasePart, Humanoid, Frame, MonsterTypes.View?)
	local def = spec.def
	local m = getCombat().monster
	local eliteScale: number = if def.elite then encounters.model.eliteScale else 1
	local scale = spec.scale or eliteScale

	local model = Instance.new("Model")
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(m.bodyWidth * scale, m.bodyHeight * scale, m.bodyWidth * scale)
	root.Color = familyColor(def)
	root.Material = Enum.Material.SmoothPlastic
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model
	local humanoid = Instance.new("Humanoid")
	humanoid.RequiresNeck = false
	humanoid.HipHeight = 0
	humanoid.Parent = model
	model.PrimaryPart = root
	-- spec.scale (Boss) gilt nur dem Platzhalter: Das Boss-Modell hat schon seine Endgröße.
	local view = MonsterView.attach(model, root, def.id, eliteScale)
	local headOffset = if view then view.headOffset else root.Size.Y / 2
	model.Name = string.format("%s_%d", def.id, id)
	model:SetAttribute(ID_ATTRIBUTE, id)
	model:SetAttribute("Level", spec.level)
	model:SetAttribute("Elite", def.elite)
	model:SetAttribute("Boss", spec.boss ~= nil)
	model:SetAttribute("MonsterId", def.id)
	model:SetAttribute("Family", def.family)
	model:SetAttribute("NameKey", def.nameKey)
	humanoid.WalkSpeed = def.moveSpeed
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false

	local gui = Instance.new("BillboardGui")
	gui.Name = "HealthBar"
	gui.Size = UDim2.fromOffset(LABEL_WIDTH, BAR_HEIGHT + LABEL_HEIGHT)
	-- Sichtbarkeit nach Abstand zur Figur regelt der Client (MonsterBars); hier nur die Obergrenze.
	local bars = assert(barConfig, "CombatService.start wurde nicht aufgerufen")
	gui.MaxDistance = bars.maxCameraStuds
	gui.StudsOffsetWorldSpace = Vector3.new(0, headOffset + BAR_SIZE.Y + 1, 0)
	gui.AlwaysOnTop = true
	gui.Adornee = root
	-- Name und Stufe setzt jeder Client in seiner Sprache (MonsterBars, NameKey und Level).
	local label = Instance.new("TextLabel")
	label.Name = "NameLabel"
	label.Size = UDim2.new(1, 0, 0, LABEL_HEIGHT)
	label.BackgroundTransparency = 1
	label.TextColor3 = LABEL_COLOR
	label.TextStrokeTransparency = 0.5
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = ""
	label.Parent = gui
	local back = Instance.new("Frame")
	back.AnchorPoint = Vector2.new(0.5, 0)
	back.Position = UDim2.new(0.5, 0, 0, LABEL_HEIGHT)
	back.Size = UDim2.fromOffset(BAR_WIDTH, BAR_HEIGHT)
	back.BackgroundColor3 = BAR_BACK_COLOR
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = BAR_FILL_COLOR
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = model
	return model, root, humanoid, fill, view
end

-- Unsichtbar (Hinterhalt) oder sichtbar.
local function setHidden(monster: Monster, hidden: boolean)
	monster.hidden = hidden
	monster.model:SetAttribute(HIDDEN_ATTRIBUTE, hidden)
	for _, part in monster.model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Transparency = if hidden or monster.view ~= nil then HIDDEN_TRANSPARENCY else 0
		elseif part:IsA("BillboardGui") then
			part.Enabled = not hidden
		end
	end
end

local function toInfo(monster: Monster): MonsterInfo
	return {
		id = monster.id,
		position = monster.root.Position,
		radius = getCombat().monster.bodyRadius,
		level = monster.level,
		elite = monster.elite,
		boss = monster.boss,
		monsterId = monster.def.id,
	}
end

local function aliveMonsters(): { Monster }
	local list: { Monster } = {}
	for _, monster in monstersById do
		if monster.alive then
			table.insert(list, monster)
		end
	end
	return list
end

local function playerOf(userId: number): Player?
	return Players:GetPlayerByUserId(userId)
end

-- Spieler mit lebendem Avatar im Kreis (waagerecht, mit Körperradius des Spielers).
local function playersWithin(center: Vector3, radius: number): { Player }
	local list: { Player } = {}
	local body: number = encounters.playerBodyRadius
	for _, player in Players:GetPlayers() do
		local _, root = avatarOf(player)
		if root then
			local delta = root.Position - center
			if Vector3.new(delta.X, 0, delta.Z).Magnitude <= radius + body then
				table.insert(list, player)
			end
		end
	end
	return list
end

-- Aggro und Gruppen -------------------------------------------------------------------------------

-- Reißt Gruppenmitglieder im socialAggroRadius mit (nur wenn sie noch keinen Kampfpartner haben).
local function callGroup(monster: Monster, player: Player)
	local radius = monster.def.socialAggroRadius
	if monster.groupId == nil or radius <= 0 then
		return
	end
	for _, other in monstersById do
		if
			other ~= monster
			and other.alive
			and other.groupId == monster.groupId
			and ThreatTable.isEmpty(other.threat)
			and (other.root.Position - monster.root.Position).Magnitude <= radius
		then
			ThreatTable.add(other.threat, player.UserId, encounters.spawn.aggroThreat)
			if other.hidden then
				setHidden(other, false)
			end
		end
	end
end

-- Spieler wird Ziel des Gegners (Schaden, Nähe, Spott). amount = Bedrohung (Schaden x perDamage).
local function engage(monster: Monster, player: Player, amount: number)
	local wasEmpty = ThreatTable.isEmpty(monster.threat)
	ThreatTable.add(monster.threat, player.UserId, amount)
	if monster.hidden then
		setHidden(monster, false)
	end
	if wasEmpty then
		callGroup(monster, player)
	end
end

-- Spieler aus allen Tabellen entfernen (Tod, Verlassen des Servers).
local function forgetPlayer(player: Player)
	for _, monster in monstersById do
		ThreatTable.remove(monster.threat, player.UserId)
	end
end

-- Statuswirkungen auf Spieler ---------------------------------------------------------------------

function CombatService.applyPlayerSlow(player: Player, factor: number, seconds: number): ()
	local now = os.clock()
	local current = playerSlow[player]
	if current and current.untilAt > now then
		current.factor = math.max(current.factor, factor)
		current.untilAt = math.max(current.untilAt, now + seconds)
	else
		playerSlow[player] = { factor = factor, untilAt = now + seconds }
	end
end

function CombatService.applyHealCurse(player: Player, factor: number, seconds: number): ()
	local now = os.clock()
	local current = healCurse[player]
	if current and current.untilAt > now then
		current.factor = math.min(current.factor, factor)
		current.untilAt = math.max(current.untilAt, now + seconds)
	else
		healCurse[player] = { factor = factor, untilAt = now + seconds }
	end
end

local function applyPlayerStatuses(player: Player, now: number)
	local _, _, humanoid = avatarOf(player)
	if humanoid == nil then
		return
	end
	local base = baseWalkSpeed[player]
	if base == nil then
		base = humanoid.WalkSpeed
		baseWalkSpeed[player] = base
	end
	local slow = playerSlow[player]
	local store = playerStatus[player]
	local speed = base * (1 + (if store then StatusRules.get(store, "haste", now) else 0))
	if slow and slow.untilAt > now then
		speed *= 1 - slow.factor
	end
	if humanoid.WalkSpeed ~= speed then
		humanoid.WalkSpeed = speed
	end
end

-- Regeneration statt Roblox-Standardheilung (RegenRules).
local function regenPlayer(player: Player, now: number)
	local _, _, humanoid = avatarOf(player)
	local from = lastRegenAt[player] or now
	lastRegenAt[player] = now
	if humanoid == nil or humanoid.Health >= humanoid.MaxHealth then
		return
	end
	local amount = RegenRules.amount(
		getRegen(),
		humanoid.MaxHealth,
		lastCombatAt[player],
		from,
		now,
		CombatService.healingFactor(player)
	)
	if amount > 0 then
		humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	end
end

-- Schaden an Spielern ------------------------------------------------------------------------------

-- Erlittene Treffer zählen für das Passiv Wutstau, solange der Kampf läuft; nach dem Kampf beginnt die Zählung
-- neu. Aufruf vor markCombat("damageTaken"), damit ein neuer Kampf bei 0 beginnt.
local function recordHitTaken(player: Player)
	local count = if CombatService.inCombat(player) then (hitsTaken[player] or 0) else 0
	hitsTaken[player] = count + 1
end

local function currentHitsTaken(player: Player): number
	if not CombatService.inCombat(player) then
		return 0
	end
	return hitsTaken[player] or 0
end

-- Schaden eines Gegners an einem Spieler: weaponDamage = Rohschaden W. guaranteed: Treffer immer, nie Krit
-- (angekündigte Fähigkeiten). Rückgabe: tatsächlicher Schaden (nach Rüstung, Schild, Haltung).
function CombatService.hurtPlayerFrom(
	sourceId: number,
	level: number,
	player: Player,
	weaponDamage: number,
	guaranteed: boolean
): number
	local character = CharacterService.get(player)
	local _, root, humanoid = avatarOf(player)
	if character == nil or root == nil or humanoid == nil then
		return 0
	end
	syncPlayer(player)
	local now = os.clock()
	local derived = getRules().derived
	-- Schwächungen des Gegners (Skills wie Misston, Verwirrspiel): weniger Schaden, Angriff verfehlt.
	local sourceStore = monsterStatus[sourceId]
	local blind = if sourceStore then StatusRules.get(sourceStore, "blind", now) else 0
	if blind > 0 and random:NextNumber() < blind then
		emit("AttackMissed", { player = player, sourceId = sourceId, position = root.Position })
		return 0
	end
	local attacker = CombatRules.monsterAttacker(derived, getCombat(), level, false)
	attacker.weaponDamage = weaponDamage
	local rolls: CombatRules.Rolls = { hit = random:NextNumber(), crit = random:NextNumber() }
	if guaranteed then
		rolls = { hit = 0, crit = 1 }
	end
	local gear = CharacterService.gear(player)
	local result = CombatRules.resolveHit(
		derived,
		attacker,
		CombatRules.playerDefender(
			getRules(),
			character,
			CharacterService.classProfile(player),
			gear
		),
		rolls,
		nil
	)
	local store = playerStore(player)
	result = CombatRules.scaleDamage(
		result,
		(if sourceStore then StatusRules.outgoingMultiplier(sourceStore, now) else 1)
			* StatusRules.incomingMultiplier(store, now)
			* (1 - (if gear then gear.damageTakenReduction else 0))
	)
	local damage = result.damage
	if damage > 0 then
		-- Schaden vor Schild und Haltung (Wut-Zuwachs des Getroffenen, T-0041).
		emit("PlayerStruck", { player = player, amount = damage, sourceId = sourceId })
	end
	local provider = modifiers
	if provider then
		damage = provider.absorb(player, damage, sourceId)
	end
	-- Schutz vor dem tödlichen Treffer (Skill „Letzter Segen“): bleibt 1 LP, der Schutz ist verbraucht.
	local survived: boolean
	damage, survived = StatusRules.surviveLethal(store, now, damage, humanoid.Health)
	if survived then
		emit("WardTriggered", { player = player, position = root.Position })
	end
	if damage <= 0 then
		return 0
	end
	recordHitTaken(player)
	humanoid:TakeDamage(damage)
	CombatService.markCombat(player, "damageTaken")
	emit("PlayerHurt", {
		player = player,
		amount = damage,
		outcome = result.outcome,
		sourceId = sourceId,
		position = root.Position,
	})
	feedback(player, "PlayerHurt", 0, damage, result.outcome)
	return damage
end

function CombatService.hurtPlayer(
	monster: Monster,
	player: Player,
	weaponDamage: number,
	guaranteed: boolean
): number
	return CombatService.hurtPlayerFrom(monster.id, monster.level, player, weaponDamage, guaranteed)
end

-- Treffer auf Gegner --------------------------------------------------------------------------------

local function releaseMonster(monster: Monster)
	monsterStatus[monster.id] = nil
	taunts[monster.id] = nil
	MonsterAbilities.cancel(monster)
	monster.alive = false
	monstersById[monster.id] = nil
end

local function killMonster(monster: Monster, killer: Player?)
	if not monster.alive then
		return
	end
	local position = monster.root.Position
	releaseMonster(monster)
	emit("TargetDied", {
		targetId = monster.id,
		player = killer,
		position = position,
		level = monster.level,
		elite = monster.elite,
		boss = monster.boss,
		monsterId = monster.def.id,
	})
	if killer then
		feedback(killer, "TargetDied", monster.id, 0, "")
		local character = CharacterService.get(killer)
		if character and monster.spec.grantsXp ~= false then
			local xp = CombatRules.monsterXp(
				getRules().progression,
				getCombat(),
				character.level,
				monster.level,
				monster.elite,
				monster.def.xpFactor,
				monster.layer
			)
			local filter = xpFilter
			if filter then
				xp = filter(killer, xp)
			end
			local result = CharacterService.grantXp(killer, xp)
			if result and result.levelsGained > 0 then
				healFull(killer)
				emit("LevelUp", { player = killer, level = result.character.level })
			end
		end
	end
	if not MonsterView.toCorpse(monster) then
		monster.model:Destroy()
	end
	local onDied = monster.spec.onDied
	if onDied then
		onDied({
			id = monster.id,
			def = monster.def,
			level = monster.level,
			position = position,
			killer = killer,
			groupId = monster.groupId,
			boss = monster.boss,
		})
	end
end

-- Flucht bei wenig LP (Dornenhase): einmal, danach läuft der Gegner fleeSeconds weg.
local function checkFlee(monster: Monster, now: number)
	local flee = ForestRules.abilityOfKind(monster.def, "flee")
	if
		flee == nil
		or monster.fledOnce
		or monster.hp <= 0
		or monster.hp / monster.maxHp >= flee.belowLpFraction
	then
		return
	end
	monster.fledOnce = true
	monster.fleeUntil = now + flee.fleeSeconds
	MonsterAbilities.cancel(monster)
end

local function damageMonster(monster: Monster, damage: number, attacker: Player)
	local now = os.clock()
	local applied = damage
	local bossHooks = monster.spec.boss
	if bossHooks then
		local newHp: number
		newHp, applied = bossHooks.applyDamage(monster.hp, damage, attacker, now)
		monster.hp = newHp
		if applied <= 0 then
			emit("Immune", { player = attacker, targetId = monster.id })
			feedback(attacker, "Immune", monster.id, 0, "")
		end
	else
		if monster.shieldUntil > now and monster.shieldHp > 0 then
			local absorbed = math.min(monster.shieldHp, damage)
			monster.shieldHp -= absorbed
			applied = damage - absorbed
		end
		monster.hp = math.max(0, monster.hp - applied)
	end
	engage(monster, attacker, damage * getThreat().perDamage)
	updateBar(monster)
	if bossHooks then
		bossHooks.onDamaged(applied, attacker)
	end
	if monster.hp <= 0 then
		killMonster(monster, attacker)
	else
		checkFlee(monster, now)
	end
end

local function engagementOf(monster: Monster, player: Player): Engagement
	return {
		id = monster.id,
		level = monster.level,
		elite = monster.elite,
		boss = monster.boss,
		canAttack = monster.def.attackIntervalSeconds > 0 and monster.def.damageFactor > 0,
		state = monster.state,
		threatOnPlayer = ThreatTable.get(monster.threat, player.UserId) > 0,
	}
end

-- Zustand eines lebenden Gegners für die Rang-XP (nil, wenn er nicht (mehr) lebt).
function CombatService.engagement(id: number, player: Player): Engagement?
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return nil
	end
	return engagementOf(monster, player)
end

-- Zusätzlicher Schaden durch Markierung („erleidet +x % Schaden von allen“).
local function markMultiplier(monster: Monster, now: number): number
	if monster.markUntil > now then
		return 1 + monster.markBonus
	end
	return 1
end

-- Ein Treffer eines Spielers auf einen Gegner: Wurf, Schaden (Skillfaktor, Buffs, Markierung), Hooks,
-- Feedback, Abzug. Gemeinsam für Basisangriff und Skills.
local function dealHit(
	player: Player,
	character: CharacterRules.CharacterData,
	monster: Monster,
	skillFactor: number,
	options: HitOptions?
): CombatRules.HitResult
	local opts: HitOptions = options or {}
	local derived = getRules().derived
	local now = os.clock()
	local profile = CharacterService.classProfile(player)
	local store = playerStore(player)
	local gear = CharacterService.gear(player)
	local attacker = CombatRules.playerAttacker(getRules(), getCombat(), character, profile, gear)
	if opts.attribute then
		local summary = CharacterRules.summary(getRules(), character, nil, profile)
		attacker.attribute = summary.attributes[opts.attribute] or attacker.attribute
	end
	attacker.critChance = math.min(
		1,
		attacker.critChance + StatusRules.get(store, "critBonus", now) + (opts.critAdd or 0)
	)
	local rolls: CombatRules.Rolls = { hit = random:NextNumber(), crit = random:NextNumber() }
	if opts.guaranteedHit then
		rolls = { hit = 0, crit = 1 }
	end
	local m = getCombat().monster
	local defender: CombatRules.Defender = {
		level = monster.level,
		evasion = DerivedStats.evasion(derived, monster.level, m.dexterity, 0),
		armor = ForestRules.armorAt(monster.def, monster.level),
	}
	local result = CombatRules.resolveHit(derived, attacker, defender, rolls, skillFactor)
	local multiplier = (opts.multiplier or 1) * markMultiplier(monster, now)
	local provider = modifiers
	if provider then
		multiplier *= provider.outgoingMultiplier(player)
	end
	multiplier *= StatusRules.outgoingMultiplier(store, now) -- Schwäche
	multiplier *= 1 + (if gear then gear.damageDealt else 0)
	-- Passive der Hauptklasse (Wutstau, Schlagserie, Schwerer Bolzen, Hinterhalt); Diener und Fallen nutzen sie nicht.
	local passive: ClassBonus.AttackModifiers? = nil
	local wasHidden = StatusRules.isActive(store, "hidden", now)
	if profile and not opts.indirect then
		passive = ClassBonus.attackModifiers(profile.passives, {
			hitsTaken = currentHitsTaken(player),
			basicIndex = opts.basicIndex,
			hidden = wasHidden,
			target = if monster.boss then "boss" elseif monster.elite then "elite" else "normal",
		})
		multiplier *= passive.multiplier
	end
	result = CombatRules.scaleDamage(result, multiplier)
	if wasHidden and not opts.indirect then
		-- Ein Angriff beendet das Verborgensein.
		StatusRules.remove(store, "hidden")
		setHiddenAttribute(player, false)
		emit("HiddenEnded", { player = player, reason = "attack" })
	end
	CombatService.markCombat(player, "damageDealt")
	emit("HitLanded", {
		player = player,
		targetId = monster.id,
		amount = result.damage,
		outcome = result.outcome,
		position = monster.root.Position,
		skillId = opts.skillId,
	})
	feedback(player, "HitLanded", monster.id, result.damage, result.outcome)
	damageMonster(monster, result.damage, player)
	local onResolved = opts.onResolved
	if onResolved then
		local ok, err = pcall(onResolved, {
			damage = result.damage,
			outcome = result.outcome,
			engagement = engagementOf(monster, player),
		})
		if not ok then
			warn(string.format("%s onResolved: %s", LOG_PREFIX, tostring(err)))
		end
	end
	-- Lebensraub (Raserei): Anteil des verursachten Schadens kommt als Heilung zurück.
	local steal = if opts.indirect
		then 0
		else StatusRules.get(store, "lifesteal", now) + (if gear then gear.lifesteal else 0)
	if steal > 0 then
		local _, _, humanoid = avatarOf(player)
		if humanoid then
			local amount =
				math.floor(result.damage * steal * CombatService.healingFactor(player) + 0.5)
			if amount > 0 then
				humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
				emit("Lifesteal", { player = player, amount = amount, targetId = monster.id })
			end
		end
	end
	-- Rückstoß des Passivs Schwerer Bolzen (Elite zur Hälfte, Bosse gar nicht: schon eingerechnet).
	if passive and passive.knockbackStuds > 0 and monster.alive then
		local _, root = avatarOf(player)
		if root then
			CombatService.push(
				monster.id,
				monster.root.Position - root.Position,
				passive.knockbackStuds
			)
		end
	end
	return result
end

local function canHit(monster: Monster, player: Player): boolean
	if monster.evading then
		return false
	end
	local bossHooks = monster.spec.boss
	return bossHooks == nil or bossHooks.canBeHitBy(player)
end

-- Verarbeitet die Absicht „Basisangriff auf Ziel“. Alles Wichtige entscheidet der Server.
local function onAttackIntent(player: Player, ...: any)
	local targetId: number = ...
	local now = os.clock()
	local character = CharacterService.get(player)
	if character == nil then
		return
	end
	syncPlayer(player)
	local _, root, humanoid = avatarOf(player)
	local monster = monstersById[targetId]
	local _, range = CombatRules.playerAttacker(
		getRules(),
		getCombat(),
		character,
		CharacterService.classProfile(player)
	)

	local distance: number? = nil
	if monster and monster.alive and root then
		distance = math.max(
			0,
			(root.Position - monster.root.Position).Magnitude - getCombat().monster.bodyRadius
		)
	end
	local provider = modifiers
	local cooldownFactor = if provider then 1 / (1 + provider.attackSpeedBonus(player)) else 1
	local ok, code = CombatRules.checkAttack(getCombat(), {
		attackerAlive = humanoid ~= nil,
		targetExists = monster ~= nil,
		targetAlive = monster ~= nil and monster.alive,
		distance = distance,
		range = range,
		now = now,
		lastAttackAt = lastAttackAt[player],
		cooldownFactor = cooldownFactor,
		lineOfSight = function(): boolean
			return root ~= nil
				and monster ~= nil
				and hasLineOfSight(root.Position, monster.root.Position)
		end,
	})
	if ok and monster and not canHit(monster, player) then
		ok, code = false, "blocked"
	end
	if not ok or monster == nil then
		if code ~= "cooldown" then
			emit("AttackRejected", { player = player, targetId = targetId, outcome = code })
			feedback(player, "AttackRejected", targetId, 0, code)
		end
		return
	end

	lastAttackAt[player] = now
	local index = (basicCount[player] or 0) + 1
	basicCount[player] = index
	dealHit(player, character, monster, getCombat().basicAttack.skillFactor, { basicIndex = index })
end

-- Schnittstelle für Skills ------------------------------------------------------------------------

-- Setzt die Zusatzwerte aus Skills (einmal, vom SkillService).
function CombatService.setModifiers(provider: Modifiers): ()
	modifiers = provider
end

-- Filter für Erfahrung aus Kills (DeathService: Schuld abarbeiten). Einmal setzen.
function CombatService.setXpFilter(filter: (player: Player, xp: number) -> number): ()
	xpFilter = filter
end

-- Lebender Gegner mit dieser Id oder nil.
function CombatService.getMonster(id: number): MonsterInfo?
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return nil
	end
	return toInfo(monster)
end

-- Alle lebenden Gegner, deren Körper innerhalb von maxDistance (waagerecht, Mittelpunkt plus Körperradius)
-- um position liegt, nach Id sortiert. Die genaue Form (Kreis, Linie, Kegel) prüft der Aufrufer.
function CombatService.monstersWithin(position: Vector3, maxDistance: number): { MonsterInfo }
	local list: { MonsterInfo } = {}
	local radius = getCombat().monster.bodyRadius
	for _, monster in monstersById do
		if monster.alive then
			local delta = monster.root.Position - position
			if Vector3.new(delta.X, 0, delta.Z).Magnitude <= maxDistance + radius then
				table.insert(list, toInfo(monster))
			end
		end
	end
	table.sort(list, function(a: MonsterInfo, b: MonsterInfo): boolean
		return a.id < b.id
	end)
	return list
end

-- Treffer eines Skills auf einen Gegner (Schaden mit skillFactor). nil, wenn Ziel oder Charakter fehlen
-- (oder der Boss den Spieler nicht annimmt).
function CombatService.hitMonster(
	player: Player,
	id: number,
	skillFactor: number,
	options: HitOptions?
): CombatRules.HitResult?
	local monster = monstersById[id]
	local character = CharacterService.get(player)
	if monster == nil or not monster.alive or character == nil or not canHit(monster, player) then
		return nil
	end
	return dealHit(player, character, monster, skillFactor, options)
end

-- Tempo des Gegners nach Festhalten und Verlangsamung.
local function updateSpeed(monster: Monster, now: number)
	local speed = monster.def.moveSpeed * MonsterMovement.speedFactor(monster)
	if monster.rootUntil > now then
		speed = 0
	elseif monster.slowUntil > now then
		speed *= 1 - monster.slowFactor
	end
	if monster.humanoid.WalkSpeed ~= speed then
		monster.humanoid.WalkSpeed = speed
	end
end

-- Statuswirkung auf einen Gegner. kind: "slow" (amount = Anteil 0..1), "root" (amount ignoriert),
-- "mark" (amount = Zusatzschaden-Anteil). seconds ist die schon nach Elite/Boss-Regeln angepasste Dauer.
-- Bosse: Festhalten und Betäuben wirken nicht, Verlangsamung nur zum Anteil control.slowFactor.
-- Rückgabe: false bei unbekanntem Ziel oder kind.
function CombatService.applyStatus(
	id: number,
	kind: string,
	amount: number,
	seconds: number
): boolean
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return false
	end
	local now = os.clock()
	if kind == "slow" then
		local strength = amount
		if monster.boss then
			strength *= bossSlowMultiplier
		end
		if monster.slowUntil > now then
			monster.slowFactor = math.max(monster.slowFactor, strength)
		else
			monster.slowFactor = strength
		end
		monster.slowUntil = math.max(monster.slowUntil, now + seconds)
	elseif kind == "root" then
		if monster.boss then
			emit("Immune", { targetId = id })
			return true
		end
		monster.rootUntil = math.max(monster.rootUntil, now + seconds)
	elseif kind == "mark" then
		monster.markBonus = amount
		monster.markUntil = now + seconds
	else
		return false
	end
	updateSpeed(monster, now)
	return true
end

-- Stößt einen Gegner waagerecht um studs von der Richtung weg (an Wänden gekürzt). Bosse bleiben stehen.
function CombatService.push(id: number, direction: Vector3, studs: number): ()
	local monster = monstersById[id]
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if
		monster == nil
		or not monster.alive
		or monster.boss
		or studs <= 0
		or flat.Magnitude < 1e-6
	then
		return
	end
	local unit = flat.Unit
	local radius = getCombat().monster.bodyRadius
	local level = levelFolder()
	local distance = studs
	if level then
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { level }
		local hit = Workspace:Raycast(monster.root.Position, unit * (studs + radius), params)
		if hit then
			distance = math.max(0, hit.Distance - radius)
		end
	end
	monster.model:PivotTo(monster.model:GetPivot() + unit * distance)
end

-- Freie Sicht zwischen zwei Punkten (Level-Wände).
function CombatService.lineOfSight(from: Vector3, to: Vector3): boolean
	return hasLineOfSight(from, to)
end

-- Abstand zur ersten Level-Wand auf einem Strahl; nil, wenn frei (oder kein Level).
function CombatService.wallDistance(origin: Vector3, direction: Vector3, length: number): number?
	local level = levelFolder()
	if level == nil or direction.Magnitude < 1e-6 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { level }
	local hit = Workspace:Raycast(origin, direction.Unit * length, params)
	return if hit then hit.Distance else nil
end

-- Unterbricht einen Zauber (Fußtritt). Wirkung entfällt, Fähigkeit ist interruptLockSeconds gesperrt;
-- Elite und Bosse sind nicht unterbrechbar. by: Spieler für die Rückmeldung (optional).
function CombatService.interrupt(id: number, by: Player?): boolean
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return false
	end
	local abilityId =
		MonsterAbilities.interrupt(monster, getCombat().monster.interruptLockSeconds, os.clock())
	if abilityId == nil then
		return false
	end
	emit("Interrupted", { player = by, targetId = id, abilityId = abilityId })
	if by then
		feedback(by, "Interrupted", id, 0, abilityId)
	end
	return true
end

-- Spott: Der Spotter bekommt die höchste Bedrohung und ist sofort Ziel (Spott-Skills, noch nicht angeschlossen).
function CombatService.taunt(player: Player, id: number): boolean
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return false
	end
	local wasEmpty = ThreatTable.isEmpty(monster.threat)
	ThreatTable.taunt(monster.threat, player.UserId, encounters.spawn.aggroThreat)
	if monster.hidden then
		setHidden(monster, false)
	end
	if wasEmpty then
		callGroup(monster, player)
	end
	return true
end

-- Spott mit Dauer: Der Spotter bleibt für `seconds` das Ziel des Gegners (die Bedrohung wird gehalten), danach
-- gilt wieder die Aggro-Tabelle. Bosse nehmen die Dauer schon gekürzt entgegen (StatusRules.tauntSeconds).
function CombatService.tauntFor(player: Player, id: number, seconds: number): boolean
	if seconds <= 0 or not CombatService.taunt(player, id) then
		return false
	end
	taunts[id] = { userId = player.UserId, untilAt = os.clock() + seconds }
	return true
end

-- Statuswirkungen auf Spieler (Skills und Gegnerfähigkeiten) -------------------------------------------------

-- Setzt eine Statuswirkung auf einen Spieler. kind: StatusRules.PLAYER_KINDS (lifesteal, critBonus, haste, weaken,
-- vulnerable, hidden, ward); value: Stärke 0..1 (hidden/ward: 1); die stärkere Wirkung gewinnt, die Dauer
-- wird verlängert. Rückgabe: false bei unbekannter Art oder ungültigen Werten.
function CombatService.applyPlayerStatus(
	player: Player,
	kind: string,
	value: number,
	seconds: number
): boolean
	if StatusRules.PLAYER_KINDS[kind] == nil then
		return false
	end
	local applied = StatusRules.apply(playerStore(player), kind, value, seconds, os.clock())
	if applied and kind == "hidden" then
		setHiddenAttribute(player, true)
	end
	return applied
end

-- Stärke einer Statuswirkung auf dem Spieler (0 = keine).
function CombatService.playerStatus(player: Player, kind: string): number
	local store = playerStatus[player]
	return if store then StatusRules.get(store, kind, os.clock()) else 0
end

function CombatService.clearPlayerStatus(player: Player, kind: string): ()
	local store = playerStatus[player]
	if store then
		StatusRules.remove(store, kind)
	end
	if kind == "hidden" then
		setHiddenAttribute(player, false)
	end
end

-- Reinigung: entfernt Schwäche, Verwundbarkeit, Verlangsamung und Heilfluch. Rückgabe: Zahl der aktiven Wirkungen.
function CombatService.cleansePlayer(player: Player): number
	local now = os.clock()
	local removed = StatusRules.cleanse(playerStore(player), now)
	local slow = playerSlow[player]
	if slow and slow.untilAt > now then
		removed += 1
	end
	playerSlow[player] = nil
	local curse = healCurse[player]
	if curse and curse.untilAt > now then
		removed += 1
	end
	healCurse[player] = nil
	if removed > 0 then
		emit("Cleansed", { player = player, removed = removed })
	end
	return removed
end

function CombatService.isHidden(player: Player): boolean
	return isHiddenPlayer(player)
end

-- Verbergen: Gegner nehmen den Spieler nicht wahr, bis er angreift oder die Zeit abläuft. dropsAggro: der Spieler
-- verschwindet sofort aus allen Bedrohungstabellen.
function CombatService.hidePlayer(player: Player, seconds: number, dropsAggro: boolean): boolean
	if not CombatService.applyPlayerStatus(player, "hidden", 1, seconds) then
		return false
	end
	if dropsAggro then
		forgetPlayer(player)
	end
	emit("Hidden", { player = player, seconds = seconds, dropsAggro = dropsAggro })
	return true
end

-- Statuswirkung auf einen Gegner: kind "weaken" (Schaden −value), "attackSlow" (Angriffspause +value) oder
-- "blind" (Angriffe verfehlen mit Wahrscheinlichkeit value). Die Bossregel (geringere Stärke) wendet der
-- Aufrufer an (StatusRules.debuffValue). Rückgabe: false bei unbekanntem Ziel oder Art.
function CombatService.applyMonsterStatus(
	id: number,
	kind: string,
	value: number,
	seconds: number
): boolean
	local monster = monstersById[id]
	if monster == nil or not monster.alive or StatusRules.MONSTER_KINDS[kind] == nil then
		return false
	end
	local applied =
		StatusRules.apply(monsterStore(id), kind, math.min(1, value), seconds, os.clock())
	if applied then
		emit("MonsterWeakened", { targetId = id, kind = kind, value = value, seconds = seconds })
	end
	return applied
end

-- Stärke einer Statuswirkung auf dem Gegner (0 = keine).
function CombatService.monsterStatus(id: number, kind: string): number
	local store = monsterStatus[id]
	return if store then StatusRules.get(store, kind, os.clock()) else 0
end

-- Aufdecken (Spurenblick): markiert alle Gegner im Umkreis für `seconds` am Modell (Attribut RevealedUntil =
-- Serverzeit des Endes, plus Umriss als Platzhalter für Art/UI). Rückgabe: die aufgedeckten Gegner.
function CombatService.revealWithin(
	player: Player,
	center: Vector3,
	radius: number,
	seconds: number
): { MonsterInfo }
	local list = CombatService.monstersWithin(center, radius)
	local untilAt = Workspace:GetServerTimeNow() + seconds
	for _, info in list do
		local monster = monstersById[info.id]
		if monster and monster.alive then
			monster.model:SetAttribute(REVEAL_ATTRIBUTE, untilAt)
			if monster.model:FindFirstChild(REVEAL_HIGHLIGHT_NAME) == nil then
				local highlight = Instance.new("Highlight")
				highlight.Name = REVEAL_HIGHLIGHT_NAME
				highlight.FillTransparency = 1
				highlight.OutlineColor = REVEAL_COLOR
				highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				highlight.Parent = monster.model
			end
			local model = monster.model
			task.delay(seconds, function()
				local stillUntil = model:GetAttribute(REVEAL_ATTRIBUTE)
				if
					model.Parent ~= nil
					and type(stillUntil) == "number"
					and stillUntil <= Workspace:GetServerTimeNow() + 0.05
				then
					local existing = model:FindFirstChild(REVEAL_HIGHLIGHT_NAME)
					if existing then
						existing:Destroy()
					end
					model:SetAttribute(REVEAL_ATTRIBUTE, nil)
				end
			end)
		end
	end
	emit("Revealed", { player = player, position = center, count = #list, seconds = seconds })
	return list
end

-- Heilung eines Spielers auf einen Verbündeten erzeugt Bedrohung (perHealing) bei allen Gegnern seiner Ebene,
-- die schon im Kampf sind (Heilung auf sich selbst zählt nicht: das prüft der Aufrufer).
function CombatService.addHealingThreat(healer: Player, amount: number): ()
	local layer = LayerWorld.layerOfPlayer(healer)
	for _, monster in monstersById do
		if monster.alive and monster.layer == layer and not ThreatTable.isEmpty(monster.threat) then
			ThreatTable.addHealing(monster.threat, getThreat(), healer.UserId, amount)
		end
	end
end

-- Lebender Gegner heilt (Sporling, Rückkehr): nicht über die max. LP.
local function healMonster(monster: Monster, amount: number)
	monster.hp = math.min(monster.maxHp, monster.hp + amount)
	updateBar(monster)
end

-- Spawn und Zustand für SpawnService und BossService -------------------------------------------------

-- Erzeugt einen Gegner. Rückgabe: Id oder nil, wenn der Dienst noch nicht bereit ist.
function CombatService.spawnMonster(spec: Spawn): number?
	local folder = monsterFolder
	if folder == nil then
		return nil
	end
	local combatRules = getCombat()
	local id = nextId
	nextId += 1
	local model, root, humanoid, fill, view = buildModel(spec, id)
	MonsterMovement.setup(humanoid, spec.boss ~= nil)
	local home = Vector3.new(
		spec.position.X,
		groundHeight(spec.position.X, spec.position.Z) + root.Size.Y / 2,
		spec.position.Z
	)
	model:PivotTo(CFrame.new(home))
	local def = spec.def
	local maxHp = spec.maxHp or ForestRules.maxHp(getRules().derived, def, spec.level)
	local now = os.clock()
	local hasAmbush = ForestRules.abilityOfKind(def, "ambush") ~= nil
	local monster: Monster = {
		id = id,
		spec = spec,
		layer = LayerWorld.layerAt(home) or LayerWorld.startLayer(),
		def = def,
		model = model,
		root = root,
		humanoid = humanoid,
		barFill = fill,
		view = view,
		level = spec.level,
		elite = def.elite,
		boss = spec.boss ~= nil,
		hp = maxHp,
		maxHp = maxHp,
		home = home,
		state = "idle",
		ai = {
			aggroRange = def.aggroRange,
			attackRange = def.attackRange,
			leashDistance = def.leashDistance,
			attackIntervalSeconds = def.attackIntervalSeconds,
			returnReachedDistance = combatRules.monster.returnReachedDistance,
		},
		threat = ThreatTable.new(),
		lastStrikeAt = nil,
		alive = true,
		groupId = spec.groupId,
		slowFactor = 0,
		slowUntil = 0,
		rootUntil = 0,
		markBonus = 0,
		markUntil = 0,
		abilityStates = MonsterAbilities.newStates(def, now),
		cast = nil,
		castAbility = nil,
		castPosition = nil,
		castDirection = nil,
		castTarget = nil,
		cancelTelegraph = nil,
		busyUntil = 0,
		hidden = false,
		ambushArmed = hasAmbush and spec.hidden == true,
		fledOnce = false,
		fleeUntil = 0,
		shieldHp = 0,
		shieldUntil = 0,
		nav = PathRules.newState(),
		roam = RoamRules.newState(),
		roamTarget = nil,
		evading = false,
		gaveUpUserId = nil,
		gaveUpUntil = 0,
	}
	monstersById[id] = monster
	MonsterMovement.watch(monster)
	model.Parent = folder
	-- Der Server rechnet die Physik des Gegners selbst (kein Client-Besitzer).
	root:SetNetworkOwner(nil)
	if hasAmbush and spec.hidden == true then
		setHidden(monster, true)
	end
	return id
end

-- Entfernt einen Gegner ohne Tod, Erfahrung, Hooks und Respawn (Aufräumen: Boss-Adds, Neustart des Kampfes).
function CombatService.despawn(id: number): ()
	local monster = monstersById[id]
	if monster == nil then
		return
	end
	releaseMonster(monster)
	monster.model:Destroy()
end

function CombatService.monsterState(id: number): MonsterState?
	local monster = monstersById[id]
	if monster == nil or not monster.alive then
		return nil
	end
	local targetId = ThreatTable.target(
		monster.threat,
		getThreat(),
		function(userId: number): boolean
			local player = playerOf(userId)
			return player ~= nil and avatarOf(player) ~= nil
		end
	)
	return {
		id = monster.id,
		position = monster.root.Position,
		hp = monster.hp,
		maxHp = monster.maxHp,
		alive = true,
		level = monster.level,
		targetUserId = targetId,
	}
end

-- Neue Maximal-LP (Boss-Neuskalierung): der Anteil der LP bleibt gleich.
function CombatService.setMaxHp(id: number, maxHp: number): ()
	local monster = monstersById[id]
	if monster == nil or maxHp <= 0 then
		return
	end
	local fraction = monster.hp / monster.maxHp
	monster.maxHp = maxHp
	monster.hp = math.max(1, math.floor(maxHp * fraction + 0.5))
	updateBar(monster)
end

-- Setzt die LP eines Gegners auf den Anteil fraction (Boss nach gescheitertem Kampf: voll).
function CombatService.setHpFraction(id: number, fraction: number): ()
	local monster = monstersById[id]
	if monster == nil then
		return
	end
	monster.hp = math.max(1, math.floor(monster.maxHp * math.clamp(fraction, 0, 1) + 0.5))
	updateBar(monster)
end

function CombatService.healMonster(id: number, amount: number): ()
	local monster = monstersById[id]
	if monster and monster.alive then
		healMonster(monster, amount)
	end
end

-- Bewegt einen Gegner zu einem Punkt (Boss-KI).
function CombatService.moveMonster(id: number, point: Vector3): ()
	local monster = monstersById[id]
	if monster and monster.alive then
		monster.humanoid:MoveTo(point)
	end
end

-- Setzt die Bedrohungstabelle eines Gegners zurück (Boss-Neustart).
function CombatService.resetThreat(id: number): ()
	local monster = monstersById[id]
	if monster then
		ThreatTable.reset(monster.threat)
	end
end

-- Gibt allen genannten Spielern Bedrohung beim Gegner (Adds der Brutwelle greifen die Teilnehmer an).
function CombatService.addThreat(id: number, player: Player, amount: number): ()
	local monster = monstersById[id]
	if monster and monster.alive then
		engage(monster, player, amount)
	end
end

-- Ein Attribut am Modell des Gegners setzen (Phase, Unverwundbar, Rindenhaut: für Art und UI).
function CombatService.setModelAttribute(id: number, name: string, value: any): ()
	local monster = monstersById[id]
	if monster then
		monster.model:SetAttribute(name, value)
	end
end

-- Boss-Fähigkeit trifft in `seconds` (nur Darstellung, MonsterView). onlyIfIdle: nicht, wenn schon ein Schlag läuft.
function CombatService.announceAttack(id: number, seconds: number, onlyIfIdle: boolean): ()
	local monster = monstersById[id]
	if monster and not (onlyIfIdle and MonsterView.isAttacking(monster)) then
		MonsterView.announce(monster, seconds)
	end
end

-- Angekündigter Schlag des Bosses fällt aus (Phasenwechsel, Neustart).
function CombatService.cancelAttack(id: number): ()
	local monster = monstersById[id]
	if monster then
		MonsterView.cancelAttack(monster)
	end
end

-- Wen der Boss ansieht (nur Darstellung); nil = niemanden.
function CombatService.setLookTarget(id: number, userId: number?): ()
	local monster = monstersById[id]
	if monster then
		MonsterView.setTarget(monster, userId)
	end
end

-- Meldet ein Ereignis an die Hooks (BossService: LevelUp nach Boss-Erfahrung).
function CombatService.notify(eventName: string, data: { [string]: any }): ()
	emit(eventName, data)
end

-- Bodenhöhe (Level) an einem Punkt; 0 ohne Level.
function CombatService.groundHeight(x: number, z: number): number
	return groundHeight(x, z)
end

function CombatService.playersWithin(center: Vector3, radius: number): { Player }
	return playersWithin(center, radius)
end

-- Gegner-KI -----------------------------------------------------------------------------------------

-- Ankunftspunkte der Ebene (Start, Rückkehrpunkt, Eingänge): dort greift kein Gegner an (T-0062).
local function sanctuariesOf(layer: number): { Vector3 }
	local cached = sanctuaries[layer]
	if cached then
		return cached
	end
	local points: { Vector3 } = {}
	if not LayerWorld.isDevelopment() then
		local destinations: { LayerWorld.Destination } =
			{ "start", "returnPoint", "exitDown", "exitUp" }
		for _, destination in destinations do
			local spot = LayerWorld.arrival(layer, destination)
			if spot then
				table.insert(points, spot.Position)
			end
		end
	end
	sanctuaries[layer] = points
	return points
end

local function inSanctuary(layer: number, position: Vector3): boolean
	return SanctuaryRules.contains(
		sanctuariesOf(layer),
		position,
		encounters.movement.sanctuaryRadiusStuds
	)
end

-- Nächster lebender Spieler mit Charakter im Umkreis; nil wenn keiner.
local function nearestPlayer(monster: Monster, within: number): Player?
	local best: Player? = nil
	local bestDistance = within
	local radius = getCombat().monster.bodyRadius
	for _, player in Players:GetPlayers() do
		local _, root = avatarOf(player)
		if
			root
			and not isHiddenPlayer(player)
			and CharacterService.get(player)
			and not inSanctuary(monster.layer, root.Position)
		then
			local distance = math.max(0, (root.Position - monster.root.Position).Magnitude - radius)
			if distance <= bestDistance then
				best = player
				bestDistance = distance
			end
		end
	end
	return best
end

local function resetMonster(monster: Monster)
	ThreatTable.reset(monster.threat)
	MonsterAbilities.cancel(monster)
	monster.busyUntil = 0
	MonsterMovement.hold(monster)
end

-- Verfolgung abbrechen (Schutzzone, unerreichbar): heimlaufen, bis dahin nicht treffbar.
local function giveUp(monster: Monster)
	resetMonster(monster)
	monster.state = "return"
	monster.evading = true
end

-- Zu Hause: wieder voll heilen.
local function restore(monster: Monster)
	monster.hp = monster.maxHp
	monster.shieldHp = 0
	monster.evading = false
	updateBar(monster)
end

local function sendHome(monster: Monster)
	resetMonster(monster)
	monster.fleeUntil = 0
	monster.model:PivotTo(CFrame.new(monster.home))
	monster.root.AssemblyLinearVelocity = Vector3.zero
	monster.state = "idle"
	restore(monster)
end

-- Spott hält die Bedrohung des Spotters hoch, solange er wirkt (auch bei Bossen: Dauer schon gekürzt).
local function enforceTaunt(monster: Monster, now: number)
	local taunt = taunts[monster.id]
	if taunt == nil then
		return
	end
	local player = playerOf(taunt.userId)
	if now >= taunt.untilAt or player == nil or avatarOf(player) == nil then
		taunts[monster.id] = nil
		return
	end
	ThreatTable.taunt(monster.threat, taunt.userId, encounters.spawn.aggroThreat)
end

local function stepMonster(monster: Monster, now: number)
	local m = getCombat().monster
	updateSpeed(monster, now)
	enforceTaunt(monster, now)

	local bossHooks = monster.spec.boss
	if bossHooks then
		bossHooks.brain(monster.id, now)
		return
	end

	-- Kein Gegner verlässt seine Ebene oder bleibt unter der Welt liegen.
	if
		LayerWorld.layerAt(monster.root.Position) ~= monster.layer
		or monster.root.Position.Y < monster.home.Y - encounters.movement.fallLimitStuds
	then
		sendHome(monster)
		return
	end

	-- Kampfpartner prüfen: Spieler fort oder tot -> aus der Tabelle; in einer Schutzzone ebenso.
	local shielded = false
	for userId in monster.threat.entries do
		local player = playerOf(userId)
		local root: BasePart? = nil
		if player then
			local _, found = avatarOf(player)
			root = found
		end
		if root == nil then
			ThreatTable.remove(monster.threat, userId)
		elseif inSanctuary(monster.layer, root.Position) then
			ThreatTable.remove(monster.threat, userId)
			shielded = true
		end
	end
	if shielded and ThreatTable.isEmpty(monster.threat) then
		giveUp(monster)
	end

	-- Flucht (Dornenhase): wegrennen, danach teilweise heilen.
	if monster.fleeUntil > 0 then
		if now < monster.fleeUntil then
			MonsterMovement.hold(monster)
			local fleeFrom = nearestPlayer(monster, monster.def.aggroRange * 2)
			local fleeRoot: BasePart? = nil
			if fleeFrom then
				local _, root = avatarOf(fleeFrom)
				fleeRoot = root
			end
			if fleeRoot then
				local away = monster.root.Position - fleeRoot.Position
				local flatAway = Vector3.new(away.X, 0, away.Z)
				if flatAway.Magnitude > 1e-3 then
					monster.humanoid:MoveTo(
						monster.root.Position + flatAway.Unit * encounters.ai.fleeDistanceStuds
					)
				end
			end
			return
		end
		monster.fleeUntil = 0
		local flee = ForestRules.abilityOfKind(monster.def, "flee")
		if flee then
			healMonster(monster, monster.maxHp * flee.healFractionOnReturn)
		end
	end

	if ThreatTable.isEmpty(monster.threat) and monster.state ~= "return" then
		local near = nearestPlayer(monster, monster.def.aggroRange)
		if near then
			engage(monster, near, encounters.spawn.aggroThreat)
		end
	end
	local targetUserId = ThreatTable.target(monster.threat, getThreat(), nil)
	local target = if targetUserId then playerOf(targetUserId) else nil

	local targetDistance: number? = nil
	local targetRoot: BasePart? = nil
	if target then
		local _, root = avatarOf(target)
		targetRoot = root
		if root then
			targetDistance =
				math.max(0, (root.Position - monster.root.Position).Magnitude - m.bodyRadius)
			-- Fernkämpfer brauchen freie Sicht: ohne sie gilt das Ziel als außer Reichweite (Gegner rückt nach).
			if
				monster.def.attackKind ~= "melee"
				and targetDistance <= monster.ai.attackRange
				and not hasLineOfSight(monster.root.Position, root.Position)
			then
				targetDistance = monster.ai.attackRange + 0.01
			end
		end
	end

	monster.ai.attackIntervalSeconds = MonsterAbilities.attackInterval(getHost(), monster)
	local statusStore = monsterStatus[monster.id]
	if statusStore then
		-- Gegnertempo gesenkt (Ohrwurm): längere Pause zwischen den Angriffen.
		monster.ai.attackIntervalSeconds *= 1 + StatusRules.get(statusStore, "attackSlow", now)
	end
	local output = MonsterAI.step(monster.ai, {
		state = monster.state,
		targetDistance = targetDistance,
		provoked = not ThreatTable.isEmpty(monster.threat),
		distanceFromHome = (monster.root.Position - monster.home).Magnitude,
		now = now,
		lastStrikeAt = monster.lastStrikeAt,
	})
	if output.state ~= "idle" then
		MonsterMovement.stopRoaming(monster)
		updateSpeed(monster, now)
	end
	if output.state == "return" and monster.state ~= "return" then
		if getThreat().resetOnLeash then
			resetMonster(monster)
		end
	end
	if output.state == "idle" and monster.state == "return" then
		restore(monster)
		MonsterMovement.hold(monster)
	end
	monster.state = output.state

	local ctx: MonsterAbilities.Context? = nil
	if
		target
		and targetRoot
		and targetDistance
		and (output.state == "chase" or output.state == "attack")
	then
		ctx = { target = target, targetRoot = targetRoot, distance = targetDistance }
	end
	MonsterView.setTarget(monster, if ctx then ctx.target.UserId else nil)
	if ctx and MonsterAbilities.step(getHost(), monster, ctx, now) then
		MonsterMovement.hold(monster)
		return
	end

	local pathConfig: PathRules.Config = encounters.movement.pathing
	if output.action == "moveToTarget" and targetRoot and target then
		local point = if ctx then MonsterAbilities.desiredPoint(getHost(), monster, ctx) else nil
		-- Ein Umstellungspunkt hinter einem Hindernis zählt nicht: dann zum Ziel selbst.
		if point and MonsterMovement.blocked(monster, point) then
			point = nil
		end
		local retry = monster.gaveUpUserId == target.UserId and now < monster.gaveUpUntil
		local limit = PathRules.chaseLimit(pathConfig, retry)
		if not MonsterMovement.moveTo(monster, point or targetRoot.Position, limit, now) then
			monster.gaveUpUserId = target.UserId
			monster.gaveUpUntil = now + pathConfig.retryMemorySeconds
			giveUp(monster)
		end
		return
	elseif output.action == "moveHome" then
		if
			not MonsterMovement.moveTo(monster, monster.home, pathConfig.returnGiveUpSeconds, now)
		then
			sendHome(monster)
		end
		return
	end

	MonsterMovement.hold(monster)
	if output.state == "idle" then
		-- Hinterhalt und Übungspuppen bleiben stehen.
		if not monster.ambushArmed and monster.def.family ~= "dummy" then
			MonsterMovement.roam(monster, groundHeight, now)
			updateSpeed(monster, now) -- Umherstreifen ist langsam
		end
	elseif output.action == "strike" and ctx then
		monster.humanoid:MoveTo(monster.root.Position)
		if MonsterAbilities.basicStrike(getHost(), monster, ctx, now) then
			monster.lastStrikeAt = now
		end
	elseif ctx then
		if output.state == "attack" then
			MonsterView.anticipateStrike(monster, now, m.thinkIntervalSeconds)
		end
		local point = MonsterAbilities.desiredPoint(getHost(), monster, ctx)
		if point then
			monster.humanoid:MoveTo(point)
		end
	end
end

local function thinkLoop()
	local interval = getCombat().monster.thinkIntervalSeconds
	while true do
		task.wait(interval)
		local now = os.clock()
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(function()
				syncPlayer(player)
				regenPlayer(player, now)
				applyPlayerStatuses(player, now)
			end)
			if not ok then
				warn(string.format("%s Spieler-Takt: %s", LOG_PREFIX, tostring(err)))
			end
		end
		-- Gegner-KI nur in Ebenen mit Spielern (T-0053). Bosse laufen immer: Ihr Kampf muss auch dann scheitern und
		-- zurückgesetzt werden, wenn alle die Ebene verlassen haben.
		local occupied = LayerWorld.occupied()
		for _, monster in monstersById do
			if monster.alive and (monster.boss or occupied[monster.layer]) then
				local ok, err = pcall(stepMonster, monster, now)
				if not ok then
					warn(string.format("%s Gegner %d: %s", LOG_PREFIX, monster.id, tostring(err)))
				end
			end
		end
	end
end

-- Roblox-Standardheilung abschalten: Das Skript „Health“ in der Figur wird entfernt (auch wenn es später kommt).
local function silenceDefaultHealing(avatar: Model)
	local function check(child: Instance)
		if child.Name == DEFAULT_HEALTH_SCRIPT and child:IsA("BaseScript") then
			child:Destroy()
		end
	end
	for _, child in avatar:GetChildren() do
		check(child)
	end
	avatar.ChildAdded:Connect(check)
end

local function onCharacterAdded(player: Player, avatar: Model)
	syncedMaxHp[player] = nil
	baseWalkSpeed[player] = nil
	playerSlow[player] = nil
	healCurse[player] = nil
	lastRegenAt[player] = nil
	playerStatus[player] = nil
	hitsTaken[player] = nil
	setHiddenAttribute(player, false)
	silenceDefaultHealing(avatar)
	local humanoid = avatar:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.Died:Connect(function()
			forgetPlayer(player)
			emit("PlayerDied", { player = player })
			feedback(player, "PlayerDied", 0, 0, "")
		end)
	end
end

local function watchPlayer(player: Player)
	player.CharacterAdded:Connect(function(avatar: Model)
		onCharacterAdded(player, avatar)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

local function makeHost(): MonsterTypes.Host
	return {
		derived = getRules().derived,
		combat = getCombat(),
		encounters = encounters,
		random = function(): number
			return random:NextNumber()
		end,
		nowSeconds = os.clock,
		playersWithin = playersWithin,
		playerRoot = function(player: Player): BasePart?
			local _, root = avatarOf(player)
			return root
		end,
		hurtPlayer = CombatService.hurtPlayer,
		applySlow = CombatService.applyPlayerSlow,
		applyHealCurse = CombatService.applyHealCurse,
		healingFactor = CombatService.healingFactor,
		lineOfSight = hasLineOfSight,
		wallDistance = CombatService.wallDistance,
		groundHeight = groundHeight,
		monsters = aliveMonsters,
		healMonster = healMonster,
		emit = emit,
	}
end

-- Lädt und prüft combat.json, forestMonsters.json und encounters.json, legt die Handler an. Einmal aus
-- Bootstrap aufrufen, nach CharacterService.start. Fehlerhafte Daten brechen den Serverstart ab.
function CombatService.start(): ()
	assert(not started, "CombatService.start wurde zweimal aufgerufen")
	started = true

	local loadedRules, rulesError = CharacterRules.load({
		stats = balanceModule("stats"),
		progression = balanceModule("progression"),
		races = balanceModule("races"),
		raceAccessories = balanceModule("raceAccessories"),
		classes = balanceModule("classes"),
		skillCast = balanceModule("skillCast"),
	})
	if loadedRules == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(rulesError)), 0)
	end
	rules = loadedRules
	local combatRaw = balanceModule("combat")
	local loadedCombat, combatError =
		CombatRules.load(combatRaw, CombatRules.primaryAttributes(loadedRules.classes))
	if loadedCombat == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(combatError)), 0)
	end
	combat = loadedCombat
	local loadedThreat, threatError = ThreatTable.load(combatRaw.threat)
	if loadedThreat == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(threatError)), 0)
	end
	threatConfig = loadedThreat
	local loadedRegen, regenError = RegenRules.load(combatRaw.regen, balanceModule("skillCast"))
	if loadedRegen == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(regenError)), 0)
	end
	regenConfig = loadedRegen
	local loadedForest, forestError = ForestRules.load(balanceModule("forestMonsters"))
	if loadedForest == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(forestError)), 0)
	end
	forest = loadedForest
	encounters = balanceModule("encounters")
	local loadedBars, barError = MonsterBarRules.load(combatRaw.healthBar)
	if loadedBars == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(barError)), 0)
	end
	barConfig = loadedBars
	bossSlowMultiplier = balanceModule("bosses").scaling.control.slowFactor
	host = makeHost()
	MonsterView.start()

	RemoteGateway.on("AttackIntent", onAttackIntent)
	-- Wer die Ebene wechselt, verschwindet aus allen Bedrohungstabellen.
	LayerWorld.onLayerChanged(function(player: Player)
		forgetPlayer(player)
	end)

	local folder = Instance.new("Folder")
	folder.Name = MONSTER_FOLDER_NAME
	folder.Parent = Workspace
	monsterFolder = folder
	MonsterMovement.start(encounters.movement, folder)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		forgetPlayer(player)
		lastAttackAt[player] = nil
		lastCombatAt[player] = nil
		lastRegenAt[player] = nil
		syncedMaxHp[player] = nil
		baseWalkSpeed[player] = nil
		playerSlow[player] = nil
		healCurse[player] = nil
		playerStatus[player] = nil
		hitsTaken[player] = nil
		basicCount[player] = nil
	end)

	CharacterService.onGearChanged(syncPlayer)

	task.spawn(thinkLoop)
end

-- Geprüfte Wald-Gegner-Daten (für SpawnService und BossService).
function CombatService.forestConfig(): ForestRules.Config
	return assert(forest, "CombatService.start wurde nicht aufgerufen")
end

function CombatService.combatConfig(): CombatRules.Config
	return getCombat()
end

function CombatService.rules(): CharacterRules.Rules
	return getRules()
end

return CombatService

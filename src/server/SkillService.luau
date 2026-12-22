--!strict
-- SkillService: Skills auf dem Server (T-0019). Der Client schickt nur Absichten (Skill lernen/aufwerten,
-- Slot belegen, Skill einsetzen); der Server prüft Charakter, Punkte, Slot, Abklingzeit, Ressource,
-- Reichweite und Sichtlinie, rechnet Schaden, Heilung und Effekte und hält Ressourcen, Buffs und Schilde.
-- Regeln liegen in ReplicatedStorage.Shared.SkillRules/SkillCast/SkillGeometry (getestet); dieses Modul
-- ist die dünne Roblox-Anbindung. Gegner und Trefferformeln: CombatService (Schnittstelle für Skills).
-- Skill-Stand: ProfileData.skills (Migration v2 -> v3). Details: design/tech/architecture.md, „Skills“.
--
-- Juice-Hooks: SkillService.onEvent(listener) meldet SkillUsed, SkillRejected, SkillCharging,
-- SkillCancelled, SkillLearned, SkillsReset, Healed, ShieldGained, BuffApplied an Effekte, Sound und UI;
-- zusätzlich gehen Cast/Charging/Cancelled/Rejected/Healed als SkillFeedback an den betroffenen Client.
-- Treffer auf Gegner laufen über die Hooks und das Feedback des CombatService (HitLanded mit skillId).
-- T-0033: Klassen-Skills mit Spott, Verbergen, Aufdecken, Beschwörung (ClassEffects), Fallen (ClassEffects),
-- Schwächung, Reinigung, Schutz vor dem tödlichen Treffer; weitere Buff-Arten (Lebensraub, Kritchance,
-- Lauftempo, Nachteil). Zusätzliche Hooks: Taunted, Revealed/Hidden (CombatService), WardGained.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local RaceRules = require(ReplicatedStorage.Shared.RaceRules)
local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)
local SkillCast = require(ReplicatedStorage.Shared.SkillCast)
local SkillGeometry = require(ReplicatedStorage.Shared.SkillGeometry)
local SkillProgress = require(ReplicatedStorage.Shared.SkillProgress)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)
local StatusRules = require(ReplicatedStorage.Shared.StatusRules)
local CharacterService = require(script.Parent.CharacterService)
local ClassEffects = require(script.Parent.ClassEffects)
local ClassService = require(script.Parent.ClassService)
local CombatService = require(script.Parent.CombatService)
local EdgeWalls = require(script.Parent.EdgeWalls)
local LayerWorld = require(script.Parent.LayerWorld)
local PlayerData = require(script.Parent.PlayerData)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[SkillService]"
local ATTRIBUTE_RAGE = "Rage"
local ATTRIBUTE_MAX_RAGE = "MaxRage"
local ATTRIBUTE_ENERGY = "Energy"
local ATTRIBUTE_MAX_ENERGY = "MaxEnergy"
local ATTRIBUTE_MANA = "Mana"
local ATTRIBUTE_MAX_MANA = "MaxMana"
local ATTRIBUTE_SHIELD = "ShieldAmount"
local ATTRIBUTE_SPEED = "AttackSpeedBonus"
local EXTRA_POINTS_EVERY_KEY = "extraSkillPointEveryLevels"
local EXTRA_POINTS_MAX_KEY = "maxExtraSkillPoints"
local STANCE_COUNTER_SKILL = "konterhaltung"
local FALLBACK_LOOK = Vector3.new(0, 0, -1)

-- Was der Client sieht (Antwort von GetSkills und Inhalt von SkillsChanged).
export type SkillView = SkillRules.View

type Listener = (eventName: string, data: { [string]: any }) -> ()

type Buff = { value: number, expiresAt: number }

-- Support-Einsatz (Schild, Buff, ...), der Rang-XP erst gibt, wenn der Spieler binnen des Fensters im Kampf ist.
type PendingSupport = { expiresAt: number }

type Session = {
	awardAt: { [string]: number }, -- letzte Rang-XP-Gutschrift je Skill (minSecondsBetweenAwards)
	budget: { [number]: number }, -- Rang-XP je Gegner-Instanz bisher (enemyBudgetXp)
	pendingSupport: { [string]: PendingSupport },
	cooldowns: SkillCast.Cooldowns,
	pools: SkillCast.Pools?,
	lastTickAt: number,
	casting: boolean,
	damageBuff: Buff?,
	speedBuff: Buff?,
	reductionBuff: Buff?, -- weniger erlittener Schaden (Klassen-Skills, value = Anteil 0..1)
	shieldAmount: number,
	shieldExpiresAt: number,
	stanceUntil: number,
	stanceFactor: number,
	stanceAttribute: string,
}

type Found = {
	character: CharacterRules.CharacterData,
	data: ProfileTemplate.ProfileData,
	state: SkillRules.State,
	context: SkillRules.Context,
	mainClass: string, -- aktive Hauptklasse (ohne Klassen-System: Startklasse)
}

local SkillService = {}

local config: SkillRules.Config? = nil
local rules: CharacterRules.Rules? = nil
local combat: CombatRules.Config? = nil
local started = false
local sessions: { [Player]: Session } = {}
local listeners: { Listener } = {}
local warnedCorrupt: { [Player]: boolean } = {}
-- Letzter Kontrolleffekt je Gegner und Art (Wiederholungsregel, skills.md): [gegnerId][art] = Zeit.
local controlAt: { [number]: { [string]: number } } = {}

local function balanceModule(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getConfig(): SkillRules.Config
	return assert(config, "SkillService.start wurde nicht aufgerufen")
end

local function getRules(): CharacterRules.Rules
	return assert(rules, "SkillService.start wurde nicht aufgerufen")
end

local function getCombat(): CombatRules.Config
	return assert(combat, "SkillService.start wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

-- Registriert einen Hook (Effekte, Sound, UI). listener(eventName, data); data enthält je nach Ereignis
-- player, slot, skillId, rank, amount, code, position.
function SkillService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function feedback(
	player: Player,
	eventName: string,
	slot: number,
	skillId: string,
	value: number,
	code: string
)
	RemoteGateway.fireClient("SkillFeedback", player, eventName, slot, skillId, value, code)
end

local function sessionOf(player: Player): Session
	local session = sessions[player]
	if session == nil then
		session = {
			awardAt = {},
			budget = {},
			pendingSupport = {},
			cooldowns = SkillCast.newCooldowns(),
			pools = nil,
			lastTickAt = os.clock(),
			casting = false,
			damageBuff = nil,
			speedBuff = nil,
			reductionBuff = nil,
			shieldAmount = 0,
			shieldExpiresAt = 0,
			stanceUntil = 0,
			stanceFactor = 0,
			stanceAttribute = "",
		}
		sessions[player] = session
	end
	return session :: Session
end

-- Lebender Avatar eines Spielers: (Wurzelteil, Humanoid) oder nil.
local function avatarOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	if character == nil then
		return nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return nil, nil
	end
	return root, humanoid
end

-- Kontext einer Figur. Affinität und Klassen-Skills kommen von der aktiven Hauptklasse (ClassService); ohne
-- gültige Klassensammlung gilt die Startklasse und es gibt keine Klassen-Skills. Zweiter Wert: Hauptklasse.
local function contextOf(
	player: Player,
	character: CharacterRules.CharacterData
): (SkillRules.Context, string)
	local races = getRules().races
	local active = ClassService.getActive(player)
	local mainClass = if active and active.main then active.main else character.startClass
	local every = RaceRules.traitValue(races, character.race, EXTRA_POINTS_EVERY_KEY)
	local max = RaceRules.traitValue(races, character.race, EXTRA_POINTS_MAX_KEY)
	local extra: SkillRules.ExtraPoints? = nil
	if type(every) == "number" and type(max) == "number" then
		extra = { everyLevels = every, max = max }
	end
	return {
		level = character.level,
		affinities = SkillRules.affinities(getConfig(), mainClass),
		extraPoints = extra,
		classSkills = if active then active.unlocked else nil,
	},
		mainClass
end

-- Charakter, Profil und geprüfter Skill-Stand eines Spielers. Zweiter Wert: Antwortcode bei Fehlern
-- ("notLoaded", "noCharacter", "corrupt"). Ein beschädigter Stand wird nie verändert.
local function lookup(player: Player): (Found?, string?)
	local data = PlayerData.get(player)
	if data == nil then
		return nil, "notLoaded"
	end
	local character = CharacterService.get(player)
	if character == nil then
		return nil, "noCharacter"
	end
	local context, mainClass = contextOf(player, character)
	local problem = SkillRules.validate(getConfig(), data.skills, context)
	if problem then
		if not warnedCorrupt[player] then
			warnedCorrupt[player] = true
			warn(
				string.format(
					"%s Skill-Stand von %d beschädigt: %s",
					LOG_PREFIX,
					player.UserId,
					problem
				)
			)
		end
		return nil, "corrupt"
	end
	return {
		character = character,
		data = data,
		state = data.skills,
		context = context,
		mainClass = mainClass,
	},
		nil
end

local function buildView(found: Found): SkillView
	local cfg = getConfig()
	local state = found.state
	local effective: { [string]: number } = {}
	local nextXp: { [string]: number } = {}
	local caps: { [string]: number } = {}
	local active: { [string]: number } = {}
	local function describe(skillId: string)
		local rank = SkillRules.usableRank(cfg, state, found.context, skillId)
		effective[skillId] = rank
		caps[skillId] = SkillRules.skillRankCap(cfg, found.context, skillId)
		active[skillId] = SkillBonus.countUnlocked(cfg.bonuses, skillId, rank)
		if rank > 0 and rank < caps[skillId] then
			nextXp[skillId] = SkillProgress.nextRankXp(cfg.rankUse, rank) or 0
		end
	end
	for skillId in cfg.skills do
		describe(skillId)
	end
	for skillId in cfg.classSkills do
		if not cfg.classSkills[skillId].passive then
			describe(skillId)
		end
	end
	local total = SkillRules.memoryTotal(cfg, state, found.context)
	local used = SkillRules.memoryUsed(cfg, state)
	local free = math.max(0, total - used)
	return {
		level = found.character.level,
		totalPoints = total,
		freePoints = free,
		memoryTotal = total,
		memoryUsed = used,
		memoryFree = free,
		ranks = table.clone(state.ranks),
		rankXp = table.clone(state.rankXp),
		known = table.clone(state.known),
		effectiveRanks = effective,
		nextRankXp = nextXp,
		rankCaps = caps,
		activeBonuses = active,
		slots = table.clone(state.slots),
		affinities = table.clone(found.context.affinities),
		forgetCost = SkillRules.forgetCost(cfg, found.character.level),
		resetCost = SkillRules.resetCost(cfg, state, found.character.level),
		classSkills = table.clone(found.context.classSkills or {}),
	}
end

local function pushView(player: Player)
	local found = lookup(player)
	if found then
		RemoteGateway.fireClient("SkillsChanged", player, buildView(found))
	end
end

-- Ansicht eines Spielers, wie sie der Client bekommt; nil, wenn nicht geladen, ohne Charakter oder beschädigt.
function SkillService.getView(player: Player): SkillView?
	local found = lookup(player)
	if found == nil then
		return nil
	end
	return buildView(found)
end

-- Lernt einen Skill (belegt Gedächtnispunkte; ein früherer Rang bleibt). Antwort (ok, code): "ok", "notLoaded",
-- "noCharacter", "corrupt", "unknownSkill", "alreadyKnown", "tierLevel", "tierMemory", "noMemory".
function SkillService.learn(player: Player, skillId: string): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, err = SkillRules.learn(getConfig(), found.state, found.context, skillId)
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.skills = updated
	emit("SkillLearned", {
		player = player,
		skillId = skillId,
		rank = updated.ranks[skillId],
	})
	pushView(player)
	return true, "ok"
end

-- Vergisst einen Skill (gibt Gedächtnis frei, leert den Slot; Rang und Rang-XP bleiben; ab Stufe 11 gegen Gold).
-- Antwort (ok, code): "ok", "notLoaded", "noCharacter", "corrupt", "unknownSkill", "notKnown", "noGold", "invalid".
function SkillService.forget(player: Player, skillId: string): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local result, err =
		SkillRules.forget(getConfig(), found.state, found.character.level, found.data.gold, skillId)
	if result == nil then
		return false, err or "invalid"
	end
	found.data.gold -= result.cost
	found.data.skills = result.state
	emit("SkillForgotten", { player = player, skillId = skillId, cost = result.cost })
	pushView(player)
	return true, "ok"
end

-- Belegt einen Slot (skillId nil oder "" leert ihn). Antwort (ok, code): "ok", "notLoaded",
-- "noCharacter", "corrupt", "invalidSlot", "unknownSkill", "notLearned".
function SkillService.assign(player: Player, slot: number, skillId: string?): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, err = SkillRules.assign(getConfig(), found.state, found.context, slot, skillId)
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.skills = updated
	pushView(player)
	return true, "ok"
end

-- Vergisst alle Skills und leert die Slots (erstes Mal kostenlos, danach Gold; Ränge bleiben). Antwort (ok, code): "ok",
-- "notLoaded", "noCharacter", "corrupt", "nothingToReset", "noGold", "invalid".
function SkillService.reset(player: Player): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local result, err =
		SkillRules.reset(getConfig(), found.state, found.character.level, found.data.gold)
	if result == nil then
		return false, err or "invalid"
	end
	found.data.gold -= result.cost
	found.data.skills = result.state
	emit("SkillsReset", { player = player, cost = result.cost })
	pushView(player)
	task.spawn(PlayerData.save, player)
	return true, "ok"
end

-- Vergibt Punkte aus besonderen Aufgaben (nur Server: Aufgaben). Antwort (ok, code): "ok", "notLoaded",
-- "noCharacter", "corrupt", "invalid", "questCap".
function SkillService.grantQuestPoints(player: Player, amount: number): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, err = SkillRules.grantQuestPoints(getConfig(), found.state, amount)
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.skills = updated
	pushView(player)
	return true, "ok"
end

-- Ressourcen ------------------------------------------------------------------------------------

local function capsOf(summary: CharacterRules.Summary): SkillCast.Caps
	return { rage = getConfig().rage.max, energy = summary.energy, mana = summary.mana }
end

local function ratesOf(summary: CharacterRules.Summary): SkillCast.Rates
	local derived = getRules().derived
	local energy = getConfig().energy
	return {
		rageDecayPerSecond = getConfig().rage.decayPerSecond,
		energyPerSecond = energy.regenPerSecond,
		energyDelaySeconds = energy.regenDelaySeconds,
		manaPerSecondIdle = summary.manaRegen,
		manaPerSecondCombat = DerivedStats.manaRegen(
			derived,
			summary.mana,
			summary.attributes.wisdom,
			true
		),
		combatSeconds = getConfig().cast.combatSeconds,
	}
end

local function setAttributeIfChanged(player: Player, name: string, value: number)
	if player:GetAttribute(name) ~= value then
		player:SetAttribute(name, value)
	end
end

-- Ressourcen als Attribute am Spieler (für die Leiste der UI); nur ganze Werte, damit wenig repliziert wird.
local function publishPools(player: Player, pools: SkillCast.Pools, caps: SkillCast.Caps)
	setAttributeIfChanged(player, ATTRIBUTE_RAGE, math.floor(pools.rage))
	setAttributeIfChanged(player, ATTRIBUTE_MAX_RAGE, math.floor(caps.rage))
	setAttributeIfChanged(player, ATTRIBUTE_ENERGY, math.floor(pools.energy))
	setAttributeIfChanged(player, ATTRIBUTE_MAX_ENERGY, math.floor(caps.energy))
	setAttributeIfChanged(player, ATTRIBUTE_MANA, math.floor(pools.mana))
	setAttributeIfChanged(player, ATTRIBUTE_MAX_MANA, math.floor(caps.mana))
end

local function publishBuffs(player: Player, session: Session, now: number)
	local speed = session.speedBuff
	setAttributeIfChanged(
		player,
		ATTRIBUTE_SPEED,
		if speed and speed.expiresAt > now then speed.value else 0
	)
	local shield = if session.shieldExpiresAt > now then session.shieldAmount else 0
	setAttributeIfChanged(player, ATTRIBUTE_SHIELD, math.ceil(shield))
end

-- Buffs, Haltung und Schild bei Tod oder Ablauf löschen.
local function clearEffects(session: Session)
	session.damageBuff = nil
	session.speedBuff = nil
	session.reductionBuff = nil
	session.shieldAmount = 0
	session.shieldExpiresAt = 0
	session.stanceUntil = 0
	session.casting = false
	session.pendingSupport = {} -- Support-Einsätze ohne Gutschrift verfallen (Tod, neue Figur)
end

-- Schreibt einer Ressource des Spielers Menge gut (Wut-Zuwachs, Erstattung) und veröffentlicht sie.
local function gainResource(player: Player, resource: string, amount: number)
	if amount <= 0 then
		return
	end
	local session = sessionOf(player)
	local summary = CharacterService.summary(player)
	local pools = session.pools
	if summary == nil or pools == nil then
		return -- noch keine Ressourcen angelegt (Figur nicht bereit)
	end
	local caps = capsOf(summary)
	local updated = SkillCast.gain(pools, caps, resource, amount)
	session.pools = updated
	publishPools(player, updated, caps)
end

-- Ressourcen des Spielers auf den Stand der Zeit bringen (legt sie bei Bedarf voll an). Rückgabe: Ressourcen
-- und Obergrenzen oder nil ohne Charakter.
local function refreshPools(
	player: Player,
	session: Session,
	now: number
): (SkillCast.Pools?, SkillCast.Caps?)
	local summary = CharacterService.summary(player)
	if summary == nil then
		return nil, nil
	end
	local caps = capsOf(summary)
	local pools = session.pools
	if pools == nil then
		pools = SkillCast.newPools(caps)
	else
		pools = SkillCast.regenerate(
			pools,
			caps,
			ratesOf(summary),
			now,
			math.max(0, now - session.lastTickAt),
			CombatService.inCombat(player)
		)
	end
	session.lastTickAt = now
	session.pools = pools
	return pools, caps
end

-- Mana für Verbrauchsgüter (T-0055) ---------------------------------------------------------------

-- Aktuelles und höchstes Mana; nil ohne Charakter.
function SkillService.mana(player: Player): (number?, number?)
	local pools, caps = refreshPools(player, sessionOf(player), os.clock())
	if pools == nil or caps == nil then
		return nil, nil
	end
	return pools.mana, caps.mana
end

-- Schreibt Mana gut (höchstens bis zum Höchstwert). Die Prüfung, ob der Spieler darf, macht der Aufrufer.
function SkillService.restoreMana(player: Player, amount: number): ()
	gainResource(player, "mana", amount)
end

-- Wirkungen -------------------------------------------------------------------------------------

-- Rang-XP ------------------------------------------------------------------------------------------

-- Schreibt Rang-XP für einen Skill gut (Obergrenze nach Zugang), meldet Rang-Aufstiege (SkillRankUp, Hook)
-- und schickt die neue Ansicht.
local function creditRankXp(player: Player, skillId: string, xp: number)
	local found = lookup(player)
	if found == nil then
		return
	end
	local cfg = getConfig()
	local result = SkillRules.addRankXp(cfg, found.state, found.context, skillId, xp)
	if result == nil then
		return
	end
	found.data.skills = result.state
	if result.rank > result.oldRank then
		local bonusIndex = SkillBonus.indexAtRank(cfg.bonuses, result.rank)
		emit("SkillRankUp", {
			player = player,
			skillId = skillId,
			rank = result.rank,
			bonusIndex = bonusIndex,
		})
		RemoteGateway.fireClient("SkillRankUp", player, skillId, result.rank, bonusIndex)
	end
	pushView(player)
end

-- Gutschrift für einen gültigen Einsatz: Gewicht × Gegnerfaktor, Abstand je Skill, Budget je Gegner. enemy = Gegner
-- (Faktor und Budget); nil = kein Gegner beteiligt (Heilung: Faktor 1, kein Budget).
local function awardRankXp(
	player: Player,
	skillId: string,
	now: number,
	enemy: CombatService.Engagement?,
	factorOverride: number?
)
	local cfg = getConfig()
	local rankUse = cfg.rankUse
	local session = sessionOf(player)
	local info = SkillRules.skillInfo(cfg, skillId)
	local character = CharacterService.get(player)
	if info == nil or character == nil then
		return
	end
	local last = session.awardAt[skillId]
	if last ~= nil and now - last < rankUse.minSecondsBetweenAwards then
		return
	end
	local factor = factorOverride or 1
	local budgetLeft: number? = nil
	if enemy then
		factor = SkillProgress.enemyFactor(
			rankUse,
			enemy.level - character.level,
			enemy.elite,
			enemy.boss
		)
		budgetLeft = SkillProgress.enemyBudget(rankUse, enemy.elite, enemy.boss)
			- (session.budget[enemy.id] or 0)
	end
	local xp = SkillProgress.awardXp(rankUse, info.def.cooldownSeconds, factor, budgetLeft)
	if xp <= 0 then
		return
	end
	session.awardAt[skillId] = now
	if enemy then
		session.budget[enemy.id] = (session.budget[enemy.id] or 0) + xp
	end
	creditRankXp(player, skillId, xp)
end

-- Heilung in ganzen Lebenspunkten: W × (1 + WEI / 40) × Faktor.
local function healAmount(
	player: Player,
	character: CharacterRules.CharacterData,
	skillId: string,
	factor: number,
	mainClass: string
): number
	local summary = CharacterService.summary(player)
	if summary == nil then
		return 0
	end
	local attacker = CombatRules.playerAttacker(
		getRules(),
		getCombat(),
		character,
		CharacterService.classProfile(player),
		CharacterService.gear(player)
	)
	local attribute = SkillCast.attributeOf(getConfig(), skillId, mainClass)
	local raw = DerivedStats.healing(
		getRules().derived,
		attacker.weaponDamage,
		summary.attributes[attribute] or 0,
		factor
	)
	return CombatRules.roundDamage(raw)
end

-- caster: der Wirkende, dem die Heilung Rang-XP bringen kann (Ziel fehlte mindestens support.minMissingHpFraction).
local function heal(player: Player, amount: number, slot: number, skillId: string, caster: Player?)
	local _, humanoid = avatarOf(player)
	if humanoid == nil or amount <= 0 then
		return
	end
	amount = math.floor(amount * CombatService.healingFactor(player) + 0.5)
	local missing = humanoid.MaxHealth - humanoid.Health
	local missingFraction = if humanoid.MaxHealth > 0 then missing / humanoid.MaxHealth else 0
	humanoid.Health = math.min(humanoid.MaxHealth, humanoid.Health + amount)
	if
		caster
		and math.min(amount, missing) >= 1
		and missingFraction >= getConfig().rankUse.supportMinMissingHpFraction
	then
		awardRankXp(caster, skillId, os.clock(), nil, 1)
	end
	emit("Healed", { player = player, amount = amount, skillId = skillId })
	feedback(player, "Healed", slot, skillId, amount, "")
end

-- Spieler im Umkreis (waagerecht) um einen Punkt, mit lebendem Avatar. Alle Spieler gelten als verbündet,
-- bis es Gruppen gibt (Annahme).
local function alliesWithin(center: Vector3, radius: number): { Player }
	local list: { Player } = {}
	for _, other in Players:GetPlayers() do
		local root = avatarOf(other)
		if root and SkillGeometry.inCircle(center, radius, root.Position, 0) then
			table.insert(list, other)
		end
	end
	return list
end

-- Kontrolleffekt auf einen Gegner mit Elite-/Boss- und Wiederholungsregel (skills.md).
local function applyControl(
	monster: CombatService.MonsterInfo,
	kind: SkillCast.ControlKind,
	amount: number,
	seconds: number,
	now: number
)
	local history = controlAt[monster.id]
	if history == nil then
		history = {}
		controlAt[monster.id] = history
	end
	local cfg = getConfig()
	local last = history[kind]
	local repeated = last ~= nil and now - last < cfg.control.repeatWindowSeconds
	local targetKind: SkillCast.TargetKind = if monster.boss
		then "boss"
		elseif monster.elite then "elite"
		else "normal"
	local duration, strength = SkillCast.control(cfg, kind, amount, seconds, targetKind, repeated)
	if duration <= 0 then
		return -- immun
	end
	history[kind] = now
	CombatService.applyStatus(monster.id, kind, strength, duration)
end

-- Alle Wirkdaten eines Einsatzes (nach der Prüfung).
type Cast = {
	bonuses: { SkillBonus.Bonus },
	category: string, -- damage | heal | support (Gültigkeit des Einsatzes für Rang-XP)
	candidates: { CombatService.Engagement }, -- gültige Gegner dieses Einsatzes
	settled: boolean, -- Rang-XP dieses Einsatzes schon gutgeschrieben
	hitAny: boolean, -- mindestens ein Treffer mit Schaden
	rageGranted: boolean, -- Wut-Zuwachs für Skill-Treffer schon vergeben (einmal je Einsatz)
	player: Player,
	session: Session,
	found: Found,
	slot: number,
	plan: SkillCast.Plan,
	root: BasePart,
	monster: CombatService.MonsterInfo?,
	position: Vector3?,
	attribute: string,
}

local DAMAGE_KINDS = {
	strike = true,
	area = true,
	zone = true,
	trap = true,
	summon = true,
	debuff = true,
	taunt = true,
	duel = true,
}
local HEAL_KINDS = { heal = true, cleanse = true }

-- Art des Skills für die Gültigkeit des Einsatzes: Klassen-Skills nach kind, Zweig-Skills nach skillBonuses.json.
local function categoryOf(skillId: string): string
	local cfg = getConfig()
	local info = SkillRules.skillInfo(cfg, skillId)
	local kind: string = "strike"
	if info and info.isClass then
		kind = info.def.kind
	elseif cfg.bonuses and cfg.bonuses.branchKinds[skillId] then
		kind = cfg.bonuses.branchKinds[skillId]
	end
	if DAMAGE_KINDS[kind] then
		return "damage"
	elseif HEAL_KINDS[kind] then
		return "heal"
	end
	return "support"
end

-- Merkt einen Gegner, wenn er für Rang-XP gültig ist (Gegenwehr, Zustand, Bedrohung). provoked: gerade getroffen.
local function noteEngagement(cast: Cast, engagement: CombatService.Engagement, provoked: boolean)
	if cast.category ~= "damage" then
		return
	end
	if
		SkillProgress.enemyValid(
			getConfig().rankUse,
			engagement.canAttack,
			engagement.state,
			engagement.threatOnPlayer,
			provoked
		)
	then
		table.insert(cast.candidates, engagement)
	end
end

-- Schreibt die Rang-XP des Einsatzes gut (einmal): der Gegner mit dem höchsten Ertrag zählt.
local function settle(cast: Cast)
	if cast.settled or #cast.candidates == 0 then
		return
	end
	local cfg = getConfig()
	local character = CharacterService.get(cast.player)
	local info = SkillRules.skillInfo(cfg, cast.plan.id)
	if character == nil or info == nil then
		return
	end
	local bestXp = 0
	local best: CombatService.Engagement? = nil
	for _, candidate in cast.candidates do
		local factor = SkillProgress.enemyFactor(
			cfg.rankUse,
			candidate.level - character.level,
			candidate.elite,
			candidate.boss
		)
		local left = SkillProgress.enemyBudget(cfg.rankUse, candidate.elite, candidate.boss)
			- (cast.session.budget[candidate.id] or 0)
		local xp = SkillProgress.awardXp(cfg.rankUse, info.def.cooldownSeconds, factor, left)
		if xp > bestXp then
			bestXp = xp
			best = candidate
		end
	end
	if best then
		cast.settled = true
		awardRankXp(cast.player, cast.plan.id, os.clock(), best)
	end
end

-- Ein Treffer des Einsatzes ist angekommen (Schaden nach Abzug). direct: kein Schaden über Zeit, kein Diener.
local function noteHit(cast: Cast, info: CombatService.HitInfo, direct: boolean)
	if info.damage <= 0 then
		return
	end
	cast.hitAny = true
	noteEngagement(cast, info.engagement, true)
	if direct and not cast.rageGranted then
		cast.rageGranted = true
		gainResource(cast.player, "rage", getConfig().rage.gainSkillHit + cast.plan.rageOnHit)
	end
end

local function hitOptions(
	cast: Cast,
	multiplier: number?,
	guaranteed: boolean?
): CombatService.HitOptions
	return {
		attribute = cast.attribute,
		multiplier = multiplier,
		guaranteedHit = guaranteed,
		skillId = cast.plan.id,
		critAdd = if cast.plan.critAdd > 0 then cast.plan.critAdd else nil,
		onResolved = function(info: CombatService.HitInfo)
			noteHit(cast, info, guaranteed ~= true)
		end,
	}
end

local function aimDirection(cast: Cast): Vector3
	local monster = cast.monster
	if monster then
		local direction = SkillGeometry.direction(cast.root.Position, monster.position)
		if direction then
			return direction
		end
	end
	local position = cast.position
	if position then
		local direction = SkillGeometry.direction(cast.root.Position, position)
		if direction then
			return direction
		end
	end
	return SkillGeometry.flatten(cast.root.CFrame.LookVector) or FALLBACK_LOOK
end

-- Versetzt die Figur um eine Strecke entlang einer Richtung (an Wänden gekürzt). Gibt die Strecke zurück.
local function moveAvatar(root: BasePart, direction: Vector3, wanted: number): number
	local clearance = getConfig().cast.wallClearanceStuds
	local wall = CombatService.wallDistance(root.Position, direction, wanted + clearance)
	-- Die Randwände sieht wallDistance nicht (T-0053): an der Kartenkante ebenfalls kürzen.
	local edge = EdgeWalls.distance(root.Position, direction)
	if edge and (wall == nil or edge < wall) then
		wall = edge
	end
	local travel = SkillGeometry.travel(wanted, wall, clearance)
	if travel > 0 then
		root.CFrame = root.CFrame + direction * travel
	end
	return travel
end

-- Wendet Verlangsamung, Festhalten, Markierung und Rückstoß eines Skills auf ein Ziel an.
local function applyStatuses(cast: Cast, monster: CombatService.MonsterInfo, now: number)
	local plan = cast.plan
	if plan.factor == nil then
		-- Skill ohne Schaden (Fangnetz, Markieren): die Wirkung auf einen gültigen Gegner zählt.
		local engagement = CombatService.engagement(monster.id, cast.player)
		if engagement then
			noteEngagement(cast, engagement, false)
		end
	end
	if plan.slow and plan.slowSeconds then
		applyControl(monster, "slow", plan.slow, plan.slowSeconds, now)
	end
	if plan.rootSeconds then
		applyControl(monster, "root", 1, plan.rootSeconds, now)
	end
	if plan.markBonus and plan.markSeconds then
		CombatService.applyStatus(monster.id, "mark", plan.markBonus, plan.markSeconds)
	end
	if plan.interrupts then
		CombatService.interrupt(monster.id, cast.player)
	end
	if plan.knockbackStuds then
		CombatService.push(monster.id, monster.position - cast.root.Position, plan.knockbackStuds)
	end
end

-- Zielliste im Format der Geometrie.
local function targetsOf(list: { CombatService.MonsterInfo }): { SkillGeometry.Target }
	local targets: { SkillGeometry.Target } = {}
	for _, monster in list do
		table.insert(
			targets,
			{ id = monster.id, position = monster.position, radius = monster.radius }
		)
	end
	return targets
end

local function hitAll(cast: Cast, list: { CombatService.MonsterInfo }, now: number)
	local factor = cast.plan.factor
	for _, monster in list do
		if factor then
			for _ = 1, cast.plan.multiHit do
				CombatService.hitMonster(
					cast.player,
					monster.id,
					factor,
					hitOptions(cast, nil, nil)
				)
			end
		end
		applyStatuses(cast, monster, now)
	end
end

-- Läuft, bis der Spieler das Spiel verlässt (Flächen enden dann sofort, skills.md „Randfälle“).
local function stillHere(player: Player): boolean
	return player.Parent ~= nil
end

local function runPoison(cast: Cast, monsterId: number)
	local plan = cast.plan
	local ticks = plan.poisonTicks
	local factor = plan.poisonTickFactor
	local seconds = plan.poisonSeconds
	if ticks == nil or factor == nil or seconds == nil or ticks < 1 then
		return
	end
	task.spawn(function()
		local interval = seconds / ticks
		for _ = 1, ticks do
			task.wait(interval)
			if not stillHere(cast.player) or CombatService.getMonster(monsterId) == nil then
				return
			end
			CombatService.hitMonster(cast.player, monsterId, factor, hitOptions(cast, nil, true))
			settle(cast)
		end
	end)
end

local function runGroundZone(cast: Cast, center: Vector3)
	local plan = cast.plan
	local radius = plan.radius or 0
	local factor = plan.factor
	task.spawn(function()
		for wave = 1, plan.hits do
			if wave > 1 then
				task.wait(plan.hitIntervalSeconds)
			end
			if not stillHere(cast.player) then
				return
			end
			local list: { CombatService.MonsterInfo } = {}
			for _, monster in CombatService.monstersWithin(center, radius) do
				if SkillGeometry.inCircle(center, radius, monster.position, monster.radius) then
					table.insert(list, monster)
				end
			end
			local now = os.clock()
			for _, monster in list do
				if factor then
					CombatService.hitMonster(
						cast.player,
						monster.id,
						factor,
						hitOptions(cast, nil, nil)
					)
				end
				-- Verlangsamung und Festhalten wirken bei der ersten Welle für die Dauer der Fläche.
				if wave == 1 then
					applyStatuses(cast, monster, now)
				end
			end
			settle(cast)
		end
	end)
end

local function runHealZone(cast: Cast)
	local plan = cast.plan
	local seconds = plan.healSeconds
	local factor = plan.factor
	local radius = plan.healRadius
	if seconds == nil or factor == nil or (radius == nil and not plan.healSelfOnly) then
		return
	end
	local tick = getConfig().cast.healTickSeconds
	local ticks = plan.healTicks or math.max(1, math.floor(seconds / tick + 0.5))
	local interval = seconds / ticks
	local perTick = if plan.healTotal then factor / ticks else factor
	task.spawn(function()
		for _ = 1, ticks do
			task.wait(interval)
			if not stillHere(cast.player) then
				return
			end
			local root = avatarOf(cast.player)
			if root == nil then
				return
			end
			local recipients: { Player } = { cast.player }
			if not plan.healSelfOnly and radius then
				recipients = alliesWithin(root.Position, radius)
			end
			for _, ally in recipients do
				local character = CharacterService.get(ally)
				if character then
					local amount =
						healAmount(ally, character, plan.id, perTick, cast.found.mainClass)
					heal(ally, amount, cast.slot, plan.id, cast.player)
					if ally ~= cast.player then
						CombatService.addHealingThreat(cast.player, amount)
					end
				end
			end
		end
	end)
end

local function applyBuff(cast: Cast, now: number)
	local plan = cast.plan
	local kind = plan.buffKind
	local value = plan.buffValue
	local seconds = plan.buffSeconds
	if kind == nil or value == nil or seconds == nil then
		return
	end
	local recipients: { Player } = { cast.player }
	if plan.buffRadius then
		recipients = alliesWithin(cast.root.Position, plan.buffRadius)
	end
	-- Nachteil des Skills (Amoklauf): der Wirkende erleidet mehr Schaden, solange der Buff wirkt.
	local drawback = plan.drawbackVulnerable
	if drawback then
		CombatService.applyPlayerStatus(cast.player, "vulnerable", drawback, seconds)
	end
	-- Lebensraub, Kritchance und Lauftempo liegen als Statuswirkung im CombatService (auch für Gegnerfähigkeiten).
	if kind == "lifesteal" or kind == "critBonus" or kind == "haste" then
		for _, recipient in recipients do
			CombatService.applyPlayerStatus(recipient, kind, value, seconds)
			emit("BuffApplied", {
				player = recipient,
				skillId = plan.id,
				kind = kind,
				value = value,
				seconds = seconds,
			})
		end
		return
	end
	for _, recipient in recipients do
		local session = sessionOf(recipient)
		-- Gleiche Wirkung aus verschiedenen Quellen stapelt nicht: der höhere Wert gilt, die Dauer wird erneuert.
		local current: Buff? = nil
		if kind == "damageBonus" then
			current = session.damageBuff
		elseif kind == "damageReduction" then
			current = session.reductionBuff
		else
			current = session.speedBuff
		end
		local newValue = value
		if current and current.expiresAt > now then
			newValue = math.max(current.value, value)
		end
		local buff: Buff = { value = newValue, expiresAt = now + seconds }
		if kind == "damageBonus" then
			session.damageBuff = buff
		elseif kind == "damageReduction" then
			session.reductionBuff = buff
		else
			session.speedBuff = buff
		end
		publishBuffs(recipient, session, now)
		emit("BuffApplied", {
			player = recipient,
			skillId = plan.id,
			kind = kind,
			value = newValue,
			seconds = seconds,
		})
	end
end

-- Spott: alle Gegner im Umkreis zielen für die Dauer auf den Wirkenden (Bosse mit gekürzter Dauer).
local function runTaunt(cast: Cast)
	local plan = cast.plan
	local radius = plan.tauntRadius or 0
	local seconds = plan.tauntSeconds or 0
	local center = cast.root.Position
	local count = 0
	for _, candidate in CombatService.monstersWithin(center, radius) do
		if SkillGeometry.inCircle(center, radius, candidate.position, candidate.radius) then
			local duration = StatusRules.tauntSeconds(seconds, plan.tauntBossFactor, candidate.boss)
			if CombatService.tauntFor(cast.player, candidate.id, duration) then
				count += 1
				local engagement = CombatService.engagement(candidate.id, cast.player)
				if engagement then
					noteEngagement(cast, engagement, false)
				end
			end
		end
	end
	emit("Taunted", { player = cast.player, skillId = plan.id, count = count, position = center })
end

-- Stärke einer Schwächung gegen ein Ziel (Bosse nur zum Anteil bossDebuffFactor).
local function debuffAgainst(value: number, monster: CombatService.MonsterInfo): number
	local effects = getConfig().classEffects
	return StatusRules.debuffValue(
		value,
		monster.boss,
		if effects then effects.bossDebuffFactor else 1
	)
end

-- Schwächung: Gegner im Umkreis verursachen weniger Schaden, greifen seltener an oder verfehlen öfter.
local function runDebuff(cast: Cast)
	local plan = cast.plan
	local kind = plan.debuffKind
	local value = plan.debuffValue
	local seconds = plan.debuffSeconds
	if kind == nil or value == nil or seconds == nil then
		return
	end
	local radius = plan.debuffRadius or 0
	local center = cast.root.Position
	for _, candidate in CombatService.monstersWithin(center, radius) do
		if SkillGeometry.inCircle(center, radius, candidate.position, candidate.radius) then
			CombatService.applyMonsterStatus(
				candidate.id,
				kind,
				debuffAgainst(value, candidate),
				seconds
			)
			local engagement = CombatService.engagement(candidate.id, cast.player)
			if engagement then
				noteEngagement(cast, engagement, false)
			end
		end
	end
end

-- Beschwörung: ein Diener neben dem Wirkenden greift im Takt den nächsten Gegner an.
local function runSummon(cast: Cast)
	local plan = cast.plan
	local factor = plan.factor
	if factor == nil then
		return
	end
	ClassEffects.summon(cast.player, plan.id, {
		hits = plan.summonHits or 1,
		seconds = plan.summonSeconds or 0,
		interval = plan.summonInterval or 1,
		maxActive = plan.summonMax,
	}, function(monsterId: number)
		CombatService.hitMonster(cast.player, monsterId, factor, {
			attribute = cast.attribute,
			skillId = plan.id,
			indirect = true,
			critAdd = if plan.critAdd > 0 then plan.critAdd else nil,
			onResolved = function(info: CombatService.HitInfo)
				noteHit(cast, info, false)
				settle(cast)
			end,
		})
	end)
end

-- Falle: ein oder mehrere Auslöser am Zielpunkt (Minenfeld: Ring um den Zielpunkt); beim Auslösen Schaden und
-- Festhalten wie bei Bodenflächen.
local function runTrap(cast: Cast)
	local plan = cast.plan
	local position = cast.position
	local effects = getConfig().classEffects
	if position == nil or effects == nil then
		return
	end
	local root = cast.root
	local range = SkillCast.rangeOf(getConfig(), plan.id)
	local offset = Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
	local center = position
	if offset.Magnitude > range then
		center = root.Position + offset.Unit * range
	end
	local mines = plan.trapMines
	for index = 1, mines do
		local point = center
		if mines > 1 then
			local angle = (index - 1) * 2 * math.pi / mines
			point = center
				+ Vector3.new(math.cos(angle), 0, math.sin(angle)) * effects.mineSpreadStuds
		end
		ClassEffects.trap(cast.player, plan.id, point, {
			radius = plan.trapRadius or 0,
			seconds = plan.trapSeconds or 0,
			maxActive = plan.trapMax,
		}, function(list: { CombatService.MonsterInfo })
			local now = os.clock()
			for _, monster in list do
				local factor = plan.factor
				if factor then
					CombatService.hitMonster(cast.player, monster.id, factor, {
						attribute = cast.attribute,
						skillId = plan.id,
						indirect = true,
						critAdd = if plan.critAdd > 0 then plan.critAdd else nil,
						onResolved = function(info: CombatService.HitInfo)
							noteHit(cast, info, false)
							settle(cast)
						end,
					})
				end
				applyStatuses(cast, monster, now)
			end
		end)
	end
end

-- Reinigung: entfernt Verlangsamung und schädliche Wirkungen vom Wirkenden und heilt (Ziel „ally“ gilt als
-- der Wirkende selbst, wie bei den Heilungen).
local function runCleanse(cast: Cast)
	local plan = cast.plan
	local removed = CombatService.cleansePlayer(cast.player)
	if removed > 0 then
		awardRankXp(cast.player, plan.id, os.clock(), nil, 1)
	end
	local factor = plan.factor
	if factor then
		heal(
			cast.player,
			healAmount(cast.player, cast.found.character, plan.id, factor, cast.found.mainClass),
			cast.slot,
			plan.id,
			cast.player
		)
	end
end

-- Schutz vor dem tödlichen Treffer (Letzter Segen): einmalig, für die Dauer.
local function runWard(cast: Cast, now: number)
	local plan = cast.plan
	local seconds = plan.wardSeconds
	if seconds == nil then
		return
	end
	local recipients: { Player } = { cast.player }
	if plan.wardRadius then
		recipients = alliesWithin(cast.root.Position, plan.wardRadius)
	end
	for _, recipient in recipients do
		CombatService.applyPlayerStatus(recipient, "ward", 1, seconds)
		emit("WardGained", { player = recipient, skillId = plan.id, seconds = seconds, time = now })
	end
end

-- Führt die Wirkung eines angenommenen Einsatzes aus.
local function execute(cast: Cast, now: number)
	local plan = cast.plan
	local cfg = getConfig()
	local root = cast.root
	local monster = cast.monster
	local shape = plan.shape

	if shape == "strike" then
		if monster then
			local factor = plan.factor
			if factor then
				for _ = 1, plan.multiHit do
					CombatService.hitMonster(
						cast.player,
						monster.id,
						factor,
						hitOptions(cast, nil, nil)
					)
				end
			end
			applyStatuses(cast, monster, now)
			runPoison(cast, monster.id)
		end
	elseif shape == "circle" then
		local radius = plan.radius or 0
		local list: { CombatService.MonsterInfo } = {}
		for _, candidate in CombatService.monstersWithin(root.Position, radius) do
			if
				SkillGeometry.inCircle(root.Position, radius, candidate.position, candidate.radius)
			then
				table.insert(list, candidate)
			end
		end
		hitAll(cast, list, now)
	elseif shape == "sector" then
		-- Flächenkegel (Klassen-Skills): alle Gegner im Kegel vor der Figur.
		local direction = aimDirection(cast)
		local range = SkillCast.rangeOf(cfg, plan.id)
		local list: { CombatService.MonsterInfo } = {}
		for _, candidate in CombatService.monstersWithin(root.Position, range) do
			if
				SkillGeometry.inCone(
					root.Position,
					direction,
					plan.coneDegrees or 0,
					range,
					candidate.position,
					candidate.radius
				)
			then
				table.insert(list, candidate)
			end
		end
		hitAll(cast, list, now)
	elseif shape == "line" then
		local direction = aimDirection(cast)
		local wall = CombatService.wallDistance(root.Position, direction, plan.length or 0)
		local length = SkillGeometry.travel(plan.length or 0, wall, 0)
		local list: { CombatService.MonsterInfo } = {}
		for _, candidate in CombatService.monstersWithin(root.Position, length) do
			if
				SkillGeometry.inLine(
					root.Position,
					direction,
					length,
					cfg.cast.lineWidthStuds,
					candidate.position,
					candidate.radius
				)
			then
				table.insert(list, candidate)
			end
		end
		hitAll(cast, list, now)
	elseif shape == "cone" then
		local direction = aimDirection(cast)
		local range = SkillCast.rangeOf(cfg, plan.id)
		local candidates = CombatService.monstersWithin(root.Position, range)
		local byId: { [number]: CombatService.MonsterInfo } = {}
		for _, candidate in candidates do
			byId[candidate.id] = candidate
		end
		local hits = SkillGeometry.fanHits(
			root.Position,
			direction,
			plan.projectiles or 1,
			plan.coneDegrees or 0,
			range,
			targetsOf(candidates)
		)
		local factor = plan.factor
		for id, count in hits do
			if factor then
				for _ = 1, count do
					CombatService.hitMonster(cast.player, id, factor, hitOptions(cast, nil, nil))
				end
			end
			local info = byId[id]
			if info then
				applyStatuses(cast, info, now)
			end
		end
	elseif shape == "chain" then
		local chainFactor = plan.factor
		if monster and chainFactor then
			local jumps = plan.targets or 1
			local candidates =
				CombatService.monstersWithin(monster.position, cfg.cast.chainJumpRangeStuds * jumps)
			local order = SkillGeometry.chain(
				monster.id,
				targetsOf(candidates),
				jumps,
				cfg.cast.chainJumpRangeStuds
			)
			local loss = plan.lossPerJump or 0
			for index, id in order do
				local multiplier = math.max(0, 1 - loss) ^ (index - 1)
				CombatService.hitMonster(
					cast.player,
					id,
					chainFactor,
					hitOptions(cast, multiplier, nil)
				)
			end
		end
	elseif shape == "ground" then
		-- Ohne Zielpunkt (Fläche um die eigene Figur, Zielart "self") liegt die Mitte an der Figur.
		local position = cast.position
		if plan.targeting == "self" then
			position = root.Position
		end
		if position then
			local range = SkillCast.rangeOf(cfg, plan.id)
			local offset =
				Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z)
			local center = position
			if offset.Magnitude > range then
				center = root.Position + offset.Unit * range
			end
			runGroundZone(cast, center)
		end
	elseif shape == "dash" then
		if monster then
			local direction = SkillGeometry.direction(root.Position, monster.position)
			if direction then
				local flatDistance = Vector3.new(
					monster.position.X - root.Position.X,
					0,
					monster.position.Z - root.Position.Z
				).Magnitude
				local gap = flatDistance - monster.radius - cfg.cast.dashStopGapStuds
				moveAvatar(root, direction, math.max(0, math.min(gap, plan.distance or 0)))
			end
			local factor = plan.factor
			if factor then
				for _ = 1, plan.multiHit do
					CombatService.hitMonster(
						cast.player,
						monster.id,
						factor,
						hitOptions(cast, nil, nil)
					)
				end
			end
			applyStatuses(cast, monster, now)
		end
	elseif shape == "hopShot" then
		if monster then
			local away = SkillGeometry.direction(monster.position, root.Position)
				or SkillGeometry.flatten(-root.CFrame.LookVector)
				or -FALLBACK_LOOK
			moveAvatar(root, away, plan.distance or 0)
			local factor = plan.factor
			if factor then
				CombatService.hitMonster(
					cast.player,
					monster.id,
					factor,
					hitOptions(cast, nil, nil)
				)
			end
			applyStatuses(cast, monster, now)
		end
	elseif shape == "teleport" then
		local direction = SkillGeometry.flatten(root.CFrame.LookVector) or FALLBACK_LOOK
		moveAvatar(root, direction, plan.distance or 0)
	elseif shape == "buff" then
		applyBuff(cast, now)
	elseif shape == "taunt" then
		runTaunt(cast)
	elseif shape == "hide" then
		CombatService.hidePlayer(cast.player, plan.hideSeconds or 0, plan.dropsAggro)
	elseif shape == "reveal" then
		CombatService.revealWithin(
			cast.player,
			root.Position,
			plan.revealRadius or 0,
			plan.revealSeconds or 0
		)
	elseif shape == "summon" then
		runSummon(cast)
	elseif shape == "debuff" then
		runDebuff(cast)
	elseif shape == "trap" then
		runTrap(cast)
	elseif shape == "cleanse" then
		runCleanse(cast)
	elseif shape == "ward" then
		runWard(cast, now)
	elseif shape == "stance" then
		local seconds = plan.stanceSeconds or 0
		cast.session.stanceUntil = now + seconds
		cast.session.stanceFactor = plan.factor or 0
		cast.session.stanceAttribute = cast.attribute
	elseif shape == "shield" then
		local _, humanoid = avatarOf(cast.player)
		local fraction = plan.shieldFraction
		local seconds = plan.shieldSeconds
		if humanoid and fraction and seconds then
			local amount = humanoid.MaxHealth * fraction
			local recipients: { Player } = { cast.player }
			if plan.shieldRadius then
				recipients = alliesWithin(root.Position, plan.shieldRadius)
			end
			for _, recipient in recipients do
				local session = sessionOf(recipient)
				session.shieldAmount = amount
				session.shieldExpiresAt = now + seconds
				publishBuffs(recipient, session, now)
				emit("ShieldGained", {
					player = recipient,
					skillId = plan.id,
					amount = amount,
					seconds = seconds,
				})
			end
		end
	elseif shape == "heal" then
		local factor = plan.factor
		if factor then
			heal(
				cast.player,
				healAmount(cast.player, cast.found.character, plan.id, factor, cast.found.mainClass),
				cast.slot,
				plan.id,
				cast.player
			)
		end
	elseif shape == "healZone" then
		runHealZone(cast)
	end
end

-- Nach der Wirkung: Gutschrift des Einsatzes, Erstattung, Boni für den Anwender, Support-Einsatz vormerken.
local function finishCast(cast: Cast, now: number, cost: number, resource: string)
	local plan = cast.plan
	local player = cast.player
	settle(cast)
	if plan.refundFraction > 0 and (cast.hitAny or cast.category ~= "damage") then
		gainResource(player, resource, cost * plan.refundFraction)
	end
	local session = cast.session
	local _, humanoid = avatarOf(player)
	if plan.selfShieldFraction and plan.selfShieldSeconds and humanoid then
		local amount = humanoid.MaxHealth * plan.selfShieldFraction
		if session.shieldExpiresAt <= now or amount > session.shieldAmount then
			session.shieldAmount = amount
		end
		session.shieldExpiresAt = math.max(session.shieldExpiresAt, now + plan.selfShieldSeconds)
		publishBuffs(player, session, now)
	end
	if plan.selfSpeedValue and plan.selfSpeedSeconds then
		CombatService.applyPlayerStatus(player, "haste", plan.selfSpeedValue, plan.selfSpeedSeconds)
	end
	local reduction = plan.selfReductionValue
	local reductionSeconds = plan.selfReductionSeconds
	if reduction and reductionSeconds then
		local current = session.reductionBuff
		local value = reduction
		if current and current.expiresAt > now then
			value = math.max(current.value, reduction)
		end
		session.reductionBuff = { value = value, expiresAt = now + reductionSeconds }
	end
	if cast.category == "support" then
		session.pendingSupport[plan.id] =
			{ expiresAt = now + getConfig().rankUse.supportWindowSeconds }
	end
end

-- Einsatz -----------------------------------------------------------------------------------------

local function reject(player: Player, slot: number, skillId: string?, code: string)
	-- Abklingzeit-Ablehnungen sind normal (Tasten halten) und melden wir nicht (wie beim Basisangriff).
	if code == "cooldown" then
		return
	end
	emit("SkillRejected", { player = player, slot = slot, skillId = skillId, code = code })
	feedback(player, "Rejected", slot, skillId or "", 0, code)
end

-- Prüft eine Einsatz-Absicht. phase "start": Prüfung vor Aufladung/Wirkung; phase "finish": Wiederholung nach
-- der Aufladung (Ziel tot, Slot geändert, Ressource weg … bricht ab, ohne Kosten und Abklingzeit).
local function attempt(
	player: Player,
	slot: number,
	targetId: number?,
	position: Vector3?,
	phase: string
)
	local now = os.clock()
	local session = sessionOf(player)
	local function finishFailed(skillId: string?, code: string)
		if phase == "finish" then
			session.casting = false
			emit("SkillCancelled", { player = player, slot = slot, skillId = skillId, code = code })
			feedback(player, "Cancelled", slot, skillId or "", 0, code)
		else
			reject(player, slot, skillId, code)
		end
	end

	local found = lookup(player)
	if found == nil then
		if phase == "finish" then
			session.casting = false
		end
		return
	end
	local cfg = getConfig()
	local skillId = SkillRules.slotSkill(found.state, slot)
	local root, humanoid = avatarOf(player)
	if skillId == nil or root == nil or humanoid == nil then
		finishFailed(skillId, if skillId == nil then "emptySlot" else "dead")
		return
	end
	local rank = SkillRules.usableRank(cfg, found.state, found.context, skillId)
	local castSkill = SkillRules.castOf(cfg, skillId)
	local info = SkillRules.skillInfo(cfg, skillId)
	if castSkill == nil or info == nil or not info.supported then
		-- Klassen-Skill ohne Ausführung im Server (Beschwörung, Falle, Spott …) oder passiv: ohne Kosten ablehnen.
		finishFailed(skillId, "unsupported")
		return
	end
	local pools = refreshPools(player, session, now)
	if pools == nil then
		finishFailed(skillId, "noCharacter")
		return
	end
	local bonuses = SkillBonus.unlocked(cfg.bonuses, skillId, rank)
	local costFactor, cooldownFactor = SkillCast.bonusFactors(bonuses)
	local gear = CharacterService.gear(player)
	if gear then
		cooldownFactor -= gear.cooldownRecovery -- Unikat-Wirkung (T-0054)
	end
	local cost = SkillRules.resourceCost(cfg, skillId, found.character.level, costFactor)
	local resource = SkillCast.resourceOf(cfg, skillId)
	local plan = SkillCast.applyBonuses(SkillCast.plan(cfg, skillId, rank), bonuses)

	local monster = if targetId then CombatService.getMonster(targetId) else nil
	local aimAvailable = false
	local distance: number? = nil
	if castSkill.targeting == "target" then
		aimAvailable = monster ~= nil
		if monster then
			distance = math.max(0, (root.Position - monster.position).Magnitude - monster.radius)
		end
	elseif castSkill.targeting == "ground" then
		aimAvailable = position ~= nil
		if position then
			distance =
				Vector3.new(position.X - root.Position.X, 0, position.Z - root.Position.Z).Magnitude
		end
	end

	local ok, code = SkillCast.checkUse(cfg, {
		skillId = skillId,
		alive = true,
		stunned = false,
		casting = phase == "start" and session.casting,
		learnedRank = rank,
		now = now,
		cooldowns = session.cooldowns,
		resource = SkillCast.available(pools, resource),
		cost = cost,
		targeting = castSkill.targeting,
		aimAvailable = aimAvailable,
		distance = distance,
		range = SkillCast.rangeOf(cfg, skillId, plan.rangeAdd),
		lineOfSight = function(): boolean
			return monster ~= nil and CombatService.lineOfSight(root.Position, monster.position)
		end,
	})
	if not ok then
		finishFailed(skillId, code)
		return
	end

	if plan.requiresHidden and not CombatService.isHidden(player) then
		finishFailed(skillId, "notHidden") -- nur aus dem Verborgenen einsetzbar (z. B. Großer Coup)
		return
	end
	if phase == "start" and plan.chargeSeconds > 0 then
		-- Aufladen: Kosten und Abklingzeit zählen erst beim Auslösen (stirbt das Ziel vorher, entfallen sie).
		session.casting = true
		emit(
			"SkillCharging",
			{ player = player, slot = slot, skillId = skillId, seconds = plan.chargeSeconds }
		)
		feedback(player, "Charging", slot, skillId, plan.chargeSeconds, "")
		local castLayer = LayerWorld.layerOfPlayer(player)
		task.delay(plan.chargeSeconds, function()
			if player.Parent == nil then
				return
			end
			-- Ebene gewechselt (T-0053): das Aufladen verfällt ohne Kosten.
			if LayerWorld.layerOfPlayer(player) ~= castLayer then
				session.casting = false
				emit(
					"SkillCancelled",
					{ player = player, slot = slot, skillId = skillId, code = "noTarget" }
				)
				feedback(player, "Cancelled", slot, skillId, 0, "noTarget")
				return
			end
			attempt(player, slot, targetId, position, "finish")
		end)
		return
	end

	-- Annehmen: Kosten abziehen, Abklingzeit starten, Wirkung ausführen.
	local spent = SkillCast.spend(pools, resource, cost, now, cfg.energy.regenDelaySeconds)
	if spent == nil then
		finishFailed(skillId, "noResource")
		return
	end
	session.pools = spent
	session.casting = false
	session.cooldowns = SkillCast.commit(cfg, session.cooldowns, skillId, rank, now, cooldownFactor)
	local summary = CharacterService.summary(player)
	if summary then
		publishPools(player, spent, capsOf(summary))
	end
	local cooldown = SkillCast.cooldownSeconds(cfg, skillId, rank, cooldownFactor)
	CombatService.markCombat(player, "skillUsed")
	emit("SkillUsed", {
		player = player,
		slot = slot,
		skillId = skillId,
		rank = rank,
		position = root.Position,
		targetId = if monster then monster.id else nil,
	})
	feedback(player, "Cast", slot, skillId, cooldown, "")
	local cast: Cast = {
		bonuses = bonuses,
		category = categoryOf(skillId),
		candidates = {},
		settled = false,
		hitAny = false,
		rageGranted = false,
		player = player,
		session = session,
		found = found,
		slot = slot,
		plan = plan,
		root = root,
		monster = monster,
		position = position,
		attribute = SkillCast.attributeOf(cfg, skillId, found.mainClass),
	}
	execute(cast, now)
	finishCast(cast, now, cost, resource)
end

local function onUseSkill(player: Player, ...: any)
	local slot: number, targetId: number?, position: Vector3? = ...
	attempt(player, slot, targetId, position, "start")
end

-- Zusatzwerte für den CombatService ----------------------------------------------------------------

local modifiers: CombatService.Modifiers = {
	outgoingMultiplier = function(player: Player): number
		local session = sessions[player]
		local buff = if session then session.damageBuff else nil
		if buff and buff.expiresAt > os.clock() then
			return 1 + buff.value
		end
		return 1
	end,
	attackSpeedBonus = function(player: Player): number
		local session = sessions[player]
		local buff = if session then session.speedBuff else nil
		if buff and buff.expiresAt > os.clock() then
			return buff.value
		end
		return 0
	end,
	absorb = function(player: Player, amount: number, sourceId: number): number
		local session = sessions[player]
		if session == nil then
			return amount
		end
		local now = os.clock()
		-- Konterhaltung: Treffer in der Haltung richten keinen Schaden an und werden gekontert.
		if session.stanceUntil > now then
			if session.stanceFactor > 0 then
				CombatService.hitMonster(player, sourceId, session.stanceFactor, {
					attribute = session.stanceAttribute,
					skillId = STANCE_COUNTER_SKILL,
				})
			end
			return 0
		end
		-- Schadensminderung (Klassen-Skills) wirkt vor dem Schild.
		local reduction = session.reductionBuff
		if reduction and reduction.expiresAt > now then
			amount *= math.max(0, 1 - reduction.value)
		end
		if session.shieldExpiresAt > now and session.shieldAmount > 0 then
			local absorbed = math.min(session.shieldAmount, amount)
			session.shieldAmount -= absorbed
			amount -= absorbed
			publishBuffs(player, session, now)
		end
		return amount
	end,
}

-- Takt: Ressourcen regenerieren, Anzeige-Attribute pflegen, abgelaufene Wirkungen löschen ----------

-- Support-Einsätze (Schild, Buff, ...) bringen Rang-XP, sobald der Spieler binnen des Fensters im Kampf ist und
-- ein gültiger Gegner ihn bedroht (höchster Gegnerfaktor); sonst verfällt der Einsatz.
local function checkSupport(player: Player, session: Session, now: number)
	if next(session.pendingSupport) == nil then
		return
	end
	local cfg = getConfig()
	local character = CharacterService.get(player)
	local root = avatarOf(player)
	local inCombat = CombatService.inCombat(player)
	for skillId, pending in session.pendingSupport do
		if now > pending.expiresAt or character == nil or root == nil then
			session.pendingSupport[skillId] = nil
		elseif inCombat then
			local bestFactor = 0
			local radius = cfg.rankUse.supportThreatRadiusStuds
			for _, candidate in CombatService.monstersWithin(root.Position, radius) do
				local engagement = CombatService.engagement(candidate.id, player)
				if
					engagement
					and SkillProgress.enemyValid(
						cfg.rankUse,
						engagement.canAttack,
						engagement.state,
						engagement.threatOnPlayer,
						false
					)
				then
					bestFactor = math.max(
						bestFactor,
						SkillProgress.enemyFactor(
							cfg.rankUse,
							engagement.level - character.level,
							engagement.elite,
							engagement.boss
						)
					)
				end
			end
			if bestFactor > 0 then
				session.pendingSupport[skillId] = nil
				awardRankXp(player, skillId, now, nil, bestFactor)
			end
		end
	end
end

local function tickPlayer(player: Player)
	local session = sessions[player]
	if session == nil then
		return
	end
	local now = os.clock()
	checkSupport(player, session, now)
	local pools, caps = refreshPools(player, session, now)
	if pools and caps then
		publishPools(player, pools, caps)
	end
	publishBuffs(player, session, now)
end

local function tickLoop()
	local interval = getConfig().cast.resourceTickSeconds
	while true do
		task.wait(interval)
		for _, player in Players:GetPlayers() do
			local ok, err = pcall(tickPlayer, player)
			if not ok then
				warn(string.format("%s Takt: %s", LOG_PREFIX, tostring(err)))
			end
		end
		for monsterId in controlAt do
			if CombatService.getMonster(monsterId) == nil then
				controlAt[monsterId] = nil
			end
		end
		for _, session in sessions do
			for monsterId in session.budget do
				if CombatService.getMonster(monsterId) == nil then
					session.budget[monsterId] = nil
				end
			end
		end
	end
end

local function watchPlayer(player: Player)
	sessionOf(player)
	local function onAvatar(avatar: Model)
		local session = sessionOf(player)
		-- Neue Figur: Ressourcen voll, Wirkungen weg.
		clearEffects(session)
		session.pools = nil
		local humanoid = avatar:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Connect(function()
				clearEffects(session)
				publishBuffs(player, session, os.clock())
			end)
		end
	end
	player.CharacterAdded:Connect(onAvatar)
	if player.Character then
		task.spawn(onAvatar, player.Character)
	end
end

-- Lädt und prüft skills.json, skillCast.json und classes.json, legt die Handler an und verbindet sich mit
-- CombatService. Einmal aus Bootstrap aufrufen, nach CombatService.start. Fehlerhafte Daten brechen den
-- Serverstart ab.
function SkillService.start(): ()
	assert(not started, "SkillService.start wurde zweimal aufgerufen")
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
	local loadedCombat, combatError = CombatRules.load(
		balanceModule("combat"),
		CombatRules.primaryAttributes(loadedRules.classes)
	)
	if loadedCombat == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(combatError)), 0)
	end
	combat = loadedCombat
	local loadedConfig, configError = SkillRules.load(
		balanceModule("skills"),
		balanceModule("skillCast"),
		balanceModule("classes"),
		balanceModule("classSkills"),
		balanceModule("skillBonuses")
	)
	if loadedConfig == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(configError)), 0)
	end
	config = loadedConfig
	if loadedConfig.classEffects then
		ClassEffects.configure(loadedConfig.classEffects)
	end

	RemoteGateway.on("LearnSkill", function(player: Player, ...: any): ...any
		local skillId: string = ...
		return SkillService.learn(player, skillId)
	end)
	RemoteGateway.on("AssignSkillSlot", function(player: Player, ...: any): ...any
		local slot: number, skillId: string? = ...
		return SkillService.assign(player, slot, skillId)
	end)
	RemoteGateway.on("ForgetSkill", function(player: Player, ...: any): ...any
		local skillId: string = ...
		return SkillService.forget(player, skillId)
	end)
	RemoteGateway.on("ResetSkills", function(player: Player): ...any
		return SkillService.reset(player)
	end)
	RemoteGateway.on("GetSkills", function(player: Player): ...any
		return SkillService.getView(player)
	end)
	RemoteGateway.on("UseSkill", onUseSkill)

	CombatService.setModifiers(modifiers)
	CombatService.onEvent(function(eventName: string, data: { [string]: any })
		if eventName == "LevelUp" and typeof(data.player) == "Instance" then
			pushView(data.player :: Player)
		elseif typeof(data.player) == "Instance" then
			local player = data.player :: Player
			local cfg = getConfig()
			if eventName == "HitLanded" and data.skillId == nil and (data.amount :: number) > 0 then
				-- Direkter Treffer des Basisangriffs: Wut.
				gainResource(player, "rage", cfg.rage.gainBasicHit)
			elseif eventName == "PlayerStruck" then
				local _, humanoid = avatarOf(player)
				if humanoid then
					gainResource(
						player,
						"rage",
						SkillCast.rageFromHitTaken(cfg, data.amount :: number, humanoid.MaxHealth)
					)
				end
			end
		end
	end)
	PlayerData.onLoaded(function(player: Player)
		pushView(player)
	end)
	-- Klassenwechsel, Rangaufstieg, Kombination: Klassen-Skills, die nicht mehr freigeschaltet sind, verlassen
	-- die Slots (die Slots bleiben leer, nichts geht verloren), dann bekommt der Client die neue Ansicht.
	ClassService.onEvent(function(eventName: string, data: { [string]: any })
		if eventName ~= "ClassesChanged" or typeof(data.player) ~= "Instance" then
			return
		end
		local player = data.player :: Player
		local found = lookup(player)
		if found then
			local pruned, removed =
				SkillRules.pruneClassSlots(getConfig(), found.state, found.context)
			if removed then
				found.data.skills = pruned
			end
		end
		pushView(player)
	end)

	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		sessions[player] = nil
		warnedCorrupt[player] = nil
	end)
	task.spawn(tickLoop)
end

return SkillService

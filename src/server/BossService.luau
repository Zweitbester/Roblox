--!strict
-- BossService: Themen-Boss Urahn Knorrmahd (T-0027, design/systems/boss-knorrmahd.md, D-0009).
-- Regeln und Zahlen: Shared.BossRules (getestet) und data/balance/bosses.json (scaling, profiles.knorrmahd);
-- technische Maße: data/balance/encounters.json (boss). Dieses Modul verbindet sie mit der Welt:
--  * Arena aus den Teilen mit Tag `BossArena` (Zeichen B), Themen-Tor aus `ThemeGate` (Zeichen T);
--  * Boss als Gegner des CombatService (Modell und Animationen: MonsterView, data/world/monsterVisuals.json);
--  * 3 Phasen, 3 s Unverwundbarkeit beim Wechsel, Brutwelle (Wurzelkriecher), Wurzelruf, Stampfer, Wurzelhieb,
--    Skalierung nach Teilnehmerzahl (höchstens 20), Siegel nach 60 s, Neuskalierung, Wut;
--  * Sieg: Erfahrung und Klassenpunkte für berechtigte Teilnehmer, Themen-Tor öffnet, Respawn nach respawnHours.
-- Weltzustand (serverübergreifend, Phase 3): nur als Hook. BossService.setWorldState(provider) speichert und
-- lädt den Zeitpunkt des ersten Siegs; ohne Anbieter gilt der Zustand nur für diesen Server.
-- Hooks: BossService.onEvent(listener) meldet BossSpawned, BossFightStarted, BossPhase, BossRescaled,
-- BossDefeated, BossReset, GateChanged. Im Studio läuft der Respawn nach encounters.boss.studioRespawnSeconds.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local BossRules = require(ReplicatedStorage.Shared.BossRules)
local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local Progression = require(ReplicatedStorage.Shared.Progression)
local SkillGeometry = require(ReplicatedStorage.Shared.SkillGeometry)
local CharacterService = require(script.Parent.CharacterService)
local ClassService = require(script.Parent.ClassService)
local CombatService = require(script.Parent.CombatService)
local DeathService = require(script.Parent.DeathService)
local GateView = require(script.Parent.GateView)
local LayerWorld = require(script.Parent.LayerWorld)
local MonsterTypes = require(script.Parent.MonsterTypes)
local Telegraph = require(script.Parent.Telegraph)

local LOG_PREFIX = "[BossService]"
local BOSS_ID = "knorrmahd"
local TAG_ARENA = "BossArena"
local TAG_GATE = "ThemeGate"
local GATE_ATTRIBUTE = GateView.STATE_ATTRIBUTE
local SECONDS_PER_HOUR = 3600
local SECONDS_PER_MINUTE = 60

type Listener = (eventName: string, data: { [string]: any }) -> ()

-- Anbieter für den serverübergreifenden Weltzustand (Phase 3). winAt = Unix-Sekunden des ersten Siegs im
-- Zyklus oder nil. Beide Funktionen dürfen yielden.
export type WorldState = {
	loadWin: (themeIndex: number) -> number?,
	saveWin: (themeIndex: number, winAt: number?) -> (),
}

type Participant = {
	joinedAt: number,
	presenceSeconds: number,
	lastSeenAliveAt: number,
	lastContributionAt: number?,
}

local BossService = {}

local config: BossRules.Config? = nil
local encounters: any = nil
local forest: ForestRules.Config? = nil
local started = false
local listeners: { Listener } = {}
local worldState: WorldState? = nil
local random = Random.new()

local arenaParts: { BasePart } = {}
local arenaCenter = Vector3.zero
local arenaRadius = 0
local bossId: number? = nil
local bossDef: ForestRules.MonsterDef? = nil
local bossHome = Vector3.zero
local noAggroUntil = 0

local fight: BossRules.Fight? = nil
local rescale: BossRules.Rescale = { n = 1, pendingLowerSince = nil }
local participants: { [Player]: Participant } = {}
local nMax = 1
local noneAliveSince: number? = nil
local lastTickAt = 0
local generation = 0 -- zählt hoch bei Phasenwechsel und Neustart: ältere Vorwarnungen verfallen
local activeTelegraphs: { () -> () } = {}
local adds: { [number]: boolean } = {}
local winAt: number? = nil
local gateParts: { Instance } = {}
local gateState: BossRules.GateState = "closed"

local function getConfig(): BossRules.Config
	return assert(config, "BossService.start wurde nicht aufgerufen")
end

function BossService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

function BossService.setWorldState(provider: WorldState): ()
	worldState = provider
end

local function balanceModule(name: string): any
	return require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name) :: ModuleScript
	)
end

-- Arena und Tor ----------------------------------------------------------------------------------------

local function inArena(position: Vector3): boolean
	for _, part in arenaParts do
		local local3 = part.CFrame:PointToObjectSpace(position)
		if math.abs(local3.X) <= part.Size.X / 2 and math.abs(local3.Z) <= part.Size.Z / 2 then
			return true
		end
	end
	return false
end

local function livingInArena(): { Player }
	local list: { Player } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if
			root
			and root:IsA("BasePart")
			and humanoid
			and humanoid.Health > 0
			and inArena(root.Position)
		then
			table.insert(list, player)
		end
	end
	return list
end

local function findArena(layerFolder: Instance): boolean
	arenaParts = {}
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, instance in CollectionService:GetTagged(TAG_ARENA) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(layerFolder) then
			table.insert(arenaParts, instance)
			minX = math.min(minX, instance.Position.X - instance.Size.X / 2)
			maxX = math.max(maxX, instance.Position.X + instance.Size.X / 2)
			minZ = math.min(minZ, instance.Position.Z - instance.Size.Z / 2)
			maxZ = math.max(maxZ, instance.Position.Z + instance.Size.Z / 2)
		end
	end
	if #arenaParts == 0 then
		return false
	end
	arenaCenter = Vector3.new((minX + maxX) / 2, 0, (minZ + maxZ) / 2)
	arenaRadius = math.min(maxX - minX, maxZ - minZ) / 2
	if arenaRadius < getConfig().arenaMinRadius then
		warn(
			string.format(
				"%s Arena hat nur %.0f Studs Radius (Vorgabe mindestens %d)",
				LOG_PREFIX,
				arenaRadius,
				getConfig().arenaMinRadius
			)
		)
	end
	return true
end

local function applyGate(state: BossRules.GateState)
	local changed = state ~= gateState
	gateState = state
	local color: { number } = encounters.boss.gateColor
	local look: GateView.Look = {
		closedTransparency = encounters.boss.gateClosedTransparency,
		openTransparency = encounters.boss.gateOpenTransparency,
		color = Color3.fromRGB(color[1], color[2], color[3]),
	}
	for _, instance in gateParts do
		GateView.apply(instance, state, look)
	end
	Workspace:SetAttribute(GATE_ATTRIBUTE .. getConfig().themeIndex, state)
	if changed then
		emit("GateChanged", { state = state, themeIndex = getConfig().themeIndex })
	end
end

-- Zustand des Themen-Tors (closed, open, awakeningSoon).
function BossService.gateState(): BossRules.GateState
	return gateState
end

-- Kampf ---------------------------------------------------------------------------------------------

local function aliveAdds(): number
	local count = 0
	for _ in adds do
		count += 1
	end
	return count
end

local function setBarkSkin()
	if bossId then
		CombatService.setModelAttribute(bossId, "BarkSkin", aliveAdds() > 0)
	end
end

local function cancelTelegraphs()
	for _, cancel in activeTelegraphs do
		cancel()
	end
	activeTelegraphs = {}
	if bossId then
		CombatService.cancelAttack(bossId)
	end
end

local function currentN(): number
	return rescale.n
end

local function elapsed(now: number): number
	local current = fight
	return if current then now - current.startedAt else 0
end

local function weaponDamage(abilityFactor: number, now: number): number
	local current = fight
	local phase = if current then current.phase else 1
	return BossRules.weaponDamage(
		getConfig(),
		CombatService.rules().derived,
		currentN(),
		phase,
		abilityFactor,
		elapsed(now)
	)
end

local function hurt(player: Player, abilityFactor: number, now: number)
	local id = bossId
	if id then
		CombatService.hurtPlayerFrom(
			id,
			getConfig().level,
			player,
			weaponDamage(abilityFactor, now),
			true
		)
	end
end

local function track(cancel: () -> ())
	table.insert(activeTelegraphs, cancel)
end

local function groundPoint(position: Vector3): Vector3
	return Vector3.new(position.X, CombatService.groundHeight(position.X, position.Z), position.Z)
end

-- Nach Ablauf der Vorwarnung: nur wenn der Kampf noch derselbe ist (kein Phasenwechsel, kein Neustart).
local function afterTelegraph(seconds: number, action: () -> ())
	local expected = generation
	task.delay(seconds, function()
		if generation == expected and bossId ~= nil and fight ~= nil then
			action()
		end
	end)
end

local function startSingleHit(ability: BossRules.BossAbility, state: CombatService.MonsterState)
	local targetId = state.targetUserId
	local target = if targetId then Players:GetPlayerByUserId(targetId) else nil
	local root = if target and target.Character
		then target.Character:FindFirstChild("HumanoidRootPart")
		else nil
	if not (root and root:IsA("BasePart")) then
		return
	end
	local direction = SkillGeometry.direction(state.position, root.Position) or Vector3.new(0, 0, 1)
	local origin = groundPoint(state.position)
	local width: number = encounters.boss.singleHitWidthStuds
	local range: number = ability.rangeStuds or getConfig().attackRange
	track(Telegraph.line(origin, direction, range, width, ability.telegraphSeconds))
	local factor = ability.damageFactor or 1
	afterTelegraph(ability.telegraphSeconds, function()
		local body: number = encounters.playerBodyRadius
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local hit = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
			if
				hit
				and hit:IsA("BasePart")
				and humanoid
				and humanoid.Health > 0
				and SkillGeometry.inLine(origin, direction, range, width, hit.Position, body)
			then
				hurt(player, factor, os.clock())
			end
		end
	end)
end

local function startArea(ability: BossRules.BossAbility, state: CombatService.MonsterState)
	local center = groundPoint(state.position)
	local radius: number = ability.radiusStuds
	track(Telegraph.circle(center, radius, ability.telegraphSeconds))
	local factor = ability.damageFactor or 1
	afterTelegraph(ability.telegraphSeconds, function()
		for _, player in CombatService.playersWithin(center, radius) do
			hurt(player, factor, os.clock())
		end
	end)
end

local function startMarkers(ability: BossRules.BossAbility)
	local present = livingInArena()
	if #present == 0 then
		return
	end
	local count = BossRules.markerCount(getConfig(), currentN(), ability.extraMarkers)
	local radius: number = ability.radiusStuds
	local factor = ability.damageFactor or 1
	local centers: { Vector3 } = {}
	for index = 1, count do
		-- Zufällige Spieler; bei mehr Markierungen als Spielern bekommt mancher mehrere.
		local player =
			present[(math.floor(random:NextNumber() * #present) + index - 1) % #present + 1]
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			table.insert(centers, groundPoint(root.Position))
		end
	end
	for _, center in centers do
		track(Telegraph.circle(center, radius, ability.telegraphSeconds))
	end
	afterTelegraph(ability.telegraphSeconds, function()
		for _, center in centers do
			for _, player in CombatService.playersWithin(center, radius) do
				hurt(player, factor, os.clock())
				if ability.slowFactor then
					CombatService.applyPlayerSlow(player, ability.slowFactor, ability.slowSeconds)
				end
			end
		end
	end)
end

local function spawnAdd(position: Vector3)
	local c = getConfig()
	local def = assert(forest, "Wald-Regeln nicht geladen").monsters[c.summonMonsterId]
	if def == nil then
		return
	end
	local spec: MonsterTypes.Spawn = {
		def = def,
		level = c.summonLevel,
		position = position,
		hidden = false,
		grantsXp = false,
	}
	local addId: number? = nil
	spec.onDied = function(info: MonsterTypes.DeathInfo)
		adds[info.id] = nil
		setBarkSkin()
	end
	addId = CombatService.spawnMonster(spec)
	if addId then
		adds[addId] = true
		for player in participants do
			CombatService.addThreat(addId, player, encounters.spawn.aggroThreat)
		end
		setBarkSkin()
	end
end

local function startSummon(ability: BossRules.BossAbility)
	local c = getConfig()
	local count = BossRules.summonCount(c, currentN(), aliveAdds())
	if count <= 0 then
		return
	end
	local markerRadius: number = encounters.boss.summonMarkerRadiusStuds
	local rim = arenaRadius * encounters.boss.summonRimFraction
	local spots: { Vector3 } = {}
	for _ = 1, count do
		local angle = random:NextNumber() * math.pi * 2
		local point = arenaCenter + Vector3.new(math.cos(angle) * rim, 0, math.sin(angle) * rim)
		local spot = groundPoint(point)
		table.insert(spots, spot)
		track(Telegraph.circle(spot, markerRadius, ability.telegraphSeconds))
	end
	-- Die Welle erscheint auch, wenn die Adds der letzten Welle inzwischen gefallen sind.
	afterTelegraph(ability.telegraphSeconds, function()
		for _, spot in spots do
			if aliveAdds() < c.summonMaxAlive then
				spawnAdd(spot)
			end
		end
	end)
end

local function runAbility(ability: BossRules.BossAbility, state: CombatService.MonsterState)
	local isMelee = ability.kind == "singleHit" or ability.kind == "areaCircle"
	CombatService.announceAttack(state.id, ability.telegraphSeconds, not isMelee)
	if ability.kind == "singleHit" then
		startSingleHit(ability, state)
	elseif ability.kind == "areaCircle" then
		startArea(ability, state)
	elseif ability.kind == "groundMarkers" then
		startMarkers(ability)
	elseif ability.kind == "summonWave" then
		startSummon(ability)
	end
end

local function clearAdds()
	for addId in adds do
		CombatService.despawn(addId)
	end
	adds = {}
	setBarkSkin()
end

-- Neustart nach gescheitertem Kampf: Boss heilt voll, Adds verschwinden, Siegel öffnet.
local function resetFight()
	generation += 1
	cancelTelegraphs()
	clearAdds()
	fight = nil
	participants = {}
	noneAliveSince = nil
	rescale = { n = 1, pendingLowerSince = nil }
	nMax = 1
	local id = bossId
	if id then
		CombatService.setMaxHp(id, BossRules.maxHp(getConfig(), CombatService.rules().derived, 1))
		CombatService.setHpFraction(id, 1)
		CombatService.resetThreat(id)
		CombatService.moveMonster(id, bossHome)
		CombatService.setModelAttribute(id, "Phase", 1)
		CombatService.setModelAttribute(id, "Invulnerable", false)
	end
	emit("BossReset", {})
end

local function addParticipant(player: Player, now: number)
	if participants[player] == nil then
		participants[player] = {
			joinedAt = now,
			presenceSeconds = 0,
			lastSeenAliveAt = now,
			lastContributionAt = nil,
		}
		local id = bossId
		if id then
			CombatService.addThreat(id, player, encounters.spawn.aggroThreat)
		end
	end
end

local function startFight(now: number)
	if fight ~= nil or bossId == nil then
		return
	end
	local c = getConfig()
	fight = BossRules.newFight(c, now)
	lastTickAt = now
	participants = {}
	for _, player in livingInArena() do
		addParticipant(player, now)
	end
	local n = 0
	for _ in participants do
		n += 1
	end
	n = BossRules.clampCount(c, math.max(1, n))
	rescale = { n = n, pendingLowerSince = nil }
	nMax = n
	CombatService.setMaxHp(bossId :: number, BossRules.maxHp(c, CombatService.rules().derived, n))
	emit("BossFightStarted", { n = n, bossId = c.bossId })
end

local function onPhaseChange(newPhase: number, now: number)
	local c = getConfig()
	generation += 1
	cancelTelegraphs()
	local id = bossId
	if id then
		CombatService.setModelAttribute(id, "Phase", newPhase)
		CombatService.setModelAttribute(id, "Invulnerable", true)
		task.delay(c.invulnerableSeconds, function()
			if bossId == id then
				CombatService.setModelAttribute(id, "Invulnerable", false)
			end
		end)
	end
	emit("BossPhase", { phase = newPhase, nameKey = c.phases[newPhase].nameKey, at = now })
end

-- Anzahl der Teilnehmer, die zählen: anwesend und am Leben oder höchstens returnWindowSeconds weg.
local function countParticipants(now: number): number
	local count = 0
	for _, entry in participants do
		if now - entry.lastSeenAliveAt <= getConfig().returnWindowSeconds then
			count += 1
		end
	end
	return count
end

-- Boss-KI, einmal je Takt (vom CombatService aufgerufen).
local function brain(monsterId: number, now: number)
	local c = getConfig()
	local state = CombatService.monsterState(monsterId)
	if state == nil then
		return
	end
	local present = livingInArena()

	if fight == nil then
		CombatService.setLookTarget(monsterId, nil)
		if now < noAggroUntil then
			return
		end
		for _, player in present do
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if
				root
				and root:IsA("BasePart")
				and (root.Position - state.position).Magnitude <= c.aggroRange
			then
				startFight(now)
				break
			end
		end
		return
	end
	local current = fight :: BossRules.Fight

	-- Anwesenheit, Beitritt vor dem Siegel
	local dt = math.max(0, now - lastTickAt)
	lastTickAt = now
	local sealed = BossRules.isSealed(c, current.startedAt, now)
	for _, player in present do
		if participants[player] == nil and not sealed then
			addParticipant(player, now)
		end
		local entry = participants[player]
		if entry then
			entry.presenceSeconds += dt
			entry.lastSeenAliveAt = now
		end
	end

	-- Neuskalierung
	local derived = CombatService.rules().derived
	if BossRules.rescale(c, rescale, countParticipants(now), now) then
		CombatService.setMaxHp(monsterId, BossRules.maxHp(c, derived, rescale.n))
		nMax = math.max(nMax, rescale.n)
		emit("BossRescaled", { n = rescale.n })
	end

	-- Kampf gescheitert?
	local anyAlive = false
	for player in participants do
		if table.find(present, player) then
			anyAlive = true
		end
	end
	if anyAlive then
		noneAliveSince = nil
	else
		noneAliveSince = noneAliveSince or now
		if BossRules.isFailed(c, noneAliveSince, now) then
			resetFight()
			return
		end
	end

	-- Phase
	local newPhase = BossRules.advance(c, current, state.hp / state.maxHp, now)
	if newPhase then
		onPhaseChange(newPhase, now)
	end

	-- Fähigkeiten und Bewegung
	local targetId = state.targetUserId
	local target = if targetId then Players:GetPlayerByUserId(targetId) else nil
	CombatService.setLookTarget(monsterId, if target then target.UserId else nil)
	for _, ability in BossRules.nextActions(c, current, now, target ~= nil) do
		runAbility(ability, state)
	end
	if target and not BossRules.isInvulnerable(current, now) then
		local character = target.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			local reach = c.attackRange * encounters.boss.brainReachFactor
			-- Der Boss folgt niemandem aus der Arena hinaus (T-0062).
			if inArena(root.Position) and (root.Position - state.position).Magnitude > reach then
				CombatService.moveMonster(monsterId, root.Position)
			else
				CombatService.moveMonster(monsterId, state.position)
			end
		end
	else
		CombatService.moveMonster(monsterId, state.position)
	end
end

local function onDamaged(applied: number, attacker: Player)
	if fight == nil then
		startFight(os.clock())
	end
	local entry = participants[attacker]
	if entry and applied > 0 then
		entry.lastContributionAt = os.clock()
	end
end

local function applyDamage(
	hp: number,
	amount: number,
	_attacker: Player,
	now: number
): (number, number)
	local current = fight
	if current == nil then
		local newHp = math.max(1, hp - amount)
		return newHp, hp - newHp
	end
	return BossRules.applyDamage(getConfig(), current, hp, amount, aliveAdds(), now)
end

local function canBeHitBy(player: Player): boolean
	local current = fight
	if current == nil then
		return true
	end
	return participants[player] ~= nil
		or not BossRules.isSealed(getConfig(), current.startedAt, os.clock())
end

-- Sieg und Respawn --------------------------------------------------------------------------------------

local function respawnSecondsLeft(now: number): number
	local at = winAt
	if at == nil then
		return 0
	end
	return BossRules.respawnAt(getConfig(), at) - now
end

local spawnBoss: () -> ()

local function onBossDied(info: MonsterTypes.DeathInfo)
	local c = getConfig()
	local now = os.clock()
	generation += 1
	cancelTelegraphs()
	clearAdds()
	bossId = nil

	local fightSeconds = elapsed(now)
	local rewarded: { Player } = {}
	local xpPerMinute = Progression.xpPerMinute(CombatService.rules().progression, c.level)
	local xp = BossRules.rewardXp(c, xpPerMinute)
	for player, entry in participants do
		if
			player.Parent ~= nil
			and BossRules.eligible(
				c,
				entry.presenceSeconds,
				fightSeconds,
				entry.lastContributionAt,
				now
			)
		then
			table.insert(rewarded, player)
			local granted = DeathService.filterXp(player, xp)
			local result = CharacterService.grantXp(player, granted)
			if result and result.levelsGained > 0 then
				CombatService.notify("LevelUp", { player = player, level = result.character.level })
			end
			ClassService.grantKp(player, "boss")
		end
	end
	fight = nil
	participants = {}
	noneAliveSince = nil
	emit("BossDefeated", {
		bossId = c.bossId,
		themeIndex = c.themeIndex,
		participants = rewarded,
		nMax = nMax,
		fightSeconds = fightSeconds,
		killer = info.killer,
	})

	-- Themen-Tor öffnet; der Zeitpunkt des ersten Siegs im Zyklus zählt für den Respawn.
	if winAt == nil then
		winAt = os.time()
		local provider = worldState
		if provider then
			task.spawn(provider.saveWin, c.themeIndex, winAt)
		end
	end
	applyGate(BossRules.gateState(c, winAt, os.time()))
end

spawnBoss = function()
	local c = getConfig()
	local def = assert(bossDef, "Boss-Definition fehlt")
	local spec: MonsterTypes.Spawn = {
		def = def,
		level = c.level,
		position = arenaCenter,
		maxHp = BossRules.maxHp(c, CombatService.rules().derived, 1),
		scale = encounters.boss.bodyScale,
		grantsXp = false,
		boss = {
			brain = brain,
			applyDamage = applyDamage,
			canBeHitBy = canBeHitBy,
			onDamaged = onDamaged,
		},
		onDied = onBossDied,
	}
	local id = CombatService.spawnMonster(spec)
	if id == nil then
		return
	end
	bossId = id
	bossHome = arenaCenter
	noAggroUntil = os.clock() + c.respawnNoAggroSeconds
	CombatService.setModelAttribute(id, "Phase", 1)
	emit("BossSpawned", { bossId = c.bossId })
end

-- Torzustand und Respawn prüfen (alle gateCheckSeconds).
local function gateLoop()
	while true do
		task.wait(encounters.boss.gateCheckSeconds)
		local c = getConfig()
		local ok, err = pcall(function()
			local at = winAt
			if at ~= nil and respawnSecondsLeft(os.time()) <= 0 then
				winAt = nil
				local provider = worldState
				if provider then
					provider.saveWin(c.themeIndex, nil)
				end
				if bossId == nil then
					spawnBoss()
				end
			end
			applyGate(BossRules.gateState(c, winAt, os.time()))
		end)
		if not ok then
			warn(string.format("%s Tor-Takt: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

local function buildBossDef(c: BossRules.Config): ForestRules.MonsterDef
	return {
		id = c.bossId,
		nameKey = c.nameKey,
		family = "pflanzenwesen",
		role = "N",
		elite = false,
		levelMin = c.level,
		levelMax = c.level,
		hpFactor = 1,
		damageFactor = 1,
		attackKind = "melee",
		attackRange = c.attackRange,
		aggroRange = c.aggroRange,
		leashDistance = math.huge,
		attackIntervalSeconds = c.attackIntervalSeconds,
		moveSpeed = c.moveSpeed,
		respawnSeconds = c.respawnHours * SECONDS_PER_HOUR,
		socialAggroRadius = 0,
		groupMin = 1,
		groupMax = 1,
		xpFactor = 1,
		armorBase = 0,
		armorPerLevel = 0,
		abilities = {},
	}
end

-- Lädt bosses.json, wartet auf die Welt, findet Arena und Tor in der Boss-Ebene und setzt den Boss. Einmal aus
-- Bootstrap aufrufen, nach CombatService.start, DeathService.start und ClassService.start. Baut der Server die
-- Boss-Ebene nicht oder hat das Level keine Arena, passiert nichts.
function BossService.start(): ()
	assert(not started, "BossService.start wurde zweimal aufgerufen")
	started = true
	encounters = balanceModule("encounters")
	forest = CombatService.forestConfig()
	local loaded, err = BossRules.load(balanceModule("bosses"), BOSS_ID)
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(err)), 0)
	end
	if RunService:IsStudio() then
		-- Im Studio kurzer Respawn, damit man den Zyklus testen kann (encounters.boss.studioRespawnSeconds).
		loaded.respawnHours = encounters.boss.studioRespawnSeconds / SECONDS_PER_HOUR
		loaded.warnMinutesBeforeRespawn = encounters.boss.studioRespawnSeconds
			/ SECONDS_PER_MINUTE
			/ 3
	end
	config = loaded
	bossDef = buildBossDef(loaded)

	task.spawn(function()
		LayerWorld.awaitBuilt()
		-- Entwicklungs-Level: dort zählt jede Arena. Sonst nur die der Boss-Ebene.
		local bossLayer = if LayerWorld.isDevelopment()
			then LayerWorld.startLayer()
			else loaded.bossLayer
		local layerFolder = LayerWorld.folderOf(bossLayer)
		if layerFolder == nil or not findArena(layerFolder) then
			return
		end
		for _, instance in CollectionService:GetTagged(TAG_GATE) do
			-- Sperre und Platzhalter sind Parts, das Kit-Modell ist in der Regel ein Model.
			if instance:IsDescendantOf(layerFolder) then
				table.insert(gateParts, instance)
			end
		end
		local provider = worldState
		if provider then
			winAt = provider.loadWin(loaded.themeIndex)
		end
		applyGate(BossRules.gateState(loaded, winAt, os.time()))
		if winAt == nil or respawnSecondsLeft(os.time()) <= 0 then
			winAt = nil
			spawnBoss()
		end
		print(
			string.format(
				"%s Arena (Radius %.0f Studs), %d Tor-Teile, Boss %s.",
				LOG_PREFIX,
				arenaRadius,
				#gateParts,
				if bossId then "steht" else "wartet auf Respawn"
			)
		)
		gateLoop()
	end)
end

return BossService

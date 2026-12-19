--!strict
-- BossRules: reine Regeln der Themen-Bosse (T-0027, D-0009, design/systems/boss-knorrmahd.md und stats.md,
-- Abschnitt „Bosse“). Keine Roblox-Dienste; Zeit kommt als Argument. Werte: data/balance/bosses.json
-- (scaling, participation, gate, rewards, profiles.<bossId>). Tests: tests/BossRules.spec.luau.
-- Enthält: LP und Schaden nach Gruppengröße, Phasenwechsel mit Unverwundbarkeit, Zeitplan der Fähigkeiten,
-- Brutwelle, Wurzelruf-Markierungen, Rindenhaut, Neuskalierung, Teilnahme, Torzustand.

local DerivedStats = require(script.Parent.DerivedStats)

export type BossAbility = {
	id: string,
	kind: string, -- singleHit | areaCircle | groundMarkers | summonWave
	telegraphSeconds: number,
	cooldownSeconds: number?,
	everyNthAttack: number?,
	everyAttack: boolean?,
	firstAfterSeconds: number?,
	damageFactor: number?,
	extraMarkers: number?,
	[string]: any,
}

export type Phase = {
	id: number,
	nameKey: string,
	fromLpFraction: number,
	toLpFraction: number,
	damageMultiplier: number,
	abilities: { BossAbility },
}

export type Config = {
	bossId: string,
	nameKey: string,
	level: number,
	hpFactor: number,
	moveSpeed: number,
	attackRange: number,
	aggroRange: number,
	arenaMinRadius: number,
	invulnerableSeconds: number,
	phases: { Phase },
	summonMonsterId: string,
	summonLevel: number,
	summonMaxAlive: number,
	damageTakenFactorWhileAdds: number,
	-- aus scaling
	referenceGroup: number,
	lpExponent: number,
	damagePerExtraParticipant: number,
	attackIntervalSeconds: number,
	lpMonsterEquivalents: number,
	damageFactorBase: number,
	enrageStartMinutes: number,
	enrageBonusPerMinute: number,
	summonsBase: number,
	summonsPerParticipants: number,
	markersBase: number,
	markersPerParticipants: number,
	slowFactorMultiplier: number, -- Verlangsamung wirkt nur zu diesem Anteil (control.slowFactor)
	immuneTo: { string },
	minTelegraphSeconds: number,
	-- aus participation
	raidMax: number,
	sealAfterSeconds: number,
	returnWindowSeconds: number,
	scaleDownDelaySeconds: number,
	allFallEndsFightSeconds: number,
	-- aus rewards und gate
	contributionWindowSeconds: number,
	minPresenceFraction: number,
	xpMinutes: number,
	classPoints: number,
	warnMinutesBeforeRespawn: number,
	respawnNoAggroSeconds: number,
	respawnHours: number,
	themeIndex: number,
	bossLayer: number,
}

-- Zustand eines Kampfes (Phase, Zeitgeber).
export type Fight = {
	phase: number,
	phaseStartedAt: number,
	invulnerableUntil: number,
	attackCount: number,
	nextAttackAt: number,
	abilityReadyAt: { [string]: number },
	startedAt: number,
}

export type Rescale = { n: number, pendingLowerSince: number? }

local BossRules = {}

local ABILITY_KINDS: { [string]: boolean } =
	{ singleHit = true, areaCircle = true, groundMarkers = true, summonWave = true }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function positive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

-- Prüft bosses.json und baut die Konfiguration eines Bosses. Fehler: (nil, Meldung).
function BossRules.load(raw: any, bossId: string): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "bosses.json: keine Tabelle"
	end
	local scaling, participation, gate, rewards =
		raw.scaling, raw.participation, raw.gate, raw.rewards
	if
		type(scaling) ~= "table"
		or type(participation) ~= "table"
		or type(gate) ~= "table"
		or type(rewards) ~= "table"
		or type(raw.profiles) ~= "table"
		or type(raw.themes) ~= "table"
	then
		return nil, "bosses.json: scaling, participation, gate, rewards, profiles oder themes fehlt"
	end
	local profile = raw.profiles[bossId]
	if type(profile) ~= "table" then
		return nil, string.format("bosses.json: profiles.%s fehlt", bossId)
	end
	local bossType = if type(scaling.bossTypes) == "table"
		then scaling.bossTypes[profile.type]
		else nil
	if type(bossType) ~= "table" or type(bossType.enrage) ~= "table" then
		return nil, string.format("bosses.json: scaling.bossTypes für %s fehlt", bossId)
	end
	local theme: any = nil
	for _, entry in raw.themes do
		if entry.bossId == bossId then
			theme = entry
		end
	end
	if theme == nil then
		return nil, string.format("bosses.json: kein Thema für %s", bossId)
	end
	local fairness = scaling.fairness
	local summonsPer, markersPer, control =
		scaling.summonsPerWave, scaling.groundMarkers, scaling.control
	if
		type(fairness) ~= "table"
		or type(summonsPer) ~= "table"
		or type(markersPer) ~= "table"
		or type(control) ~= "table"
		or type(profile.phaseChange) ~= "table"
		or type(profile.summon) ~= "table"
		or type(profile.phases) ~= "table"
		or type(profile.arena) ~= "table"
	then
		return nil,
			"bosses.json: scaling.fairness/summonsPerWave/groundMarkers/control oder Profil unvollständig"
	end
	for _, value in
		{
			scaling.referenceGroup,
			scaling.lpExponent,
			scaling.attackIntervalSeconds,
			bossType.lpMonsterEquivalentsAtReference,
			bossType.damageFactorBase,
			fairness.minTelegraphSeconds,
			summonsPer.perParticipants,
			markersPer.perParticipants,
			profile.hpFactor,
			profile.level,
			profile.moveSpeed,
			profile.attackRange,
			profile.aggroRange,
			profile.phaseChange.invulnerableSeconds,
			profile.summon.maxAlive,
			profile.summon.level,
			profile.arena.minRadiusStuds,
			participation.raidMax,
			participation.sealAfterSeconds,
			participation.returnWindowSeconds,
			participation.scaleDownDelaySeconds,
			participation.allFallEndsFightSeconds,
			theme.respawnHours,
			theme.bossLayer,
		}
	do
		if not positive(value) then
			return nil,
				"bosses.json: ein Pflichtwert für " .. bossId .. " fehlt oder ist nicht > 0"
		end
	end
	if type(profile.summon.monsterId) ~= "string" or type(profile.nameKey) ~= "string" then
		return nil, "bosses.json: summon.monsterId oder nameKey fehlt"
	end

	local phases: { Phase } = {}
	local expectedFrom = 1.0
	for index, phase in profile.phases do
		if
			phase.id ~= index
			or phase.fromLpFraction ~= expectedFrom
			or not isFiniteNumber(phase.toLpFraction)
			or phase.toLpFraction >= phase.fromLpFraction
			or not positive(phase.damageMultiplier)
			or type(phase.abilities) ~= "table"
		then
			return nil,
				string.format(
					"bosses.json: Phase %d von %s ist ungültig oder nicht lückenlos",
					index,
					bossId
				)
		end
		expectedFrom = phase.toLpFraction
		for _, ability in phase.abilities do
			if type(ability.id) ~= "string" or not ABILITY_KINDS[ability.kind] then
				return nil, string.format("bosses.json: Phase %d: unbekannte Fähigkeit", index)
			end
			if
				not isFiniteNumber(ability.telegraphSeconds)
				or ability.telegraphSeconds < fairness.minTelegraphSeconds
			then
				return nil,
					string.format(
						"bosses.json: %s.%s: Vorwarnung unter %s s",
						bossId,
						ability.id,
						tostring(fairness.minTelegraphSeconds)
					)
			end
		end
		table.insert(phases, phase :: any)
	end
	if #phases == 0 or expectedFrom ~= 0 then
		return nil, "bosses.json: Phasen müssen bei 1,0 beginnen und bei 0 enden"
	end

	return {
		bossId = bossId,
		nameKey = profile.nameKey,
		level = profile.level,
		hpFactor = profile.hpFactor,
		moveSpeed = profile.moveSpeed,
		attackRange = profile.attackRange,
		aggroRange = profile.aggroRange,
		arenaMinRadius = profile.arena.minRadiusStuds,
		invulnerableSeconds = profile.phaseChange.invulnerableSeconds,
		phases = phases,
		summonMonsterId = profile.summon.monsterId,
		summonLevel = profile.summon.level,
		summonMaxAlive = profile.summon.maxAlive,
		damageTakenFactorWhileAdds = if isFiniteNumber(profile.summon.damageTakenFactorWhileAlive)
			then profile.summon.damageTakenFactorWhileAlive
			else 1,
		referenceGroup = scaling.referenceGroup,
		lpExponent = scaling.lpExponent,
		damagePerExtraParticipant = scaling.damagePerExtraParticipant or 0,
		attackIntervalSeconds = scaling.attackIntervalSeconds,
		lpMonsterEquivalents = bossType.lpMonsterEquivalentsAtReference,
		damageFactorBase = bossType.damageFactorBase,
		enrageStartMinutes = bossType.enrage.startMinutes or math.huge,
		enrageBonusPerMinute = bossType.enrage.damageBonusPerMinute or 0,
		summonsBase = summonsPer.base or 0,
		summonsPerParticipants = summonsPer.perParticipants,
		markersBase = markersPer.base or 0,
		markersPerParticipants = markersPer.perParticipants,
		slowFactorMultiplier = control.slowFactor or 1,
		immuneTo = control.immuneTo or {},
		minTelegraphSeconds = fairness.minTelegraphSeconds,
		raidMax = participation.raidMax,
		sealAfterSeconds = participation.sealAfterSeconds,
		returnWindowSeconds = participation.returnWindowSeconds,
		scaleDownDelaySeconds = participation.scaleDownDelaySeconds,
		allFallEndsFightSeconds = participation.allFallEndsFightSeconds,
		contributionWindowSeconds = if type(rewards.eligibility) == "table"
			then rewards.eligibility.contributionWindowSeconds or 60
			else 60,
		minPresenceFraction = if type(rewards.eligibility) == "table"
			then rewards.eligibility.minPresenceFraction or 0.5
			else 0.5,
		xpMinutes = if type(rewards.theme) == "table" then rewards.theme.xpMinutes or 0 else 0,
		classPoints = if type(rewards.theme) == "table" then rewards.theme.classPoints or 0 else 0,
		warnMinutesBeforeRespawn = gate.warnMinutesBeforeRespawn or 0,
		respawnNoAggroSeconds = gate.respawnNoAggroSeconds or 0,
		respawnHours = theme.respawnHours,
		themeIndex = theme.index or 1,
		bossLayer = theme.bossLayer,
	},
		nil
end

-- Teilnehmerzahl auf 1..raidMax begrenzen.
function BossRules.clampCount(config: Config, n: number): number
	return math.clamp(math.floor(n), 1, config.raidMax)
end

-- LP = lpMonsterEquivalents x (n / referenceGroup)^lpExponent x ML(Stufe) x hpFactor (ganze Zahl).
function BossRules.maxHp(config: Config, derived: DerivedStats.Config, n: number): number
	local count = BossRules.clampCount(config, n)
	local monsterHp = DerivedStats.monsterHp(derived, config.level, false)
	local hp = config.lpMonsterEquivalents
		* (count / config.referenceGroup) ^ config.lpExponent
		* monsterHp
		* config.hpFactor
	return math.floor(hp + 0.5)
end

-- Schadensfaktor des Bosses nach Gruppengröße: base + 0,05 x max(0, n - referenceGroup).
function BossRules.damageFactor(config: Config, n: number): number
	local count = BossRules.clampCount(config, n)
	return config.damageFactorBase
		+ config.damagePerExtraParticipant * math.max(0, count - config.referenceGroup)
end

-- Wut: ab enrageStartMinutes + bonus je weitere Minute (stetig).
function BossRules.enrageFactor(config: Config, elapsedSeconds: number): number
	local minutes = elapsedSeconds / 60
	if minutes <= config.enrageStartMinutes then
		return 1
	end
	return 1 + config.enrageBonusPerMinute * (minutes - config.enrageStartMinutes)
end

-- Rohschaden (Waffenschaden W) einer Fähigkeit: MS(Stufe) x Gruppenfaktor x Phasenfaktor x Fähigkeitsfaktor x Wut.
function BossRules.weaponDamage(
	config: Config,
	derived: DerivedStats.Config,
	n: number,
	phaseIndex: number,
	abilityFactor: number,
	elapsedSeconds: number
): number
	local phase = config.phases[math.clamp(phaseIndex, 1, #config.phases)]
	return DerivedStats.monsterDamage(derived, config.level, false)
		* BossRules.damageFactor(config, n)
		* phase.damageMultiplier
		* abilityFactor
		* BossRules.enrageFactor(config, elapsedSeconds)
end

-- Brutwelle: 1 + floor(n / perParticipants) Wurzelkriecher, höchstens bis summonMaxAlive gleichzeitig.
function BossRules.summonCount(config: Config, n: number, aliveAdds: number): number
	local wanted = config.summonsBase
		+ math.floor(BossRules.clampCount(config, n) / config.summonsPerParticipants)
	return math.max(0, math.min(wanted, config.summonMaxAlive - aliveAdds))
end

-- Wurzelruf: 1 + floor(n / perParticipants) Markierungen, dazu die extraMarkers der Phase.
function BossRules.markerCount(config: Config, n: number, extraMarkers: number?): number
	return config.markersBase
		+ math.floor(BossRules.clampCount(config, n) / config.markersPerParticipants)
		+ (extraMarkers or 0)
end

-- Rindenhaut: erleidet nur damageTakenFactorWhileAdds des Schadens, solange mindestens ein Add lebt.
function BossRules.damageTakenFactor(config: Config, aliveAdds: number): number
	if aliveAdds > 0 then
		return config.damageTakenFactorWhileAdds
	end
	return 1
end

-- Phase für einen LP-Anteil (1 = voll): die erste Phase, deren Untergrenze unterschritten ist, entscheidet
-- nicht allein: Phase k gilt, solange hpFraction > toLpFraction der Phase k - 1 (bei 66 % genau: Phase 2).
function BossRules.phaseFor(config: Config, hpFraction: number): number
	for index, phase in config.phases do
		if hpFraction > phase.toLpFraction then
			return index
		end
	end
	return #config.phases
end

local function resetTimers(config: Config, fight: Fight, phaseIndex: number, activeFrom: number)
	local phase = config.phases[phaseIndex]
	fight.abilityReadyAt = {}
	for _, ability in phase.abilities do
		if ability.kind == "groundMarkers" or ability.kind == "summonWave" then
			fight.abilityReadyAt[ability.id] = activeFrom
				+ (ability.firstAfterSeconds or ability.cooldownSeconds or 0)
		end
	end
	fight.nextAttackAt = activeFrom + config.attackIntervalSeconds
end

-- Neuer Kampf in Phase 1 (ohne Unverwundbarkeit).
function BossRules.newFight(config: Config, now: number): Fight
	local fight: Fight = {
		phase = 1,
		phaseStartedAt = now,
		invulnerableUntil = 0,
		attackCount = 0,
		nextAttackAt = 0,
		abilityReadyAt = {},
		startedAt = now,
	}
	resetTimers(config, fight, 1, now)
	return fight
end

function BossRules.isInvulnerable(fight: Fight, now: number): boolean
	return now < fight.invulnerableUntil
end

-- Prüft nach einer LP-Änderung, ob die Phase wechselt. Immer nur ein Wechsel auf einmal; während der
-- Unverwundbarkeit kein weiterer. Beim Wechsel: 3 s unverwundbar, Zeitgeber der neuen Phase starten danach.
-- Rückgabe: neue Phase (Nummer) oder nil.
function BossRules.advance(config: Config, fight: Fight, hpFraction: number, now: number): number?
	if BossRules.isInvulnerable(fight, now) or fight.phase >= #config.phases then
		return nil
	end
	if BossRules.phaseFor(config, hpFraction) <= fight.phase then
		return nil
	end
	fight.phase += 1
	fight.phaseStartedAt = now
	fight.invulnerableUntil = now + config.invulnerableSeconds
	fight.attackCount = 0
	resetTimers(config, fight, fight.phase, fight.invulnerableUntil)
	return fight.phase
end

-- Schaden auf den Boss: 0 bei Unverwundbarkeit, mit Rindenhaut, LP fallen vor der letzten Phase nie unter 1
-- (so lässt sich keine Phase überspringen). Rückgabe: (neue LP, angewendeter Schaden).
function BossRules.applyDamage(
	config: Config,
	fight: Fight,
	hp: number,
	amount: number,
	aliveAdds: number,
	now: number
): (number, number)
	if BossRules.isInvulnerable(fight, now) or amount <= 0 then
		return hp, 0
	end
	local scaled =
		math.max(1, math.floor(amount * BossRules.damageTakenFactor(config, aliveAdds) + 0.5))
	local floorHp = if fight.phase < #config.phases then 1 else 0
	local newHp = math.max(floorHp, hp - scaled)
	return newHp, hp - newHp
end

-- Fähigkeiten, die jetzt beginnen (und stellt die Zeitgeber nach). hasTarget: es gibt ein Ziel für den
-- Takt-Angriff. Reihenfolge: zuerst der Takt (Einzelhieb oder Flächenangriff), dann Abklingzeit-Fähigkeiten.
function BossRules.nextActions(
	config: Config,
	fight: Fight,
	now: number,
	hasTarget: boolean
): { BossAbility }
	local actions: { BossAbility } = {}
	if BossRules.isInvulnerable(fight, now) then
		return actions
	end
	local phase = config.phases[fight.phase]

	if hasTarget and now >= fight.nextAttackAt then
		fight.attackCount += 1
		fight.nextAttackAt = now + config.attackIntervalSeconds
		local chosen: BossAbility? = nil
		for _, ability in phase.abilities do
			if
				ability.kind == "areaCircle"
				and ability.everyNthAttack ~= nil
				and fight.attackCount % ability.everyNthAttack == 0
			then
				chosen = ability
			end
		end
		if chosen == nil then
			for _, ability in phase.abilities do
				if ability.kind == "singleHit" then
					chosen = ability
					break
				end
			end
		end
		if chosen then
			table.insert(actions, chosen)
		end
	end

	for _, ability in phase.abilities do
		local readyAt = fight.abilityReadyAt[ability.id]
		if readyAt ~= nil and now >= readyAt then
			fight.abilityReadyAt[ability.id] = now + (ability.cooldownSeconds or 0)
			table.insert(actions, ability)
		end
	end
	return actions
end

-- Neuskalierung: mehr Teilnehmer gelten sofort, weniger erst nach scaleDownDelaySeconds Dauer.
-- Rückgabe: true, wenn sich rescale.n geändert hat.
function BossRules.rescale(config: Config, rescale: Rescale, nNow: number, now: number): boolean
	local target = BossRules.clampCount(config, nNow)
	if target > rescale.n then
		rescale.n = target
		rescale.pendingLowerSince = nil
		return true
	end
	if target < rescale.n then
		local since = rescale.pendingLowerSince
		if since == nil then
			rescale.pendingLowerSince = now
			return false
		end
		if now - since >= config.scaleDownDelaySeconds then
			rescale.n = target
			rescale.pendingLowerSince = nil
			return true
		end
		return false
	end
	rescale.pendingLowerSince = nil
	return false
end

-- Siegel: nach sealAfterSeconds seit Kampfbeginn kommen keine neuen Teilnehmer mehr dazu.
function BossRules.isSealed(config: Config, fightStartedAt: number, now: number): boolean
	return now - fightStartedAt >= config.sealAfterSeconds
end

-- Kampf gescheitert: alle Teilnehmer seit allFallEndsFightSeconds gefallen oder fort.
function BossRules.isFailed(config: Config, noneAliveSince: number?, now: number): boolean
	return noneAliveSince ~= nil and now - noneAliveSince >= config.allFallEndsFightSeconds
end

-- Belohnungsberechtigt: mindestens minPresenceFraction der Kampfzeit anwesend und in den letzten
-- contributionWindowSeconds etwas beigetragen (Schaden, Heilung).
function BossRules.eligible(
	config: Config,
	presenceSeconds: number,
	fightSeconds: number,
	lastContributionAt: number?,
	endAt: number
): boolean
	if fightSeconds <= 0 or lastContributionAt == nil then
		return false
	end
	return presenceSeconds / fightSeconds >= config.minPresenceFraction
		and endAt - lastContributionAt <= config.contributionWindowSeconds
end

-- Erfahrung je Teilnehmer: xpMinutes x Erfahrung je Minute der Bossstufe (Progression.xpPerMinute).
function BossRules.rewardXp(config: Config, xpPerMinute: number): number
	return math.floor(config.xpMinutes * xpPerMinute + 0.5)
end

export type GateState = "closed" | "open" | "awakeningSoon"

-- Zustand des Themen-Tors: winAt = erster Sieg des Zyklus (Unix-Sekunden), nil = noch kein Sieg.
-- Offen bis warnMinutesBeforeRespawn vor dem Respawn, dann „awakeningSoon“, nach dem Respawn wieder „closed“.
function BossRules.gateState(config: Config, winAt: number?, now: number): GateState
	if winAt == nil then
		return "closed"
	end
	local respawn = config.respawnHours * 3600
	local elapsed = now - winAt
	if elapsed >= respawn then
		return "closed"
	end
	if respawn - elapsed <= config.warnMinutesBeforeRespawn * 60 then
		return "awakeningSoon"
	end
	return "open"
end

-- Zeitpunkt (Unix-Sekunden), zu dem der Boss nach dem Sieg wieder erscheint.
function BossRules.respawnAt(config: Config, winAt: number): number
	return winAt + config.respawnHours * 3600
end

return BossRules

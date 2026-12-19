--!strict
-- SkillCast: Einsatz eines Skills als reine Regeln (T-0019, design/systems/skills.md „Server / Client“):
-- Abklingzeit (je Skill und global), Ressourcen und Kosten, Reichweite, Prüfung der Einsatz-Absicht,
-- Wirkungsplan je Rang und Kontrolleffekte gegen Elite und Boss. Rein: Zeit kommt als Argument, Würfe
-- und Welt-Abfragen (Sichtlinie) kommen von außen. Tests: tests/SkillCast.spec.luau.
-- Der Server (SkillService) verbindet diese Regeln mit der Welt; der Client sendet nur die Absicht.

local SkillRules = require(script.Parent.SkillRules)

-- Abklingzeiten eines Spielers (Serverzeit in Sekunden).
export type Cooldowns = {
	skillReadyAt: { [string]: number }, -- [skillId] = frühester nächster Einsatz
	globalReadyAt: number,
}

-- Ressourcen eines Spielers.
export type Pools = {
	stamina: number,
	mana: number,
	staminaBlockedUntil: number, -- Ausdauer regeneriert erst nach der Wartezeit seit dem letzten Verbrauch
	lastCombatAt: number, -- letzter Kampfeinsatz (Mana-Regeneration im Kampf halbiert)
}

export type Caps = { stamina: number, mana: number }

export type Rates = {
	staminaPerSecond: number,
	staminaDelaySeconds: number,
	manaPerSecondIdle: number,
	manaPerSecondCombat: number,
	combatSeconds: number,
}

-- Was der Skill bei einem Rang bewirkt. Felder mit nil gelten für den Skill nicht.
export type Plan = {
	id: string,
	branch: string,
	rank: number,
	targeting: string,
	shape: string,
	factor: number?, -- Skillfaktor (Schaden je Treffer; bei heal/healZone der Heilfaktor)
	hits: number, -- Wellen/Ticks bei Bodenflächen, sonst 1
	hitIntervalSeconds: number,
	chargeSeconds: number,
	radius: number?, -- Kreis oder Bodenfläche (Radius, nicht Durchmesser)
	length: number?, -- Linie
	coneDegrees: number?,
	projectiles: number?,
	targets: number?, -- Kettenblitz: Anzahl Ziele
	lossPerJump: number?,
	distance: number?, -- Rückzugsschuss: Satz, Phasenschritt: Versatz, Sturmlauf: größte Strecke
	slow: number?,
	slowSeconds: number?,
	rootSeconds: number?,
	knockbackStuds: number?,
	interrupts: boolean?, -- unterbricht Zauber des Ziels (Fußtritt)
	markBonus: number?,
	markSeconds: number?,
	poisonTicks: number?,
	poisonTickFactor: number?,
	poisonSeconds: number?,
	buffKind: string?, -- "damageBonus", "attackSpeed", "damageReduction", "lifesteal", "critBonus", "haste"
	buffValue: number?,
	buffSeconds: number?,
	buffRadius: number?,
	stanceSeconds: number?,
	shieldFraction: number?,
	shieldSeconds: number?,
	healTotal: boolean, -- Heilfaktor gilt für die ganze Dauer (Segenskreis)
	healSeconds: number?,
	healRadius: number?,
	multiHit: number, -- Treffer je Ziel in einem Schlag (Klassen-Skills mit hits, sonst 1)
	healTicks: number?, -- Zahl der Heiltakte (Klassen-Skills mit ticks), sonst aus healTickSeconds
	healSelfOnly: boolean, -- Heilung über Zeit nur auf den Wirkenden (Ziel „ally“ gilt als „self“)
	shieldRadius: number?, -- Gruppenschild: Spieler im Umkreis
	-- T-0033 (Klassen-Skills): Nachteil, Spott, Verbergen, Sicht, Diener, Fallen, Schwächung, Reinigung, Schutz
	drawbackVulnerable: number?, -- Nachteil des Buffs: erleidet so viel mehr Schaden (Anteil) für buffSeconds
	requiresHidden: boolean, -- nur aus dem Verborgenen einsetzbar
	tauntRadius: number?,
	tauntSeconds: number?,
	tauntBossFactor: number?, -- Anteil der Dauer gegen Bosse
	hideSeconds: number?,
	dropsAggro: boolean, -- Gegner verlieren den Spieler aus der Bedrohungstabelle
	revealRadius: number?,
	revealSeconds: number?,
	summonHits: number?, -- Angriffe insgesamt
	summonSeconds: number?, -- Lebensdauer
	summonInterval: number?, -- Abstand der Angriffe
	summonMax: number, -- gleichzeitig höchstens (je Skill und Besitzer)
	debuffKind: string?, -- "weaken" (Gegnerschaden), "attackSlow" (Gegnertempo), "blind" (Gegnertreffer)
	debuffValue: number?,
	debuffSeconds: number?,
	debuffRadius: number?,
	trapRadius: number?,
	trapSeconds: number?, -- Lebensdauer der Falle
	trapMax: number, -- gleichzeitig höchstens (je Skill und Besitzer)
	trapMines: number, -- Zahl der Minen je Einsatz (1 = eine Falle)
	cleanses: boolean, -- Reinigung: entfernt schädliche Wirkungen
	wardSeconds: number?, -- überlebt den nächsten tödlichen Treffer
	wardRadius: number?, -- Gruppenschutz im Umkreis
}

-- Eingabe der Prüfung einer Einsatz-Absicht.
export type UseCheck = {
	skillId: string?, -- Skill im gewählten Slot (nil = leerer Slot)
	alive: boolean,
	stunned: boolean?,
	casting: boolean?, -- schon ein Skill in der Aufladung
	learnedRank: number, -- wirksamer Rang (0 = nicht gelernt)
	now: number, -- Serverzeit in Sekunden
	cooldowns: Cooldowns,
	resource: number, -- vorhandene Ressource
	cost: number,
	targeting: string,
	aimAvailable: boolean, -- target: Ziel existiert und lebt; ground: Zielpunkt angegeben
	distance: number?, -- Abstand zum Ziel/Zielpunkt (Körperrand bei Zielen)
	range: number, -- Reichweite ohne Toleranz
	lineOfSight: () -> boolean, -- wird erst nach den billigen Prüfungen aufgerufen
}

export type ControlKind = "slow" | "root" | "stun"
export type TargetKind = "normal" | "elite" | "boss"

local SkillCast = {}

local EPSILON = 1e-9

local function atRank(base: any, perRank: any, rank: number): number?
	if type(base) ~= "number" then
		return nil
	end
	local step = if type(perRank) == "number" then perRank else 0
	return base + (rank - 1) * step
end

local function info(config: SkillRules.Config, skillId: string): SkillRules.SkillInfo
	local result = SkillRules.skillInfo(config, skillId)
	assert(result, "SkillCast: unbekannter Skill " .. skillId)
	return result
end

-- Abklingzeit eines Skills bei einem Rang (Grundwert + Änderung je Rang ab Rang 2), nie unter der
-- globalen Abklingzeit.
function SkillCast.cooldownSeconds(config: SkillRules.Config, skillId: string, rank: number): number
	local def = info(config, skillId).def
	local seconds = atRank(def.cooldownSeconds, def.cooldownSecondsPerRank, rank) :: number
	return math.max(config.globalCooldownSeconds, seconds)
end

-- Ressource des Skills: "stamina" oder "mana".
function SkillCast.resourceOf(config: SkillRules.Config, skillId: string): string
	return config.branches[info(config, skillId).branch].resource
end

-- Attribut für Schaden/Heilung des Skills. Heilung nutzt das Heil-Attribut des Zweigs (Magie: WEI),
-- Ausnahmen je Startklasse (Faustkämpfer: GES).
function SkillCast.attributeOf(config: SkillRules.Config, skillId: string, classId: string): string
	local skill = info(config, skillId)
	local branch = config.branches[skill.branch]
	local healing = skill.def.kind == "heal"
	if healing and branch.attributeHealing then
		return branch.attributeHealing
	end
	return branch.attributeException[classId] or branch.attribute
end

-- Reichweite des Skills in Studs (ohne Toleranz); 0 für Skills ohne Ziel.
function SkillCast.rangeOf(config: SkillRules.Config, skillId: string): number
	local skill = info(config, skillId)
	local cast = SkillRules.castOf(config, skillId)
	assert(cast, "SkillCast: keine Einsatzdaten für " .. skillId)
	local range = cast.rangeStuds
		or skill.def.rangeStuds
		or skill.def.maxRangeStuds
		or skill.def.dashRangeStuds
	return if type(range) == "number" then range else 0
end

-- Frischer Satz Abklingzeiten.
function SkillCast.newCooldowns(): Cooldowns
	return { skillReadyAt = {}, globalReadyAt = 0 }
end

-- Ist der Skill bereit? Toleranz für Netzwerkschwankung (skillCast.json cooldownToleranceSeconds).
function SkillCast.isReady(
	config: SkillRules.Config,
	cooldowns: Cooldowns,
	skillId: string,
	now: number
): boolean
	local tolerance = config.cast.cooldownToleranceSeconds
	local readyAt = cooldowns.skillReadyAt[skillId]
	if readyAt ~= nil and now < readyAt - tolerance then
		return false
	end
	return now >= cooldowns.globalReadyAt - tolerance
end

-- Verbleibende Abklingzeit des Skills (größerer Wert aus Skill und global), nie negativ. Für die Anzeige.
function SkillCast.remaining(cooldowns: Cooldowns, skillId: string, now: number): number
	local skillRemaining = (cooldowns.skillReadyAt[skillId] or 0) - now
	local globalRemaining = cooldowns.globalReadyAt - now
	return math.max(0, skillRemaining, globalRemaining)
end

-- Startet die Abklingzeiten nach einem angenommenen Einsatz. Liefert neue Tabellen.
function SkillCast.commit(
	config: SkillRules.Config,
	cooldowns: Cooldowns,
	skillId: string,
	rank: number,
	now: number
): Cooldowns
	local ready = table.clone(cooldowns.skillReadyAt)
	ready[skillId] = now + SkillCast.cooldownSeconds(config, skillId, rank)
	return {
		skillReadyAt = ready,
		globalReadyAt = now + config.globalCooldownSeconds,
	}
end

-- Neue Ressourcen: voll.
function SkillCast.newPools(caps: Caps): Pools
	return {
		stamina = caps.stamina,
		mana = caps.mana,
		staminaBlockedUntil = 0,
		lastCombatAt = -math.huge,
	}
end

-- Regeneration über dt Sekunden. Ausdauer erst nach der Wartezeit seit dem letzten Verbrauch; Mana
-- im Kampf (Einsatz in den letzten combatSeconds) mit dem Kampfwert. Werte werden auf die Obergrenzen
-- gekürzt (auch bei gesunkenem Maximum). Liefert eine neue Tabelle.
function SkillCast.regenerate(
	pools: Pools,
	caps: Caps,
	rates: Rates,
	now: number,
	dt: number
): Pools
	local stamina = pools.stamina
	if now >= pools.staminaBlockedUntil then
		stamina += rates.staminaPerSecond * dt
	end
	local inCombat = now - pools.lastCombatAt < rates.combatSeconds
	local manaRate = if inCombat then rates.manaPerSecondCombat else rates.manaPerSecondIdle
	return {
		stamina = math.clamp(stamina, 0, caps.stamina),
		mana = math.clamp(pools.mana + manaRate * dt, 0, caps.mana),
		staminaBlockedUntil = pools.staminaBlockedUntil,
		lastCombatAt = pools.lastCombatAt,
	}
end

-- Zieht die Kosten ab (Ressource "stamina" oder "mana"). Nicht genug: nil. Verbrauch von Ausdauer
-- startet die Regenerations-Wartezeit, jeder Einsatz zählt als Kampf.
function SkillCast.spend(
	pools: Pools,
	resource: string,
	cost: number,
	now: number,
	staminaDelaySeconds: number
): Pools?
	local available = if resource == "mana" then pools.mana else pools.stamina
	if available + EPSILON < cost then
		return nil
	end
	local updated = table.clone(pools)
	if resource == "mana" then
		updated.mana = math.max(0, pools.mana - cost)
	else
		updated.stamina = math.max(0, pools.stamina - cost)
		updated.staminaBlockedUntil = now + staminaDelaySeconds
	end
	updated.lastCombatAt = now
	return updated
end

-- Prüft die Absicht „Skill im Slot einsetzen“. Rückgabe (ok, Code). Codes in dieser Reihenfolge
-- (billig vor teuer, Sichtlinie zuletzt): "emptySlot", "dead", "stunned", "busy", "notLearned",
-- "cooldown", "noResource", "noTarget", "outOfRange", "blocked".
function SkillCast.checkUse(config: SkillRules.Config, check: UseCheck): (boolean, string)
	local skillId = check.skillId
	if skillId == nil then
		return false, "emptySlot"
	end
	if not check.alive then
		return false, "dead"
	end
	if check.stunned then
		return false, "stunned"
	end
	if check.casting then
		return false, "busy"
	end
	if check.learnedRank < 1 then
		return false, "notLearned"
	end
	if not SkillCast.isReady(config, check.cooldowns, skillId, check.now) then
		return false, "cooldown"
	end
	if check.resource + EPSILON < check.cost then
		return false, "noResource"
	end
	local targeting = check.targeting
	if targeting == "target" or targeting == "ground" then
		if not check.aimAvailable or check.distance == nil then
			return false, "noTarget"
		end
		if check.distance > check.range + config.validation.rangeToleranceStuds then
			return false, "outOfRange"
		end
		if targeting == "target" and not check.lineOfSight() then
			return false, "blocked"
		end
	end
	return true, "ok"
end

local BUFF_KINDS = {
	damageDealt = "damageBonus",
	attackSpeed = "attackSpeed",
	damageTakenReduction = "damageReduction",
	lifesteal = "lifesteal",
	critChance = "critBonus",
	moveSpeed = "haste",
}
local DEBUFF_KINDS = {
	enemyDamageReduction = "weaken",
	enemyAttackSpeedReduction = "attackSlow",
	enemyHitChanceReduction = "blind",
}
local DEFAULT_MAX_ACTIVE = 1

-- Wirkungsplan eines Klassen-Skills (classSkills.json, keine Ränge): übersetzt die Daten in dieselben
-- Plan-Felder wie bei Zweig-Skills, damit SkillService sie ohne Sonderweg ausführt. Nur für Skills mit
-- shape ~= "unsupported" / "passive" sinnvoll; sonst ein Plan ohne Wirkung.
local function planClass(skill: SkillRules.SkillInfo): Plan
	local def = skill.def
	local cast = skill.cast :: SkillRules.CastSkill
	local plan: Plan = {
		id = skill.id,
		branch = skill.branch,
		rank = 1,
		targeting = cast.targeting,
		shape = cast.shape,
		factor = if type(def.factor) == "number" then def.factor else nil,
		hits = 1,
		hitIntervalSeconds = 0,
		chargeSeconds = if type(def.castSeconds) == "number" then def.castSeconds else 0,
		healTotal = false,
		multiHit = 1,
		healSelfOnly = false,
		requiresHidden = def.requires == "hidden",
		dropsAggro = false,
		summonMax = DEFAULT_MAX_ACTIVE,
		trapMax = DEFAULT_MAX_ACTIVE,
		trapMines = 1,
		cleanses = false,
	}
	local hits = if type(def.hits) == "number" and def.hits >= 1 then math.floor(def.hits) else 1
	local duration: number? = if type(def.durationSeconds) == "number"
		then def.durationSeconds
		else nil
	local kind: string = def.kind

	if kind == "strike" then
		plan.multiHit = hits
		plan.distance = def.dashStuds
		plan.knockbackStuds = def.knockbackStuds
		plan.interrupts = def.interruptsCasting == true
		plan.slow = def.slow
		plan.slowSeconds = def.slowSeconds
		plan.rootSeconds = def.rootSeconds
		if type(def.dotTicks) == "number" then
			plan.poisonTicks = def.dotTicks
			plan.poisonTickFactor = def.dotFactor
			plan.poisonSeconds = def.dotSeconds
		end
		if
			type(def.armorBreak) == "table"
			and type(def.armorBreak.damageTakenBonus) == "number"
		then
			plan.markBonus = def.armorBreak.damageTakenBonus
			plan.markSeconds = def.armorBreak.seconds
		end
	elseif kind == "area" or kind == "zone" then
		plan.radius = def.radiusStuds
		plan.knockbackStuds = def.knockbackStuds
		if cast.shape == "sector" then
			plan.coneDegrees = def.coneDegrees
			plan.multiHit = hits
		elseif cast.shape == "line" then
			plan.length = def.lengthStuds
			plan.multiHit = hits
		elseif cast.shape == "circle" then
			plan.multiHit = hits
		else
			-- Bodenfläche (ground): Wellen im Abstand Dauer / Wellenzahl; Verlangsamung und Festhalten
			-- wirken bei der ersten Welle für die Dauer der Fläche.
			plan.hits = hits
			if hits > 1 and duration then
				plan.hitIntervalSeconds = duration / hits
			end
			plan.slow = def.slow
			plan.slowSeconds = duration
			plan.rootSeconds = def.rootSeconds
		end
	elseif kind == "heal" then
		plan.healSeconds = duration
		plan.healRadius = def.radiusStuds
		plan.healTotal = duration ~= nil
		plan.healSelfOnly = def.target ~= "group"
		if type(def.ticks) == "number" and def.ticks >= 1 then
			plan.healTicks = math.floor(def.ticks)
		end
	elseif kind == "shield" then
		local fraction = def.absorbFractionOfCasterMaxHp
		if type(fraction) ~= "number" then
			fraction = def.absorbFractionOfTargetMaxHp
		end
		plan.shieldFraction = if type(fraction) == "number" then fraction else nil
		plan.shieldSeconds = duration
		if def.target == "group" then
			plan.shieldRadius = def.radiusStuds
		end
	elseif kind == "buff" then
		plan.buffKind = BUFF_KINDS[def.effect]
		plan.buffValue = def.value
		plan.buffSeconds = duration
		if def.target == "group" then
			plan.buffRadius = def.radiusStuds
		end
		if type(def.drawback) == "table" and type(def.drawback.damageTakenIncrease) == "number" then
			plan.drawbackVulnerable = def.drawback.damageTakenIncrease
		end
	elseif kind == "taunt" then
		plan.tauntRadius = def.radiusStuds
		plan.tauntSeconds = duration
		plan.tauntBossFactor = if type(def.bossDurationFactor) == "number"
			then def.bossDurationFactor
			else 1
	elseif kind == "utility" then
		plan.hideSeconds = duration
		plan.dropsAggro = def.dropsAggro == true
	elseif kind == "reveal" then
		plan.revealRadius = def.radiusStuds
		plan.revealSeconds = duration
	elseif kind == "summon" then
		plan.summonHits = hits
		plan.summonSeconds = def.lifetimeSeconds
		plan.summonInterval = def.attackIntervalSeconds
		plan.summonMax = if type(def.maxActive) == "number" and def.maxActive >= 1
			then math.floor(def.maxActive)
			else DEFAULT_MAX_ACTIVE
	elseif kind == "debuff" then
		plan.debuffKind = DEBUFF_KINDS[def.effect]
		plan.debuffValue = def.value
		plan.debuffSeconds = duration
		plan.debuffRadius = def.radiusStuds
	elseif kind == "trap" then
		plan.trapRadius = def.radiusStuds
		plan.trapSeconds = def.lifetimeSeconds
		plan.rootSeconds = def.rootSeconds
		if type(def.mines) == "number" and def.mines >= 1 then
			plan.trapMines = math.floor(def.mines)
		end
		plan.trapMax = if type(def.maxActive) == "number" and def.maxActive >= 1
			then math.floor(def.maxActive)
			else plan.trapMines
	elseif kind == "cleanse" then
		plan.cleanses = true
	elseif kind == "ward" then
		plan.wardSeconds = duration
		if def.target == "group" then
			plan.wardRadius = def.radiusStuds
		end
	end
	return plan
end

-- Wirkungsplan eines Skills bei einem Rang (alle Zahlen aus skills.json; „je Rang“-Zuwächse ab Rang 2).
function SkillCast.plan(config: SkillRules.Config, skillId: string, rank: number): Plan
	local skill = info(config, skillId)
	if skill.isClass then
		return planClass(skill)
	end
	local def = skill.def
	local cast = config.cast.skills[skillId]

	local plan: Plan = {
		id = skillId,
		branch = skill.branch,
		rank = rank,
		targeting = cast.targeting,
		shape = cast.shape,
		factor = atRank(def.baseFactor, def.perRank, rank),
		hits = 1,
		hitIntervalSeconds = 0,
		chargeSeconds = if type(def.chargeSeconds) == "number" then def.chargeSeconds else 0,
		healTotal = def.factorPer == "total",
		multiHit = 1,
		healSelfOnly = false,
		requiresHidden = false,
		dropsAggro = false,
		summonMax = DEFAULT_MAX_ACTIVE,
		trapMax = DEFAULT_MAX_ACTIVE,
		trapMines = 1,
		cleanses = false,
	}

	-- Bodenflächen: Wellen (Pfeilhagel) oder Takte (Flammensäule).
	if type(def.areaDiameterStuds) == "number" then
		plan.radius = def.areaDiameterStuds / 2
	elseif type(def.radiusStuds) == "number" then
		plan.radius = def.radiusStuds
	end
	if type(def.waves) == "number" and type(def.durationSeconds) == "number" then
		plan.hits = def.waves
		plan.hitIntervalSeconds = def.durationSeconds / def.waves
	elseif type(def.tickSeconds) == "number" and type(def.durationSeconds) == "number" then
		plan.hits = math.max(1, math.floor(def.durationSeconds / def.tickSeconds + 0.5))
		plan.hitIntervalSeconds = def.tickSeconds
	end

	if type(def.lineLengthStuds) == "number" then
		plan.length = def.lineLengthStuds
	end
	if type(def.coneDegrees) == "number" then
		plan.coneDegrees = def.coneDegrees
	end
	if type(def.projectiles) == "number" then
		plan.projectiles = def.projectiles
	end
	if type(def.targetsByRank) == "table" then
		plan.targets = def.targetsByRank[rank] or def.targetsByRank[#def.targetsByRank]
		plan.lossPerJump = def.damageLossPerJump
	end
	plan.distance = def.hopDistanceStuds or def.distanceStuds or def.dashRangeStuds

	plan.slow = def.slow
	plan.slowSeconds = def.slowSeconds
	plan.rootSeconds = atRank(def.holdSeconds, def.holdSecondsPerRank, rank)
	plan.knockbackStuds = def.knockbackStuds
	plan.interrupts = def.interruptsCasting == true
	plan.markBonus = atRank(def.damageTakenBonus, def.damageTakenBonusPerRank, rank)
	if plan.markBonus then
		plan.markSeconds = def.durationSeconds
	end
	if type(def.poisonTicks) == "number" then
		plan.poisonTicks = def.poisonTicks
		plan.poisonTickFactor = atRank(def.poisonTickFactor, def.poisonTickFactorPerRank, rank)
		plan.poisonSeconds = def.poisonSeconds
	end

	if type(def.damageBonus) == "number" then
		plan.buffKind = "damageBonus"
		plan.buffValue = atRank(def.damageBonus, def.damageBonusPerRank, rank)
	elseif type(def.attackSpeedBonus) == "number" then
		plan.buffKind = "attackSpeed"
		plan.buffValue = atRank(def.attackSpeedBonus, def.attackSpeedBonusPerRank, rank)
	end
	if plan.buffKind then
		plan.buffSeconds = def.durationSeconds
		plan.buffRadius = def.radiusStuds
	end

	if type(def.stanceSeconds) == "number" then
		plan.stanceSeconds = def.stanceSeconds
	end
	if type(def.absorbFractionOfMaxHp) == "number" then
		plan.shieldFraction = atRank(def.absorbFractionOfMaxHp, def.absorbFractionPerRank, rank)
		plan.shieldSeconds = def.durationSeconds
	end
	if def.kind == "heal" then
		plan.healSeconds = def.durationSeconds
		plan.healRadius = def.radiusStuds
	end
	return plan
end

-- Wirkdauer und Stärke eines Kontrolleffekts gegen ein Ziel (skills.md „Kontrolleffekte“):
--   Boss: immun gegen Festhalten/Betäuben (Dauer 0), Verlangsamung halbiert (Stärke);
--   Elite: halbe Dauer; gleicher Effekt binnen repeatWindowSeconds erneut: halbe Dauer.
-- Rückgabe: (Dauer in Sekunden, Stärke). Dauer 0 = wirkungslos („Immun“). Stärke ist der Wert der
-- Verlangsamung (0..1), sonst 1.
function SkillCast.control(
	config: SkillRules.Config,
	kind: ControlKind,
	amount: number,
	seconds: number,
	target: TargetKind,
	repeated: boolean
): (number, number)
	local control = config.control
	local strength = if kind == "slow" then amount else 1
	if target == "boss" then
		if table.find(control.bossImmuneTo, kind) then
			return 0, strength
		end
		if kind == "slow" then
			strength *= control.bossSlowFactor
		end
	end
	local duration = seconds
	if target == "elite" then
		duration *= control.eliteDurationFactor
	end
	if repeated then
		duration *= control.repeatDurationFactor
	end
	return duration, strength
end

return SkillCast

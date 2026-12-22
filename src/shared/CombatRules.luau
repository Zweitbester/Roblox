--!strict
-- CombatRules: reine Kampfregeln des Basisangriffs (T-0018). Keine Roblox-Dienste, keine Zufallszahlen:
-- Würfe kommen als Argument, die Zeit auch. Alle Zahlen aus data/balance/combat.json und stats.json.
-- Formeln: design/systems/stats.md (Trefferchance, Streiftreffer, Krit, Schutz), Prüfung der Absicht:
-- design/systems/skills.md, Abschnitt „Server / Client“. Tests: tests/CombatRules.spec.luau.
-- Der Server (CombatService) verbindet diese Regeln mit der Welt; der Client sendet nur die Absicht.

local CharacterRules = require(script.Parent.CharacterRules)
local ClassRules = require(script.Parent.ClassRules)
local DerivedStats = require(script.Parent.DerivedStats)
local EquipmentStats = require(script.Parent.EquipmentStats)
local Progression = require(script.Parent.Progression)

export type BasicAttackConfig = {
	skillFactor: number,
	cooldownSeconds: number,
	cooldownToleranceSeconds: number,
	rangeToleranceStuds: number,
	rangeByAttribute: { [string]: number },
	weaponItemLevelPerCharacterLevel: number,
	unarmedDamageFactor: number, -- ohne Waffe: Anteil an W der Charakterstufe (T-0054)
}

export type MonsterConfig = {
	aggroRange: number,
	attackRange: number,
	leashDistance: number,
	attackIntervalSeconds: number,
	moveSpeed: number,
	bodyRadius: number,
	returnReachedDistance: number,
	thinkIntervalSeconds: number,
	respawnSeconds: number,
	dexterity: number,
	attribute: number,
	armor: number,
	critChance: number,
	baseXp: number, -- Grundwert für Stufe 1
	xpLevelExponent: number, -- XP wachsen mit Gegnerstufe^Exponent
	eliteXpFactor: number,
	interruptLockSeconds: number, -- unterbrochene Fähigkeit ist so lange gesperrt (T-0027)
	bodyHeight: number,
	bodyWidth: number,
}

export type DummySpawn = { x: number, z: number, level: number, elite: boolean }

export type Config = {
	basicAttack: BasicAttackConfig,
	targeting: { coneDegrees: number },
	limits: { maxTargetId: number },
	monster: MonsterConfig,
	dummies: { DummySpawn },
}

-- Werte eines Angreifers für eine Trefferberechnung (Spieler oder Monster).
export type Attacker = {
	level: number,
	weaponDamage: number, -- W
	attribute: number, -- A
	accuracy: number, -- P
	critChance: number, -- 0..1
}

-- Werte eines Verteidigers.
export type Defender = {
	level: number,
	evasion: number, -- E
	armor: number, -- Rüstung (0 = kein Schutz)
}

-- Würfe: gleichverteilt in [0, 1). hit: Trefferwurf, crit: Kritwurf.
export type Rolls = { hit: number, crit: number }

export type Outcome = "hit" | "graze" | "crit"

export type HitResult = {
	outcome: Outcome,
	damage: number, -- ganze Zahl, mindestens 1
	rawDamage: number, -- exakter Wert vor dem Runden
	hitChance: number,
}

export type AttackCheck = {
	attackerAlive: boolean,
	targetExists: boolean,
	targetAlive: boolean,
	distance: number?, -- Abstand zum Ziel (Körperrand zu Körperrand), nil wenn kein Ziel
	range: number, -- Reichweite des Angriffs ohne Toleranz
	now: number, -- Serverzeit in Sekunden
	lastAttackAt: number?, -- Serverzeit des letzten angenommenen Angriffs dieses Spielers
	cooldownFactor: number?, -- Faktor auf die Abklingzeit (Angriffstempo-Bonus: < 1); nil = 1
	lineOfSight: () -> boolean, -- wird erst nach den billigen Prüfungen aufgerufen
}

local CombatRules = {}

-- Attribute, die bei mindestens einer Klasse Hauptattribut sind (nur dafür braucht der Basisangriff
-- eine Reichweite). Sortiert, ohne Doppelte.
function CombatRules.primaryAttributes(classes: ClassRules.Config): { string }
	local seen: { [string]: boolean } = {}
	local list: { string } = {}
	for _, stats in classes.stats do
		if not seen[stats.primaryAttribute] then
			seen[stats.primaryAttribute] = true
			table.insert(list, stats.primaryAttribute)
		end
	end
	table.sort(list)
	return list
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local BASIC_POSITIVE = {
	"cooldownSeconds",
	"rangeToleranceStuds",
	"weaponItemLevelPerCharacterLevel",
	"unarmedDamageFactor",
}
local MONSTER_POSITIVE = {
	"aggroRange",
	"attackRange",
	"leashDistance",
	"attackIntervalSeconds",
	"moveSpeed",
	"bodyRadius",
	"returnReachedDistance",
	"thinkIntervalSeconds",
	"respawnSeconds",
	"baseXp",
	"xpLevelExponent",
	"eliteXpFactor",
	"interruptLockSeconds",
	"bodyHeight",
	"bodyWidth",
}
local MONSTER_NON_NEGATIVE = { "dexterity", "attribute", "armor", "critChance" }

-- Prüft combat.json. attributeIds: Attribute, die eine Reichweite brauchen (primaryAttributes).
-- Fehler: (nil, Meldung).
function CombatRules.load(raw: any, attributeIds: { string }): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "combat.json: keine Tabelle"
	end
	local basic = raw.basicAttack
	if type(basic) ~= "table" then
		return nil, "combat.json: basicAttack fehlt"
	end
	if not isFiniteNumber(basic.skillFactor) or basic.skillFactor < 0 then
		return nil, "combat.json: basicAttack.skillFactor fehlt oder ist negativ"
	end
	for _, key in BASIC_POSITIVE do
		if not isPositive(basic[key]) then
			return nil, string.format("combat.json: basicAttack.%s fehlt oder ist nicht > 0", key)
		end
	end
	if not isFiniteNumber(basic.cooldownToleranceSeconds) or basic.cooldownToleranceSeconds < 0 then
		return nil, "combat.json: basicAttack.cooldownToleranceSeconds fehlt oder ist negativ"
	end
	if basic.cooldownToleranceSeconds >= basic.cooldownSeconds then
		return nil, "combat.json: cooldownToleranceSeconds muss kleiner als cooldownSeconds sein"
	end
	if basic.unarmedDamageFactor > 1 then
		return nil, "combat.json: basicAttack.unarmedDamageFactor darf höchstens 1 sein"
	end
	if type(basic.rangeByAttribute) ~= "table" then
		return nil, "combat.json: basicAttack.rangeByAttribute fehlt"
	end
	for _, id in attributeIds do
		if not isPositive(basic.rangeByAttribute[id]) then
			return nil,
				string.format("combat.json: rangeByAttribute.%s fehlt oder ist nicht > 0", id)
		end
	end

	if type(raw.targeting) ~= "table" or not isPositive(raw.targeting.coneDegrees) then
		return nil, "combat.json: targeting.coneDegrees fehlt oder ist nicht > 0"
	end
	if raw.targeting.coneDegrees > 360 then
		return nil, "combat.json: targeting.coneDegrees darf höchstens 360 sein"
	end
	if type(raw.limits) ~= "table" or not isPositive(raw.limits.maxTargetId) then
		return nil, "combat.json: limits.maxTargetId fehlt oder ist nicht > 0"
	end

	local monster = raw.monster
	if type(monster) ~= "table" then
		return nil, "combat.json: monster fehlt"
	end
	for _, key in MONSTER_POSITIVE do
		if not isPositive(monster[key]) then
			return nil, string.format("combat.json: monster.%s fehlt oder ist nicht > 0", key)
		end
	end
	for _, key in MONSTER_NON_NEGATIVE do
		if not isFiniteNumber(monster[key]) or monster[key] < 0 then
			return nil, string.format("combat.json: monster.%s fehlt oder ist negativ", key)
		end
	end
	if monster.critChance > 1 then
		return nil, "combat.json: monster.critChance muss zwischen 0 und 1 liegen"
	end
	if
		monster.attackRange > monster.leashDistance
		or monster.aggroRange > monster.leashDistance
	then
		return nil,
			"combat.json: monster.leashDistance muss mindestens so groß wie Aggro- und Angriffsreichweite sein"
	end

	if type(raw.dummies) ~= "table" then
		return nil, "combat.json: dummies fehlt"
	end
	for index, dummy in raw.dummies do
		if
			type(dummy) ~= "table"
			or not isFiniteNumber(dummy.x)
			or not isFiniteNumber(dummy.z)
			or not isFiniteNumber(dummy.level)
			or dummy.level < 1
			or dummy.level % 1 ~= 0
			or type(dummy.elite) ~= "boolean"
		then
			return nil, string.format("combat.json: dummies[%d] ist ungültig", index)
		end
	end
	return raw :: any, nil
end

-- Reichweite des Basisangriffs je maßgeblichem Attribut (ohne Toleranz). nil bei unbekanntem Attribut.
function CombatRules.attackRange(config: Config, primaryAttribute: string): number?
	return config.basicAttack.rangeByAttribute[primaryAttribute]
end

-- Prüft die Absicht „Basisangriff auf Ziel“. Rückgabe (ok, Code); Codes: "ok", "dead" (Angreifer tot),
-- "noTarget" (Ziel unbekannt oder tot), "cooldown", "outOfRange", "blocked" (keine Sichtlinie).
-- Reihenfolge: billig vor teuer; die Sichtlinie (Raycast) kommt zuletzt.
function CombatRules.checkAttack(config: Config, check: AttackCheck): (boolean, string)
	if not check.attackerAlive then
		return false, "dead"
	end
	if not check.targetExists or not check.targetAlive or check.distance == nil then
		return false, "noTarget"
	end
	local basic = config.basicAttack
	local last = check.lastAttackAt
	local cooldown = basic.cooldownSeconds * (check.cooldownFactor or 1)
	if last ~= nil and check.now - last < cooldown - basic.cooldownToleranceSeconds then
		return false, "cooldown"
	end
	if check.distance > check.range + basic.rangeToleranceStuds then
		return false, "outOfRange"
	end
	if not check.lineOfSight() then
		return false, "blocked"
	end
	return true, "ok"
end

-- Auf ganze Zahl runden (ab 0,5 auf), mindestens 1 bei positivem Rohschaden.
function CombatRules.roundDamage(raw: number): number
	if raw <= 0 then
		return 0
	end
	return math.max(1, math.floor(raw + 0.5))
end

-- Berechnet Ausgang und Schaden eines Treffers auf ein getroffenes Ziel (Zielfläche getroffen):
-- Trefferwurf unter der Trefferchance = Treffer (mit Kritchance), sonst Streiftreffer (30 %, kein Krit).
function CombatRules.resolveHit(
	derived: DerivedStats.Config,
	attacker: Attacker,
	defender: Defender,
	rolls: Rolls,
	skillFactor: number?
): HitResult
	local chance = DerivedStats.hitChance(derived, attacker.accuracy, defender.evasion)
	local outcome: Outcome = "hit"
	if rolls.hit >= chance then
		outcome = "graze"
	elseif rolls.crit < attacker.critChance then
		outcome = "crit"
	end
	local raw = DerivedStats.hitDamage(derived, {
		weaponDamage = attacker.weaponDamage,
		attribute = attacker.attribute,
		skillFactor = skillFactor,
		crit = outcome == "crit",
		graze = outcome == "graze",
		protection = DerivedStats.protection(derived, defender.armor, attacker.level),
	})
	return {
		outcome = outcome,
		damage = CombatRules.roundDamage(raw),
		rawDamage = raw,
		hitChance = chance,
	}
end

-- Skaliert den Schaden eines Treffers (Buffs, Markierung): neuer Rohschaden = alter × multiplier (nie
-- negativ), erneut gerundet. Ausgang und Trefferchance bleiben.
function CombatRules.scaleDamage(result: HitResult, multiplier: number): HitResult
	if multiplier == 1 then
		return result
	end
	local raw = result.rawDamage * math.max(0, multiplier)
	return {
		outcome = result.outcome,
		damage = CombatRules.roundDamage(raw),
		rawDamage = raw,
		hitChance = result.hitChance,
	}
end

-- Angriffswerte eines Spielercharakters. gear: Werte der angelegten Ausrüstung (EquipmentStats), nil = nichts
-- angelegt. Waffenlos zählt W der Charakterstufe × unarmedDamageFactor; eine Waffe ersetzt ihn nur, wenn sie
-- stärker ist (eine angelegte Waffe ist also nie schlechter als keine). Maßgebliches Attribut = Hauptattribut
-- der Hauptklasse (profile, T-0033), ohne Profil das der Startklasse.
function CombatRules.playerAttacker(
	rules: CharacterRules.Rules,
	config: Config,
	character: CharacterRules.CharacterData,
	profile: CharacterRules.ClassProfile?,
	gear: EquipmentStats.Gear?
): (Attacker, number)
	local classStats =
		ClassRules.stats(rules.classes, if profile then profile.classId else character.startClass)
	assert(classStats, "CombatRules: unbekannte Klasse")
	local summary = CharacterRules.summary(rules, character, nil, profile)
	local itemLevel = character.level * config.basicAttack.weaponItemLevelPerCharacterLevel
	local unarmed = DerivedStats.weaponDamage(rules.derived, itemLevel)
		* config.basicAttack.unarmedDamageFactor
	local critChance = summary.critChance
	if gear and gear.critChance > 0 then
		critChance = math.min(rules.derived.crit.max, critChance + gear.critChance)
	end
	local attacker: Attacker = {
		level = character.level,
		weaponDamage = math.max(unarmed, if gear then gear.weaponDamage else 0),
		attribute = summary.attributes[classStats.primaryAttribute] or 0,
		accuracy = summary.accuracy,
		critChance = critChance,
	}
	local range = CombatRules.attackRange(config, classStats.primaryAttribute)
	assert(range, "CombatRules: keine Reichweite für " .. classStats.primaryAttribute)
	return attacker, range
end

-- Verteidigungswerte eines Spielercharakters: Rüstung und Ausweich-Abzug kommen aus der Ausrüstung.
function CombatRules.playerDefender(
	rules: CharacterRules.Rules,
	character: CharacterRules.CharacterData,
	profile: CharacterRules.ClassProfile?,
	gear: EquipmentStats.Gear?
): Defender
	local summary = CharacterRules.summary(rules, character, nil, profile)
	return {
		level = character.level,
		evasion = summary.evasion * (1 - (if gear then gear.evasionPenalty else 0)),
		armor = if gear then gear.armor else 0,
	}
end

-- Angriffswerte eines Monsters der Stufe level (Rohschaden aus der Gegner-Referenz, kein Attributbonus).
function CombatRules.monsterAttacker(
	derived: DerivedStats.Config,
	config: Config,
	level: number,
	elite: boolean
): Attacker
	local m = config.monster
	return {
		level = level,
		weaponDamage = DerivedStats.monsterDamage(derived, level, elite),
		attribute = m.attribute,
		accuracy = DerivedStats.accuracy(derived, level, m.dexterity, m.attribute),
		critChance = m.critChance,
	}
end

-- Verteidigungswerte eines Monsters der Stufe level.
function CombatRules.monsterDefender(
	derived: DerivedStats.Config,
	config: Config,
	level: number
): Defender
	local m = config.monster
	return {
		level = level,
		evasion = DerivedStats.evasion(derived, level, m.dexterity, 0),
		armor = m.armor,
	}
end

-- Erfahrung für den Sieg über ein Monster (T-0023): baseXp × Gegnerstufe^xpLevelExponent × xpFactor,
-- Elite × eliteXpFactor, Einstiegsbonus (nur mit layer, Ebene 1..), dann Stufenunterschied nach
-- stats.json; einmal auf ganze Erfahrung gerundet. xpFactor: Familienfaktor des Gegners (Standard 1).
function CombatRules.monsterXp(
	progression: Progression.Config,
	config: Config,
	playerLevel: number,
	monsterLevel: number,
	elite: boolean,
	xpFactor: number?,
	layer: number?
): number
	local m = config.monster
	local base = m.baseXp * monsterLevel ^ m.xpLevelExponent * (xpFactor or 1)
	if elite then
		base *= m.eliteXpFactor
	end
	if layer then
		base *= Progression.starterFactor(progression, layer)
	end
	return Progression.xpForKill(progression, base, playerLevel, monsterLevel)
end

return CombatRules

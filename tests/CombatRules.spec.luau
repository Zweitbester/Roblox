--!strict
-- Tests für ReplicatedStorage.Shared.CombatRules (T-0018): Prüfung der Absicht, Treffer-/Krit-Grenzen,
-- Schadensrechnung, Spieler- und Monsterwerte, Erfahrung. Formeln: design/systems/stats.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9
local NOW = 1_765_000_000

local function rules(): CharacterRules.Rules
	return CharacterTestData.rules()
end

local function rawCombat(): any
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

local function combat(): CombatRules.Config
	local config, err =
		CombatRules.load(rawCombat(), CombatRules.primaryAttributes(rules().classes))
	return assert(config, err)
end

-- Marker für „Wert auf nil setzen“ (ein nil in der Override-Tabelle überschreibt nichts).
local NONE = {}

local function check(overrides: { [string]: any }?): CombatRules.AttackCheck
	local base: any = {
		attackerAlive = true,
		targetExists = true,
		targetAlive = true,
		distance = 5,
		range = 8,
		now = 100,
		lastAttackAt = nil,
		lineOfSight = function(): boolean
			return true
		end,
	}
	for key, value in overrides or {} do
		base[key] = if value == NONE then nil else value
	end
	return base
end

local function attacker(overrides: { [string]: any }?): CombatRules.Attacker
	local base: any =
		{ level = 1, weaponDamage = 10, attribute = 40, accuracy = 12, critChance = 0.05 }
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

local function defender(overrides: { [string]: any }?): CombatRules.Defender
	local base: any = { level = 1, evasion = 12, armor = 0 }
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

tests["load: echte Daten sind gültig"] = function()
	local config = combat()
	Expect.equal(config.basicAttack.cooldownSeconds, 0.6, "Abklingzeit")
	Expect.truthy(#config.dummies >= 1, "mindestens ein Test-Gegner")
end

tests["load: fehlende Reichweite, falsche Toleranz, Leine und Gegner werden abgelehnt"] = function()
	local ids = CombatRules.primaryAttributes(rules().classes)
	local raw = rawCombat()
	raw.basicAttack.rangeByAttribute.wisdom = nil
	Expect.truthy(table.find(ids, "wisdom"), "Weisheit ist Hauptattribut einer Klasse")
	local config, err = CombatRules.load(raw, ids)
	Expect.isNil(config, "Reichweite fehlt")
	Expect.contains(err, "wisdom", "Meldung nennt das Attribut")

	raw = rawCombat()
	raw.basicAttack.cooldownToleranceSeconds = raw.basicAttack.cooldownSeconds
	config = CombatRules.load(raw, ids)
	Expect.isNil(config, "Toleranz >= Abklingzeit")

	raw = rawCombat()
	raw.monster.leashDistance = raw.monster.aggroRange - 1
	config = CombatRules.load(raw, ids)
	Expect.isNil(config, "Leine kürzer als Aggro")

	raw = rawCombat()
	raw.dummies[1].level = 0
	config = CombatRules.load(raw, ids)
	Expect.isNil(config, "Gegnerstufe 0")

	raw = rawCombat()
	raw.monster.baseXp = math.huge
	config = CombatRules.load(raw, ids)
	Expect.isNil(config, "unendlich")
end

tests["checkAttack: gültige Absicht"] = function()
	local ok, code = CombatRules.checkAttack(combat(), check())
	Expect.equal(ok, true)
	Expect.equal(code, "ok")
end

tests["checkAttack: tot, kein Ziel, totes Ziel"] = function()
	local config = combat()
	local _, dead = CombatRules.checkAttack(config, check({ attackerAlive = false }))
	Expect.equal(dead, "dead", "Angreifer tot")
	local _, none =
		CombatRules.checkAttack(config, check({ targetExists = false, distance = NONE }))
	Expect.equal(none, "noTarget", "Ziel unbekannt")
	local _, gone = CombatRules.checkAttack(config, check({ targetAlive = false }))
	Expect.equal(gone, "noTarget", "Ziel tot")
	local _, noDistance = CombatRules.checkAttack(config, check({ distance = NONE }))
	Expect.equal(noDistance, "noTarget", "ohne Abstand")
end

tests["checkAttack: Abklingzeit mit Toleranz (Grenzen 0,6 s minus 0,1 s)"] = function()
	local config = combat()
	local cooldown = config.basicAttack.cooldownSeconds
	local tolerance = config.basicAttack.cooldownToleranceSeconds
	local edge = cooldown - tolerance
	local ok = CombatRules.checkAttack(config, check({ lastAttackAt = 100 - edge }))
	Expect.equal(ok, true, "genau an der Grenze")
	local early, code = CombatRules.checkAttack(config, check({ lastAttackAt = 100 - edge + 0.01 }))
	Expect.equal(early, false, "knapp zu früh")
	Expect.equal(code, "cooldown")
	local first = CombatRules.checkAttack(config, check({ lastAttackAt = NONE }))
	Expect.equal(first, true, "erster Angriff")
	local spam = CombatRules.checkAttack(config, check({ lastAttackAt = 100 }))
	Expect.equal(spam, false, "gleicher Zeitpunkt")
end

tests["checkAttack: Reichweite mit Toleranz"] = function()
	local config = combat()
	local limit = 8 + config.basicAttack.rangeToleranceStuds
	local inside = CombatRules.checkAttack(config, check({ range = 8, distance = limit }))
	Expect.equal(inside, true, "genau Reichweite + Toleranz")
	local outside, code =
		CombatRules.checkAttack(config, check({ range = 8, distance = limit + 0.01 }))
	Expect.equal(outside, false)
	Expect.equal(code, "outOfRange")
end

tests["checkAttack: Sichtlinie nur, wenn alles andere passt"] = function()
	local config = combat()
	local calls = 0
	local blockedSight = function(): boolean
		calls += 1
		return false
	end
	local ok, code = CombatRules.checkAttack(config, check({ lineOfSight = blockedSight }))
	Expect.equal(ok, false)
	Expect.equal(code, "blocked")
	Expect.equal(calls, 1, "Raycast einmal")
	CombatRules.checkAttack(config, check({ lineOfSight = blockedSight, distance = 500 }))
	CombatRules.checkAttack(config, check({ lineOfSight = blockedSight, attackerAlive = false }))
	Expect.equal(calls, 1, "kein Raycast bei Reichweiten- oder Zustandsfehler")
end

tests["roundDamage: auf ganze Zahlen, mindestens 1"] = function()
	Expect.equal(CombatRules.roundDamage(0), 0, "kein Schaden bleibt 0")
	Expect.equal(CombatRules.roundDamage(0.2), 1, "Minimum 1")
	Expect.equal(CombatRules.roundDamage(2.49), 2)
	Expect.equal(CombatRules.roundDamage(2.5), 3, "ab 0,5 auf")
end

tests["resolveHit: Trefferwurf an der Grenze der Trefferchance (P = E: 85 %)"] = function()
	local derived = rules().derived
	local a, d = attacker(), defender()
	local hit = CombatRules.resolveHit(derived, a, d, { hit = 0.8499, crit = 0.99 }, nil)
	Expect.equal(hit.outcome, "hit", "knapp darunter")
	Expect.near(hit.hitChance, 0.85, EPSILON, "Trefferchance")
	local graze = CombatRules.resolveHit(derived, a, d, { hit = 0.85, crit = 0.99 }, nil)
	Expect.equal(graze.outcome, "graze", "genau auf der Chance = Streiftreffer")
end

tests["resolveHit: Trefferchance wird auf 60-98 % begrenzt"] = function()
	local derived = rules().derived
	local strong = CombatRules.resolveHit(
		derived,
		attacker({ accuracy = 1000 }),
		defender({ evasion = 1 }),
		{ hit = 0, crit = 1 },
		nil
	)
	Expect.near(strong.hitChance, 0.98, EPSILON, "Obergrenze")
	local weak = CombatRules.resolveHit(
		derived,
		attacker({ accuracy = 1 }),
		defender({ evasion = 1000 }),
		{ hit = 0, crit = 1 },
		nil
	)
	Expect.near(weak.hitChance, 0.6, EPSILON, "Untergrenze")
end

tests["resolveHit: Krit nur bei Treffer, Grenze bei der Kritchance"] = function()
	local derived = rules().derived
	local a, d = attacker({ critChance = 0.05 }), defender()
	local crit = CombatRules.resolveHit(derived, a, d, { hit = 0, crit = 0.0499 }, nil)
	Expect.equal(crit.outcome, "crit", "knapp unter 5 %")
	local plain = CombatRules.resolveHit(derived, a, d, { hit = 0, crit = 0.05 }, nil)
	Expect.equal(plain.outcome, "hit", "genau 5 % ist kein Krit")
	local graze = CombatRules.resolveHit(derived, a, d, { hit = 0.99, crit = 0 }, nil)
	Expect.equal(graze.outcome, "graze", "Streiftreffer kann nie kritisch sein")
	local never =
		CombatRules.resolveHit(derived, attacker({ critChance = 0 }), d, { hit = 0, crit = 0 }, nil)
	Expect.equal(never.outcome, "hit", "Kritchance 0 gibt nie Krit")
end

tests["resolveHit: Schaden W × (1 + A/40), Krit 150 %, Streiftreffer 30 %"] = function()
	local derived = rules().derived
	local a, d = attacker(), defender() -- W 10, A 40 -> 20
	local hit = CombatRules.resolveHit(derived, a, d, { hit = 0, crit = 0.99 }, nil)
	Expect.equal(hit.damage, 20, "Treffer")
	local crit = CombatRules.resolveHit(derived, a, d, { hit = 0, crit = 0 }, nil)
	Expect.equal(crit.damage, 30, "Krit")
	local graze = CombatRules.resolveHit(derived, a, d, { hit = 0.99, crit = 0 }, nil)
	Expect.equal(graze.damage, 6, "Streiftreffer 30 % von 20")
	local skill = CombatRules.resolveHit(derived, a, d, { hit = 0, crit = 0.99 }, 2)
	Expect.equal(skill.damage, 40, "Skillfaktor 2")
end

tests["resolveHit: Schutz = Rüstung / (Rüstung + 40 + 12 × Stufe des Angreifers)"] = function()
	local derived = rules().derived
	local result = CombatRules.resolveHit(
		derived,
		attacker(),
		defender({ armor = 40 }),
		{ hit = 0, crit = 0.99 },
		nil
	)
	-- 40 / (40 + 40 + 12) = 0,4348; 20 × (1 − 0,4348) = 11,30
	Expect.near(result.rawDamage, 20 * (1 - 40 / 92), 1e-6, "Rohschaden")
	Expect.equal(result.damage, 11, "gerundet")
	local capped = CombatRules.resolveHit(
		derived,
		attacker(),
		defender({ armor = 1e9 }),
		{ hit = 0, crit = 0.99 },
		nil
	)
	Expect.equal(capped.damage, 5, "Schutz höchstens 75 %")
end

tests["playerAttacker: Werte aus Charakter und Klasse (Ork-Krieger Stufe 1)"] = function()
	local r = rules()
	local config = combat()
	local character = assert(CharacterRules.create(r, "ork", "krieger", NOW))
	local a, range = CombatRules.playerAttacker(r, config, character)
	Expect.equal(a.level, 1)
	Expect.near(a.weaponDamage, 7.6 * 0.95, EPSILON, "waffenlos: (6 + 1,6 × Stufe 1) × 0,95")
	Expect.equal(a.attribute, 15, "STÄ 10 + 3 Rasse + 2 Klasse")
	Expect.equal(range, config.basicAttack.rangeByAttribute.strength, "Nahkampf-Reichweite")
	Expect.truthy(a.critChance >= 0.05, "Krit mindestens Grundwert")
	local d = CombatRules.playerDefender(r, character)
	Expect.equal(d.armor, 0, "ohne Ausrüstung")
	Expect.equal(d.level, 1)
end

tests["playerAttacker: Reichweite folgt dem Hauptattribut der Klasse"] = function()
	local r = rules()
	local config = combat()
	for _, classId in ClassRules.starterIds(r.classes) do
		local character = assert(CharacterRules.create(r, "mensch", classId, NOW))
		local _, range = CombatRules.playerAttacker(r, config, character)
		local stats = assert(ClassRules.stats(r.classes, classId))
		Expect.equal(
			range,
			config.basicAttack.rangeByAttribute[stats.primaryAttribute],
			classId .. ": Reichweite"
		)
	end
end

tests["Normaler Gegner Stufe 1 fällt nach 3 bis 5 Treffern des Ork-Kriegers"] = function()
	local r = rules()
	local config = combat()
	local character = assert(CharacterRules.create(r, "ork", "krieger", NOW))
	local a = CombatRules.playerAttacker(r, config, character)
	local d = CombatRules.monsterDefender(r.derived, config, 1)
	local hp = 30 + 9 * 1 + 0.2 -- monsterHp Stufe 1
	local hits = 0
	while hp > 0 and hits < 20 do
		local result = CombatRules.resolveHit(r.derived, a, d, { hit = 0, crit = 0.99 }, 1)
		hp -= result.damage
		hits += 1
	end
	Expect.truthy(hits >= 3 and hits <= 5, "Treffer bis zum Tod: " .. tostring(hits))
end

tests["Monster: Rohschaden 8 + 2,4 × L (Elite × 1,5), Verteidigung nach Stufe"] = function()
	local r = rules()
	local config = combat()
	local normal = CombatRules.monsterAttacker(r.derived, config, 1, false)
	Expect.near(normal.weaponDamage, 10.4, EPSILON, "Stufe 1")
	local elite = CombatRules.monsterAttacker(r.derived, config, 1, true)
	Expect.near(elite.weaponDamage, 15.6, EPSILON, "Elite")
	Expect.equal(normal.attribute, 0, "kein Attributbonus")
	Expect.equal(normal.critChance, 0, "Monster würfeln keinen Krit")
	Expect.equal(normal.accuracy, 2 * 1 + config.monster.dexterity, "Präzision")
	local def = CombatRules.monsterDefender(r.derived, config, 5)
	Expect.equal(def.evasion, 2 * 5 + config.monster.dexterity, "Ausweichen")

	local character = assert(CharacterRules.create(r, "ork", "krieger", NOW))
	local target = CombatRules.playerDefender(r, character)
	local hit = CombatRules.resolveHit(r.derived, normal, target, { hit = 0, crit = 0 }, nil)
	Expect.equal(hit.damage, 10, "Treffer auf Spieler ohne Rüstung (10,4 gerundet)")
	local eliteHit = CombatRules.resolveHit(r.derived, elite, target, { hit = 0, crit = 0 }, nil)
	Expect.equal(eliteHit.damage, 16, "Elite-Treffer (15,6 gerundet)")
end

tests["checkAttack: Angriffstempo verkürzt die Abklingzeit (cooldownFactor)"] = function()
	local config = combat()
	local cooldown = config.basicAttack.cooldownSeconds
	local tolerance = config.basicAttack.cooldownToleranceSeconds
	-- Tempo +100 % (Faktor 0,5): halbe Abklingzeit minus Toleranz (mit Abstand zur Grenze, wegen Rundung).
	local edge = cooldown * 0.5 - tolerance
	local margin = 0.001
	local ok = CombatRules.checkAttack(
		config,
		check({ lastAttackAt = 100 - (edge + margin), cooldownFactor = 0.5 })
	)
	Expect.equal(ok, true, "knapp nach der verkürzten Grenze")
	local early, code = CombatRules.checkAttack(
		config,
		check({ lastAttackAt = 100 - (edge - margin), cooldownFactor = 0.5 })
	)
	Expect.equal(early, false, "knapp vor der verkürzten Grenze")
	Expect.equal(code, "cooldown")
	local normal = CombatRules.checkAttack(
		config,
		check({ lastAttackAt = 100 - (edge + margin), cooldownFactor = 1 })
	)
	Expect.equal(normal, false, "ohne Tempo-Bonus derselbe Abstand zu kurz")
	local missing = CombatRules.checkAttack(config, check({ lastAttackAt = 100 - (edge + margin) }))
	Expect.equal(missing, false, "ohne cooldownFactor gilt 1")
end

tests["scaleDamage: Schaden × Faktor, neu gerundet, Ausgang bleibt, nie negativ"] = function()
	local base: CombatRules.HitResult =
		{ outcome = "crit", damage = 10, rawDamage = 10.4, hitChance = 0.8 }
	local same = CombatRules.scaleDamage(base, 1)
	Expect.equal(same.damage, 10, "Faktor 1 ändert nichts")
	local more = CombatRules.scaleDamage(base, 1.1)
	Expect.near(more.rawDamage, 11.44, EPSILON, "Rohschaden")
	Expect.equal(more.damage, 11, "gerundet")
	Expect.equal(more.outcome, "crit", "Ausgang bleibt")
	Expect.equal(more.hitChance, 0.8, "Trefferchance bleibt")
	Expect.equal(base.damage, 10, "Eingabe unverändert")
	local less = CombatRules.scaleDamage(base, 0.8) -- Kettenblitz: −20 %
	Expect.equal(less.damage, 8, "−20 %")
	local none = CombatRules.scaleDamage(base, -3)
	Expect.equal(none.damage, 0, "negativer Faktor ergibt 0")
	local tiny = CombatRules.scaleDamage(
		{ outcome = "hit", damage = 1, rawDamage = 1, hitChance = 0.8 },
		0.1
	)
	Expect.equal(tiny.damage, 1, "positiver Schaden bleibt mindestens 1")
end

tests["monsterXp: 3,5 × Stufe^1,1 gerundet, Elite-Faktor, Familienfaktor, Abzug für viel schwächere Gegner"] = function()
	local r = rules()
	local config = combat()
	local base = config.monster.baseXp
	local exponent = config.monster.xpLevelExponent
	Expect.equal(CombatRules.monsterXp(r.progression, config, 1, 1, false), 4, "Stufe 1: 3,5 -> 4")
	local level10 = math.floor(base * 10 ^ exponent + 0.5)
	Expect.equal(
		CombatRules.monsterXp(r.progression, config, 10, 10, false),
		level10,
		"Stufe 10 gleiche Stufe"
	)
	Expect.equal(level10, 44, "3,5 × 10^1,1 = 44,06")
	Expect.equal(
		CombatRules.monsterXp(r.progression, config, 1, 1, true),
		math.floor(base * config.monster.eliteXpFactor + 0.5),
		"Elite"
	)
	Expect.equal(
		CombatRules.monsterXp(r.progression, config, 10, 10, false, 0.5),
		math.floor(base * 10 ^ exponent * 0.5 + 0.5),
		"Familienfaktor"
	)
	Expect.equal(
		CombatRules.monsterXp(r.progression, config, 20, 1, false),
		math.floor(base * 0.1 + 0.5),
		"Mindestfaktor 10 %"
	)
	local withBonus = CombatRules.monsterXp(r.progression, config, 10, 10, false, 1, 1)
	Expect.truthy(withBonus > level10, "Einstiegsbonus in Ebene 1")
end

return tests

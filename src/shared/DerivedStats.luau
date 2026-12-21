--!strict
-- DerivedStats: abgeleitete Werte und Kampfformeln (design/systems/stats.md, „Abgeleitete Werte“ und
-- „Gegner-Referenz“). Rein: keine Roblox-Dienste; alle Zahlen aus data/balance/stats.json (derived, monster).
-- Tests: tests/DerivedStats.spec.luau. Die Formeln gelten für Spieler und Monster gleichermaßen.
-- Rückgabewerte sind exakt (nicht gerundet); gerundet wird erst bei der Anzeige.
-- Nicht Teil: Boss-Skalierung nach Gruppengröße (Boss-Ticket), Belohnungen.

export type Config = {
	hp: { base: number, perConstitution: number },
	mana: { base: number, perIntelligence: number, perWisdom: number, perLevel: number },
	manaRegen: { fractionOfMana: number, perWisdom: number, combatMultiplier: number },
	energy: { base: number, perConstitution: number, perDexterity: number }, -- aus skillCast.json resources.energy.max
	weaponDamage: { base: number, perItemLevel: number },
	damage: { attributeDivisor: number },
	healing: { attributeDivisor: number },
	protection: { armorBase: number, perAttackerLevel: number, max: number },
	magicArmor: { perWisdom: number },
	accuracy: { perLevel: number, perDexterity: number, perActionAttribute: number },
	evasion: { perLevel: number, perDexterity: number },
	hitChance: {
		base: number,
		spread: number,
		min: number,
		max: number,
		grazeDamageFactor: number,
	},
	crit: {
		base: number,
		perDexterityAbove: number,
		dexterityBaseline: number,
		max: number,
		damageFactor: number,
	},
	merchantDiscount: { perCharismaAbove: number, charismaBaseline: number, max: number },
	carryCapacity: { base: number, perStrength: number },
	monster: {
		hp: { base: number, perLevel: number, perLevelSquared: number },
		damage: { base: number, perLevel: number },
		elite: { hpFactor: number, damageFactor: number },
	},
}

-- Eingaben für den Schaden je Treffer. Fehlende Faktoren zählen als 1 (Schutz als 0).
export type HitInput = {
	weaponDamage: number, -- W
	attribute: number, -- A: maßgebliches Attribut des Angreifers
	skillFactor: number?,
	qualityFactor: number?,
	crit: boolean?, -- Kritischer Treffer (wird bei Streiftreffern ignoriert)
	graze: boolean?, -- Streiftreffer (Treffer ohne Trefferchance)
	protection: number?, -- 0..1, Ergebnis von protection() oder magicProtection()
}

local DerivedStats = {}

-- Pfade, die als endliche Zahl vorhanden sein müssen.
local REQUIRED: { { string } } = {
	{ "hp", "base" },
	{ "hp", "perConstitution" },
	{ "mana", "base" },
	{ "mana", "perIntelligence" },
	{ "mana", "perWisdom" },
	{ "mana", "perLevel" },
	{ "manaRegen", "fractionOfMana" },
	{ "manaRegen", "perWisdom" },
	{ "manaRegen", "combatMultiplier" },
	{ "weaponDamage", "base" },
	{ "weaponDamage", "perItemLevel" },
	{ "damage", "attributeDivisor" },
	{ "healing", "attributeDivisor" },
	{ "protection", "armorBase" },
	{ "protection", "perAttackerLevel" },
	{ "protection", "max" },
	{ "magicArmor", "perWisdom" },
	{ "accuracy", "perLevel" },
	{ "accuracy", "perDexterity" },
	{ "accuracy", "perActionAttribute" },
	{ "evasion", "perLevel" },
	{ "evasion", "perDexterity" },
	{ "hitChance", "base" },
	{ "hitChance", "spread" },
	{ "hitChance", "min" },
	{ "hitChance", "max" },
	{ "hitChance", "grazeDamageFactor" },
	{ "crit", "base" },
	{ "crit", "perDexterityAbove" },
	{ "crit", "dexterityBaseline" },
	{ "crit", "max" },
	{ "crit", "damageFactor" },
	{ "merchantDiscount", "perCharismaAbove" },
	{ "merchantDiscount", "charismaBaseline" },
	{ "merchantDiscount", "max" },
	{ "carryCapacity", "base" },
	{ "carryCapacity", "perStrength" },
}

local MONSTER_REQUIRED: { { string } } = {
	{ "hp", "base" },
	{ "hp", "perLevel" },
	{ "hp", "perLevelSquared" },
	{ "damage", "base" },
	{ "damage", "perLevel" },
	{ "elite", "hpFactor" },
	{ "elite", "damageFactor" },
}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function checkPaths(root: any, paths: { { string } }, label: string): string?
	for _, path in paths do
		local node: any = root
		for _, key in path do
			node = if type(node) == "table" then node[key] else nil
		end
		if not isFiniteNumber(node) then
			return string.format(
				"stats.json: %s.%s fehlt oder ist keine Zahl",
				label,
				table.concat(path, ".")
			)
		end
	end
	return nil
end

-- Prüft stats.json (derived und monster) und skillCast.json (resources.energy.max) und liefert die Formelwerte.
-- Fehler: (nil, Meldung).
function DerivedStats.load(statsRaw: any, castRaw: any): (Config?, string?)
	if type(statsRaw) ~= "table" or type(statsRaw.derived) ~= "table" then
		return nil, "stats.json: derived fehlt"
	end
	if type(statsRaw.monster) ~= "table" then
		return nil, "stats.json: monster fehlt"
	end
	local derivedError = checkPaths(statsRaw.derived, REQUIRED, "derived")
	if derivedError then
		return nil, derivedError
	end
	local monsterError = checkPaths(statsRaw.monster, MONSTER_REQUIRED, "monster")
	if monsterError then
		return nil, monsterError
	end
	local resources = if type(castRaw) == "table" then castRaw.resources else nil
	local energy = if type(resources) == "table" and type(resources.energy) == "table"
		then resources.energy.max
		else nil
	local energyError = checkPaths({ energy = energy }, {
		{ "energy", "base" },
		{ "energy", "perConstitution" },
		{ "energy", "perDexterity" },
	}, "skillCast.json resources")
	if energyError then
		return nil, energyError
	end
	local derived = statsRaw.derived
	if
		derived.damage.attributeDivisor <= 0
		or derived.healing.attributeDivisor <= 0
		or derived.hitChance.min > derived.hitChance.max
	then
		return nil, "stats.json: attributeDivisor muss > 0 und hitChance.min <= max sein"
	end

	local config = table.clone(derived)
	config.energy = table.clone(energy)
	config.monster = statsRaw.monster
	return config :: any, nil
end

local function clamp(value: number, minimum: number, maximum: number): number
	return math.min(maximum, math.max(minimum, value))
end

-- Lebenspunkte: 50 + 10 × KON + Klassen-LP-Faktor × Stufe.
function DerivedStats.hp(
	config: Config,
	constitution: number,
	classLpFactor: number,
	level: number
): number
	return config.hp.base + config.hp.perConstitution * constitution + classLpFactor * level
end

-- Mana: 30 + 5 × INT + 3 × WEI + 2 × Stufe.
function DerivedStats.mana(
	config: Config,
	intelligence: number,
	wisdom: number,
	level: number
): number
	local m = config.mana
	return m.base + m.perIntelligence * intelligence + m.perWisdom * wisdom + m.perLevel * level
end

-- Mana-Regeneration je Sekunde: 1 % des Manas + 0,1 × WEI; im Kampf halbiert.
function DerivedStats.manaRegen(
	config: Config,
	maxMana: number,
	wisdom: number,
	inCombat: boolean
): number
	local r = config.manaRegen
	local regen = r.fractionOfMana * maxMana + r.perWisdom * wisdom
	if inCombat then
		regen *= r.combatMultiplier
	end
	return regen
end

-- Energie (Höchstwert, Fernkampf): 100 + KON + 0,5 × GES. Regeneration: skillCast.json resources.energy.
function DerivedStats.energy(config: Config, constitution: number, dexterity: number): number
	local s = config.energy
	return s.base + s.perConstitution * constitution + s.perDexterity * dexterity
end

-- Waffengrundschaden W: 6 + 1,6 × Gegenstandsstufe.
function DerivedStats.weaponDamage(config: Config, itemLevel: number): number
	return config.weaponDamage.base + config.weaponDamage.perItemLevel * itemLevel
end

-- Schaden je Treffer: W × (1 + A / 40) × Skillfaktor × Qualitätsfaktor × Krit × (1 − Schutz).
-- Streiftreffer: zusätzlich × grazeDamageFactor (30 %), ohne Krit.
function DerivedStats.hitDamage(config: Config, input: HitInput): number
	local damage = input.weaponDamage * (1 + input.attribute / config.damage.attributeDivisor)
	damage *= input.skillFactor or 1
	damage *= input.qualityFactor or 1
	if input.graze then
		damage *= config.hitChance.grazeDamageFactor
	elseif input.crit then
		damage *= config.crit.damageFactor
	end
	return damage * (1 - clamp(input.protection or 0, 0, 1))
end

-- Heilung: W_Fokus × (1 + WEI / 40) × Skillfaktor × Qualitätsfaktor.
function DerivedStats.healing(
	config: Config,
	focusDamage: number,
	wisdom: number,
	skillFactor: number?,
	qualityFactor: number?
): number
	local heal = focusDamage * (1 + wisdom / config.healing.attributeDivisor)
	return heal * (skillFactor or 1) * (qualityFactor or 1)
end

-- Schutz gegen körperlichen Schaden: Rüstung / (Rüstung + 40 + 12 × Stufe des Angreifers), höchstens 75 %.
function DerivedStats.protection(config: Config, armor: number, attackerLevel: number): number
	local p = config.protection
	local denominator = armor + p.armorBase + p.perAttackerLevel * attackerLevel
	if armor <= 0 or denominator <= 0 then
		return 0
	end
	return math.min(p.max, armor / denominator)
end

-- Magierüstung: 0,5 × WEI + Ausrüstung.
function DerivedStats.magicArmor(config: Config, wisdom: number, equipmentArmor: number): number
	return config.magicArmor.perWisdom * wisdom + equipmentArmor
end

-- Magieschutz: wie Schutz, mit Magierüstung.
function DerivedStats.magicProtection(
	config: Config,
	wisdom: number,
	equipmentArmor: number,
	attackerLevel: number
): number
	local armor = DerivedStats.magicArmor(config, wisdom, equipmentArmor)
	return DerivedStats.protection(config, armor, attackerLevel)
end

-- Präzision P: 2 × Stufe + GES + 0,5 × A (A = maßgebliches Attribut der Aktion).
function DerivedStats.accuracy(
	config: Config,
	level: number,
	dexterity: number,
	actionAttribute: number
): number
	local a = config.accuracy
	return a.perLevel * level + a.perDexterity * dexterity + a.perActionAttribute * actionAttribute
end

-- Ausweichen E: 2 × Stufe + GES + Ausrüstungsbonus (schwere Rüstung: negativ).
function DerivedStats.evasion(
	config: Config,
	level: number,
	dexterity: number,
	equipmentBonus: number
): number
	local e = config.evasion
	return e.perLevel * level + e.perDexterity * dexterity + equipmentBonus
end

-- Trefferchance: 0,85 + 0,30 × (P − E) / (P + E), begrenzt auf 60–98 %.
-- Gilt nur, wenn die Trefferfläche getroffen wurde; sonst Streiftreffer.
function DerivedStats.hitChance(config: Config, accuracy: number, evasion: number): number
	local h = config.hitChance
	local total = accuracy + evasion
	local chance = h.base
	if total > 0 then
		chance += h.spread * (accuracy - evasion) / total
	end
	return clamp(chance, h.min, h.max)
end

-- Kritische Trefferchance: 5 % + 0,15 % × (GES − 10), höchstens 35 % (nie unter dem Grundwert).
function DerivedStats.critChance(config: Config, dexterity: number): number
	local c = config.crit
	local chance = c.base + c.perDexterityAbove * math.max(0, dexterity - c.dexterityBaseline)
	return math.min(c.max, chance)
end

-- Kritischer Schaden als Faktor (1,5 = 150 %).
function DerivedStats.critDamageFactor(config: Config): number
	return config.crit.damageFactor
end

-- Händlerpreis-Rabatt: 0,1 % × (CHA − 10), höchstens 10 %.
function DerivedStats.merchantDiscount(config: Config, charisma: number): number
	local d = config.merchantDiscount
	local discount = d.perCharismaAbove * math.max(0, charisma - d.charismaBaseline)
	return math.min(d.max, discount)
end

-- Traglast: 100 + 2 × STÄ, mit Rassenzuschlag als Anteil (Steinhünen 0,25).
function DerivedStats.carryCapacity(
	config: Config,
	strength: number,
	bonusFraction: number?
): number
	local c = config.carryCapacity
	return (c.base + c.perStrength * strength) * (1 + (bonusFraction or 0))
end

-- Monster der Stufe L: LP = 30 + 9 × L + 0,2 × L²; Elite × 3.
function DerivedStats.monsterHp(config: Config, level: number, elite: boolean?): number
	local m = config.monster
	local hp = m.hp.base + m.hp.perLevel * level + m.hp.perLevelSquared * level * level
	if elite then
		hp *= m.elite.hpFactor
	end
	return hp
end

-- Monster-Rohschaden je Treffer: 8 + 2,4 × L; Elite × 1,5.
function DerivedStats.monsterDamage(config: Config, level: number, elite: boolean?): number
	local m = config.monster
	local damage = m.damage.base + m.damage.perLevel * level
	if elite then
		damage *= m.elite.damageFactor
	end
	return damage
end

return DerivedStats

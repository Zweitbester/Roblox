--!strict
-- ForestRules: Wald-Gegner aus data/balance/forestMonsters.json (T-0027). Rein: Prüfen der Daten, Stufe aus
-- der Ebene, Rüstung, LP, Rudelgröße, Auswahl für eine Ebene, Umstellungspunkte der Rudel. Keine Roblox-Dienste.
-- Spec: design/systems/combat.md (Gegner-Verhalten, Fähigkeitsarten). Tests: tests/ForestRules.spec.luau.

local DerivedStats = require(script.Parent.DerivedStats)

export type Ability = {
	id: string,
	kind: string,
	cooldownSeconds: number?,
	telegraphSeconds: number?,
	castSeconds: number?,
	everySeconds: number?,
	[string]: any,
}

export type MonsterDef = {
	id: string,
	nameKey: string,
	family: string,
	role: string,
	elite: boolean,
	levelMin: number,
	levelMax: number,
	hpFactor: number,
	damageFactor: number,
	attackKind: string, -- melee | ranged | magic | air
	attackRange: number,
	aggroRange: number,
	leashDistance: number,
	attackIntervalSeconds: number,
	moveSpeed: number,
	respawnSeconds: number,
	socialAggroRadius: number,
	groupMin: number,
	groupMax: number,
	xpFactor: number,
	armorBase: number,
	armorPerLevel: number,
	abilities: { Ability },
}

export type Config = {
	monsters: { [string]: MonsterDef },
	ids: { string }, -- sortiert
	minTelegraphSeconds: number,
}

local ForestRules = {}

-- Bekannte Fähigkeitsarten (combat.md). Unbekannte Arten lehnt load ab, damit kein Tippfehler still ignoriert wird.
local KINDS: { [string]: boolean } = {
	leap = true,
	flee = true,
	ambush = true,
	reposition = true,
	surround = true,
	dotZone = true,
	healAllies = true,
	charge = true,
	groundMarker = true,
	healCurse = true,
	dive = true,
	nightActivity = true,
	shieldAllies = true,
	projectile = true,
	keepDistance = true,
	lureToHazards = true,
}

-- Arten, die der Server aktiv auslöst (Abklingzeit, Vorwarnung oder Zauberzeit).
local CASTABLE: { [string]: boolean } = {
	leap = true,
	reposition = true,
	dotZone = true,
	healAllies = true,
	charge = true,
	groundMarker = true,
	healCurse = true,
	dive = true,
	shieldAllies = true,
}

local ATTACK_KINDS: { [string]: boolean } =
	{ melee = true, ranged = true, magic = true, air = true }

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function number(raw: any, fallback: any, key: string): number?
	local value = if raw[key] ~= nil then raw[key] else fallback[key]
	if isFiniteNumber(value) then
		return value
	end
	return nil
end

function ForestRules.isCastable(kind: string): boolean
	return CASTABLE[kind] == true
end

-- Abklingzeit einer Fähigkeit (reposition: everySeconds); 0, wenn sie keine hat.
function ForestRules.cooldownOf(ability: Ability): number
	return ability.cooldownSeconds or ability.everySeconds or 0
end

-- Dauer von Zauber- oder Vorwarnzeit bis zur Wirkung (castSeconds geht vor telegraphSeconds).
function ForestRules.windupOf(ability: Ability): number
	return ability.castSeconds or ability.telegraphSeconds or 0
end

-- Unterbrechbar sind Fähigkeiten mit Zauberzeit (castSeconds); Elite und Bosse nie (das prüft der Aufrufer).
function ForestRules.isInterruptible(ability: Ability): boolean
	return ability.castSeconds ~= nil
end

local function loadAbility(id: string, raw: any, minTelegraph: number): (Ability?, string?)
	if type(raw) ~= "table" or type(raw.id) ~= "string" or type(raw.kind) ~= "string" then
		return nil, string.format("%s: Fähigkeit ohne id oder kind", id)
	end
	if not KINDS[raw.kind] then
		return nil, string.format("%s.%s: unbekannte Art %q", id, raw.id, raw.kind)
	end
	if raw.telegraphSeconds ~= nil then
		if not isFiniteNumber(raw.telegraphSeconds) or raw.telegraphSeconds < minTelegraph then
			return nil,
				string.format(
					"%s.%s: telegraphSeconds muss mindestens %s sein",
					id,
					raw.id,
					tostring(minTelegraph)
				)
		end
	end
	if
		CASTABLE[raw.kind]
		and ForestRules.windupOf(raw :: any) <= 0
		and ForestRules.cooldownOf(raw :: any) <= 0
	then
		return nil, string.format("%s.%s: weder Vorwarnung noch Abklingzeit", id, raw.id)
	end
	return raw :: any, nil
end

-- Prüft forestMonsters.json. Fehler: (nil, Meldung).
function ForestRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" or type(raw.defaults) ~= "table" or type(raw.monsters) ~= "table" then
		return nil, "forestMonsters.json: defaults oder monsters fehlt"
	end
	local defaults = raw.defaults
	local minTelegraph = defaults.minTelegraphSeconds
	if not isFiniteNumber(minTelegraph) or minTelegraph <= 0 then
		return nil, "forestMonsters.json: defaults.minTelegraphSeconds fehlt"
	end
	local config: Config = { monsters = {}, ids = {}, minTelegraphSeconds = minTelegraph }

	for id, entry in raw.monsters do
		if type(id) ~= "string" or type(entry) ~= "table" then
			return nil, "forestMonsters.json: ungültiger Eintrag in monsters"
		end
		local function fail(message: string): (Config?, string?)
			return nil, string.format("forestMonsters.json: %s: %s", id, message)
		end
		if type(entry.nameKey) ~= "string" or type(entry.family) ~= "string" then
			return fail("nameKey oder family fehlt")
		end
		if type(entry.elite) ~= "boolean" then
			return fail("elite fehlt")
		end
		local attackKind = if entry.attackKind ~= nil then entry.attackKind else defaults.attackKind
		if type(attackKind) ~= "string" or not ATTACK_KINDS[attackKind] then
			return fail("attackKind ungültig")
		end
		local levelMin, levelMax = entry.levelMin, entry.levelMax
		if
			not isFiniteNumber(levelMin)
			or not isFiniteNumber(levelMax)
			or levelMin < 1
			or levelMax < levelMin
			or levelMin % 1 ~= 0
			or levelMax % 1 ~= 0
		then
			return fail("levelMin/levelMax ungültig")
		end
		local values: { [string]: number } = {}
		for _, key in
			{
				"hpFactor",
				"damageFactor",
				"attackRange",
				"aggroRange",
				"leashDistance",
				"attackIntervalSeconds",
				"moveSpeed",
				"respawnSeconds",
				"xpFactor",
			}
		do
			local value = number(entry, defaults, key)
			if value == nil or value <= 0 then
				if not (key == "damageFactor" and value == 0) then
					return fail(key .. " fehlt oder ist nicht > 0")
				end
			end
			values[key] = value :: number
		end
		local social = number(entry, defaults, "socialAggroRadius")
		if social == nil or social < 0 then
			return fail("socialAggroRadius ungültig")
		end
		local group = if type(entry.group) == "table" then entry.group else defaults.group
		if
			type(group) ~= "table"
			or not isFiniteNumber(group.min)
			or not isFiniteNumber(group.max)
			or group.min < 1
			or group.max < group.min
		then
			return fail("group ungültig")
		end
		local armor = if type(entry.armor) == "table" then entry.armor else defaults.armor
		if
			type(armor) ~= "table"
			or not isFiniteNumber(armor.base)
			or not isFiniteNumber(armor.perLevel)
			or armor.base < 0
			or armor.perLevel < 0
		then
			return fail("armor ungültig")
		end
		if
			values.leashDistance < values.attackRange
			or values.leashDistance < values.aggroRange
		then
			return fail("leashDistance kleiner als Aggro- oder Angriffsreichweite")
		end

		local abilities: { Ability } = {}
		for _, abilityRaw in entry.abilities or {} do
			local ability, abilityError = loadAbility(id, abilityRaw, minTelegraph)
			if ability == nil then
				return nil, "forestMonsters.json: " .. (abilityError or "Fähigkeit ungültig")
			end
			table.insert(abilities, ability)
		end

		config.monsters[id] = {
			id = id,
			nameKey = entry.nameKey,
			family = entry.family,
			role = if type(entry.role) == "string" then entry.role else "N",
			elite = entry.elite,
			levelMin = levelMin,
			levelMax = levelMax,
			hpFactor = values.hpFactor,
			damageFactor = values.damageFactor,
			attackKind = attackKind,
			attackRange = values.attackRange,
			aggroRange = values.aggroRange,
			leashDistance = values.leashDistance,
			attackIntervalSeconds = values.attackIntervalSeconds,
			moveSpeed = values.moveSpeed,
			respawnSeconds = values.respawnSeconds,
			socialAggroRadius = social,
			groupMin = group.min,
			groupMax = group.max,
			xpFactor = values.xpFactor,
			armorBase = armor.base,
			armorPerLevel = armor.perLevel,
			abilities = abilities,
		}
		table.insert(config.ids, id)
	end
	table.sort(config.ids)
	if #config.ids == 0 then
		return nil, "forestMonsters.json: keine Gegner"
	end
	return config, nil
end

-- Stufe des Gegners auf Ebene layer: Ebenennummer, mindestens levelMin. Nach oben nicht begrenzt: Arten
-- niedrigerer Ebenen stehen auch auf höheren und passen sich der Ebene an (T-0063, D-0038). levelMax sagt nur,
-- wo pickFor die Art von sich aus wählt.
function ForestRules.levelFor(def: MonsterDef, layer: number): number
	return math.max(layer, def.levelMin)
end

-- Rüstung = base + perLevel x Stufe.
function ForestRules.armorAt(def: MonsterDef, level: number): number
	return def.armorBase + def.armorPerLevel * level
end

-- Lebenspunkte: Gegner-Referenz (Elite x 3 eingerechnet) x hpFactor, auf ganze Zahlen gerundet.
function ForestRules.maxHp(derived: DerivedStats.Config, def: MonsterDef, level: number): number
	return math.max(
		1,
		math.floor(DerivedStats.monsterHp(derived, level, def.elite) * def.hpFactor + 0.5)
	)
end

-- Rohschaden je Treffer (Waffenschaden W) = Referenz (Elite x 1,5) x damageFactor.
function ForestRules.weaponDamage(
	derived: DerivedStats.Config,
	def: MonsterDef,
	level: number
): number
	return DerivedStats.monsterDamage(derived, level, def.elite) * def.damageFactor
end

-- Rudelgröße aus einem Wurf roll in [0, 1): gleichverteilt zwischen groupMin und groupMax.
function ForestRules.groupSize(def: MonsterDef, roll: number): number
	local span = def.groupMax - def.groupMin + 1
	return math.clamp(def.groupMin + math.floor(roll * span), def.groupMin, def.groupMax)
end

-- Gegner für eine Ebene wählen: gleiche Elite-Art, Ebene im Stufenbereich; gibt es keinen, die mit dem
-- kleinsten Abstand zum Bereich. roll in [0, 1) wählt unter den Kandidaten (nach Id sortiert).
function ForestRules.pickFor(config: Config, layer: number, elite: boolean, roll: number): string?
	local best: { string } = {}
	local bestDistance = math.huge
	for _, id in config.ids do
		local def = config.monsters[id]
		if def.elite == elite then
			local distance = 0
			if layer < def.levelMin then
				distance = def.levelMin - layer
			elseif layer > def.levelMax then
				distance = layer - def.levelMax
			end
			if distance < bestDistance then
				bestDistance = distance
				best = { id }
			elseif distance == bestDistance then
				table.insert(best, id)
			end
		end
	end
	if #best == 0 then
		return nil
	end
	return best[math.clamp(math.floor(roll * #best) + 1, 1, #best)]
end

-- Fähigkeit einer Art (erste), nil wenn der Gegner keine hat.
function ForestRules.abilityOfKind(def: MonsterDef, kind: string): Ability?
	for _, ability in def.abilities do
		if ability.kind == kind then
			return ability
		end
	end
	return nil
end

-- Platz im Kreis um das Ziel für Rudelmitglied index (1..count): gleichmäßig verteilt, mindestens
-- minSpacingDegrees Abstand, solange sie in 360 Grad passen (sonst enger). Winkel in Grad, startet bei startDegrees.
function ForestRules.surroundAngle(
	index: number,
	count: number,
	minSpacingDegrees: number,
	startDegrees: number
): number
	if count <= 1 then
		return startDegrees
	end
	-- Mehr Mitglieder als Plätze mit dem Mindestabstand: die überzähligen teilen sich Plätze.
	local slots = count
	if minSpacingDegrees > 0 then
		slots = math.max(1, math.min(count, math.floor(360 / minSpacingDegrees)))
	end
	local slot = (index - 1) % slots
	return (startDegrees + slot * (360 / slots)) % 360
end

-- Werte der Test-Puppen aus combat.json -> monster (Standardverhalten, keine Fähigkeiten, Faktoren 1).
export type DummyValues = {
	aggroRange: number,
	attackRange: number,
	leashDistance: number,
	attackIntervalSeconds: number,
	moveSpeed: number,
	respawnSeconds: number,
	armor: number,
}

function ForestRules.dummyDef(values: DummyValues, elite: boolean, nameKey: string): MonsterDef
	return {
		id = if elite then "dummyElite" else "dummy",
		nameKey = nameKey,
		family = "dummy",
		role = "N",
		elite = elite,
		levelMin = 1,
		levelMax = 100,
		hpFactor = 1,
		damageFactor = 1,
		attackKind = "melee",
		attackRange = values.attackRange,
		aggroRange = values.aggroRange,
		leashDistance = values.leashDistance,
		attackIntervalSeconds = values.attackIntervalSeconds,
		moveSpeed = values.moveSpeed,
		respawnSeconds = values.respawnSeconds,
		socialAggroRadius = 0,
		groupMin = 1,
		groupMax = 1,
		xpFactor = 1,
		armorBase = values.armor,
		armorPerLevel = 0,
		abilities = {},
	}
end

return ForestRules

--!strict
-- ClassSkillCast: leitet aus einem Klassen-Skill (data/balance/classSkills.json) die Einsatzdaten ab,
-- die bei den Zweig-Skills in skillCast.json stehen: Zielart (`targeting`), Ausführungsart (`shape`) und
-- Reichweite. So laufen Klassen-Skills durch dieselbe Prüfung und Ausführung wie Zweig-Skills (SkillRules,
-- SkillCast, SkillService; T-0028). Rein; Tests: tests/ClassSkills.spec.luau.
--
-- Ausführbar (Stand T-0033): strike (auch mit requires = hidden), area, zone, heal, shield, buff (Schadensbonus,
-- Angriffstempo, Schadensminderung, Lebensraub, Kritchance, Lauftempo, Nachteil damageTakenIncrease), taunt,
-- utility mit effect = hide, reveal, summon, debuff (Gegnerschaden, Gegnertempo, Gegnertreffer), trap,
-- cleanse, ward. Alles andere (Duell, Versetzen, Mana-Rückgewinn, Trugbild, verzögerte oder bedingte
-- Treffer, Zonen ohne Wirkung …) bekommt `shape = "unsupported"`: Der Skill lässt sich lernen, aber der
-- Server lehnt den Einsatz ohne Kosten ab.
-- Passive Skills haben `shape = "passive"` und keinen Slot. Felder, die der Server noch nicht auswertet
-- (Zusatzeffekte), stehen in `ignored`.

export type Config = {
	zoneRangeStuds: number, -- Bodenflächen ohne rangeStuds werden bis zu dieser Entfernung gesetzt
}

-- Zahlen für Diener, Fallen und Schwächungen (classSkills.json -> cast).
export type Effects = {
	summonSearchStuds: number, -- Diener sucht Gegner im Umkreis des Besitzers
	summonSideStuds: number, -- Platzhalter steht so weit neben dem Besitzer
	trapPollSeconds: number, -- Takt der Fallenprüfung
	mineSpreadStuds: number, -- Minen liegen im Kreis dieses Radius um den Zielpunkt
	bossDebuffFactor: number, -- Schwächung wirkt gegen Bosse nur zu diesem Anteil
}

export type Derived = {
	targeting: string, -- target | self | direction | ground
	shape: string, -- Ausführungsart (SkillRules.SHAPES) oder "unsupported" / "passive"
	rangeStuds: number?,
	supported: boolean, -- Server kann den Einsatz ausführen
	reason: string?, -- warum nicht (Schlüsselwort)
	ignored: { string }, -- Datenfelder ohne Wirkung im Server (Zusatzeffekte)
}

local ClassSkillCast = {}

local function set(list: { string }): { [string]: boolean }
	local result: { [string]: boolean } = {}
	for _, key in list do
		result[key] = true
	end
	return result
end

local COMMON = set({ "branch", "kind", "cost", "cooldownSeconds", "secondary" })

local IMPLEMENTED: { [string]: { [string]: boolean } } = {
	strike = set({
		"factor",
		"hits",
		"rangeStuds",
		"dashStuds",
		"knockbackStuds",
		"rootSeconds",
		"slow",
		"slowSeconds",
		"dotTicks",
		"dotFactor",
		"dotSeconds",
		"durationSeconds",
		"armorBreak",
		"requires",
	}),
	area = set({
		"factor",
		"hits",
		"radiusStuds",
		"rangeStuds",
		"durationSeconds",
		"shape",
		"lengthStuds",
		"coneDegrees",
		"knockbackStuds",
		"piercing",
	}),
	zone = set({
		"factor",
		"hits",
		"radiusStuds",
		"durationSeconds",
		"slow",
		"rootSeconds",
	}),
	heal = set({
		"factor",
		"ticks",
		"durationSeconds",
		"radiusStuds",
		"target",
		"rangeStuds",
		"castSeconds",
	}),
	shield = set({
		"absorbFractionOfCasterMaxHp",
		"absorbFractionOfTargetMaxHp",
		"durationSeconds",
		"target",
		"radiusStuds",
		"rangeStuds",
	}),
	buff = set({ "effect", "value", "durationSeconds", "target", "radiusStuds", "drawback" }),
	taunt = set({ "radiusStuds", "durationSeconds", "bossDurationFactor" }),
	utility = set({ "effect", "durationSeconds", "dropsAggro" }),
	reveal = set({ "radiusStuds", "durationSeconds" }),
	summon = set({
		"factor",
		"hits",
		"lifetimeSeconds",
		"attackIntervalSeconds",
		"maxActive",
	}),
	debuff = set({ "radiusStuds", "effect", "value", "durationSeconds" }),
	trap = set({ "factor", "radiusStuds", "rootSeconds", "lifetimeSeconds", "maxActive", "mines" }),
	cleanse = set({ "target", "factor", "rangeStuds" }),
	ward = set({ "target", "effect", "durationSeconds", "rangeStuds", "radiusStuds" }),
}

local SUPPORTED_BUFF_EFFECTS = {
	damageDealt = true,
	attackSpeed = true,
	damageTakenReduction = true,
	lifesteal = true,
	critChance = true,
	moveSpeed = true,
}
local SUPPORTED_DEBUFF_EFFECTS = {
	enemyDamageReduction = true,
	enemyAttackSpeedReduction = true,
	enemyHitChanceReduction = true,
}
local SUPPORTED_REQUIRES = { hidden = true }
local DRAWBACK_KEY = "damageTakenIncrease"
local HIDE_EFFECT = "hide"
local WARD_EFFECT = "surviveLethalOnce"

-- Prüft classSkills.json → cast. Fehler: (nil, Meldung).
function ClassSkillCast.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "classSkills.json: cast fehlt"
	end
	local range = raw.zoneRangeStuds
	if type(range) ~= "number" or range ~= range or range <= 0 or range == math.huge then
		return nil, "classSkills.json: cast.zoneRangeStuds muss > 0 sein"
	end
	return { zoneRangeStuds = range }, nil
end

-- Prüft classSkills.json -> cast auf die Zahlen für Diener, Fallen und Schwächungen. Fehler: (nil, Meldung).
function ClassSkillCast.loadEffects(raw: any): (Effects?, string?)
	if type(raw) ~= "table" then
		return nil, "classSkills.json: cast fehlt"
	end
	for _, key in { "summonSearchStuds", "summonSideStuds", "trapPollSeconds", "mineSpreadStuds" } do
		local value = raw[key]
		if type(value) ~= "number" or value ~= value or value <= 0 or value == math.huge then
			return nil, string.format("classSkills.json: cast.%s muss > 0 sein", key)
		end
	end
	local boss = raw.bossDebuffFactor
	if type(boss) ~= "number" or boss ~= boss or boss < 0 or boss > 1 then
		return nil, "classSkills.json: cast.bossDebuffFactor muss zwischen 0 und 1 liegen"
	end
	return {
		summonSearchStuds = raw.summonSearchStuds,
		summonSideStuds = raw.summonSideStuds,
		trapPollSeconds = raw.trapPollSeconds,
		mineSpreadStuds = raw.mineSpreadStuds,
		bossDebuffFactor = boss,
	},
		nil
end

local function unsupported(reason: string, ignored: { string }): Derived
	return {
		targeting = "self",
		shape = "unsupported",
		rangeStuds = nil,
		supported = false,
		reason = reason,
		ignored = ignored,
	}
end

local function ignoredKeys(kind: string, def: { [string]: any }): { string }
	local implemented = IMPLEMENTED[kind]
	local list: { string } = {}
	for key in def do
		if not COMMON[key] and not (implemented and implemented[key]) then
			table.insert(list, key)
		end
	end
	table.sort(list)
	return list
end

local function isPositive(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Nachteil eines Buffs, den der Server umsetzt: nur „erleidet mehr Schaden“ (Anteil > 0).
local function isSupportedDrawback(drawback: any): boolean
	if type(drawback) ~= "table" then
		return false
	end
	local value = drawback[DRAWBACK_KEY]
	if type(value) ~= "number" or value <= 0 then
		return false
	end
	for key in drawback do
		if key ~= DRAWBACK_KEY then
			return false
		end
	end
	return true
end

-- Skill ohne Ziel: wirkt von der Figur aus (Umkreis, Diener, Verbergen …).
local function selfCast(shape: string, ignored: { string }): Derived
	return {
		targeting = "self",
		shape = shape,
		rangeStuds = nil,
		supported = true,
		reason = nil,
		ignored = ignored,
	}
end

-- Leitet Zielart, Ausführungsart und Reichweite eines Klassen-Skills ab.
function ClassSkillCast.derive(def: { [string]: any }, config: Config): Derived
	local kind: string = def.kind
	if kind == "passive" then
		return {
			targeting = "self",
			shape = "passive",
			rangeStuds = nil,
			supported = false,
			reason = "passive",
			ignored = {},
		}
	end
	local ignored = ignoredKeys(kind, def)
	if
		def.requires ~= nil and not (kind == "strike" and SUPPORTED_REQUIRES[def.requires] == true)
	then
		return unsupported("requires", ignored) -- Voraussetzung „im Rücken“ gibt es noch nicht
	end
	if def.drawback ~= nil and not (kind == "buff" and isSupportedDrawback(def.drawback)) then
		return unsupported("drawback", ignored) -- Nachteil würde sonst stillschweigend entfallen
	end

	if kind == "strike" then
		if def.delaySeconds ~= nil then
			return unsupported("delay", ignored)
		end
		local dash = type(def.dashStuds) == "number"
		return {
			targeting = "target",
			shape = if dash then "dash" else "strike",
			rangeStuds = def.rangeStuds,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "area" then
		if def.shape == "cone" or def.shape == "line" then
			return {
				targeting = "direction",
				shape = if def.shape == "cone" then "sector" else "line",
				rangeStuds = def.lengthStuds,
				supported = true,
				reason = nil,
				ignored = ignored,
			}
		end
		local ranged = type(def.rangeStuds) == "number"
		local waves = type(def.hits) == "number" and def.hits > 1
		return {
			targeting = if ranged then "ground" else "self",
			-- Aus eigener Position: ein Schlag als Kreis, mehrere Wellen als Bodenfläche an der Figur.
			shape = if ranged or waves then "ground" else "circle",
			rangeStuds = def.rangeStuds,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "zone" then
		if def.factor == nil and def.slow == nil and def.rootSeconds == nil then
			return unsupported("noEffect", ignored)
		end
		return {
			targeting = "ground",
			shape = "ground",
			rangeStuds = config.zoneRangeStuds,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "heal" then
		if type(def.factor) ~= "number" then
			return unsupported("noFactor", ignored)
		end
		local overTime = type(def.durationSeconds) == "number" or type(def.ticks) == "number"
		local group = def.target == "group"
		return {
			targeting = "self",
			shape = if overTime or group then "healZone" else "heal",
			rangeStuds = nil,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "shield" then
		if
			type(def.absorbFractionOfCasterMaxHp) ~= "number"
			and type(def.absorbFractionOfTargetMaxHp) ~= "number"
		then
			return unsupported("noFraction", ignored)
		end
		return {
			targeting = "self",
			shape = "shield",
			rangeStuds = nil,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "buff" then
		if SUPPORTED_BUFF_EFFECTS[def.effect] ~= true then
			return unsupported("effect", ignored)
		end
		return {
			targeting = "self",
			shape = "buff",
			rangeStuds = nil,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "taunt" then
		if not isPositive(def.radiusStuds) or not isPositive(def.durationSeconds) then
			return unsupported("noRadius", ignored)
		end
		return selfCast("taunt", ignored)
	elseif kind == "utility" then
		if def.effect ~= HIDE_EFFECT or not isPositive(def.durationSeconds) then
			return unsupported("kind", ignored)
		end
		return selfCast("hide", ignored)
	elseif kind == "reveal" then
		if not isPositive(def.radiusStuds) or not isPositive(def.durationSeconds) then
			return unsupported("noRadius", ignored)
		end
		return selfCast("reveal", ignored)
	elseif kind == "summon" then
		if
			not isPositive(def.factor)
			or not isPositive(def.hits)
			or not isPositive(def.lifetimeSeconds)
			or not isPositive(def.attackIntervalSeconds)
		then
			return unsupported("noFactor", ignored)
		end
		return selfCast("summon", ignored)
	elseif kind == "debuff" then
		if
			SUPPORTED_DEBUFF_EFFECTS[def.effect] ~= true
			or not isPositive(def.radiusStuds)
			or not isPositive(def.value)
			or not isPositive(def.durationSeconds)
		then
			return unsupported("effect", ignored)
		end
		return selfCast("debuff", ignored)
	elseif kind == "trap" then
		if
			not isPositive(def.factor)
			or not isPositive(def.radiusStuds)
			or not isPositive(def.lifetimeSeconds)
		then
			return unsupported("noFactor", ignored)
		end
		return {
			targeting = "ground",
			shape = "trap",
			rangeStuds = config.zoneRangeStuds,
			supported = true,
			reason = nil,
			ignored = ignored,
		}
	elseif kind == "cleanse" then
		if type(def.factor) ~= "number" then
			return unsupported("noFactor", ignored)
		end
		return selfCast("cleanse", ignored)
	elseif kind == "ward" then
		if def.effect ~= WARD_EFFECT or not isPositive(def.durationSeconds) then
			return unsupported("effect", ignored)
		end
		return selfCast("ward", ignored)
	end
	return unsupported("kind", ignored)
end

return ClassSkillCast

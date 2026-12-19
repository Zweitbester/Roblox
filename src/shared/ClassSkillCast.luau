--!strict
-- ClassSkillCast: leitet aus einem Klassen-Skill (data/balance/classSkills.json) die Einsatzdaten ab,
-- die bei den Zweig-Skills in skillCast.json stehen: Zielart (`targeting`), Ausführungsart (`shape`) und
-- Reichweite. So laufen Klassen-Skills durch dieselbe Prüfung und Ausführung wie Zweig-Skills (SkillRules,
-- SkillCast, SkillService; T-0028). Rein; Tests: tests/ClassSkills.spec.luau.
--
-- Nur ein Teil der 17 Wirkungsarten ist ausführbar (strike, area, zone, heal, shield, buff mit
-- Schadensbonus, Angriffstempo oder Schadensminderung). Alles andere (Beschwörung, Falle, Spott, Duell, Schutzzauber,
-- Verbergen, Sichtweite, Schwächung, Versetzen, Reinigung, bedingte Treffer) bekommt `shape =
-- "unsupported"`: Der Skill lässt sich lernen, aber der Server lehnt den Einsatz ohne Kosten ab.
-- Passive Skills haben `shape = "passive"` und keinen Slot. Felder, die der Server noch nicht auswertet
-- (Zusatzeffekte), stehen in `ignored`.

export type Config = {
	zoneRangeStuds: number, -- Bodenflächen ohne rangeStuds werden bis zu dieser Entfernung gesetzt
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
	buff = set({ "effect", "value", "durationSeconds", "target", "radiusStuds" }),
}

local SUPPORTED_BUFF_EFFECTS =
	{ damageDealt = true, attackSpeed = true, damageTakenReduction = true }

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
	if def.requires ~= nil then
		return unsupported("requires", ignored) -- Voraussetzung (verborgen, im Rücken) gibt es noch nicht
	end
	if def.drawback ~= nil then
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
	end
	return unsupported("kind", ignored)
end

return ClassSkillCast

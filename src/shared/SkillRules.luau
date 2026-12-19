--!strict
-- SkillRules: Skillpunkte, Ränge, Freischaltung (Tiers), Zweige und Slots (T-0019, design/systems/skills.md).
-- Rein: keine Roblox-Dienste, keine Zeit, keine Zufallszahlen. Alle Zahlen aus data/balance/skills.json
-- und skillCast.json; die Funktionen ändern ihre Eingaben nie und liefern neue Tabellen.
-- Einsatz, Abklingzeit, Kosten und Wirkung: SkillCast. Server: ServerScriptService.Server.SkillService.
-- Klassen-Skills (T-0028, data/balance/classSkills.json) laufen als zweite Quelle von Skills durch dieselben
-- Regeln: sie haben keine Ränge und keine Tiers, werden über den Klassenrang freigeschaltet (Context.classSkills)
-- und belegen Slots wie Zweig-Skills. Passive Skills brauchen keinen Slot.
-- Tests: tests/SkillRules.spec.luau. Der Client darf dieselben Funktionen für Anzeigen nutzen (nur Vorschau).

local ClassSkillCast = require(script.Parent.ClassSkillCast)

-- Gespeichert im Profil unter ProfileData.skills (Migration v2 -> v3, ProfileMigrations).
export type State = {
	ranks: { [string]: number }, -- [skillId] = gekaufter Rang (1..5); fehlt = nicht gelernt
	slots: { [string]: string }, -- ["1".."6"] = skillId; fehlt = Slot leer (Text-Schlüssel wegen DataStore)
	questPoints: number, -- Skillpunkte aus besonderen Aufgaben (0 bis fromSpecialQuests)
	resetUsed: boolean, -- das kostenlose Zurücksetzen ist verbraucht
}

-- Zusatzpunkte einer Rasse (Merkmal „vielseitig“: je everyLevels Stufen ein Punkt, höchstens max).
export type ExtraPoints = { everyLevels: number, max: number }

export type Context = {
	level: number,
	affinities: { string }, -- Zweige mit Affinität der Klasse(n) (melee, ranged, magic)
	extraPoints: ExtraPoints?,
	-- Klassen-Skills, die der Klassenrang freischaltet: [skillId] = "main" (Hauptklasse) oder "sub" (nur
	-- Nebenklasse, höchstens Config.maxSubSkills davon in Slots). nil = keine Klassen-Skills.
	classSkills: { [string]: string }?,
}

export type TierRule = { tier: number, pointsInBranch: number, minLevel: number }

export type BranchInfo = {
	id: string,
	resource: string, -- "stamina" oder "mana"
	attribute: string,
	attributeHealing: string?,
	attributeException: { [string]: string },
	skillIds: { string },
}

export type SkillInfo = {
	id: string,
	branch: string,
	tier: number, -- Klassen-Skills: 0 (keine Tiers)
	def: { [string]: any }, -- Rohwerte aus skills.json bzw. classSkills.json
	isClass: boolean, -- Klassen-Skill (classSkills.json)
	cast: CastSkill?, -- nur Klassen-Skills: aus den Daten abgeleitete Einsatzdaten (ClassSkillCast)
	supported: boolean, -- Server kann den Einsatz ausführen (Zweig-Skills immer, Klassen-Skills teilweise)
	passive: boolean, -- passiver Klassen-Skill: kein Slot, kein Einsatz
	ignored: { string }, -- Datenfelder eines Klassen-Skills ohne Wirkung im Server
}

export type CastSkill = {
	targeting: string, -- target | self | direction | ground
	shape: string, -- Ausführungsart, siehe SkillCast.plan
	rangeStuds: number?,
}

export type CastConfig = {
	cooldownToleranceSeconds: number,
	combatSeconds: number,
	resourceTickSeconds: number,
	lineWidthStuds: number,
	chainJumpRangeStuds: number,
	healTickSeconds: number,
	dashStopGapStuds: number,
	wallClearanceStuds: number,
	input: {
		keyboard: { string },
		gamepad: { base: { string }, modifier: string },
	},
	skills: { [string]: CastSkill },
}

export type ControlConfig = {
	eliteDurationFactor: number,
	bossImmuneTo: { string },
	bossSlowFactor: number,
	repeatWindowSeconds: number,
	repeatDurationFactor: number,
}

export type Config = {
	points: {
		perLevel: number,
		bonusEveryLevels: number,
		bonusAmount: number,
		fromSpecialQuests: number,
	},
	costPerRank: { number },
	maxRank: number,
	maxRankWithoutAffinity: number,
	tiers: { TierRule },
	maxSlots: number,
	globalCooldownSeconds: number,
	manaCostLevelDivisor: number,
	reset: { firstFree: boolean, goldPerLevel: number },
	control: ControlConfig,
	validation: { maxRequestsPerSecond: number, rangeToleranceStuds: number },
	branchIds: { string }, -- feste Reihenfolge: melee, ranged, magic
	branches: { [string]: BranchInfo },
	skills: { [string]: SkillInfo },
	classSkills: { [string]: SkillInfo }, -- Klassen-Skills (leer ohne classSkills.json)
	maxSubSkills: number, -- höchstens so viele Skills nur der Nebenklasse in Slots
	classEffects: ClassSkillCast.Effects?, -- Zahlen für Diener, Fallen, Schwächungen (nil ohne classSkills.json)
	affinity: { [string]: { string } }, -- [klassenId] = Zweige mit Affinität
	cast: CastConfig,
}

export type ResetResult = { state: State, cost: number }

-- Was der Server dem Client schickt (GetSkills, SkillsChanged). Nur Zahlen, Texte, Tabellen.
export type View = {
	level: number,
	totalPoints: number,
	freePoints: number,
	ranks: { [string]: number }, -- gekaufte Ränge
	effectiveRanks: { [string]: number }, -- wirksame Ränge (durch Affinität gedeckelt)
	slots: { [string]: string }, -- ["1".."6"] = skillId
	affinities: { string },
	resetCost: number, -- Gold für das nächste Zurücksetzen (0 = kostenlos)
	classSkills: { [string]: string }, -- freigeschaltete Klassen-Skills: [skillId] = "main" | "sub"
}

local SkillRules = {}

local BRANCH_IDS = { "melee", "ranged", "magic" }
local TARGETING = { target = true, self = true, direction = true, ground = true }
local SHAPES = {
	strike = true,
	circle = true,
	line = true,
	cone = true,
	sector = true,
	chain = true,
	ground = true,
	dash = true,
	hopShot = true,
	teleport = true,
	buff = true,
	stance = true,
	shield = true,
	heal = true,
	healZone = true,
}
local CAST_POSITIVE = {
	"cooldownToleranceSeconds",
	"combatSeconds",
	"resourceTickSeconds",
	"lineWidthStuds",
	"chainJumpRangeStuds",
	"healTickSeconds",
	"dashStopGapStuds",
	"wallClearanceStuds",
}
local COST_EPSILON = 1e-9

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function isWhole(value: any): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

local function isNonEmptyString(value: any): boolean
	return type(value) == "string" and value ~= ""
end

-- Zweig-Ids in fester Reihenfolge (Kopie).
function SkillRules.branchIds(): { string }
	return table.clone(BRANCH_IDS)
end

local function loadAffinity(classesRaw: any): ({ [string]: { string } }, string?)
	local result: { [string]: { string } } = {}
	if type(classesRaw) ~= "table" or type(classesRaw.classes) ~= "table" then
		return result, "classes.json: Feld classes fehlt"
	end
	local function listOf(value: any): { string }?
		if type(value) == "string" then
			return { value }
		elseif type(value) == "table" then
			local list: { string } = {}
			for _, item in value do
				if type(item) ~= "string" then
					return nil
				end
				table.insert(list, item)
			end
			return list
		end
		return nil
	end
	for id, entry in classesRaw.classes do
		if type(id) == "string" and type(entry) == "table" then
			local list = listOf(entry.affinity)
			if list == nil then
				-- Pfadklassen erben die Affinität ihrer Grundklasse.
				local baseId = entry.pathBase or entry.statsFrom
				local base = if type(baseId) == "string" then classesRaw.classes[baseId] else nil
				list = if type(base) == "table" then listOf(base.affinity) else nil
			end
			if list ~= nil then
				result[id] = list
			end
		end
	end
	return result, nil
end

-- Klassen-Skills aus classSkills.json: Zweig, Kosten, Abklingzeit prüfen, Einsatzdaten ableiten.
local function loadClassSkills(
	raw: any,
	branchSkills: { [string]: SkillInfo },
	branches: { [string]: BranchInfo }
): ({ [string]: SkillInfo }?, string?)
	if type(raw) ~= "table" or type(raw.skills) ~= "table" then
		return nil, "classSkills.json: skills fehlt"
	end
	local castConfig, castError = ClassSkillCast.load(raw.cast)
	if castConfig == nil then
		return nil, castError
	end
	local result: { [string]: SkillInfo } = {}
	for skillId, def in raw.skills do
		if type(skillId) ~= "string" or type(def) ~= "table" then
			return nil, "classSkills.json: skills enthält einen ungültigen Eintrag"
		end
		if branchSkills[skillId] ~= nil then
			return nil, string.format("classSkills.json: %s kommt auch in skills.json vor", skillId)
		end
		if type(def.branch) ~= "string" or branches[def.branch] == nil then
			return nil, string.format("classSkills.json: %s: branch ungültig", skillId)
		end
		if not isFiniteNumber(def.cost) or def.cost < 0 then
			return nil, string.format("classSkills.json: %s: cost fehlt", skillId)
		end
		if not isFiniteNumber(def.cooldownSeconds) or def.cooldownSeconds < 0 then
			return nil, string.format("classSkills.json: %s: cooldownSeconds fehlt", skillId)
		end
		local derived = ClassSkillCast.derive(def, castConfig)
		if derived.supported then
			if def.cooldownSeconds <= 0 then
				return nil,
					string.format("classSkills.json: %s: cooldownSeconds muss > 0 sein", skillId)
			end
			if
				(derived.targeting == "target" or derived.targeting == "ground")
				and not isPositive(derived.rangeStuds)
			then
				return nil, string.format("classSkills.json: %s: keine Reichweite", skillId)
			end
		end
		local passive = derived.shape == "passive"
		result[skillId] = {
			id = skillId,
			branch = def.branch,
			tier = 0,
			def = def,
			isClass = true,
			cast = {
				targeting = derived.targeting,
				shape = derived.shape,
				rangeStuds = derived.rangeStuds,
			},
			supported = derived.supported,
			passive = passive,
			ignored = derived.ignored,
		}
	end
	return result, nil
end

-- Lädt und prüft skills.json und skillCast.json (Zweige, Skills, Tiers, Einsatzdaten) und entnimmt die
-- Affinitäten aus classes.json. Mit classSkillsRaw (classSkills.json) kommen die Klassen-Skills dazu.
-- Fehler: (nil, Meldung); der Server bricht dann den Start ab.
function SkillRules.load(
	skillsRaw: any,
	castRaw: any,
	classesRaw: any,
	classSkillsRaw: any?
): (Config?, string?)
	if type(skillsRaw) ~= "table" then
		return nil, "skills.json: keine Tabelle"
	end
	local points = skillsRaw.points
	if type(points) ~= "table" then
		return nil, "skills.json: points fehlt"
	end
	for _, key in { "perLevel", "bonusEveryLevels", "bonusAmount", "fromSpecialQuests" } do
		if not isFiniteNumber(points[key]) or points[key] < 0 then
			return nil, string.format("skills.json: points.%s fehlt oder ist negativ", key)
		end
	end
	if points.bonusEveryLevels <= 0 then
		return nil, "skills.json: points.bonusEveryLevels muss > 0 sein"
	end

	local ranks = skillsRaw.ranks
	if type(ranks) ~= "table" or not isWhole(ranks.max) or ranks.max < 1 then
		return nil, "skills.json: ranks.max fehlt"
	end
	if not isWhole(ranks.maxWithoutAffinity) or ranks.maxWithoutAffinity < 1 then
		return nil, "skills.json: ranks.maxWithoutAffinity fehlt"
	end
	if ranks.maxWithoutAffinity > ranks.max then
		return nil, "skills.json: maxWithoutAffinity darf nicht größer als max sein"
	end
	if type(ranks.costPerRank) ~= "table" or #ranks.costPerRank ~= ranks.max then
		return nil, "skills.json: ranks.costPerRank braucht einen Eintrag je Rang"
	end
	for index, cost in ranks.costPerRank do
		if not isWhole(cost) or cost < 1 then
			return nil, string.format("skills.json: costPerRank[%d] ist keine Zahl >= 1", index)
		end
	end

	local tiers: { TierRule } = {}
	if type(skillsRaw.tiers) ~= "table" or #skillsRaw.tiers == 0 then
		return nil, "skills.json: tiers fehlt"
	end
	local lastPoints = -1
	local lastLevel = 0
	for index, tier in skillsRaw.tiers do
		if
			type(tier) ~= "table"
			or tier.tier ~= index
			or not isWhole(tier.pointsInBranch)
			or tier.pointsInBranch < 0
			or not isWhole(tier.minLevel)
			or tier.minLevel < 1
		then
			return nil, string.format("skills.json: tiers[%d] ist ungültig", index)
		end
		if tier.pointsInBranch < lastPoints or tier.minLevel < lastLevel then
			return nil, string.format("skills.json: tiers[%d] muss aufsteigend sein", index)
		end
		lastPoints = tier.pointsInBranch
		lastLevel = tier.minLevel
		table.insert(
			tiers,
			{ tier = index, pointsInBranch = tier.pointsInBranch, minLevel = tier.minLevel }
		)
	end

	if not isWhole(skillsRaw.maxActiveSlots) or skillsRaw.maxActiveSlots < 1 then
		return nil, "skills.json: maxActiveSlots fehlt"
	end
	if
		not isFiniteNumber(skillsRaw.globalCooldownSeconds)
		or skillsRaw.globalCooldownSeconds < 0
	then
		return nil, "skills.json: globalCooldownSeconds fehlt"
	end
	if not isPositive(skillsRaw.manaCostLevelDivisor) then
		return nil, "skills.json: manaCostLevelDivisor fehlt"
	end
	local reset = skillsRaw.reset
	if
		type(reset) ~= "table"
		or type(reset.firstFree) ~= "boolean"
		or not isFiniteNumber(reset.goldPerLevel)
		or reset.goldPerLevel < 0
	then
		return nil, "skills.json: reset ist ungültig"
	end
	local control = skillsRaw.control
	if
		type(control) ~= "table"
		or not isPositive(control.eliteDurationFactor)
		or not isPositive(control.bossSlowFactor)
		or not isPositive(control.repeatWindowSeconds)
		or not isPositive(control.repeatDurationFactor)
		or type(control.bossImmuneTo) ~= "table"
	then
		return nil, "skills.json: control ist ungültig"
	end
	local validation = skillsRaw.validation
	if
		type(validation) ~= "table"
		or not isPositive(validation.maxRequestsPerSecond)
		or not isFiniteNumber(validation.rangeToleranceStuds)
		or validation.rangeToleranceStuds < 0
	then
		return nil, "skills.json: validation ist ungültig"
	end

	-- Einsatzdaten (skillCast.json)
	if type(castRaw) ~= "table" then
		return nil, "skillCast.json: keine Tabelle"
	end
	for _, key in CAST_POSITIVE do
		if not isPositive(castRaw[key]) then
			return nil, string.format("skillCast.json: %s fehlt oder ist nicht > 0", key)
		end
	end
	local input = castRaw.input
	if
		type(input) ~= "table"
		or type(input.keyboard) ~= "table"
		or #input.keyboard ~= skillsRaw.maxActiveSlots
		or type(input.gamepad) ~= "table"
		or type(input.gamepad.base) ~= "table"
		or #input.gamepad.base == 0
		or not isNonEmptyString(input.gamepad.modifier)
	then
		return nil, "skillCast.json: input braucht eine Taste je Slot und Gamepad-Belegung"
	end
	for _, name in input.keyboard do
		if not isNonEmptyString(name) then
			return nil, "skillCast.json: input.keyboard enthält einen ungültigen Namen"
		end
	end
	for _, name in input.gamepad.base do
		if not isNonEmptyString(name) then
			return nil, "skillCast.json: input.gamepad.base enthält einen ungültigen Namen"
		end
	end
	if type(castRaw.skills) ~= "table" then
		return nil, "skillCast.json: skills fehlt"
	end

	-- Zweige und Skills
	if type(skillsRaw.branches) ~= "table" then
		return nil, "skills.json: branches fehlt"
	end
	local branches: { [string]: BranchInfo } = {}
	local skills: { [string]: SkillInfo } = {}
	for _, branchId in BRANCH_IDS do
		local rawBranch = skillsRaw.branches[branchId]
		if
			type(rawBranch) ~= "table"
			or (rawBranch.resource ~= "stamina" and rawBranch.resource ~= "mana")
			or not isNonEmptyString(rawBranch.attribute)
			or type(rawBranch.skills) ~= "table"
		then
			return nil, string.format("skills.json: Zweig %s ist ungültig", branchId)
		end
		local skillIds: { string } = {}
		local perTier: { [number]: number } = {}
		for skillId, def in rawBranch.skills do
			if type(skillId) ~= "string" or type(def) ~= "table" then
				return nil,
					string.format("skills.json: %s enthält einen ungültigen Eintrag", branchId)
			end
			if skills[skillId] ~= nil then
				return nil, string.format("skills.json: Skill %s kommt doppelt vor", skillId)
			end
			if not isWhole(def.tier) or def.tier < 1 or def.tier > #tiers then
				return nil, string.format("skills.json: %s: tier ungültig", skillId)
			end
			if not isFiniteNumber(def.cost) or def.cost < 0 then
				return nil, string.format("skills.json: %s: cost fehlt", skillId)
			end
			if not isPositive(def.cooldownSeconds) then
				return nil, string.format("skills.json: %s: cooldownSeconds fehlt", skillId)
			end
			local cast = castRaw.skills[skillId]
			if
				type(cast) ~= "table"
				or not TARGETING[cast.targeting]
				or not SHAPES[cast.shape]
				or (cast.rangeStuds ~= nil and not isPositive(cast.rangeStuds))
			then
				return nil, string.format("skillCast.json: %s: targeting oder shape fehlt", skillId)
			end
			if
				(cast.targeting == "target" or cast.targeting == "ground")
				and not isPositive(
					cast.rangeStuds or def.rangeStuds or def.maxRangeStuds or def.dashRangeStuds
				)
			then
				return nil, string.format("skillCast.json: %s: keine Reichweite", skillId)
			end
			perTier[def.tier] = (perTier[def.tier] or 0) + 1
			table.insert(skillIds, skillId)
			skills[skillId] = {
				id = skillId,
				branch = branchId,
				tier = def.tier,
				def = def,
				isClass = false,
				cast = nil,
				supported = true,
				passive = false,
				ignored = {},
			}
		end
		for tier = 1, #tiers do
			if perTier[tier] ~= 2 then
				return nil,
					string.format(
						"skills.json: Zweig %s braucht genau 2 Skills in Tier %d",
						branchId,
						tier
					)
			end
		end
		table.sort(skillIds)
		local exceptions: { [string]: string } = {}
		if type(rawBranch.attributeException) == "table" then
			for classId, attribute in rawBranch.attributeException do
				if type(classId) == "string" and isNonEmptyString(attribute) then
					exceptions[classId] = attribute
				end
			end
		end
		branches[branchId] = {
			id = branchId,
			resource = rawBranch.resource,
			attribute = rawBranch.attribute,
			attributeHealing = if isNonEmptyString(rawBranch.attributeHealing)
				then rawBranch.attributeHealing
				else nil,
			attributeException = exceptions,
			skillIds = skillIds,
		}
	end
	for skillId in castRaw.skills do
		if skills[skillId] == nil then
			return nil,
				string.format(
					"skillCast.json: %s ist kein Skill aus skills.json",
					tostring(skillId)
				)
		end
	end

	local affinity, affinityError = loadAffinity(classesRaw)
	if affinityError then
		return nil, affinityError
	end

	local classSkills: { [string]: SkillInfo } = {}
	local maxSubSkills = 0
	local classEffects: ClassSkillCast.Effects? = nil
	if classSkillsRaw ~= nil then
		local loaded, loadError = loadClassSkills(classSkillsRaw, skills, branches)
		if loaded == nil then
			return nil, loadError
		end
		classSkills = loaded
		local effects, effectsError = ClassSkillCast.loadEffects(classSkillsRaw.cast)
		if effects == nil then
			return nil, effectsError
		end
		classEffects = effects
		local sub = if type(classesRaw) == "table" then classesRaw.subClass else nil
		if
			type(sub) ~= "table"
			or not isWhole(sub.maxSkillsInSlots)
			or sub.maxSkillsInSlots < 0
		then
			return nil, "classes.json: subClass.maxSkillsInSlots fehlt"
		end
		maxSubSkills = sub.maxSkillsInSlots
	end

	local costPerRank: { number } = table.clone(ranks.costPerRank)
	return {
		points = {
			perLevel = points.perLevel,
			bonusEveryLevels = points.bonusEveryLevels,
			bonusAmount = points.bonusAmount,
			fromSpecialQuests = points.fromSpecialQuests,
		},
		costPerRank = costPerRank,
		maxRank = ranks.max,
		maxRankWithoutAffinity = ranks.maxWithoutAffinity,
		tiers = tiers,
		maxSlots = skillsRaw.maxActiveSlots,
		globalCooldownSeconds = skillsRaw.globalCooldownSeconds,
		manaCostLevelDivisor = skillsRaw.manaCostLevelDivisor,
		reset = { firstFree = reset.firstFree, goldPerLevel = reset.goldPerLevel },
		control = {
			eliteDurationFactor = control.eliteDurationFactor,
			bossImmuneTo = table.clone(control.bossImmuneTo),
			bossSlowFactor = control.bossSlowFactor,
			repeatWindowSeconds = control.repeatWindowSeconds,
			repeatDurationFactor = control.repeatDurationFactor,
		},
		validation = {
			maxRequestsPerSecond = validation.maxRequestsPerSecond,
			rangeToleranceStuds = validation.rangeToleranceStuds,
		},
		branchIds = table.clone(BRANCH_IDS),
		branches = branches,
		skills = skills,
		classSkills = classSkills,
		maxSubSkills = maxSubSkills,
		classEffects = classEffects,
		affinity = affinity,
		cast = castRaw :: any,
	},
		nil
end

-- Leerer Skill-Stand eines neuen Charakters.
function SkillRules.newState(): State
	return { ranks = {}, slots = {}, questPoints = 0, resetUsed = false }
end

local function copyState(state: State): State
	return {
		ranks = table.clone(state.ranks),
		slots = table.clone(state.slots),
		questPoints = state.questPoints,
		resetUsed = state.resetUsed,
	}
end

-- Zweige mit Affinität einer Klasse (leer, wenn unbekannt: dann gilt überall die niedrigere Obergrenze).
function SkillRules.affinities(config: Config, classId: any): { string }
	if type(classId) ~= "string" then
		return {}
	end
	local list = config.affinity[classId]
	return if list then table.clone(list) else {}
end

-- Info zu einem Zweig- oder Klassen-Skill; nil, wenn unbekannt.
function SkillRules.skillInfo(config: Config, skillId: any): SkillInfo?
	if type(skillId) ~= "string" then
		return nil
	end
	return config.skills[skillId] or config.classSkills[skillId]
end

function SkillRules.isClassSkill(config: Config, skillId: any): boolean
	return type(skillId) == "string" and config.classSkills[skillId] ~= nil
end

-- Einsatzdaten eines Skills (Zweig-Skills aus skillCast.json, Klassen-Skills abgeleitet); nil, wenn unbekannt.
function SkillRules.castOf(config: Config, skillId: string): CastSkill?
	local info = config.classSkills[skillId]
	if info then
		return info.cast
	end
	return config.cast.skills[skillId]
end

-- Skillpunkte insgesamt: je Stufenaufstieg 1, je 10. Stufe 1 extra, dazu Aufgabenpunkte und Rassenbonus.
-- Stufe 100: 99 + 10 + 10 = 119 (Mensch +5).
function SkillRules.totalPoints(config: Config, ctx: Context, questPoints: number): number
	local p = config.points
	local total = p.perLevel * (ctx.level - 1)
		+ p.bonusAmount * math.floor(ctx.level / p.bonusEveryLevels)
		+ math.min(questPoints, p.fromSpecialQuests)
	local extra = ctx.extraPoints
	if extra and extra.everyLevels > 0 then
		total += math.min(extra.max, math.floor(ctx.level / extra.everyLevels))
	end
	return total
end

-- Punkte, die der Kauf von Rang `rank` kostet (1-basiert). nil bei ungültigem Rang.
function SkillRules.rankCost(config: Config, rank: number): number?
	return config.costPerRank[rank]
end

-- Gesamtpunkte, um einen Skill auf Rang `rank` zu bringen (Rang 0 = 0).
function SkillRules.pointsForRanks(config: Config, rank: number): number
	local sum = 0
	for index = 1, math.min(rank, #config.costPerRank) do
		sum += config.costPerRank[index]
	end
	return sum
end

-- Ausgegebene Punkte insgesamt.
function SkillRules.spentPoints(config: Config, state: State): number
	local sum = 0
	for skillId, rank in state.ranks do
		if config.skills[skillId] then
			sum += SkillRules.pointsForRanks(config, rank)
		end
	end
	return sum
end

-- Ausgegebene Punkte in einem Zweig.
function SkillRules.branchPoints(config: Config, state: State, branchId: string): number
	local branch = config.branches[branchId]
	if branch == nil then
		return 0
	end
	local sum = 0
	for _, skillId in branch.skillIds do
		sum += SkillRules.pointsForRanks(config, state.ranks[skillId] or 0)
	end
	return sum
end

-- Noch freie Punkte (nie negativ).
function SkillRules.freePoints(config: Config, state: State, ctx: Context): number
	local free = SkillRules.totalPoints(config, ctx, state.questPoints)
		- SkillRules.spentPoints(config, state)
	return math.max(0, free)
end

-- Kosten, um einen Zweig voll auszubauen (alle Skills auf Rang max): 8 × 7 = 56.
function SkillRules.fullBranchCost(config: Config, branchId: string): number
	local branch = config.branches[branchId]
	if branch == nil then
		return 0
	end
	return #branch.skillIds * SkillRules.pointsForRanks(config, config.maxRank)
end

-- Rang-Obergrenze in einem Zweig: voll mit Affinität, sonst die niedrigere Grenze.
function SkillRules.rankCap(config: Config, branchId: string, affinities: { string }): number
	if table.find(affinities, branchId) then
		return config.maxRank
	end
	return config.maxRankWithoutAffinity
end

-- Wirksamer Rang: gekaufter Rang, gedeckelt durch die Affinität (Klassenwechsel senkt die Grenze, die
-- Punkte bleiben erhalten). 0 = nicht gelernt oder unbekannt.
function SkillRules.effectiveRank(
	config: Config,
	state: State,
	skillId: string,
	affinities: { string }
): number
	local info = config.skills[skillId]
	local rank = state.ranks[skillId]
	if info == nil or rank == nil then
		return 0
	end
	return math.min(rank, SkillRules.rankCap(config, info.branch, affinities))
end

-- Wirksamer Rang beim Einsatz: Zweig-Skills wie effectiveRank, Klassen-Skills 1, wenn der Klassenrang sie
-- freischaltet (ctx.classSkills), sonst 0. Passive Klassen-Skills sind nie einsetzbar (0).
function SkillRules.usableRank(config: Config, state: State, ctx: Context, skillId: string): number
	local classSkill = config.classSkills[skillId]
	if classSkill then
		local unlocked = ctx.classSkills
		if classSkill.passive or unlocked == nil or unlocked[skillId] == nil then
			return 0
		end
		return 1
	end
	return SkillRules.effectiveRank(config, state, skillId, ctx.affinities)
end

-- Ist Tier `tier` im Zweig frei? Rückgabe (ok, Code); Codes "tierLevel", "tierPoints", "unknownTier".
function SkillRules.tierStatus(
	config: Config,
	state: State,
	ctx: Context,
	branchId: string,
	tier: number
): (boolean, string)
	local rule = config.tiers[tier]
	if rule == nil or config.branches[branchId] == nil then
		return false, "unknownTier"
	end
	if ctx.level < rule.minLevel then
		return false, "tierLevel"
	end
	if SkillRules.branchPoints(config, state, branchId) < rule.pointsInBranch then
		return false, "tierPoints"
	end
	return true, "ok"
end

-- Wie canLearn, aber mit vorgegebener Zahl freier Punkte (der Client kennt sie vom Server und rechnet
-- die Vorschau damit). Codes: "ok", "unknownSkill", "maxRank" (Rang 5 erreicht), "affinityCap"
-- (Obergrenze ohne Affinität erreicht), "tierLevel", "tierPoints", "noPoints".
function SkillRules.canLearnWithPoints(
	config: Config,
	state: State,
	ctx: Context,
	freePoints: number,
	skillId: any
): (boolean, string)
	local info = if type(skillId) == "string" then config.skills[skillId] else nil
	if info == nil then
		return false, "unknownSkill"
	end
	local current = state.ranks[info.id] or 0
	if current >= config.maxRank then
		return false, "maxRank"
	end
	if current >= SkillRules.rankCap(config, info.branch, ctx.affinities) then
		return false, "affinityCap"
	end
	local tierOk, tierCode = SkillRules.tierStatus(config, state, ctx, info.branch, info.tier)
	if not tierOk then
		return false, tierCode
	end
	if freePoints < config.costPerRank[current + 1] then
		return false, "noPoints"
	end
	return true, "ok"
end

-- Darf der nächste Rang gekauft werden? Codes: siehe canLearnWithPoints.
function SkillRules.canLearn(
	config: Config,
	state: State,
	ctx: Context,
	skillId: any
): (boolean, string)
	return SkillRules.canLearnWithPoints(
		config,
		state,
		ctx,
		SkillRules.freePoints(config, state, ctx),
		skillId
	)
end

-- Kauft den nächsten Rang (Lernen = Rang 1, Aufwerten = Rang + 1). Fehler: (nil, Code von canLearn).
function SkillRules.learn(
	config: Config,
	state: State,
	ctx: Context,
	skillId: any
): (State?, string?)
	local ok, code = SkillRules.canLearn(config, state, ctx, skillId)
	if not ok then
		return nil, code
	end
	local updated = copyState(state)
	local id = skillId :: string
	updated.ranks[id] = (state.ranks[id] or 0) + 1
	return updated, nil
end

-- Skill im Slot (1..maxSlots) oder nil.
function SkillRules.slotSkill(state: State, slot: number): string?
	return state.slots[tostring(slot)]
end

-- Slot, in dem ein Skill liegt, oder nil.
function SkillRules.slotOf(state: State, skillId: string): number?
	for key, id in state.slots do
		if id == skillId then
			return tonumber(key)
		end
	end
	return nil
end

-- Belegt einen Slot (skillId nil oder "" leert ihn). Ein Skill liegt höchstens in einem Slot: wird er in
-- einen anderen gelegt, verlässt er den alten. Codes: "invalidSlot", "unknownSkill", "notLearned".
function SkillRules.assign(
	config: Config,
	state: State,
	ctx: Context,
	slot: any,
	skillId: any
): (State?, string?)
	if not isWhole(slot) or slot < 1 or slot > config.maxSlots then
		return nil, "invalidSlot"
	end
	local updated = copyState(state)
	local key = tostring(slot)
	if skillId == nil or skillId == "" then
		updated.slots[key] = nil
		return updated, nil
	end
	if type(skillId) ~= "string" or SkillRules.skillInfo(config, skillId) == nil then
		return nil, "unknownSkill"
	end
	local classSkill = config.classSkills[skillId]
	if classSkill and classSkill.passive then
		return nil, "passive"
	end
	if SkillRules.usableRank(config, state, ctx, skillId) < 1 then
		return nil, "notLearned"
	end
	for otherKey, id in updated.slots do
		if id == skillId then
			updated.slots[otherKey] = nil
		end
	end
	updated.slots[key] = skillId
	if SkillRules.subSkillsInSlots(config, updated, ctx) > config.maxSubSkills then
		return nil, "subLimit"
	end
	return updated, nil
end

-- Wie viele Skills in Slots gehören nur zur Nebenklasse (Grenze: Config.maxSubSkills, Regel 7).
function SkillRules.subSkillsInSlots(config: Config, state: State, ctx: Context): number
	local unlocked = ctx.classSkills
	if unlocked == nil then
		return 0
	end
	local count = 0
	for _, id in state.slots do
		if config.classSkills[id] ~= nil and unlocked[id] == "sub" then
			count += 1
		end
	end
	return count
end

-- Entfernt Klassen-Skills aus den Slots, die der Klassenrang nicht (mehr) freischaltet (Klassenwechsel,
-- Kombination), und kürzt überzählige Nebenklassen-Skills (höchste Slots zuerst). Zweig-Skills bleiben.
-- Liefert einen neuen Stand; changed ist wahr, wenn etwas entfernt wurde.
function SkillRules.pruneClassSlots(config: Config, state: State, ctx: Context): (State, boolean)
	local updated = copyState(state)
	local unlocked = ctx.classSkills or {}
	local changed = false
	for key, id in state.slots do
		if config.classSkills[id] ~= nil and unlocked[id] == nil then
			updated.slots[key] = nil
			changed = true
		end
	end
	local subKeys: { number } = {}
	for key, id in updated.slots do
		if config.classSkills[id] ~= nil and unlocked[id] == "sub" then
			table.insert(subKeys, tonumber(key) or 0)
		end
	end
	table.sort(subKeys)
	while #subKeys > config.maxSubSkills do
		local last = table.remove(subKeys) :: number
		updated.slots[tostring(last)] = nil
		changed = true
	end
	return updated, changed
end

-- Kosten des Zurücksetzens in Gold: das erste Mal frei, danach goldPerLevel × Stufe.
function SkillRules.resetCost(config: Config, state: State, level: number): number
	if config.reset.firstFree and not state.resetUsed then
		return 0
	end
	return config.reset.goldPerLevel * level
end

-- Setzt alle Ränge und Slots zurück (Aufgabenpunkte bleiben). Gold zieht der Aufrufer ab.
-- Codes: "invalid", "nothingToReset", "noGold".
function SkillRules.reset(
	config: Config,
	state: State,
	level: number,
	gold: number
): (ResetResult?, string?)
	if not isWhole(gold) or gold < 0 or not isWhole(level) or level < 1 then
		return nil, "invalid"
	end
	if next(state.ranks) == nil then
		return nil, "nothingToReset"
	end
	local cost = SkillRules.resetCost(config, state, level)
	if gold < cost then
		return nil, "noGold"
	end
	local updated = SkillRules.newState()
	updated.questPoints = state.questPoints
	updated.resetUsed = true
	return { state = updated, cost = cost }, nil
end

-- Vergibt Aufgabenpunkte (nur Server: Aufgaben). Codes: "invalid", "questCap" (Obergrenze erreicht).
-- Gibt den neuen Stand zurück; es werden höchstens so viele Punkte gutgeschrieben, wie noch Platz ist.
function SkillRules.grantQuestPoints(config: Config, state: State, amount: any): (State?, string?)
	if not isWhole(amount) or amount < 1 then
		return nil, "invalid"
	end
	local room = config.points.fromSpecialQuests - state.questPoints
	if room <= 0 then
		return nil, "questCap"
	end
	local updated = copyState(state)
	updated.questPoints += math.min(amount, room)
	return updated, nil
end

-- Prüft einen gespeicherten Stand auf Gültigkeit und Stimmigkeit. Rückgabe: Fehlermeldung oder nil.
-- Der Aufrufer ändert bei einem Fehler nichts am Datensatz.
function SkillRules.validate(config: Config, state: any, ctx: Context): string?
	if type(state) ~= "table" then
		return "Skill-Stand ist keine Tabelle"
	end
	if type(state.ranks) ~= "table" or type(state.slots) ~= "table" then
		return "ranks oder slots fehlt"
	end
	if
		not isWhole(state.questPoints)
		or state.questPoints < 0
		or state.questPoints > config.points.fromSpecialQuests
	then
		return "ungültige Aufgabenpunkte"
	end
	if type(state.resetUsed) ~= "boolean" then
		return "resetUsed fehlt"
	end
	for skillId, rank in state.ranks do
		if type(skillId) ~= "string" or config.skills[skillId] == nil then
			return "unbekannter Skill: " .. tostring(skillId)
		end
		if not isWhole(rank) or rank < 1 or rank > config.maxRank then
			return "ungültiger Rang bei " .. skillId
		end
	end
	local seen: { [string]: boolean } = {}
	for key, skillId in state.slots do
		local slot = if type(key) == "string" then tonumber(key) else nil
		if slot == nil or not isWhole(slot) or slot < 1 or slot > config.maxSlots then
			return "ungültiger Slot: " .. tostring(key)
		end
		if tostring(slot) ~= key then
			return "ungültiger Slot-Schlüssel: " .. tostring(key)
		end
		local isClass = type(skillId) == "string" and config.classSkills[skillId] ~= nil
		if type(skillId) ~= "string" or (state.ranks[skillId] == nil and not isClass) then
			return "Slot " .. key .. " enthält keinen gelernten Skill"
		end
		if isClass and config.classSkills[skillId].passive then
			return "Slot " .. key .. " enthält einen passiven Skill"
		end
		if seen[skillId] then
			return "Skill in zwei Slots: " .. skillId
		end
		seen[skillId] = true
	end
	local spent = SkillRules.spentPoints(config, state :: State)
	local total = SkillRules.totalPoints(config, ctx, (state :: State).questPoints)
	if spent > total then
		return string.format("mehr Punkte ausgegeben (%d) als vorhanden (%d)", spent, total)
	end
	return nil
end

-- Kosten in Ressource für einen Einsatz (Ausdauer fest, Mana = Grundkosten × (1 + Stufe / 10), aufgerundet).
function SkillRules.resourceCost(config: Config, skillId: string, level: number): number
	local info = SkillRules.skillInfo(config, skillId)
	assert(info, "SkillRules: unbekannter Skill " .. skillId)
	local base: number = info.def.cost
	if config.branches[info.branch].resource == "mana" then
		return math.ceil(base * (1 + level / config.manaCostLevelDivisor) - COST_EPSILON)
	end
	return base
end

return SkillRules

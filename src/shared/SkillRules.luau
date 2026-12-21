--!strict
-- SkillRules: Gedächtnispunkte, Ränge durch Nutzung, Freischaltung (Tiers), Zweige und Slots (T-0019, T-0041, design/systems/skills.md).
-- Rein: keine Roblox-Dienste, keine Zeit, keine Zufallszahlen. Alle Zahlen aus data/balance/skills.json
-- und skillCast.json; die Funktionen ändern ihre Eingaben nie und liefern neue Tabellen.
-- Einsatz, Abklingzeit, Kosten und Wirkung: SkillCast. Server: ServerScriptService.Server.SkillService.
-- Klassen-Skills (T-0028, data/balance/classSkills.json) laufen als zweite Quelle von Skills durch dieselben
-- Regeln: sie haben keine Tiers und kein Lernen, tragen aber Ränge (Rang-XP, Obergrenze nach Zugang), werden über den
-- Klassenrang freigeschaltet (Context.classSkills) und belegen Slots wie Zweig-Skills. Passive Skills brauchen keinen Slot.
-- Tests: tests/SkillRules.spec.luau. Der Client darf dieselben Funktionen für Anzeigen nutzen (nur Vorschau).

local ClassSkillCast = require(script.Parent.ClassSkillCast)
local SkillBonus = require(script.Parent.SkillBonus)
local SkillProgress = require(script.Parent.SkillProgress)

-- Gespeichert im Profil unter ProfileData.skills (Version 7, Migration v6 -> v7, ProfileMigrations).
export type State = {
	ranks: { [string]: number }, -- [skillId] = Rang 1..10 (Spiegel von rankXp; bleibt nach dem Vergessen)
	rankXp: { [string]: number }, -- [skillId] = Rang-XP kumuliert (auf 0,01 gerundet); fehlt = 0
	known: { [string]: boolean }, -- [skillId] = gelernt (belegt Gedächtnis); nur Zweig-Skills
	slots: { [string]: string }, -- ["1".."6"] = skillId; fehlt = Slot leer (Text-Schlüssel wegen DataStore)
	questPoints: number, -- Gedächtnispunkte aus besonderen Aufgaben (0 bis fromSpecialQuests)
	resetUsed: boolean, -- das kostenlose Zurücksetzen ist verbraucht
	memoryBonus: number, -- Zusatz-Gedächtnis aus der Migration (>= 0)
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

export type TierRule = { tier: number, memoryInBranch: number, minLevel: number }

export type BranchInfo = {
	id: string,
	resource: string, -- "rage" (melee), "energy" (ranged) oder "mana" (magic)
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

export type RageConfig = {
	max: number,
	gainBasicHit: number,
	gainSkillHit: number,
	gainHitTakenFlat: number,
	gainHitTakenPerMaxHpFraction: number,
	gainHitTakenMax: number,
	decayPerSecond: number,
}

export type EnergyConfig = {
	base: number,
	perConstitution: number,
	perDexterity: number,
	regenPerSecond: number,
	regenDelaySeconds: number,
}

export type Config = {
	points: {
		perLevel: number,
		bonusEveryLevels: number,
		bonusAmount: number,
		fromSpecialQuests: number,
	},
	memory: SkillProgress.Memory,
	rankUse: SkillProgress.RankUse,
	rage: RageConfig,
	energy: EnergyConfig,
	bonuses: SkillBonus.Data?, -- nil ohne skillBonuses.json: keine Rang-Boni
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
	totalPoints: number, -- = memoryTotal (alter Name)
	freePoints: number, -- = memoryFree (alter Name)
	memoryTotal: number,
	memoryUsed: number,
	memoryFree: number,
	ranks: { [string]: number }, -- Rang aller Skills mit Fortschritt (Zweig- und Klassen-Skills)
	rankXp: { [string]: number },
	known: { [string]: boolean }, -- gelernte Zweig-Skills
	effectiveRanks: { [string]: number }, -- wirksame Ränge (durch Obergrenze gedeckelt; nur nutzbare Skills)
	nextRankXp: { [string]: number }, -- Rang-XP des nächsten Rangs; fehlt bei Obergrenze
	rankCaps: { [string]: number }, -- Rangobergrenze je Skill
	activeBonuses: { [string]: number }, -- Zahl freigeschalteter Boni je Skill
	slots: { [string]: string }, -- ["1".."6"] = skillId
	affinities: { string },
	forgetCost: number, -- Gold für das Vergessen eines Skills (0 = kostenlos)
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

-- Prüft skillCast.json → resources (Wut, Energie). Fehler: (nil, nil, Meldung).
function SkillRules.loadResources(raw: any): (RageConfig?, EnergyConfig?, string?)
	if type(raw) ~= "table" or type(raw.byBranch) ~= "table" then
		return nil, nil, "skillCast.json: resources fehlt"
	end
	local rage = raw.rage
	local energy = raw.energy
	if type(rage) ~= "table" or type(rage.gainHitTaken) ~= "table" then
		return nil, nil, "skillCast.json: resources.rage fehlt"
	end
	local taken = rage.gainHitTaken
	if
		not isPositive(rage.max)
		or not isFiniteNumber(rage.gainBasicHit)
		or rage.gainBasicHit < 0
		or not isFiniteNumber(rage.gainSkillHit)
		or rage.gainSkillHit < 0
		or not isFiniteNumber(taken.flat)
		or taken.flat < 0
		or not isFiniteNumber(taken.perMaxHpFraction)
		or taken.perMaxHpFraction < 0
		or not isFiniteNumber(taken.maxPerHit)
		or taken.maxPerHit < 0
		or not isFiniteNumber(rage.decayPerSecond)
		or rage.decayPerSecond < 0
	then
		return nil, nil, "skillCast.json: resources.rage ist ungültig"
	end
	local max = if type(energy) == "table" then energy.max else nil
	if
		type(max) ~= "table"
		or not isPositive(max.base)
		or not isFiniteNumber(max.perConstitution)
		or not isFiniteNumber(max.perDexterity)
		or not isPositive(energy.regenPerSecond)
		or not isFiniteNumber(energy.regenDelaySeconds)
		or energy.regenDelaySeconds < 0
	then
		return nil, nil, "skillCast.json: resources.energy ist ungültig"
	end
	return {
		max = rage.max,
		gainBasicHit = rage.gainBasicHit,
		gainSkillHit = rage.gainSkillHit,
		gainHitTakenFlat = taken.flat,
		gainHitTakenPerMaxHpFraction = taken.perMaxHpFraction,
		gainHitTakenMax = taken.maxPerHit,
		decayPerSecond = rage.decayPerSecond,
	},
		{
			base = max.base,
			perConstitution = max.perConstitution,
			perDexterity = max.perDexterity,
			regenPerSecond = energy.regenPerSecond,
			regenDelaySeconds = energy.regenDelaySeconds,
		},
		nil
end

-- Lädt und prüft skills.json und skillCast.json (Zweige, Skills, Tiers, Einsatzdaten) und entnimmt die
-- Affinitäten aus classes.json. Mit classSkillsRaw (classSkills.json) kommen die Klassen-Skills dazu.
-- Fehler: (nil, Meldung); der Server bricht dann den Start ab.
function SkillRules.load(
	skillsRaw: any,
	castRaw: any,
	classesRaw: any,
	classSkillsRaw: any?,
	bonusesRaw: any?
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

	local rankUse, rankUseError = SkillProgress.loadRankUse(skillsRaw.rankUse)
	if rankUse == nil then
		return nil, rankUseError
	end

	local tiers: { TierRule } = {}
	if type(skillsRaw.tiers) ~= "table" or #skillsRaw.tiers == 0 then
		return nil, "skills.json: tiers fehlt"
	end
	local lastMemory = -1
	local lastLevel = 0
	for index, tier in skillsRaw.tiers do
		if
			type(tier) ~= "table"
			or tier.tier ~= index
			or not isWhole(tier.memoryInBranch)
			or tier.memoryInBranch < 0
			or not isWhole(tier.minLevel)
			or tier.minLevel < 1
		then
			return nil, string.format("skills.json: tiers[%d] ist ungültig", index)
		end
		if tier.memoryInBranch < lastMemory or tier.minLevel < lastLevel then
			return nil, string.format("skills.json: tiers[%d] muss aufsteigend sein", index)
		end
		lastMemory = tier.memoryInBranch
		lastLevel = tier.minLevel
		table.insert(
			tiers,
			{ tier = index, memoryInBranch = tier.memoryInBranch, minLevel = tier.minLevel }
		)
	end

	local memory, memoryError = SkillProgress.loadMemory(skillsRaw.memory, #tiers)
	if memory == nil then
		return nil, memoryError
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
	local rageConfig, energyConfig, resourcesError = SkillRules.loadResources(castRaw.resources)
	if rageConfig == nil or energyConfig == nil then
		return nil, resourcesError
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
			or (rawBranch.resourceV2 ~= "rage" and rawBranch.resourceV2 ~= "energy" and rawBranch.resourceV2 ~= "mana")
			or castRaw.resources.byBranch[branchId] ~= rawBranch.resourceV2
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
			resource = rawBranch.resourceV2,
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

	local bonuses: SkillBonus.Data? = nil
	if bonusesRaw ~= nil then
		local loaded, bonusError = SkillBonus.load(bonusesRaw, rankUse.bonusRanks)
		if loaded == nil then
			return nil, bonusError
		end
		bonuses = loaded
	end
	return {
		points = {
			perLevel = points.perLevel,
			bonusEveryLevels = points.bonusEveryLevels,
			bonusAmount = points.bonusAmount,
			fromSpecialQuests = points.fromSpecialQuests,
		},
		memory = memory,
		rankUse = rankUse,
		rage = rageConfig,
		energy = energyConfig,
		bonuses = bonuses,
		maxRank = rankUse.maxRank,
		maxRankWithoutAffinity = rankUse.maxRankWithoutAffinity,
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
	return {
		ranks = {},
		rankXp = {},
		known = {},
		slots = {},
		questPoints = 0,
		resetUsed = false,
		memoryBonus = 0,
	}
end

local function copyState(state: State): State
	return {
		ranks = table.clone(state.ranks),
		rankXp = table.clone(state.rankXp),
		known = table.clone(state.known),
		slots = table.clone(state.slots),
		questPoints = state.questPoints,
		resetUsed = state.resetUsed,
		memoryBonus = state.memoryBonus,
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

-- Gedächtnispunkte insgesamt: je Stufenaufstieg 1, je 10. Stufe 1 extra, dazu Aufgabenpunkte und Rassenbonus
-- (die bisherigen Skillpunkte). Stufe 100: 99 + 10 + 10 = 119 (Mensch +5). Ohne Migrationszusatz.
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

-- Gedächtnis gesamt: Punkte plus Migrationszusatz.
function SkillRules.memoryTotal(config: Config, state: State, ctx: Context): number
	return SkillRules.totalPoints(config, ctx, state.questPoints) + state.memoryBonus
end

-- Kosten, einen Skill des Tiers freizuschalten (Gedächtnispunkte). nil bei unbekanntem Tier.
function SkillRules.unlockCost(config: Config, tier: number): number?
	return config.memory.unlockCostByTier[tier]
end

-- Belegtes Gedächtnis: Summe der Freischaltkosten aller gelernten Zweig-Skills.
function SkillRules.memoryUsed(config: Config, state: State): number
	local sum = 0
	for skillId, known in state.known do
		local info = config.skills[skillId]
		if known and info then
			sum += config.memory.unlockCostByTier[info.tier] or 0
		end
	end
	return sum
end

-- Freies Gedächtnis (nie negativ).
function SkillRules.memoryFree(config: Config, state: State, ctx: Context): number
	return math.max(
		0,
		SkillRules.memoryTotal(config, state, ctx) - SkillRules.memoryUsed(config, state)
	)
end

-- Belegtes Gedächtnis in einem Zweig.
function SkillRules.branchMemory(config: Config, state: State, branchId: string): number
	local branch = config.branches[branchId]
	if branch == nil then
		return 0
	end
	local sum = 0
	for _, skillId in branch.skillIds do
		if state.known[skillId] then
			sum += config.memory.unlockCostByTier[config.skills[skillId].tier] or 0
		end
	end
	return sum
end

-- Kosten, einen Zweig voll freizuschalten (alle Skills): 56.
function SkillRules.fullBranchCost(config: Config, branchId: string): number
	local branch = config.branches[branchId]
	if branch == nil then
		return 0
	end
	local sum = 0
	for _, skillId in branch.skillIds do
		sum += config.memory.unlockCostByTier[config.skills[skillId].tier] or 0
	end
	return sum
end

-- Rang-Obergrenze eines Zweig-Skills im Zweig: mit Affinität maxRank, sonst die niedrigere Grenze.
function SkillRules.rankCap(config: Config, branchId: string, affinities: { string }): number
	if table.find(affinities, branchId) then
		return config.rankUse.maxRank
	end
	return config.rankUse.maxRankWithoutAffinity
end

-- Rang-Obergrenze eines Skills: Zweig-Skills nach Affinität, Klassen-Skills nach Zugang (main, sub, sonst
-- Fremd-Skill-Grenze); nicht freigeschaltete Klassen-Skills: 0.
function SkillRules.skillRankCap(config: Config, ctx: Context, skillId: string): number
	local classSkill = config.classSkills[skillId]
	if classSkill then
		if classSkill.passive then
			return 0
		end
		local access = if ctx.classSkills then ctx.classSkills[skillId] else nil
		if access == "main" then
			return config.rankUse.classMaxRankMain
		elseif access == "sub" then
			return config.rankUse.classMaxRankSub
		end
		return 0
	end
	local info = config.skills[skillId]
	if info == nil then
		return 0
	end
	return SkillRules.rankCap(config, info.branch, ctx.affinities)
end

-- Rang aus den Rang-XP (mindestens 1).
function SkillRules.rankFromXp(config: Config, xp: number): number
	return SkillProgress.rankFromXp(config.rankUse, xp)
end

-- Wirksamer Rang eines gelernten Zweig-Skills: gespeicherter Rang, gedeckelt durch die Affinität. 0 =
-- nicht gelernt oder unbekannt. (Klassenwechsel senkt die Grenze, die Rang-XP bleiben erhalten.)
function SkillRules.effectiveRank(
	config: Config,
	state: State,
	skillId: string,
	affinities: { string }
): number
	local info = config.skills[skillId]
	if info == nil or not state.known[skillId] then
		return 0
	end
	local rank = state.ranks[skillId] or 1
	return math.min(rank, SkillRules.rankCap(config, info.branch, affinities))
end

-- Wirksamer Rang beim Einsatz: Zweig-Skills wie effectiveRank; Klassen-Skills: gespeicherter Rang (mindestens 1),
-- gedeckelt nach Zugang, wenn der Klassenrang sie freischaltet (ctx.classSkills), sonst 0. Passive: 0.
function SkillRules.usableRank(config: Config, state: State, ctx: Context, skillId: string): number
	local classSkill = config.classSkills[skillId]
	if classSkill then
		local cap = SkillRules.skillRankCap(config, ctx, skillId)
		if cap < 1 then
			return 0
		end
		return math.min(state.ranks[skillId] or 1, cap)
	end
	return SkillRules.effectiveRank(config, state, skillId, ctx.affinities)
end

-- Ist Tier `tier` im Zweig frei? Rückgabe (ok, Code); Codes "tierLevel", "tierMemory", "unknownTier".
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
	if SkillRules.branchMemory(config, state, branchId) < rule.memoryInBranch then
		return false, "tierMemory"
	end
	return true, "ok"
end

-- Wie canLearn, aber mit vorgegebenem freiem Gedächtnis (der Client kennt es vom Server und rechnet die
-- Vorschau damit). Codes: "ok", "unknownSkill", "alreadyKnown", "tierLevel", "tierMemory", "noMemory".
function SkillRules.canLearnWithPoints(
	config: Config,
	state: State,
	ctx: Context,
	freeMemory: number,
	skillId: any
): (boolean, string)
	local info = if type(skillId) == "string" then config.skills[skillId] else nil
	if info == nil then
		return false, "unknownSkill"
	end
	if state.known[info.id] then
		return false, "alreadyKnown"
	end
	local tierOk, tierCode = SkillRules.tierStatus(config, state, ctx, info.branch, info.tier)
	if not tierOk then
		return false, tierCode
	end
	if freeMemory < config.memory.unlockCostByTier[info.tier] then
		return false, "noMemory"
	end
	return true, "ok"
end

-- Darf der Skill gelernt werden? Codes: siehe canLearnWithPoints.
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
		SkillRules.memoryFree(config, state, ctx),
		skillId
	)
end

-- Lernt einen Skill (belegt Gedächtnis). Ein früherer Rang bleibt erhalten, neu = Rang 1 ohne Rang-XP.
-- Fehler: (nil, Code von canLearn).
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
	updated.known[id] = true
	updated.ranks[id] = state.ranks[id] or 1
	updated.rankXp[id] = state.rankXp[id] or 0
	return updated, nil
end

-- Gold für das Vergessen eines Skills: bis freeUntilLevel kostenlos, sonst goldPerLevel × Stufe.
function SkillRules.forgetCost(config: Config, level: number): number
	if level <= config.memory.forgetFreeUntilLevel then
		return 0
	end
	return config.memory.forgetGoldPerLevel * level
end

-- Vergisst einen Skill: gibt das Gedächtnis frei, leert seinen Slot; Rang und Rang-XP bleiben. Gold zieht der
-- Aufrufer ab. Codes: "invalid", "unknownSkill", "notKnown", "noGold".
function SkillRules.forget(
	config: Config,
	state: State,
	level: number,
	gold: number,
	skillId: any
): (ResetResult?, string?)
	if not isWhole(gold) or gold < 0 or not isWhole(level) or level < 1 then
		return nil, "invalid"
	end
	if type(skillId) ~= "string" or config.skills[skillId] == nil then
		return nil, "unknownSkill"
	end
	if not state.known[skillId] then
		return nil, "notKnown"
	end
	local cost = SkillRules.forgetCost(config, level)
	if gold < cost then
		return nil, "noGold"
	end
	local updated = copyState(state)
	updated.known[skillId] = nil
	for key, id in state.slots do
		if id == skillId then
			updated.slots[key] = nil
		end
	end
	return { state = updated, cost = cost }, nil
end

-- Rang-XP, ab der der Skill sein Maximum erreicht hat (Obergrenze nach Zugang).
function SkillRules.xpCap(config: Config, ctx: Context, skillId: string): number
	local cap = SkillRules.skillRankCap(config, ctx, skillId)
	return config.rankUse.xpToRank[cap] or 0
end

export type XpResult = {
	state: State,
	oldRank: number,
	rank: number,
	gained: number, -- tatsächlich gutgeschrieben (nach Obergrenze)
	xp: number,
}

-- Schreibt Rang-XP gut (höchstens bis zur Obergrenze); Rang und Rang-XP im selben Schritt. Nur für nutzbare
-- Skills (Zweig-Skill gelernt, Klassen-Skill freigeschaltet und aktiv). Nichts gutzuschreiben: nil.
function SkillRules.addRankXp(
	config: Config,
	state: State,
	ctx: Context,
	skillId: string,
	amount: number
): XpResult?
	if not isFiniteNumber(amount) or amount <= 0 then
		return nil
	end
	if SkillRules.usableRank(config, state, ctx, skillId) < 1 then
		return nil
	end
	local current = state.rankXp[skillId] or 0
	local cap = SkillRules.xpCap(config, ctx, skillId)
	local target = SkillProgress.roundXp(math.min(cap, current + amount))
	if target <= current then
		return nil
	end
	local updated = copyState(state)
	updated.rankXp[skillId] = target
	local oldRank = state.ranks[skillId] or 1
	local rank = SkillRules.rankFromXp(config, target)
	updated.ranks[skillId] = math.max(oldRank, rank)
	return {
		state = updated,
		oldRank = oldRank,
		rank = updated.ranks[skillId],
		gained = target - current,
		xp = target,
	}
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
-- einen anderen gelegt, verlässt er den alten. Codes: "invalidSlot", "unknownSkill", "passive", "unsupported", "notLearned", "subLimit".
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
	if classSkill and not classSkill.supported then
		return nil, "unsupported"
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

-- Vergisst alle Skills und leert die Slots (Ränge, Rang-XP, Aufgabenpunkte, Zusatzgedächtnis bleiben). Gold
-- zieht der Aufrufer ab. Codes: "invalid", "nothingToReset", "noGold".
function SkillRules.reset(
	config: Config,
	state: State,
	level: number,
	gold: number
): (ResetResult?, string?)
	if not isWhole(gold) or gold < 0 or not isWhole(level) or level < 1 then
		return nil, "invalid"
	end
	if next(state.known) == nil then
		return nil, "nothingToReset"
	end
	local cost = SkillRules.resetCost(config, state, level)
	if gold < cost then
		return nil, "noGold"
	end
	local updated = copyState(state)
	updated.known = {}
	updated.slots = {}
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
	if
		type(state.ranks) ~= "table"
		or type(state.slots) ~= "table"
		or type(state.rankXp) ~= "table"
		or type(state.known) ~= "table"
	then
		return "ranks, rankXp, known oder slots fehlt"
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
	if not isFiniteNumber(state.memoryBonus) or state.memoryBonus < 0 then
		return "ungültiges memoryBonus"
	end
	for skillId, rank in state.ranks do
		if type(skillId) ~= "string" or SkillRules.skillInfo(config, skillId) == nil then
			return "unbekannter Skill: " .. tostring(skillId)
		end
		if not isWhole(rank) or rank < 1 or rank > config.rankUse.maxRank then
			return "ungültiger Rang bei " .. skillId
		end
		local xp = state.rankXp[skillId] or 0
		if not isFiniteNumber(xp) or xp < 0 or SkillRules.rankFromXp(config, xp) ~= rank then
			return "Rang und Rang-XP passen nicht zusammen bei " .. skillId
		end
	end
	for skillId, xp in state.rankXp do
		if type(skillId) ~= "string" or state.ranks[skillId] == nil or not isFiniteNumber(xp) then
			return "Rang-XP ohne Rang: " .. tostring(skillId)
		end
	end
	for skillId, known in state.known do
		if
			type(skillId) ~= "string"
			or known ~= true
			or config.skills[skillId] == nil
			or state.ranks[skillId] == nil
		then
			return "ungültig gelernter Skill: " .. tostring(skillId)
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
		if type(skillId) ~= "string" or (state.known[skillId] ~= true and not isClass) then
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
	local used = SkillRules.memoryUsed(config, state :: State)
	local total = SkillRules.memoryTotal(config, state :: State, ctx)
	if used > total then
		return string.format("mehr Gedächtnis belegt (%d) als vorhanden (%d)", used, total)
	end
	return nil
end

-- Kosten in Ressource für einen Einsatz (Wut und Energie fest, Mana = Grundkosten × (1 + Stufe / 10),
-- aufgerundet); bonusFactor: Rang-Bonus costFactor (-0,1 = 10 % billiger).
function SkillRules.resourceCost(
	config: Config,
	skillId: string,
	level: number,
	bonusFactor: number?
): number
	local info = SkillRules.skillInfo(config, skillId)
	assert(info, "SkillRules: unbekannter Skill " .. skillId)
	local base: number = info.def.cost
	local factor = 1 + (bonusFactor or 0)
	if config.branches[info.branch].resource == "mana" then
		return math.ceil(base * (1 + level / config.manaCostLevelDivisor) * factor - COST_EPSILON)
	end
	if bonusFactor == nil or bonusFactor == 0 then
		return base
	end
	return math.ceil(base * factor - COST_EPSILON)
end

return SkillRules

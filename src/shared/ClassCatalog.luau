--!strict
-- ClassCatalog: lädt und prüft den Klassenkatalog (data/balance/classes.json + classSkills.json) und
-- liefert eine typisierte Konfiguration für ClassState, ClassCombine und ClassTransfer (T-0028).
-- Rein: keine Roblox-Dienste. Alle Zahlen stammen aus den Daten; ein Fehler beim Laden bricht den
-- Serverstart ab (die Meldung nennt die Datei und den Eintrag). Tests: tests/ClassCatalog.spec.luau.
-- Regeln: design/systems/classes.md, class-skills.md.

export type Rarity = {
	id: string,
	order: number, -- 1 gewöhnlich … 5 legendär
	kpBase: number, -- Klassenpunkte je Rang = kpBase × Rang
	attributeBonus: number, -- als Hauptklasse
	learnRarityFactor: number?, -- Faktor beim Weitergeben (nur gewöhnlich bis selten)
	acquisitionNeedKp: number?, -- KP-Äquivalent bis 100 % Aneignung (nicht für legendär)
	minLevelToLearn: number?,
	trainingOnly: boolean, -- nur per Training, nie per Buch (episch)
	trainingSharePerSession: number?, -- fester Anteil je Sitzung (episch)
	acquisitionCap: number?, -- Buch + Training zusammen höchstens
	transferable: boolean, -- Weitergabe per Buch oder Training erlaubt
	combinable: boolean,
}

export type ClassKind = "base" | "path" | "combination" | "legendary"

export type ClassInfo = {
	id: string,
	rarity: string,
	kind: ClassKind,
	pathBase: string?, -- Pfadklassen: Grundklasse
	pathPrevious: string?, -- seltene Pfadklasse: ungewöhnliche Vorstufe
	inputs: { string }?, -- Kombinationsklassen: Eingänge in Rezept-Reihenfolge (A, B)
	skills: { string }, -- alle Klassen-Skills in Datenreihenfolge
	unlockRank: { [string]: number }, -- [skillId] = Klassenrang, ab dem der Skill frei ist
}

export type Recipe = {
	id: string,
	inputs: { string }, -- genau 2 Klassen-Ids: A, B
	result: string,
}

export type CombineCost = {
	gold: number,
	themeMaterial: boolean,
	soloExam: boolean,
	attunementStone: number,
	groupExam: boolean,
	minLevel: number,
	cooldownDays: number,
}

export type Config = {
	maxRank: number, -- Meisterschaft
	rarities: { [string]: Rarity },
	rarityOrder: { string }, -- aufsteigend nach order
	classes: { [string]: ClassInfo },
	recipes: { [string]: Recipe },
	recipeIds: { string }, -- sortiert
	sub: { passiveFactor: number, maxSkillsInSlots: number, kpFactor: number },
	split: { main: number, secondary: number }, -- Attributbonus-Verteilung (2:1)
	kp: { perKill: number, killLevelWindow: number, perTask: number, perBoss: number },
	teacher: { gold: number, minLevel: number }, -- weitere gewöhnliche Klassen beim Klassenlehrer
	pathBaseRank: number, -- ungewöhnliche Pfadklasse: Grundklasse mindestens auf diesem Rang
	pathPreviousRank: number, -- seltene Pfadklasse: Vorstufe mindestens auf diesem Rang
	books: {
		qualityShare: { [string]: number }, -- [Qualität] = Anteil
		allowedRarities: { [string]: boolean },
	},
	training: {
		sessionMinutes: number,
		sharePerSession: number,
		halfEffectFromMinutes: number,
		maxSessionsPerStudentAndClassPerDay: number,
		teacherMaxStudentsPerDay: number,
		epicTeacherDays: number,
		epicTeacherStudents: number,
		studentNeedsInputClassRank: number,
		proximityStuds: number,
		offerSeconds: number,
	},
	combination: {
		requiredInputRank: number,
		maxResultOrder: number,
		sameRarityRaisesBy: number,
		costs: { [string]: CombineCost }, -- nach Seltenheit des Ergebnisses
	},
	legendary: { maxPerPlayer: number },
}

local ClassCatalog = {}

local SKILL_KINDS_WITHOUT_SLOT = "passive"

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositive(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function isNonNegative(value: any): boolean
	return isFiniteNumber(value) and value >= 0
end

local function isWhole(value: any): boolean
	return isFiniteNumber(value) and value % 1 == 0
end

local function isRatio(value: any): boolean
	return isFiniteNumber(value) and value >= 0 and value <= 1
end

-- Ob eine Skill-Art keinen Slot braucht (passiv). Die Skill-Zahlen prüft SkillRules.
function ClassCatalog.isSlotless(kind: any): boolean
	return kind == SKILL_KINDS_WITHOUT_SLOT
end

local function loadRarities(raw: any): ({ [string]: Rarity }?, { string }?, string?)
	if type(raw) ~= "table" then
		return nil, nil, "classes.json: rarities fehlt"
	end
	local rarities: { [string]: Rarity } = {}
	local ordered: { string } = {}
	local seenOrder: { [number]: boolean } = {}
	for id, entry in raw do
		if
			type(id) ~= "string"
			or type(entry) ~= "table"
			or not isWhole(entry.order)
			or entry.order < 1
			or not isPositive(entry.kpBase)
			or not isNonNegative(entry.attributeBonus)
		then
			return nil, nil, string.format("classes.json: rarities.%s ist ungültig", tostring(id))
		end
		if seenOrder[entry.order] then
			return nil, nil, "classes.json: rarities: order doppelt"
		end
		seenOrder[entry.order] = true
		for _, key in { "learnRarityFactor", "acquisitionNeedKp", "minLevelToLearn" } do
			if entry[key] ~= nil and not isPositive(entry[key]) then
				return nil, nil, string.format("classes.json: rarities.%s.%s ungültig", id, key)
			end
		end
		if
			entry.acquisitionCapBookAndTraining ~= nil
			and not isRatio(entry.acquisitionCapBookAndTraining)
		then
			return nil,
				nil,
				string.format(
					"classes.json: rarities.%s.acquisitionCapBookAndTraining ungültig",
					id
				)
		end
		if entry.trainingSharePerSession ~= nil and not isRatio(entry.trainingSharePerSession) then
			return nil,
				nil,
				string.format("classes.json: rarities.%s.trainingSharePerSession ungültig", id)
		end
		rarities[id] = {
			id = id,
			order = entry.order,
			kpBase = entry.kpBase,
			attributeBonus = entry.attributeBonus,
			learnRarityFactor = entry.learnRarityFactor,
			acquisitionNeedKp = entry.acquisitionNeedKp,
			minLevelToLearn = entry.minLevelToLearn,
			trainingOnly = entry.trainingOnly == true,
			trainingSharePerSession = entry.trainingSharePerSession,
			acquisitionCap = entry.acquisitionCapBookAndTraining,
			transferable = entry.transferable ~= false,
			combinable = entry.combinable ~= false,
		}
		table.insert(ordered, id)
	end
	table.sort(ordered, function(a: string, b: string): boolean
		return rarities[a].order < rarities[b].order
	end)
	if #ordered == 0 then
		return nil, nil, "classes.json: keine Seltenheitsstufen"
	end
	return rarities, ordered, nil
end

local function readCost(id: string, entry: any): (CombineCost?, string?)
	if type(entry) ~= "table" or not isNonNegative(entry.gold) then
		return nil, string.format("classes.json: combination.costs.%s ist ungültig", id)
	end
	local stone = if entry.attunementStone == nil then 0 else entry.attunementStone
	if not isNonNegative(stone) then
		return nil,
			string.format("classes.json: combination.costs.%s.attunementStone ungültig", id)
	end
	local minLevel = if entry.minLevel == nil then 1 else entry.minLevel
	local cooldownDays = if entry.cooldownDays == nil then 0 else entry.cooldownDays
	if not isPositive(minLevel) or not isNonNegative(cooldownDays) then
		return nil, string.format("classes.json: combination.costs.%s.minLevel/cooldownDays", id)
	end
	return {
		gold = entry.gold,
		themeMaterial = entry.themeMaterial == true,
		soloExam = entry.soloExam == true,
		attunementStone = stone,
		groupExam = type(entry.groupExam) == "table" or entry.groupExam == true,
		minLevel = minLevel,
		cooldownDays = cooldownDays,
	},
		nil
end

-- Seltenheit einer Kombination aus zwei Eingangs-Seltenheiten (classes.md „Kombinationsregeln“ 3):
-- gleich → eine Stufe höher (höchstens maxResult), verschieden → die höhere. nil: nicht kombinierbar
-- (Eingang unbekannt, nicht kombinierbar oder schon auf der Obergrenze, Ergebnis über der Obergrenze).
function ClassCatalog.combinedRarity(config: Config, rarityA: string, rarityB: string): string?
	local a = config.rarities[rarityA]
	local b = config.rarities[rarityB]
	if a == nil or b == nil or not a.combinable or not b.combinable then
		return nil
	end
	-- Eingänge müssen unter der Obergrenze liegen (epische Klassen sind nicht weiter kombinierbar).
	if
		a.order >= config.combination.maxResultOrder
		or b.order >= config.combination.maxResultOrder
	then
		return nil
	end
	local order = math.max(a.order, b.order)
	if a.order == b.order then
		order += config.combination.sameRarityRaisesBy
	end
	if order > config.combination.maxResultOrder then
		return nil
	end
	for _, id in config.rarityOrder do
		if config.rarities[id].order == order then
			return id
		end
	end
	return nil
end

-- Lädt und prüft classes.json und classSkills.json. Fehler: (nil, Meldung).
function ClassCatalog.load(classesRaw: any, classSkillsRaw: any): (Config?, string?)
	if type(classesRaw) ~= "table" or type(classesRaw.classes) ~= "table" then
		return nil, "classes.json: Feld classes fehlt"
	end
	if type(classSkillsRaw) ~= "table" or type(classSkillsRaw.skills) ~= "table" then
		return nil, "classSkills.json: Feld skills fehlt"
	end

	local ranks = classesRaw.ranks
	if type(ranks) ~= "table" or not isWhole(ranks.masteryRank) or ranks.masteryRank < 2 then
		return nil, "classes.json: ranks.masteryRank fehlt"
	end
	local maxRank: number = ranks.masteryRank

	local rarities, rarityOrder, rarityError = loadRarities(classesRaw.rarities)
	if rarities == nil or rarityOrder == nil then
		return nil, rarityError
	end

	local sub = classesRaw.subClass
	if
		type(sub) ~= "table"
		or not isRatio(sub.passiveFactor)
		or not isWhole(sub.maxSkillsInSlots)
		or sub.maxSkillsInSlots < 0
		or not isRatio(sub.kpFactor)
	then
		return nil, "classes.json: subClass ist ungültig"
	end
	local split = classesRaw.attributeBonusSplit
	if
		type(split) ~= "table"
		or not isPositive(split.main)
		or not isNonNegative(split.secondary)
	then
		return nil, "classes.json: attributeBonusSplit ist ungültig"
	end
	local kp = classesRaw.kp
	if
		type(kp) ~= "table"
		or not isNonNegative(kp.perKill)
		or not isNonNegative(kp.killLevelWindow)
		or not isNonNegative(kp.perTask)
		or not isNonNegative(kp.perBoss)
	then
		return nil, "classes.json: kp ist ungültig"
	end
	local acquisition = classesRaw.acquisition
	if
		type(acquisition) ~= "table"
		or type(acquisition.teacherFee) ~= "table"
		or not isNonNegative(acquisition.teacherFee.gold)
		or not isPositive(acquisition.teacherFee.minLevel)
		or not isWhole(acquisition.pathBaseRank)
		or not isWhole(acquisition.pathPreviousRank)
	then
		return nil,
			"classes.json: acquisition ist ungültig (teacherFee, pathBaseRank, pathPreviousRank)"
	end

	local books = classesRaw.books
	if
		type(books) ~= "table"
		or type(books.qualityShare) ~= "table"
		or type(books.allowedClassRarities) ~= "table"
	then
		return nil, "classes.json: books ist ungültig"
	end
	local qualityShare: { [string]: number } = {}
	for id, share in books.qualityShare do
		if type(id) ~= "string" or not isRatio(share) then
			return nil, "classes.json: books.qualityShare ist ungültig"
		end
		qualityShare[id] = share
	end
	local allowed: { [string]: boolean } = {}
	for _, id in books.allowedClassRarities do
		if type(id) ~= "string" or rarities[id] == nil then
			return nil,
				"classes.json: books.allowedClassRarities enthält eine unbekannte Seltenheit"
		end
		allowed[id] = true
	end

	local training = classesRaw.training
	if
		type(training) ~= "table"
		or not isPositive(training.sessionMinutes)
		or not isRatio(training.sharePerSession)
		or not isPositive(training.halfEffectFromMinutes)
		or training.halfEffectFromMinutes > training.sessionMinutes
		or not isPositive(training.maxSessionsPerStudentAndClassPerDay)
		or not isPositive(training.teacherMaxStudentsPerDay)
		or type(training.epicTeacherMaxStudentsPerDays) ~= "table"
		or not isPositive(training.epicTeacherMaxStudentsPerDays.students)
		or not isPositive(training.epicTeacherMaxStudentsPerDays.days)
		or not isWhole(training.studentNeedsInputClassRank)
		or not isPositive(training.proximityStuds)
		or not isPositive(training.offerSeconds)
	then
		return nil, "classes.json: training ist ungültig (auch proximityStuds, offerSeconds)"
	end

	local combination = classesRaw.combination
	if
		type(combination) ~= "table"
		or not isWhole(combination.requiredInputRank)
		or not isWhole(combination.sameRarityRaisesBy)
		or type(combination.costs) ~= "table"
		or type(combination.maxResultRarity) ~= "string"
		or rarities[combination.maxResultRarity] == nil
	then
		return nil, "classes.json: combination ist ungültig"
	end
	local costs: { [string]: CombineCost } = {}
	for id, entry in combination.costs do
		if type(id) ~= "string" or rarities[id] == nil then
			return nil, "classes.json: combination.costs: unbekannte Seltenheit " .. tostring(id)
		end
		local cost, costError = readCost(id, entry)
		if cost == nil then
			return nil, costError
		end
		costs[id] = cost
	end

	local legendary = classesRaw.legendary
	if type(legendary) ~= "table" or not isPositive(legendary.maxPerPlayer) then
		return nil, "classes.json: legendary.maxPerPlayer fehlt"
	end

	local skillsRule = classesRaw.classSkills
	if
		type(skillsRule) ~= "table"
		or type(skillsRule.unlockRanks) ~= "table"
		or not isWhole(skillsRule.combinationInheritedUnlockRank)
	then
		return nil, "classes.json: classSkills ist ungültig"
	end
	local unlockRanks: { any } = skillsRule.unlockRanks

	local config: Config = {
		maxRank = maxRank,
		rarities = rarities,
		rarityOrder = rarityOrder,
		classes = {},
		recipes = {},
		recipeIds = {},
		sub = {
			passiveFactor = sub.passiveFactor,
			maxSkillsInSlots = sub.maxSkillsInSlots,
			kpFactor = sub.kpFactor,
		},
		split = { main = split.main, secondary = split.secondary },
		kp = {
			perKill = kp.perKill,
			killLevelWindow = kp.killLevelWindow,
			perTask = kp.perTask,
			perBoss = kp.perBoss,
		},
		teacher = { gold = acquisition.teacherFee.gold, minLevel = acquisition.teacherFee.minLevel },
		pathBaseRank = acquisition.pathBaseRank,
		pathPreviousRank = acquisition.pathPreviousRank,
		books = { qualityShare = qualityShare, allowedRarities = allowed },
		training = {
			sessionMinutes = training.sessionMinutes,
			sharePerSession = training.sharePerSession,
			halfEffectFromMinutes = training.halfEffectFromMinutes,
			maxSessionsPerStudentAndClassPerDay = training.maxSessionsPerStudentAndClassPerDay,
			teacherMaxStudentsPerDay = training.teacherMaxStudentsPerDay,
			epicTeacherDays = training.epicTeacherMaxStudentsPerDays.days,
			epicTeacherStudents = training.epicTeacherMaxStudentsPerDays.students,
			studentNeedsInputClassRank = training.studentNeedsInputClassRank,
			proximityStuds = training.proximityStuds,
			offerSeconds = training.offerSeconds,
		},
		combination = {
			requiredInputRank = combination.requiredInputRank,
			maxResultOrder = rarities[combination.maxResultRarity].order,
			sameRarityRaisesBy = combination.sameRarityRaisesBy,
			costs = costs,
		},
		legendary = { maxPerPlayer = legendary.maxPerPlayer },
	}

	-- Klassen
	local rawClasses: { [string]: any } = classesRaw.classes
	local function skillExists(skillId: any): boolean
		return type(skillId) == "string" and type(classSkillsRaw.skills[skillId]) == "table"
	end
	for id, entry in rawClasses do
		if type(id) ~= "string" or type(entry) ~= "table" or rarities[entry.rarity] == nil then
			return nil,
				string.format("classes.json: %s: Seltenheit fehlt oder unbekannt", tostring(id))
		end
		if type(entry.skills) ~= "table" or #entry.skills == 0 then
			return nil, string.format("classes.json: %s: skills fehlt", id)
		end
		for _, skillId in entry.skills do
			if not skillExists(skillId) then
				return nil,
					string.format(
						"classes.json: %s: Skill %s fehlt in classSkills.json",
						id,
						tostring(skillId)
					)
			end
		end
		local kind: ClassKind = "base"
		if entry.combination == true then
			kind = "combination"
		elseif entry.pathBase ~= nil then
			kind = "path"
		elseif entry.rarity == "legendary" then
			kind = "legendary"
		end

		local unlock: { [string]: number } = {}
		local function set(skillId: string, rank: number)
			local current = unlock[skillId]
			if current == nil or rank < current then
				unlock[skillId] = rank
			end
		end
		local ownSkills: { [string]: any } = if type(entry.ownSkills) == "table"
			then entry.ownSkills
			else {}
		if kind == "combination" then
			-- Alle Skills der Eingänge ab dem Eingangsrang, eigene Skills nach ownSkills (Rang 1 und 10).
			for _, skillId in entry.skills do
				set(skillId, skillsRule.combinationInheritedUnlockRank)
			end
			for rankKey, skillId in ownSkills do
				local rank = tonumber(rankKey)
				if
					rank == nil
					or not isWhole(rank)
					or rank < 1
					or rank > maxRank
					or not skillExists(skillId)
				then
					return nil, string.format("classes.json: %s: ownSkills ungültig", id)
				end
				unlock[skillId] = rank
			end
		else
			if #entry.skills ~= #unlockRanks then
				return nil,
					string.format(
						"classes.json: %s: braucht %d Skills (ein Skill je Rang)",
						id,
						#unlockRanks
					)
			end
			for index, skillId in entry.skills do
				local rank = unlockRanks[index]
				if not isWhole(rank) or rank < 1 or rank > maxRank then
					return nil, "classes.json: classSkills.unlockRanks ungültig"
				end
				set(skillId, rank)
			end
		end

		config.classes[id] = {
			id = id,
			rarity = entry.rarity,
			kind = kind,
			pathBase = if type(entry.pathBase) == "string" then entry.pathBase else nil,
			pathPrevious = if type(entry.pathPrevious) == "string" then entry.pathPrevious else nil,
			inputs = if kind == "combination" and type(entry.inputs) == "table"
				then { entry.inputs[1], entry.inputs[2] }
				else nil,
			skills = table.clone(entry.skills),
			unlockRank = unlock,
		}
	end

	-- Beziehungen zwischen Klassen
	for id, info in config.classes do
		if info.pathBase ~= nil and config.classes[info.pathBase] == nil then
			return nil, string.format("classes.json: %s: pathBase unbekannt", id)
		end
		if info.pathPrevious ~= nil and config.classes[info.pathPrevious] == nil then
			return nil, string.format("classes.json: %s: pathPrevious unbekannt", id)
		end
		if info.kind == "combination" then
			local inputs = info.inputs
			if
				inputs == nil
				or config.classes[inputs[1]] == nil
				or config.classes[inputs[2]] == nil
				or inputs[1] == inputs[2]
			then
				return nil, string.format("classes.json: %s: Eingänge ungültig", id)
			end
		end
	end

	-- Rezepte: Ergebnis, Eingänge und Seltenheit müssen zu den Kombinationsregeln passen.
	local recipes = classesRaw.recipes
	if type(recipes) ~= "table" or #recipes == 0 then
		return nil, "classes.json: recipes fehlt"
	end
	local resultsSeen: { [string]: boolean } = {}
	for _, recipe in recipes do
		if
			type(recipe) ~= "table"
			or type(recipe.id) ~= "string"
			or type(recipe.inputs) ~= "table"
			or #recipe.inputs ~= 2
			or type(recipe.result) ~= "string"
		then
			return nil, "classes.json: ein Rezept ist ungültig"
		end
		if config.recipes[recipe.id] ~= nil then
			return nil, "classes.json: Rezept doppelt: " .. recipe.id
		end
		local a = config.classes[recipe.inputs[1]]
		local b = config.classes[recipe.inputs[2]]
		local result = config.classes[recipe.result]
		if a == nil or b == nil or result == nil or a == b then
			return nil, string.format("classes.json: Rezept %s: Klasse unbekannt", recipe.id)
		end
		if result.kind ~= "combination" or result.inputs == nil then
			return nil,
				string.format(
					"classes.json: Rezept %s: Ergebnis ist keine Kombinationsklasse",
					recipe.id
				)
		end
		local same = (result.inputs[1] == a.id and result.inputs[2] == b.id)
			or (result.inputs[1] == b.id and result.inputs[2] == a.id)
		if not same or resultsSeen[result.id] then
			return nil,
				string.format(
					"classes.json: Rezept %s passt nicht zur Klasse %s",
					recipe.id,
					result.id
				)
		end
		resultsSeen[result.id] = true
		local expected = ClassCatalog.combinedRarity(config, a.rarity, b.rarity)
		if expected ~= result.rarity then
			return nil,
				string.format(
					"classes.json: Rezept %s: Seltenheit %s statt %s laut Kombinationsregel",
					recipe.id,
					result.rarity,
					tostring(expected)
				)
		end
		if costs[result.rarity] == nil then
			return nil, string.format("classes.json: combination.costs.%s fehlt", result.rarity)
		end
		config.recipes[recipe.id] = {
			id = recipe.id,
			inputs = { a.id, b.id },
			result = result.id,
		}
		table.insert(config.recipeIds, recipe.id)
	end
	table.sort(config.recipeIds)

	return config, nil
end

-- Klassenpunkte, die Rang `rank` voraussetzt: kpBase × (1 + 2 + … + (rank − 1)). Rang 1 = 0.
function ClassCatalog.kpForRank(config: Config, classId: string, rank: number): number
	local info = config.classes[classId]
	assert(info, "ClassCatalog: unbekannte Klasse " .. classId)
	local clamped = math.clamp(math.floor(rank), 1, config.maxRank)
	return config.rarities[info.rarity].kpBase * (clamped - 1) * clamped / 2
end

-- Klassenpunkte bis zur Meisterschaft (45 × kpBase bei Rang 10).
function ClassCatalog.masteryKp(config: Config, classId: string): number
	return ClassCatalog.kpForRank(config, classId, config.maxRank)
end

-- Rang zu einer Menge Klassenpunkte (1 bis Meisterschaft).
function ClassCatalog.rankForKp(config: Config, classId: string, kp: number): number
	local rank = 1
	while rank < config.maxRank and kp >= ClassCatalog.kpForRank(config, classId, rank + 1) do
		rank += 1
	end
	return rank
end

-- Rarity-Eintrag einer Klasse (nil bei unbekannter Klasse).
function ClassCatalog.rarityOf(config: Config, classId: any): Rarity?
	if type(classId) ~= "string" then
		return nil
	end
	local info = config.classes[classId]
	return if info then config.rarities[info.rarity] else nil
end

-- Sortierte Liste aller Klassen-Ids.
function ClassCatalog.classIds(config: Config): { string }
	local list: { string } = {}
	for id in config.classes do
		table.insert(list, id)
	end
	table.sort(list)
	return list
end

return ClassCatalog

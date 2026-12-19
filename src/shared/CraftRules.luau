--!strict
-- CraftRules: reine Regeln des Craftings (T-0029): Rezepte aus den Daten, Berufsstufen und -XP, Prüfung des
-- Herstellungsstarts, Qualitätsformel, Minispiel Taktschmieden (Zeigerlage, Zielzone, Wertung eines Schlags
-- samt Plausibilitätsprüfung) und der Tausch Zutaten -> Gegenstand im Inventar. Rein: keine Roblox-Dienste.
-- Daten: data/balance/crafting.json (Spec-Werte), craftingMvp.json (Annahmen), data/items/recipes.json.
-- Regeln: design/systems/crafting.md. Tests: tests/CraftRules.spec.luau. Sitzung: CraftSession.
-- Antwortcodes (checkStart): unknownRecipe, notKnown, levelTooLow, notEnough, badCatalyst, noSpace.

local InventoryRules = require(script.Parent.InventoryRules)
local ItemCatalog = require(script.Parent.ItemCatalog)

export type Progress = {
	level: number,
	xp: number,
	main: boolean,
}

-- profile.crafting (Profil v6)
export type Crafting = {
	professions: { [string]: Progress },
	recipes: { [string]: boolean }, -- gelernte Rezepte (zusätzlich zu den Startrezepten)
	calm: boolean, -- zuletzt gewählter Ruhiger Modus
}

export type Recipe = {
	id: string,
	family: string,
	slot: string,
	armorClass: string?,
	profession: string,
	minigame: string,
	tier: number,
	recipeLevel: number,
	itemLevel: number,
	minProfessionLevel: number,
	inputs: { [string]: number }, -- Stapel-Id -> Anzahl
}

export type Tier = {
	id: string,
	minE: number,
	factor: number,
}

export type Station = {
	id: string,
	profession: string,
	stationType: string,
	nameKey: string,
	position: { number },
}

export type StrikeConfig = {
	strikes: number,
	pendulumAt1: number,
	pendulumAt50: number,
	zoneAt1: number,
	zoneAt50: number,
	coreAt1: number,
	coreAt50: number,
	pointsCore: number,
	pointsZone: number,
	pointsNear: number,
	pointsMiss: number,
	nearMargin: number,
	roundSweeps: number,
	maxPressSlackMs: number,
	zoneMinGap: number,
}

export type Config = {
	professions: { string },
	professionSet: { [string]: boolean },
	maxLevel: number,
	maxMain: number,
	nonMainCap: number,
	xpPerRecipeLevel: number,
	xpHalvedFrom: number,
	xpZeroFrom: number,
	xpToNextPerLevel: number,
	minigameWeight: number,
	bonusMax: number,
	bonusFloor: number,
	catalystBonus: { [string]: number },
	calmScore: number,
	calmSeconds: number,
	calmToleranceSeconds: number,
	tiers: { Tier },
	legendaryMinE: number,
	legendaryMinScore: number,
	legendaryMainLevel: number,
	legendaryMinCatalyst: string,
	legendaryFallback: string,
	strike: StrikeConfig,
	reachStuds: number,
	minSecondsBetweenStarts: number,
	expireSeconds: number,
	maxInputsPerRound: number,
	minReactionMs: number,
	toleranceBase: number,
	tolerancePing: number,
	anomalyStreak: number,
	startProfessionLevel: number,
	startRecipeMinLevel: number,
	startRecipeLevelMax: number,
	maxRecipeLevel: number,
	recipes: { [string]: Recipe },
	recipeOrder: { string },
	stations: { [string]: Station },
}

export type Raw = {
	crafting: any,
	mvp: any,
	recipes: any,
}

-- Ergebnis der Qualitätsformel.
export type QualityInput = {
	minigameScore: number,
	professionLevel: number,
	recipeLevel: number,
	catalyst: string?, -- "I" | "II" | "III" | nil
	coreRecipe: boolean,
	isMain: boolean,
}

export type QualityResult = {
	e: number,
	bonus: number,
	catalystBonus: number,
	tier: string,
	factor: number,
}

-- Eingabe eines Schlags (Zeitangaben vom Client, Serverzeit vom Server).
export type StrikeInput = {
	pressMs: number?, -- Zeitpunkt der ersten Eingabe relativ zum Schlagbeginn; nil = keine Eingabe
	pressCount: number,
	serverElapsed: number, -- Sekunden seit dem Versand der letzten Antwort (Serveruhr)
	ping: number, -- Sekunden (einfach)
}

export type StrikeJudgement = {
	points: number,
	hit: string, -- "core" | "zone" | "near" | "miss"
	plausible: boolean,
	reason: string?, -- tooManyInputs, range, tooFast, timing
	position: number?, -- Zeigerlage beim Druck (0..1)
}

local CraftRules = {}

local CATALYST_RANK: { [string]: number } = { I = 1, II = 2, III = 3 }
local MILLISECONDS = 1000
local PENDULUM_BACK_AND_FORTH = 2
local FIRST_LEVEL = 1
local ARMOR_CLASS_TAG = "armorClass"

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function isWhole(value: any): boolean
	return isNumber(value) and value % 1 == 0
end

local function fail(message: string): (nil, string)
	return nil, message
end

-- Laden ---------------------------------------------------------------------------------------------------

local function loadStrike(crafting: any, mvp: any): StrikeConfig?
	local tk = crafting.minigames and crafting.minigames.taktschmieden
	local extra = mvp.taktschmieden
	if type(tk) ~= "table" or type(extra) ~= "table" then
		return nil
	end
	local pend, zone, core, points = tk.pendulumSeconds, tk.zoneWidth, tk.coreWidth, tk.points
	if
		type(pend) ~= "table"
		or type(zone) ~= "table"
		or type(core) ~= "table"
		or type(points) ~= "table"
		or not isWhole(tk.strikes)
		or not isNumber(pend.atRecipeLevel1)
		or not isNumber(pend.atRecipeLevel50)
		or not isNumber(zone.atRecipeLevel1)
		or not isNumber(zone.atRecipeLevel50)
		or not isNumber(core.atRecipeLevel1)
		or not isNumber(core.atRecipeLevel50)
		or not isNumber(points.core)
		or not isNumber(points.zone)
		or not isNumber(points.near)
		or not isNumber(points.miss)
		or not isNumber(tk.nearMarginOfBar)
		or not isNumber(extra.roundSweeps)
		or not isNumber(extra.maxPressSlackMilliseconds)
		or not isNumber(extra.zoneMinGapOfBar)
	then
		return nil
	end
	return {
		strikes = tk.strikes,
		pendulumAt1 = pend.atRecipeLevel1,
		pendulumAt50 = pend.atRecipeLevel50,
		zoneAt1 = zone.atRecipeLevel1,
		zoneAt50 = zone.atRecipeLevel50,
		coreAt1 = core.atRecipeLevel1,
		coreAt50 = core.atRecipeLevel50,
		pointsCore = points.core,
		pointsZone = points.zone,
		pointsNear = points.near,
		pointsMiss = points.miss,
		nearMargin = tk.nearMarginOfBar,
		roundSweeps = extra.roundSweeps,
		maxPressSlackMs = extra.maxPressSlackMilliseconds,
		zoneMinGap = extra.zoneMinGapOfBar,
	}
end

-- Erzeugt aus recipes.json (Familien x Stufen x Versätze) die Rezepte der MVP-Berufe.
local function buildRecipes(
	raw: Raw,
	items: ItemCatalog.Config,
	professionSet: { [string]: boolean },
	startMax: number,
	startMinLevel: number
): ({ [string]: Recipe }, { string }, string?)
	local scheme = raw.recipes.scheme
	local families = raw.recipes.families
	local recipes: { [string]: Recipe } = {}
	local order: { string } = {}
	local familyNames: { string } = {}
	for name in families do
		table.insert(familyNames, name)
	end
	table.sort(familyNames)
	for _, familyName in familyNames do
		local family = families[familyName]
		if
			type(family) == "table"
			and professionSet[family.profession]
			and family.minigame == "taktschmieden"
		then
			if type(family.inputs) ~= "table" or items.slots[family.slot] == nil then
				return recipes, order, "recipes.json: Familie " .. familyName .. " ungültig"
			end
			for tier = 1, scheme.tiers do
				for offsetIndex, offset in scheme.offsetsInTier do
					local level = scheme.recipeLevelPerTier * (tier - 1) + offset
					local inputs: { [string]: number } = {}
					for part, count in family.inputs do
						local stackId = ItemCatalog.stackId("mid", part, tier)
						if ItemCatalog.info(items, stackId) == nil or not isWhole(count) then
							return recipes,
								order,
								"recipes.json: Zutat " .. tostring(part) .. " in " .. familyName
						end
						inputs[stackId] = count
					end
					local id = string.format("%s.t%d.%d", familyName, tier, offsetIndex)
					recipes[id] = {
						id = id,
						family = familyName,
						slot = family.slot,
						armorClass = family[ARMOR_CLASS_TAG],
						profession = family.profession,
						minigame = family.minigame,
						tier = tier,
						recipeLevel = level,
						itemLevel = scheme.itemLevelPerRecipeLevel * level,
						minProfessionLevel = if level <= startMax then startMinLevel else level,
						inputs = inputs,
					}
					table.insert(order, id)
				end
			end
		end
	end
	table.sort(order, function(a: string, b: string): boolean
		local ra, rb = recipes[a], recipes[b]
		if ra.profession ~= rb.profession then
			return ra.profession < rb.profession
		end
		if ra.recipeLevel ~= rb.recipeLevel then
			return ra.recipeLevel < rb.recipeLevel
		end
		return a < b
	end)
	return recipes, order, nil
end

-- Lädt und prüft die Daten. Fehler: (nil, Meldung).
function CraftRules.load(raw: Raw, items: ItemCatalog.Config): (Config?, string?)
	local crafting, mvp = raw.crafting, raw.mvp
	if type(crafting) ~= "table" or type(mvp) ~= "table" or type(raw.recipes) ~= "table" then
		return fail("CraftRules: eine Datendatei fehlt")
	end
	local rules, quality, session = crafting.professionRules, crafting.quality, crafting.session
	if
		type(rules) ~= "table"
		or type(quality) ~= "table"
		or type(session) ~= "table"
		or type(quality.formula) ~= "table"
		or type(quality.catalystBonus) ~= "table"
		or type(quality.calmMode) ~= "table"
		or type(quality.tiers) ~= "table"
		or type(quality.legendaryRequires) ~= "table"
		or type(session.roundTimeTolerance) ~= "table"
	then
		return fail("crafting.json: professionRules, quality oder session ungültig")
	end
	local legendary = quality.legendaryRequires
	local tolerance = session.roundTimeTolerance
	local numbers = table.pack(
		rules.maxLevel,
		rules.maxMainProfessions,
		rules.nonMainLevelCap,
		rules.xpPerCraftPerRecipeLevel,
		rules.xpHalvedFromLevelsAbove,
		rules.xpZeroFromLevelsAbove,
		rules.xpToNextLevelPerLevel,
		quality.formula.minigameWeight,
		quality.formula.professionBonusMax,
		quality.calmMode.minigameScore,
		quality.calmMode.durationSeconds,
		legendary.minE,
		legendary.minMinigameScore,
		legendary.mainProfessionLevel,
		session.stationReachStuds,
		session.minSecondsBetweenStarts,
		session.expireSeconds,
		session.maxInputsPerRound,
		session.minReactionMilliseconds,
		session.anomalyStreakStrikesInCore,
		tolerance.baseSeconds,
		tolerance.pingMultiplier
	)
	for index = 1, numbers.n do
		local value = numbers[index]
		if not isNumber(value) then
			return fail("crafting.json: eine Zahl in professionRules, quality oder session fehlt")
		end
	end
	local catalystBonus: { [string]: number } = {}
	for key, bonus in quality.catalystBonus do
		if not isNumber(bonus) then
			return fail("crafting.json: quality.catalystBonus ungültig")
		end
		catalystBonus[key] = bonus
	end
	local minCatalyst = legendary.minCatalystTier
	if
		CATALYST_RANK[minCatalyst] == nil
		or type(legendary.fallbackWithoutCoreRecipe) ~= "string"
	then
		return fail("crafting.json: quality.legendaryRequires ungültig")
	end
	local tiers: { Tier } = {}
	for _, entry in quality.tiers do
		if type(entry) ~= "table" or type(entry.id) ~= "string" or not isNumber(entry.minE) then
			return fail("crafting.json: quality.tiers ungültig")
		end
		table.insert(tiers, { id = entry.id, minE = entry.minE, factor = entry.factor })
	end
	table.sort(tiers, function(a: Tier, b: Tier): boolean
		return a.minE < b.minE
	end)
	if #tiers == 0 or items.qualityFactor[legendary.fallbackWithoutCoreRecipe] == nil then
		return fail("crafting.json: Qualitätsstufen fehlen")
	end

	local strike = loadStrike(crafting, mvp)
	if strike == nil then
		return fail("crafting.json/craftingMvp.json: taktschmieden ungültig")
	end

	local start, calm = mvp.start, mvp.calm
	if
		type(mvp.professions) ~= "table"
		or type(start) ~= "table"
		or type(calm) ~= "table"
		or not isNumber(start.professionLevel)
		or not isNumber(start.startRecipeMinProfessionLevel)
		or not isNumber(start.bonusFloor)
		or not isNumber(calm.finishToleranceSeconds)
		or type(mvp.stations) ~= "table"
	then
		return fail("craftingMvp.json: professions, start, calm oder stations ungültig")
	end
	local professions: { string } = {}
	local professionSet: { [string]: boolean } = {}
	for _, id in mvp.professions do
		if type(id) ~= "string" or type(crafting.professions[id]) ~= "table" then
			return fail("craftingMvp.json: unbekannter Beruf " .. tostring(id))
		end
		table.insert(professions, id)
		professionSet[id] = true
	end

	local scheme = raw.recipes.scheme
	local learn = raw.recipes.learn
	if
		type(scheme) ~= "table"
		or type(scheme.offsetsInTier) ~= "table"
		or not isNumber(scheme.tiers)
		or not isNumber(scheme.recipeLevelPerTier)
		or not isNumber(scheme.itemLevelPerRecipeLevel)
		or not isNumber(scheme.maxRecipeLevel)
		or type(raw.recipes.families) ~= "table"
		or type(learn) ~= "table"
		or not isNumber(learn.startKnownRecipeLevelMax)
	then
		return fail("recipes.json: scheme, families oder learn ungültig")
	end
	local recipes, order, recipeError = buildRecipes(
		raw,
		items,
		professionSet,
		learn.startKnownRecipeLevelMax,
		start.startRecipeMinProfessionLevel
	)
	if recipeError then
		return fail(recipeError)
	end
	for _, id in order do
		local recipe = recipes[id]
		if recipe.recipeLevel > rules.maxLevel or recipe.itemLevel > items.itemLevelMax then
			return fail("recipes.json: Rezept " .. id .. " außerhalb der Stufen")
		end
	end

	local stations: { [string]: Station } = {}
	for id, def in mvp.stations do
		if
			type(def) ~= "table"
			or not professionSet[def.profession]
			or type(def.stationType) ~= "string"
			or type(def.nameKey) ~= "string"
			or type(def.position) ~= "table"
			or #def.position ~= 3
		then
			return fail("craftingMvp.json: Station " .. tostring(id) .. " ungültig")
		end
		stations[id] = {
			id = id,
			profession = def.profession,
			stationType = def.stationType,
			nameKey = def.nameKey,
			position = { def.position[1], def.position[2], def.position[3] },
		}
	end

	return {
		professions = professions,
		professionSet = professionSet,
		maxLevel = rules.maxLevel,
		maxMain = rules.maxMainProfessions,
		nonMainCap = rules.nonMainLevelCap,
		xpPerRecipeLevel = rules.xpPerCraftPerRecipeLevel,
		xpHalvedFrom = rules.xpHalvedFromLevelsAbove,
		xpZeroFrom = rules.xpZeroFromLevelsAbove,
		xpToNextPerLevel = rules.xpToNextLevelPerLevel,
		minigameWeight = quality.formula.minigameWeight,
		bonusMax = quality.formula.professionBonusMax,
		bonusFloor = start.bonusFloor,
		catalystBonus = catalystBonus,
		calmScore = quality.calmMode.minigameScore,
		calmSeconds = quality.calmMode.durationSeconds,
		calmToleranceSeconds = calm.finishToleranceSeconds,
		tiers = tiers,
		legendaryMinE = legendary.minE,
		legendaryMinScore = legendary.minMinigameScore,
		legendaryMainLevel = legendary.mainProfessionLevel,
		legendaryMinCatalyst = minCatalyst,
		legendaryFallback = legendary.fallbackWithoutCoreRecipe,
		strike = strike,
		reachStuds = session.stationReachStuds,
		minSecondsBetweenStarts = session.minSecondsBetweenStarts,
		expireSeconds = session.expireSeconds,
		maxInputsPerRound = session.maxInputsPerRound,
		minReactionMs = session.minReactionMilliseconds,
		toleranceBase = tolerance.baseSeconds,
		tolerancePing = tolerance.pingMultiplier,
		anomalyStreak = session.anomalyStreakStrikesInCore,
		startProfessionLevel = start.professionLevel,
		startRecipeMinLevel = start.startRecipeMinProfessionLevel,
		startRecipeLevelMax = learn.startKnownRecipeLevelMax,
		maxRecipeLevel = scheme.maxRecipeLevel,
		recipes = recipes,
		recipeOrder = order,
		stations = stations,
	},
		nil
end

-- Berufe und XP -------------------------------------------------------------------------------------------

-- profile.crafting mit Standardwerten (Referenzen auf vorhandene Tabellen, fehlende Teile leer).
function CraftRules.fromProfile(data: any): Crafting
	local crafting = if type(data) == "table" then data.crafting else nil
	if type(crafting) ~= "table" then
		return { professions = {}, recipes = {}, calm = false }
	end
	return {
		professions = if type(crafting.professions) == "table" then crafting.professions else {},
		recipes = if type(crafting.recipes) == "table" then crafting.recipes else {},
		calm = crafting.calm == true,
	}
end

function CraftRules.levelCap(config: Config, main: boolean): number
	return if main then config.maxLevel else config.nonMainCap
end

-- XP bis zur nächsten Stufe (s -> s + 1: 100 × s).
function CraftRules.xpToNext(config: Config, level: number): number
	return config.xpToNextPerLevel * level
end

local function countMain(crafting: Crafting): number
	local count = 0
	for _, progress in crafting.professions do
		if progress.main then
			count += 1
		end
	end
	return count
end

-- Stand eines Berufs: vorhandener Eintrag oder ein neuer Anfänger (main, wenn noch ein Hauptberuf frei ist).
function CraftRules.progressOf(config: Config, crafting: Crafting, professionId: string): Progress
	local existing = crafting.professions[professionId]
	if existing ~= nil then
		return existing
	end
	return {
		level = config.startProfessionLevel,
		xp = 0,
		main = countMain(crafting) < config.maxMain,
	}
end

-- Berufs-XP je Herstellung: 10 × Rezeptstufe, halbiert ab 10 Stufen über dem Rezept, 0 ab 20.
function CraftRules.craftXp(config: Config, recipeLevel: number, professionLevel: number): number
	local base = config.xpPerRecipeLevel * recipeLevel
	local above = professionLevel - recipeLevel
	if above >= config.xpZeroFrom then
		return 0
	elseif above >= config.xpHalvedFrom then
		return math.floor(base / 2)
	end
	return base
end

-- Schreibt XP gut. Rückgabe: (neuer Stand, gewonnene Stufen). Auf der Obergrenze verfällt XP.
function CraftRules.addXp(config: Config, progress: Progress, amount: number): (Progress, number)
	local level, xp = progress.level, progress.xp + math.max(0, amount)
	local cap = CraftRules.levelCap(config, progress.main)
	local gained = 0
	while level < cap and xp >= CraftRules.xpToNext(config, level) do
		xp -= CraftRules.xpToNext(config, level)
		level += 1
		gained += 1
	end
	if level >= cap then
		xp = 0
	end
	return { level = level, xp = xp, main = progress.main }, gained
end

-- Rezepte -------------------------------------------------------------------------------------------------

function CraftRules.isKnown(config: Config, crafting: Crafting, recipe: Recipe): boolean
	return recipe.recipeLevel <= config.startRecipeLevelMax or crafting.recipes[recipe.id] == true
end

-- Rezepte eines Berufs in Anzeigereihenfolge (Rezeptstufe aufsteigend).
function CraftRules.recipesOf(config: Config, professionId: string): { Recipe }
	local list: { Recipe } = {}
	for _, id in config.recipeOrder do
		local recipe = config.recipes[id]
		if recipe.profession == professionId then
			table.insert(list, recipe)
		end
	end
	return list
end

-- Rang eines Katalysators ("I" 1 … "III" 3); nil bei unbekanntem Schlüssel.
function CraftRules.catalystRank(key: string): number?
	return CATALYST_RANK[key]
end

-- Katalysator-Schlüssel ("I" | "II" | "III") eines Stapels, nil wenn kein Katalysator.
function CraftRules.catalystKey(items: ItemCatalog.Config, stackId: string): string?
	local info = ItemCatalog.info(items, stackId)
	if info == nil or info.kind ~= "catalyst" or CATALYST_RANK[info.a] == nil then
		return nil
	end
	return info.a
end

-- Tausch Zutaten -> Gegenstand ----------------------------------------------------------------------------

-- Entfernt Zutaten (und Katalysator) und fügt das Einzelstück ein, alles in einem neuen State.
-- Rückgabe: (State, "ok", Instanz-Id) oder (nil, Code, nil).
function CraftRules.settle(
	items: ItemCatalog.Config,
	state: InventoryRules.State,
	recipe: Recipe,
	catalystId: string?,
	product: ItemCatalog.Instance
): (InventoryRules.State?, string, string?)
	local current = state
	local ids: { string } = {}
	for stackId in recipe.inputs do
		table.insert(ids, stackId)
	end
	table.sort(ids)
	for _, stackId in ids do
		local result, code = InventoryRules.removeStack(current, stackId, recipe.inputs[stackId])
		if result == nil then
			return nil, if code == "notEnough" then "notEnough" else code, nil
		end
		current = result
	end
	if catalystId ~= nil then
		local result = InventoryRules.removeStack(current, catalystId, 1)
		if result == nil then
			return nil, "notEnough", nil
		end
		current = result
	end
	local added, code, id = InventoryRules.addItem(items, current, product)
	if added == nil then
		return nil, code, nil
	end
	return added, "ok", id
end

-- Neuer Gegenstand des Rezepts in der Qualität qualityId.
function CraftRules.product(
	items: ItemCatalog.Config,
	recipe: Recipe,
	qualityId: string
): (ItemCatalog.Instance?, string?)
	return ItemCatalog.newEquipment(
		items,
		recipe.slot,
		recipe.itemLevel,
		recipe.armorClass,
		qualityId
	)
end

-- Prüft den Start: Rezept bekannt, Berufsstufe, Zutaten, Katalysator, Platz für das Ergebnis.
-- Rückgabe: (Rezept, "ok") oder (nil, Code).
function CraftRules.checkStart(
	config: Config,
	items: ItemCatalog.Config,
	crafting: Crafting,
	state: InventoryRules.State,
	recipeId: string,
	catalystId: string?
): (Recipe?, string)
	local recipe = config.recipes[recipeId]
	if recipe == nil then
		return nil, "unknownRecipe"
	end
	if not CraftRules.isKnown(config, crafting, recipe) then
		return nil, "notKnown"
	end
	local progress = CraftRules.progressOf(config, crafting, recipe.profession)
	if progress.level < recipe.minProfessionLevel then
		return nil, "levelTooLow"
	end
	if catalystId ~= nil and CraftRules.catalystKey(items, catalystId) == nil then
		return nil, "badCatalyst"
	end
	local sample, sampleError = CraftRules.product(items, recipe, items.defaultQuality)
	if sample == nil then
		return nil, sampleError or "unknownRecipe"
	end
	local settled, code = CraftRules.settle(items, state, recipe, catalystId, sample)
	if settled == nil then
		return nil, code
	end
	return recipe, "ok"
end

-- Qualität ----------------------------------------------------------------------------------------------

-- E = 0,8 × M + B + K; Stufe nach Tabelle. Legendär nur bei allen Bedingungen, sonst Episch.
function CraftRules.quality(config: Config, input: QualityInput): QualityResult
	local bonus =
		math.clamp(input.professionLevel - input.recipeLevel, config.bonusFloor, config.bonusMax)
	local catalystBonus = if input.catalyst then config.catalystBonus[input.catalyst] or 0 else 0
	local e = config.minigameWeight * input.minigameScore + bonus + catalystBonus

	local legendaryAllowed = e >= config.legendaryMinE
		and input.minigameScore >= config.legendaryMinScore
		and input.isMain
		and input.professionLevel >= config.legendaryMainLevel
		and input.catalyst ~= nil
		and (CATALYST_RANK[input.catalyst] or 0) >= (CATALYST_RANK[config.legendaryMinCatalyst] or math.huge)
		and input.coreRecipe

	local chosen = config.tiers[1]
	for _, tier in config.tiers do
		if e >= tier.minE then
			chosen = tier
		end
	end
	if chosen.minE >= config.legendaryMinE and not legendaryAllowed then
		for _, tier in config.tiers do
			if tier.id == config.legendaryFallback then
				chosen = tier
			end
		end
	end
	return {
		e = e,
		bonus = bonus,
		catalystBonus = catalystBonus,
		tier = chosen.id,
		factor = chosen.factor,
	}
end

-- Minispiel Taktschmieden -------------------------------------------------------------------------------

-- Linear zwischen Rezeptstufe 1 und 50.
function CraftRules.lerpLevel(
	config: Config,
	at1: number,
	at50: number,
	recipeLevel: number
): number
	local span = config.maxRecipeLevel - FIRST_LEVEL
	local t = math.clamp((recipeLevel - FIRST_LEVEL) / span, 0, 1)
	return at1 + (at50 - at1) * t
end

export type StrikeParams = {
	strikes: number,
	pendulumSeconds: number, -- Zeit für einen Weg
	zoneWidth: number, -- Anteil der Balkenbreite
	coreWidth: number,
	nearMargin: number,
	roundSeconds: number, -- Länge eines Schlags ohne Eingabe
}

function CraftRules.strikeParams(config: Config, recipeLevel: number): StrikeParams
	local s = config.strike
	local pendulum = CraftRules.lerpLevel(config, s.pendulumAt1, s.pendulumAt50, recipeLevel)
	return {
		strikes = s.strikes,
		pendulumSeconds = pendulum,
		zoneWidth = CraftRules.lerpLevel(config, s.zoneAt1, s.zoneAt50, recipeLevel),
		coreWidth = CraftRules.lerpLevel(config, s.coreAt1, s.coreAt50, recipeLevel),
		nearMargin = s.nearMargin,
		roundSeconds = pendulum * s.roundSweeps,
	}
end

-- Lage des Zeigers (0 links bis 1 rechts) nach t Sekunden: hin und her mit gleichmäßiger Geschwindigkeit.
function CraftRules.pointerPosition(pendulumSeconds: number, t: number): number
	local phase = (math.max(0, t) / pendulumSeconds) % PENDULUM_BACK_AND_FORTH
	if phase <= 1 then
		return phase
	end
	return PENDULUM_BACK_AND_FORTH - phase
end

-- Mitte der Zielzone im Schlag round (1-basiert), bestimmt durch Seed. Die Zone liegt ganz im Balken und
-- weicht von der Lage des vorigen Schlags um mindestens zoneMinGap ab (wenn der Platz reicht).
function CraftRules.zoneCenter(
	config: Config,
	seed: number,
	round: number,
	zoneWidth: number
): number
	local low, high = zoneWidth / 2, 1 - zoneWidth / 2
	local previous: number? = nil
	if round > 1 then
		previous = CraftRules.zoneCenter(config, seed, round - 1, zoneWidth)
	end
	local random = Random.new(seed * 7919 + round)
	if previous == nil then
		return random:NextNumber(low, high)
	end
	-- Erlaubt sind die Teilstücke links und rechts der vorigen Zone, mindestens zoneMinGap entfernt.
	local gap = config.strike.zoneMinGap
	local leftLength = math.max(0, previous - gap - low)
	local rightLength = math.max(0, high - previous - gap)
	if leftLength + rightLength <= 0 then
		return random:NextNumber(low, high)
	end
	local pick = random:NextNumber(0, leftLength + rightLength)
	if pick < leftLength then
		return low + pick
	end
	return previous + gap + (pick - leftLength)
end

-- Wertung nach Zeigerlage: "core", "zone", "near" (bis nearMargin neben der Zone) oder "miss".
function CraftRules.scoreHit(
	config: Config,
	params: StrikeParams,
	zoneCenterPos: number,
	position: number
): (number, string)
	local s = config.strike
	local d = math.abs(position - zoneCenterPos)
	if d <= params.coreWidth / 2 then
		return s.pointsCore, "core"
	elseif d <= params.zoneWidth / 2 then
		return s.pointsZone, "zone"
	elseif d <= params.zoneWidth / 2 + params.nearMargin then
		return s.pointsNear, "near"
	end
	return s.pointsMiss, "miss"
end

-- Bewertet einen Schlag mit Plausibilitätsprüfung (Spec „Ablauf und Prüfung gegen Schummeln“):
--   tooManyInputs (mehr Eingaben als erlaubt), range (Zeitpunkt außerhalb des Schlags), tooFast (unter
--   minReaction), timing (gemeldete Dauer passt nicht zur Serverzeit, Toleranz base + 2 × Ping).
-- Unplausibel oder zu schnell: 0 Punkte, "miss".
function CraftRules.judgeStrike(
	config: Config,
	params: StrikeParams,
	zoneCenterPos: number,
	input: StrikeInput
): StrikeJudgement
	local miss = config.strike.pointsMiss
	local function reject(reason: string): StrikeJudgement
		return { points = miss, hit = "miss", plausible = false, reason = reason }
	end
	if input.pressCount > config.maxInputsPerRound or input.pressCount < 0 then
		return reject("tooManyInputs")
	end
	local press = input.pressMs
	if press ~= nil then
		local limit = params.roundSeconds * MILLISECONDS + config.strike.maxPressSlackMs
		if not isNumber(press) or press < 0 or press > limit then
			return reject("range")
		end
	end
	local claimedSeconds = if press ~= nil then press / MILLISECONDS else params.roundSeconds
	local tolerance = config.toleranceBase + config.tolerancePing * math.max(0, input.ping)
	if math.abs(input.serverElapsed - claimedSeconds) > tolerance then
		return reject("timing")
	end
	if press == nil then
		return { points = miss, hit = "miss", plausible = true }
	end
	if press < config.minReactionMs then
		return reject("tooFast")
	end
	local position = CraftRules.pointerPosition(params.pendulumSeconds, press / MILLISECONDS)
	local points, hit = CraftRules.scoreHit(config, params, zoneCenterPos, position)
	return { points = points, hit = hit, plausible = true, position = position }
end

return CraftRules

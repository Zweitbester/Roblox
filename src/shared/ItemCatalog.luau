--!strict
-- ItemCatalog: lädt und prüft die Gegenstandsdaten (data/items/*.json, data/balance/market.json,
-- inventory.json, crafting.json) und beschreibt jeden Gegenstand: Stapel-Id, Stapelgröße, Grundwert (T-0030).
-- Rein: keine Roblox-Dienste. Ein Fehler beim Laden bricht den Serverstart ab. Tests: tests/ItemCatalog.spec.luau.
-- Regeln: design/systems/items.md (Plätze, Stapel, Qualität), market.md (Grundwert).
--
-- Stapelware (profile.stacks[stackId] = Anzahl). Stapel-Ids:
--   raw.<linie>.<stufe>            Rohstoff          z. B. raw.herb.1
--   mid.<teil>.<stufe>             Zwischenprodukt   z. B. mid.bar.3
--   potion|oil|catalyst|ammo.<id>.<stufe>            z. B. potion.healSmall.1
--   book.class.<klasse>#<qualität> bzw. book.skill.<skill>#<qualität>
--   core.<id>                      Kerne (Einklangsstein …), ohne Grundwert
-- Einzelstücke (profile.items, profile.equipment): Tabellen vom Typ Instance (Ausrüstung, Werkzeug, Unikat).

export type Kind = "raw" | "mid" | "potion" | "oil" | "catalyst" | "ammo" | "book" | "core"

export type StackInfo = {
	id: string,
	kind: Kind,
	a: string, -- Linie, Teil, Mittel-Id, "class"/"skill" (Buch) oder Kern-Id
	b: string?, -- Klassen- bzw. Skill-Id beim Buch
	tier: number?, -- Stufe 1 bis 10 (nicht bei Buch und Kern)
	quality: string?, -- nur Buch
	stackSize: number,
	unitValue: number?, -- Grundwert je Stück in Gold (Gleitkomma); nil = noch ohne Wert (nicht verkäuflich)
}

export type InstanceKind = "equipment" | "tool" | "unique"

export type Instance = {
	id: string?, -- "i<Nummer>", vergibt InventoryRules beim Einfügen
	kind: InstanceKind,
	slot: string, -- Ausrüstungsplatz (equipment.json slots), bei Werkzeug "tool"
	itemLevel: number,
	quality: string,
	armorClass: string?, -- nur Rüstung
	toolId: string?, -- nur Werkzeug
	tier: number?, -- nur Werkzeug
	templateId: string?, -- nur Unikat (uniques.json)
	uid: string?, -- nur Unikat (Registry)
	minLevel: number?, -- nur Unikat: Mindest-Charakterstufe
	durability: number,
	gathers: number?, -- nur Werkzeug: Sammelvorgänge seit dem letzten Haltbarkeitsverlust (T-0036)
}

export type SlotDef = {
	group: string,
	equip: string, -- mainHand, offHand, head, chest, legs, hands, feet, ring, neck
	hands: number?,
	valueFactor: number,
	maxEquipped: number?,
}

export type UniqueTemplate = {
	slot: string,
	itemLevel: number,
	minCharacterLevel: number,
	qualityTier: string,
}

export type Config = {
	slots: { [string]: SlotDef },
	qualityFactor: { [string]: number },
	itemBase: number,
	itemGrowth: number,
	qualityExponent: number,
	rawBase: number,
	rawGrowth: number,
	rawExponentPerTheme: number,
	rawExponentOffset: number,
	midMultiplier: number,
	tierMin: number,
	tierMax: number,
	lines: { [string]: string }, -- [linie] = Zwischenprodukt
	partToLine: { [string]: string },
	potionFactor: { [string]: number },
	oilFactor: { [string]: number },
	catalystFactor: { [string]: number },
	ammoFactor: { [string]: number }, -- je Stück
	ammoBundle: { [string]: number },
	toolIds: { [string]: boolean },
	toolValueFactor: number,
	toolRecipeLevelPerTier: number,
	toolRecipeOffset: number,
	itemLevelPerRecipeLevel: number,
	uniques: { [string]: UniqueTemplate },
	stackSizes: { [string]: number }, -- je Kategorie
	kindCategory: { [string]: string },
	coreIds: { [string]: boolean },
	inventorySlots: number,
	equipKeys: { string },
	ringKeys: { string },
	armorRank: { [string]: number }, -- cloth 1 … heavy 4
	levelPerItemLevel: number,
	durabilityMax: number,
	defaultQuality: string,
	itemLevelMin: number,
	itemLevelMax: number,
	maxGold: number,
	maxAmountPerRequest: number,
}

export type Raw = {
	equipment: any,
	materials: any,
	consumables: any,
	recipes: any,
	uniques: any,
	market: any,
	crafting: any,
	inventory: any,
}

local ItemCatalog = {}

local STACK_SEPARATOR = "."
local QUALITY_SEPARATOR = "#"
local CONSUMABLE_LEVEL_PER_TIER = 10 -- Stufe eines Verbrauchsguts: 10 × Thema − 5 (items.md)
local CONSUMABLE_LEVEL_OFFSET = -5
local INSTANCE_ID_PREFIX = "i"
local MAX_ID_LENGTH = 64

local function fail(message: string): (nil, string)
	return nil, message
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function isWhole(value: any): boolean
	return isNumber(value) and value % 1 == 0
end

local function factorTable(source: any, field: string): { [string]: number }?
	if type(source) ~= "table" then
		return nil
	end
	local result: { [string]: number } = {}
	for id, entry in source do
		if type(entry) ~= "table" or not isNumber(entry[field]) then
			return nil
		end
		result[id] = entry[field]
	end
	return result
end

-- Lädt und prüft alle Daten. Fehler: (nil, Meldung mit Datei und Eintrag).
function ItemCatalog.load(raw: Raw): (Config?, string?)
	local equipment, materials, consumables = raw.equipment, raw.materials, raw.consumables
	local market, crafting, inventory = raw.market, raw.crafting, raw.inventory
	if
		type(equipment) ~= "table"
		or type(materials) ~= "table"
		or type(consumables) ~= "table"
		or type(market) ~= "table"
		or type(crafting) ~= "table"
		or type(inventory) ~= "table"
		or type(raw.recipes) ~= "table"
		or type(raw.uniques) ~= "table"
	then
		return fail("ItemCatalog: eine Datendatei fehlt")
	end

	local slots: { [string]: SlotDef } = {}
	if type(equipment.slots) ~= "table" then
		return fail("equipment.json: slots fehlt")
	end
	for id, def in equipment.slots do
		if
			type(def) ~= "table"
			or type(def.group) ~= "string"
			or type(def.equip) ~= "string"
			or not isNumber(def.valueFactor)
		then
			return fail(string.format("equipment.json: slots.%s ungültig", tostring(id)))
		end
		slots[id] = {
			group = def.group,
			equip = def.equip,
			hands = def.hands,
			valueFactor = def.valueFactor,
			maxEquipped = def.maxEquipped,
		}
	end

	local qualityFactor: { [string]: number } = {}
	local tiers = if type(crafting.quality) == "table" then crafting.quality.tiers else nil
	if type(tiers) ~= "table" then
		return fail("crafting.json: quality.tiers fehlt")
	end
	for _, tier in tiers do
		if type(tier) ~= "table" or type(tier.id) ~= "string" or not isNumber(tier.factor) then
			return fail("crafting.json: quality.tiers ungültig")
		end
		qualityFactor[tier.id] = tier.factor
	end

	local itemValue = if type(market.values) == "table" then market.values.item else nil
	local rawValue = if type(market.values) == "table" then market.values.rawMaterial else nil
	if
		type(itemValue) ~= "table"
		or not isNumber(itemValue.base)
		or not isNumber(itemValue.growth)
		or not isNumber(itemValue.qualityFactorExponent)
		or type(rawValue) ~= "table"
		or not isNumber(rawValue.base)
		or not isNumber(rawValue.growth)
		or not isNumber(rawValue.exponentPerTheme)
		or not isNumber(rawValue.exponentOffset)
	then
		return fail("market.json: values.item oder values.rawMaterial ungültig")
	end

	local processing = materials.processing
	local tierRange = materials.tiers
	if
		type(processing) ~= "table"
		or not isNumber(processing.intermediateValueMultiplier)
		or type(tierRange) ~= "table"
		or not isWhole(tierRange.min)
		or not isWhole(tierRange.max)
		or type(materials.lines) ~= "table"
	then
		return fail("materials.json: processing, tiers oder lines ungültig")
	end
	local lines: { [string]: string } = {}
	local partToLine: { [string]: string } = {}
	for line, def in materials.lines do
		if type(def) ~= "table" or type(def.intermediate) ~= "string" then
			return fail(string.format("materials.json: lines.%s ungültig", tostring(line)))
		end
		lines[line] = def.intermediate
		partToLine[def.intermediate] = line
	end

	local potionFactor = factorTable(consumables.potions, "valueFactor")
	local oilFactor = factorTable(consumables.oils, "valueFactor")
	local catalystFactor = factorTable(consumables.catalysts, "valueFactor")
	if potionFactor == nil or oilFactor == nil or catalystFactor == nil then
		return fail("consumables.json: potions, oils oder catalysts ohne valueFactor")
	end
	local ammoFactor: { [string]: number } = {}
	local ammoBundle: { [string]: number } = {}
	if type(consumables.ammo) ~= "table" then
		return fail("consumables.json: ammo fehlt")
	end
	for id, def in consumables.ammo do
		if type(def) == "table" and isNumber(def.valueFactorPerPiece) then
			if not isWhole(def.bundle) or def.bundle < 1 then
				return fail(string.format("consumables.json: ammo.%s.bundle ungültig", id))
			end
			ammoFactor[id] = def.valueFactorPerPiece
			ammoBundle[id] = def.bundle
		end
	end

	local toolRecipe = if type(materials.gathering) == "table"
		then materials.gathering.toolRecipe
		else nil
	local scheme = raw.recipes.scheme
	if
		type(toolRecipe) ~= "table"
		or not isNumber(toolRecipe.valueFactor)
		or not isNumber(toolRecipe.recipeLevelOffsetInTier)
		or type(scheme) ~= "table"
		or not isNumber(scheme.recipeLevelPerTier)
		or not isNumber(scheme.itemLevelPerRecipeLevel)
		or type(raw.recipes.toolFamilies) ~= "table"
	then
		return fail("materials.json/recipes.json: Werkzeugdaten ungültig")
	end
	local toolIds: { [string]: boolean } = {}
	for id in raw.recipes.toolFamilies do
		toolIds[id] = true
	end

	local uniques: { [string]: UniqueTemplate } = {}
	if type(raw.uniques.templates) ~= "table" then
		return fail("uniques.json: templates fehlt")
	end
	for id, def in raw.uniques.templates do
		if
			type(def) ~= "table"
			or type(def.slot) ~= "string"
			or slots[def.slot] == nil
			or not isWhole(def.itemLevel)
			or not isWhole(def.minCharacterLevel)
			or qualityFactor[def.qualityTier] == nil
		then
			return fail(string.format("uniques.json: templates.%s ungültig", tostring(id)))
		end
		uniques[id] = {
			slot = def.slot,
			itemLevel = def.itemLevel,
			minCharacterLevel = def.minCharacterLevel,
			qualityTier = def.qualityTier,
		}
	end

	local inv = equipment.inventory
	local durability = equipment.durability
	if
		type(inv) ~= "table"
		or not isWhole(inv.slots)
		or type(inv.stackSizes) ~= "table"
		or type(durability) ~= "table"
		or not isNumber(durability.max)
		or type(equipment.itemLevel) ~= "table"
	then
		return fail("equipment.json: inventory, durability oder itemLevel ungültig")
	end
	local stackSizes: { [string]: number } = {}
	for category, size in inv.stackSizes do
		if not isWhole(size) or size < 1 then
			return fail(
				string.format("equipment.json: stackSizes.%s ungültig", tostring(category))
			)
		end
		stackSizes[category] = size
	end

	local kindCategory: { [string]: string } = {}
	if type(inventory.kindStackCategory) ~= "table" then
		return fail("inventory.json: kindStackCategory fehlt")
	end
	for kind, category in inventory.kindStackCategory do
		if type(category) ~= "string" or stackSizes[category] == nil then
			return fail(
				string.format("inventory.json: kindStackCategory.%s ungültig", tostring(kind))
			)
		end
		kindCategory[kind] = category
	end

	local coreIds: { [string]: boolean } = {}
	for _, id in inventory.coreIds or {} do
		coreIds[id] = true
	end
	local equipKeys: { string } = {}
	for _, key in inventory.equipKeys or {} do
		table.insert(equipKeys, key)
	end
	local ringKeys: { string } = {}
	for _, key in inventory.ringKeys or {} do
		table.insert(ringKeys, key)
	end
	local armorRank: { [string]: number } = {}
	for index, class in inventory.armorOrder or {} do
		armorRank[class] = index
	end
	local limits = inventory.limits
	if
		#equipKeys == 0
		or #ringKeys == 0
		or next(armorRank) == nil
		or type(inventory.equip) ~= "table"
		or not isNumber(inventory.equip.levelRequirementPerItemLevel)
		or type(limits) ~= "table"
		or not isNumber(limits.maxGold)
		or not isWhole(limits.maxAmountPerRequest)
		or type(inventory.defaultQuality) ~= "string"
		or qualityFactor[inventory.defaultQuality] == nil
	then
		return fail(
			"inventory.json: equipKeys, ringKeys, armorOrder, equip, limits oder defaultQuality ungültig"
		)
	end

	return {
		slots = slots,
		qualityFactor = qualityFactor,
		itemBase = itemValue.base,
		itemGrowth = itemValue.growth,
		qualityExponent = itemValue.qualityFactorExponent,
		rawBase = rawValue.base,
		rawGrowth = rawValue.growth,
		rawExponentPerTheme = rawValue.exponentPerTheme,
		rawExponentOffset = rawValue.exponentOffset,
		midMultiplier = processing.intermediateValueMultiplier,
		tierMin = tierRange.min,
		tierMax = tierRange.max,
		lines = lines,
		partToLine = partToLine,
		potionFactor = potionFactor,
		oilFactor = oilFactor,
		catalystFactor = catalystFactor,
		ammoFactor = ammoFactor,
		ammoBundle = ammoBundle,
		toolIds = toolIds,
		toolValueFactor = toolRecipe.valueFactor,
		toolRecipeLevelPerTier = scheme.recipeLevelPerTier,
		toolRecipeOffset = toolRecipe.recipeLevelOffsetInTier,
		itemLevelPerRecipeLevel = scheme.itemLevelPerRecipeLevel,
		uniques = uniques,
		stackSizes = stackSizes,
		kindCategory = kindCategory,
		coreIds = coreIds,
		inventorySlots = inv.slots,
		equipKeys = equipKeys,
		ringKeys = ringKeys,
		armorRank = armorRank,
		levelPerItemLevel = inventory.equip.levelRequirementPerItemLevel,
		durabilityMax = durability.max,
		defaultQuality = inventory.defaultQuality,
		itemLevelMin = equipment.itemLevel.min,
		itemLevelMax = equipment.itemLevel.max,
		maxGold = limits.maxGold,
		maxAmountPerRequest = limits.maxAmountPerRequest,
	},
		nil
end

-- Stapel-Ids ------------------------------------------------------------------------------------------

local function isTier(config: Config, value: any): boolean
	return isWhole(value) and value >= config.tierMin and value <= config.tierMax
end

-- Baut die Stapel-Id für die Arten mit Stufe (raw, mid, potion, oil, catalyst, ammo).
function ItemCatalog.stackId(kind: string, id: string, tier: number): string
	return table.concat({ kind, id, tostring(tier) }, STACK_SEPARATOR)
end

-- Stapel-Id eines Buchs: art = "class" oder "skill".
function ItemCatalog.bookId(art: string, id: string, quality: string): string
	return "book" .. STACK_SEPARATOR .. art .. STACK_SEPARATOR .. id .. QUALITY_SEPARATOR .. quality
end

function ItemCatalog.coreId(id: string): string
	return "core" .. STACK_SEPARATOR .. id
end

-- Grundwert eines Rohstoffs der Stufe t: 3 × 1,05^(10 × t − 5) (market.md).
local function rawValueOf(config: Config, tier: number): number
	return config.rawBase
		* config.rawGrowth ^ (config.rawExponentPerTheme * tier + config.rawExponentOffset)
end

-- Grundwert eines Gegenstands: 15 × 1,05^Stufe × Wertfaktor × Qualitätsfaktor².
local function itemValueOf(
	config: Config,
	itemLevel: number,
	valueFactor: number,
	quality: string
): number
	local factor = config.qualityFactor[quality] or 1
	return config.itemBase
		* config.itemGrowth ^ itemLevel
		* valueFactor
		* factor ^ config.qualityExponent
end

local function consumableLevel(tier: number): number
	return CONSUMABLE_LEVEL_PER_TIER * tier + CONSUMABLE_LEVEL_OFFSET
end

-- Stufe eines Verbrauchsguts der Materialstufe tier (items.md, „Veralten“).
ItemCatalog.consumableLevel = consumableLevel

local function split(text: string, separator: string): { string }
	local parts: { string } = {}
	for part in string.gmatch(text, "[^" .. separator .. "]+") do
		table.insert(parts, part)
	end
	return parts
end

-- Beschreibt eine Stapel-Id. nil, wenn sie keine gültige Stapelware bezeichnet.
function ItemCatalog.info(config: Config, id: any): StackInfo?
	if type(id) ~= "string" or #id == 0 or #id > MAX_ID_LENGTH then
		return nil
	end
	local base: string = id
	local quality: string? = nil
	local hashAt = string.find(id, QUALITY_SEPARATOR, 1, true)
	if hashAt then
		base = string.sub(id, 1, hashAt - 1)
		quality = string.sub(id, hashAt + 1)
	end
	local parts = split(base, STACK_SEPARATOR)
	local kind = parts[1]
	local category = if kind then config.kindCategory[kind] else nil
	if kind == nil or category == nil then
		return nil
	end
	local stackSize = config.stackSizes[category]

	if kind == "book" then
		local art, bookKey = parts[2], parts[3]
		if
			#parts ~= 3
			or (art ~= "class" and art ~= "skill")
			or bookKey == nil
			or quality == nil
			or config.qualityFactor[quality] == nil
		then
			return nil
		end
		return {
			id = id,
			kind = "book",
			a = art,
			b = bookKey,
			quality = quality,
			stackSize = stackSize,
			unitValue = nil,
		}
	end
	if quality ~= nil then
		return nil
	end
	if kind == "core" then
		local coreKey = parts[2]
		if #parts ~= 2 or coreKey == nil or not config.coreIds[coreKey] then
			return nil
		end
		return { id = id, kind = "core", a = coreKey, stackSize = stackSize, unitValue = nil }
	end

	local key, tier = parts[2], tonumber(parts[3])
	if #parts ~= 3 or key == nil or tier == nil or not isTier(config, tier) then
		return nil
	end
	local value: number
	if kind == "raw" then
		if config.lines[key] == nil then
			return nil
		end
		value = rawValueOf(config, tier)
	elseif kind == "mid" then
		if config.partToLine[key] == nil then
			return nil
		end
		value = rawValueOf(config, tier) * config.midMultiplier
	elseif kind == "potion" or kind == "oil" or kind == "catalyst" then
		local factors = if kind == "potion"
			then config.potionFactor
			elseif kind == "oil" then config.oilFactor
			else config.catalystFactor
		local factor = factors[key]
		if factor == nil then
			return nil
		end
		value = itemValueOf(config, consumableLevel(tier), factor, config.defaultQuality)
	elseif kind == "ammo" then
		local factor = config.ammoFactor[key]
		if factor == nil then
			return nil
		end
		value = itemValueOf(config, consumableLevel(tier), factor, config.defaultQuality)
	else
		return nil
	end
	return {
		id = id,
		kind = kind :: Kind,
		a = key,
		tier = tier,
		stackSize = stackSize,
		unitValue = value,
	}
end

-- Stück je Kaufeinheit (Munition kommt in Bündeln, alles andere einzeln).
function ItemCatalog.bundleSize(config: Config, info: StackInfo): number
	if info.kind == "ammo" then
		return config.ammoBundle[info.a] or 1
	end
	return 1
end

-- Einzelstücke ----------------------------------------------------------------------------------------

local function checkItemLevel(config: Config, itemLevel: any): boolean
	return isWhole(itemLevel)
		and itemLevel >= config.itemLevelMin
		and itemLevel <= config.itemLevelMax
end

-- Neue Ausrüstung (ohne id). armorClass ist bei Rüstungsteilen Pflicht, sonst verboten.
function ItemCatalog.newEquipment(
	config: Config,
	slot: string,
	itemLevel: number,
	armorClass: string?,
	quality: string?
): (Instance?, string?)
	local def = config.slots[slot]
	if def == nil then
		return fail("unbekannter Ausrüstungsplatz")
	end
	if not checkItemLevel(config, itemLevel) then
		return fail("Gegenstandsstufe außerhalb des Bereichs")
	end
	if def.group == "armor" then
		if armorClass == nil or config.armorRank[armorClass] == nil then
			return fail("Rüstungsart fehlt oder ist unbekannt")
		end
	elseif armorClass ~= nil then
		return fail("Rüstungsart nur bei Rüstungsteilen")
	end
	local q = quality or config.defaultQuality
	if config.qualityFactor[q] == nil then
		return fail("unbekannte Qualität")
	end
	return {
		kind = "equipment",
		slot = slot,
		itemLevel = itemLevel,
		quality = q,
		armorClass = armorClass,
		durability = config.durabilityMax,
	},
		nil
end

function ItemCatalog.toolItemLevel(config: Config, tier: number): number
	local recipeLevel = config.toolRecipeLevelPerTier * (tier - 1) + config.toolRecipeOffset
	return config.itemLevelPerRecipeLevel * recipeLevel
end

function ItemCatalog.newTool(config: Config, toolId: string, tier: number): (Instance?, string?)
	if not config.toolIds[toolId] then
		return fail("unbekanntes Werkzeug")
	end
	if not isTier(config, tier) then
		return fail("Werkzeugstufe außerhalb des Bereichs")
	end
	return {
		kind = "tool",
		slot = "tool",
		itemLevel = ItemCatalog.toolItemLevel(config, tier),
		quality = config.defaultQuality,
		toolId = toolId,
		tier = tier,
		durability = config.durabilityMax,
	},
		nil
end

-- Neues Unikat aus einer Vorlage (uniques.json) mit der uid der Registry.
function ItemCatalog.newUnique(
	config: Config,
	templateId: string,
	uid: string
): (Instance?, string?)
	local template = config.uniques[templateId]
	if template == nil then
		return fail("unbekannte Unikat-Vorlage")
	end
	if type(uid) ~= "string" or #uid == 0 then
		return fail("uid fehlt")
	end
	return {
		kind = "unique",
		slot = template.slot,
		itemLevel = template.itemLevel,
		quality = template.qualityTier,
		templateId = templateId,
		uid = uid,
		minLevel = template.minCharacterLevel,
		durability = config.durabilityMax,
	},
		nil
end

-- True, wenn inst eine gültige Instanz ist (Form, bekannte Platz-, Rüstungs- und Werkzeugwerte).
function ItemCatalog.checkInstance(config: Config, inst: any): boolean
	if type(inst) ~= "table" or type(inst.slot) ~= "string" then
		return false
	end
	if not checkItemLevel(config, inst.itemLevel) or config.qualityFactor[inst.quality] == nil then
		return false
	end
	if not isNumber(inst.durability) then
		return false
	end
	if inst.kind == "tool" then
		return config.toolIds[inst.toolId] == true and isTier(config, inst.tier)
	end
	local def = config.slots[inst.slot]
	if def == nil then
		return false
	end
	if inst.kind == "unique" then
		return type(inst.uid) == "string" and config.uniques[inst.templateId] ~= nil
	end
	if inst.kind ~= "equipment" then
		return false
	end
	if def.group == "armor" then
		return config.armorRank[inst.armorClass] ~= nil
	end
	return inst.armorClass == nil
end

-- Grundwert einer Instanz in Gold (Gleitkomma).
function ItemCatalog.instanceValue(config: Config, inst: Instance): number
	if inst.kind == "tool" then
		return itemValueOf(config, inst.itemLevel, config.toolValueFactor, inst.quality)
	end
	local def = config.slots[inst.slot]
	return itemValueOf(config, inst.itemLevel, def.valueFactor, inst.quality)
end

-- Ausrüstungsplatz-Art und Hände einer Instanz; (nil, 0) bei Werkzeug.
function ItemCatalog.equipTarget(config: Config, inst: Instance): (string?, number)
	if inst.kind == "tool" then
		return nil, 0
	end
	local def = config.slots[inst.slot]
	return def.equip, def.hands or 0
end

function ItemCatalog.isInstanceId(value: any): boolean
	return type(value) == "string"
		and string.match(value, "^" .. INSTANCE_ID_PREFIX .. "%d+$") ~= nil
end

function ItemCatalog.instanceId(number: number): string
	return INSTANCE_ID_PREFIX .. tostring(number)
end

-- Ganze Goldbeträge: kaufmännisch gerundet.
function ItemCatalog.roundGold(value: number): number
	return math.floor(value + 0.5)
end

return ItemCatalog

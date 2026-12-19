--!strict
-- InventoryRules: Regeln für Inventar, Gold, Stapel und Ausrüstung (T-0030). Rein: keine Roblox-Dienste.
-- Alle Funktionen ändern ihre Eingaben nie; sie liefern einen neuen State (Tabellen auf der Ebene der
-- Änderung werden kopiert). Der Dienst schreibt den State mit applyTo ins Profil zurück.
-- Antwortcodes (zweiter Rückgabewert bei Fehlern): invalidAmount, unknownItem, noSpace, notEnough, noGold,
-- goldCap, notFound, notEquippable, tooLowLevel, armorTooHeavy, twoHanded, emptySlot.
-- Tests: tests/InventoryRules.spec.luau. Regeln: design/systems/items.md.

local ItemCatalog = require(script.Parent.ItemCatalog)

export type Instance = ItemCatalog.Instance

export type State = {
	gold: number,
	stacks: { [string]: number },
	items: { Instance }, -- Einzelstücke im Inventar (nicht angelegt)
	equipment: { [string]: Instance }, -- angelegt, Schlüssel = equipKeys
	uniques: { [string]: boolean },
	nextId: number,
}

export type EquipContext = {
	level: number, -- Charakterstufe
	maxArmorClass: string?, -- schwerste tragbare Rüstungsart der Hauptklasse; nil = keine Grenze
}

export type View = {
	gold: number,
	slotsUsed: number,
	slotsTotal: number,
	stacks: { { id: string, amount: number } },
	items: { Instance },
	equipment: { [string]: Instance },
}

local InventoryRules = {}

local TWO_HANDS = 2

local function isWhole(value: any): boolean
	return type(value) == "number" and value == value and value % 1 == 0
end

local function clone(state: State): State
	return {
		gold = state.gold,
		stacks = table.clone(state.stacks),
		items = table.clone(state.items),
		equipment = table.clone(state.equipment),
		uniques = table.clone(state.uniques),
		nextId = state.nextId,
	}
end

-- State aus den Profilfeldern (Verweise, nichts wird kopiert). Fehlende Felder gelten als leer.
function InventoryRules.fromProfile(data: any): State
	local inventory = data.inventory
	local nextId = if type(inventory) == "table" and isWhole(inventory.nextId)
		then inventory.nextId
		else 1
	return {
		gold = if type(data.gold) == "number" then data.gold else 0,
		stacks = if type(data.stacks) == "table" then data.stacks else {},
		items = if type(data.items) == "table" then data.items else {},
		equipment = if type(data.equipment) == "table" then data.equipment else {},
		uniques = if type(data.uniques) == "table" then data.uniques else {},
		nextId = nextId,
	}
end

-- Schreibt den State zurück ins Profil (ersetzt die Felder, behält das Profil selbst).
function InventoryRules.applyTo(data: any, state: State): ()
	data.gold = state.gold
	data.stacks = state.stacks
	data.items = state.items
	data.equipment = state.equipment
	data.uniques = state.uniques
	if type(data.inventory) ~= "table" then
		data.inventory = {}
	end
	data.inventory.nextId = state.nextId
end

-- Belegte Plätze: je Stapel aufgerundet nach Stapelgröße, je Einzelstück einer.
function InventoryRules.slotsUsed(config: ItemCatalog.Config, state: State): number
	local used = #state.items
	for id, amount in state.stacks do
		local info = ItemCatalog.info(config, id)
		local size = if info then info.stackSize else 1
		used += math.ceil(amount / size)
	end
	return used
end

function InventoryRules.slotsFree(config: ItemCatalog.Config, state: State): number
	return config.inventorySlots - InventoryRules.slotsUsed(config, state)
end

-- Gold ---------------------------------------------------------------------------------------------------

function InventoryRules.addGold(
	config: ItemCatalog.Config,
	state: State,
	amount: number
): (State?, string)
	if not isWhole(amount) or amount < 0 then
		return nil, "invalidAmount"
	end
	if state.gold + amount > config.maxGold then
		return nil, "goldCap"
	end
	local result = clone(state)
	result.gold += amount
	return result, "ok"
end

function InventoryRules.removeGold(state: State, amount: number): (State?, string)
	if not isWhole(amount) or amount < 0 then
		return nil, "invalidAmount"
	end
	if state.gold < amount then
		return nil, "noGold"
	end
	local result = clone(state)
	result.gold -= amount
	return result, "ok"
end

-- Stapel -------------------------------------------------------------------------------------------------

function InventoryRules.addStack(
	config: ItemCatalog.Config,
	state: State,
	id: string,
	amount: number
): (State?, string)
	if not isWhole(amount) or amount < 1 then
		return nil, "invalidAmount"
	end
	local info = ItemCatalog.info(config, id)
	if info == nil then
		return nil, "unknownItem"
	end
	local result = clone(state)
	result.stacks[id] = (result.stacks[id] or 0) + amount
	if InventoryRules.slotsUsed(config, result) > config.inventorySlots then
		return nil, "noSpace"
	end
	return result, "ok"
end

function InventoryRules.removeStack(state: State, id: string, amount: number): (State?, string)
	if not isWhole(amount) or amount < 1 then
		return nil, "invalidAmount"
	end
	local have = state.stacks[id] or 0
	if have < amount then
		return nil, "notEnough"
	end
	local result = clone(state)
	if have == amount then
		result.stacks[id] = nil
	else
		result.stacks[id] = have - amount
	end
	return result, "ok"
end

-- Einzelstücke -------------------------------------------------------------------------------------------

function InventoryRules.findItem(state: State, id: string): (Instance?, number?)
	for index, item in state.items do
		if item.id == id then
			return item, index
		end
	end
	return nil, nil
end

-- Fügt ein Einzelstück ein und vergibt die Instanz-Id. Rückgabe: (State, "ok", id) oder (nil, Code).
function InventoryRules.addItem(
	config: ItemCatalog.Config,
	state: State,
	inst: Instance
): (State?, string, string?)
	if not ItemCatalog.checkInstance(config, inst) then
		return nil, "unknownItem", nil
	end
	local result = clone(state)
	local copy: Instance = table.clone(inst)
	copy.id = ItemCatalog.instanceId(result.nextId)
	result.nextId += 1
	table.insert(result.items, copy)
	if copy.uid then
		result.uniques[copy.uid] = true
	end
	if InventoryRules.slotsUsed(config, result) > config.inventorySlots then
		return nil, "noSpace", nil
	end
	return result, "ok", copy.id
end

-- Entfernt ein Einzelstück aus dem Inventar (nicht aus der Ausrüstung). Für Unikate bleibt der
-- Verweis uniques[uid] erhalten, wenn keepUniqueRef true ist (Besitzwechsel läuft noch).
function InventoryRules.removeItem(
	state: State,
	id: string,
	keepUniqueRef: boolean?
): (State?, string, Instance?)
	local item, index = InventoryRules.findItem(state, id)
	if item == nil or index == nil then
		return nil, "notFound", nil
	end
	local result = clone(state)
	table.remove(result.items, index)
	if item.uid and not keepUniqueRef then
		result.uniques[item.uid] = nil
	end
	return result, "ok", item
end

-- Ausrüsten ----------------------------------------------------------------------------------------------

-- Mindest-Charakterstufe eines Einzelstücks.
function InventoryRules.requiredLevel(config: ItemCatalog.Config, inst: Instance): number
	if inst.minLevel then
		return inst.minLevel
	end
	return math.ceil(inst.itemLevel * config.levelPerItemLevel)
end

local function targetKey(config: ItemCatalog.Config, state: State, equip: string): string
	if equip ~= "ring" then
		return equip
	end
	for _, key in config.ringKeys do
		if state.equipment[key] == nil then
			return key
		end
	end
	return config.ringKeys[1]
end

-- Legt das Einzelstück id an. Verdrängtes wandert ins Inventar. Rückgabe: (State, "ok", Platzschlüssel)
-- oder (nil, Code).
function InventoryRules.equip(
	config: ItemCatalog.Config,
	state: State,
	context: EquipContext,
	id: string
): (State?, string, string?)
	local item = InventoryRules.findItem(state, id)
	if item == nil then
		return nil, "notFound", nil
	end
	local equip, hands = ItemCatalog.equipTarget(config, item)
	if equip == nil then
		return nil, "notEquippable", nil
	end
	if context.level < InventoryRules.requiredLevel(config, item) then
		return nil, "tooLowLevel", nil
	end
	local def = config.slots[item.slot]
	if def.group == "armor" and context.maxArmorClass ~= nil then
		local limit = config.armorRank[context.maxArmorClass]
		local rank = config.armorRank[item.armorClass or ""]
		if limit ~= nil and rank ~= nil and rank > limit then
			return nil, "armorTooHeavy", nil
		end
	end
	if equip == "offHand" then
		local main = state.equipment.mainHand
		if main ~= nil then
			local _, mainHands = ItemCatalog.equipTarget(config, main)
			if mainHands >= TWO_HANDS then
				return nil, "twoHanded", nil
			end
		end
	end

	local key = targetKey(config, state, equip)
	local result = clone(state)
	local _, index = InventoryRules.findItem(result, id)
	table.remove(result.items, index :: number)
	local displaced: { Instance } = {}
	local old = result.equipment[key]
	if old ~= nil then
		table.insert(displaced, old)
	end
	if hands >= TWO_HANDS and result.equipment.offHand ~= nil then
		table.insert(displaced, result.equipment.offHand)
		result.equipment.offHand = nil
	end
	for _, other in displaced do
		table.insert(result.items, other)
	end
	result.equipment[key] = item
	if InventoryRules.slotsUsed(config, result) > config.inventorySlots then
		return nil, "noSpace", nil
	end
	return result, "ok", key
end

-- Legt den Platz key ab; das Stück kommt ins Inventar.
function InventoryRules.unequip(
	config: ItemCatalog.Config,
	state: State,
	key: string
): (State?, string)
	local item = state.equipment[key]
	if item == nil then
		return nil, "emptySlot"
	end
	local result = clone(state)
	result.equipment[key] = nil
	table.insert(result.items, item)
	if InventoryRules.slotsUsed(config, result) > config.inventorySlots then
		return nil, "noSpace"
	end
	return result, "ok"
end

-- Ansicht für den Client ------------------------------------------------------------------------------------

function InventoryRules.view(config: ItemCatalog.Config, state: State): View
	local stacks: { { id: string, amount: number } } = {}
	for id, amount in state.stacks do
		table.insert(stacks, { id = id, amount = amount })
	end
	table.sort(stacks, function(a, b)
		return a.id < b.id
	end)
	return {
		gold = state.gold,
		slotsUsed = InventoryRules.slotsUsed(config, state),
		slotsTotal = config.inventorySlots,
		stacks = stacks,
		items = table.clone(state.items),
		equipment = table.clone(state.equipment),
	}
end

-- Prüft die Felder eines Profils (Form). Rückgabe: Meldung oder nil. Verändert nichts.
function InventoryRules.validate(config: ItemCatalog.Config, state: State): string?
	if not isWhole(state.gold) or state.gold < 0 then
		return "gold ungültig"
	end
	for id, amount in state.stacks do
		if ItemCatalog.info(config, id) == nil or not isWhole(amount) or amount < 1 then
			return "Stapel ungültig: " .. tostring(id)
		end
	end
	for _, item in state.items do
		if not ItemCatalog.checkInstance(config, item) or type(item.id) ~= "string" then
			return "Einzelstück ungültig"
		end
	end
	for key, item in state.equipment do
		if
			table.find(config.equipKeys, key) == nil or not ItemCatalog.checkInstance(config, item)
		then
			return "Ausrüstung ungültig: " .. tostring(key)
		end
	end
	return nil
end

return InventoryRules

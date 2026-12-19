--!strict
-- MerchantRules: Preise und Regeln für Kaufen und Verkaufen bei festen NPC-Händlern (T-0030). Rein.
-- Kaufpreis = Grundwert × (1 − CHA-Rabatt); Ankauf = buyRate × Grundwert × (1 + CHA-Rabatt) (market.md).
-- Unikate laufen über die Registry (Server: VendorTrade); hier nur ihre Preise.
-- Codes: unknownVendor, unknownListing, invalidAmount, noGold, noSpace, goldCap, notFound, notEnough,
-- notSellable (kein Grundwert), worthless (Ankaufpreis 0), isUnique (nur über die Registry).
-- Tests: tests/MerchantRules.spec.luau.

local InventoryRules = require(script.Parent.InventoryRules)
local ItemCatalog = require(script.Parent.ItemCatalog)

type State = InventoryRules.State

export type Listing = {
	id: string, -- "L1", "L2" …
	stackId: string?, -- Stapelware
	template: ItemCatalog.Instance?, -- Einzelstück (ohne id)
	unitPieces: number, -- Stück je Kaufeinheit (Munitionsbündel), sonst 1
	baseValue: number, -- Grundwert einer Kaufeinheit (Gleitkomma)
}

export type Vendor = {
	id: string,
	nameKey: string,
	roleKey: string,
	position: { number }, -- x, y, z
	listings: { Listing },
	byId: { [string]: Listing },
}

export type Config = {
	vendors: { [string]: Vendor },
	interactStuds: number,
	buyRate: number,
	uniqueBuyRate: number,
	uniqueSellRate: number,
	uniqueMax: number,
	discountPerCha: number,
	discountBaseline: number,
	discountMax: number,
	actionsPerSecond: number,
	actionBurst: number,
	maxViewListings: number,
}

local MerchantRules = {}

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function isWhole(value: any): boolean
	return isNumber(value) and value % 1 == 0
end

-- Lädt vendors.json; jede Stock-Zeile wird gegen den ItemCatalog geprüft.
function MerchantRules.load(
	items: ItemCatalog.Config,
	vendorsRaw: any,
	marketRaw: any,
	statsRaw: any,
	inventoryRaw: any
): (Config?, string?)
	if
		type(vendorsRaw) ~= "table"
		or type(vendorsRaw.vendors) ~= "table"
		or not isNumber(vendorsRaw.interactStuds)
	then
		return nil, "vendors.json: vendors oder interactStuds fehlt"
	end
	local uniques = if type(marketRaw) == "table" then marketRaw.uniques else nil
	local kraemer = if type(marketRaw) == "table" and type(marketRaw.merchants) == "table"
		then marketRaw.merchants.kraemer
		else nil
	local discount = if type(statsRaw) == "table" and type(statsRaw.derived) == "table"
		then statsRaw.derived.merchantDiscount
		else nil
	local limits = if type(marketRaw) == "table" then marketRaw.limits else nil
	local viewLimits = if type(inventoryRaw) == "table" then inventoryRaw.limits else nil
	if
		type(uniques) ~= "table"
		or not isNumber(uniques.buyRate)
		or not isNumber(uniques.sellRate)
		or not isNumber(uniques.maxPerMerchant)
		or type(kraemer) ~= "table"
		or not isNumber(kraemer.buyRate)
		or type(discount) ~= "table"
		or not isNumber(discount.perCharismaAbove)
		or not isNumber(discount.charismaBaseline)
		or not isNumber(discount.max)
		or type(limits) ~= "table"
		or not isNumber(limits.maxMarketActionsPerSecond)
		or type(viewLimits) ~= "table"
		or not isNumber(viewLimits.maxViewListings)
	then
		return nil, "market.json, stats.json oder inventory.json: Händlerwerte fehlen"
	end

	local vendors: { [string]: Vendor } = {}
	for vendorId, def in vendorsRaw.vendors do
		if
			type(def) ~= "table"
			or type(def.stock) ~= "table"
			or type(def.nameKey) ~= "string"
			or type(def.position) ~= "table"
			or #def.position ~= 3
		then
			return nil, string.format("vendors.json: %s ungültig", tostring(vendorId))
		end
		local listings: { Listing } = {}
		local byId: { [string]: Listing } = {}
		for index, entry in def.stock do
			local listing: Listing? = nil
			local problem: string? = nil
			local id = "L" .. tostring(index)
			if entry.kind == "equipment" then
				local inst, err = ItemCatalog.newEquipment(
					items,
					entry.slot,
					entry.itemLevel,
					entry.armorClass,
					nil
				)
				if inst then
					listing = {
						id = id,
						template = inst,
						unitPieces = 1,
						baseValue = ItemCatalog.instanceValue(items, inst),
					}
				else
					problem = err
				end
			elseif entry.kind == "tool" then
				local inst, err = ItemCatalog.newTool(items, entry.id, entry.tier)
				if inst then
					listing = {
						id = id,
						template = inst,
						unitPieces = 1,
						baseValue = ItemCatalog.instanceValue(items, inst),
					}
				else
					problem = err
				end
			else
				local stackId =
					ItemCatalog.stackId(tostring(entry.kind), tostring(entry.id), entry.tier)
				local info = ItemCatalog.info(items, stackId)
				if info and info.unitValue then
					local pieces = ItemCatalog.bundleSize(items, info)
					listing = {
						id = id,
						stackId = stackId,
						unitPieces = pieces,
						baseValue = info.unitValue * pieces,
					}
				else
					problem = "unbekannte oder wertlose Stapelware " .. stackId
				end
			end
			if listing == nil then
				return nil,
					string.format(
						"vendors.json: %s Zeile %d: %s",
						vendorId,
						index,
						tostring(problem)
					)
			end
			table.insert(listings, listing)
			byId[id] = listing
		end
		vendors[vendorId] = {
			id = vendorId,
			nameKey = def.nameKey,
			roleKey = if type(def.roleKey) == "string" then def.roleKey else def.nameKey,
			position = { def.position[1], def.position[2], def.position[3] },
			listings = listings,
			byId = byId,
		}
	end

	return {
		vendors = vendors,
		interactStuds = vendorsRaw.interactStuds,
		buyRate = kraemer.buyRate,
		uniqueBuyRate = uniques.buyRate,
		uniqueSellRate = uniques.sellRate,
		uniqueMax = uniques.maxPerMerchant,
		discountPerCha = discount.perCharismaAbove,
		discountBaseline = discount.charismaBaseline,
		discountMax = discount.max,
		actionsPerSecond = limits.maxMarketActionsPerSecond,
		actionBurst = limits.maxMarketActionsPerSecond,
		maxViewListings = viewLimits.maxViewListings,
	},
		nil
end

-- CHA-Rabatt (0 bis max) aus dem Charisma-Wert (stats.json derived.merchantDiscount).
function MerchantRules.discount(config: Config, charisma: number): number
	local above = math.max(0, charisma - config.discountBaseline)
	return math.min(config.discountMax, above * config.discountPerCha)
end

-- Kaufpreis einer Kaufeinheit in ganzen Gold, mindestens 1.
function MerchantRules.unitPrice(listing: Listing, discount: number): number
	return math.max(1, ItemCatalog.roundGold(listing.baseValue * (1 - discount)))
end

-- Ankaufpreis (ganzes Gold, kann 0 sein) für amount Stück Stapelware oder ein Einzelstück mit Grundwert.
local function sellTotal(rate: number, unitValue: number, amount: number, discount: number): number
	return ItemCatalog.roundGold(unitValue * amount * rate * (1 + discount))
end

-- Unikat: Händler verkauft für sellRate × Grundwert, kauft für buyRate × Grundwert.
function MerchantRules.uniqueBuyPrice(config: Config, baseValue: number, discount: number): number
	return math.max(1, ItemCatalog.roundGold(baseValue * config.uniqueSellRate * (1 - discount)))
end

function MerchantRules.uniqueSellPrice(config: Config, baseValue: number, discount: number): number
	return math.max(1, ItemCatalog.roundGold(baseValue * config.uniqueBuyRate * (1 + discount)))
end

-- Händler kauft Ware zu seinem Preis: Ergebnis (State, "ok", Gesamtpreis) oder (nil, Code).
function MerchantRules.buy(
	items: ItemCatalog.Config,
	config: Config,
	state: State,
	vendorId: string,
	listingId: string,
	amount: number,
	discount: number
): (State?, string, number?)
	local vendor = config.vendors[vendorId]
	if vendor == nil then
		return nil, "unknownVendor", nil
	end
	local listing = vendor.byId[listingId]
	if listing == nil then
		return nil, "unknownListing", nil
	end
	if not isWhole(amount) or amount < 1 or amount > items.maxAmountPerRequest then
		return nil, "invalidAmount", nil
	end
	local cost = MerchantRules.unitPrice(listing, discount) * amount
	local paid, payCode = InventoryRules.removeGold(state, cost)
	if paid == nil then
		return nil, payCode, nil
	end
	local result: State = paid
	if listing.stackId then
		local added, addCode =
			InventoryRules.addStack(items, result, listing.stackId, amount * listing.unitPieces)
		if added == nil then
			return nil, addCode, nil
		end
		result = added
	else
		for _ = 1, amount do
			local added, addCode =
				InventoryRules.addItem(items, result, listing.template :: ItemCatalog.Instance)
			if added == nil then
				return nil, addCode, nil
			end
			result = added
		end
	end
	return result, "ok", cost
end

-- Wert des zu verkaufenden Gegenstands: Ankaufpreis in Gold für Stapelware (stack) oder Einzelstück.
function MerchantRules.sellQuote(
	items: ItemCatalog.Config,
	config: Config,
	state: State,
	itemId: string,
	amount: number,
	discount: number
): (number?, string)
	if not isWhole(amount) or amount < 1 or amount > items.maxAmountPerRequest then
		return nil, "invalidAmount"
	end
	if ItemCatalog.isInstanceId(itemId) then
		local item = InventoryRules.findItem(state, itemId)
		if item == nil then
			return nil, "notFound"
		end
		if item.kind == "unique" then
			return nil, "isUnique"
		end
		if amount ~= 1 then
			return nil, "invalidAmount"
		end
		local total = sellTotal(config.buyRate, ItemCatalog.instanceValue(items, item), 1, discount)
		if total < 1 then
			return nil, "worthless"
		end
		return total, "ok"
	end
	local info = ItemCatalog.info(items, itemId)
	if info == nil then
		return nil, "notFound"
	end
	if (state.stacks[itemId] or 0) < amount then
		return nil, "notEnough"
	end
	if info.unitValue == nil then
		return nil, "notSellable"
	end
	local total = sellTotal(config.buyRate, info.unitValue, amount, discount)
	if total < 1 then
		return nil, "worthless"
	end
	return total, "ok"
end

-- Verkauft Stapelware oder ein Einzelstück (kein Unikat) an den Händler. Ergebnis (State, "ok", Erlös).
function MerchantRules.sell(
	items: ItemCatalog.Config,
	config: Config,
	state: State,
	vendorId: string,
	itemId: string,
	amount: number,
	discount: number
): (State?, string, number?)
	if config.vendors[vendorId] == nil then
		return nil, "unknownVendor", nil
	end
	local gain, code = MerchantRules.sellQuote(items, config, state, itemId, amount, discount)
	if gain == nil then
		return nil, code, nil
	end
	local removed: State?
	local removeCode: string
	if ItemCatalog.isInstanceId(itemId) then
		removed, removeCode = InventoryRules.removeItem(state, itemId, false)
	else
		removed, removeCode = InventoryRules.removeStack(state, itemId, amount)
	end
	if removed == nil then
		return nil, removeCode, nil
	end
	local paid, payCode = InventoryRules.addGold(items, removed, gain)
	if paid == nil then
		return nil, payCode, nil
	end
	return paid, "ok", gain
end

return MerchantRules

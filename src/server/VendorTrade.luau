--!strict
-- VendorTrade: Kaufen und Verkaufen bei festen NPC-Händlern, serverseitig und ohne Duplikate (T-0030).
-- Stapelware und gewöhnliche Ausrüstung: reine Regeln (MerchantRules), ein synchroner Schritt auf dem
-- Profilzustand. Unikate: Besitzwechsel in der Registry (UniqueItems, UpdateAsync mit Vergleichen und Tauschen,
-- D-0010) und Verzeichnis im Händlerregal (VendorShelf). Reihenfolge so, dass nie zwei Besitzer entstehen:
--   Verkauf: Stück zuerst aus dem Profil nehmen, dann Registry, dann Regal, zuletzt Gold.
--   Kauf:    Gold zuerst abziehen (Treuhand), dann Registry, dann Stück ins Profil, zuletzt Regal.
-- Schlägt ein späterer Schritt fehl, wird rückabgewickelt. Pro Spieler läuft höchstens ein Unikat-Vorgang.
-- Der Spielerzugriff läuft über einen Holder (Profil im Dienst, Speicher im Test).
-- Tests: tests/VendorTrade.spec.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local MerchantRules = require(ReplicatedStorage.Shared.MerchantRules)
local UniqueItemRules = require(script.Parent.UniqueItemRules)
local UniqueItems = require(script.Parent.UniqueItems)
local VendorShelf = require(script.Parent.VendorShelf)

type State = InventoryRules.State

-- Zugriff auf den Inventarzustand eines Spielers. get liefert nil, wenn das Profil nicht (mehr) aktiv ist.
export type Holder = {
	userId: number,
	get: () -> State?,
	set: (State) -> (),
}

export type Deps = {
	items: ItemCatalog.Config,
	merchants: MerchantRules.Config,
	registry: UniqueItems.Service,
	shelf: VendorShelf.Shelf,
	now: () -> number,
}

export type ShelfListing = {
	uid: string,
	item: ItemCatalog.Instance, -- mit uid, ohne id
	price: number,
}

export type Trader = {
	buy: (
		holder: Holder,
		vendorId: string,
		listingId: string,
		amount: number,
		discount: number
	) -> (boolean, string, number?),
	sell: (
		holder: Holder,
		vendorId: string,
		itemId: string,
		amount: number,
		discount: number
	) -> (boolean, string, number?),
	buyUnique: (
		holder: Holder,
		vendorId: string,
		uid: string,
		discount: number
	) -> (boolean, string, number?),
	sellUnique: (
		holder: Holder,
		vendorId: string,
		itemId: string,
		discount: number
	) -> (boolean, string, number?),
	shelfListings: (vendorId: string, discount: number) -> { ShelfListing },
}

local VendorTrade = {}

local LOG_PREFIX = "[VendorTrade]"

local function playerOwner(userId: number): UniqueItemRules.Owner
	return { kind = "player", id = tostring(userId) }
end

local function vendorOwner(vendorId: string): UniqueItemRules.Owner
	return { kind = "vendor", id = vendorId }
end

-- Legt ein Stück ohne Kapazitätsprüfung zurück ins Inventar (Rückabwicklung darf nie verlieren).
local function forceRestore(state: State, item: ItemCatalog.Instance): State
	local result: State = {
		gold = state.gold,
		stacks = state.stacks,
		items = table.clone(state.items),
		equipment = state.equipment,
		uniques = table.clone(state.uniques),
		nextId = state.nextId,
	}
	table.insert(result.items, item)
	if item.uid then
		result.uniques[item.uid] = true
	end
	return result
end

function VendorTrade.new(deps: Deps): Trader
	local items, merchants, registry, shelf = deps.items, deps.merchants, deps.registry, deps.shelf
	local busy: { [number]: boolean } = {}
	local trader = {} :: Trader

	function trader.buy(
		holder: Holder,
		vendorId: string,
		listingId: string,
		amount: number,
		discount: number
	): (boolean, string, number?)
		local state = holder.get()
		if state == nil then
			return false, "notLoaded", nil
		end
		local result, code, cost =
			MerchantRules.buy(items, merchants, state, vendorId, listingId, amount, discount)
		if result == nil then
			return false, code, nil
		end
		holder.set(result)
		return true, "ok", cost
	end

	function trader.sell(
		holder: Holder,
		vendorId: string,
		itemId: string,
		amount: number,
		discount: number
	): (boolean, string, number?)
		local state = holder.get()
		if state == nil then
			return false, "notLoaded", nil
		end
		local result, code, gain =
			MerchantRules.sell(items, merchants, state, vendorId, itemId, amount, discount)
		if result == nil then
			return false, code, nil
		end
		holder.set(result)
		return true, "ok", gain
	end

	-- Gold zurückgeben (Rückabwicklung); ohne aktives Profil bleibt nur die Warnung.
	local function refund(holder: Holder, amount: number)
		local state = holder.get()
		if state == nil then
			warn(
				string.format(
					"%s Erstattung von %d Gold für %d nicht möglich",
					LOG_PREFIX,
					amount,
					holder.userId
				)
			)
			return
		end
		local back = InventoryRules.addGold(items, state, amount)
		if back then
			holder.set(back)
		end
	end

	local function undoTransfer(
		uid: string,
		from: UniqueItemRules.Owner,
		to: UniqueItemRules.Owner,
		tag: string
	)
		local record, err = registry.transfer(uid, {
			expected = from,
			to = to,
			reason = "undo:" .. tag,
			via = if to.kind == "player" then "vendor" else nil,
		})
		if record == nil then
			warn(
				string.format(
					"%s Rückabwicklung von %s fehlgeschlagen: %s",
					LOG_PREFIX,
					uid,
					tostring(err)
				)
			)
		end
	end

	function trader.buyUnique(
		holder: Holder,
		vendorId: string,
		uid: string,
		discount: number
	): (boolean, string, number?)
		if merchants.vendors[vendorId] == nil then
			return false, "unknownVendor", nil
		end
		if busy[holder.userId] then
			return false, "busy", nil
		end
		busy[holder.userId] = true
		local ok, code, price = (function(): (boolean, string, number?)
			local listed, listErr = shelf.list(vendorId)
			if listed == nil then
				return false, if listErr == "storeError" then "unavailable" else "invalid", nil
			end
			local entry = listed[uid]
			if entry == nil then
				return false, "notListed", nil
			end
			local inst = ItemCatalog.newUnique(items, entry.templateId, uid)
			if inst == nil then
				return false, "invalid", nil
			end
			local cost = MerchantRules.uniqueBuyPrice(
				merchants,
				ItemCatalog.instanceValue(items, inst),
				discount
			)
			local state = holder.get()
			if state == nil then
				return false, "notLoaded", nil
			end
			local paid, payCode = InventoryRules.removeGold(state, cost)
			if paid == nil then
				return false, payCode, nil
			end
			if select(1, InventoryRules.addItem(items, paid, inst)) == nil then
				return false, "noSpace", nil
			end
			holder.set(paid) -- Treuhand: Gold ist abgezogen, bevor die Registry gefragt wird
			local tag = string.format("buy:%s:%d:%d", vendorId, holder.userId, deps.now())
			local record, err = registry.transfer(uid, {
				expected = vendorOwner(vendorId),
				to = playerOwner(holder.userId),
				reason = tag,
				via = "vendor",
			})
			if record == nil then
				refund(holder, cost)
				if err == "ownerMismatch" or err == "destroyed" then
					shelf.remove(vendorId, uid) -- veraltetes Regal bereinigen
					return false, "soldOut", nil
				end
				return false, if err == "storeError" then "unavailable" else (err or "invalid"), nil
			end
			local after = holder.get()
			local added: State? = nil
			if after ~= nil then
				added = select(1, InventoryRules.addItem(items, after, inst))
			end
			if added == nil then
				-- Spieler weg oder Inventar inzwischen voll: Stück zurück zum Händler, Gold zurück.
				undoTransfer(uid, playerOwner(holder.userId), vendorOwner(vendorId), tag)
				refund(holder, cost)
				return false, if after == nil then "notLoaded" else "noSpace", nil
			end
			holder.set(added)
			local removed = shelf.remove(vendorId, uid)
			if not removed then
				warn(string.format("%s Regal %s: %s blieb eingetragen", LOG_PREFIX, vendorId, uid))
			end
			return true, "ok", cost
		end)()
		busy[holder.userId] = nil
		return ok, code, price
	end

	function trader.sellUnique(
		holder: Holder,
		vendorId: string,
		itemId: string,
		discount: number
	): (boolean, string, number?)
		if merchants.vendors[vendorId] == nil then
			return false, "unknownVendor", nil
		end
		if busy[holder.userId] then
			return false, "busy", nil
		end
		busy[holder.userId] = true
		local ok, code, gain = (function(): (boolean, string, number?)
			local state = holder.get()
			if state == nil then
				return false, "notLoaded", nil
			end
			local item = InventoryRules.findItem(state, itemId)
			if item == nil or item.kind ~= "unique" or item.uid == nil then
				return false, "notFound", nil
			end
			local uid: string = item.uid
			local listed, listErr = shelf.list(vendorId)
			if listed == nil then
				return false, if listErr == "storeError" then "unavailable" else "invalid", nil
			end
			local count = 0
			for _ in listed do
				count += 1
			end
			if count >= merchants.uniqueMax then
				return false, "shelfFull", nil
			end
			local price = MerchantRules.uniqueSellPrice(
				merchants,
				ItemCatalog.instanceValue(items, item),
				discount
			)
			local removed = InventoryRules.removeItem(state, itemId, false)
			if removed == nil then
				return false, "notFound", nil
			end
			holder.set(removed) -- Stück verlässt das Profil, bevor die Registry geändert wird
			local tag = string.format("sell:%s:%d:%d", vendorId, holder.userId, deps.now())
			local record, err = registry.transfer(uid, {
				expected = playerOwner(holder.userId),
				to = vendorOwner(vendorId),
				reason = tag,
			})
			local function restore()
				local current = holder.get()
				if current == nil then
					warn(
						string.format(
							"%s Stück %s von %d nicht zurückgelegt (Profil weg)",
							LOG_PREFIX,
							uid,
							holder.userId
						)
					)
					return
				end
				holder.set(forceRestore(current, item))
			end
			if record == nil then
				if err == "ownerMismatch" or err == "destroyed" then
					-- Die Registry sagt: gehört dem Spieler nicht (mehr). Das Stück im Profil war ein Phantom
					-- und bleibt entfernt (keine Duplikate).
					warn(
						string.format(
							"%s Stück %s gehörte %d nicht mehr",
							LOG_PREFIX,
							uid,
							holder.userId
						)
					)
					return false, "notOwner", nil
				end
				restore()
				return false, if err == "storeError" then "unavailable" else (err or "invalid"), nil
			end
			local listedOk, listCode = shelf.add(vendorId, uid, {
				templateId = item.templateId or "",
				since = deps.now(),
				from = UniqueItemRules.ownerKey(playerOwner(holder.userId)),
			}, merchants.uniqueMax)
			if not listedOk and listCode == "full" then
				undoTransfer(uid, vendorOwner(vendorId), playerOwner(holder.userId), tag)
				restore()
				return false, "shelfFull", nil
			elseif not listedOk then
				warn(
					string.format(
						"%s Regal %s: %s fehlt im Verzeichnis (%s)",
						LOG_PREFIX,
						vendorId,
						uid,
						listCode
					)
				)
			end
			local current = holder.get()
			if current ~= nil then
				local paid = InventoryRules.addGold(items, current, price)
				if paid then
					holder.set(paid)
				end
			end
			return true, "ok", price
		end)()
		busy[holder.userId] = nil
		return ok, code, gain
	end

	function trader.shelfListings(vendorId: string, discount: number): { ShelfListing }
		local result: { ShelfListing } = {}
		local listed = shelf.list(vendorId)
		if listed == nil then
			return result
		end
		for uid, entry in listed do
			local inst = ItemCatalog.newUnique(items, entry.templateId, uid)
			if inst then
				table.insert(result, {
					uid = uid,
					item = inst,
					price = MerchantRules.uniqueBuyPrice(
						merchants,
						ItemCatalog.instanceValue(items, inst),
						discount
					),
				})
			end
		end
		table.sort(result, function(a, b)
			return a.uid < b.uid
		end)
		return result
	end

	return trader
end

return VendorTrade

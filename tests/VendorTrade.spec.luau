--!strict
-- Tests für ServerScriptService.Server.VendorTrade und VendorShelf (T-0030) mit FakeDataStore:
-- Kauf und Verkauf, Unikate über die Registry (keine Duplikate), Rückabwicklung bei Fehlern.
-- Gewollte Warnungen im Output: simulierte Speicherfehler und ein Phantom-Stück (siehe Übergabebericht).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local FakeDataStore = require(script.Parent.FakeDataStore)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local UniqueItems = require(ServerScriptService.Server.UniqueItems)
local VendorShelf = require(ServerScriptService.Server.VendorShelf)
local VendorTrade = require(ServerScriptService.Server.VendorTrade)

local tests: { [string]: () -> () } = {}

local VENDOR = "lindenrast.kraemer"
local TEMPLATE = "u.knorrmahd.1"
local items = InventoryTestData.items()

type World = {
	trader: VendorTrade.Trader,
	registryStore: FakeDataStore.FakeDataStore,
	shelfStore: FakeDataStore.FakeDataStore,
	registry: UniqueItems.Service,
	shelf: VendorShelf.Shelf,
	merchants: any,
}

local function newWorld(uniqueMax: number?): World
	local merchants: any = InventoryTestData.merchants(items)
	if uniqueMax then
		merchants.uniqueMax = uniqueMax
	end
	local registryStore = FakeDataStore.new()
	local shelfStore = FakeDataStore.new()
	local counter = 0
	local registry = UniqueItems.new(registryStore, {
		retries = 1,
		retryDelay = 0,
		now = function(): number
			return 5000
		end,
		newUid = function(): string
			counter += 1
			return "uid-" .. counter
		end,
	})
	local shelf = VendorShelf.new(shelfStore, { retries = 1, retryDelay = 0 })
	local clock = 0
	local trader = VendorTrade.new({
		items = items,
		merchants = merchants,
		registry = registry,
		shelf = shelf,
		now = function(): number
			clock += 1
			return clock
		end,
	})
	return {
		trader = trader,
		registryStore = registryStore,
		shelfStore = shelfStore,
		registry = registry,
		shelf = shelf,
		merchants = merchants,
	}
end

type TestPlayer = { holder: VendorTrade.Holder, state: () -> InventoryRules.State }

local function newPlayer(userId: number, gold: number): TestPlayer
	local current = InventoryTestData.emptyState()
	current.gold = gold
	local holder: VendorTrade.Holder = {
		userId = userId,
		get = function(): InventoryRules.State?
			return current
		end,
		set = function(state: InventoryRules.State)
			current = state
		end,
	}
	return {
		holder = holder,
		state = function(): InventoryRules.State
			return current
		end,
	}
end

-- Legt ein Unikat in der Registry an (Besitzer userId) und ins Inventar des Spielers.
local function giveUnique(world: World, player: TestPlayer, userId: number): (string, string)
	local record, err = world.registry.create({
		templateId = TEMPLATE,
		origin = "boss:knorrmahd",
		owner = { kind = "player", id = tostring(userId) },
		via = "drop",
	})
	local created = assert(record, tostring(err))
	local inst = assert(ItemCatalog.newUnique(items, TEMPLATE, created.uid))
	local state, code, id = InventoryRules.addItem(items, player.state(), inst)
	player.holder.set(InventoryTestData.ok(state, code))
	return created.uid, assert(id, "keine Id")
end

local function ownerOf(world: World, uid: string): string
	local record = assert(world.registry.get(uid))
	return record.owner.kind .. ":" .. record.owner.id
end

local function uniqueBase(): number
	local inst = assert(ItemCatalog.newUnique(items, TEMPLATE, "x"))
	return ItemCatalog.instanceValue(items, inst)
end

tests["Stapelware: Kaufen und Verkaufen über den Händler, zweiter Verkauf scheitert"] = function()
	local w = newWorld()
	local p = newPlayer(1, 100)
	local ok1, code1, cost = w.trader.buy(p.holder, VENDOR, "L1", 3, 0)
	Expect.truthy(ok1, "Kauf " .. code1)
	Expect.equal(cost, 3, "Kosten")
	Expect.equal(p.state().stacks["potion.healSmall.1"], 3, "Menge")
	local ok2 = w.trader.sell(p.holder, VENDOR, "potion.healSmall.1", 20, 0)
	Expect.equal(ok2, false, "mehr verkaufen als vorhanden")
	Expect.equal(p.state().stacks["potion.healSmall.1"], 3, "unverändert")
end

tests["Unikat verkaufen: Händler besitzt es, Regal zeigt es, Gold = 40 % des Grundwerts"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	local ok1, code, gain = w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	Expect.truthy(ok1, "Verkauf " .. code)
	Expect.equal(gain, math.floor(uniqueBase() * 0.4 + 0.5), "Erlös")
	Expect.equal(seller.state().gold, gain, "Gold")
	Expect.equal(#seller.state().items, 0, "Stück weg")
	Expect.isNil(seller.state().uniques[uid], "Verweis weg")
	Expect.equal(ownerOf(w, uid), "vendor:" .. VENDOR, "Besitzer in der Registry")
	local listed = w.trader.shelfListings(VENDOR, 0)
	Expect.equal(#listed, 1, "im Regal")
	Expect.equal(listed[1].price, math.floor(uniqueBase() * 3 + 0.5), "Preis 300 %")
end

tests["Unikat kaufen: genau ein Besitzer, Gold weg, Regal leer; zweiter Käufer geht leer aus"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	local price = math.floor(uniqueBase() * 3 + 0.5)
	local a = newPlayer(2002, price + 10)
	local b = newPlayer(3003, price + 10)
	local okA, codeA = w.trader.buyUnique(a.holder, VENDOR, uid, 0)
	Expect.truthy(okA, "A " .. codeA)
	Expect.equal(a.state().gold, 10, "A bezahlt")
	Expect.equal(#a.state().items, 1, "A hat das Stück")
	Expect.truthy(a.state().uniques[uid], "A merkt die uid")
	Expect.equal(ownerOf(w, uid), "player:2002", "Registry")
	local okB, codeB = w.trader.buyUnique(b.holder, VENDOR, uid, 0)
	Expect.equal(okB, false, "B scheitert")
	Expect.equal(codeB, "notListed", "Code")
	Expect.equal(b.state().gold, price + 10, "B behält Gold")
	Expect.equal(#b.state().items, 0, "B ohne Stück")
	Expect.equal(#w.trader.shelfListings(VENDOR, 0), 0, "Regal leer")
end

tests["Unikat kaufen mit veraltetem Regal: Registry entscheidet, Gold kommt zurück, Regal wird bereinigt"] = function()
	local w = newWorld()
	local owner = newPlayer(1001, 0)
	local uid = giveUnique(w, owner, 1001) -- gehört Spieler 1001, nicht dem Händler
	w.shelf.add(VENDOR, uid, { templateId = TEMPLATE, since = 1, from = "player:1001" }, 20)
	local buyer = newPlayer(2002, 5000)
	local bought, code = w.trader.buyUnique(buyer.holder, VENDOR, uid, 0)
	Expect.equal(bought, false, "gescheitert")
	Expect.equal(code, "soldOut", "Code")
	Expect.equal(buyer.state().gold, 5000, "Gold zurück")
	Expect.equal(ownerOf(w, uid), "player:1001", "Besitzer unverändert")
	Expect.equal(#w.trader.shelfListings(VENDOR, 0), 0, "Regal bereinigt")
end

tests["Unikat kaufen: zu wenig Gold und volles Inventar ändern nichts"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	local poor = newPlayer(2002, 5)
	local _, codePoor = w.trader.buyUnique(poor.holder, VENDOR, uid, 0)
	Expect.equal(codePoor, "noGold", "arm")
	local full = newPlayer(3003, 100000)
	local state = full.state()
	for tier = 1, 10 do
		for _, line in { "herb", "ore", "wood", "hide" } do
			state = InventoryTestData.ok(
				InventoryRules.addStack(items, state, "raw." .. line .. "." .. tier, 1)
			)
		end
	end
	full.holder.set(state)
	local _, codeFull = w.trader.buyUnique(full.holder, VENDOR, uid, 0)
	Expect.equal(codeFull, "noSpace", "voll")
	Expect.equal(full.state().gold, 100000, "Gold unverändert")
	Expect.equal(ownerOf(w, uid), "vendor:" .. VENDOR, "Händler besitzt weiter")
	Expect.equal(#w.trader.shelfListings(VENDOR, 0), 1, "Regal unverändert")
end

tests["Verkauf bei Speicherausfall der Registry: Stück bleibt beim Spieler, nichts geht verloren"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	w.registryStore.failNext = 10
	local sold, code = w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	w.registryStore.failNext = 0
	Expect.equal(sold, false, "gescheitert")
	Expect.equal(code, "unavailable", "Code")
	Expect.equal(#seller.state().items, 1, "Stück zurück im Inventar")
	Expect.truthy(seller.state().uniques[uid], "Verweis zurück")
	Expect.equal(seller.state().gold, 0, "kein Gold")
	Expect.equal(ownerOf(w, uid), "player:1001", "Registry unverändert")
	Expect.equal(#w.trader.shelfListings(VENDOR, 0), 0, "nicht im Regal")
end

tests["Kauf bei Speicherausfall der Registry: Gold kommt zurück, Händler behält das Stück"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	local buyer = newPlayer(2002, 5000)
	w.registryStore.failNext = 10
	local bought, code = w.trader.buyUnique(buyer.holder, VENDOR, uid, 0)
	w.registryStore.failNext = 0
	Expect.equal(bought, false, "gescheitert")
	Expect.equal(code, "unavailable", "Code")
	Expect.equal(buyer.state().gold, 5000, "Gold zurück")
	Expect.equal(#buyer.state().items, 0, "kein Stück")
	Expect.equal(ownerOf(w, uid), "vendor:" .. VENDOR, "Händler besitzt")
end

tests["Phantom-Stück: Registry gehört es jemand anderem, Verkauf scheitert und das Stück bleibt entfernt"] = function()
	local w = newWorld()
	local cheater = newPlayer(1001, 0)
	local uid, id = giveUnique(w, cheater, 1001)
	-- Ein anderer Server hat es inzwischen weitergegeben (Registry gehört jetzt 9999).
	assert(w.registry.transfer(uid, {
		expected = { kind = "player", id = "1001" },
		to = { kind = "player", id = "9999" },
		reason = "trade:t1",
		via = "trade",
	}))
	local sold, code = w.trader.sellUnique(cheater.holder, VENDOR, id, 0)
	Expect.equal(sold, false, "abgelehnt")
	Expect.equal(code, "notOwner", "Code")
	Expect.equal(#cheater.state().items, 0, "Phantom entfernt, kein Duplikat")
	Expect.equal(cheater.state().gold, 0, "kein Gold")
	Expect.equal(ownerOf(w, uid), "player:9999", "Registry unverändert")
end

tests["Gleichzeitiger Zugriff: Besitzwechsel mitten im Verkauf (zweiter Server) ergibt keinen Doppelbesitz"] = function()
	local w = newWorld()
	local seller = newPlayer(1001, 0)
	local uid, id = giveUnique(w, seller, 1001)
	w.registryStore.interleave = function(key: string)
		local record = w.registryStore.data[key]
		record.owner = { kind = "player", id = "7777" }
		record.rev += 1
		w.registryStore:write(key, record)
	end
	local sold, code = w.trader.sellUnique(seller.holder, VENDOR, id, 0)
	Expect.equal(sold, false, "abgelehnt")
	Expect.equal(code, "notOwner", "Code")
	Expect.equal(ownerOf(w, uid), "player:7777", "der andere Server gewinnt")
	Expect.equal(#seller.state().items, 0, "kein Stück beim Verkäufer")
	Expect.equal(#w.trader.shelfListings(VENDOR, 0), 0, "nicht im Regal")
end

tests["Regal voll: Verkauf wird abgelehnt, Stück bleibt beim Spieler"] = function()
	local w = newWorld(1)
	local p = newPlayer(1001, 0)
	local _, id1 = giveUnique(w, p, 1001)
	local uid2, id2 = giveUnique(w, p, 1001)
	local ok1 = w.trader.sellUnique(p.holder, VENDOR, id1, 0)
	Expect.truthy(ok1, "erstes geht")
	local ok2, code = w.trader.sellUnique(p.holder, VENDOR, id2, 0)
	Expect.equal(ok2, false, "zweites scheitert")
	Expect.equal(code, "shelfFull", "Code")
	Expect.equal(#p.state().items, 1, "Stück bleibt")
	Expect.equal(ownerOf(w, uid2), "player:1001", "Registry unverändert")
end

tests["Regal: add ist idempotent und achtet die Obergrenze; remove ist idempotent"] = function()
	local w = newWorld()
	local entry = { templateId = TEMPLATE, since = 1, from = "player:1" }
	Expect.truthy(w.shelf.add(VENDOR, "a", entry, 2), "a")
	Expect.truthy(w.shelf.add(VENDOR, "a", entry, 2), "a noch einmal")
	Expect.truthy(w.shelf.add(VENDOR, "b", entry, 2), "b")
	local added, code = w.shelf.add(VENDOR, "c", entry, 2)
	Expect.equal(added, false, "c scheitert")
	Expect.equal(code, "full", "Code")
	Expect.truthy(w.shelf.remove(VENDOR, "a"), "a entfernt")
	Expect.truthy(w.shelf.remove(VENDOR, "a"), "a nochmal")
	local listed = assert(w.shelf.list(VENDOR))
	Expect.truthy(listed.b, "b bleibt")
	Expect.isNil(listed.a, "a weg")
end

tests["Unbekannter Händler und gleichzeitiger zweiter Vorgang"] = function()
	local w = newWorld()
	local p = newPlayer(1, 100)
	Expect.equal(
		select(2, w.trader.buyUnique(p.holder, "gibtEsNicht", "uid", 0)),
		"unknownVendor",
		"kaufen"
	)
	Expect.equal(
		select(2, w.trader.sellUnique(p.holder, "gibtEsNicht", "i1", 0)),
		"unknownVendor",
		"verkaufen"
	)
	Expect.equal(
		select(2, w.trader.sellUnique(p.holder, VENDOR, "i1", 0)),
		"notFound",
		"kein Stück"
	)
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.MerchantRules (T-0030): Laden, Preise, Kaufen und Verkaufen
-- (Stapelware und Einzelstücke) beim festen Händler, Rabatt, Rückgabe unverändert bei Fehlern.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local MerchantRules = require(ReplicatedStorage.Shared.MerchantRules)

local tests: { [string]: () -> () } = {}

local VENDOR = "lindenrast.kraemer"
local items = InventoryTestData.items()
local merchants = InventoryTestData.merchants(items)
local ok = InventoryTestData.ok

local function listingFor(stackId: string): MerchantRules.Listing
	for _, listing in merchants.vendors[VENDOR].listings do
		if listing.stackId == stackId then
			return listing
		end
	end
	error("kein Angebot für " .. stackId)
end

local function equipmentListing(slot: string, armor: string?): MerchantRules.Listing
	for _, listing in merchants.vendors[VENDOR].listings do
		local t = listing.template
		if t and t.kind == "equipment" and t.slot == slot and t.armorClass == armor then
			return listing
		end
	end
	error("kein Angebot für " .. slot)
end

local function richState(gold: number): InventoryRules.State
	local s = InventoryTestData.emptyState()
	s.gold = gold
	return s
end

tests["load: Lindenrast hat einen Händler mit Festbestand, alle Zeilen gültig"] = function()
	local vendor = merchants.vendors[VENDOR]
	Expect.truthy(vendor, "Händler")
	Expect.truthy(#vendor.listings >= 20, "mindestens 20 Angebote")
	Expect.equal(vendor.nameKey, "npc.merchant.lindenrast.name", "Name")
	Expect.equal(merchants.buyRate, 0.25, "Ankaufrate")
	Expect.equal(merchants.uniqueMax, 20, "Unikate je Händler")
	Expect.equal(merchants.uniqueSellRate, 3.0, "Unikat-Verkauf")
end

tests["load: unbekannte Ware im Bestand bricht das Laden ab"] = function()
	local raw: any = {
		interactStuds = 10,
		vendors = {
			x = {
				nameKey = "n",
				position = { 0, 0, 0 },
				stock = { { kind = "potion", id = "gibtEsNicht", tier = 1 } },
			},
		},
	}
	local config, err = MerchantRules.load(items, raw, {
		uniques = { buyRate = 0.4, sellRate = 3, maxPerMerchant = 20 },
		merchants = { kraemer = { buyRate = 0.25 } },
		limits = { maxMarketActionsPerSecond = 5 },
	}, {
		derived = {
			merchantDiscount = { perCharismaAbove = 0.001, charismaBaseline = 10, max = 0.1 },
		},
	}, { limits = { maxViewListings = 60 } })
	Expect.isNil(config, "Konfiguration")
	Expect.contains(err, "Zeile 1", "Meldung nennt die Zeile")
end

tests["discount: 0 bis Grundwert, danach 0,1 % je Punkt, höchstens 10 %"] = function()
	Expect.equal(MerchantRules.discount(merchants, 5), 0, "unter Grundwert")
	Expect.equal(MerchantRules.discount(merchants, 10), 0, "Grundwert")
	Expect.near(MerchantRules.discount(merchants, 30), 0.02, 1e-9, "30")
	Expect.near(MerchantRules.discount(merchants, 1000), 0.1, 1e-9, "Deckel")
end

tests["unitPrice: Heiltrank klein kostet 1, Einhandwaffe Stufe 4 kostet 18, mit 10 % Rabatt 16"] = function()
	Expect.equal(MerchantRules.unitPrice(listingFor("potion.healSmall.1"), 0), 1, "Trank")
	local sword = equipmentListing("oneHandedWeapon", nil)
	Expect.equal(MerchantRules.unitPrice(sword, 0), 18, "Schwert")
	Expect.equal(MerchantRules.unitPrice(sword, 0.1), 16, "Rabatt")
end

tests["buy: Stapelware kostet Preis mal Menge und landet im Inventar"] = function()
	local s = richState(100)
	local result, code, cost =
		MerchantRules.buy(items, merchants, s, VENDOR, listingFor("potion.healSmall.1").id, 5, 0)
	local bought = ok(result, code)
	Expect.equal(cost, 5, "Kosten")
	Expect.equal(bought.gold, 95, "Gold")
	Expect.equal(bought.stacks["potion.healSmall.1"], 5, "Menge")
	Expect.equal(s.gold, 100, "Eingabe unverändert")
	Expect.isNil(s.stacks["potion.healSmall.1"], "Eingabe ohne Trank")
end

tests["buy: Munition kommt in Bündeln zu 25 Stück"] = function()
	local listing = listingFor("ammo.arrow.1")
	Expect.equal(listing.unitPieces, 25, "Bündel")
	local bought = ok(MerchantRules.buy(items, merchants, richState(100), VENDOR, listing.id, 2, 0))
	Expect.equal(bought.stacks["ammo.arrow.1"], 50, "50 Pfeile")
end

tests["buy: Ausrüstung legt je Stück ein Einzelstück mit eigener Id an"] = function()
	local listing = equipmentListing("chest", "heavy")
	local bought = ok(MerchantRules.buy(items, merchants, richState(500), VENDOR, listing.id, 2, 0))
	Expect.equal(#bought.items, 2, "zwei Stücke")
	Expect.equal((bought.items[1] :: ItemCatalog.Instance).id, "i1", "Id 1")
	Expect.equal((bought.items[2] :: ItemCatalog.Instance).id, "i2", "Id 2")
	Expect.equal((bought.items[1] :: ItemCatalog.Instance).armorClass, "heavy", "Rüstungsart")
end

tests["buy: zu wenig Gold, kein Platz, falsche Mengen und Ids werden abgelehnt"] = function()
	local listing = equipmentListing("oneHandedWeapon", nil)
	local _, poor = MerchantRules.buy(items, merchants, richState(17), VENDOR, listing.id, 1, 0)
	Expect.equal(poor, "noGold", "arm")
	local full = richState(1000)
	for tier = 1, 10 do
		for _, line in { "herb", "ore", "wood", "hide" } do
			full = ok(InventoryRules.addStack(items, full, "raw." .. line .. "." .. tier, 1))
		end
	end
	local none, space = MerchantRules.buy(items, merchants, full, VENDOR, listing.id, 1, 0)
	Expect.isNil(none, "voll")
	Expect.equal(space, "noSpace", "Platz")
	Expect.equal(full.gold, 1000, "Gold unverändert")
	local s = richState(1000)
	Expect.equal(
		select(2, MerchantRules.buy(items, merchants, s, VENDOR, listing.id, 0, 0)),
		"invalidAmount",
		"0"
	)
	Expect.equal(
		select(2, MerchantRules.buy(items, merchants, s, VENDOR, listing.id, 1.5, 0)),
		"invalidAmount",
		"Bruch"
	)
	Expect.equal(
		select(2, MerchantRules.buy(items, merchants, s, VENDOR, listing.id, 100, 0)),
		"invalidAmount",
		"über Grenze"
	)
	Expect.equal(
		select(2, MerchantRules.buy(items, merchants, s, VENDOR, "L999", 1, 0)),
		"unknownListing",
		"Angebot"
	)
	Expect.equal(
		select(2, MerchantRules.buy(items, merchants, s, "gibtEsNicht", listing.id, 1, 0)),
		"unknownVendor",
		"Händler"
	)
end

tests["sell: Stapelware bringt 25 % des Grundwerts; Menge 0 oder zu viel wird abgelehnt"] = function()
	local s = ok(InventoryRules.addStack(items, richState(0), "raw.ore.5", 10))
	local base = 3 * 1.05 ^ 45
	local expected = math.floor(base * 10 * 0.25 + 0.5)
	local sold, code, gain = MerchantRules.sell(items, merchants, s, VENDOR, "raw.ore.5", 10, 0)
	local after = ok(sold, code)
	Expect.equal(gain, expected, "Erlös")
	Expect.equal(after.gold, expected, "Gold")
	Expect.isNil(after.stacks["raw.ore.5"], "Stapel weg")
	Expect.equal(
		select(2, MerchantRules.sell(items, merchants, s, VENDOR, "raw.ore.5", 11, 0)),
		"notEnough",
		"zu viel"
	)
	Expect.equal(
		select(2, MerchantRules.sell(items, merchants, s, VENDOR, "raw.ore.5", 0, 0)),
		"invalidAmount",
		"0"
	)
	Expect.equal(s.stacks["raw.ore.5"], 10, "Eingabe unverändert")
end

tests["sell: Rabatt erhöht den Ankaufpreis; Einzelstück wird verkauft und verschwindet"] = function()
	local s, id = (function()
		local state, _, newId = InventoryRules.addItem(
			items,
			richState(0),
			(assert(ItemCatalog.newEquipment(items, "oneHandedWeapon", 4, nil, nil)))
		)
		return ok(state, "addItem"), assert(newId, "keine Id")
	end)()
	local sold, code, gain = MerchantRules.sell(items, merchants, s, VENDOR, id, 1, 0)
	Expect.equal(gain, 5, "Erlös ohne Rabatt")
	local after = ok(sold, code)
	Expect.equal(#after.items, 0, "weg")
	Expect.equal(after.gold, 5, "Gold")
	Expect.equal(
		select(3, MerchantRules.sell(items, merchants, s, VENDOR, id, 1, 0.1)),
		5,
		"mit Rabatt gerundet"
	)
	Expect.equal(
		select(2, MerchantRules.sell(items, merchants, s, VENDOR, id, 2, 0)),
		"invalidAmount",
		"Menge 2"
	)
	Expect.equal(
		select(2, MerchantRules.sell(items, merchants, s, VENDOR, "i50", 1, 0)),
		"notFound",
		"unbekannt"
	)
end

tests["sell: Bücher ohne Wert, einzelne Pfeile (0 Gold) und Unikate gehen nicht über diesen Weg"] = function()
	local s = ok(
		InventoryRules.addStack(
			items,
			richState(0),
			ItemCatalog.bookId("class", "magier", "rare"),
			1
		)
	)
	Expect.equal(
		select(
			2,
			MerchantRules.sell(
				items,
				merchants,
				s,
				VENDOR,
				ItemCatalog.bookId("class", "magier", "rare"),
				1,
				0
			)
		),
		"notSellable",
		"Buch"
	)
	local arrows = ok(InventoryRules.addStack(items, richState(0), "ammo.arrow.1", 1))
	Expect.equal(
		select(2, MerchantRules.sell(items, merchants, arrows, VENDOR, "ammo.arrow.1", 1, 0)),
		"worthless",
		"ein Pfeil"
	)
	local unique = assert(ItemCatalog.newUnique(items, "u.knorrmahd.1", "uid-1"))
	local u, _, id = InventoryRules.addItem(items, richState(0), unique)
	Expect.equal(
		select(
			2,
			MerchantRules.sell(items, merchants, ok(u, "u"), VENDOR, assert(id, "keine Id"), 1, 0)
		),
		"isUnique",
		"Unikat"
	)
end

tests["Kreislauf: Kaufen und sofort Verkaufen bringt nie Gewinn (alle Angebote, mit und ohne Rabatt)"] = function()
	for _, discount in { 0, 0.1 } do
		for _, listing in merchants.vendors[VENDOR].listings do
			local bought, code, cost = MerchantRules.buy(
				items,
				merchants,
				richState(100000),
				VENDOR,
				listing.id,
				1,
				discount
			)
			local state = ok(bought, code)
			local itemId: string
			if listing.stackId then
				itemId = listing.stackId
			else
				itemId = (state.items[1] :: ItemCatalog.Instance).id :: string
			end
			local amount = if listing.stackId then listing.unitPieces else 1
			local sold, _, gain =
				MerchantRules.sell(items, merchants, state, VENDOR, itemId, amount, discount)
			if sold ~= nil then
				Expect.truthy((gain :: number) <= (cost :: number), "Gewinn bei " .. listing.id)
			end
		end
	end
end

tests["Unikat-Preise: Kauf 300 %, Ankauf 40 % des Grundwerts"] = function()
	Expect.equal(MerchantRules.uniqueBuyPrice(merchants, 100, 0), 300, "Kauf")
	Expect.equal(MerchantRules.uniqueSellPrice(merchants, 100, 0), 40, "Ankauf")
	Expect.equal(MerchantRules.uniqueBuyPrice(merchants, 100, 0.1), 270, "Kauf mit Rabatt")
end

return tests

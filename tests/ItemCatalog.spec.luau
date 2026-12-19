--!strict
-- Tests für ReplicatedStorage.Shared.ItemCatalog (T-0030): Laden, Stapel-Ids, Grundwerte, Einzelstücke.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local TOLERANCE = 1e-9

local tests: { [string]: () -> () } = {}

tests["load: echte Daten laden, 40 Plätze und Stapelgrößen aus equipment.json"] = function()
	local c = InventoryTestData.items()
	Expect.equal(c.inventorySlots, 40, "Plätze")
	Expect.equal(c.stackSizes.material, 99, "Material")
	Expect.equal(c.stackSizes.consumable, 20, "Verbrauchsgut")
	Expect.equal(c.stackSizes.ammo, 200, "Munition")
end

tests["load: fehlende Datei und kaputte Werte werden gemeldet"] = function()
	local raw = InventoryTestData.raw()
	raw.market.values.item = nil
	local c, err = ItemCatalog.load(raw)
	Expect.isNil(c, "Katalog")
	Expect.contains(err, "market.json", "Meldung")
	local raw2 = InventoryTestData.raw()
	raw2.inventory.kindStackCategory.raw = "gibtEsNicht"
	local c2, err2 = ItemCatalog.load(raw2)
	Expect.isNil(c2, "Katalog 2")
	Expect.contains(err2, "kindStackCategory", "Meldung 2")
end

tests["info: Rohstoff Stufe 1 hat Grundwert 3 x 1,05^5 und Stapel 99"] = function()
	local c = InventoryTestData.items()
	local info = assert(ItemCatalog.info(c, "raw.herb.1"))
	Expect.equal(info.stackSize, 99, "Stapel")
	Expect.near(info.unitValue :: number, 3 * 1.05 ^ 5, TOLERANCE, "Wert")
end

tests["info: Zwischenprodukt ist 1,25 x Rohstoff"] = function()
	local c = InventoryTestData.items()
	local raw = assert(ItemCatalog.info(c, "raw.ore.3"))
	local mid = assert(ItemCatalog.info(c, "mid.bar.3"))
	Expect.near(mid.unitValue :: number, (raw.unitValue :: number) * 1.25, TOLERANCE, "Wert")
end

tests["info: Heiltrank klein Stufe 1 = 15 x 1,05^5 x 0,05, Stapel 20"] = function()
	local c = InventoryTestData.items()
	local info = assert(ItemCatalog.info(c, "potion.healSmall.1"))
	Expect.equal(info.stackSize, 20, "Stapel")
	Expect.near(info.unitValue :: number, 15 * 1.05 ^ 5 * 0.05, TOLERANCE, "Wert")
end

tests["info: Munition je Stück, Bündel 25, Stapel 200"] = function()
	local c = InventoryTestData.items()
	local info = assert(ItemCatalog.info(c, "ammo.arrow.1"))
	Expect.equal(info.stackSize, 200, "Stapel")
	Expect.equal(ItemCatalog.bundleSize(c, info), 25, "Bündel")
end

tests["info: Bücher stapeln, haben keinen Wert; Kerne ebenso"] = function()
	local c = InventoryTestData.items()
	local book = assert(ItemCatalog.info(c, ItemCatalog.bookId("class", "magier", "rare")))
	Expect.equal(book.b, "magier", "Klasse")
	Expect.equal(book.quality, "rare", "Qualität")
	Expect.equal(book.stackSize, 99, "Stapel")
	Expect.isNil(book.unitValue, "kein Wert")
	local core = assert(ItemCatalog.info(c, ItemCatalog.coreId("attunementStone")))
	Expect.isNil(core.unitValue, "Kern ohne Wert")
end

tests["info: ungültige Ids werden abgelehnt"] = function()
	local c = InventoryTestData.items()
	local bad: { any } = {
		"",
		5,
		"raw.herb.0",
		"raw.herb.11",
		"raw.herb.1.5",
		"raw.nichts.1",
		"potion.heal",
		"book.class.magier",
		"book.class.magier#gibtEsNicht",
		"book.spell.magier#rare",
		"raw.herb.1#rare",
		"core.unbekannt",
		string.rep("a", 80),
	}
	for _, id in bad do
		Expect.isNil(ItemCatalog.info(c, id), "Id " .. tostring(id))
	end
end

tests["Einzelstücke: Ausrüstung braucht Rüstungsart nur bei Rüstung"] = function()
	local c = InventoryTestData.items()
	Expect.truthy(ItemCatalog.newEquipment(c, "chest", 4, "heavy", nil), "Brust schwer")
	local noClass, err = ItemCatalog.newEquipment(c, "chest", 4, nil, nil)
	Expect.isNil(noClass, "Brust ohne Art")
	Expect.truthy(err, "Meldung")
	Expect.isNil(ItemCatalog.newEquipment(c, "oneHandedWeapon", 4, "heavy", nil), "Waffe mit Art")
	Expect.isNil(ItemCatalog.newEquipment(c, "oneHandedWeapon", 0, nil, nil), "Stufe 0")
	Expect.isNil(ItemCatalog.newEquipment(c, "oneHandedWeapon", 101, nil, nil), "Stufe 101")
	Expect.isNil(ItemCatalog.newEquipment(c, "kopfkissen", 4, nil, nil), "Platz")
end

tests["instanceValue: Einhandwaffe Stufe 4 gewöhnlich = 15 x 1,05^4"] = function()
	local c = InventoryTestData.items()
	local sword = assert(ItemCatalog.newEquipment(c, "oneHandedWeapon", 4, nil, nil))
	Expect.near(ItemCatalog.instanceValue(c, sword), 15 * 1.05 ^ 4, TOLERANCE, "Wert")
	local epic = assert(ItemCatalog.newEquipment(c, "oneHandedWeapon", 4, nil, "epic"))
	Expect.near(ItemCatalog.instanceValue(c, epic), 15 * 1.05 ^ 4 * 1.36 ^ 2, TOLERANCE, "episch")
end

tests["Werkzeug und Unikat aus Vorlage"] = function()
	local c = InventoryTestData.items()
	local tool = assert(ItemCatalog.newTool(c, "pickaxe", 1))
	Expect.equal(tool.itemLevel, 2, "Werkzeugstufe 1 = Stufe 2")
	Expect.isNil(ItemCatalog.newTool(c, "hammer", 1), "unbekannt")
	local unique = assert(ItemCatalog.newUnique(c, "u.knorrmahd.1", "uid-1"))
	Expect.equal(unique.uid, "uid-1", "uid")
	Expect.equal(unique.quality, "epic", "episch")
	Expect.equal(unique.minLevel, 10, "Mindeststufe")
	Expect.isNil(ItemCatalog.newUnique(c, "u.gibtEsNicht", "x"), "unbekannte Vorlage")
	Expect.truthy(ItemCatalog.checkInstance(c, unique), "gültig")
end

tests["isInstanceId trennt Instanz-Ids von Stapel-Ids"] = function()
	Expect.truthy(ItemCatalog.isInstanceId("i12"), "i12")
	Expect.equal(ItemCatalog.isInstanceId("raw.herb.1"), false, "Stapel")
	Expect.equal(ItemCatalog.isInstanceId("i"), false, "nur i")
	Expect.equal(ItemCatalog.isInstanceId(7), false, "Zahl")
end

return tests

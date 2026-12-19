--!strict
-- Tests für ReplicatedStorage.Shared.InventoryRules (T-0030): Gold, Stapel, Plätze, Einzelstücke, Ausrüsten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local tests: { [string]: () -> () } = {}

local items = InventoryTestData.items()
local ok = InventoryTestData.ok

local function sword(level: number): ItemCatalog.Instance
	return assert(ItemCatalog.newEquipment(items, "oneHandedWeapon", level, nil, nil))
end

local function piece(slot: string, level: number, armor: string?): ItemCatalog.Instance
	return assert(ItemCatalog.newEquipment(items, slot, level, armor, nil))
end

local function withItem(
	state: InventoryRules.State,
	inst: ItemCatalog.Instance
): (InventoryRules.State, string)
	local result, code, id = InventoryRules.addItem(items, state, inst)
	return ok(result, code), assert(id, "keine Id")
end

tests["Gold: addieren, abziehen, nie negativ, nur ganze Zahlen, Obergrenze"] = function()
	local s = InventoryTestData.emptyState()
	local plus = ok(InventoryRules.addGold(items, s, 50))
	Expect.equal(plus.gold, 50, "50")
	Expect.equal(s.gold, 0, "Eingabe unverändert")
	local none, code = InventoryRules.removeGold(plus, 51)
	Expect.isNil(none, "zu wenig")
	Expect.equal(code, "noGold", "Code")
	local minus = ok(InventoryRules.removeGold(plus, 20))
	Expect.equal(minus.gold, 30, "30")
	Expect.equal(select(2, InventoryRules.addGold(items, s, 1.5)), "invalidAmount", "Bruch")
	Expect.equal(select(2, InventoryRules.addGold(items, s, -1)), "invalidAmount", "negativ")
	Expect.equal(select(2, InventoryRules.removeGold(s, 0 / 0)), "invalidAmount", "NaN")
	Expect.equal(
		select(2, InventoryRules.addGold(items, s, items.maxGold + 1)),
		"goldCap",
		"Grenze"
	)
end

tests["Stapel: gleiche Ware stapelt, Rest geht in neuen Platz, Entfernen räumt auf"] = function()
	local s = InventoryTestData.emptyState()
	s = ok(InventoryRules.addStack(items, s, "raw.herb.1", 99))
	Expect.equal(InventoryRules.slotsUsed(items, s), 1, "99 = ein Platz")
	s = ok(InventoryRules.addStack(items, s, "raw.herb.1", 1))
	Expect.equal(s.stacks["raw.herb.1"], 100, "100 Stück")
	Expect.equal(InventoryRules.slotsUsed(items, s), 2, "100 = zwei Plätze")
	s = ok(InventoryRules.removeStack(s, "raw.herb.1", 100))
	Expect.isNil(s.stacks["raw.herb.1"], "Eintrag weg")
	Expect.equal(InventoryRules.slotsUsed(items, s), 0, "leer")
end

tests["Stapel: unbekannte Id, Menge 0 und zu viel entfernen werden abgelehnt"] = function()
	local s = InventoryTestData.emptyState()
	Expect.equal(
		select(2, InventoryRules.addStack(items, s, "raw.nichts.1", 1)),
		"unknownItem",
		"unbekannt"
	)
	Expect.equal(
		select(2, InventoryRules.addStack(items, s, "raw.herb.1", 0)),
		"invalidAmount",
		"0"
	)
	Expect.equal(
		select(2, InventoryRules.addStack(items, s, "raw.herb.1", 2.5)),
		"invalidAmount",
		"Bruch"
	)
	Expect.equal(select(2, InventoryRules.removeStack(s, "raw.herb.1", 1)), "notEnough", "leer")
end

tests["Plätze: 40 Plätze, danach noSpace; Eingabe bleibt unverändert"] = function()
	local s = InventoryTestData.emptyState()
	for tier = 1, 10 do
		s = ok(InventoryRules.addStack(items, s, "raw.herb." .. tier, 1))
		s = ok(InventoryRules.addStack(items, s, "raw.ore." .. tier, 1))
		s = ok(InventoryRules.addStack(items, s, "raw.wood." .. tier, 1))
		s = ok(InventoryRules.addStack(items, s, "raw.hide." .. tier, 1))
	end
	Expect.equal(InventoryRules.slotsFree(items, s), 0, "voll")
	local none, code = InventoryRules.addStack(items, s, "raw.crystal.1", 1)
	Expect.isNil(none, "kein Platz")
	Expect.equal(code, "noSpace", "Code")
	local more = ok(InventoryRules.addStack(items, s, "raw.herb.1", 98))
	Expect.equal(more.stacks["raw.herb.1"], 99, "auffüllen geht noch")
	Expect.equal(select(2, InventoryRules.addItem(items, s, sword(4))), "noSpace", "Einzelstück")
	Expect.equal(s.stacks["raw.herb.1"], 1, "Eingabe unverändert")
end

tests["Einzelstück: Id wird vergeben, Zähler steigt, Unikat merkt die uid"] = function()
	local s = InventoryTestData.emptyState()
	local a, idA = withItem(s, sword(4))
	local b, idB = withItem(a, sword(4))
	Expect.equal(idA, "i1", "erste Id")
	Expect.equal(idB, "i2", "zweite Id")
	Expect.equal(b.nextId, 3, "Zähler")
	local unique = assert(ItemCatalog.newUnique(items, "u.knorrmahd.1", "uid-9"))
	local c = withItem(b, unique)
	Expect.truthy(c.uniques["uid-9"], "uid gemerkt")
	local removed = ok(InventoryRules.removeItem(c, "i3", false))
	Expect.isNil(removed.uniques["uid-9"], "uid entfernt")
	Expect.equal(select(2, InventoryRules.removeItem(c, "i99", false)), "notFound", "unbekannt")
end

tests["Einzelstück: ungültige Instanz wird abgelehnt"] = function()
	local s = InventoryTestData.emptyState()
	local bad = sword(4)
	bad.slot = "kopfkissen"
	Expect.equal(select(2, InventoryRules.addItem(items, s, bad)), "unknownItem", "Platz")
end

tests["equip: Waffe kommt in die Haupthand und verlässt das Inventar"] = function()
	local s, id = withItem(InventoryTestData.emptyState(), sword(4))
	local result, code, key = InventoryRules.equip(items, s, { level = 10 }, id)
	local e = ok(result, code)
	Expect.equal(key, "mainHand", "Platz")
	Expect.equal(#e.items, 0, "nicht mehr im Inventar")
	Expect.equal((e.equipment.mainHand :: ItemCatalog.Instance).id, id, "angelegt")
end

tests["equip: zu niedrige Stufe wird abgelehnt"] = function()
	local s, id = withItem(InventoryTestData.emptyState(), sword(20))
	local none, code = InventoryRules.equip(items, s, { level = 19 }, id)
	Expect.isNil(none, "abgelehnt")
	Expect.equal(code, "tooLowLevel", "Code")
	Expect.truthy(InventoryRules.equip(items, s, { level = 20 }, id), "Stufe 20 geht")
end

tests["equip: Unikat verlangt minCharacterLevel"] = function()
	local unique = assert(ItemCatalog.newUnique(items, "u.knorrmahd.1", "uid-1"))
	local s, id = withItem(InventoryTestData.emptyState(), unique)
	Expect.equal(
		select(2, InventoryRules.equip(items, s, { level = 9 }, id)),
		"tooLowLevel",
		"Stufe 9"
	)
	Expect.truthy(InventoryRules.equip(items, s, { level = 10 }, id), "Stufe 10")
end

tests["equip: zu schwere Rüstung ist gesperrt, leichtere erlaubt"] = function()
	local s, heavy = withItem(InventoryTestData.emptyState(), piece("chest", 4, "heavy"))
	local s2, cloth = withItem(s, piece("boots", 4, "cloth"))
	local ctx: InventoryRules.EquipContext = { level = 10, maxArmorClass = "light" }
	Expect.equal(select(2, InventoryRules.equip(items, s2, ctx, heavy)), "armorTooHeavy", "schwer")
	Expect.truthy(InventoryRules.equip(items, s2, ctx, cloth), "Stoff")
	Expect.truthy(InventoryRules.equip(items, s2, { level = 10 }, heavy), "ohne Grenze")
end

tests["equip: Zweihandwaffe legt das Schild ins Inventar ab"] = function()
	local s, shield = withItem(InventoryTestData.emptyState(), piece("shield", 4, nil))
	local s2, big = withItem(s, piece("twoHandedWeapon", 4, nil))
	local ctx: InventoryRules.EquipContext = { level = 10 }
	local withShield = ok(InventoryRules.equip(items, s2, ctx, shield))
	Expect.truthy(withShield.equipment.offHand, "Schild an")
	local both = ok(InventoryRules.equip(items, withShield, ctx, big))
	Expect.isNil(both.equipment.offHand, "Schild abgelegt")
	Expect.equal(#both.items, 1, "Schild im Inventar")
	Expect.equal((both.items[1] :: ItemCatalog.Instance).id, shield, "es ist das Schild")
end

tests["equip: Schild neben Zweihandwaffe wird abgelehnt (Server-Test)"] = function()
	local s, big = withItem(InventoryTestData.emptyState(), piece("twoHandedWeapon", 4, nil))
	local s2, shield = withItem(s, piece("shield", 4, nil))
	local ctx: InventoryRules.EquipContext = { level = 10 }
	local armed = ok(InventoryRules.equip(items, s2, ctx, big))
	local none, code = InventoryRules.equip(items, armed, ctx, shield)
	Expect.isNil(none, "abgelehnt")
	Expect.equal(code, "twoHanded", "Code")
end

tests["equip: zweiter Ring geht in den zweiten Platz, dritter ersetzt den ersten"] = function()
	local s, r1 = withItem(InventoryTestData.emptyState(), piece("ring", 4, nil))
	local s2, r2 = withItem(s, piece("ring", 4, nil))
	local s3, r3 = withItem(s2, piece("ring", 4, nil))
	local ctx: InventoryRules.EquipContext = { level = 10 }
	local e = ok(InventoryRules.equip(items, s3, ctx, r1))
	e = ok(InventoryRules.equip(items, e, ctx, r2))
	Expect.equal((e.equipment.ring1 :: ItemCatalog.Instance).id, r1, "Ring 1")
	Expect.equal((e.equipment.ring2 :: ItemCatalog.Instance).id, r2, "Ring 2")
	e = ok(InventoryRules.equip(items, e, ctx, r3))
	Expect.equal((e.equipment.ring1 :: ItemCatalog.Instance).id, r3, "Ring 3 ersetzt Ring 1")
	Expect.equal(#e.items, 1, "Ring 1 zurück im Inventar")
end

tests["equip: Werkzeug und unbekannte Id sind nicht ausrüstbar"] = function()
	local tool = assert(ItemCatalog.newTool(items, "axe", 1))
	local s, id = withItem(InventoryTestData.emptyState(), tool)
	Expect.equal(
		select(2, InventoryRules.equip(items, s, { level = 99 }, id)),
		"notEquippable",
		"Werkzeug"
	)
	Expect.equal(
		select(2, InventoryRules.equip(items, s, { level = 99 }, "i77")),
		"notFound",
		"unbekannt"
	)
end

tests["unequip: Stück kommt ins Inventar; volles Inventar lehnt ab, leerer Platz ebenso"] = function()
	local s, id = withItem(InventoryTestData.emptyState(), sword(4))
	local ctx: InventoryRules.EquipContext = { level = 10 }
	local e = ok(InventoryRules.equip(items, s, ctx, id))
	local back = ok(InventoryRules.unequip(items, e, "mainHand"))
	Expect.equal(#back.items, 1, "zurück")
	Expect.isNil(back.equipment.mainHand, "Platz frei")
	Expect.equal(select(2, InventoryRules.unequip(items, back, "mainHand")), "emptySlot", "leer")
	local full = e
	for tier = 1, 10 do
		for _, line in { "herb", "ore", "wood", "hide" } do
			full = ok(InventoryRules.addStack(items, full, "raw." .. line .. "." .. tier, 1))
		end
	end
	Expect.equal(select(2, InventoryRules.unequip(items, full, "mainHand")), "noSpace", "voll")
end

tests["Profil: fromProfile/applyTo erhalten Felder, fehlende Felder gelten als leer"] = function()
	local data: { [string]: any } = { gold = 7, stacks = { ["raw.herb.1"] = 2 } }
	local state = InventoryRules.fromProfile(data)
	Expect.equal(state.gold, 7, "Gold")
	Expect.equal(state.nextId, 1, "Zähler")
	Expect.equal(#state.items, 0, "keine Einzelstücke")
	local changed = ok(InventoryRules.addStack(items, state, "raw.herb.1", 3))
	InventoryRules.applyTo(data, changed)
	Expect.equal(data.stacks["raw.herb.1"], 5, "geschrieben")
	Expect.equal(data.inventory.nextId, 1, "inventory angelegt")
end

tests["validate: erkennt kaputte Stapel und Einzelstücke"] = function()
	local s = InventoryTestData.emptyState()
	Expect.isNil(InventoryRules.validate(items, s), "leer ist gültig")
	s.stacks["raw.nichts.1"] = 1
	Expect.truthy(InventoryRules.validate(items, s), "unbekannter Stapel")
	local t = InventoryTestData.emptyState()
	t.gold = -1
	Expect.truthy(InventoryRules.validate(items, t), "negatives Gold")
end

tests["view: Stapel sortiert, Plätze gezählt"] = function()
	local s = InventoryTestData.emptyState()
	s = ok(InventoryRules.addStack(items, s, "raw.herb.1", 5))
	s = ok(InventoryRules.addStack(items, s, "potion.healSmall.1", 3))
	local view = InventoryRules.view(items, s)
	Expect.equal(view.stacks[1].id, "potion.healSmall.1", "sortiert")
	Expect.equal(view.slotsUsed, 2, "Plätze")
	Expect.equal(view.slotsTotal, 40, "gesamt")
end

return tests

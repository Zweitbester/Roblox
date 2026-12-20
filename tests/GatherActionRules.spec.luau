--!strict
-- Tests für ReplicatedStorage.Shared.GatherActionRules (T-0036 Teil b): Laden, Stufenprüfung, Werkzeugwahl,
-- Ertrag, Haltbarkeit, Erneuerung, Rate, Haltedauer und Veredeln.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local GatherActionRules = require(ReplicatedStorage.Shared.GatherActionRules)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local tests: { [string]: () -> () } = {}

local function data(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

local items = InventoryTestData.items()

local config: GatherActionRules.Config = assert(GatherActionRules.load({
	materials = data("items", "materials"),
	gathering = data("balance", "gathering"),
}, items))

local function toolState(line: string, tier: number): InventoryRules.State
	local tool = assert(ItemCatalog.newTool(items, config.lines[line].toolId, tier))
	local state = InventoryTestData.emptyState()
	return InventoryTestData.ok(InventoryRules.addItem(items, state, tool))
end

local function firstTool(state: InventoryRules.State): ItemCatalog.Instance
	return state.items[1]
end

-- Laden ------------------------------------------------------------------------------------------------------

tests["Laden: Werte aus materials.json und gathering.json"] = function()
	Expect.equal(config.yieldMin, 2, "min")
	Expect.equal(config.yieldMax, 4, "max")
	Expect.equal(config.respawnSeconds, 180, "Erneuerung")
	Expect.equal(config.secondsPerNode, 2, "Dauer")
	Expect.equal(config.lossEveryGathers, 4, "Haltbarkeit")
	Expect.equal(config.lines.ore.toolId, "pickaxe", "Werkzeug Erz")
	Expect.equal(config.lines.crystal.intermediate, "gem", "Zwischenprodukt Kristall")
end

tests["Laden: fehlerhafte Daten werden gemeldet"] = function()
	local materials = data("items", "materials")
	materials.gathering.yieldPerNode.max = 1
	local bad, err = GatherActionRules.load(
		{ materials = materials, gathering = data("balance", "gathering") },
		items
	)
	Expect.isNil(bad, "Ertrag min > max")
	Expect.truthy(err, "Meldung")
	local gathering = data("balance", "gathering")
	gathering.tool.brokenYieldFactor = 0
	local bad2 = GatherActionRules.load(
		{ materials = data("items", "materials"), gathering = gathering },
		items
	)
	Expect.isNil(bad2, "Faktor 0")
end

tests["Knoten: Linie und Stufe werden geprüft"] = function()
	Expect.equal(GatherActionRules.validNode(config, "ore", 1), true, "ore 1")
	Expect.equal(GatherActionRules.validNode(config, "crystal", 10), true, "crystal 10")
	Expect.equal(GatherActionRules.validNode(config, "ore", 0), false, "Stufe 0")
	Expect.equal(GatherActionRules.validNode(config, "ore", 11), false, "Stufe 11")
	Expect.equal(GatherActionRules.validNode(config, "ore", 1.5), false, "Bruch")
	Expect.equal(GatherActionRules.validNode(config, "gold", 1), false, "unbekannte Linie")
	Expect.equal(GatherActionRules.validNode(config, nil, 1), false, "keine Linie")
	Expect.equal(GatherActionRules.validNode(config, "ore", "1"), false, "Stufe als Text")
end

-- Werkzeug ---------------------------------------------------------------------------------------------------

tests["Werkzeug: ohne Werkzeug kein Sammeln (noTool)"] = function()
	local state = InventoryTestData.emptyState()
	local result, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.5)
	Expect.isNil(result, "kein Ergebnis")
	Expect.equal(code, "noTool", "Code")
end

tests["Werkzeug: falsche Art zählt nicht (Axt für Erz)"] = function()
	local state = toolState("wood", 5)
	local _, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.5)
	Expect.equal(code, "noTool", "Code")
end

tests["Werkzeug: Stufe muss mindestens der Materialstufe entsprechen"] = function()
	local state = toolState("ore", 1)
	Expect.truthy(GatherActionRules.gather(config, items, state, "ore", 1, 0.5), "Stufe 1 an 1")
	local tooLow, code = GatherActionRules.gather(config, items, state, "ore", 2, 0.5)
	Expect.isNil(tooLow, "Stufe 1 an Stufe 2")
	Expect.equal(code, "toolTooLow", "Code")
	local strong = toolState("ore", 3)
	Expect.truthy(GatherActionRules.gather(config, items, strong, "ore", 3, 0.5), "gleiche Stufe")
	Expect.truthy(
		GatherActionRules.gather(config, items, strong, "ore", 1, 0.5),
		"höhere Stufe darf niedrigeres Material"
	)
end

tests["Werkzeug: es wird die niedrigste ausreichende Stufe benutzt"] = function()
	local state = toolState("ore", 1)
	local strong = assert(ItemCatalog.newTool(items, "pickaxe", 4))
	state = InventoryTestData.ok(InventoryRules.addItem(items, state, strong))
	local tool = GatherActionRules.pickTool(config, state, "ore", 1)
	Expect.equal(tool and tool.tier, 1, "Stufe 1 für Stufe 1")
	local needed = GatherActionRules.pickTool(config, state, "ore", 3)
	Expect.equal(needed and needed.tier, 4, "Stufe 4 für Stufe 3")
end

-- Ertrag -----------------------------------------------------------------------------------------------------

tests["Ertrag: 2 bis 4, gleichverteilt über roll"] = function()
	Expect.equal(GatherActionRules.yield(config, 0, 100), 2, "roll 0")
	Expect.equal(GatherActionRules.yield(config, 0.34, 100), 3, "roll 0.34")
	Expect.equal(GatherActionRules.yield(config, 0.99, 100), 4, "roll 0.99")
	Expect.equal(GatherActionRules.yield(config, 1, 100), 4, "roll 1 begrenzt")
	local sum = 0
	local samples = 300
	for index = 0, samples - 1 do
		sum += GatherActionRules.yield(config, index / samples, 100)
	end
	Expect.near(sum / samples, 3, 0.05, "Mittel 3")
end

tests["Ertrag: defektes Werkzeug (Haltbarkeit 0) bringt die Hälfte, mindestens 1"] = function()
	Expect.equal(GatherActionRules.yield(config, 0, 0), 1, "2 -> 1")
	Expect.equal(GatherActionRules.yield(config, 0.5, 0), 2, "3 -> 2")
	Expect.equal(GatherActionRules.yield(config, 0.99, 0), 2, "4 -> 2")
end

tests["Sammeln: Rohstoff landet als Stapel raw.<Linie>.<Stufe>"] = function()
	local state = toolState("herb", 2)
	local result, code, amount, stackId =
		GatherActionRules.gather(config, items, state, "herb", 2, 0.5)
	Expect.equal(code, "ok", "Code")
	Expect.equal(stackId, "raw.herb.2", "Stapel-Id")
	Expect.equal(amount, 3, "Menge")
	Expect.equal(InventoryTestData.ok(result, code).stacks["raw.herb.2"], 3, "im Inventar")
	Expect.isNil(state.stacks["raw.herb.2"], "Eingabe unverändert")
end

tests["Sammeln: volles Inventar lässt alles unverändert (noSpace)"] = function()
	local state = toolState("ore", 1)
	local filled = 0
	for _, kind in { "raw", "mid" } do
		for line, intermediate in items.lines do
			for tier = 1, 10 do
				local isTarget = kind == "raw" and line == "ore" and tier == 1
				if filled < items.inventorySlots - 1 and not isTarget then
					state.stacks[ItemCatalog.stackId(
						kind,
						if kind == "raw" then line else intermediate,
						tier
					)] =
						1
					filled += 1
				end
			end
		end
	end
	Expect.equal(InventoryRules.slotsFree(items, state), 0, "Inventar voll")
	local result, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.5)
	Expect.isNil(result, "kein Ergebnis")
	Expect.equal(code, "noSpace", "Code")
	Expect.equal(firstTool(state).durability, items.durabilityMax, "Werkzeug unberührt")
end

tests["Sammeln: ungültiger Knoten wird abgelehnt"] = function()
	local state = toolState("ore", 1)
	local result, code = GatherActionRules.gather(config, items, state, "ore", 99, 0.5)
	Expect.isNil(result, "Stufe 99")
	Expect.equal(code, "invalidNode", "Code")
end

-- Haltbarkeit ------------------------------------------------------------------------------------------------

tests["Haltbarkeit: alle 4 Sammelvorgänge 1 Punkt"] = function()
	local state = toolState("ore", 1)
	local durability: { number } = {}
	for index = 1, 8 do
		local result, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.5)
		state = InventoryTestData.ok(result, code)
		durability[index] = firstTool(state).durability
	end
	Expect.equal(durability[1], 100, "1")
	Expect.equal(durability[3], 100, "3")
	Expect.equal(durability[4], 99, "4")
	Expect.equal(durability[7], 99, "7")
	Expect.equal(durability[8], 98, "8")
end

tests["Haltbarkeit: sinkt nie unter 0, Werkzeug bleibt erhalten"] = function()
	local state = toolState("ore", 1)
	local worn: ItemCatalog.Instance = table.clone(firstTool(state))
	worn.durability = 0
	worn.gathers = config.lossEveryGathers - 1
	state.items[1] = worn
	local result, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.99)
	state = InventoryTestData.ok(result, code)
	Expect.equal(firstTool(state).durability, 0, "bleibt 0")
	Expect.equal(#state.items, 1, "nicht zerstört")
	Expect.equal(state.stacks["raw.ore.1"], 2, "halber Ertrag (4 -> 2)")
end

tests["Haltbarkeit: afterGather zählt und setzt den Zähler zurück"] = function()
	local gathers, durability = GatherActionRules.afterGather(config, 0, 100)
	Expect.equal(gathers, 1, "Zähler")
	Expect.equal(durability, 100, "unverändert")
	local g2, d2 = GatherActionRules.afterGather(config, 3, 100)
	Expect.equal(g2, 0, "Rücksetzen")
	Expect.equal(d2, 99, "Verlust")
end

tests["Haltbarkeit: eine Kopie des Werkzeugs wird ersetzt, das Original bleibt"] = function()
	local state = toolState("ore", 1)
	local original = firstTool(state)
	local result, code = GatherActionRules.gather(config, items, state, "ore", 1, 0.5)
	local after = InventoryTestData.ok(result, code)
	Expect.isNil(original.gathers, "Original ohne Zähler")
	Expect.equal(firstTool(after).gathers, 1, "Kopie mit Zähler")
	Expect.equal(firstTool(after).id, original.id, "gleiche Instanz-Id")
end

-- Erneuerung, Rate, Haltedauer ---------------------------------------------------------------------------------

tests["Erneuerung: 180 s je Sammelstelle"] = function()
	local at = GatherActionRules.respawnAt(config, 1000)
	Expect.equal(at, 1180, "Zeitpunkt")
	Expect.equal(GatherActionRules.isReady(nil, 5), true, "nie gesammelt")
	Expect.equal(GatherActionRules.isReady(at, 1179.9), false, "kurz davor")
	Expect.equal(GatherActionRules.isReady(at, 1180), true, "genau")
	Expect.equal(GatherActionRules.isReady(at, 5000), true, "danach")
end

tests["Rate: zu schnell hintereinander wird abgelehnt"] = function()
	Expect.equal(GatherActionRules.rateOk(config, nil, 10), true, "erstes Mal")
	Expect.equal(GatherActionRules.rateOk(config, 10, 10.5), false, "0,5 s")
	local later = 10 + config.minSecondsBetweenGathers + 0.01
	Expect.equal(GatherActionRules.rateOk(config, 10, later), true, "Mindestabstand")
end

tests["Haltedauer: 2 s abzüglich Toleranz, gemessen bis zum Loslassen"] = function()
	Expect.equal(GatherActionRules.holdOk(config, nil, nil, 10), false, "nie gehalten")
	Expect.equal(GatherActionRules.holdOk(config, 10, nil, 12), true, "2 s, noch gehalten")
	Expect.equal(GatherActionRules.holdOk(config, 10, nil, 10.5), false, "0,5 s")
	local edge = 10 + config.secondsPerNode - config.holdToleranceSeconds + 0.01
	Expect.equal(GatherActionRules.holdOk(config, 10, nil, edge), true, "Grenze")
	Expect.equal(
		GatherActionRules.holdOk(config, 10, 10.4, 500),
		false,
		"kurz gehalten, spät ausgelöst"
	)
	Expect.equal(
		GatherActionRules.holdOk(config, 10, 12.01, 12.02),
		true,
		"voll gehalten, losgelassen"
	)
end

-- Veredeln ---------------------------------------------------------------------------------------------------

tests["Veredeln: Rohstoff wird 1 : 1 zum Zwischenprodukt derselben Stufe"] = function()
	local state = InventoryTestData.emptyState()
	state.stacks["raw.ore.1"] = 7
	state.stacks["raw.hide.3"] = 4
	local result, code, info = GatherActionRules.processAll(config, items, state)
	local after = InventoryTestData.ok(result, code)
	Expect.isNil(after.stacks["raw.ore.1"], "Rohstoff weg")
	Expect.equal(after.stacks["mid.bar.1"], 7, "Barren")
	Expect.equal(after.stacks["mid.leather.3"], 4, "Leder")
	Expect.equal(info and info.total, 11, "Summe")
	Expect.equal(state.stacks["raw.ore.1"], 7, "Eingabe unverändert")
end

tests["Veredeln: vorhandene Zwischenprodukte werden addiert, Fremdes bleibt"] = function()
	local state = InventoryTestData.emptyState()
	state.stacks["raw.wood.2"] = 3
	state.stacks["mid.plank.2"] = 5
	state.stacks["potion.healSmall.1"] = 2
	local result, code = GatherActionRules.processAll(config, items, state)
	local after = InventoryTestData.ok(result, code)
	Expect.equal(after.stacks["mid.plank.2"], 8, "Bretter")
	Expect.equal(after.stacks["potion.healSmall.1"], 2, "Trank unberührt")
end

tests["Veredeln: nichts zu tun meldet nothing"] = function()
	local state = InventoryTestData.emptyState()
	state.stacks["mid.bar.1"] = 3
	local result, code = GatherActionRules.processAll(config, items, state)
	Expect.isNil(result, "kein Ergebnis")
	Expect.equal(code, "nothing", "Code")
end

tests["Veredeln: intermediateId kennt nur Rohstoffe"] = function()
	local crystal = GatherActionRules.intermediateId(config, items, "raw.crystal.5")
	Expect.equal(crystal, "mid.gem.5", "Kristall")
	Expect.isNil(GatherActionRules.intermediateId(config, items, "mid.bar.1"), "Zwischenprodukt")
	Expect.isNil(GatherActionRules.intermediateId(config, items, "unsinn"), "unbekannt")
end

tests["Veredeln: Rohstoffe ergeben die Zutaten des Werkzeugrezepts (3 Barren, 1 Brett)"] = function()
	local state = InventoryTestData.emptyState()
	state.stacks["raw.ore.1"] = 3
	state.stacks["raw.wood.1"] = 1
	local result, code = GatherActionRules.processAll(config, items, state)
	local after = InventoryTestData.ok(result, code)
	local recipe = data("items", "materials").gathering.toolRecipe.inputs
	Expect.equal(after.stacks["mid.bar.1"], recipe.bar, "Barren")
	Expect.equal(after.stacks["mid.plank.1"], recipe.plank, "Bretter")
end

-- Werkzeug-Vorabprüfung (T-0039) -------------------------------------------------------------------------------

tests["Vorabprüfung: toolTiers liefert die höchste Stufe je Art"] = function()
	local state = toolState("ore", 2)
	local second = assert(ItemCatalog.newTool(items, "pickaxe", 4))
	state = InventoryTestData.ok(InventoryRules.addItem(items, state, second))
	local tiers = GatherActionRules.toolTiers(state)
	Expect.equal(tiers.pickaxe, 4, "Spitzhacke")
	Expect.isNil(tiers.axe, "keine Axt")
	Expect.isNil(next(GatherActionRules.toolTiers(InventoryTestData.emptyState())), "leer")
end

tests["Vorabprüfung: checkTool meldet noTool, toolTooLow, ok"] = function()
	Expect.equal(GatherActionRules.checkTool(true, nil, 1), "noTool", "kein Werkzeug")
	Expect.equal(GatherActionRules.checkTool(true, 0, 1), "noTool", "Stufe 0")
	Expect.equal(GatherActionRules.checkTool(true, 2, 3), "toolTooLow", "zu schwach")
	Expect.equal(GatherActionRules.checkTool(true, 3, 3), "ok", "gleiche Stufe")
	Expect.equal(GatherActionRules.checkTool(false, 1, 5), "ok", "Stufe egal")
end

tests["Vorabprüfung: checkTool stimmt mit pickTool überein"] = function()
	local empty = InventoryTestData.emptyState()
	for nodeTier = config.tierMin, config.tierMax do
		for toolTier = config.tierMin, config.tierMax do
			local state = toolState("ore", toolTier)
			local _, pickCode = GatherActionRules.pickTool(config, state, "ore", nodeTier)
			local tiers = GatherActionRules.toolTiers(state)
			local code =
				GatherActionRules.checkTool(config.toolMustReachTier, tiers.pickaxe, nodeTier)
			Expect.equal(code, if pickCode == "ok" then "ok" else pickCode, "Stufen")
		end
		local _, noneCode = GatherActionRules.pickTool(config, empty, "ore", nodeTier)
		local tiers = GatherActionRules.toolTiers(empty)
		Expect.equal(
			GatherActionRules.checkTool(config.toolMustReachTier, tiers.pickaxe, nodeTier),
			noneCode,
			"ohne Werkzeug"
		)
	end
end

return tests

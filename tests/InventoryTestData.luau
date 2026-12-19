--!strict
-- InventoryTestData: geprüfte Konfiguration für die Inventar-Tests (T-0030). Kein Test (Name ohne .spec).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local MerchantRules = require(ReplicatedStorage.Shared.MerchantRules)

local InventoryTestData = {}

local function data(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

function InventoryTestData.raw(): ItemCatalog.Raw
	return {
		equipment = data("items", "equipment"),
		materials = data("items", "materials"),
		consumables = data("items", "consumables"),
		recipes = data("items", "recipes"),
		uniques = data("items", "uniques"),
		market = data("balance", "market"),
		crafting = data("balance", "crafting"),
		inventory = data("balance", "inventory"),
	}
end

function InventoryTestData.items(): ItemCatalog.Config
	local config, err = ItemCatalog.load(InventoryTestData.raw())
	return assert(config, err)
end

function InventoryTestData.merchants(items: ItemCatalog.Config): MerchantRules.Config
	local config, err = MerchantRules.load(
		items,
		data("balance", "vendors"),
		data("balance", "market"),
		data("balance", "stats"),
		data("balance", "inventory")
	)
	return assert(config, err)
end

function InventoryTestData.emptyState(): InventoryRules.State
	return { gold = 0, stacks = {}, items = {}, equipment = {}, uniques = {}, nextId = 1 }
end

-- Wie Tests auf Erfolg prüfen: Zustand holen oder mit Code scheitern.
function InventoryTestData.ok(state: InventoryRules.State?, code: string): InventoryRules.State
	return assert(state, "erwartet Erfolg, Code: " .. code)
end

return InventoryTestData

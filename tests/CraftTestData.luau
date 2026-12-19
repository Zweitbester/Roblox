--!strict
-- CraftTestData: geprüfte Konfiguration für die Crafting-Tests (T-0029). Kein Test (Name ohne .spec).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local CraftTestData = {}

local function data(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

function CraftTestData.raw(): CraftRules.Raw
	return {
		crafting = data("balance", "crafting"),
		mvp = data("balance", "craftingMvp"),
		recipes = data("items", "recipes"),
	}
end

function CraftTestData.items(): ItemCatalog.Config
	return InventoryTestData.items()
end

function CraftTestData.config(items: ItemCatalog.Config): CraftRules.Config
	local config, err = CraftRules.load(CraftTestData.raw(), items)
	return assert(config, err)
end

function CraftTestData.emptyCrafting(): CraftRules.Crafting
	return { professions = {}, recipes = {}, calm = false }
end

-- Zustand mit den Zutaten eines Rezepts, times-mal.
function CraftTestData.stateWithInputs(
	recipe: CraftRules.Recipe,
	times: number
): InventoryRules.State
	local state = InventoryTestData.emptyState()
	for stackId, count in recipe.inputs do
		state.stacks[stackId] = count * times
	end
	return state
end

return CraftTestData

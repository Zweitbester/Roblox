--!strict
-- CraftWindowView: Werkbank-Fenster (T-0029): Reiter "Mit Minispiel" und "Ruhiger Modus" (Barrierefreiheit: ganz
-- oben, große Touch-Ziele, mit Gamepad direkt anwählbar), Katalysator-Wahl und die Rezepte des Berufs der
-- Station mit Zutaten (vorhanden/nötig). Nur Darstellung und Absichten: Der Server prüft Station, Rezept,
-- Stufe und Zutaten (CraftClient.start). Danach übernimmt CraftMinigameView; nach dem Ergebnis kehrt das
-- Fenster zurück. Wireframe: design/ui/crafting.md. Texte: data/localization/crafting.json.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftClient = require(script.Parent.Parent.CraftClient)
local CraftMinigameView = require(script.Parent.CraftMinigameView)
local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local CraftText = require(script.Parent.CraftText)
local InventoryClient = require(script.Parent.Parent.InventoryClient)
local ItemText = require(script.Parent.ItemText)
local ListWindow = require(script.Parent.ListWindow)
local UiText = require(script.Parent.UiText)

local DISPLAY_ORDER = 16
local BACK_ACTION = "CraftWindowBack"
local CATALYST_PREFIX = "catalyst."
local TAB_GAME = "game"
local TAB_CALM = "calm"

export type CraftWindow = ListWindow.Window & {
	open: (stationId: string) -> (),
}

local CraftWindowView = {}

function CraftWindowView.new(): CraftWindow
	local window: ListWindow.Window
	local minigame = CraftMinigameView.new()
	local stationId: string? = nil
	local calm = false
	local catalystIndex = 0 -- 0 = keiner, sonst Position in der Liste der Katalysatoren im Inventar
	local busy = false

	local function say(text: string, isError: boolean)
		window.setMessage(text, isError)
	end

	local function haveStack(stackId: string): number
		local view = InventoryClient.getView()
		if view == nil then
			return 0
		end
		for _, stack in view.stacks do
			if stack.id == stackId then
				return stack.amount
			end
		end
		return 0
	end

	local function ownedCatalysts(): { string }
		local list: { string } = {}
		local view = InventoryClient.getView()
		if view then
			for _, stack in view.stacks do
				if string.sub(stack.id, 1, #CATALYST_PREFIX) == CATALYST_PREFIX then
					table.insert(list, stack.id)
				end
			end
		end
		return list
	end

	local function currentCatalyst(): string?
		local list = ownedCatalysts()
		if catalystIndex >= 1 and catalystIndex <= #list then
			return list[catalystIndex]
		end
		return nil
	end

	local render: () -> ()

	local function make(recipe: CraftRules.Recipe)
		local id = stationId
		if busy or id == nil then
			return
		end
		busy = true
		local ok, code, info = CraftClient.start(id, recipe.id, calm, currentCatalyst())
		if not ok or info == nil then
			busy = false
			say(CraftText.answer(code), true)
			return
		end
		say("", false)
		window.hide()
		minigame.run(info, recipe, function()
			busy = false
			catalystIndex = 0
			window.show()
			render()
		end)
	end

	local function renderOptions()
		window.addSection(UiText.get("craft.section.options"))
		window.addRow({
			title = if calm then UiText.get("craft.mode.calm") else UiText.get("craft.mode.game"),
			detail = if calm
				then UiText.get("craft.mode.calm.detail")
				else UiText.get("craft.mode.game.detail"),
			buttons = {},
		})
		local catalyst = currentCatalyst()
		window.addRow({
			title = UiText.get("craft.catalyst.label", {
				name = if catalyst
					then ItemText.stackName(catalyst)
					else UiText.get("craft.catalyst.none"),
			}),
			detail = UiText.get("craft.catalyst.detail"),
			buttons = {
				{
					text = UiText.get("craft.catalyst.change"),
					enabled = #ownedCatalysts() > 0,
					onActivated = function()
						catalystIndex = (catalystIndex + 1) % (#ownedCatalysts() + 1)
						render()
					end,
				},
			},
		})
	end

	render = function()
		window.clear()
		window.setCloseText(UiText.get("craft.close"))
		local rules = CraftClient.getRules()
		local id = stationId
		local station = if rules and id then rules.stations[id] else nil
		if rules == nil or station == nil then
			window.addEmpty(UiText.get("craft.loading"))
			return
		end
		window.setTitle(UiText.get(station.nameKey))
		local view = CraftClient.getView()
		local progress = if view then view.professions[station.profession] else nil
		local level = if progress then progress.level else rules.startProfessionLevel
		local info = CraftText.profession(station.profession)
			.. " "
			.. UiText.get("craft.info.level", { level = level })
		if progress and progress.xpToNext then
			info ..= "   " .. UiText.get(
				"craft.info.xp",
				{ xp = progress.xp, next = progress.xpToNext }
			)
		elseif progress then
			info ..= "   " .. UiText.get("craft.info.max")
		end
		window.setInfo(info)
		window.setTabs(
			{
				{ id = TAB_GAME, text = UiText.get("craft.tab.game") },
				{ id = TAB_CALM, text = UiText.get("craft.tab.calm") },
			},
			if calm then TAB_CALM else TAB_GAME,
			function(selected: string)
				calm = selected == TAB_CALM
				render()
			end
		)

		renderOptions()

		window.addSection(UiText.get("craft.section.recipes"))
		local crafting: CraftRules.Crafting = {
			professions = {},
			recipes = if view then view.learned else {},
			calm = calm,
		}
		local hidden = 0
		local any = false
		for _, recipe in CraftRules.recipesOf(rules, station.profession) do
			if CraftRules.isKnown(rules, crafting, recipe) then
				any = true
				local enoughLevel = level >= recipe.minProfessionLevel
				local enoughItems = true
				for stackId, need in recipe.inputs do
					if haveStack(stackId) < need then
						enoughItems = false
					end
				end
				local detail = CraftText.inputsLine(recipe, haveStack)
				if not enoughLevel then
					detail ..= " · " .. UiText.get(
						"craft.recipe.levelNeeded",
						{ level = recipe.minProfessionLevel }
					)
				end
				window.addRow({
					title = CraftText.recipeName(recipe),
					detail = detail,
					note = UiText.get("craft.recipe.note", { level = recipe.recipeLevel }),
					buttons = {
						{
							text = UiText.get("craft.make"),
							enabled = enoughLevel and enoughItems,
							onActivated = function()
								make(recipe)
							end,
						},
					},
				})
			else
				hidden += 1
			end
		end
		if not any then
			window.addEmpty(UiText.get("craft.empty"))
		end
		if hidden > 0 then
			window.addEmpty(UiText.get("craft.learnMore"))
		end
	end

	window = ListWindow.new({
		name = "CraftWindow",
		displayOrder = DISPLAY_ORDER,
		backAction = BACK_ACTION,
	})
	InventoryClient.onChanged(function()
		if window.isShown() and not busy then
			render()
		end
	end)

	local result = window :: any
	function result.open(id: string)
		stationId = id
		catalystIndex = 0
		busy = false
		local view = CraftClient.getView()
		calm = if view then view.calm else false
		window.show()
		render()
		task.spawn(function()
			local fresh = CraftClient.refresh()
			if fresh and window.isShown() and stationId == id and not busy then
				calm = fresh.calm
				render()
			end
		end)
	end
	return result :: CraftWindow
end

return CraftWindowView

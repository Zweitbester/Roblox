--!strict
-- InventoryWindowView: Inventar-Fenster (T-0030): Gold und Plätze, Ausrüstung mit Ablegen, Gegenstände mit
-- Ausrüsten (samt Vergleich mit dem angelegten Stück), Vorrat (Stapel) mit Lesen für Klassenbücher und
-- Benutzen für Tränke (T-0055).
-- Nur Darstellung: Ausrüsten und Lesen entscheidet der Server (InventoryClient, ClassClient).
-- Bedienung: Touch/Maus (Knöpfe), Gamepad (Auswahl, B zu). Wireframe: design/ui/inventory.md. Texte: UiText.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PotionChoice = require(ReplicatedStorage.Shared.PotionChoice)
local ClassClient = require(script.Parent.Parent.ClassClient)
local ConsumableClient = require(script.Parent.Parent.ConsumableClient)
local InventoryClient = require(script.Parent.Parent.InventoryClient)
local ItemText = require(script.Parent.ItemText)
local ListWindow = require(script.Parent.ListWindow)
local UiText = require(script.Parent.UiText)

local DISPLAY_ORDER = 15 -- unter Skillbaum (20), über Skill-Leiste (5)
local BACK_ACTION = "InventoryWindowBack"
local CLASS_BOOK_PREFIX = "book.class."

local InventoryWindowView = {}

function InventoryWindowView.new(): ListWindow.Window
	local window: ListWindow.Window
	local message = ""
	local messageIsError = false

	local function say(text: string, isError: boolean)
		message = text
		messageIsError = isError
		window.setMessage(text, isError)
	end

	local function answer(ok: boolean, code: string)
		if ok then
			say("", false)
		else
			say(ItemText.answer(code), true)
		end
	end

	local function use(stackId: string)
		local ok, code, amount, group = ConsumableClient.use(stackId)
		local key = PotionChoice.messageKey(ok, code, group)
		if key then
			say(UiText.get(key, { amount = amount or 0 }), not ok)
		end
	end

	local function render()
		local view = InventoryClient.getView()
		window.clear()
		window.setTitle(UiText.get("inv.title"))
		window.setCloseText(UiText.get("inv.close"))
		window.setMessage(message, messageIsError)
		if view == nil then
			window.setInfo("")
			window.addEmpty(UiText.get("vendor.loading"))
			return
		end
		window.setInfo(
			UiText.get("inv.gold", { gold = view.gold })
				.. "   "
				.. UiText.get("inv.slots", { used = view.slotsUsed, total = view.slotsTotal })
		)

		window.addSection(UiText.get("inv.section.equipment"))
		for _, key in ItemText.equipKeys() do
			local item = view.equipment[key]
			local label = ItemText.slotLabel(key)
			if item then
				window.addRow({
					title = label .. ": " .. ItemText.instanceName(item),
					detail = ItemText.instanceDetail(item),
					buttons = {
						{
							text = UiText.get("inv.unequip"),
							onActivated = function()
								answer(InventoryClient.unequip(key))
							end,
						},
					},
				})
			else
				window.addRow({
					title = label .. ": " .. UiText.get("inv.slotEmpty"),
					buttons = {},
				})
			end
		end

		window.addSection(UiText.get("inv.section.items"))
		if #view.items == 0 then
			window.addEmpty(UiText.get("inv.empty"))
		end
		for _, item in view.items do
			local id = item.id :: string
			local buttons: { ListWindow.ButtonSpec } = {}
			local detail = ItemText.instanceDetail(item)
			if item.kind ~= "tool" then
				local key = ItemText.equipKeyFor(tostring(item.slot))
				local equipped = if key then view.equipment[key] else nil
				detail ..= " · " .. ItemText.compare(item, equipped)
				table.insert(buttons, {
					text = UiText.get("inv.equip"),
					onActivated = function()
						answer(InventoryClient.equip(id))
					end,
				})
			end
			window.addRow({
				title = ItemText.instanceName(item),
				detail = detail,
				buttons = buttons,
			})
		end

		window.addSection(UiText.get("inv.section.stacks"))
		if #view.stacks == 0 then
			window.addEmpty(UiText.get("inv.empty"))
		end
		for _, stack in view.stacks do
			local buttons: { ListWindow.ButtonSpec } = {}
			if string.sub(stack.id, 1, #CLASS_BOOK_PREFIX) == CLASS_BOOK_PREFIX then
				table.insert(buttons, {
					text = UiText.get("inv.read"),
					onActivated = function()
						answer(ClassClient.readBook(stack.id))
					end,
				})
			end
			if PotionChoice.potionOf(ConsumableClient.getConfig(), stack.id) then
				table.insert(buttons, {
					text = UiText.get("item.use.button"),
					onActivated = function()
						use(stack.id)
					end,
				})
			end
			window.addRow({
				title = UiText.get(
					"inv.amount",
					{ name = ItemText.stackName(stack.id), amount = stack.amount }
				),
				buttons = buttons,
			})
		end
	end

	window = ListWindow.new({
		name = "InventoryWindow",
		displayOrder = DISPLAY_ORDER,
		backAction = BACK_ACTION,
	})
	InventoryClient.onChanged(function()
		if window.isShown() then
			render()
		end
	end)

	local baseShow = window.show
	window.show = function()
		baseShow()
		render()
	end
	window.toggle = function()
		if window.isShown() then
			window.hide()
		else
			window.show()
		end
	end
	return window
end

return InventoryWindowView

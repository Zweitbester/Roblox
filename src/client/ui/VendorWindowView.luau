--!strict
-- VendorWindowView: Händler-Dialog (T-0030): Reiter Kaufen, Besondere Ware (Einzelstücke), Verkaufen. Begrüßung
-- und Rückmeldungen der Händlerin kommen aus data/localization/world.json (dlg.merchant.lindenrast.*).
-- Kauf über 10 % des eigenen Golds: Halten bzw. zweimal Drücken (ListWindow, market.md). Der Server prüft
-- Nähe, Gold, Menge und Rate; der Dialog zeigt nur an. Das Angebot wird beim Öffnen und nach jeder Aktion
-- neu vom Server geholt (Preise, Ankaufwerte, Besondere Ware).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InventoryClient = require(script.Parent.Parent.InventoryClient)
local ItemText = require(script.Parent.ItemText)
local ListWindow = require(script.Parent.ListWindow)
local UiText = require(script.Parent.UiText)

local DISPLAY_ORDER = 16
local BACK_ACTION = "VendorWindowBack"
local DIALOG_PREFIX = "dlg.merchant.lindenrast."
local GREETING_COUNT = 3
local BULK_AMOUNT = 5
local HOLD_FRACTION = 0.1 -- market.json limits.largePurchaseGoldFraction
local DIALOG_FOR_CODE: { [string]: string } = {
	noGold = "noGold",
	noSpace = "fullBag",
}

local marketData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("market") :: ModuleScript
)
local holdFraction: number = marketData.limits.largePurchaseGoldFraction or HOLD_FRACTION

export type VendorWindow = ListWindow.Window & {
	open: (vendorId: string) -> (),
}

local VendorWindowView = {}

function VendorWindowView.new(): VendorWindow
	local window: ListWindow.Window
	local vendorId: string? = nil
	local vendor: InventoryClient.VendorView? = nil
	local tab = "buy"
	local greetCount = 0
	local busy = false

	local function say(text: string, isError: boolean)
		window.setMessage(text, isError)
	end

	local function dialog(key: string): string
		return UiText.get(DIALOG_PREFIX .. key, { playerName = Players.LocalPlayer.DisplayName })
	end

	local function greeting(): string
		greetCount += 1
		return dialog("greet." .. tostring((greetCount - 1) % GREETING_COUNT + 1))
	end

	local render: () -> ()

	local function refresh()
		local id = vendorId
		if id == nil then
			return
		end
		local newVendor, code = InventoryClient.getVendor(id)
		if newVendor == nil then
			vendor = nil
			say(ItemText.answer(code), true)
			if code == "tooFar" or code == "noVendor" then
				window.hide()
				return
			end
		else
			vendor = newVendor
		end
		render()
	end

	local function afterAction(ok: boolean, code: string, successKey: string)
		busy = false
		if ok then
			say(dialog(successKey), false)
		else
			local dialogKey = DIALOG_FOR_CODE[code]
			say(if dialogKey then dialog(dialogKey) else ItemText.answer(code), true)
		end
		refresh()
	end

	local function isLarge(cost: number): boolean
		local view = InventoryClient.getView()
		return view ~= nil and cost > view.gold * holdFraction
	end

	local function buyButtons(listing: { [string]: any }, id: string): { ListWindow.ButtonSpec }
		local price: number = listing.price
		local special = string.sub(listing.id, 1, 2) == "U:"
		local buttons: { ListWindow.ButtonSpec } = {}
		local function spec(amount: number, text: string): ListWindow.ButtonSpec
			local cost = price * amount
			local view = InventoryClient.getView()
			return {
				text = text,
				enabled = not busy and view ~= nil and view.gold >= cost,
				hold = isLarge(cost),
				holdHint = UiText.get("vendor.holdToBuy"),
				confirmHint = UiText.get("vendor.confirmAgain"),
				onActivated = function()
					if busy then
						return
					end
					busy = true
					local ok, code = InventoryClient.buy(id, listing.id, amount)
					afterAction(ok, code, "bought")
				end,
			}
		end
		table.insert(buttons, spec(1, UiText.get("vendor.buy")))
		if not special and listing.item == nil then
			table.insert(
				buttons,
				spec(BULK_AMOUNT, UiText.get("vendor.buyMany", { n = BULK_AMOUNT }))
			)
		end
		return buttons
	end

	local function listingTitle(listing: { [string]: any }): (string, string)
		if listing.stackId then
			local pieces: number = listing.pieces or 1
			local name = ItemText.stackName(listing.stackId)
			local detail = if pieces > 1 then UiText.get("vendor.pieces", { n = pieces }) else ""
			return name, detail
		end
		local item = listing.item
		return ItemText.instanceName(item), ItemText.instanceDetail(item)
	end

	local function renderBuy(id: string, current: InventoryClient.VendorView, special: boolean)
		local source = if special then current.special else current.listings
		if #source == 0 then
			window.addEmpty(UiText.get("vendor.noStock"))
		end
		for _, listing in source do
			local title, detail = listingTitle(listing)
			window.addRow({
				title = title,
				detail = detail,
				note = UiText.get("vendor.price", { gold = listing.price }),
				buttons = buyButtons(listing, id),
			})
		end
	end

	local function renderSell(id: string, current: InventoryClient.VendorView)
		local view = InventoryClient.getView()
		if view == nil then
			return
		end
		local any = false
		local function sellRow(itemId: string, title: string, detail: string, amount: number)
			any = true
			local value = current.sellValues[itemId] or 0
			local buttons: { ListWindow.ButtonSpec } = {}
			local function sell(count: number): ListWindow.ButtonSpec
				return {
					text = if count == 1
						then UiText.get("vendor.sell")
						else UiText.get("vendor.sellAll"),
					enabled = value > 0 and not busy,
					onActivated = function()
						if busy then
							return
						end
						busy = true
						local ok, code = InventoryClient.sell(id, itemId, count)
						afterAction(ok, code, "sold")
					end,
				}
			end
			table.insert(buttons, sell(1))
			if amount > 1 then
				table.insert(buttons, sell(math.min(amount, 99)))
			end
			window.addRow({
				title = title,
				detail = detail,
				note = if value > 0
					then UiText.get("vendor.sellValue", { gold = value })
					else UiText.get("vendor.notSellable"),
				buttons = buttons,
			})
		end
		for _, item in view.items do
			sellRow(
				item.id :: string,
				ItemText.instanceName(item),
				ItemText.instanceDetail(item),
				1
			)
		end
		for _, stack in view.stacks do
			sellRow(
				stack.id,
				UiText.get(
					"inv.amount",
					{ name = ItemText.stackName(stack.id), amount = stack.amount }
				),
				"",
				stack.amount
			)
		end
		if not any then
			window.addEmpty(UiText.get("inv.empty"))
		end
	end

	render = function()
		window.clear()
		local id = vendorId
		local current = vendor
		if id == nil or current == nil then
			window.addEmpty(UiText.get("vendor.loading"))
			return
		end
		window.setTitle(UiText.get("vendor.title", { name = UiText.get(current.nameKey) }))
		window.setCloseText(UiText.get("vendor.close"))
		local view = InventoryClient.getView()
		local info = if view then UiText.get("inv.gold", { gold = view.gold }) else ""
		if current.discount > 0 then
			info ..= "   " .. UiText.get(
				"vendor.discount",
				{ percent = ItemText.percent(current.discount) }
			)
		end
		window.setInfo(info)
		local tabs = {
			{ id = "buy", text = UiText.get("vendor.tab.buy") },
			{ id = "special", text = UiText.get("vendor.tab.special") },
			{ id = "sell", text = UiText.get("vendor.tab.sell") },
		}
		window.setTabs(tabs, tab, function(selected: string)
			tab = selected
			render()
		end)
		if tab == "buy" then
			renderBuy(id, current, false)
		elseif tab == "special" then
			renderBuy(id, current, true)
		else
			renderSell(id, current)
		end
	end

	window = ListWindow.new({
		name = "VendorWindow",
		displayOrder = DISPLAY_ORDER,
		backAction = BACK_ACTION,
		onHidden = function()
			vendorId = nil
			vendor = nil
		end,
	})
	InventoryClient.onChanged(function()
		if window.isShown() and vendor ~= nil and not busy then
			render()
		end
	end)

	local result = window :: any
	function result.open(id: string)
		vendorId = id
		vendor = nil
		tab = "buy"
		busy = false
		window.show()
		window.setMessage(greeting(), false)
		render()
		task.spawn(refresh)
	end
	return result :: VendorWindow
end

return VendorWindowView

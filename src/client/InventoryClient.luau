--!strict
-- InventoryClient: Client-Schnittstelle von Inventar und Händler (T-0030). Hält den Stand, den der Server
-- schickt (InventoryChanged), und ruft die Aktionen auf. Nur Anzeige und Absichten: Ausrüsten, Kaufen und
-- Verkaufen entscheidet der Server. Meldet der Klassen-Oberfläche die Klassenbücher (ClassClient.setBookSource).
--   InventoryClient.getView(): View?                  -- Gold, Plätze, Stapel, Einzelstücke, Ausrüstung
--   InventoryClient.onChanged(fn)
--   InventoryClient.equip(id) / unequip(key)          -- Antwort (ok, Code)
--   InventoryClient.getVendor(vendorId)               -- (VendorView?, Code)
--   InventoryClient.buy(vendorId, listingId, n) / sell(vendorId, itemId, n) -- (ok, Code, Gold?)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassClient = require(script.Parent.ClassClient)
local ItemText = require(script.Parent.ui.ItemText)

export type Instance = ItemText.Instance

export type View = {
	gold: number,
	slotsUsed: number,
	slotsTotal: number,
	stacks: { { id: string, amount: number } },
	items: { Instance },
	equipment: { [string]: Instance },
}

export type VendorView = {
	id: string,
	nameKey: string,
	roleKey: string,
	listings: { { [string]: any } },
	special: { { [string]: any } },
	discount: number,
	sellValues: { [string]: number },
}

type Listener = () -> ()

local LOG_PREFIX = "[InventoryClient]"
local VIEW_RETRY_SECONDS = 1.5 -- über der Rate-Grenze von GetInventory (1/s)
local VIEW_RETRIES = 3
local CLASS_BOOK_PREFIX = "book.class."

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getInventory = remotes:WaitForChild("GetInventory") :: RemoteFunction
local equipItem = remotes:WaitForChild("EquipItem") :: RemoteFunction
local unequipItem = remotes:WaitForChild("UnequipItem") :: RemoteFunction
local getVendor = remotes:WaitForChild("GetVendor") :: RemoteFunction
local buyFromVendor = remotes:WaitForChild("BuyFromVendor") :: RemoteFunction
local sellToVendor = remotes:WaitForChild("SellToVendor") :: RemoteFunction
local inventoryChanged = remotes:WaitForChild("InventoryChanged") :: RemoteEvent

local InventoryClient = {}

local view: View? = nil
local listeners: { Listener } = {}

local function notify()
	for _, listener in listeners do
		local ok, err = pcall(listener)
		if not ok then
			warn(string.format("%s Listener: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

local function invoke(remote: RemoteFunction, ...: any): (boolean, string, any)
	local args = table.pack(...)
	local invoked, ok, code, extra = pcall(function(): (any, any, any)
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not invoked or type(ok) ~= "boolean" or type(code) ~= "string" then
		return false, "noResponse", nil
	end
	return ok, code, extra
end

function InventoryClient.getView(): View?
	return view
end

function InventoryClient.onChanged(listener: Listener): ()
	table.insert(listeners, listener)
end

function InventoryClient.equip(id: string): (boolean, string)
	local ok, code = invoke(equipItem, id)
	return ok, code
end

function InventoryClient.unequip(key: string): (boolean, string)
	local ok, code = invoke(unequipItem, key)
	return ok, code
end

function InventoryClient.getVendor(vendorId: string): (VendorView?, string)
	local ok, code, vendor = invoke(getVendor, vendorId)
	if ok and type(vendor) == "table" then
		return vendor :: VendorView, code
	end
	return nil, code
end

function InventoryClient.buy(
	vendorId: string,
	listingId: string,
	amount: number
): (boolean, string, number?)
	local ok, code, cost = invoke(buyFromVendor, vendorId, listingId, amount)
	return ok, code, if type(cost) == "number" then cost else nil
end

function InventoryClient.sell(
	vendorId: string,
	itemId: string,
	amount: number
): (boolean, string, number?)
	local ok, code, gain = invoke(sellToVendor, vendorId, itemId, amount)
	return ok, code, if type(gain) == "number" then gain else nil
end

-- Klassenbücher im Inventar für die Klassen-Oberfläche (Buch lesen).
local function classBooks(): { ClassClient.BookEntry }
	local list: { ClassClient.BookEntry } = {}
	if view == nil then
		return list
	end
	for _, stack in view.stacks do
		if string.sub(stack.id, 1, #CLASS_BOOK_PREFIX) == CLASS_BOOK_PREFIX then
			table.insert(list, { itemId = stack.id, label = ItemText.stackName(stack.id) })
		end
	end
	return list
end

inventoryChanged.OnClientEvent:Connect(function(newView: any)
	if type(newView) == "table" then
		view = newView :: View
		notify()
	end
end)

ClassClient.setBookSource(classBooks)

task.spawn(function()
	for attempt = 1, VIEW_RETRIES do
		if view ~= nil then
			return
		end
		local ok, result = pcall(function(): any
			return getInventory:InvokeServer()
		end)
		if ok and type(result) == "table" and view == nil then
			view = result :: View
			notify()
			return
		end
		if attempt < VIEW_RETRIES then
			task.wait(VIEW_RETRY_SECONDS)
		end
	end
end)

return InventoryClient

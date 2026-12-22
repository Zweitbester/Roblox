--!strict
-- InventoryService: Inventar, Gold, Ausrüstung und NPC-Händler im Spielerprofil (T-0030). Der Server ist
-- allein zuständig; der Client schickt nur Ids und Mengen. Regeln: ItemCatalog, InventoryRules, MerchantRules
-- (rein, ReplicatedStorage.Shared); Unikat-Besitzwechsel: VendorTrade (Registry + Regal).
-- Remotes: GetInventory, EquipItem, UnequipItem, GetVendor, BuyFromVendor, SellToVendor, InventoryChanged.
-- Antwort der Funktionen: (ok: boolean, code: string, Wert?). Codes: siehe InventoryRules/MerchantRules,
-- dazu notLoaded, noCharacter, tooFar, noVendor, notListed, soldOut, shelfFull, unavailable, busy.
-- Anbindung: ClassService.setBookProvider (Klassenbücher) und setRequirementProvider("attunementStone").
-- API für andere Server-Systeme: grantStack, takeStack, grantGold, takeGold, grantItem, grantUnique,
-- getEquipment, getGold, onEvent.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local InventoryRules = require(ReplicatedStorage.Shared.InventoryRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local MerchantRules = require(ReplicatedStorage.Shared.MerchantRules)
local CharacterService = require(script.Parent.CharacterService)
local ClassService = require(script.Parent.ClassService)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGateway = require(script.Parent.RemoteGateway)
local UniqueItems = require(script.Parent.UniqueItems)
local VendorShelf = require(script.Parent.VendorShelf)
local LayerWorld = require(script.Parent.LayerWorld)
local NpcWorld = require(script.Parent.NpcWorld)
local VendorTrade = require(script.Parent.VendorTrade)

local LOG_PREFIX = "[InventoryService]"
local VENDOR_FOLDER_NAME = "Vendors"
local UNIQUE_LISTING_PREFIX = "U:"
local CHARISMA_ID = "charisma"
local NPC_HEIGHT = 5
local NPC_WIDTH = 2
local NPC_COLOR = Color3.fromRGB(196, 140, 92)

export type Listener = (eventName: string, data: { [string]: any }) -> ()

export type VendorView = {
	id: string,
	nameKey: string,
	roleKey: string,
	listings: { { [string]: any } },
	special: { { [string]: any } },
	discount: number,
	sellValues: { [string]: number }, -- [Stapel-Id oder Instanz-Id] = Erlös für 1 Stück (0 = nicht verkäuflich)
}

local InventoryService = {}

local itemConfig: ItemCatalog.Config? = nil
local merchantConfig: MerchantRules.Config? = nil
local trader: VendorTrade.Trader? = nil
local classesRaw: any = nil
local started = false
local listeners: { Listener } = {}

local function dataModule(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getItems(): ItemCatalog.Config
	return assert(itemConfig, "InventoryService.start wurde nicht aufgerufen")
end

local function getMerchants(): MerchantRules.Config
	return assert(merchantConfig, "InventoryService.start wurde nicht aufgerufen")
end

local function getTrader(): VendorTrade.Trader
	return assert(trader, "InventoryService.start wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in table.clone(listeners) do
		task.spawn(listener, eventName, data)
	end
end

-- Zugriff auf den Zustand ------------------------------------------------------------------------------

local function stateOf(player: Player): InventoryRules.State?
	local data = PlayerData.get(player)
	if data == nil then
		return nil
	end
	return InventoryRules.fromProfile(data)
end

local function pushView(player: Player, state: InventoryRules.State)
	RemoteGateway.fireClient("InventoryChanged", player, InventoryRules.view(getItems(), state))
	emit("Changed", { player = player, state = state }) -- T-0039: GatherService pflegt die Werkzeug-Attribute
	CharacterService.gearChanged(player) -- T-0054: An- und Ablegen wirkt sofort
end

local function commit(player: Player, state: InventoryRules.State)
	local data = PlayerData.get(player)
	if data == nil then
		return
	end
	InventoryRules.applyTo(data, state)
	pushView(player, state)
end

local function holderFor(player: Player): VendorTrade.Holder
	return {
		userId = player.UserId,
		get = function(): InventoryRules.State?
			return stateOf(player)
		end,
		set = function(state: InventoryRules.State)
			commit(player, state)
		end,
	}
end

-- Rabatt aus Charisma (stats.json derived.merchantDiscount).
local function discountOf(player: Player): number
	local view = CharacterService.getView(player)
	if view == nil then
		return 0
	end
	local charisma = (view.attributes :: any)[CHARISMA_ID]
	if type(charisma) ~= "number" then
		return 0
	end
	return MerchantRules.discount(getMerchants(), charisma)
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- Plätze der Händler dieses Servers (data/world/layerNpcs.json, T-0037), je Ebene einer; ohne Eintrag kein Händler.
local vendorSpots: { NpcWorld.Spot } = {}

-- Prüfung für alle Händler-Remotes: Charakter da, Händler bekannt, Nähe (der Server prüft immer selbst).
local function vendorFor(player: Player, vendorId: string): (MerchantRules.Vendor?, string)
	if CharacterService.get(player) == nil then
		return nil, "noCharacter"
	end
	local vendor = getMerchants().vendors[vendorId]
	local position = rootPosition(player)
	local placed, near = false, false
	for _, spot in vendorSpots do
		if spot.id == vendorId then
			placed = true
			if
				position ~= nil
				and (position - spot.position).Magnitude <= getMerchants().interactStuds
			then
				near = true
				break
			end
		end
	end
	if vendor == nil or not placed then
		return nil, "noVendor"
	end
	if not near then
		return nil, "tooFar"
	end
	return vendor, "ok"
end

-- Öffentliche API --------------------------------------------------------------------------------------

-- Ereignisse: "Equipped" { player, key, itemId }, "Unequipped" { player, key },
-- "Bought" / "Sold" { player, vendorId, itemId, amount, gold }, "Changed" { player, state } (nach jedem Commit).
function InventoryService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

function InventoryService.getView(player: Player): InventoryRules.View?
	local state = stateOf(player)
	if state == nil then
		return nil
	end
	return InventoryRules.view(getItems(), state)
end

-- Angelegte Stücke (Kopie): [Platzschlüssel] = Einzelstück. Leer ohne Profil.
function InventoryService.getEquipment(player: Player): { [string]: ItemCatalog.Instance }
	local state = stateOf(player)
	if state == nil then
		return {}
	end
	return table.clone(state.equipment)
end

function InventoryService.getGold(player: Player): number
	local state = stateOf(player)
	return if state then state.gold else 0
end

local function mutate(
	player: Player,
	change: (InventoryRules.State) -> (InventoryRules.State?, string)
): (boolean, string)
	local state = stateOf(player)
	if state == nil then
		return false, "notLoaded"
	end
	local result, code = change(state)
	if result == nil then
		return false, code
	end
	commit(player, result)
	return true, "ok"
end

function InventoryService.grantStack(
	player: Player,
	stackId: string,
	amount: number
): (boolean, string)
	return mutate(player, function(state)
		return InventoryRules.addStack(getItems(), state, stackId, amount)
	end)
end

function InventoryService.takeStack(
	player: Player,
	stackId: string,
	amount: number
): (boolean, string)
	return mutate(player, function(state)
		return InventoryRules.removeStack(state, stackId, amount)
	end)
end

function InventoryService.grantGold(player: Player, amount: number): (boolean, string)
	return mutate(player, function(state)
		return InventoryRules.addGold(getItems(), state, amount)
	end)
end

function InventoryService.takeGold(player: Player, amount: number): (boolean, string)
	return mutate(player, function(state)
		return InventoryRules.removeGold(state, amount)
	end)
end

-- Atomare Änderung des Inventars für andere Server-Systeme (Crafting, T-0029): change bekommt den aktuellen
-- State und liefert (neuer State oder nil, Code). Wird nur bei Erfolg geschrieben (ein Commit, ein Push).
function InventoryService.transact(
	player: Player,
	change: (
		InventoryRules.State,
		ItemCatalog.Config
	) -> (InventoryRules.State?, string)
): (boolean, string)
	return mutate(player, function(state)
		return change(state, getItems())
	end)
end

function InventoryService.getState(player: Player): InventoryRules.State?
	return stateOf(player)
end

function InventoryService.getItemConfig(): ItemCatalog.Config
	return getItems()
end

-- Einzelstück (Ausrüstung oder Werkzeug) ins Inventar. Rückgabe: (ok, code, Instanz-Id).
function InventoryService.grantItem(
	player: Player,
	item: ItemCatalog.Instance
): (boolean, string, string?)
	local state = stateOf(player)
	if state == nil then
		return false, "notLoaded", nil
	end
	local result, code, id = InventoryRules.addItem(getItems(), state, item)
	if result == nil then
		return false, code, nil
	end
	commit(player, result)
	return true, "ok", id
end

-- Unikat (z. B. Bossbeute): Platz wird vorher geprüft, dann legt die Registry den Datensatz mit dem Spieler
-- als Besitzer an und das Stück kommt ins Inventar. Rückgabe: (ok, code, uid).
function InventoryService.grantUnique(
	player: Player,
	registry: UniqueItems.Service,
	templateId: string,
	origin: string
): (boolean, string, string?)
	local items = getItems()
	if items.uniques[templateId] == nil then
		return false, "unknownItem", nil
	end
	local state = stateOf(player)
	if state == nil then
		return false, "notLoaded", nil
	end
	if InventoryRules.slotsFree(items, state) < 1 then
		return false, "noSpace", nil
	end
	local record, err = registry.create({
		templateId = templateId,
		origin = origin,
		owner = { kind = "player", id = tostring(player.UserId) },
		via = "drop",
	})
	if record == nil then
		return false, err or "unavailable", nil
	end
	local inst = ItemCatalog.newUnique(items, templateId, record.uid)
	local fresh = stateOf(player)
	local result = if inst ~= nil and fresh ~= nil
		then InventoryRules.addItem(items, fresh, inst)
		else nil
	if result == nil then
		warn(string.format("%s Unikat %s angelegt, aber nicht eingefügt", LOG_PREFIX, record.uid))
		return false, "noSpace", nil
	end
	commit(player, result)
	return true, "ok", record.uid
end

-- Ausrüsten ----------------------------------------------------------------------------------------------

local function equipContext(player: Player): InventoryRules.EquipContext?
	local character = CharacterService.get(player)
	if character == nil then
		return nil
	end
	local active = ClassService.getActive(player)
	local mainId = if active and active.main then active.main else character.startClass
	local entry = if classesRaw then classesRaw.classes[mainId] else nil
	local armorClass = if type(entry) == "table" then entry.armorClass else nil
	return {
		level = character.level,
		maxArmorClass = if type(armorClass) == "string" then armorClass else nil,
	}
end

function InventoryService.equip(player: Player, itemId: string): (boolean, string)
	local context = equipContext(player)
	if context == nil then
		return false, "noCharacter"
	end
	local keyResult: string? = nil
	local ok, code = mutate(player, function(state)
		local result, resultCode, key = InventoryRules.equip(getItems(), state, context, itemId)
		keyResult = key
		return result, resultCode
	end)
	if ok then
		emit("Equipped", { player = player, key = keyResult, itemId = itemId })
	end
	return ok, code
end

function InventoryService.unequip(player: Player, key: string): (boolean, string)
	local ok, code = mutate(player, function(state)
		return InventoryRules.unequip(getItems(), state, key)
	end)
	if ok then
		emit("Unequipped", { player = player, key = key })
	end
	return ok, code
end

-- Händler ------------------------------------------------------------------------------------------------

local function buildVendorView(player: Player, vendor: MerchantRules.Vendor): VendorView?
	local state = stateOf(player)
	if state == nil then
		return nil
	end
	local items = getItems()
	local merchants = getMerchants()
	local discount = discountOf(player)
	local listings: { { [string]: any } } = {}
	for _, listing in vendor.listings do
		table.insert(listings, {
			id = listing.id,
			stackId = listing.stackId,
			item = listing.template,
			pieces = listing.unitPieces,
			price = MerchantRules.unitPrice(listing, discount),
		})
	end
	local special: { { [string]: any } } = {}
	for _, entry in getTrader().shelfListings(vendor.id, discount) do
		table.insert(special, {
			id = UNIQUE_LISTING_PREFIX .. entry.uid,
			item = entry.item,
			price = entry.price,
		})
	end
	local sellValues: { [string]: number } = {}
	for id in state.stacks do
		local gain = MerchantRules.sellQuote(items, merchants, state, id, 1, discount)
		sellValues[id] = gain or 0
	end
	for _, item in state.items do
		local id = item.id :: string
		if item.kind == "unique" then
			sellValues[id] = MerchantRules.uniqueSellPrice(
				merchants,
				ItemCatalog.instanceValue(items, item),
				discount
			)
		else
			local gain = MerchantRules.sellQuote(items, merchants, state, id, 1, discount)
			sellValues[id] = gain or 0
		end
	end
	return {
		id = vendor.id,
		nameKey = vendor.nameKey,
		roleKey = vendor.roleKey,
		listings = listings,
		special = special,
		discount = discount,
		sellValues = sellValues,
	}
end

function InventoryService.getVendorView(player: Player, vendorId: string): (VendorView?, string)
	local vendor, code = vendorFor(player, vendorId)
	if vendor == nil then
		return nil, code
	end
	local view = buildVendorView(player, vendor)
	if view == nil then
		return nil, "notLoaded"
	end
	return view, "ok"
end

function InventoryService.buy(
	player: Player,
	vendorId: string,
	listingId: string,
	amount: number
): (boolean, string, number?)
	local vendor, code = vendorFor(player, vendorId)
	if vendor == nil then
		return false, code, nil
	end
	local discount = discountOf(player)
	local ok: boolean, resultCode: string, cost: number?
	if string.sub(listingId, 1, #UNIQUE_LISTING_PREFIX) == UNIQUE_LISTING_PREFIX then
		if amount ~= 1 then
			return false, "invalidAmount", nil
		end
		ok, resultCode, cost = getTrader().buyUnique(
			holderFor(player),
			vendorId,
			string.sub(listingId, #UNIQUE_LISTING_PREFIX + 1),
			discount
		)
	else
		ok, resultCode, cost =
			getTrader().buy(holderFor(player), vendorId, listingId, amount, discount)
	end
	if ok then
		emit("Bought", {
			player = player,
			vendorId = vendorId,
			itemId = listingId,
			amount = amount,
			gold = cost,
		})
	end
	return ok, resultCode, cost
end

function InventoryService.sell(
	player: Player,
	vendorId: string,
	itemId: string,
	amount: number
): (boolean, string, number?)
	local vendor, code = vendorFor(player, vendorId)
	if vendor == nil then
		return false, code, nil
	end
	local discount = discountOf(player)
	local state = stateOf(player)
	if state == nil then
		return false, "notLoaded", nil
	end
	local ok: boolean, resultCode: string, gain: number?
	local item = if ItemCatalog.isInstanceId(itemId)
		then InventoryRules.findItem(state, itemId)
		else nil
	if item ~= nil and item.kind == "unique" then
		if amount ~= 1 then
			return false, "invalidAmount", nil
		end
		ok, resultCode, gain = getTrader().sellUnique(holderFor(player), vendorId, itemId, discount)
	else
		ok, resultCode, gain =
			getTrader().sell(holderFor(player), vendorId, itemId, amount, discount)
	end
	if ok then
		emit("Sold", {
			player = player,
			vendorId = vendorId,
			itemId = itemId,
			amount = amount,
			gold = gain,
		})
	end
	return ok, resultCode, gain
end

-- Platzhalter-Händler in der Welt (einfache Parts, bis das 3D-Modell da ist) -------------------------

local function buildVendorNpc(vendor: MerchantRules.Vendor, at: Vector3, folder: Folder)
	local model = Instance.new("Model")
	model.Name = vendor.id
	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(NPC_WIDTH, NPC_HEIGHT, NPC_WIDTH)
	body.Anchored = true
	body.Color = NPC_COLOR
	body.Material = Enum.Material.SmoothPlastic
	body.Position = at + Vector3.new(0, NPC_HEIGHT / 2, 0)
	body.Parent = model
	model.PrimaryPart = body
	model:SetAttribute("VendorId", vendor.id)
	model:SetAttribute("NameKey", vendor.nameKey)
	model:SetAttribute("Interactable", true)
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VendorPrompt"
	prompt.ActionText = "" -- Beschriftung setzt der Client (UiText)
	prompt.MaxActivationDistance = getMerchants().interactStuds
	prompt.RequiresLineOfSight = false
	prompt.Parent = body
	model.Parent = folder
end

local function buildVendors()
	local old = Workspace:FindFirstChild(VENDOR_FOLDER_NAME)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = VENDOR_FOLDER_NAME
	for _, spot in vendorSpots do
		local layerName = LayerWorld.folderName(spot.layer)
		local layerFolder = folder:FindFirstChild(layerName)
		if layerFolder == nil then
			layerFolder = Instance.new("Folder")
			layerFolder.Name = layerName
			layerFolder.Parent = folder
		end
		buildVendorNpc(getMerchants().vendors[spot.id], spot.position, layerFolder :: Folder)
	end
	folder.Parent = Workspace
end

-- Ausrüstung im Kampf (T-0054) --------------------------------------------------------------------------

local function bindGear(config: EquipmentStats.Config)
	local derived, derivedError =
		DerivedStats.load(dataModule("balance", "stats"), dataModule("balance", "skillCast"))
	if derived == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(derivedError)), 0)
	end
	local derivedConfig: DerivedStats.Config = derived
	CharacterService.setGearProvider(function(player: Player): EquipmentStats.Gear?
		local character = CharacterService.get(player)
		if character == nil then
			return nil
		end
		local profile = CharacterService.classProfile(player)
		return EquipmentStats.compute(
			config,
			derivedConfig,
			InventoryService.getEquipment(player),
			if profile then profile.classId else character.startClass
		)
	end)
end

-- Anbindung an das Klassen-System -----------------------------------------------------------------------

local function bindClasses()
	ClassService.setBookProvider({
		peek = function(player: Player, itemId: string): ClassService.BookInfo?
			local state = stateOf(player)
			if state == nil or (state.stacks[itemId] or 0) < 1 then
				return nil
			end
			local info = ItemCatalog.info(getItems(), itemId)
			if info == nil or info.kind ~= "book" or info.a ~= "class" or info.b == nil then
				return nil
			end
			return { classId = info.b, quality = info.quality :: string }
		end,
		consume = function(player: Player, itemId: string): boolean
			local state = stateOf(player)
			if state == nil then
				return false
			end
			local result = InventoryRules.removeStack(state, itemId, 1)
			if result == nil then
				return false
			end
			commit(player, result)
			return true
		end,
	})
	local stoneId = ItemCatalog.coreId("attunementStone")
	ClassService.setRequirementProvider("attunementStone", {
		has = function(player: Player): boolean
			local state = stateOf(player)
			return state ~= nil and (state.stacks[stoneId] or 0) >= 1
		end,
		take = function(player: Player)
			local state = stateOf(player)
			if state == nil then
				return
			end
			local result = InventoryRules.removeStack(state, stoneId, 1)
			if result then
				commit(player, result)
			end
		end,
	})
end

-- Start --------------------------------------------------------------------------------------------------

-- Lädt und prüft die Daten, legt Handler, Händler-NPC und Klassen-Anbindung an. Einmal aus Bootstrap
-- aufrufen, nach ClassService. Fehlerhafte Daten brechen den Serverstart ab.
function InventoryService.start(): ()
	assert(not started, "InventoryService.start wurde zweimal aufgerufen")
	started = true

	local items, itemsError = ItemCatalog.load({
		equipment = dataModule("items", "equipment"),
		materials = dataModule("items", "materials"),
		consumables = dataModule("items", "consumables"),
		recipes = dataModule("items", "recipes"),
		uniques = dataModule("items", "uniques"),
		market = dataModule("balance", "market"),
		crafting = dataModule("balance", "crafting"),
		inventory = dataModule("balance", "inventory"),
	})
	if items == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(itemsError)), 0)
	end
	itemConfig = items
	local merchants, merchantError = MerchantRules.load(
		items,
		dataModule("balance", "vendors"),
		dataModule("balance", "market"),
		dataModule("balance", "stats"),
		dataModule("balance", "inventory")
	)
	if merchants == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(merchantError)), 0)
	end
	merchantConfig = merchants
	classesRaw = dataModule("balance", "classes")
	local gearConfig, gearError = EquipmentStats.load(
		dataModule("items", "equipment"),
		dataModule("balance", "crafting"),
		dataModule("items", "uniques")
	)
	if gearConfig == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(gearError)), 0)
	end
	bindGear(gearConfig)

	local registry = UniqueItems.new(DataStoreService:GetDataStore(UniqueItems.STORE_NAME))
	local shelf = VendorShelf.new(DataStoreService:GetDataStore(VendorShelf.STORE_NAME))
	trader = VendorTrade.new({
		items = items,
		merchants = merchants,
		registry = registry,
		shelf = shelf,
		now = os.time,
	})

	RemoteGateway.on("GetInventory", function(player: Player): ...any
		return InventoryService.getView(player)
	end)
	RemoteGateway.on("EquipItem", function(player: Player, ...: any): ...any
		local itemId: string = ...
		return InventoryService.equip(player, itemId)
	end)
	RemoteGateway.on("UnequipItem", function(player: Player, ...: any): ...any
		local key: string = ...
		return InventoryService.unequip(player, key)
	end)
	RemoteGateway.on("GetVendor", function(player: Player, ...: any): ...any
		local vendorId: string = ...
		local view, code = InventoryService.getVendorView(player, vendorId)
		return view ~= nil, code, view
	end)
	RemoteGateway.on("BuyFromVendor", function(player: Player, ...: any): ...any
		local vendorId: string, listingId: string, amount: number = ...
		return InventoryService.buy(player, vendorId, listingId, amount)
	end)
	RemoteGateway.on("SellToVendor", function(player: Player, ...: any): ...any
		local vendorId: string, itemId: string, amount: number = ...
		return InventoryService.sell(player, vendorId, itemId, amount)
	end)

	PlayerData.onLoaded(function(player: Player)
		local state = stateOf(player)
		if state == nil then
			return
		end
		local problem = InventoryRules.validate(items, state)
		if problem then
			warn(
				string.format(
					"%s Inventar von %d auffällig: %s",
					LOG_PREFIX,
					player.UserId,
					problem
				)
			)
		end
		pushView(player, state)
	end)

	local knownVendors: { [string]: boolean } = {}
	for vendorId in merchants.vendors do
		knownVendors[vendorId] = true
	end
	vendorSpots = NpcWorld.positions(knownVendors, nil).vendors
	buildVendors()
	bindClasses()
end

return InventoryService

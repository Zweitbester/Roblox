--!strict
-- Tests für ServerScriptService.Server.UniqueItems mit FakeDataStore (Vergleichen und Tauschen über
-- UpdateAsync, gleichzeitige Server, Wiederholung bei Fehlern; T-0016). Kein DataStore-Zugriff nötig.

local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local FakeDataStore = require(script.Parent.FakeDataStore)
local UniqueItemRules = require(ServerScriptService.Server.UniqueItemRules)
local UniqueItems = require(ServerScriptService.Server.UniqueItems)

local tests: { [string]: () -> () } = {}

local PLAYER_A: UniqueItemRules.Owner = { kind = "player", id = "1001" }
local PLAYER_B: UniqueItemRules.Owner = { kind = "player", id = "2002" }
local VENDOR: UniqueItemRules.Owner = { kind = "vendor", id = "lindenrast.schmied" }

local function setup(): (FakeDataStore.FakeDataStore, UniqueItems.Service)
	local store = FakeDataStore.new()
	local counter = 0
	local service = UniqueItems.new(store, {
		retries = 2,
		retryDelay = 0,
		now = function(): number
			return 5000
		end,
		newUid = function(): string
			counter += 1
			return "uid-" .. counter
		end,
	})
	return store, service
end

local function createItem(service: UniqueItems.Service): UniqueItemRules.Record
	local record, err = service.create({
		templateId = "u.knorrmahd.1",
		origin = "boss:knorrmahd",
		owner = PLAYER_A,
		via = "drop",
	})
	assert(record, "Anlegen fehlgeschlagen: " .. tostring(err))
	return record
end

tests["Anlegen schreibt den Datensatz unter der uid"] = function()
	local store, service = setup()
	local record = createItem(service)
	Expect.equal(record.uid, "uid-1", "uid")
	Expect.equal(store.data["uid-1"].owner.id, "1001", "gespeicherter Besitzer")
	local loaded = service.get("uid-1")
	assert(loaded, "Lesen fehlt")
	Expect.equal(loaded.rev, 1, "rev")
end

tests["Besitzwechsel wird gespeichert; veralteter zweiter Wechsel scheitert"] = function()
	local store, service = setup()
	createItem(service)
	local sold, err =
		service.transfer("uid-1", { expected = PLAYER_A, to = VENDOR, reason = "sell" })
	Expect.isNil(err, "Fehler")
	assert(sold, "Verkauf fehlt")
	Expect.equal(store.data["uid-1"].owner.kind, "vendor", "gespeicherter Besitzer")

	-- Ein zweiter Server glaubt noch, A besitze das Item, und will es an B handeln.
	local again, againErr = service.transfer(
		"uid-1",
		{ expected = PLAYER_A, to = PLAYER_B, reason = "trade:t2", via = "trade" }
	)
	Expect.isNil(again, "zweiter Verkauf")
	Expect.equal(againErr, "ownerMismatch", "Grund")
	Expect.equal(store.data["uid-1"].rev, 2, "nichts zusätzlich geschrieben")
end

tests["gleichzeitiger Server: Callback läuft erneut und lehnt dann ab"] = function()
	local store, service = setup()
	createItem(service)
	-- Während unser Callback läuft, verkauft ein anderer Server das Item an den Händler.
	store.interleave = function(key: string)
		local current = store.data[key]
		local other = UniqueItemRules.transfer(
			current,
			{ expected = PLAYER_A, to = VENDOR, reason = "sell" },
			4999
		)
		assert(other, "anderer Server")
		store:write(key, other)
	end
	local callsBefore = store.transformCalls
	local traded, err = service.transfer(
		"uid-1",
		{ expected = PLAYER_A, to = PLAYER_B, reason = "trade", via = "trade" }
	)
	Expect.isNil(traded, "Handel")
	Expect.equal(err, "ownerMismatch", "Grund")
	Expect.equal(store.transformCalls - callsBefore, 2, "Callback zweimal gelaufen")
	Expect.equal(store.data["uid-1"].owner.kind, "vendor", "Händler behält das Item")
	Expect.equal(store.data["uid-1"].rev, 2, "nur der andere Server hat geschrieben")
end

tests["unbekannte uid: notFound, nichts geschrieben"] = function()
	local store, service = setup()
	local result, err =
		service.transfer("fehlt", { expected = PLAYER_A, to = VENDOR, reason = "sell" })
	Expect.isNil(result, "Datensatz")
	Expect.equal(err, "notFound", "Grund")
	Expect.isNil(store.data["fehlt"], "kein Eintrag angelegt")
end

tests["Fehler des Speichers: Wiederholung, danach storeError"] = function()
	local store, service = setup()
	createItem(service)
	store.failNext = 2 -- zwei Fehler, retries = 2: dritter Versuch gelingt
	local sold, err =
		service.transfer("uid-1", { expected = PLAYER_A, to = VENDOR, reason = "sell" })
	Expect.isNil(err, "Fehler nach Wiederholung")
	Expect.truthy(sold, "Verkauf nach Wiederholung")

	store.failNext = 3 -- mehr Fehler als Versuche
	local result, finalErr = service.transfer(
		"uid-1",
		{ expected = VENDOR, to = PLAYER_B, reason = "buy", via = "vendor" }
	)
	Expect.isNil(result, "Datensatz")
	Expect.equal(finalErr, "storeError", "Grund")
	Expect.equal(store.data["uid-1"].owner.kind, "vendor", "unverändert")
end

tests["Wiederholung nach angekommenem Schreibvorgang meldet Erfolg (idempotent)"] = function()
	local store, service = setup()
	createItem(service)
	local request: UniqueItemRules.TransferRequest =
		{ expected = PLAYER_A, to = VENDOR, reason = "sell:t42" }
	local first = service.transfer("uid-1", request)
	assert(first, "erster Versuch fehlt")
	local again, err = service.transfer("uid-1", request)
	Expect.isNil(err, "Fehler bei Wiederholung")
	assert(again, "Wiederholung fehlt")
	Expect.equal(again.rev, 2, "rev unverändert")
	Expect.equal(store.data["uid-1"].rev, 2, "nichts zusätzlich geschrieben")
end

tests["kaputter Datensatz wird beim Lesen erkannt"] = function()
	local store, service = setup()
	store:write("kaputt", { v = 1, uid = "kaputt" })
	local record, err = service.get("kaputt")
	Expect.isNil(record, "Datensatz")
	Expect.equal(err, "invalid", "Grund")
end

return tests

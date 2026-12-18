--!strict
-- Tests für ServerScriptService.Server.UniqueItemRules (Registry-Besitzwechsel, T-0016).

local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local UniqueItemRules = require(ServerScriptService.Server.UniqueItemRules)

type Owner = UniqueItemRules.Owner

local tests: { [string]: () -> () } = {}

local PLAYER_A: Owner = { kind = "player", id = "1001" }
local PLAYER_B: Owner = { kind = "player", id = "2002" }
local VENDOR: Owner = { kind = "vendor", id = "lindenrast.schmied" }
local DESTROYED: Owner = { kind = "destroyed", id = "" }

local function newRecord(): UniqueItemRules.Record
	local record, err = UniqueItemRules.create("uid-1", {
		templateId = "u.knorrmahd.1",
		origin = "boss:knorrmahd",
		owner = PLAYER_A,
		via = "drop",
	}, 1000)
	assert(record, "Anlegen fehlgeschlagen: " .. tostring(err))
	return record
end

tests["neues Item: Besitzer, rev 1, ein Historieneintrag"] = function()
	local record = newRecord()
	Expect.equal(record.v, UniqueItemRules.RECORD_VERSION, "Version")
	Expect.equal(UniqueItemRules.ownerKey(record.owner), "player:1001", "Besitzer")
	Expect.equal(record.acquired.via, "drop", "Erwerbsweg")
	Expect.equal(record.rev, 1, "rev")
	Expect.equal(#record.history, 1, "Historie")
	Expect.isNil(UniqueItemRules.checkRecord(record), "Datensatz gültig")
end

tests["Anlegen mit ungültigen Werten wird abgelehnt"] = function()
	local base: UniqueItemRules.NewItem =
		{ templateId = "u.x", origin = "boss:x", owner = PLAYER_A, via = "drop" }
	Expect.isNil((UniqueItemRules.create(string.rep("x", 51), base, 0)), "uid zu lang")
	local destroyed = table.clone(base)
	destroyed.owner = DESTROYED
	Expect.isNil((UniqueItemRules.create("uid", destroyed, 0)), "zerstört angelegt")
	local badPlayer = table.clone(base)
	badPlayer.owner = { kind = "player", id = "abc" }
	Expect.isNil((UniqueItemRules.create("uid", badPlayer, 0)), "Spieler ohne userId")
end

tests["Besitzwechsel mit richtigem erwarteten Besitzer gelingt"] = function()
	local record = newRecord()
	local sold, err = UniqueItemRules.transfer(record, {
		expected = PLAYER_A,
		to = VENDOR,
		reason = "sell:lindenrast.schmied",
	}, 2000)
	Expect.isNil(err, "Fehler")
	assert(sold, "Datensatz fehlt")
	Expect.equal(
		UniqueItemRules.ownerKey(sold.owner),
		"vendor:lindenrast.schmied",
		"neuer Besitzer"
	)
	Expect.equal(sold.rev, 2, "rev erhöht")
	local last = sold.history[#sold.history]
	Expect.equal(last.from, "player:1001", "Historie von")
	Expect.equal(last.to, "vendor:lindenrast.schmied", "Historie an")
	Expect.equal(last.t, 2000, "Historie Zeit")
	-- Original unverändert (reine Funktion).
	Expect.equal(UniqueItemRules.ownerKey(record.owner), "player:1001", "Original Besitzer")
	Expect.equal(record.rev, 1, "Original rev")
end

tests["falscher erwarteter Besitzer wird abgelehnt (kein Duplikat)"] = function()
	local record = newRecord()
	local sold = UniqueItemRules.transfer(
		record,
		{ expected = PLAYER_A, to = VENDOR, reason = "sell" },
		2000
	)
	assert(sold, "Verkauf fehlt")
	-- Zweiter Server glaubt noch, A besitze das Item, und will es an B handeln.
	local traded, err = UniqueItemRules.transfer(
		sold,
		{ expected = PLAYER_A, to = PLAYER_B, reason = "trade:t1", via = "trade" },
		2001
	)
	Expect.isNil(traded, "Datensatz")
	Expect.equal(err, "ownerMismatch", "Grund")
end

tests["Kauf beim Händler setzt Erwerbsweg; an Spieler ohne via abgelehnt"] = function()
	local sold = UniqueItemRules.transfer(
		newRecord(),
		{ expected = PLAYER_A, to = VENDOR, reason = "sell" },
		2000
	)
	assert(sold, "Verkauf fehlt")
	local _, missingVia =
		UniqueItemRules.transfer(sold, { expected = VENDOR, to = PLAYER_B, reason = "buy" }, 2001)
	Expect.equal(missingVia, "invalidRequest", "ohne via")
	local bought = UniqueItemRules.transfer(
		sold,
		{ expected = VENDOR, to = PLAYER_B, reason = "buy", via = "vendor" },
		2001
	)
	assert(bought, "Kauf fehlt")
	Expect.equal(bought.acquired.via, "vendor", "via")
	Expect.equal(bought.acquired.from, "vendor:lindenrast.schmied", "from")
end

tests["zerstörte Items wechseln nie mehr den Besitzer"] = function()
	local destroyed = UniqueItemRules.transfer(
		newRecord(),
		{ expected = PLAYER_A, to = DESTROYED, reason = "salvage" },
		2000
	)
	assert(destroyed, "Zerstören fehlt")
	local _, err = UniqueItemRules.transfer(
		destroyed,
		{ expected = DESTROYED, to = PLAYER_A, reason = "undo", via = "drop" },
		2001
	)
	Expect.equal(err, "destroyed", "Grund")
end

tests["gleicher Besitzer und kaputter Datensatz werden abgelehnt"] = function()
	local _, same = UniqueItemRules.transfer(
		newRecord(),
		{ expected = PLAYER_A, to = PLAYER_A, reason = "x", via = "trade" },
		1
	)
	Expect.equal(same, "sameOwner", "gleicher Besitzer")
	local _, broken = UniqueItemRules.transfer(
		{ v = 1, uid = "x" },
		{ expected = PLAYER_A, to = VENDOR, reason = "x" },
		1
	)
	Expect.equal(broken, "invalidRecord", "kaputter Datensatz")
end

tests["Historie hält höchstens HISTORY_LIMIT Einträge, älteste fallen heraus"] = function()
	local record = newRecord()
	local owners = { PLAYER_A, VENDOR }
	for step = 1, UniqueItemRules.HISTORY_LIMIT + 5 do
		local from = owners[(step - 1) % 2 + 1]
		local to = owners[step % 2 + 1]
		local nextRecord = UniqueItemRules.transfer(
			record,
			{ expected = from, to = to, reason = "r" .. step, via = "trade" },
			1000 + step
		)
		assert(nextRecord, "Schritt " .. step)
		record = nextRecord
	end
	Expect.equal(#record.history, UniqueItemRules.HISTORY_LIMIT, "Länge")
	Expect.equal(
		record.history[#record.history].reason,
		"r" .. (UniqueItemRules.HISTORY_LIMIT + 5),
		"neuester"
	)
	Expect.equal(record.rev, UniqueItemRules.HISTORY_LIMIT + 6, "rev zählt weiter")
end

tests["alreadyApplied erkennt nur genau den letzten Wechsel"] = function()
	local request: UniqueItemRules.TransferRequest =
		{ expected = PLAYER_A, to = VENDOR, reason = "sell:t1" }
	local record = newRecord()
	Expect.equal(UniqueItemRules.alreadyApplied(record, request), false, "vor dem Wechsel")
	local sold = UniqueItemRules.transfer(record, request, 2000)
	assert(sold, "Verkauf fehlt")
	Expect.truthy(UniqueItemRules.alreadyApplied(sold, request), "gleicher Wechsel")
	local other: UniqueItemRules.TransferRequest =
		{ expected = PLAYER_A, to = VENDOR, reason = "sell:t2" }
	Expect.equal(UniqueItemRules.alreadyApplied(sold, other), false, "anderer reason")
end

tests["userIds nennt den Spieler-Besitzer (Löschanfragen)"] = function()
	Expect.deepEqual(UniqueItemRules.userIds(newRecord()), { 1001 }, "Spieler")
	local sold = UniqueItemRules.transfer(
		newRecord(),
		{ expected = PLAYER_A, to = VENDOR, reason = "sell" },
		2000
	)
	assert(sold, "Verkauf fehlt")
	Expect.deepEqual(UniqueItemRules.userIds(sold), {}, "Händler")
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.LayerActivity (wache und ruhende Ebenen, T-0053).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LayerActivity = require(ReplicatedStorage.Shared.LayerActivity)

local tests: { [string]: () -> () } = {}

local IDLE = 30

tests["eine belegte Ebene wacht genau einmal auf"] = function()
	local state: LayerActivity.State = {}
	local wake, sleep = LayerActivity.update(state, { [2] = true, [1] = true }, 0, IDLE)
	Expect.deepEqual(wake, { 1, 2 }, "aufgewacht")
	Expect.deepEqual(sleep, {}, "keine ruht")
	wake, sleep = LayerActivity.update(state, { [1] = true, [2] = true }, 1, IDLE)
	Expect.deepEqual(wake, {}, "schon wach")
	Expect.deepEqual(sleep, {}, "keine ruht")
end

tests["eine leere Ebene ruht erst nach der Wartezeit; Rückkehr davor setzt sie zurück"] = function()
	local state: LayerActivity.State = {}
	LayerActivity.update(state, { [3] = true }, 0, IDLE)
	local _, sleep = LayerActivity.update(state, {}, IDLE - 1, IDLE)
	Expect.deepEqual(sleep, {}, "noch wach")
	local wake = LayerActivity.update(state, { [3] = true }, IDLE - 1, IDLE)
	Expect.deepEqual(wake, {}, "nicht neu aufgebaut")
	_, sleep = LayerActivity.update(state, {}, IDLE + 5, IDLE)
	Expect.deepEqual(sleep, {}, "Wartezeit läuft ab der letzten Belegung")
	_, sleep = LayerActivity.update(state, {}, 2 * IDLE, IDLE)
	Expect.deepEqual(sleep, { 3 }, "ruht")
	wake = LayerActivity.update(state, { [3] = true }, 2 * IDLE + 1, IDLE)
	Expect.deepEqual(wake, { 3 }, "wacht wieder auf")
end

tests["echte Werte (encounters.json layers) sind gültig; Fehler nennen den Schlüssel"] = function()
	local encounters: any = require(ReplicatedStorage.Data.balance.encounters)
	local config, err = LayerActivity.readConfig(encounters.layers)
	Expect.isNil(err, "encounters.json")
	assert(config, "Werte fehlen")
	local raw: any = table.clone(encounters.layers)
	raw.idleDespawnSeconds = 0
	local bad, badErr = LayerActivity.readConfig(raw)
	Expect.isNil(bad, "abgelehnt")
	Expect.contains(badErr, "idleDespawnSeconds", "Meldung")
end

return tests

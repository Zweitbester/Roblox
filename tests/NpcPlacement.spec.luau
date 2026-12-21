--!strict
-- Tests für ReplicatedStorage.Shared.NpcPlacement (T-0037, B-0001/B-0003): Zuordnung von Händlern und
-- Werkbänken zu Ebene bzw. Entwicklungs-Level und Umrechnung Feld -> Weltposition. Eigene Testdaten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local NpcPlacement = require(ReplicatedStorage.Shared.NpcPlacement)

local tests: { [string]: () -> () } = {}

local VENDORS = { ["v.eins"] = true, ["v.zwei"] = true }
local STATIONS = { ["s.esse"] = true, ["s.gerb"] = true }

local function raw(): any
	return {
		version = 1,
		layers = {
			["1"] = {
				vendors = { { id = "v.eins", column = 3, row = 4 } },
				stations = {
					{ id = "s.esse", column = 5, row = 6 },
					{ id = "s.gerb", column = 7, row = 6 },
				},
			},
			["3"] = { vendors = { { id = "v.zwei", column = 2, row = 2 } }, stations = {} },
		},
		dev = {
			testwelt = { vendors = { { id = "v.eins", column = 9, row = 9 } }, stations = {} },
		},
	}
end

tests["resolve: Ebene mit Eintrag liefert Händler und Stationen"] = function()
	local result = NpcPlacement.resolve(raw(), 1, "wald01", VENDORS, STATIONS)
	Expect.equal(result.vendors["v.eins"].column, 3, "Händler Spalte")
	Expect.equal(result.vendors["v.eins"].row, 4, "Händler Reihe")
	Expect.equal(result.stations["s.gerb"].column, 7, "Station Spalte")
	Expect.equal(#result.warnings, 0, "keine Warnung")
end

tests["resolve: Ebene ohne Eintrag hat keine Händler und Stationen, ohne Warnung"] = function()
	local result = NpcPlacement.resolve(raw(), 10, "wald10", VENDORS, STATIONS)
	Expect.isNil(next(result.vendors), "Händler")
	Expect.isNil(next(result.stations), "Stationen")
	Expect.equal(#result.warnings, 0, "keine Warnung")
end

tests["resolve: Ebene 3 hat nur den Händler, keine Station"] = function()
	local result = NpcPlacement.resolve(raw(), 3, "wald03", VENDORS, STATIONS)
	Expect.truthy(result.vendors["v.zwei"], "Händler da")
	Expect.isNil(next(result.stations), "keine Station")
end

tests["resolve: Entwicklungs-Level nutzt dev und den Levelnamen"] = function()
	local result = NpcPlacement.resolve(raw(), nil, "testwelt", VENDORS, STATIONS)
	Expect.equal(result.vendors["v.eins"].column, 9, "dev-Eintrag")
	local other = NpcPlacement.resolve(raw(), nil, "anderes", VENDORS, STATIONS)
	Expect.isNil(next(other.vendors), "anderer Levelname ohne Eintrag")
end

tests["resolve: fehlende Datei ergibt leer mit Warnung"] = function()
	local result = NpcPlacement.resolve(nil, 1, "wald01", VENDORS, STATIONS)
	Expect.isNil(next(result.vendors), "Händler")
	Expect.isNil(next(result.stations), "Stationen")
	Expect.equal(#result.warnings, 1, "eine Warnung")
end

tests["resolve: unbekannte Id, ungültiges Feld und Doppelung werden gemeldet und übersprungen"] = function()
	local data = raw()
	data.layers["1"].vendors = {
		{ id = "v.eins", column = 3, row = 4 },
		{ id = "v.eins", column = 8, row = 8 },
		{ id = "gibtsnicht", column = 1, row = 1 },
		{ id = "v.zwei", column = 0, row = 1 },
		{ id = "v.zwei", column = 1.5, row = 1 },
		{ column = 1, row = 1 },
	}
	local result = NpcPlacement.resolve(data, 1, "wald01", VENDORS, STATIONS)
	Expect.equal(result.vendors["v.eins"].column, 3, "erster Eintrag gilt")
	Expect.isNil(result.vendors["v.zwei"], "ungültig übersprungen")
	Expect.equal(#result.warnings, 5, "fünf Warnungen")
end

tests["worldPosition: Feldmitte relativ zur Levelmitte (wie KitImporter)"] = function()
	-- 5 x 5 Felder, Feldgröße 8: Mittelfeld (3, 3) liegt im Ursprung.
	local x, y, z = NpcPlacement.worldPosition(3, 3, 5, 5, 8)
	Expect.equal(x, 0, "x Mitte")
	Expect.equal(y, 0, "y Boden")
	Expect.equal(z, 0, "z Mitte")
	local x1, _, z1 = NpcPlacement.worldPosition(1, 5, 5, 5, 8)
	Expect.equal(x1, -16, "links")
	Expect.equal(z1, 16, "Reihe nach unten = +Z")
end

tests["worldPosition: gerade Levelbreite liegt zwischen zwei Feldern"] = function()
	local x, _, z = NpcPlacement.worldPosition(1, 1, 4, 2, 8)
	Expect.equal(x, -12, "x")
	Expect.equal(z, -4, "z")
end

tests["resolve: fehlende Id-Liste (nil) überspringt die Prüfung dieser Art, ohne Warnung"] = function()
	local onlyVendors = NpcPlacement.resolve(raw(), 1, "wald01", VENDORS, nil)
	Expect.equal(#onlyVendors.warnings, 0, "Stationen nicht geprüft: keine Warnung")
	Expect.truthy(onlyVendors.vendors["v.eins"], "Händler bleibt")
	Expect.isNil(next(onlyVendors.stations), "Stationen werden nicht übernommen")
	local onlyStations = NpcPlacement.resolve(raw(), 1, "wald01", nil, STATIONS)
	Expect.equal(#onlyStations.warnings, 0, "Händler nicht geprüft: keine Warnung")
	Expect.truthy(onlyStations.stations["s.esse"], "Station bleibt")
	Expect.isNil(next(onlyStations.vendors), "Händler werden nicht übernommen")
end

return tests

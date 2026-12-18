--!strict
-- Tests für ReplicatedStorage.Shared.PlaceRules (Hub + Themen-Places, T-0016).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)

local tests: { [string]: () -> () } = {}

local function sample(): any
	return {
		levelsPerTheme = 10,
		places = {
			{ id = "hub", kind = "hub", placeId = 111 },
			{ id = "theme01", kind = "theme", theme = 1, placeId = 201 },
			{ id = "theme02", kind = "theme", theme = 2, placeId = 0 },
		},
	}
end

local function load(raw: any): PlaceRules.PlaceTable
	local placeTable, err = PlaceRules.load(raw)
	assert(placeTable, "Laden fehlgeschlagen: " .. tostring(err))
	return placeTable
end

tests["data/world/places.json: ein Hub und 10 Themen"] = function()
	local placeTable = load(require(ReplicatedStorage.Data.world.places))
	Expect.equal(placeTable.hub.id, "hub", "Hub")
	Expect.equal(placeTable.themeCount, 10, "Themen")
	Expect.equal(#placeTable.places, 11, "Places")
	Expect.equal(placeTable.levelsPerTheme, 10, "Ebenen je Thema")
end

tests["PlaceId bestimmt die Rolle, unbekannt oder 0 ist dev"] = function()
	local placeTable = load(sample())
	Expect.equal(PlaceRules.resolve(placeTable, 111).id, "hub", "Hub")
	local theme = PlaceRules.resolve(placeTable, 201)
	Expect.equal(theme.kind, "theme", "Art")
	Expect.equal(theme.theme, 1, "Thema")
	Expect.equal(PlaceRules.resolve(placeTable, 0).kind, "dev", "PlaceId 0")
	Expect.equal(PlaceRules.resolve(placeTable, 999).kind, "dev", "unbekannte PlaceId")
end

tests["Ebene zu Thema und Place, Ebenenbereich"] = function()
	local placeTable = load(sample())
	Expect.equal(PlaceRules.themeOfLevel(placeTable, 1), 1, "Ebene 1")
	Expect.equal(PlaceRules.themeOfLevel(placeTable, 10), 1, "Ebene 10")
	Expect.equal(PlaceRules.themeOfLevel(placeTable, 11), 2, "Ebene 11")
	Expect.isNil(PlaceRules.themeOfLevel(placeTable, 21), "Ebene über dem letzten Thema")
	Expect.isNil(PlaceRules.themeOfLevel(placeTable, 0), "Ebene 0")
	Expect.isNil(PlaceRules.themeOfLevel(placeTable, 1.5), "Kommazahl")
	local place = PlaceRules.placeForLevel(placeTable, 15)
	Expect.equal(place and place.id, "theme02", "Place von Ebene 15")
	local first, last = PlaceRules.levelRange(placeTable, 2)
	Expect.equal(first, 11, "erste Ebene von Thema 2")
	Expect.equal(last, 20, "letzte Ebene von Thema 2")
end

tests["fehlerhafte Place-Tabellen werden abgelehnt"] = function()
	local twoHubs = sample()
	table.insert(twoHubs.places, { id = "hub2", kind = "hub", placeId = 0 })
	Expect.contains(select(2, PlaceRules.load(twoHubs)), "mehr als ein Hub", "zwei Hubs")

	local gap = sample()
	gap.places[3].theme = 3
	Expect.contains(select(2, PlaceRules.load(gap)), "Thema 2 fehlt", "Lücke")

	local duplicatePlaceId = sample()
	duplicatePlaceId.places[3].placeId = 201
	Expect.contains(
		select(2, PlaceRules.load(duplicatePlaceId)),
		"placeId doppelt",
		"PlaceId doppelt"
	)

	local reserved = sample()
	reserved.places[3].id = "dev"
	Expect.contains(select(2, PlaceRules.load(reserved)), "reserviert", "id dev")

	local noHub = sample()
	table.remove(noHub.places, 1)
	Expect.contains(select(2, PlaceRules.load(noHub)), "kein Hub", "ohne Hub")
end

return tests

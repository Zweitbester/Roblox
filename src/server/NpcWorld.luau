--!strict
-- NpcWorld: Weltpositionen der Händler und Werkbänke dieses Servers (T-0037, je Ebene seit T-0053). Ebenen und
-- Versatz: LayerWorld.plan; Platzierung: data/world/layerNpcs.json; Zuordnung und Umrechnung in die Feldmitte:
-- Shared.NpcPlacement (rein, getestet). Dieselbe Id darf in mehreren Ebenen stehen (ein Platz je Ebene).
-- Lässt sich die Welt nicht lesen, gibt es keine Händler und Stationen (Warnung).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local NpcPlacement = require(ReplicatedStorage.Shared.NpcPlacement)
local LayerWorld = require(script.Parent.LayerWorld)

local LOG_PREFIX = "[NpcWorld]"
local WAIT_SECONDS = 10

export type Spot = {
	id: string,
	layer: number,
	position: Vector3, -- Feldmitte auf Bodenhöhe
}

export type Positions = {
	vendors: { Spot },
	stations: { Spot },
}

local NpcWorld = {}

local function moduleData(parent: Instance?, name: string): any
	local module = if parent then parent:FindFirstChild(name) else nil
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end
	local ok, value = pcall(require, module)
	return if ok then value else nil
end

-- knownVendors/knownStations: Ids aus vendors.json bzw. craftingMvp.json; nil = diese Art nicht lesen (Händler-
-- und Stationsdienst fragen je nur ihre Hälfte, es gibt dann keine Warnung „unbekannt“ für die andere).
-- Reihenfolge: Ebene aufsteigend, darin nach Id.
function NpcWorld.positions(
	knownVendors: { [string]: boolean }?,
	knownStations: { [string]: boolean }?
): Positions
	local result: Positions = { vendors = {}, stations = {} }
	local plan, planError = LayerWorld.plan()
	if plan == nil then
		warn(string.format("%s Keine Händler und Stationen: %s", LOG_PREFIX, tostring(planError)))
		return result
	end
	local data = ReplicatedStorage:WaitForChild("Data", WAIT_SECONDS)
	local worldData = if data then data:WaitForChild("world", WAIT_SECONDS) else nil
	local npcRaw = moduleData(worldData, "layerNpcs")

	for _, number in plan.order do
		local info = plan.layers[number]
		local placement = NpcPlacement.resolve(
			npcRaw,
			info.entryLayer,
			info.levelName,
			knownVendors,
			knownStations
		)
		for _, message in placement.warnings do
			warn(string.format("%s %s (Level %s)", LOG_PREFIX, message, info.levelName))
		end
		local function convert(spots: { [string]: NpcPlacement.Spot }, into: { Spot })
			local ids: { string } = {}
			for id in spots do
				table.insert(ids, id)
			end
			table.sort(ids)
			for _, id in ids do
				local spot = spots[id]
				if spot.column > info.level.width or spot.row > info.level.height then
					warn(
						string.format(
							"%s %q liegt außerhalb des Levels %s (Spalte %d, Reihe %d)",
							LOG_PREFIX,
							id,
							info.levelName,
							spot.column,
							spot.row
						)
					)
				else
					table.insert(into, {
						id = id,
						layer = number,
						position = LayerWorld.cellPosition(number, spot.column, spot.row) :: Vector3,
					})
				end
			end
		end
		convert(placement.vendors, result.vendors)
		convert(placement.stations, result.stations)
	end
	return result
end

return NpcWorld

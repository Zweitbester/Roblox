--!strict
-- NpcWorld: Weltpositionen der Händler und Werkbänke dieses Servers (T-0037). Liest die gebaute Ebene bzw. das
-- Entwicklungs-Level wie der LevelBuilder (LevelLoader), die Platzierung aus data/world/layerNpcs.json und die
-- Feldgröße aus data/balance/world.json; Zuordnung und Umrechnung: Shared.NpcPlacement (rein, getestet).
-- Fehlt die Datei oder lässt sich das Level nicht lesen, gibt es keine Händler und Stationen (Warnung).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local NpcPlacement = require(ReplicatedStorage.Shared.NpcPlacement)
local LevelLoader = require(script.Parent.LevelLoader)

local LOG_PREFIX = "[NpcWorld]"
local WAIT_SECONDS = 10

export type Positions = {
	vendors: { [string]: Vector3 },
	stations: { [string]: Vector3 },
}

local NpcWorld = {}

local function folderOf(parent: Instance, name: string): Instance?
	return parent:WaitForChild(name, WAIT_SECONDS)
end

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
function NpcWorld.positions(
	knownVendors: { [string]: boolean }?,
	knownStations: { [string]: boolean }?
): Positions
	local result: Positions = { vendors = {}, stations = {} }
	local data = folderOf(ReplicatedStorage, "Data")
	local worldData = if data then data:WaitForChild("world", WAIT_SECONDS) else nil
	local levels = if data then data:WaitForChild("levels", WAIT_SECONDS) else nil
	local balance = if data then data:WaitForChild("balance", WAIT_SECONDS) else nil
	local config = KitMapping.readConfig(moduleData(balance, "world"))
	local loaded: LevelLoader.Loaded? = nil
	if worldData and levels then
		local err: string?
		loaded, err = LevelLoader.load({
			layersRaw = moduleData(worldData, "layers"),
			settlementsRaw = moduleData(worldData, "settlements"),
			placesRaw = moduleData(worldData, "places"),
			levels = levels,
		})
		if loaded == nil then
			warn(string.format("%s Level nicht lesbar: %s", LOG_PREFIX, tostring(err)))
		end
	end
	if loaded == nil or config == nil then
		warn(LOG_PREFIX .. " Keine Händler und Stationen (Level oder world.json fehlt).")
		return result
	end
	local current: LevelLoader.Loaded = loaded
	local cellSize = config.cellSize
	local placement = NpcPlacement.resolve(
		moduleData(worldData, "layerNpcs"),
		current.layer,
		current.levelName,
		knownVendors,
		knownStations
	)
	for _, message in placement.warnings do
		warn(string.format("%s %s (Level %s)", LOG_PREFIX, message, current.levelName))
	end
	local function convert(spots: { [string]: NpcPlacement.Spot }, into: { [string]: Vector3 })
		for id, spot in spots do
			if spot.column > current.level.width or spot.row > current.level.height then
				warn(
					string.format(
						"%s %q liegt außerhalb des Levels %s (Spalte %d, Reihe %d)",
						LOG_PREFIX,
						id,
						current.levelName,
						spot.column,
						spot.row
					)
				)
			else
				local x, y, z = NpcPlacement.worldPosition(
					spot.column,
					spot.row,
					current.level.width,
					current.level.height,
					cellSize
				)
				into[id] = Vector3.new(x, y, z)
			end
		end
	end
	convert(placement.vendors, result.vendors)
	convert(placement.stations, result.stations)
	return result
end

return NpcWorld

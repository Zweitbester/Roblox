--!strict
-- LayerExits: reine Regeln für die Übergänge und den Rand der Ebenen (T-0053 Teil b).
--  * Auslösebereiche je Ebene aus dem Level: Ausgänge `<`/`>` (ganze Breite der Öffnung, von der Kartenkante
--    exitTriggerDepthCells Felder nach innen), Portal `O`, Themen-Tor `T`.
--  * Wohin ein Ausgang führt, Abklingzeiten, Kartenrand, Randwände und der Weg bis zur Kante (Sprung-Skills).
-- Die Koordinaten entsprechen KitImporter: Levelmitte = Versatz der Ebene, Reihe nach unten = +Z.
-- Werte: data/balance/world.json. Rein (keine Roblox-Dienste); Tests: tests/LayerExits.spec.luau.

local LevelParser = require(script.Parent.LevelParser)

export type ZoneKind = "exitUp" | "exitDown" | "portal" | "themeGate"

export type Bounds = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type Zone = {
	kind: ZoneKind,
	bounds: Bounds,
}

export type Config = {
	depthCells: number, -- Tiefe eines Ausgangs-Bereichs ab der Kartenkante, in Feldern (1 bis 2)
	portalMarginCells: number, -- Portal: Rand um die Felder (das Modell kann die Öffnung verengen)
	travelCooldownSeconds: number,
	hintCooldownSeconds: number,
	pollSeconds: number,
	wallThickness: number,
	wallHeight: number, -- Oberkante der Randwand über dem Boden
	wallDepth: number, -- Unterkante der Randwand unter dem Boden
	fallRescueY: number, -- wer tiefer fällt, wird zurückgesetzt
	bannerSeconds: number,
}

export type State = {
	inside: ZoneKind?,
	travelReadyAt: number,
	hintReadyAt: number,
}

export type Action = "travel" | "hint"

export type Box = {
	center: Vector3,
	size: Vector3,
}

local MIN_DEPTH_CELLS = 1
-- Mehr geht nicht: Die Ankunft liegt 3 Felder vom Ausgang (LayerArrival), sonst löste sie den Rückweg aus.
local MAX_DEPTH_CELLS = 2

local LayerExits = {}

local function isPositive(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

-- Prüft die Übergangs-Werte aus data/balance/world.json. Fehler: (nil, Meldung).
function LayerExits.readConfig(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "data/balance/world.json enthält keine Tabelle."
	end
	for _, key in
		{
			"travelCooldownSeconds",
			"travelHintCooldownSeconds",
			"travelPollSeconds",
			"edgeWallThickness",
			"edgeWallHeight",
			"edgeWallDepth",
			"layerBannerSeconds",
		}
	do
		if not isPositive(raw[key]) then
			return nil,
				string.format("data/balance/world.json: %q muss eine Zahl größer 0 sein.", key)
		end
	end
	local depth = raw.exitTriggerDepthCells
	if not isPositive(depth) or depth < MIN_DEPTH_CELLS or depth > MAX_DEPTH_CELLS then
		return nil, 'data/balance/world.json: "exitTriggerDepthCells" muss zwischen 1 und 2 liegen.'
	end
	local margin = raw.portalTriggerMarginCells
	if type(margin) ~= "number" or margin < 0 or margin > 1 then
		return nil,
			'data/balance/world.json: "portalTriggerMarginCells" muss zwischen 0 und 1 liegen.'
	end
	local rescue = raw.fallRescueY
	if type(rescue) ~= "number" or rescue >= 0 or -rescue > raw.edgeWallDepth then
		return nil,
			'data/balance/world.json: "fallRescueY" muss negativ und höchstens "edgeWallDepth" tief sein.'
	end
	return {
		depthCells = depth,
		portalMarginCells = margin,
		travelCooldownSeconds = raw.travelCooldownSeconds,
		hintCooldownSeconds = raw.travelHintCooldownSeconds,
		pollSeconds = raw.travelPollSeconds,
		wallThickness = raw.edgeWallThickness,
		wallHeight = raw.edgeWallHeight,
		wallDepth = raw.edgeWallDepth,
		fallRescueY = rescue,
		bannerSeconds = raw.layerBannerSeconds,
	},
		nil
end

-- Kartenrand der Ebene (Außenkanten der äußersten Felder).
function LayerExits.mapBounds(level: LevelParser.Level, cellSize: number, offset: Vector3): Bounds
	local halfX = level.width * cellSize / 2
	local halfZ = level.height * cellSize / 2
	return {
		minX = offset.X - halfX,
		maxX = offset.X + halfX,
		minZ = offset.Z - halfZ,
		maxZ = offset.Z + halfZ,
	}
end

-- Rechteck um die Felder einer Gruppe.
local function cellsBounds(
	level: LevelParser.Level,
	cells: { LevelParser.Cell },
	cellSize: number,
	offset: Vector3
): Bounds
	local map = LayerExits.mapBounds(level, cellSize, offset)
	local minColumn, maxColumn, minRow, maxRow = math.huge, 0, math.huge, 0
	for _, cell in cells do
		minColumn = math.min(minColumn, cell.column)
		maxColumn = math.max(maxColumn, cell.column)
		minRow = math.min(minRow, cell.row)
		maxRow = math.max(maxRow, cell.row)
	end
	return {
		minX = map.minX + (minColumn - 1) * cellSize,
		maxX = map.minX + maxColumn * cellSize,
		minZ = map.minZ + (minRow - 1) * cellSize,
		maxZ = map.minZ + maxRow * cellSize,
	}
end

-- Ausgang: ganze Breite der Öffnung; von der Kartenkante, an der er liegt, depthCells Felder nach innen.
local function exitBounds(
	level: LevelParser.Level,
	cells: { LevelParser.Cell },
	cellSize: number,
	offset: Vector3,
	depthCells: number
): Bounds
	local bounds = cellsBounds(level, cells, cellSize, offset)
	local map = LayerExits.mapBounds(level, cellSize, offset)
	local extra = (depthCells - 1) * cellSize
	local width = bounds.maxX - bounds.minX
	local height = bounds.maxZ - bounds.minZ
	-- Quer zur Öffnung (schmale Seite) nach innen verlängern.
	if width <= height then
		if bounds.minX <= map.minX then
			bounds.maxX += extra
		elseif bounds.maxX >= map.maxX then
			bounds.minX -= extra
		end
	else
		if bounds.minZ <= map.minZ then
			bounds.maxZ += extra
		elseif bounds.maxZ >= map.maxZ then
			bounds.minZ -= extra
		end
	end
	return bounds
end

-- Alle Auslösebereiche einer Ebene.
function LayerExits.zones(
	level: LevelParser.Level,
	cellSize: number,
	offset: Vector3,
	config: Config
): { Zone }
	local zones: { Zone } = {}
	if #level.exitsUp > 0 then
		table.insert(zones, {
			kind = "exitUp" :: ZoneKind,
			bounds = exitBounds(level, level.exitsUp, cellSize, offset, config.depthCells),
		})
	end
	if #level.exitsDown > 0 then
		table.insert(zones, {
			kind = "exitDown" :: ZoneKind,
			bounds = exitBounds(level, level.exitsDown, cellSize, offset, config.depthCells),
		})
	end
	if #level.portals > 0 then
		local bounds = cellsBounds(level, level.portals, cellSize, offset)
		local margin = config.portalMarginCells * cellSize
		bounds.minX -= margin
		bounds.maxX += margin
		bounds.minZ -= margin
		bounds.maxZ += margin
		table.insert(zones, { kind = "portal" :: ZoneKind, bounds = bounds })
	end
	if #level.themeGates > 0 then
		table.insert(zones, {
			kind = "themeGate" :: ZoneKind,
			bounds = cellsBounds(level, level.themeGates, cellSize, offset),
		})
	end
	return zones
end

function LayerExits.contains(bounds: Bounds, position: Vector3): boolean
	return position.X >= bounds.minX
		and position.X <= bounds.maxX
		and position.Z >= bounds.minZ
		and position.Z <= bounds.maxZ
end

-- Bereich an der Position (die Höhe zählt nicht); nil außerhalb aller Bereiche.
function LayerExits.zoneAt(zones: { Zone }, position: Vector3): ZoneKind?
	for _, zone in zones do
		if LayerExits.contains(zone.bounds, position) then
			return zone.kind
		end
	end
	return nil
end

-- Ziel eines Ausgangs auf Ebene layer: (Zielebene, Ankunft). Portal und Themen-Tor: nil.
function LayerExits.target(kind: ZoneKind, layer: number): (number?, ("exitDown" | "exitUp")?)
	if kind == "exitUp" then
		return layer + 1, "exitDown"
	elseif kind == "exitDown" then
		return layer - 1, "exitUp"
	end
	return nil, nil
end

function LayerExits.newState(): State
	return { inside = nil, travelReadyAt = 0, hintReadyAt = 0 }
end

-- Ein Takt für einen Spieler. Ausgänge: "travel", sobald die Abklingzeit um ist. Portal und Themen-Tor:
-- "hint" nur beim Betreten und höchstens alle hintCooldownSeconds.
function LayerExits.step(state: State, kind: ZoneKind?, now: number, config: Config): Action?
	local entered = state.inside ~= kind
	state.inside = kind
	if kind == nil then
		return nil
	end
	if kind == "exitUp" or kind == "exitDown" then
		if now >= state.travelReadyAt then
			state.travelReadyAt = now + config.travelCooldownSeconds
			return "travel"
		end
	elseif entered and now >= state.hintReadyAt then
		state.hintReadyAt = now + config.hintCooldownSeconds
		return "hint"
	end
	return nil
end

-- Vier Wände um den Kartenrand; die Innenseite liegt auf der Kante, die Ecken überlappen.
function LayerExits.wallBoxes(map: Bounds, config: Config): { Box }
	local thickness = config.wallThickness
	local height = config.wallHeight + config.wallDepth
	local y = (config.wallHeight - config.wallDepth) / 2
	local centerX = (map.minX + map.maxX) / 2
	local centerZ = (map.minZ + map.maxZ) / 2
	local spanX = map.maxX - map.minX + 2 * thickness
	local spanZ = map.maxZ - map.minZ + 2 * thickness
	return {
		{
			center = Vector3.new(map.minX - thickness / 2, y, centerZ),
			size = Vector3.new(thickness, height, spanZ),
		},
		{
			center = Vector3.new(map.maxX + thickness / 2, y, centerZ),
			size = Vector3.new(thickness, height, spanZ),
		},
		{
			center = Vector3.new(centerX, y, map.minZ - thickness / 2),
			size = Vector3.new(spanX, height, thickness),
		},
		{
			center = Vector3.new(centerX, y, map.maxZ + thickness / 2),
			size = Vector3.new(spanX, height, thickness),
		},
	}
end

-- Weg von position entlang direction (nur X/Z, Einheitsvektor) bis zum Kartenrand; nil ohne Richtung.
function LayerExits.edgeDistance(map: Bounds, position: Vector3, direction: Vector3): number?
	local nearest: number? = nil
	local function consider(from: number, along: number, low: number, high: number)
		if math.abs(along) < 1e-6 then
			return
		end
		local edge = if along > 0 then high else low
		local distance = math.max(0, (edge - from) / along)
		if nearest == nil or distance < nearest then
			nearest = distance
		end
	end
	consider(position.X, direction.X, map.minX, map.maxX)
	consider(position.Z, direction.Z, map.minZ, map.maxZ)
	return nearest
end

return LayerExits

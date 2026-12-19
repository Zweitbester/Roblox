--!strict
-- KitMapping: ordnet jedem Levelfeld die Bauteile des Modular-Kits zu (Zeichen -> Bauteil-Name).
-- Rein: keine Roblox-Dienste; Tests in tests/KitMapping.spec.luau. Das Instanzen-Bauen steht in
-- src/server/KitImporter.luau. Raster und Maße: design/art-style.md (Gebäude-Module, 8 Studs).
--
-- Konvention für Kit-Modelle (3d-artist): Der Ursprung (Pivot) liegt in der Mitte der Unterkante.
-- Der Importer setzt ihn auf die Unterkante des Bauteils (`bottom`, Bodenoberkante = Y 0).

local LevelParser = require(script.Parent.LevelParser)

export type Config = {
	cellSize: number,
	floorThickness: number,
	wallHeight: number,
	stepHeight: number,
	waterDepth: number, -- Tiefe des Wasserbetts unter der Bodenoberkante
	waterSurfaceDrop: number, -- Wasseroberfläche liegt so weit unter der Bodenoberkante
	markerHeight: number, -- Höhe der Markierungsplatten (R, M, H, <, >)
	markerFootprint: number, -- Anteil der Feldkante, den eine Markierungsplatte belegt
	waystoneHeight: number,
	waystoneFootprint: number,
	gatherNodeHeight: number, -- Höhe der Sammelstelle (Platzhalter)
	gatherNodeFootprint: number, -- Anteil der Feldkante, den eine Sammelstelle belegt
	mergeMaxCells: number, -- größte Kantenlänge (in Feldern) eines zusammengefassten Bauteils
}

export type Role = "floor" | "structure" | "water" | "marker" | "spawn"

export type Piece = {
	kitName: string, -- Name des Bauteils im Kit, z. B. "Wall" oder "Block3"
	partName: string, -- Name der erzeugten Instanz, z. B. "Wall_3_4"
	namePrefix: string, -- Teil des Namens vor "_Spalte_Reihe", z. B. "Wall"
	role: Role,
	style: string, -- Schlüssel für das Platzhalter-Aussehen
	tag: string?, -- CollectionService-Tag für Spielcode (Marker)
	bottom: number, -- Y der Unterkante
	height: number, -- Höhe des Platzhalters
	footprint: number, -- Anteil der Feldkante (0 bis 1), den das Bauteil belegt
	mergeable: boolean, -- benachbarte Felder gleicher Art dürfen zu einem Part werden
}

type MarkerInfo = {
	kitName: string,
	prefix: string,
	style: string,
	tag: string,
	fullFootprint: boolean?, -- true: belegt das ganze Feld (sonst markerFootprint)
	node: boolean?, -- true: Sammelstelle, Maße gatherNodeHeight/gatherNodeFootprint
	mergeable: boolean?, -- true: Felder werden zu einem Bereich zusammengefasst
}

-- Zeichen mit Markierung: Boden plus ein Bauteil auf dem Boden.
local MARKERS: { [string]: MarkerInfo } = {
	returnPoint = {
		kitName = "ReturnPoint",
		prefix = "Return",
		style = "returnPoint",
		tag = "ReturnPoint",
	},
	waystone = { kitName = "Waystone", prefix = "Waystone", style = "waystone", tag = "Waystone" },
	monsterSpawn = {
		kitName = "MonsterSpawn",
		prefix = "MonsterSpawn",
		style = "monsterSpawn",
		tag = "MonsterSpawn",
	},
	hort = { kitName = "Hort", prefix = "Hort", style = "hort", tag = "Hort" },
	exitDown = { kitName = "ExitDown", prefix = "ExitDown", style = "exitDown", tag = "ExitDown" },
	exitUp = { kitName = "ExitUp", prefix = "ExitUp", style = "exitUp", tag = "ExitUp" },
	portal = { kitName = "Portal", prefix = "Portal", style = "portal", tag = "Portal" },
	themeGate = {
		kitName = "ThemeGate",
		prefix = "ThemeGate",
		style = "themeGate",
		tag = "ThemeGate",
	},
	-- Sammelstelle (T-0036): nie zusammengefasst; der LevelBuilder hängt sie mit den Attributen Line und
	-- Tier in den Ordner Workspace.GatherNodes (src/server/GatherNodeBuilder.luau).
	gatherNode = {
		kitName = "GatherNode",
		prefix = "GatherNode",
		style = "gatherNode",
		tag = "GatherNode",
		node = true,
	},
	-- Die Arena ist ein Bereich: Spielcode prüft "Spieler in der Arena", also ein Part je Rechteck.
	bossArena = {
		kitName = "BossArena",
		prefix = "BossArena",
		style = "bossArena",
		tag = "BossArena",
		fullFootprint = true,
		mergeable = true,
	},
}

local CONFIG_KEYS: { string } = {
	"cellSize",
	"floorThickness",
	"wallHeight",
	"stepHeight",
	"waterDepth",
	"markerHeight",
	"markerFootprint",
	"waystoneHeight",
	"waystoneFootprint",
	"gatherNodeHeight",
	"gatherNodeFootprint",
	"mergeMaxCells",
}
local MAX_FOOTPRINT = 1
local MAX_BLOCK_STEPS = 9

local KitMapping = {}

local function isPositive(value: any): boolean
	return type(value) == "number" and value == value and value > 0 and value < math.huge
end

-- Prüft data/balance/world.json und gibt die Maße zurück. Fehler: (nil, Meldung).
function KitMapping.readConfig(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "data/balance/world.json enthält keine Tabelle."
	end
	for _, key in CONFIG_KEYS do
		if not isPositive(raw[key]) then
			return nil,
				string.format(
					"data/balance/world.json: %q muss eine Zahl größer 0 sein (ist %s).",
					key,
					tostring(raw[key])
				)
		end
	end
	for _, key in { "markerFootprint", "waystoneFootprint", "gatherNodeFootprint" } do
		if raw[key] > MAX_FOOTPRINT then
			return nil,
				string.format(
					"data/balance/world.json: %q darf höchstens %d sein (ist %s).",
					key,
					MAX_FOOTPRINT,
					tostring(raw[key])
				)
		end
	end
	if raw.mergeMaxCells % 1 ~= 0 then
		return nil,
			string.format(
				'data/balance/world.json: "mergeMaxCells" muss eine ganze Zahl sein (ist %s).',
				tostring(raw.mergeMaxCells)
			)
	end
	local drop = raw.waterSurfaceDrop
	if type(drop) ~= "number" or drop ~= drop or drop < 0 or drop >= raw.waterDepth then
		return nil,
			string.format(
				'data/balance/world.json: "waterSurfaceDrop" muss eine Zahl von 0 bis unter "waterDepth" sein (ist %s).',
				tostring(drop)
			)
	end
	return {
		cellSize = raw.cellSize,
		floorThickness = raw.floorThickness,
		wallHeight = raw.wallHeight,
		stepHeight = raw.stepHeight,
		waterDepth = raw.waterDepth,
		waterSurfaceDrop = raw.waterSurfaceDrop,
		markerHeight = raw.markerHeight,
		markerFootprint = raw.markerFootprint,
		waystoneHeight = raw.waystoneHeight,
		waystoneFootprint = raw.waystoneFootprint,
		gatherNodeHeight = raw.gatherNodeHeight,
		gatherNodeFootprint = raw.gatherNodeFootprint,
		mergeMaxCells = raw.mergeMaxCells,
	},
		nil
end

-- Alle Bauteil-Namen, die das Kit kennt (sortiert). Das ist die Bestellliste für den 3d-artist.
function KitMapping.kitNames(): { string }
	local names: { string } = { "Floor", "Wall", "PlayerSpawn", "Water", "WaterBed" }
	for steps = 1, MAX_BLOCK_STEPS do
		table.insert(names, "Block" .. steps)
	end
	for _, info in MARKERS do
		table.insert(names, info.kitName)
	end
	table.sort(names)
	return names
end

local function suffix(cell: LevelParser.Cell): string
	return string.format("_%d_%d", cell.column, cell.row)
end

local function floorPiece(cell: LevelParser.Cell, config: Config): Piece
	return {
		kitName = "Floor",
		partName = "Floor" .. suffix(cell),
		namePrefix = "Floor",
		role = "floor",
		style = "floor",
		tag = nil,
		bottom = -config.floorThickness,
		height = config.floorThickness,
		footprint = 1,
		mergeable = true,
	}
end

-- Die Bauteile eines Feldes, von unten nach oben (zuerst Boden bzw. Bett).
function KitMapping.piecesFor(cell: LevelParser.Cell, config: Config): { Piece }
	local kind = cell.kind
	if kind == "spawn" then
		-- Der Spielerstart ist selbst die Bodenplatte (SpawnLocation).
		return {
			{
				kitName = "PlayerSpawn",
				partName = "Spawn" .. suffix(cell),
				namePrefix = "Spawn",
				role = "spawn",
				style = "spawn",
				tag = nil,
				bottom = -config.floorThickness,
				height = config.floorThickness,
				footprint = 1,
				mergeable = false,
			},
		}
	elseif kind == "water" then
		return {
			{
				kitName = "WaterBed",
				partName = "WaterBed" .. suffix(cell),
				namePrefix = "WaterBed",
				role = "floor",
				style = "waterBed",
				tag = nil,
				bottom = -config.waterDepth - config.floorThickness,
				height = config.floorThickness,
				footprint = 1,
				mergeable = true,
			},
			{
				kitName = "Water",
				partName = "Water" .. suffix(cell),
				namePrefix = "Water",
				role = "water",
				style = "water",
				tag = nil,
				bottom = -config.waterDepth,
				height = config.waterDepth - config.waterSurfaceDrop,
				footprint = 1,
				mergeable = true,
			},
		}
	end

	local pieces: { Piece } = { floorPiece(cell, config) }
	if kind == "wall" then
		table.insert(pieces, {
			kitName = "Wall",
			partName = "Wall" .. suffix(cell),
			namePrefix = "Wall",
			role = "structure",
			style = "wall",
			tag = nil,
			bottom = 0,
			height = config.wallHeight,
			footprint = 1,
			mergeable = true,
		})
	elseif kind == "block" then
		table.insert(pieces, {
			kitName = "Block" .. cell.steps,
			partName = "Block" .. suffix(cell),
			namePrefix = "Block",
			role = "structure",
			style = "block",
			tag = nil,
			bottom = 0,
			height = cell.steps * config.stepHeight,
			footprint = 1,
			mergeable = true,
		})
	else
		local info = MARKERS[kind]
		if info ~= nil then
			local footprint = config.markerFootprint
			local height = config.markerHeight
			if kind == "waystone" then
				footprint = config.waystoneFootprint
				height = config.waystoneHeight
			elseif info.node == true then
				footprint = config.gatherNodeFootprint
				height = config.gatherNodeHeight
			elseif info.fullFootprint == true then
				footprint = 1
			end
			table.insert(pieces, {
				kitName = info.kitName,
				partName = info.prefix .. suffix(cell),
				namePrefix = info.prefix,
				role = "marker",
				style = info.style,
				tag = info.tag,
				bottom = 0,
				height = height,
				footprint = footprint,
				mergeable = info.mergeable == true,
			})
		end
	end
	return pieces
end

-- Schlüssel für das Zusammenfassen: gleiche Bauteile mit gleicher Höhenlage und Größe. Felder mit
-- gleichem Schlüssel dürfen zu einem Part werden (nur wenn piece.mergeable).
function KitMapping.mergeKey(piece: Piece): string
	return string.format(
		"%s|%s|%g|%g|%g",
		piece.kitName,
		piece.style,
		piece.bottom,
		piece.height,
		piece.footprint
	)
end

return KitMapping

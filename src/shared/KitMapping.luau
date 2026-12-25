--!strict
-- KitMapping: ordnet jedem Levelfeld die Bauteile des Modular-Kits zu (Zeichen -> Bauteil-Name).
-- Rein: keine Roblox-Dienste; Tests in tests/KitMapping.spec.luau. Das Instanzen-Bauen steht in
-- src/server/KitImporter.luau. Raster und Maße: design/art-style.md (Gebäude-Module, 8 Studs).
--
-- Konvention für Kit-Modelle (3d-artist): Der Ursprung (Pivot) liegt in der Mitte der Unterkante.
-- Der Importer setzt ihn auf die Unterkante des Bauteils (`bottom`, Bodenoberkante = Y 0).
--
-- Gruppen-Bauteile (T-0050, Portal und Themen-Tor): je zusammenhängender Feldgruppe steht ein Kit-Modell
-- in der Mitte; Ausrichtung und Maßstab rechnen groupLayout und groupScale. Seit T-0052 auch die
-- Ebenen-Ausgänge. Horte (T-0052) bekommen nur auf einem Teil der Felder ein Nest (spreadCells).

local LevelParser = require(script.Parent.LevelParser)

-- Maßstab eines Gruppen-Modells (data/balance/world.json, "groupModels").
export type GroupModel = {
	widthFill: number, -- Anteil der Gruppenbreite, den das Modell ausfüllt (bis 1)
	maxScale: number, -- größter Vergrößerungsfaktor
	frontAwayFromSpawn: boolean?, -- true: um 180° gedreht, Vorderseite weg vom Spielerstart
}

export type Config = {
	cellSize: number,
	floorThickness: number,
	wallHeight: number,
	stepHeight: number,
	waterDepth: number, -- Tiefe des Wasserbetts unter der Bodenoberkante
	waterSurfaceDrop: number, -- Wasseroberfläche liegt so weit unter der Bodenoberkante
	waterSheetThickness: number, -- Dicke der Wasserfläche (Platzhalter)
	markerHeight: number, -- Höhe der Markierungsplatten (R, M, H, <, >)
	markerFootprint: number, -- Anteil der Feldkante, den eine Markierungsplatte belegt
	waystoneHeight: number,
	waystoneFootprint: number,
	gatherNodeHeight: number, -- Höhe der Sammelstelle (Platzhalter)
	gatherNodeFootprint: number, -- Anteil der Feldkante, den eine Sammelstelle belegt
	mergeMaxCells: number, -- größte Kantenlänge (in Feldern) eines zusammengefassten Bauteils
	groupModels: { [string]: GroupModel }, -- Schlüssel: Bauteil-Name der Gruppen-Bauteile
	gateBarrierHeight: number, -- Höhe der unsichtbaren Sperre am Themen-Tor
	crownHeight: number, -- Höhe der Sperren über Wandkronen (Shared.CrownRules)
	treeColliderHeight: number, -- Höhe der Stamm-Kollision (Shared.DecorRules)
	hortNestEveryCells: number, -- ein Nest-Modell je so viele Hort-Felder (aufgerundet)
}

-- Lage einer Feldgruppe: umschließendes Rechteck und Blickrichtung des Gruppen-Modells.
export type GroupLayout = {
	column: number, -- linke obere Ecke des Rechtecks
	row: number,
	width: number, -- Felder in Spaltenrichtung
	depth: number, -- Felder in Reihenrichtung
	frontCells: number, -- Felder entlang der Vorderseite des Modells
	yawDegrees: number, -- Drehung um Y; 0 = Vorderseite nach -Z (wie das Modell)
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
	grouped: boolean?, -- true: ein Kit-Modell je zusammenhängender Gruppe statt je Feld
	barrier: boolean?, -- true: unsichtbare Sperre über die ganze Gruppe
	sparse: boolean?, -- true: Kit-Modell nur auf einem Teil der Felder, sonst unsichtbare Markierung
}

type MarkerInfo = {
	kitName: string,
	prefix: string,
	style: string,
	tag: string,
	fullFootprint: boolean?, -- true: belegt das ganze Feld (sonst markerFootprint)
	node: boolean?, -- true: Sammelstelle, Maße gatherNodeHeight/gatherNodeFootprint
	mergeable: boolean?, -- true: Felder werden zu einem Bereich zusammengefasst
	grouped: boolean?, -- true: ein Kit-Modell je Gruppe
	barrier: boolean?, -- true: Sperre über die ganze Gruppe
	sparse: boolean?, -- true: Kit-Modell nur auf einem Teil der Felder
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
	hort = { kitName = "Hort", prefix = "Hort", style = "hort", tag = "Hort", sparse = true },
	exitDown = {
		kitName = "ExitDown",
		prefix = "ExitDown",
		style = "exitDown",
		tag = "ExitDown",
		grouped = true,
	},
	exitUp = {
		kitName = "ExitUp",
		prefix = "ExitUp",
		style = "exitUp",
		tag = "ExitUp",
		grouped = true,
	},
	portal = {
		kitName = "Portal",
		prefix = "Portal",
		style = "portal",
		tag = "Portal",
		grouped = true,
	},
	themeGate = {
		kitName = "ThemeGate",
		prefix = "ThemeGate",
		style = "themeGate",
		tag = "ThemeGate",
		grouped = true,
		barrier = true,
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
	"waterSheetThickness",
	"markerHeight",
	"markerFootprint",
	"waystoneHeight",
	"waystoneFootprint",
	"gatherNodeHeight",
	"gatherNodeFootprint",
	"mergeMaxCells",
	"gateBarrierHeight",
	"crownHeight",
	"treeColliderHeight",
	"hortNestEveryCells",
}
local GROUP_MODEL_NAMES: { string } = { "Portal", "ThemeGate", "ExitDown", "ExitUp" }
local MAX_FOOTPRINT = 1
local MAX_BLOCK_STEPS = 9

local KitMapping = {}

-- Attribut (true) am Kit-Modell des Themen-Tors: Spielcode blendet nur seine Flügel und das Siegel
-- aus und ein (GateView), Farbe und Kollision bleiben.
KitMapping.GATE_MODEL_ATTRIBUTE = "GateModel"

-- Attribut (true) an der Sperre des Themen-Tors: Spielcode schaltet nur ihre Kollision, nicht das Aussehen.
KitMapping.BARRIER_ATTRIBUTE = "GateBarrier"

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
	if raw.hortNestEveryCells % 1 ~= 0 then
		return nil,
			string.format(
				'data/balance/world.json: "hortNestEveryCells" muss eine ganze Zahl sein (ist %s).',
				tostring(raw.hortNestEveryCells)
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
	if drop + raw.waterSheetThickness > raw.waterDepth then
		return nil,
			'data/balance/world.json: "waterSurfaceDrop" plus "waterSheetThickness" darf nicht über "waterDepth" liegen.'
	end
	if raw.treeColliderHeight <= raw.wallHeight then
		return nil,
			'data/balance/world.json: "treeColliderHeight" muss über "wallHeight" liegen (sonst steht man auf Baumstämmen).'
	end
	if raw.gateBarrierHeight < raw.wallHeight then
		return nil,
			string.format(
				'data/balance/world.json: "gateBarrierHeight" muss mindestens "wallHeight" sein (ist %s).',
				tostring(raw.gateBarrierHeight)
			)
	end
	local groupModels: { [string]: GroupModel } = {}
	for _, name in GROUP_MODEL_NAMES do
		local entry = if type(raw.groupModels) == "table" then raw.groupModels[name] else nil
		if
			type(entry) ~= "table"
			or not isPositive(entry.widthFill)
			or entry.widthFill > MAX_FOOTPRINT
			or not isPositive(entry.maxScale)
			or (entry.frontAwayFromSpawn ~= nil and type(entry.frontAwayFromSpawn) ~= "boolean")
		then
			return nil,
				string.format(
					'data/balance/world.json: "groupModels.%s" braucht "widthFill" (größer 0, höchstens 1) und "maxScale" (größer 0).',
					name
				)
		end
		groupModels[name] = {
			widthFill = entry.widthFill,
			maxScale = entry.maxScale,
			frontAwayFromSpawn = entry.frontAwayFromSpawn,
		}
	end
	return {
		cellSize = raw.cellSize,
		floorThickness = raw.floorThickness,
		wallHeight = raw.wallHeight,
		stepHeight = raw.stepHeight,
		waterDepth = raw.waterDepth,
		waterSurfaceDrop = raw.waterSurfaceDrop,
		waterSheetThickness = raw.waterSheetThickness,
		markerHeight = raw.markerHeight,
		markerFootprint = raw.markerFootprint,
		waystoneHeight = raw.waystoneHeight,
		waystoneFootprint = raw.waystoneFootprint,
		gatherNodeHeight = raw.gatherNodeHeight,
		gatherNodeFootprint = raw.gatherNodeFootprint,
		mergeMaxCells = raw.mergeMaxCells,
		groupModels = groupModels,
		gateBarrierHeight = raw.gateBarrierHeight,
		crownHeight = raw.crownHeight,
		treeColliderHeight = raw.treeColliderHeight,
		hortNestEveryCells = raw.hortNestEveryCells,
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

-- Boden bis zur Unterkante des Wasserbetts: Seine Seiten sind die Wände der Wasserbecken (T-0060).
local function floorPiece(cell: LevelParser.Cell, config: Config): Piece
	local thickness = config.waterDepth + config.floorThickness
	return {
		kitName = "Floor",
		partName = "Floor" .. suffix(cell),
		namePrefix = "Floor",
		role = "floor",
		style = "floor",
		tag = nil,
		bottom = -thickness,
		height = thickness,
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
				-- Nur eine dünne Fläche: In einem vollen Körper sähe man die Innenseiten der Teilstücke.
				bottom = -config.waterSurfaceDrop - config.waterSheetThickness,
				height = config.waterSheetThickness,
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
				grouped = info.grouped,
				barrier = info.barrier,
				sparse = info.sparse,
			})
		end
	end
	return pieces
end

-- Lage und Blickrichtung einer Feldgruppe (mindestens ein Feld). Das Modell steht quer zur längeren
-- Seite des umschließenden Rechtecks; bei quadratischen Gruppen quer zu der Richtung, in der der
-- Spielerstart weiter weg liegt. Die Vorderseite zeigt zur Seite des Spielerstarts (liegt er genau
-- auf der Mittellinie, bleibt sie bei -Z bzw. -X).
function KitMapping.groupLayout(cells: { LevelParser.Cell }, spawn: LevelParser.Cell): GroupLayout
	local minColumn, maxColumn = math.huge, -math.huge
	local minRow, maxRow = math.huge, -math.huge
	for _, cell in cells do
		minColumn = math.min(minColumn, cell.column)
		maxColumn = math.max(maxColumn, cell.column)
		minRow = math.min(minRow, cell.row)
		maxRow = math.max(maxRow, cell.row)
	end
	local width = maxColumn - minColumn + 1
	local depth = maxRow - minRow + 1
	local towardsColumn = spawn.column - (minColumn + maxColumn) / 2
	local towardsRow = spawn.row - (minRow + maxRow) / 2

	local alongColumns = width > depth
	if width == depth then
		alongColumns = math.abs(towardsRow) >= math.abs(towardsColumn)
	end

	local yawDegrees: number
	if alongColumns then
		yawDegrees = if towardsRow > 0 then 180 else 0
	else
		yawDegrees = if towardsColumn > 0 then -90 else 90
	end

	return {
		column = minColumn,
		row = minRow,
		width = width,
		depth = depth,
		frontCells = if alongColumns then width else depth,
		yawDegrees = yawDegrees,
	}
end

-- Gleichmäßiger Maßstab (alle Achsen): Das Modell füllt widthFill der Vorderseite der Gruppe,
-- höchstens maxScale. modelWidth ist die Breite des unveränderten Modells in Studs.
function KitMapping.groupScale(
	model: GroupModel,
	frontCells: number,
	cellSize: number,
	modelWidth: number
): number
	if modelWidth <= 0 then
		return 1
	end
	return math.min(frontCells * cellSize * model.widthFill / modelWidth, model.maxScale)
end

-- Wählt aus einer Feldgruppe gleichmäßig verteilte Felder: eines je angefangene `every` Felder.
-- Zuerst das Feld nächst der Mitte, dann jeweils das Feld mit dem größten Abstand zu allen gewählten;
-- bei Gleichstand gewinnt die Lesereihenfolge. Gleiche Felder ergeben immer dieselbe Auswahl.
function KitMapping.spreadCells(cells: { LevelParser.Cell }, every: number): { LevelParser.Cell }
	if #cells == 0 then
		return {}
	end
	local ordered = table.clone(cells)
	table.sort(ordered, function(a: LevelParser.Cell, b: LevelParser.Cell): boolean
		if a.row ~= b.row then
			return a.row < b.row
		end
		return a.column < b.column
	end)

	local function distance(a: LevelParser.Cell, column: number, row: number): number
		return (a.column - column) ^ 2 + (a.row - row) ^ 2
	end

	local columnSum, rowSum = 0, 0
	for _, cell in ordered do
		columnSum += cell.column
		rowSum += cell.row
	end
	local first = ordered[1]
	for _, cell in ordered do
		local column, row = columnSum / #ordered, rowSum / #ordered
		if distance(cell, column, row) < distance(first, column, row) then
			first = cell
		end
	end

	local chosen: { LevelParser.Cell } = {}
	local nearest: { [LevelParser.Cell]: number } = {}
	local nextCell = first
	for _ = 1, math.ceil(#ordered / math.max(1, every)) do
		table.insert(chosen, nextCell)
		local column, row = nextCell.column, nextCell.row
		local farthest = -1
		for _, cell in ordered do
			local best = math.min(nearest[cell] or math.huge, distance(cell, column, row))
			nearest[cell] = best
			if best > farthest then
				farthest = best
				nextCell = cell
			end
		end
	end
	return chosen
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

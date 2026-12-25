--!strict
-- DecorRules: die Dekorationsregel der Wald-Ebenen (T-0051b). Bestimmt aus einem gelesenen Level, welche
-- Flächen wie aussehen und wo welche Requisite steht. Rein und deterministisch: Der Startwert kommt nur aus
-- Ebene und Feld (hash), zur Laufzeit gibt es keinen Zufall. Daten: data/world/layerDecor.json.
--
-- Kollision (T-0060, D-0037): Sichtbare Wände, Blöcke, Böden und Wasser behalten Größe, Lage und Kollision,
-- nur ihr Aussehen wechselt. Auf einem Baumfeld entfällt die Wand (Stil HIDDEN); dort sperrt nur noch ein
-- Zylinder um den Stamm (plan.colliders). Das gilt nur, wenn man um die Baumgruppe auf den Feldern direkt
-- daneben herumgehen kann (openTrees). Trennt eine Gruppe zwei Seiten, wird sie zur sichtbaren Wandfläche:
-- Es gibt also weder neue Abkürzungen noch unsichtbare Wände. Große Büsche am Boden bekommen ebenfalls einen
-- Zylinder; alle anderen Requisiten bleiben durchlässig (src/server/ForestDecorator).
-- Platten (plan.slabs): heller Tritt auf jedem begehbaren Block, Uferstreifen um jedes Wasser.
-- Budget je Ebene, Rangfolge: Platten, Bäume auf Wandfeldern, Dächer, Bodendeko (höchstens maxFloorDecor),
-- Bäume auf Flächen, Unterholz, Moos- und Randstreifen. Wird es knapp, dünnt `take` gleichmäßig aus.
--
-- Arten von Wandfeldern (wallKinds): zuerst die erste passende Zone der Ebene, sonst am Kartenrand `border`,
-- sonst kleine Gruppen (bis treeGroupMaxCells Felder) "tree", größere Flächen `wall`.
-- Tests: tests/DecorRules.spec.luau. Details: design/tech/architecture.md, Abschnitt „Wald-Dekoration“.

local CellMerge = require(script.Parent.CellMerge)
local LayerArrival = require(script.Parent.LayerArrival)
local LevelParser = require(script.Parent.LevelParser)

-- Zylinder um die Mitte der Requisite, Maße bei Maßstab 1. height fehlt bei Bäumen (Context.treeColliderHeight).
export type ColliderSpec = { diameter: number, height: number? }

export type PropSpec = {
	scale: number, -- am Boden bzw. auf dem Wandfeld
	topScale: number, -- oben auf einer Wandfläche
	scaleJitter: number, -- Anteil, um den der Maßstab streut (0 bis unter 1)
	castShadow: boolean,
	collider: ColliderSpec?, -- nur Bäume und große Büsche
}

export type Style = {
	material: string, -- Name aus Enum.Material
	color: string, -- "#RRGGBB"
	transparency: number,
	reflectance: number,
}

export type Weighted = { name: string, weight: number }

export type WallKind = {
	trees: boolean, -- true: je Feld ein Baum, die Wand selbst ist unsichtbar
	style: string?,
	top: string?, -- "trees" oder "bushes": Requisiten oben auf der Fläche
	topShare: number,
	mossShare: number, -- Anteil der Wandkanten-Stücke mit Moosstreifen
	edgeShare: number, -- Anteil der Wandfuß-Stücke mit Randstreifen
	roof: string?, -- Stil eines Satteldachs über Rechteck-Zonen dieser Art
}

export type Zone = {
	value: string, -- Wandart (zones) bzw. Stil (floorZones)
	c0: number?,
	r0: number?,
	c1: number?,
	r1: number?,
	column: number?, -- Kreis: Mitte und Radius in Feldern
	row: number?,
	radius: number?,
}

export type Placing = "free" | "edge" | "big"

export type Scatter = { prop: string, share: number, place: Placing }

export type LevelDecor = {
	floor: string,
	block: string,
	water: string,
	waterBed: string,
	shore: string, -- Streifen am Rand der Wasserfläche
	blockTop: string, -- Tritt auf begehbaren Blöcken
	arenaFloor: string?, -- Boden der Boss-Arena (Zeichen B); ohne Angabe wie der übrige Boden
	smallBlockMaxCells: number, -- Block-Gruppen bis zu dieser Größe bekommen smallBlockStyle
	smallBlockStyle: string?,
	wall: string,
	border: string,
	treeGroupMaxCells: number,
	underbrushShare: number,
	trees: { Weighted },
	bushes: { Weighted },
	scatter: { Scatter },
	zones: { Zone },
	floorZones: { Zone },
	clear: { Zone }, -- hier keine Bodendeko (Wege, Plätze)
}

export type Config = {
	maxInstances: number, -- je Ebene: Requisiten und Dachteile
	maxFloorDecor: number,
	maxRunCells: number, -- längster Moos- oder Randstreifen in Feldern
	topReachCells: number, -- Flächen: oben nur so weit vom begehbaren Feld
	shape: { [string]: number },
	mossStrip: string,
	edgeStrip: string,
	keepOut: { [string]: number },
	props: { [string]: PropSpec },
	styles: { [string]: Style },
	wallKinds: { [string]: WallKind },
	levels: { [string]: LevelDecor },
}

export type Category = "tree" | "underbrush" | "top" | "moss" | "edgeStrip" | "floor"

export type Placement = {
	prop: string,
	category: Category,
	column: number, -- Feld, zu dem die Requisite gehört
	row: number,
	x: number, -- Studs relativ zur Levelmitte
	z: number,
	bottom: number, -- Y der Unterkante
	yaw: number, -- Grad um Y
	scale: number,
	length: number?, -- Streifen: Size.X in Studs
	castShadow: boolean,
}

-- Senkrechter Zylinder. "tree" hält alles auf und steht auf einem Feld ohne Wand; "bush" nur Figuren.
export type Collider = {
	kind: "tree" | "bush",
	column: number,
	row: number,
	x: number, -- Studs relativ zur Levelmitte
	z: number,
	diameter: number,
	height: number, -- ab Bodenoberkante
}

-- Flache Platte ohne Kollision.
export type Slab = {
	kind: "blockTop" | "shore",
	style: string,
	column: number, -- linke obere Ecke
	row: number,
	x: number, -- Mitte in Studs relativ zur Levelmitte
	z: number,
	top: number, -- Y der Oberkante
	sizeX: number,
	sizeZ: number,
	thickness: number,
}

-- Satteldach über einem Rechteck (Studs relativ zur Levelmitte); der First läuft entlang der längeren Seite.
export type Roof = {
	style: string,
	x: number,
	z: number,
	bottom: number,
	sizeX: number,
	sizeZ: number,
	height: number,
}

export type Plan = {
	width: number,
	floorStyles: { [number]: string }, -- Schlüssel: DecorRules.indexOf
	structureStyles: { [number]: string }, -- Wände und Blöcke; HIDDEN = Baumfeld, dort steht keine Wand
	waterStyle: string,
	waterBedStyle: string,
	placements: { Placement },
	roofs: { Roof },
	colliders: { Collider }, -- zählen nicht zum Budget der Dekoration
	slabs: { Slab },
	counts: { [string]: number }, -- je Kategorie, "roof" = Dachteile, "blockTop" und "shore" = Platten
	instances: number, -- Requisiten, Dachteile und Platten
}

export type Context = {
	layer: number, -- Ebenennummer: Startwert
	levelName: string,
	cellSize: number,
	wallHeight: number,
	stepHeight: number,
	waterSurfaceDrop: number,
	treeColliderHeight: number,
	mergeMaxCells: number,
	arrivalDistanceCells: number,
	reserved: { { column: number, row: number } }, -- Händler und Werkbänke
	available: { [string]: boolean }, -- vorhandene Modelle
}

local ROOF_PARTS = 2
local BIG_WIDTH = 3 -- so breit muss eine Fläche für Felsen, Stumpf und Stamm mindestens sein
local HASH_MODULUS = 2147483647
local HASH_MULTIPLIER = 48271

local SALT_TREE = 1
local SALT_YAW = 2
local SALT_SCALE = 3
local SALT_SHIFT_X = 4
local SALT_SHIFT_Z = 5
local SALT_UNDERBRUSH = 6
local SALT_TOP = 7
local SALT_PICK = 8
local SALT_MOSS = 20 -- bis 23, je Richtung
local SALT_EDGE = 30 -- bis 33
local SALT_SCATTER = 100 -- plus Nummer der Regel

local NEIGHBOURS = { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } -- N, S, W, O
-- Mit Diagonalen: Bäume über Eck zählen zur selben Gruppe.
local AROUND =
	{ { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 }, { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }
local DETOUR_MAX_STEPS = 1 -- höhere Blöcke zählen beim Weg um eine Baumgruppe nicht als Weg

local SHAPE_KEYS = {
	"treeJitterStuds",
	"floorJitterStuds",
	"underbrushInsetStuds",
	"edgeShiftStuds",
	"bigShiftStuds",
	"mossInsetStuds",
	"edgeStripOffsetStuds",
	"roofHeightStuds",
	"roofOverhangStuds",
	"blockTopThicknessStuds",
	"blockTopOverhangStuds",
	"blockTopLiftStuds",
	"shoreWidthStuds",
	"shoreThicknessStuds",
	"shoreLiftStuds",
}

-- Zeichen mit eigenem Sperrradius für die Bodendeko (Schlüssel in keepOutCells).
local KEEP_OUT_KINDS = {
	"spawn",
	"returnPoint",
	"waystone",
	"monsterSpawn",
	"hort",
	"gatherNode",
	"exitDown",
	"exitUp",
	"portal",
	"themeGate",
	"bossArena",
}

local ARRIVALS: { LayerArrival.Destination } = { "start", "returnPoint", "exitDown", "exitUp" }

local DecorRules = {}

DecorRules.HIDDEN = "hidden"

-- Schlüssel eines Feldes im Plan.
function DecorRules.indexOf(width: number, column: number, row: number): number
	return (row - 1) * width + column
end

-- Fester Wert in [0, 1) aus Ebene, Feld und Zweck (salt). Gleiche Eingaben, gleiches Ergebnis.
function DecorRules.hash(layer: number, column: number, row: number, salt: number): number
	local h = 12345
	for _, value in { layer, column, row, salt, 0 } do
		h = ((h + value) * HASH_MULTIPLIER) % HASH_MODULUS
		h = bit32.bxor(h, bit32.rshift(h, 13)) % HASH_MODULUS
	end
	return ((h * HASH_MULTIPLIER) % HASH_MODULUS) / HASH_MODULUS
end

-- Daten lesen -----------------------------------------------------------------------------------------------

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

local function need(condition: any, message: string)
	if not condition then
		error("data/world/layerDecor.json: " .. message, 0)
	end
end

local function numberOf(raw: any, key: string, where: string): number
	need(type(raw) == "table" and isNumber(raw[key]), where .. "." .. key .. " muss eine Zahl sein")
	return raw[key]
end

local function weightedList(raw: any, props: { [string]: PropSpec }, where: string): { Weighted }
	need(type(raw) == "table" and #raw > 0, where .. " braucht mindestens einen Eintrag")
	local list: { Weighted } = {}
	for _, entry in raw do
		need(type(entry) == "table" and props[entry[1]] ~= nil, where .. ": unbekannte Requisite")
		need(isNumber(entry[2]) and entry[2] > 0, where .. ": Gewicht muss größer 0 sein")
		table.insert(list, { name = entry[1], weight = entry[2] })
	end
	return list
end

local function zoneList(raw: any, key: string, known: { [string]: any }?, where: string): { Zone }
	local list: { Zone } = {}
	if raw == nil then
		return list
	end
	need(type(raw) == "table", where .. " muss eine Liste sein")
	for index, entry in raw do
		local at = string.format("%s[%s]", where, tostring(index))
		need(type(entry) == "table", at .. " muss ein Objekt sein")
		local value = if key == "" then "" else entry[key]
		need(type(value) == "string", at .. "." .. key .. " fehlt")
		need(known == nil or known[value] ~= nil, at .. ": unbekannt: " .. tostring(value))
		local rect = isNumber(entry.c0)
			and isNumber(entry.r0)
			and isNumber(entry.c1)
			and isNumber(entry.r1)
		local circle = isNumber(entry.column) and isNumber(entry.row) and isNumber(entry.radius)
		need(rect or circle, at .. " braucht c0/r0/c1/r1 oder column/row/radius")
		table.insert(list, {
			value = value,
			c0 = entry.c0,
			r0 = entry.r0,
			c1 = entry.c1,
			r1 = entry.r1,
			column = entry.column,
			row = entry.row,
			radius = entry.radius,
		})
	end
	return list
end

local function parseConfig(raw: any): Config
	need(type(raw) == "table", "enthält keine Tabelle")

	local props: { [string]: PropSpec } = {}
	need(type(raw.props) == "table", "props fehlt")
	for name, entry in raw.props do
		local where = "props." .. name
		local jitter = numberOf(entry, "scaleJitter", where)
		need(jitter < 1, where .. ".scaleJitter muss unter 1 liegen")
		need(type(entry.castShadow) == "boolean", where .. ".castShadow muss true oder false sein")
		local collider: ColliderSpec? = nil
		if entry.collider ~= nil then
			local height = entry.collider.height
			need(height == nil or isNumber(height), where .. ".collider.height muss eine Zahl sein")
			collider = {
				diameter = numberOf(entry.collider, "diameter", where .. ".collider"),
				height = height,
			}
		end
		props[name] = {
			scale = numberOf(entry, "scale", where),
			topScale = numberOf(entry, "topScale", where),
			scaleJitter = jitter,
			castShadow = entry.castShadow,
			collider = collider,
		}
	end

	local styles: { [string]: Style } = {}
	need(type(raw.styles) == "table", "styles fehlt")
	for name, entry in raw.styles do
		need(
			type(entry) == "table"
				and type(entry.material) == "string"
				and type(entry.color) == "string"
				and string.match(entry.color, "^#%x%x%x%x%x%x$") ~= nil,
			"styles." .. name .. ' braucht "material" und "color" (#RRGGBB)'
		)
		styles[name] = {
			material = entry.material,
			color = entry.color,
			transparency = if isNumber(entry.transparency) then entry.transparency else 0,
			reflectance = if isNumber(entry.reflectance) then entry.reflectance else 0,
		}
	end

	local wallKinds: { [string]: WallKind } = {}
	need(type(raw.wallKinds) == "table", "wallKinds fehlt")
	for name, entry in raw.wallKinds do
		local where = "wallKinds." .. name
		need(type(entry) == "table", where .. " muss ein Objekt sein")
		local trees = entry.trees == true
		need(trees or styles[entry.style] ~= nil, where .. ".style ist unbekannt")
		need(entry.roof == nil or styles[entry.roof] ~= nil, where .. ".roof ist unbekannt")
		need(
			entry.top == nil or entry.top == "trees" or entry.top == "bushes",
			where .. '.top muss "trees" oder "bushes" sein'
		)
		wallKinds[name] = {
			trees = trees,
			style = entry.style,
			top = entry.top,
			topShare = if isNumber(entry.topShare) then entry.topShare else 0,
			mossShare = if isNumber(entry.mossShare) then entry.mossShare else 0,
			edgeShare = if isNumber(entry.edgeShare) then entry.edgeShare else 0,
			roof = entry.roof,
		}
	end
	need(wallKinds.tree ~= nil and wallKinds.tree.trees, "wallKinds.tree mit trees = true fehlt")

	local levels: { [string]: LevelDecor } = {}
	need(type(raw.levels) == "table", "levels fehlt")
	for name, entry in raw.levels do
		local where = "levels." .. name
		need(type(entry) == "table", where .. " muss ein Objekt sein")
		for _, key in { "floor", "block", "water", "waterBed", "shore", "blockTop" } do
			need(styles[entry[key]] ~= nil, where .. "." .. key .. " ist unbekannt")
		end
		need(
			entry.arenaFloor == nil or styles[entry.arenaFloor] ~= nil,
			where .. ".arenaFloor ist unbekannt"
		)
		for _, key in { "wall", "border" } do
			local kind = wallKinds[entry[key]]
			need(
				kind ~= nil and not kind.trees,
				where .. "." .. key .. " ist keine sichtbare Wandart"
			)
		end
		local small = entry.smallBlock
		need(
			small == nil or (type(small) == "table" and styles[small.style] ~= nil),
			where .. ".smallBlock.style ist unbekannt"
		)
		local scatter: { Scatter } = {}
		need(type(entry.scatter) == "table", where .. ".scatter fehlt")
		for _, rule in entry.scatter do
			need(
				type(rule) == "table"
					and props[rule.prop] ~= nil
					and isNumber(rule.share)
					and (rule.place == "free" or rule.place == "edge" or rule.place == "big"),
				where .. '.scatter braucht "prop", "share" und "place" (free, edge, big)'
			)
			table.insert(scatter, { prop = rule.prop, share = rule.share, place = rule.place })
		end
		local trees = weightedList(entry.trees, props, where .. ".trees")
		for _, tree in trees do
			need(
				props[tree.name].collider ~= nil,
				"props." .. tree.name .. ".collider fehlt (Baum)"
			)
		end
		local bushes = weightedList(entry.bushes, props, where .. ".bushes")
		for _, bush in bushes do
			local collider = props[bush.name].collider
			need(
				collider ~= nil and collider.height ~= nil,
				"props." .. bush.name .. ".collider mit height fehlt (Busch)"
			)
		end
		levels[name] = {
			floor = entry.floor,
			block = entry.block,
			water = entry.water,
			waterBed = entry.waterBed,
			shore = entry.shore,
			blockTop = entry.blockTop,
			arenaFloor = entry.arenaFloor,
			smallBlockMaxCells = if small ~= nil
				then numberOf(small, "maxCells", where .. ".smallBlock")
				else 0,
			smallBlockStyle = if small ~= nil then small.style else nil,
			wall = entry.wall,
			border = entry.border,
			treeGroupMaxCells = numberOf(entry, "treeGroupMaxCells", where),
			underbrushShare = numberOf(entry, "underbrushShare", where),
			trees = trees,
			bushes = bushes,
			scatter = scatter,
			zones = zoneList(entry.zones, "kind", wallKinds, where .. ".zones"),
			floorZones = zoneList(entry.floorZones, "style", styles, where .. ".floorZones"),
			clear = zoneList(entry.clear, "", nil, where .. ".clear"),
		}
	end

	local shape: { [string]: number } = {}
	for _, key in SHAPE_KEYS do
		shape[key] = numberOf(raw.shape, key, "shape")
	end
	local keepOut: { [string]: number } = {}
	for _, key in KEEP_OUT_KINDS do
		keepOut[key] = numberOf(raw.keepOutCells, key, "keepOutCells")
	end
	keepOut.arrival = numberOf(raw.keepOutCells, "arrival", "keepOutCells")
	keepOut.npc = numberOf(raw.keepOutCells, "npc", "keepOutCells")

	local strips = raw.strips
	need(
		type(strips) == "table" and props[strips.moss] ~= nil and props[strips.edge] ~= nil,
		'strips braucht "moss" und "edge" aus props'
	)

	return {
		maxInstances = numberOf(raw.limits, "maxInstancesPerLayer", "limits"),
		maxFloorDecor = numberOf(raw.limits, "maxFloorDecor", "limits"),
		maxRunCells = math.max(1, numberOf(raw.limits, "maxRunCells", "limits")),
		topReachCells = numberOf(raw.limits, "topReachCells", "limits"),
		shape = shape,
		mossStrip = strips.moss,
		edgeStrip = strips.edge,
		keepOut = keepOut,
		props = props,
		styles = styles,
		wallKinds = wallKinds,
		levels = levels,
	}
end

-- Prüft data/world/layerDecor.json. Fehler: (nil, Meldung).
function DecorRules.readConfig(raw: any): (Config?, string?)
	local ok, result = pcall(parseConfig, raw)
	if not ok then
		return nil, tostring(result)
	end
	return result, nil
end

-- Plan ------------------------------------------------------------------------------------------------------

local function inZone(zone: Zone, column: number, row: number): boolean
	local radius = zone.radius
	if radius ~= nil then
		local dColumn = column - (zone.column :: number)
		local dRow = row - (zone.row :: number)
		return dColumn * dColumn + dRow * dRow <= radius * radius
	end
	return column >= (zone.c0 :: number)
		and column <= (zone.c1 :: number)
		and row >= (zone.r0 :: number)
		and row <= (zone.r1 :: number)
end

local function zoneAt(zones: { Zone }, column: number, row: number): Zone?
	for _, zone in zones do
		if inZone(zone, column, row) then
			return zone
		end
	end
	return nil
end

-- Wählt nach Gewicht aus den vorhandenen Modellen; roll in [0, 1).
local function pick(list: { Weighted }, available: { [string]: boolean }, roll: number): string?
	local total = 0
	for _, entry in list do
		if available[entry.name] then
			total += entry.weight
		end
	end
	local rest = roll * total
	local last: string? = nil
	for _, entry in list do
		if available[entry.name] then
			last = entry.name
			rest -= entry.weight
			if rest < 0 then
				break
			end
		end
	end
	return last
end

type Candidate = { order: number, placement: Placement }

-- Höchstens limit Kandidaten, gleichmäßig ausgedünnt (kleinster Wert gewinnt, dann Reihenfolge).
local function take(candidates: { Candidate }, limit: number): { Placement }
	local ranked: { { order: number, index: number } } = {}
	for index, candidate in candidates do
		table.insert(ranked, { order = candidate.order, index = index })
	end
	table.sort(ranked, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.index < b.index
	end)
	local keep: { [number]: boolean } = {}
	for rank = 1, math.min(#ranked, math.max(0, limit)) do
		keep[ranked[rank].index] = true
	end
	local result: { Placement } = {}
	for index, candidate in candidates do
		if keep[index] then
			table.insert(result, candidate.placement)
		end
	end
	return result
end

-- Zusammenhängende Gruppen in einer Feldmenge (Schlüssel: indexOf), in fester Reihenfolge.
local function connected(
	cells: { LevelParser.Cell },
	width: number,
	steps: { { number } }
): { { LevelParser.Cell } }
	local waiting: { [number]: LevelParser.Cell } = {}
	for _, cell in cells do
		waiting[DecorRules.indexOf(width, cell.column, cell.row)] = cell
	end
	local groups: { { LevelParser.Cell } } = {}
	for _, first in cells do
		local start = DecorRules.indexOf(width, first.column, first.row)
		if waiting[start] == nil then
			continue
		end
		waiting[start] = nil
		local group = { first }
		local position = 1
		while position <= #group do
			local cell = group[position]
			position += 1
			for _, step in steps do
				local column, row = cell.column + step[1], cell.row + step[2]
				if column < 1 or column > width then
					continue
				end
				local index = DecorRules.indexOf(width, column, row)
				local neighbour = waiting[index]
				if neighbour ~= nil then
					waiting[index] = nil
					table.insert(group, neighbour)
				end
			end
		end
		table.insert(groups, group)
	end
	return groups
end

-- Welche Baumfelder (Schlüssel: indexOf) nur am Stamm sperren dürfen. Je Gruppe (auch über Eck): Die
-- begehbaren Felder rundherum müssen untereinander zusammenhängen. Dann kommt man ohnehin außen herum, und die
-- Lücken zwischen den Stämmen öffnen keinen neuen Bereich. Sonst trennt die Gruppe zwei Seiten und bleibt zu.
function DecorRules.openTrees(
	level: LevelParser.Level,
	trees: { LevelParser.Cell }
): { [number]: boolean }
	local width = level.width
	local byIndex: { [number]: LevelParser.Cell } = {}
	for _, cell in level.cells do
		byIndex[DecorRules.indexOf(width, cell.column, cell.row)] = cell
	end
	local open: { [number]: boolean } = {}
	for _, group in connected(trees, width, AROUND) do
		local ring: { LevelParser.Cell } = {}
		local seen: { [number]: boolean } = {}
		for _, tree in group do
			for _, step in AROUND do
				local column, row = tree.column + step[1], tree.row + step[2]
				if column < 1 or column > width then
					continue
				end
				local index = DecorRules.indexOf(width, column, row)
				local cell = byIndex[index]
				if
					cell ~= nil
					and not seen[index]
					and cell.kind ~= "wall"
					and cell.steps <= DETOUR_MAX_STEPS
				then
					seen[index] = true
					table.insert(ring, cell)
				end
			end
		end
		if #connected(ring, width, NEIGHBOURS) <= 1 then
			for _, tree in group do
				open[DecorRules.indexOf(width, tree.column, tree.row)] = true
			end
		end
	end
	return open
end

-- Baut den Plan für ein Level. Fehlt das Level in den Daten oder gibt es kein einziges Modell: nil (dann
-- bleibt alles wie ohne Dekoration).
function DecorRules.plan(level: LevelParser.Level, config: Config, context: Context): Plan?
	local decor = config.levels[context.levelName]
	if decor == nil or next(context.available) == nil then
		return nil
	end
	local width, height = level.width, level.height
	local layer = context.layer
	local cellSize = context.cellSize
	local shape = config.shape
	local available = context.available

	local function indexOf(column: number, row: number): number
		return DecorRules.indexOf(width, column, row)
	end
	local function roll(column: number, row: number, salt: number): number
		return DecorRules.hash(layer, column, row, salt)
	end
	local function centerX(column: number): number
		return (column - (width + 1) / 2) * cellSize
	end
	local function centerZ(row: number): number
		return (row - (height + 1) / 2) * cellSize
	end

	local byIndex: { [number]: LevelParser.Cell } = {}
	for _, cell in level.cells do
		byIndex[indexOf(cell.column, cell.row)] = cell
	end
	local function cellAt(column: number, row: number): LevelParser.Cell?
		if column < 1 or column > width or row < 1 or row > height then
			return nil
		end
		return byIndex[indexOf(column, row)]
	end
	local function isWalkable(column: number, row: number): boolean
		local cell = cellAt(column, row)
		return cell ~= nil and cell.kind ~= "wall"
	end

	local plan: Plan = {
		width = width,
		floorStyles = {},
		structureStyles = {},
		waterStyle = decor.water,
		waterBedStyle = decor.waterBed,
		placements = {},
		roofs = {},
		colliders = {},
		slabs = {},
		counts = {},
		instances = 0,
	}

	local function addCollider(placement: Placement)
		local spec = config.props[placement.prop].collider
		if spec == nil or placement.category == "top" then
			return
		end
		local isTree = placement.category == "tree"
		table.insert(plan.colliders, {
			kind = (if isTree then "tree" else "bush") :: "tree" | "bush",
			column = placement.column,
			row = placement.row,
			x = placement.x,
			z = placement.z,
			diameter = spec.diameter * placement.scale,
			height = if isTree or spec.height == nil
				then context.treeColliderHeight
				else spec.height * placement.scale,
		})
	end
	local function add(list: { Placement })
		for _, placement in list do
			table.insert(plan.placements, placement)
			addCollider(placement)
			plan.counts[placement.category] = (plan.counts[placement.category] or 0) + 1
			plan.instances += 1
		end
	end
	local function remaining(): number
		return config.maxInstances - plan.instances
	end

	-- Requisite auf einem Feld; dx/dz in Studs ab Feldmitte.
	local function placementFor(
		prop: string,
		category: Category,
		cell: LevelParser.Cell,
		dx: number,
		dz: number,
		bottom: number,
		yaw: number
	): Placement
		local spec = config.props[prop]
		local base = if category == "top" then spec.topScale else spec.scale
		local jitter = (roll(cell.column, cell.row, SALT_SCALE) * 2 - 1) * spec.scaleJitter
		return {
			prop = prop,
			category = category,
			column = cell.column,
			row = cell.row,
			x = centerX(cell.column) + dx,
			z = centerZ(cell.row) + dz,
			bottom = bottom,
			yaw = yaw,
			scale = base * (1 + jitter),
			length = nil,
			castShadow = spec.castShadow and category ~= "top",
		}
	end
	local function spin(cell: LevelParser.Cell): number
		return math.floor(roll(cell.column, cell.row, SALT_YAW) * 360)
	end
	local function jitterOf(cell: LevelParser.Cell, salt: number, studs: number): number
		return (roll(cell.column, cell.row, salt) * 2 - 1) * studs
	end

	-- Böden, Blöcke ------------------------------------------------------------------------------------------
	local walls: { LevelParser.Cell } = {}
	local blocks: { LevelParser.Cell } = {}
	for _, cell in level.cells do
		local index = indexOf(cell.column, cell.row)
		if cell.kind ~= "water" and cell.kind ~= "spawn" then
			local zone = zoneAt(decor.floorZones, cell.column, cell.row)
			plan.floorStyles[index] = if zone ~= nil then zone.value else decor.floor
			if cell.kind == "bossArena" and decor.arenaFloor ~= nil then
				plan.floorStyles[index] = decor.arenaFloor
			end
		end
		if cell.kind == "wall" then
			table.insert(walls, cell)
		elseif cell.kind == "block" then
			table.insert(blocks, cell)
			plan.structureStyles[index] = decor.block
		end
	end
	local smallStyle = decor.smallBlockStyle
	if smallStyle ~= nil then
		for _, group in LevelParser.groups(blocks) do
			if #group <= decor.smallBlockMaxCells then
				for _, cell in group do
					plan.structureStyles[indexOf(cell.column, cell.row)] = smallStyle
				end
			end
		end
	end

	-- Platten: Tritte auf Blöcken, Ufer -------------------------------------------------------------------------
	local function addSlab(slab: Slab)
		table.insert(plan.slabs, slab)
		plan.counts[slab.kind] = (plan.counts[slab.kind] or 0) + 1
		plan.instances += 1
	end
	local blockItems: { CellMerge.Item } = {}
	for _, cell in blocks do
		table.insert(
			blockItems,
			{ column = cell.column, row = cell.row, key = tostring(cell.steps) }
		)
	end
	for _, rect in CellMerge.merge(blockItems, context.mergeMaxCells) do
		local overhang = shape.blockTopOverhangStuds * 2
		addSlab({
			kind = "blockTop",
			style = decor.blockTop,
			column = rect.column,
			row = rect.row,
			x = centerX(rect.column + (rect.width - 1) / 2),
			z = centerZ(rect.row + (rect.depth - 1) / 2),
			top = (tonumber(rect.key) :: number) * context.stepHeight + shape.blockTopLiftStuds,
			sizeX = rect.width * cellSize + overhang,
			sizeZ = rect.depth * cellSize + overhang,
			thickness = shape.blockTopThicknessStuds,
		})
	end
	for _, step in NEIGHBOURS do
		local dColumn, dRow = step[1], step[2]
		local edges: { CellMerge.Item } = {}
		for _, cell in level.cells do
			local beside = cellAt(cell.column + dColumn, cell.row + dRow)
			if cell.kind == "water" and (beside == nil or beside.kind ~= "water") then
				-- Eigener Schlüssel je Linie: Es entstehen nur Streifen, nie Flächen.
				local line = if dColumn == 0 then cell.row else cell.column
				table.insert(edges, { column = cell.column, row = cell.row, key = tostring(line) })
			end
		end
		local inset = (cellSize - shape.shoreWidthStuds) / 2
		for _, rect in CellMerge.merge(edges, context.mergeMaxCells) do
			addSlab({
				kind = "shore",
				style = decor.shore,
				column = rect.column,
				row = rect.row,
				x = centerX(rect.column + (rect.width - 1) / 2) + dColumn * inset,
				z = centerZ(rect.row + (rect.depth - 1) / 2) + dRow * inset,
				top = shape.shoreLiftStuds - context.waterSurfaceDrop,
				sizeX = if dColumn == 0 then rect.width * cellSize else shape.shoreWidthStuds,
				sizeZ = if dColumn == 0 then shape.shoreWidthStuds else rect.depth * cellSize,
				thickness = shape.shoreThicknessStuds,
			})
		end
	end

	-- Wandarten ----------------------------------------------------------------------------------------------
	local kindOf: { [number]: string } = {}
	local loose: { LevelParser.Cell } = {}
	for _, cell in walls do
		local index = indexOf(cell.column, cell.row)
		local zone = zoneAt(decor.zones, cell.column, cell.row)
		if zone ~= nil then
			kindOf[index] = zone.value
		elseif cell.column == 1 or cell.row == 1 or cell.column == width or cell.row == height then
			kindOf[index] = decor.border
		else
			table.insert(loose, cell)
		end
	end
	for _, group in LevelParser.groups(loose) do
		local kind = if #group <= decor.treeGroupMaxCells then "tree" else decor.wall
		for _, cell in group do
			kindOf[indexOf(cell.column, cell.row)] = kind
		end
	end

	-- Bäume auf Wandfeldern. Ohne Modell, über dem Budget oder in einer trennenden Gruppe (openTrees) bleibt
	-- das Feld eine sichtbare Fläche der Art `wall`.
	local treeCells: { Candidate } = {}
	for _, cell in walls do
		if config.wallKinds[kindOf[indexOf(cell.column, cell.row)]].trees then
			local prop = pick(decor.trees, available, roll(cell.column, cell.row, SALT_TREE))
			if prop ~= nil then
				local studs = shape.treeJitterStuds
				local placement = placementFor(
					prop,
					"tree",
					cell,
					jitterOf(cell, SALT_SHIFT_X, studs),
					jitterOf(cell, SALT_SHIFT_Z, studs),
					0,
					spin(cell)
				)
				table.insert(
					treeCells,
					{ order = roll(cell.column, cell.row, SALT_PICK), placement = placement }
				)
			end
		end
	end
	local affordable = take(treeCells, remaining())
	local wooded: { LevelParser.Cell } = {}
	for _, tree in affordable do
		table.insert(wooded, byIndex[indexOf(tree.column, tree.row)])
	end
	local passable = DecorRules.openTrees(level, wooded)
	local trees: { Placement } = {}
	for _, tree in affordable do
		if passable[indexOf(tree.column, tree.row)] then
			table.insert(trees, tree)
		end
	end
	add(trees)
	for _, tree in trees do
		plan.structureStyles[indexOf(tree.column, tree.row)] = DecorRules.HIDDEN
	end
	local visible: { LevelParser.Cell } = {}
	for _, cell in walls do
		local index = indexOf(cell.column, cell.row)
		if plan.structureStyles[index] ~= DecorRules.HIDDEN then
			if config.wallKinds[kindOf[index]].trees then
				kindOf[index] = decor.wall
			end
			plan.structureStyles[index] = config.wallKinds[kindOf[index]].style :: string
			table.insert(visible, cell)
		end
	end

	-- Dächer: eines je Rechteck-Zone einer Wandart mit Dach (nur wenn dort Wände stehen).
	for _, zone in decor.zones do
		local roofStyle = config.wallKinds[zone.value].roof
		if roofStyle == nil or zone.c0 == nil or remaining() < ROOF_PARTS then
			continue
		end
		local c0, r0 = zone.c0 :: number, zone.r0 :: number
		local c1, r1 = zone.c1 :: number, zone.r1 :: number
		local corner = cellAt(c0, r0)
		if corner == nil or corner.kind ~= "wall" then
			continue
		end
		local overhang = shape.roofOverhangStuds * 2
		table.insert(plan.roofs, {
			style = roofStyle,
			x = (centerX(c0) + centerX(c1)) / 2,
			z = (centerZ(r0) + centerZ(r1)) / 2,
			bottom = context.wallHeight,
			sizeX = (c1 - c0 + 1) * cellSize + overhang,
			sizeZ = (r1 - r0 + 1) * cellSize + overhang,
			height = shape.roofHeightStuds,
		})
		plan.counts.roof = (plan.counts.roof or 0) + ROOF_PARTS
		plan.instances += ROOF_PARTS
	end

	-- Bodendeko ----------------------------------------------------------------------------------------------
	local blocked: { [number]: boolean } = {}
	local function keepOut(column: number, row: number, radius: number)
		for dRow = -radius, radius do
			for dColumn = -radius, radius do
				local c, r = column + dColumn, row + dRow
				if c >= 1 and c <= width and r >= 1 and r <= height then
					blocked[indexOf(c, r)] = true
				end
			end
		end
	end
	for _, cell in level.cells do
		local radius = config.keepOut[cell.kind]
		if radius ~= nil then
			keepOut(cell.column, cell.row, radius)
		end
	end
	for _, destination in ARRIVALS do
		local spot = LayerArrival.find(level, destination, context.arrivalDistanceCells)
		if spot ~= nil then
			keepOut(spot.column, spot.row, config.keepOut.arrival)
		end
	end
	for _, spot in context.reserved do
		keepOut(spot.column, spot.row, config.keepOut.npc)
	end

	local function isObstacle(column: number, row: number): boolean
		local cell = cellAt(column, row)
		return cell ~= nil and (cell.kind == "wall" or cell.kind == "block")
	end
	local function isFree(column: number, row: number): boolean
		local cell = cellAt(column, row)
		return cell ~= nil and cell.kind == "floor"
	end

	-- Block auf einem der acht Nachbarfelder: Dort wäre ein fester Busch eine Kletterhilfe.
	local function besideBlock(column: number, row: number): boolean
		for _, step in AROUND do
			local cell = cellAt(column + step[1], row + step[2])
			if cell ~= nil and cell.kind == "block" then
				return true
			end
		end
		return false
	end

	-- Freie Felder am Stück durch dieses Feld entlang einer Achse, höchstens BIG_WIDTH je Seite gezählt.
	local function freeSpan(column: number, row: number, dColumn: number, dRow: number): number
		local span = 1
		for _, sign in { -1, 1 } do
			local step = 1
			while
				step < BIG_WIDTH
				and isFree(column + sign * step * dColumn, row + sign * step * dRow)
			do
				span += 1
				step += 1
			end
		end
		return span
	end

	-- Versatz und Drehung je Platzierungsart; nil: das Feld eignet sich nicht. solid: Die Requisite sperrt
	-- Figuren und steht deshalb nur an einer Wand mit freiem Feld gegenüber (nie in einem ein Feld breiten
	-- Gang) und nie neben einem Block.
	local function spotFor(
		cell: LevelParser.Cell,
		place: Placing,
		solid: boolean
	): (number?, number?, number?)
		local column, row = cell.column, cell.row
		if solid and (place == "free" or besideBlock(column, row)) then
			return nil, nil, nil
		end
		if place == "free" then
			local studs = shape.floorJitterStuds
			return jitterOf(cell, SALT_SHIFT_X, studs),
				jitterOf(cell, SALT_SHIFT_Z, studs),
				spin(cell)
		end
		-- Große Stücke nur an der Wand einer Fläche, die in beide Richtungen breit genug ist.
		if
			place == "big"
			and (freeSpan(column, row, 1, 0) < BIG_WIDTH or freeSpan(column, row, 0, 1) < BIG_WIDTH)
		then
			return nil, nil, nil
		end
		for _, step in NEIGHBOURS do
			local dColumn, dRow = step[1], step[2]
			if
				not isObstacle(column + dColumn, row + dRow)
				or (solid and not isFree(column - dColumn, row - dRow))
			then
				continue
			end
			local shift = if place == "big" then shape.bigShiftStuds else shape.edgeShiftStuds
			-- Längsachse (X) entlang der Wand.
			local yaw = if dColumn == 0 then 0 else 90
			return dColumn * shift, dRow * shift, yaw
		end
		return nil, nil, nil
	end

	local floorCandidates: { Candidate } = {}
	for _, cell in level.cells do
		if
			cell.kind ~= "floor"
			or blocked[indexOf(cell.column, cell.row)]
			or zoneAt(decor.clear, cell.column, cell.row) ~= nil
		then
			continue
		end
		for number, rule in decor.scatter do
			local value = roll(cell.column, cell.row, SALT_SCATTER + number)
			if value >= rule.share or not available[rule.prop] then
				continue
			end
			local dx, dz, yaw = spotFor(cell, rule.place, config.props[rule.prop].collider ~= nil)
			if dx ~= nil and dz ~= nil and yaw ~= nil then
				table.insert(floorCandidates, {
					order = roll(cell.column, cell.row, SALT_PICK),
					placement = placementFor(rule.prop, "floor", cell, dx, dz, 0, yaw),
				})
				break
			end
		end
	end
	add(take(floorCandidates, math.min(config.maxFloorDecor, remaining())))

	-- Oben auf sichtbaren Flächen ----------------------------------------------------------------------------
	local reach = config.topReachCells
	local function nearWalkable(column: number, row: number): boolean
		for dRow = -reach, reach do
			for dColumn = -reach, reach do
				if isWalkable(column + dColumn, row + dRow) then
					return true
				end
			end
		end
		return false
	end
	local tops: { Candidate } = {}
	for _, cell in visible do
		local kind = config.wallKinds[kindOf[indexOf(cell.column, cell.row)]]
		if kind.top == nil then
			continue
		end
		local value = roll(cell.column, cell.row, SALT_TOP)
		if value >= kind.topShare or not nearWalkable(cell.column, cell.row) then
			continue
		end
		local list = if kind.top == "bushes" then decor.bushes else decor.trees
		local prop = pick(list, available, roll(cell.column, cell.row, SALT_TREE))
		if prop == nil then
			continue
		end
		local studs = shape.treeJitterStuds
		table.insert(tops, {
			order = roll(cell.column, cell.row, SALT_PICK),
			placement = placementFor(
				prop,
				"top",
				cell,
				jitterOf(cell, SALT_SHIFT_X, studs),
				jitterOf(cell, SALT_SHIFT_Z, studs),
				context.wallHeight,
				spin(cell)
			),
		})
	end
	add(take(tops, remaining()))

	-- Unterholz: neben dem Stamm auf der begehbaren Seite; auch der feste Kern bleibt im Baumfeld.
	local underbrush: { Candidate } = {}
	for _, tree in trees do
		local column, row = tree.column, tree.row
		local value = roll(column, row, SALT_UNDERBRUSH)
		if value >= decor.underbrushShare or besideBlock(column, row) then
			continue
		end
		local prop = pick(decor.bushes, available, roll(column, row, SALT_UNDERBRUSH + SALT_PICK))
		if prop == nil then
			continue
		end
		for _, step in NEIGHBOURS do
			if isWalkable(column + step[1], row + step[2]) then
				local inset = cellSize / 2 - shape.underbrushInsetStuds
				local cell = byIndex[indexOf(column, row)]
				table.insert(underbrush, {
					order = value,
					placement = placementFor(
						prop,
						"underbrush",
						cell,
						step[1] * inset,
						step[2] * inset,
						0,
						spin(cell)
					),
				})
				break
			end
		end
	end
	add(take(underbrush, remaining()))

	-- Moos- und Randstreifen: je zusammenhängendem Kantenstück (höchstens maxRunCells) ein Streifen.
	local function strips(
		prop: string,
		category: Category,
		saltBase: number,
		shareOf: (kind: WallKind) -> number,
		offset: number,
		bottom: number,
		needFloor: boolean
	): { Candidate }
		local result: { Candidate } = {}
		if not available[prop] then
			return result
		end
		for direction, step in NEIGHBOURS do
			local dColumn, dRow = step[1], step[2]
			local alongColumns = dColumn == 0
			local function facing(column: number, row: number): number
				local cell = cellAt(column, row)
				if cell == nil or cell.kind ~= "wall" then
					return 0
				end
				local index = indexOf(column, row)
				if plan.structureStyles[index] == DecorRules.HIDDEN then
					return 0
				end
				local open = if needFloor
					then isFree(column + dColumn, row + dRow)
					else isWalkable(column + dColumn, row + dRow)
				return if open then shareOf(config.wallKinds[kindOf[index]]) else 0
			end
			local outer = if alongColumns then height else width
			local inner = if alongColumns then width else height
			for line = 1, outer do
				local position = 1
				while position <= inner do
					local column = if alongColumns then position else line
					local row = if alongColumns then line else position
					local share = facing(column, row)
					if share <= 0 then
						position += 1
						continue
					end
					local length = 1
					while
						length < config.maxRunCells
						and facing(
								if alongColumns then column + length else column,
								if alongColumns then row else row + length
							)
							== share
					do
						length += 1
					end
					position += length
					local value = roll(column, row, saltBase + direction - 1)
					if value >= share then
						continue
					end
					local half = (length - 1) * cellSize / 2
					local cell = byIndex[indexOf(column, row)]
					local placement = placementFor(
						prop,
						category,
						cell,
						dColumn * offset + (if alongColumns then half else 0),
						dRow * offset + (if alongColumns then 0 else half),
						bottom,
						if alongColumns then 0 else 90
					)
					placement.scale = 1
					placement.length = length * cellSize
					table.insert(result, { order = value, placement = placement })
				end
			end
		end
		return result
	end
	local half = cellSize / 2
	add(take(
		strips(config.mossStrip, "moss", SALT_MOSS, function(kind: WallKind): number
			return kind.mossShare
		end, half - shape.mossInsetStuds, context.wallHeight, false),
		remaining()
	))
	add(take(
		strips(config.edgeStrip, "edgeStrip", SALT_EDGE, function(kind: WallKind): number
			return kind.edgeShare
		end, half + shape.edgeStripOffsetStuds, 0, true),
		remaining()
	))

	return plan
end

-- Stil eines Bauteils (KitMapping.Piece.kitName) auf einem Feld; nil: unverändert lassen.
function DecorRules.styleFor(plan: Plan, cell: LevelParser.Cell, kitName: string): string?
	local index = DecorRules.indexOf(plan.width, cell.column, cell.row)
	if kitName == "Floor" then
		return plan.floorStyles[index]
	elseif kitName == "Wall" or string.match(kitName, "^Block%d$") ~= nil then
		return plan.structureStyles[index]
	elseif kitName == "Water" then
		return plan.waterStyle
	elseif kitName == "WaterBed" then
		return plan.waterBedStyle
	elseif kitName == "BossArena" then
		-- Die Platzhalter-Markierung bleibt als Bereich für den BossService, man sieht nur den Boden.
		return DecorRules.HIDDEN
	end
	return nil
end

return DecorRules

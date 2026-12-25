--!strict
-- KitImporter: baut aus einem gelesenen Level die Welt aus Modular-Kit-Bauteilen.
-- Liegt zu einem Bauteil-Namen ein Modell (Model oder BasePart) in den Kit-Ordnern, wird es geklont;
-- sonst entsteht ein Platzhalter-Part mit richtiger Größe. Zuordnung Zeichen -> Bauteil: KitMapping.
-- Mit options.merge fasst der Importer benachbarte Platzhalter gleicher Art (Böden, Wände, Blöcke,
-- Wasser, Boss-Arena) zu einem Part zusammen (CellMerge); Kit-Modelle bleiben einzeln.
-- Gruppen-Bauteile (Portal, Themen-Tor, T-0050): Liegt ein Kit-Modell vor, steht je zusammenhängender
-- Gruppe genau eines in der Mitte, gleichmäßig vergrößert und zum Spielerstart gedreht. Am Themen-Tor
-- kommt (mit und ohne Modell) eine unsichtbare Sperre über die ganze Gruppe dazu; sie trägt den Tag.
-- Horte (T-0052): Liegt ein Kit-Modell vor, steht es nur auf einem Teil der Felder; die übrigen
-- bekommen eine unsichtbare, getaggte Markierung (SpawnService braucht den Tag je Feld).
-- Mit options.surfaces (Wald-Dekoration, T-0051b) bekommen Platzhalter je Feld ein anderes Aussehen; nur
-- gleiches Aussehen wird zusammengefasst. Größe, Lage, Kollision und Abfragen ändern sich dadurch nicht.
-- Mit options.omit entfallen einzelne Bauteile (T-0060: die Wand unter einem Baum, dort sperrt der Stamm).
-- Tests: tests/KitImporter.spec.luau. Details: design/tech/architecture.md, Abschnitt „Modular-Kit“.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CellMerge = require(ReplicatedStorage.Shared.CellMerge)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

export type Stats = {
	parts: number, -- Wurzel-Instanzen im Ergebnis (Parts und Modelle)
	fromKit: number, -- davon aus dem Kit
	placeholders: number, -- davon Platzhalter
	barriers: number, -- davon unsichtbare Sperren (weder Kit noch Platzhalter)
	markers: number, -- davon unsichtbare Feld-Markierungen (Horte ohne Nest)
	kitNamesUsed: { [string]: number }, -- Bauteil-Name -> Anzahl aus dem Kit
	placeholderNames: { [string]: number }, -- Bauteil-Name -> Anzahl Platzhalter
	mergedAway: number, -- durch Zusammenfassen eingesparte Instanzen
	surfaceSplits: number, -- zusätzliche Parts, weil verschiedenes Aussehen nicht zusammengefasst wird
}

-- Anderes Aussehen eines Platzhalters; key unterscheidet beim Zusammenfassen.
export type Surface = {
	key: string,
	color: Color3,
	material: Enum.Material,
	transparency: number,
	reflectance: number,
}

export type BuildOptions = {
	merge: boolean?, -- true: Platzhalter benachbarter Felder zusammenfassen (Standard: aus)
	origin: Vector3?, -- Versatz der Ebene (nur X/Z, T-0053); Standard: Mitte im Weltursprung
	surfaces: ((cell: LevelParser.Cell, piece: KitMapping.Piece) -> Surface?)?, -- nil: Testaussehen
	omit: ((cell: LevelParser.Cell, piece: KitMapping.Piece) -> boolean)?, -- true: Bauteil nicht bauen
}

type PartStyle = {
	color: Color3,
	material: Enum.Material,
	transparency: number,
	canCollide: boolean,
}

local KIT_FOLDER_NAME = "Kit"
local SPAWN_PREFIX = "Spawn"
local SPAWN_MODEL_PREFIX = "SpawnModel"
local HIDDEN = 1
local BARRIER_SUFFIX = "Barrier"

-- Felder eines Gruppen-Bauteils (piece: Vorbild für Name, Höhenlage und Tag).
type GroupCells = {
	piece: KitMapping.Piece,
	cells: { LevelParser.Cell },
}

-- Nur zur Unterscheidung im Test, kein Art-Style. Signalfarben aus design/art-style.md, Abschnitt 6.
local STYLES: { [string]: PartStyle } = {
	floor = {
		color = Color3.fromRGB(150, 150, 150),
		material = Enum.Material.Concrete,
		transparency = 0,
		canCollide = true,
	},
	spawn = {
		color = Color3.fromRGB(40, 200, 60),
		material = Enum.Material.SmoothPlastic,
		transparency = 0,
		canCollide = true,
	},
	wall = {
		color = Color3.fromRGB(90, 90, 95),
		material = Enum.Material.Brick,
		transparency = 0,
		canCollide = true,
	},
	block = {
		color = Color3.fromRGB(235, 130, 30),
		material = Enum.Material.Wood,
		transparency = 0,
		canCollide = true,
	},
	waterBed = {
		color = Color3.fromRGB(190, 170, 120),
		material = Enum.Material.Sand,
		transparency = 0,
		canCollide = true,
	},
	-- Platzhalter-Wasser: durchlässig, die Figur watet im Bett (Schwimmen braucht Terrain-Wasser).
	water = {
		color = Color3.fromRGB(47, 134, 184),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.25,
		canCollide = false,
	},
	returnPoint = {
		color = Color3.fromHex("5AC8FA"),
		material = Enum.Material.Neon,
		transparency = 0,
		canCollide = false,
	},
	waystone = {
		color = Color3.fromHex("5AC8FA"),
		material = Enum.Material.Slate,
		transparency = 0,
		canCollide = true,
	},
	monsterSpawn = {
		color = Color3.fromHex("FF3B30"),
		material = Enum.Material.Neon,
		transparency = 0,
		canCollide = false,
	},
	hort = {
		color = Color3.fromHex("B455FF"),
		material = Enum.Material.Neon,
		transparency = 0.3,
		canCollide = false,
	},
	exitDown = {
		color = Color3.fromRGB(150, 120, 10),
		material = Enum.Material.Neon,
		transparency = 0,
		canCollide = false,
	},
	exitUp = {
		color = Color3.fromHex("FFD60A"),
		material = Enum.Material.Neon,
		transparency = 0,
		canCollide = false,
	},
	portal = {
		color = Color3.fromHex("5AC8FA"),
		material = Enum.Material.Neon,
		transparency = 0.2,
		canCollide = false,
	},
	themeGate = {
		color = Color3.fromRGB(255, 240, 170),
		material = Enum.Material.Neon,
		transparency = 0.2,
		canCollide = false,
	},
	-- Platzhalter-Sammelstelle (T-0036): grüner Brocken, Farbe nur zur Unterscheidung.
	gatherNode = {
		color = Color3.fromRGB(70, 160, 90),
		material = Enum.Material.Slate,
		transparency = 0,
		canCollide = true,
	},
	bossArena = {
		color = Color3.fromHex("B455FF"),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.7,
		canCollide = false,
	},
}

local KitImporter = {}

-- Kit-Ordner in Suchreihenfolge: ReplicatedStorage.Kit, danach ReplicatedStorage selbst.
function KitImporter.defaultRoots(): { Instance }
	local roots: { Instance } = {}
	local kit = ReplicatedStorage:FindFirstChild(KIT_FOLDER_NAME)
	if kit ~= nil then
		table.insert(roots, kit)
	end
	table.insert(roots, ReplicatedStorage)
	return roots
end

-- Sucht das Kit-Modell zu einem Bauteil-Namen; nur Model und BasePart zählen. Kein Treffer: nil.
function KitImporter.findKitModel(roots: { Instance }, kitName: string): Instance?
	for _, root in roots do
		local child = root:FindFirstChild(kitName)
		if child ~= nil and (child:IsA("Model") or child:IsA("BasePart")) then
			return child
		end
	end
	return nil
end

local function anchorAll(instance: Instance)
	if instance:IsA("BasePart") then
		instance.Anchored = true
	end
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
		end
	end
end

local function applyStyle(part: BasePart, style: PartStyle)
	part.Color = style.color
	part.Material = style.material
	part.Transparency = style.transparency
	part.CanCollide = style.canCollide
end

-- Platzhalter: Part mit der Größe des Bauteils, Unterkante bei piece.bottom.
local function makePlaceholder(
	piece: KitMapping.Piece,
	name: string,
	x: number,
	z: number,
	sizeX: number,
	sizeZ: number
): BasePart
	local part: BasePart
	if piece.role == "spawn" then
		local spawnLocation = Instance.new("SpawnLocation")
		spawnLocation.Neutral = true
		part = spawnLocation
	else
		part = Instance.new("Part")
	end
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.new(sizeX, piece.height, sizeZ)
	part.Position = Vector3.new(x, piece.bottom + piece.height / 2, z)
	local style = STYLES[piece.style]
	if style ~= nil then
		applyStyle(part, style)
	end
	return part
end

local function applySurface(part: BasePart, surface: Surface?)
	if surface ~= nil then
		part.Color = surface.color
		part.Material = surface.material
		part.Transparency = surface.transparency
		part.Reflectance = surface.reflectance
	end
end

-- Unsichtbare Markierung eines Feldes ohne Modell: nur Name, Lage und Tag zählen.
local function makeMarker(
	piece: KitMapping.Piece,
	name: string,
	x: number,
	z: number,
	edge: number
): BasePart
	local part = makePlaceholder(piece, name, x, z, edge, edge)
	part.Transparency = HIDDEN
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	return part
end

-- Klon eines Kit-Modells: Pivot (Model) bzw. Unterkante (BasePart) auf die Bauteil-Unterkante.
local function placeKitModel(
	source: Instance,
	name: string,
	x: number,
	bottom: number,
	z: number
): Instance
	local clone = source:Clone()
	clone.Name = name
	anchorAll(clone)
	if clone:IsA("Model") then
		clone:PivotTo(CFrame.new(x, bottom, z))
	else
		local part = clone :: BasePart
		part.Position = Vector3.new(x, bottom + part.Size.Y / 2, z)
	end
	return clone
end

local function tagInstance(instance: Instance, tag: string?)
	if tag ~= nil then
		CollectionService:AddTag(instance, tag)
	end
end

-- "<Name>_<Spalte>_<Reihe>", bei mehr als einem Feld mit "_<Breite>x<Tiefe>".
local function areaName(
	prefix: string,
	column: number,
	row: number,
	width: number,
	depth: number
): string
	local name = string.format("%s_%d_%d", prefix, column, row)
	if width > 1 or depth > 1 then
		name = string.format("%s_%dx%d", name, width, depth)
	end
	return name
end

-- Klon eines Kit-Modells für eine ganze Gruppe: gleichmäßig skaliert (Proportionen bleiben), um Y
-- gedreht, Unterkante auf der Bauteil-Unterkante. Die Breite (X) des Modells zählt als Vorderseite.
local function placeGroupModel(
	source: Instance,
	name: string,
	x: number,
	bottom: number,
	z: number,
	layout: KitMapping.GroupLayout,
	groupModel: KitMapping.GroupModel,
	cellSize: number
): Instance
	local clone = source:Clone()
	clone.Name = name
	anchorAll(clone)
	local turn = if groupModel.frontAwayFromSpawn then 180 else 0
	local rotation = CFrame.Angles(0, math.rad(layout.yawDegrees + turn), 0)
	if clone:IsA("Model") then
		local width = clone:GetExtentsSize().X
		local scale = KitMapping.groupScale(groupModel, layout.frontCells, cellSize, width)
		clone:ScaleTo(clone:GetScale() * scale)
		clone:PivotTo(CFrame.new(x, bottom, z) * rotation)
	else
		local part = clone :: BasePart
		local scale = KitMapping.groupScale(groupModel, layout.frontCells, cellSize, part.Size.X)
		part.Size *= scale
		part.CFrame = CFrame.new(x, bottom + part.Size.Y / 2, z) * rotation
	end
	return clone
end

-- Nimmt einem Modell jede Kollision; das Sperren übernimmt allein die Sperre (sonst bliebe das offene
-- Themen-Tor durch das Mesh versperrt).
local function disableCollision(instance: Instance)
	local all = instance:GetDescendants()
	table.insert(all, instance)
	for _, item in all do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanQuery = false
		end
	end
end

-- Unsichtbare Sperre über ein Rechteck aus Feldern. Start: geschlossen (CanCollide); BossService
-- schaltet die Kollision nach dem Torzustand.
local function makeBarrier(
	name: string,
	x: number,
	bottom: number,
	z: number,
	size: Vector3
): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = Vector3.new(x, bottom + size.Y / 2, z)
	part.Transparency = HIDDEN
	part.CanCollide = true
	part.CanQuery = false
	part.CanTouch = false
	part:SetAttribute(KitMapping.BARRIER_ATTRIBUTE, true)
	return part
end

-- Baut das ganze Level in einen neuen, noch nicht eingehängten Ordner.
-- Mitte des Rasters = options.origin (Standard Weltursprung), Bodenoberkante bei Y = 0, Reihe nach unten = +Z.
-- Zusammengefasste Platzhalter heißen "<Name>_<Spalte>_<Reihe>_<Breite>x<Tiefe>" (linke obere Ecke);
-- ein einzelnes Feld behält den Namen "<Name>_<Spalte>_<Reihe>". Gruppen-Modelle und Sperren
-- ("<Name>Barrier_...") heißen nach demselben Muster.
function KitImporter.build(
	level: LevelParser.Level,
	config: KitMapping.Config,
	roots: { Instance },
	folderName: string,
	options: BuildOptions?
): (Folder, Stats)
	local merge = options ~= nil and options.merge == true
	local folder = Instance.new("Folder")
	folder.Name = folderName

	local stats: Stats = {
		parts = 0,
		fromKit = 0,
		placeholders = 0,
		barriers = 0,
		markers = 0,
		kitNamesUsed = {},
		placeholderNames = {},
		mergedAway = 0,
		surfaceSplits = 0,
	}
	-- Cache je Bauteil-Name; model = nil heißt: nachgeschlagen, kein Kit-Modell vorhanden.
	local lookup: { [string]: { model: Instance? } } = {}
	local function modelFor(kitName: string): Instance?
		local entry = lookup[kitName]
		if entry == nil then
			entry = { model = KitImporter.findKitModel(roots, kitName) }
			lookup[kitName] = entry
		end
		return entry.model
	end

	local function countUp(counts: { [string]: number }, name: string)
		counts[name] = (counts[name] or 0) + 1
	end

	local centerColumn = (level.width + 1) / 2
	local centerRow = (level.height + 1) / 2
	local origin = if options ~= nil and options.origin ~= nil then options.origin else Vector3.zero
	-- Welt-Koordinate zu Spalte bzw. Reihe (auch halbe Werte für die Mitte eines Rechtecks).
	local function worldX(column: number): number
		return origin.X + (column - centerColumn) * config.cellSize
	end
	local function worldZ(row: number): number
		return origin.Z + (row - centerRow) * config.cellSize
	end

	-- Zusammenzufassende Platzhalter: je Schlüssel ein Vorbild-Bauteil, dazu die Felder.
	local mergeItems: { CellMerge.Item } = {}
	local mergeTemplates: { [string]: KitMapping.Piece } = {}
	local mergeSurfaces: { [string]: Surface } = {}
	-- Dieselben Felder ohne Aussehen: Vergleichswert für stats.surfaceSplits.
	local plainItems: { CellMerge.Item } = {}
	local surfaceFor = if options ~= nil then options.surfaces else nil
	local omit = if options ~= nil then options.omit else nil
	-- Gruppen-Bauteile und Horte mit Modell: Felder je Bauteil-Name, gesetzt wird nach der Schleife.
	local grouped: { [string]: GroupCells } = {}

	for _, cell in level.cells do
		local x = worldX(cell.column)
		local z = worldZ(cell.row)

		for _, piece in KitMapping.piecesFor(cell, config) do
			if omit ~= nil and omit(cell, piece) then
				continue
			end
			local kitModel = modelFor(piece.kitName)
			local edge = config.cellSize * piece.footprint

			local sparse = piece.sparse == true and kitModel ~= nil
			if piece.grouped or piece.barrier or sparse then
				local entry = grouped[piece.kitName]
				if entry == nil then
					entry = { piece = piece, cells = {} }
					grouped[piece.kitName] = entry
				end
				table.insert(entry.cells, cell)
			end

			if (piece.grouped and kitModel ~= nil) or sparse then
				continue
			elseif merge and piece.mergeable and kitModel == nil then
				local key = KitMapping.mergeKey(piece)
				if surfaceFor ~= nil then
					table.insert(plainItems, { column = cell.column, row = cell.row, key = key })
					local surface = surfaceFor(cell, piece)
					if surface ~= nil then
						key = key .. "|" .. surface.key
						mergeSurfaces[key] = surface
					end
				end
				if mergeTemplates[key] == nil then
					mergeTemplates[key] = piece
				end
				table.insert(mergeItems, { column = cell.column, row = cell.row, key = key })
			elseif piece.role == "spawn" then
				-- Der Spielerstart bleibt immer eine SpawnLocation (Spiellogik); ein Kit-Modell
				-- kommt als Dekoration darüber, die Platte ist dann unsichtbar.
				local spawnPart = makePlaceholder(piece, piece.partName, x, z, edge, edge)
				if kitModel ~= nil then
					spawnPart.Transparency = HIDDEN
					local decal = spawnPart:FindFirstChildOfClass("Decal")
					if decal ~= nil then
						decal:Destroy()
					end
					local decorName = SPAWN_MODEL_PREFIX
						.. string.sub(piece.partName, #SPAWN_PREFIX + 1)
					local decor = placeKitModel(kitModel, decorName, x, piece.bottom, z)
					decor.Parent = folder
					stats.parts += 1
					stats.fromKit += 1
					countUp(stats.kitNamesUsed, piece.kitName)
				else
					stats.placeholders += 1
					countUp(stats.placeholderNames, piece.kitName)
				end
				spawnPart.Parent = folder
				stats.parts += 1
			else
				local instance: Instance
				if kitModel ~= nil then
					instance = placeKitModel(kitModel, piece.partName, x, piece.bottom, z)
					stats.fromKit += 1
					countUp(stats.kitNamesUsed, piece.kitName)
				else
					local placeholder = makePlaceholder(piece, piece.partName, x, z, edge, edge)
					if surfaceFor ~= nil then
						applySurface(placeholder, surfaceFor(cell, piece))
					end
					instance = placeholder
					stats.placeholders += 1
					countUp(stats.placeholderNames, piece.kitName)
				end
				tagInstance(instance, piece.tag)
				instance.Parent = folder
				stats.parts += 1
			end
		end
	end

	local rects = CellMerge.merge(mergeItems, config.mergeMaxCells)
	for _, rect in rects do
		local piece = mergeTemplates[rect.key] :: KitMapping.Piece
		local name = areaName(piece.namePrefix, rect.column, rect.row, rect.width, rect.depth)
		-- Mitte des Rechtecks; ein Feld ist (1 - footprint) Randstreifen schmaler als sein Raster.
		local x = worldX(rect.column + (rect.width - 1) / 2)
		local z = worldZ(rect.row + (rect.depth - 1) / 2)
		local margin = 1 - piece.footprint
		local sizeX = (rect.width - margin) * config.cellSize
		local sizeZ = (rect.depth - margin) * config.cellSize

		local part = makePlaceholder(piece, name, x, z, sizeX, sizeZ)
		applySurface(part, mergeSurfaces[rect.key])
		tagInstance(part, piece.tag)
		part.Parent = folder
		stats.parts += 1
		stats.placeholders += 1
		countUp(stats.placeholderNames, piece.kitName)
	end
	stats.mergedAway = #mergeItems - #rects
	if surfaceFor ~= nil then
		stats.surfaceSplits = #rects - #CellMerge.merge(plainItems, config.mergeMaxCells)
	end

	for kitName, entry in grouped do
		local piece = entry.piece
		local kitModel = modelFor(kitName)
		for _, cells in LevelParser.groups(entry.cells) do
			if piece.sparse and kitModel ~= nil then
				local nests: { [LevelParser.Cell]: boolean } = {}
				for _, cell in KitMapping.spreadCells(cells, config.hortNestEveryCells) do
					nests[cell] = true
				end
				for _, cell in cells do
					local x = worldX(cell.column)
					local z = worldZ(cell.row)
					local name = areaName(piece.namePrefix, cell.column, cell.row, 1, 1)
					local instance: Instance
					if nests[cell] then
						instance = placeKitModel(kitModel, name, x, piece.bottom, z)
						stats.fromKit += 1
						countUp(stats.kitNamesUsed, kitName)
					else
						local edge = config.cellSize * piece.footprint
						instance = makeMarker(piece, name, x, z, edge)
						stats.markers += 1
					end
					tagInstance(instance, piece.tag)
					instance.Parent = folder
					stats.parts += 1
				end
			end

			if piece.grouped and kitModel ~= nil then
				local layout = KitMapping.groupLayout(cells, level.spawn)
				local name = areaName(
					piece.namePrefix,
					layout.column,
					layout.row,
					layout.width,
					layout.depth
				)
				local x = worldX(layout.column + (layout.width - 1) / 2)
				local z = worldZ(layout.row + (layout.depth - 1) / 2)
				local instance = placeGroupModel(
					kitModel,
					name,
					x,
					piece.bottom,
					z,
					layout,
					config.groupModels[kitName],
					config.cellSize
				)
				if piece.barrier then
					disableCollision(instance)
					instance:SetAttribute(KitMapping.GATE_MODEL_ATTRIBUTE, true)
				end
				tagInstance(instance, piece.tag)
				instance.Parent = folder
				stats.parts += 1
				stats.fromKit += 1
				countUp(stats.kitNamesUsed, kitName)
			end

			if piece.barrier then
				-- Rechtecke statt Umriss: auch eine nicht rechteckige Gruppe wird genau bedeckt.
				local items: { CellMerge.Item } = {}
				for _, cell in cells do
					table.insert(items, { column = cell.column, row = cell.row, key = kitName })
				end
				for _, rect in CellMerge.merge(items, config.mergeMaxCells) do
					local barrier = makeBarrier(
						areaName(
							piece.namePrefix .. BARRIER_SUFFIX,
							rect.column,
							rect.row,
							rect.width,
							rect.depth
						),
						worldX(rect.column + (rect.width - 1) / 2),
						piece.bottom,
						worldZ(rect.row + (rect.depth - 1) / 2),
						Vector3.new(
							rect.width * config.cellSize,
							config.gateBarrierHeight,
							rect.depth * config.cellSize
						)
					)
					tagInstance(barrier, piece.tag)
					barrier.Parent = folder
					stats.parts += 1
					stats.barriers += 1
				end
			end
		end
	end

	return folder, stats
end

return KitImporter

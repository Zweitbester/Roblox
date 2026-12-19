--!strict
-- KitImporter: baut aus einem gelesenen Level die Welt aus Modular-Kit-Bauteilen.
-- Liegt zu einem Bauteil-Namen ein Modell (Model oder BasePart) in den Kit-Ordnern, wird es geklont;
-- sonst entsteht ein Platzhalter-Part mit richtiger Größe. Zuordnung Zeichen -> Bauteil: KitMapping.
-- Mit options.merge fasst der Importer benachbarte Platzhalter gleicher Art (Böden, Wände, Blöcke,
-- Wasser, Boss-Arena) zu einem Part zusammen (CellMerge); Kit-Modelle bleiben einzeln.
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
	kitNamesUsed: { [string]: number }, -- Bauteil-Name -> Anzahl aus dem Kit
	placeholderNames: { [string]: number }, -- Bauteil-Name -> Anzahl Platzhalter
	mergedAway: number, -- durch Zusammenfassen eingesparte Instanzen
}

export type BuildOptions = {
	merge: boolean?, -- true: Platzhalter benachbarter Felder zusammenfassen (Standard: aus)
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
		color = Color3.fromRGB(60, 130, 200),
		material = Enum.Material.Glass,
		transparency = 0.4,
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

-- Baut das ganze Level in einen neuen, noch nicht eingehängten Ordner.
-- Mitte des Rasters = Weltursprung, Bodenoberkante bei Y = 0, Reihe nach unten = +Z.
-- Zusammengefasste Platzhalter heißen "<Name>_<Spalte>_<Reihe>_<Breite>x<Tiefe>" (linke obere Ecke);
-- ein einzelnes Feld behält den Namen "<Name>_<Spalte>_<Reihe>".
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
		kitNamesUsed = {},
		placeholderNames = {},
		mergedAway = 0,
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

	-- Zusammenzufassende Platzhalter: je Schlüssel ein Vorbild-Bauteil, dazu die Felder.
	local mergeItems: { CellMerge.Item } = {}
	local mergeTemplates: { [string]: KitMapping.Piece } = {}

	for _, cell in level.cells do
		local x = (cell.column - centerColumn) * config.cellSize
		local z = (cell.row - centerRow) * config.cellSize

		for _, piece in KitMapping.piecesFor(cell, config) do
			local kitModel = modelFor(piece.kitName)
			local edge = config.cellSize * piece.footprint

			if merge and piece.mergeable and kitModel == nil then
				local key = KitMapping.mergeKey(piece)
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
					instance = makePlaceholder(piece, piece.partName, x, z, edge, edge)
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
		local name = string.format("%s_%d_%d", piece.namePrefix, rect.column, rect.row)
		if rect.width > 1 or rect.depth > 1 then
			name = string.format("%s_%dx%d", name, rect.width, rect.depth)
		end
		-- Mitte des Rechtecks; ein Feld ist (1 - footprint) Randstreifen schmaler als sein Raster.
		local x = (rect.column + (rect.width - 1) / 2 - centerColumn) * config.cellSize
		local z = (rect.row + (rect.depth - 1) / 2 - centerRow) * config.cellSize
		local margin = 1 - piece.footprint
		local sizeX = (rect.width - margin) * config.cellSize
		local sizeZ = (rect.depth - margin) * config.cellSize

		local part = makePlaceholder(piece, name, x, z, sizeX, sizeZ)
		tagInstance(part, piece.tag)
		part.Parent = folder
		stats.parts += 1
		stats.placeholders += 1
		countUp(stats.placeholderNames, piece.kitName)
	end
	stats.mergedAway = #mergeItems - #rects

	return folder, stats
end

return KitImporter

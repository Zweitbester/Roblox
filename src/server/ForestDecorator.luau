--!strict
-- ForestDecorator: setzt den Plan aus Shared.DecorRules in Instanzen um (T-0051b). Liefert dem KitImporter das
-- Aussehen je Feld und stellt Requisiten (ReplicatedStorage.Kit.props), Hausdächer, Block-Tritte und
-- Uferstreifen in einen Ordner: reine Optik, verankert, ohne Kollision, ohne Abfragen, ohne Touch.
-- Die Kollision steht getrennt davon in unsichtbaren Zylindern (T-0060): Baumstämme (buildTrunks) sperren alles
-- wie eine Wand und gehören in den Ordner der Ebene; Büsche (buildBushes) halten nur Figuren auf und gehören
-- zu den Randwänden (EdgeWalls), damit Sichtlinien, Bodenhöhe und Gegner sie übersehen.
-- Ohne ein einziges Modell in Kit.props ergibt DecorRules.plan nil, die Welt sieht dann aus wie zuvor.
-- Tests: tests/ForestDecorator.spec.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local EdgeWalls = require(script.Parent.EdgeWalls)
local KitImporter = require(script.Parent.KitImporter)

local KIT_FOLDER_NAME = "Kit"
local PROPS_FOLDER_NAME = "props"
local ROOF_NAME = "Roof"
local PAUSE_EVERY = 100

local ForestDecorator = {}

ForestDecorator.FOLDER_NAME = "Decor"
ForestDecorator.TRUNK_FOLDER_NAME = "Trunks"

-- Modelle nach Name (nur Model und BasePart). Ohne Ordner: leer.
function ForestDecorator.props(folder: Instance?): { [string]: Instance }
	local result: { [string]: Instance } = {}
	local source = folder
	if source == nil then
		local kit = ReplicatedStorage:FindFirstChild(KIT_FOLDER_NAME)
		source = if kit ~= nil then kit:FindFirstChild(PROPS_FOLDER_NAME) else nil
	end
	if source ~= nil then
		for _, child in source:GetChildren() do
			if child:IsA("Model") or child:IsA("BasePart") then
				result[child.Name] = child
			end
		end
	end
	return result
end

function ForestDecorator.available(props: { [string]: Instance }): { [string]: boolean }
	local result: { [string]: boolean } = {}
	for name in props do
		result[name] = true
	end
	return result
end

-- Aussehen je Stilname. Fehler (unbekanntes Material): (nil, Meldung).
function ForestDecorator.surfaces(
	config: DecorRules.Config
): ({ [string]: KitImporter.Surface }?, string?)
	local result: { [string]: KitImporter.Surface } = {}
	for name, style in config.styles do
		local ok, material = pcall(function(): Enum.Material
			return (Enum.Material :: any)[style.material]
		end)
		if not ok then
			return nil,
				string.format(
					"data/world/layerDecor.json: styles.%s: unbekanntes Material %q",
					name,
					style.material
				)
		end
		result[name] = {
			key = name,
			color = Color3.fromHex(style.color),
			material = material,
			transparency = style.transparency,
			reflectance = style.reflectance,
		}
	end
	-- Unsichtbare Markierung (Boss-Arena): nur die Durchsicht zählt.
	result[DecorRules.HIDDEN] = {
		key = DecorRules.HIDDEN,
		color = Color3.new(0, 0, 0),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
		reflectance = 0,
	}
	return result, nil
end

-- Funktion für KitImporter.BuildOptions.surfaces.
function ForestDecorator.surfaceFunction(
	plan: DecorRules.Plan,
	surfaces: { [string]: KitImporter.Surface }
): (
	cell: LevelParser.Cell,
	piece: KitMapping.Piece
) -> KitImporter.Surface?
	return function(cell: LevelParser.Cell, piece: KitMapping.Piece): KitImporter.Surface?
		local style = DecorRules.styleFor(plan, cell, piece.kitName)
		return if style ~= nil then surfaces[style] else nil
	end
end

-- Funktion für KitImporter.BuildOptions.omit: Auf Baumfeldern steht keine Wand.
function ForestDecorator.omitFunction(
	plan: DecorRules.Plan
): (cell: LevelParser.Cell, piece: KitMapping.Piece) -> boolean
	return function(cell: LevelParser.Cell, piece: KitMapping.Piece): boolean
		return piece.kitName == "Wall"
			and DecorRules.styleFor(plan, cell, piece.kitName) == DecorRules.HIDDEN
	end
end

local function makeInert(instance: Instance, castShadow: boolean)
	local all = instance:GetDescendants()
	table.insert(all, instance)
	for _, item in all do
		if item:IsA("BasePart") then
			item.Anchored = true
			-- CanQuery wirkt nur bei abgeschalteter Kollision.
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = castShadow
		end
	end
end

local function placeProp(
	source: Instance,
	placement: DecorRules.Placement,
	origin: Vector3
): Instance
	local clone = source:Clone()
	clone.Name = string.format("%s_%d_%d", placement.prop, placement.column, placement.row)
	makeInert(clone, placement.castShadow)
	local base = Vector3.new(origin.X + placement.x, placement.bottom, origin.Z + placement.z)
	local rotation = CFrame.Angles(0, math.rad(placement.yaw), 0)
	if clone:IsA("Model") then
		clone:ScaleTo(clone:GetScale() * placement.scale)
		clone:PivotTo(CFrame.new(base) * rotation)
	else
		local part = clone :: BasePart
		local length = placement.length
		if length ~= nil then
			-- Streifen werden nur in der Länge gestreckt.
			part.Size = Vector3.new(length, part.Size.Y, part.Size.Z)
		else
			part.Size *= placement.scale
		end
		part.CFrame = CFrame.new(base + Vector3.new(0, part.Size.Y / 2, 0)) * rotation
	end
	return clone
end

-- Satteldach aus zwei Keilen; die hohe Seite (+Z des Keils) liegt jeweils am First.
local function makeRoof(
	roof: DecorRules.Roof,
	surface: KitImporter.Surface,
	origin: Vector3,
	folder: Folder
)
	local ridgeAlongX = roof.sizeX >= roof.sizeZ
	local length = if ridgeAlongX then roof.sizeX else roof.sizeZ
	local depth = if ridgeAlongX then roof.sizeZ else roof.sizeX
	local center = CFrame.new(origin.X + roof.x, roof.bottom + roof.height / 2, origin.Z + roof.z)
	if not ridgeAlongX then
		center *= CFrame.Angles(0, math.rad(90), 0)
	end
	for index, turn in { 0, 180 } do
		local part = Instance.new("WedgePart")
		part.Name = ROOF_NAME .. "_" .. index
		part.Size = Vector3.new(length, roof.height, depth / 2)
		part.CFrame = center * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, 0, -depth / 4)
		part.Color = surface.color
		part.Material = surface.material
		makeInert(part, true)
		part.Parent = folder
	end
end

local function makeSlab(
	slab: DecorRules.Slab,
	surface: KitImporter.Surface,
	origin: Vector3,
	folder: Folder
)
	local part = Instance.new("Part")
	part.Name = string.format("%s_%d_%d", slab.kind, slab.column, slab.row)
	part.Size = Vector3.new(slab.sizeX, slab.thickness, slab.sizeZ)
	part.Position = Vector3.new(origin.X + slab.x, slab.top - slab.thickness / 2, origin.Z + slab.z)
	part.Color = surface.color
	part.Material = surface.material
	part.Transparency = surface.transparency
	makeInert(part, false)
	part.Parent = folder
end

-- Unsichtbarer senkrechter Zylinder auf dem Boden (die Achse eines Zylinder-Parts ist X).
local function makeCylinder(collider: DecorRules.Collider, origin: Vector3): Part
	local part = Instance.new("Part")
	part.Name = string.format("%s_%d_%d", collider.kind, collider.column, collider.row)
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.Size = Vector3.new(collider.height, collider.diameter, collider.diameter)
	part.CFrame = CFrame.new(origin.X + collider.x, collider.height / 2, origin.Z + collider.z)
		* CFrame.Angles(0, 0, math.rad(90))
	part.Transparency = 1
	part.CanCollide = true
	part.CanTouch = false
	part.CastShadow = false
	return part
end

-- Stämme: sperren Figuren, Gegner und Sichtlinien. Sie sind höher als der Startpunkt der Bodenhöhen-Strahlen
-- (CombatService, 100 Studs); ein Strahl, der in einem Stamm beginnt, übersieht ihn und trifft den Boden.
function ForestDecorator.buildTrunks(plan: DecorRules.Plan, origin: Vector3): Folder
	local folder = Instance.new("Folder")
	folder.Name = ForestDecorator.TRUNK_FOLDER_NAME
	for _, collider in plan.colliders do
		if collider.kind == "tree" then
			makeCylinder(collider, origin).Parent = folder
		end
	end
	return folder
end

-- Feste Kerne der großen Büsche in der Gruppe der Randwände (vorher EdgeWalls.setupGroups aufrufen).
function ForestDecorator.buildBushes(plan: DecorRules.Plan, origin: Vector3, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	for _, collider in plan.colliders do
		if collider.kind == "bush" then
			local part = makeCylinder(collider, origin)
			part.CollisionGroup = EdgeWalls.WALL_GROUP
			part.Parent = folder
		end
	end
	return folder
end

-- Baut Requisiten, Dächer und Platten in einen neuen, noch nicht eingehängten Ordner. origin = Versatz der Ebene
-- (X/Z). pause wird regelmäßig aufgerufen, damit der Aufrufer die Arbeit über Frames verteilen kann.
function ForestDecorator.build(
	plan: DecorRules.Plan,
	props: { [string]: Instance },
	surfaces: { [string]: KitImporter.Surface },
	origin: Vector3,
	pause: (() -> ())?
): Folder
	local folder = Instance.new("Folder")
	folder.Name = ForestDecorator.FOLDER_NAME
	for index, placement in plan.placements do
		local source = props[placement.prop]
		if source ~= nil then
			placeProp(source, placement, origin).Parent = folder
		end
		if pause ~= nil and index % PAUSE_EVERY == 0 then
			pause()
		end
	end
	for _, roof in plan.roofs do
		makeRoof(roof, surfaces[roof.style], origin, folder)
	end
	for _, slab in plan.slabs do
		makeSlab(slab, surfaces[slab.style], origin, folder)
	end
	return folder
end

return ForestDecorator

--!strict
-- ForestDecorator: setzt den Plan aus Shared.DecorRules in Instanzen um (T-0051b). Liefert dem KitImporter das
-- Aussehen je Feld und stellt die Requisiten (ReplicatedStorage.Kit.props) und Hausdächer in einen Ordner.
-- Alles hier ist reine Optik: verankert, ohne Kollision, ohne Abfragen (Raycasts übersehen es), ohne Touch.
-- Ohne ein einziges Modell in Kit.props ergibt DecorRules.plan nil, die Welt sieht dann aus wie zuvor.
-- Tests: tests/ForestDecorator.spec.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local KitImporter = require(script.Parent.KitImporter)

local KIT_FOLDER_NAME = "Kit"
local PROPS_FOLDER_NAME = "props"
local ROOF_NAME = "Roof"
local PAUSE_EVERY = 100

local ForestDecorator = {}

ForestDecorator.FOLDER_NAME = "Decor"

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
		}
	end
	-- Unsichtbare Wand unter einem Baum: nur die Durchsicht zählt.
	result[DecorRules.HIDDEN] = {
		key = DecorRules.HIDDEN,
		color = Color3.new(0, 0, 0),
		material = Enum.Material.SmoothPlastic,
		transparency = 1,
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

-- Baut Requisiten und Dächer in einen neuen, noch nicht eingehängten Ordner. origin = Versatz der Ebene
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
	return folder
end

return ForestDecorator

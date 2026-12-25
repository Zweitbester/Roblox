--!strict
-- EdgeWalls: unsichtbare Sperren nur für Figuren: Wände um den Kartenrand jeder Ebene (T-0053 Teil b), Quader über
-- den Wandkronen (buildCrowns, T-0060) und die festen Kerne der Büsche (ForestDecorator.buildBushes).
-- Sie halten nur Figuren auf: Die Sperren liegen in der Kollisionsgruppe "LayerEdge", die nicht mit "Default"
-- kollidiert, die Figuren in "Characters". Dadurch übersehen alle üblichen Raycasts und räumlichen Abfragen
-- (Gruppe "Default": Sichtlinie, Zielauswahl, Kamera, Prompts) die Wände. Sie liegen in Workspace.LayerEdges,
-- nicht in Workspace.Level (Unterordner Layer_NN, Crowns_NN, Bushes_NN). Sprung-Skills setzen die Figur per CFrame und kürzen deshalb mit EdgeWalls.distance.
-- Maße: data/balance/world.json (Shared.LayerExits, Shared.CrownRules). Tests: tests/EdgeWalls.spec.luau.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CrownRules = require(ReplicatedStorage.Shared.CrownRules)
local LayerExits = require(ReplicatedStorage.Shared.LayerExits)
local LayerWorld = require(script.Parent.LayerWorld)

local EdgeWalls = {}

EdgeWalls.FOLDER_NAME = "LayerEdges"
EdgeWalls.WALL_GROUP = "LayerEdge"
EdgeWalls.CHARACTER_GROUP = "Characters"

local CROWN_RAY_STUDS = 256 -- weiter als jeder Sprung-Skill

local crownFolders: { Instance } = {}

-- Sammelordner in Workspace (der Client nimmt genau diesen Ordner vom Mausziel aus).
function EdgeWalls.folder(): Folder
	local existing = Workspace:FindFirstChild(EdgeWalls.FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = EdgeWalls.FOLDER_NAME
	folder.Parent = Workspace
	return folder
end

-- Mehrfacher Aufruf ist unschädlich.
function EdgeWalls.setupGroups(): ()
	PhysicsService:RegisterCollisionGroup(EdgeWalls.WALL_GROUP)
	PhysicsService:RegisterCollisionGroup(EdgeWalls.CHARACTER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(EdgeWalls.WALL_GROUP, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(
		EdgeWalls.WALL_GROUP,
		EdgeWalls.CHARACTER_GROUP,
		true
	)
end

-- Alle Teile der Figur, auch später hinzukommende (Zubehör), in die Figuren-Gruppe.
function EdgeWalls.assignCharacter(avatar: Model): ()
	local function assignPart(instance: Instance)
		if instance:IsA("BasePart") then
			instance.CollisionGroup = EdgeWalls.CHARACTER_GROUP
		end
	end
	avatar.DescendantAdded:Connect(assignPart)
	for _, descendant in avatar:GetDescendants() do
		assignPart(descendant)
	end
end

local function makeWall(name: string, size: Vector3, center: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = center
	part.Transparency = 1
	part.CanCollide = true
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.CollisionGroup = EdgeWalls.WALL_GROUP
	return part
end

-- Die vier Wände einer Ebene in einem neuen, noch nicht eingehängten Ordner.
function EdgeWalls.build(map: LayerExits.Bounds, config: LayerExits.Config, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	for index, box in LayerExits.wallBoxes(map, config) do
		makeWall("EdgeWall_" .. index, box.size, box.center).Parent = folder
	end
	return folder
end

-- Sperren über den Wandkronen einer Ebene in einem neuen Ordner; origin = Versatz der Ebene.
function EdgeWalls.buildCrowns(boxes: { CrownRules.Box }, origin: Vector3, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	for _, box in boxes do
		local label = string.format("Crown_%d_%d_%dx%d", box.column, box.row, box.width, box.depth)
		makeWall(label, box.size, origin + box.center).Parent = folder
	end
	table.insert(crownFolders, folder)
	folder.Destroying:Once(function()
		local index = table.find(crownFolders, folder)
		if index ~= nil then
			table.remove(crownFolders, index)
		end
	end)
	return folder
end

-- Weg bis zur nächsten Sperre über einer Wandkrone; nil, wenn frei.
function EdgeWalls.crownDistance(position: Vector3, direction: Vector3): number?
	if #crownFolders == 0 or direction.Magnitude < 1e-6 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = crownFolders
	params.CollisionGroup = EdgeWalls.CHARACTER_GROUP
	local hit = Workspace:Raycast(position, direction.Unit * CROWN_RAY_STUDS, params)
	return if hit then hit.Distance else nil
end

-- Weg bis zum Kartenrand der Ebene, in der position liegt, oder bis zur nächsten Sperre über einer Wandkrone
-- (Sprung-Skills aus der Luft); nil ohne Ebene oder Richtung.
function EdgeWalls.distance(position: Vector3, direction: Vector3): number?
	local plan = LayerWorld.plan()
	local layer = LayerWorld.layerAt(position)
	local info = if plan and layer then plan.layers[layer] else nil
	if plan == nil or info == nil then
		return nil
	end
	local map = LayerExits.mapBounds(info.level, plan.cellSize, info.offset)
	local edge = LayerExits.edgeDistance(map, position, direction)
	local crown = EdgeWalls.crownDistance(position, direction)
	if crown ~= nil and (edge == nil or crown < edge) then
		return crown
	end
	return edge
end

return EdgeWalls

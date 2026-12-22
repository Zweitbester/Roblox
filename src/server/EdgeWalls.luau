--!strict
-- EdgeWalls: unsichtbare Wände um den Kartenrand jeder Ebene (T-0053 Teil b).
-- Sie halten nur Figuren auf: Die Wände liegen in der Kollisionsgruppe "LayerEdge", die nicht mit "Default"
-- kollidiert, die Figuren in "Characters". Dadurch übersehen alle üblichen Raycasts und räumlichen Abfragen
-- (Gruppe "Default": Sichtlinie, Zielauswahl, Kamera, Prompts) die Wände. Sie liegen in Workspace.LayerEdges,
-- nicht in Workspace.Level. Sprung-Skills setzen die Figur per CFrame und kürzen deshalb mit EdgeWalls.distance.
-- Maße: data/balance/world.json (Shared.LayerExits). Tests: tests/EdgeWalls.spec.luau.

local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerExits = require(ReplicatedStorage.Shared.LayerExits)
local LayerWorld = require(script.Parent.LayerWorld)

local EdgeWalls = {}

EdgeWalls.FOLDER_NAME = "LayerEdges"
EdgeWalls.WALL_GROUP = "LayerEdge"
EdgeWalls.CHARACTER_GROUP = "Characters"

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

-- Die vier Wände einer Ebene in einem neuen, noch nicht eingehängten Ordner.
function EdgeWalls.build(map: LayerExits.Bounds, config: LayerExits.Config, name: string): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	for index, box in LayerExits.wallBoxes(map, config) do
		local part = Instance.new("Part")
		part.Name = "EdgeWall_" .. index
		part.Anchored = true
		part.Size = box.size
		part.Position = box.center
		part.Transparency = 1
		part.CanCollide = true
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.CollisionGroup = EdgeWalls.WALL_GROUP
		part.Parent = folder
	end
	return folder
end

-- Weg bis zum Kartenrand der Ebene, in der position liegt; nil ohne Ebene oder Richtung.
function EdgeWalls.distance(position: Vector3, direction: Vector3): number?
	local plan = LayerWorld.plan()
	local layer = LayerWorld.layerAt(position)
	local info = if plan and layer then plan.layers[layer] else nil
	if plan == nil or info == nil then
		return nil
	end
	local map = LayerExits.mapBounds(info.level, plan.cellSize, info.offset)
	return LayerExits.edgeDistance(map, position, direction)
end

return EdgeWalls

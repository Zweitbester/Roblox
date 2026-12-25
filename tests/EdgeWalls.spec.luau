--!strict
-- Tests für ServerScriptService.Server.EdgeWalls: Randwände (T-0053) und Sperren über Wandkronen (T-0060) halten
-- nur Figuren auf; Sprung-Skills sehen sie über EdgeWalls.distance.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Expect = require(script.Parent.Expect)
local EdgeWalls = require(ServerScriptService.Server.EdgeWalls)
local LayerExits = require(ReplicatedStorage.Shared.LayerExits)

local tests: { [string]: () -> () } = {}

-- Weit weg von allen Ebenen.
local MAP: LayerExits.Bounds = { minX = 9000, maxX = 9032, minZ = 9000, maxZ = 9032 }

local function config(): LayerExits.Config
	local module = ReplicatedStorage.Data.balance:FindFirstChild("world") :: ModuleScript
	local loaded, err = LayerExits.readConfig(require(module) :: any)
	assert(loaded, tostring(err))
	return loaded
end

tests["Raycasts der Gruppe Default übersehen die Wand, Figuren treffen sie"] = function()
	EdgeWalls.setupGroups()
	local folder = EdgeWalls.build(MAP, config(), "TestEdges")
	folder.Parent = Workspace
	local origin = Vector3.new(9016, 3, 9016)
	local direction = Vector3.new(40, 0, 0)
	local default = Workspace:Raycast(origin, direction)
	local params = RaycastParams.new()
	params.CollisionGroup = EdgeWalls.CHARACTER_GROUP
	local character = Workspace:Raycast(origin, direction, params)
	folder:Destroy()
	Expect.isNil(default, "Default trifft nichts")
	assert(character, "Figuren-Gruppe muss die Wand treffen")
	Expect.near(character.Position.X, MAP.maxX, 0.01, "Kante")
end

tests["Figur samt Zubehör kommt in die Figuren-Gruppe"] = function()
	EdgeWalls.setupGroups()
	local avatar = Instance.new("Model")
	local root = Instance.new("Part")
	root.Parent = avatar
	EdgeWalls.assignCharacter(avatar)
	Expect.equal(root.CollisionGroup, EdgeWalls.CHARACTER_GROUP, "vorhandenes Teil")
	avatar:Destroy()
end

-- Ein Quader 8 x 48 x 8 über einer Wand (12 hoch) abseits aller Ebenen.
local function oneCrown(): Folder
	EdgeWalls.setupGroups()
	local folder = EdgeWalls.buildCrowns({
		{
			column = 1,
			row = 1,
			width = 1,
			depth = 1,
			center = Vector3.new(0, 36, 0),
			size = Vector3.new(8, 48, 8),
		},
	}, Vector3.new(9100, 0, 9100), "TestCrowns")
	folder.Parent = Workspace
	return folder
end

tests["Wandkrone: hält Figuren auf, Kampf-Strahlen nicht"] = function()
	local folder = oneCrown()
	local origin = Vector3.new(9080, 16, 9100)
	local direction = Vector3.new(40, 0, 0)
	local default = Workspace:Raycast(origin, direction)
	local params = RaycastParams.new()
	params.CollisionGroup = EdgeWalls.CHARACTER_GROUP
	local character = Workspace:Raycast(origin, direction, params)
	local below = Workspace:Raycast(Vector3.new(9080, 11, 9100), direction, params)
	folder:Destroy()
	Expect.isNil(default, "Gruppe Default trifft nichts")
	assert(character, "Figuren müssen die Sperre treffen")
	Expect.near(character.Position.X, 9096, 0.01, "Wandkante")
	Expect.isNil(below, "unterhalb der Wandkrone keine Sperre")
end

tests["Sprung-Skills: crownDistance misst bis zur Sperre, nach dem Abbau nicht mehr"] = function()
	local folder = oneCrown()
	local origin = Vector3.new(9080, 16, 9100)
	local ahead = EdgeWalls.crownDistance(origin, Vector3.new(1, 0, 0))
	local away = EdgeWalls.crownDistance(origin, Vector3.new(-1, 0, 0))
	folder:Destroy()
	Expect.near(ahead :: number, 16, 0.01, "Weg bis zur Sperre")
	Expect.isNil(away, "andere Richtung frei")
	Expect.isNil(EdgeWalls.crownDistance(origin, Vector3.new(1, 0, 0)), "Sperre abgebaut")
end

return tests

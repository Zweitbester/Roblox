--!strict
-- Tests für ServerScriptService.Server.EdgeWalls: Die Randwände halten nur Figuren auf (T-0053).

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

return tests

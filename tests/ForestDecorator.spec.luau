--!strict
-- Tests für ServerScriptService.Server.ForestDecorator (T-0051b): Requisiten ohne Kollision und Abfragen;
-- Stämme sperren nur sich selbst, Büsche nur Figuren (T-0060). Modelle sind selbst erzeugte Parts; die Welt steht weit abseits.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Expect = require(script.Parent.Expect)
local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local EdgeWalls = require(ServerScriptService.Server.EdgeWalls)
local ForestDecorator = require(ServerScriptService.Server.ForestDecorator)
local KitImporter = require(ServerScriptService.Server.KitImporter)

local tests: { [string]: () -> () } = {}

-- Weit weg von allen Ebenen.
local ORIGIN = Vector3.new(0, 0, 40000)

-- Ein einzelner Baum in der Mitte; Raster 9 x 7, Feld 5/4 liegt auf dem Versatz.
local SMALL_LEVEL = table.concat({
	"#########",
	"#P......#",
	"#.......#",
	"#...#...#",
	"#.......#",
	"#.......#",
	"#########",
}, "\n")

local data = ReplicatedStorage.Data

local function realConfig(): DecorRules.Config
	local config, err = DecorRules.readConfig(require(data.world.layerDecor) :: any)
	assert(config, tostring(err))
	return config
end

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

-- Modelle wie die echten Bäume und Steine: MIT Kollision und Abfragen, Pivot an der Unterkante.
local function fakeProps(config: DecorRules.Config): Folder
	local folder = Instance.new("Folder")
	for name in config.props do
		local part = Instance.new("Part")
		part.Name = name
		part.Size = Vector3.new(6, 8, 6)
		part.PivotOffset = CFrame.new(0, -4, 0)
		part.CanCollide = true
		part.CanQuery = true
		part.Parent = folder
	end
	return folder
end

type Built = {
	level: LevelParser.Level,
	plan: DecorRules.Plan,
	folder: Folder,
	decor: Folder,
	trunks: Folder,
	bushes: Folder,
}

local function build(text: string, levelName: string): Built
	local config = realConfig()
	local surfaces = ForestDecorator.surfaces(config)
	assert(surfaces, "Stile")
	local world, worldError = KitMapping.readConfig(require(data.balance.world) :: any)
	assert(world, tostring(worldError))
	local props = fakeProps(config)
	local byName = ForestDecorator.props(props)
	local level = parseOk(text)
	local plan = DecorRules.plan(level, config, {
		layer = 1,
		levelName = levelName,
		cellSize = world.cellSize,
		wallHeight = world.wallHeight,
		stepHeight = world.stepHeight,
		waterSurfaceDrop = world.waterSurfaceDrop,
		treeColliderHeight = world.treeColliderHeight,
		mergeMaxCells = world.mergeMaxCells,
		arrivalDistanceCells = 3,
		reserved = {},
		available = ForestDecorator.available(byName),
	})
	assert(plan, "kein Plan")
	local folder = KitImporter.build(level, world, {}, "DekoTest", {
		merge = true,
		origin = ORIGIN,
		surfaces = ForestDecorator.surfaceFunction(plan, surfaces),
		omit = ForestDecorator.omitFunction(plan),
	})
	local decor = ForestDecorator.build(plan, byName, surfaces, ORIGIN, nil)
	decor.Parent = folder
	local trunks = ForestDecorator.buildTrunks(plan, ORIGIN)
	trunks.Parent = folder
	EdgeWalls.setupGroups()
	local bushes = ForestDecorator.buildBushes(plan, ORIGIN, "Bushes")
	bushes.Parent = folder
	props:Destroy()
	return {
		level = level,
		plan = plan,
		folder = folder,
		decor = decor,
		trunks = trunks,
		bushes = bushes,
	}
end

local function dataText(name: string): string
	local source = data.levels:FindFirstChild(name)
	assert(source and source:IsA("StringValue"), "Datei data/levels/" .. name .. ".txt fehlt")
	return source.Value
end

-- Hängt die gebaute Welt kurz in Workspace ein und räumt auch bei Fehlschlag auf.
local function inWorld(built: Built, check: (params: RaycastParams) -> ())
	built.folder.Parent = Workspace
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { built.folder }
	local ok, err = pcall(check, params)
	built.folder:Destroy()
	if not ok then
		error(err, 0)
	end
end

tests["die Requisiten liegen unter Kit.props und heißen wie in den Daten"] = function()
	local props = ForestDecorator.props()
	for name in realConfig().props do
		Expect.truthy(props[name] ~= nil, "Modell fehlt: " .. name)
	end
end

tests["Requisiten, Dächer und Platten: verankert, ohne Kollision, Abfragen und Touch"] = function()
	local built = build(dataText("wald01_lindenrast"), "wald01_lindenrast")
	local config = realConfig()
	local parts = built.decor:GetChildren()
	Expect.equal(#parts, built.plan.instances, "eine Instanz je Platzierung, Dachteil und Platte")
	Expect.truthy(#built.plan.roofs > 0, "Häuser haben Dächer")
	local roofParts, slabParts = 0, 0
	for _, instance in parts do
		assert(instance:IsA("BasePart"), instance.Name .. " ist kein Part")
		Expect.equal(instance.Anchored, true, instance.Name .. " verankert")
		Expect.equal(instance.CanCollide, false, instance.Name .. " ohne Kollision")
		Expect.equal(instance.CanQuery, false, instance.Name .. " ohne Abfragen")
		Expect.equal(instance.CanTouch, false, instance.Name .. " ohne Touch")
		if instance:IsA("WedgePart") then
			roofParts += 1
		elseif
			string.match(instance.Name, "^blockTop_") or string.match(instance.Name, "^shore_")
		then
			slabParts += 1
		else
			local prop = string.match(instance.Name, "^(.-)_%d+_%d+$")
			assert(prop, "Name ohne Feld: " .. instance.Name)
			if not config.props[prop].castShadow then
				Expect.equal(instance.CastShadow, false, instance.Name .. " wirft keinen Schatten")
			end
		end
	end
	Expect.equal(roofParts, #built.plan.roofs * 2, "zwei Keile je Dach")
	Expect.equal(slabParts, #built.plan.slabs, "eine Platte je Eintrag")
	Expect.truthy(slabParts > 0, "der Hügel in Ebene 1 hat Tritte")
	built.folder:Destroy()
end

tests["ein freistehender Baum sperrt nur am Stamm, daneben ist der Weg frei"] = function()
	local built = build(SMALL_LEVEL, "wald01_lindenrast")
	Expect.isNil(built.folder:FindFirstChild("Wall_5_4"), "keine Wand unter dem Baum")
	Expect.equal(#built.trunks:GetChildren(), 1, "ein Stamm")
	local trunk = built.trunks:GetChildren()[1]
	assert(trunk:IsA("Part"), "Stamm ist kein Part")
	Expect.equal(trunk.Name, "tree_5_4", "Name")
	Expect.equal(trunk.Transparency, 1, "unsichtbar")
	Expect.equal(trunk.CanCollide, true, "sperrt")
	Expect.equal(trunk.CanQuery, true, "sperrt die Sichtlinie")

	inWorld(built, function(params)
		local center = trunk.Position
		local across = Workspace:Raycast(
			Vector3.new(center.X - 16, 4, center.Z),
			Vector3.new(32, 0, 0),
			params
		)
		assert(across, "Sichtlinie durch den Stamm")
		Expect.equal(across.Instance, trunk, "der Strahl trifft den Stamm")
		Expect.near(across.Position.X, center.X - trunk.Size.Y / 2, 0.05, "an der Rinde")

		-- Noch im selben Feld, aber neben dem Stamm.
		local beside = trunk.Size.Y / 2 + 0.3
		local free = Workspace:Raycast(
			Vector3.new(center.X - 16, 4, center.Z + beside),
			Vector3.new(32, 0, 0),
			params
		)
		Expect.isNil(free, "neben dem Stamm frei")

		-- Bodenhöhe wie in CombatService: Der Strahl beginnt im Stamm und trifft den Boden darunter.
		local down =
			Workspace:Raycast(Vector3.new(center.X, 100, center.Z), Vector3.new(0, -300, 0), params)
		assert(down, "kein Boden")
		Expect.near(down.Position.Y, 0, 0.01, "Bodenhöhe statt Baumkrone")
	end)
end

tests["Büsche halten nur Figuren auf"] = function()
	local built = build(dataText("wald01_lindenrast"), "wald01_lindenrast")
	local parts = built.bushes:GetChildren()
	Expect.truthy(#parts > 0, "Ebene 1 hat Büsche")
	inWorld(built, function(params)
		for _, part in parts do
			assert(part:IsA("Part"), part.Name .. " ist kein Part")
			Expect.equal(part.CollisionGroup, EdgeWalls.WALL_GROUP, part.Name)
			Expect.equal(part.CanCollide, true, part.Name .. " sperrt")
		end
		local bush = parts[1] :: Part
		local from = Vector3.new(bush.Position.X, bush.Size.X + 0.5, bush.Position.Z)
		local hit = Workspace:Raycast(from, Vector3.new(0, -1, 0), params)
		Expect.isNil(hit, "Kampf-Strahlen übersehen den Busch")
		params.CollisionGroup = EdgeWalls.CHARACTER_GROUP
		hit = Workspace:Raycast(from, Vector3.new(0, -1, 0), params)
		assert(hit, "Figuren treffen den Busch")
		Expect.equal(hit.Instance, bush, "Buschkern")
	end)
end

tests["kein Strahl trifft eine Requisite"] = function()
	local built = build(dataText("wald08_hexenhain"), "wald08_hexenhain")
	local decor = built.decor
	inWorld(built, function(params)
		for _, placement in built.plan.placements do
			local from = ORIGIN + Vector3.new(placement.x, 100, placement.z)
			local hit = Workspace:Raycast(from, Vector3.new(0, -200, 0), params)
			if hit then
				Expect.truthy(
					not hit.Instance:IsDescendantOf(decor),
					"Requisite getroffen: " .. hit.Instance.Name
				)
			end
		end
	end)
end

return tests

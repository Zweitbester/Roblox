--!strict
-- Tests für ServerScriptService.Server.ForestDecorator (T-0051b): Requisiten ohne Kollision und Abfragen,
-- Raycasts des Kampfs unverändert. Modelle sind selbst erzeugte Parts; die Welt steht weit abseits.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Expect = require(script.Parent.Expect)
local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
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
		arrivalDistanceCells = 3,
		reserved = {},
		available = ForestDecorator.available(byName),
	})
	assert(plan, "kein Plan")
	local folder = KitImporter.build(level, world, {}, "DekoTest", {
		merge = true,
		origin = ORIGIN,
		surfaces = ForestDecorator.surfaceFunction(plan, surfaces),
	})
	local decor = ForestDecorator.build(plan, byName, surfaces, ORIGIN, nil)
	decor.Parent = folder
	props:Destroy()
	return { level = level, plan = plan, folder = folder, decor = decor }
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

tests["Requisiten und Dächer: verankert, ohne Kollision, Abfragen und Touch"] = function()
	local built = build(dataText("wald01_lindenrast"), "wald01_lindenrast")
	local config = realConfig()
	local parts = built.decor:GetChildren()
	Expect.equal(#parts, built.plan.instances, "eine Instanz je Platzierung und Dachteil")
	Expect.truthy(#built.plan.roofs > 0, "Häuser haben Dächer")
	local roofParts = 0
	for _, instance in parts do
		assert(instance:IsA("BasePart"), instance.Name .. " ist kein Part")
		Expect.equal(instance.Anchored, true, instance.Name .. " verankert")
		Expect.equal(instance.CanCollide, false, instance.Name .. " ohne Kollision")
		Expect.equal(instance.CanQuery, false, instance.Name .. " ohne Abfragen")
		Expect.equal(instance.CanTouch, false, instance.Name .. " ohne Touch")
		if instance:IsA("WedgePart") then
			roofParts += 1
		else
			local prop = string.match(instance.Name, "^(.-)_%d+_%d+$")
			assert(prop, "Name ohne Feld: " .. instance.Name)
			if not config.props[prop].castShadow then
				Expect.equal(instance.CastShadow, false, instance.Name .. " wirft keinen Schatten")
			end
		end
	end
	Expect.equal(roofParts, #built.plan.roofs * 2, "zwei Keile je Dach")
	built.folder:Destroy()
end

tests["ein Baumfeld sperrt wie vorher: unsichtbare Wand, Baum darauf"] = function()
	local built = build(SMALL_LEVEL, "wald01_lindenrast")
	local wall = built.folder:FindFirstChild("Wall_5_4")
	assert(wall and wall:IsA("BasePart"), "Wand unter dem Baum fehlt")
	Expect.equal(wall.Transparency, 1, "unsichtbar")
	Expect.equal(wall.CanCollide, true, "sperrt")
	Expect.equal(wall.CanQuery, true, "Sichtlinie bleibt versperrt")
	local found = false
	for _, placement in built.plan.placements do
		if placement.category == "tree" and placement.column == 5 and placement.row == 4 then
			found = true
		end
	end
	Expect.truthy(found, "Baum auf dem Feld")

	inWorld(built, function(params)
		local down =
			Workspace:Raycast(ORIGIN + Vector3.new(0, 100, 0), Vector3.new(0, -200, 0), params)
		assert(down, "kein Treffer von oben")
		Expect.equal(down.Instance.Name, "Wall_5_4", "der Strahl trifft die Wand, nicht den Baum")
		local across =
			Workspace:Raycast(ORIGIN + Vector3.new(-16, 4, 0), Vector3.new(32, 0, 0), params)
		assert(across, "Sichtlinie durch das Baumfeld")
		Expect.near(across.Position.X, -4, 0.01, "Treffer an der Feldkante")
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

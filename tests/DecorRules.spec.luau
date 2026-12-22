--!strict
-- Tests für Shared.DecorRules (Wald-Dekoration, T-0051b): Determinismus, Sperrfelder, Budget und
-- unveränderte Kollision. Modelle werden hier nur als vorhanden gemeldet, gebaut wird keines.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LayerArrival = require(ReplicatedStorage.Shared.LayerArrival)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local ForestDecorator = require(ServerScriptService.Server.ForestDecorator)
local KitImporter = require(ServerScriptService.Server.KitImporter)

local tests: { [string]: () -> () } = {}

-- Vorgaben aus T-0051: zusätzliche Instanzen je Ebene und Instanzen der ganzen Welt.
local ADDED_PER_LAYER = 1500
local WORLD_INSTANCES = 20000
local FOREST_LAYERS = 10

local data = ReplicatedStorage.Data

local function realConfig(): DecorRules.Config
	local config, err = DecorRules.readConfig(require(data.world.layerDecor) :: any)
	assert(config, tostring(err))
	return config
end

local function worldConfig(): KitMapping.Config
	local config, err = KitMapping.readConfig(require(data.balance.world) :: any)
	assert(config, tostring(err))
	return config
end

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

local function dataLevel(name: string): LevelParser.Level
	local source = data.levels:FindFirstChild(name)
	assert(source and source:IsA("StringValue"), "Datei data/levels/" .. name .. ".txt fehlt")
	return parseOk(source.Value)
end

local function forestLayers(): { { layer: number, level: string } }
	local layers: any = require(data.world.layers) :: any
	return layers.layers
end

local function reserved(layer: number): { { column: number, row: number } }
	local npcs: any = require(data.world.layerNpcs) :: any
	local spots: { { column: number, row: number } } = {}
	local entry = npcs.layers[tostring(layer)]
	if entry then
		for _, list in { entry.vendors or {}, entry.stations or {} } do
			for _, spot in list do
				table.insert(spots, { column = spot.column, row = spot.row })
			end
		end
	end
	return spots
end

local function allProps(config: DecorRules.Config): { [string]: boolean }
	local available: { [string]: boolean } = {}
	for name in config.props do
		available[name] = true
	end
	return available
end

local function contextFor(
	layer: number,
	levelName: string,
	available: { [string]: boolean }
): DecorRules.Context
	local world = worldConfig()
	local raw: any = require(data.balance.world) :: any
	return {
		layer = layer,
		levelName = levelName,
		cellSize = world.cellSize,
		wallHeight = world.wallHeight,
		arrivalDistanceCells = raw.arrivalDistanceCells,
		reserved = reserved(layer),
		available = available,
	}
end

local function planFor(layer: number, levelName: string): (LevelParser.Level, DecorRules.Plan)
	local config = realConfig()
	local level = dataLevel(levelName)
	local plan = DecorRules.plan(level, config, contextFor(layer, levelName, allProps(config)))
	assert(plan, "kein Plan für " .. levelName)
	return level, plan
end

local function cellsByIndex(level: LevelParser.Level): { [number]: LevelParser.Cell }
	local result: { [number]: LevelParser.Cell } = {}
	for _, cell in level.cells do
		result[DecorRules.indexOf(level.width, cell.column, cell.row)] = cell
	end
	return result
end

tests["Startwert: gleich für gleiche Eingaben, verschieden je Ebene und Feld"] = function()
	local value = DecorRules.hash(3, 10, 20, 1)
	Expect.equal(DecorRules.hash(3, 10, 20, 1), value, "wiederholbar")
	Expect.truthy(value >= 0 and value < 1, "in [0, 1)")
	Expect.truthy(DecorRules.hash(4, 10, 20, 1) ~= value, "andere Ebene")
	Expect.truthy(DecorRules.hash(3, 11, 20, 1) ~= value, "andere Spalte")
	Expect.truthy(DecorRules.hash(3, 10, 21, 1) ~= value, "andere Reihe")
	Expect.truthy(DecorRules.hash(3, 10, 20, 2) ~= value, "anderer Zweck")

	-- Grob gleichmäßig: Ein Anteil von einem Viertel trifft etwa jedes vierte Feld.
	local hits = 0
	for row = 1, 64 do
		for column = 1, 64 do
			if DecorRules.hash(1, column, row, 7) < 0.25 then
				hits += 1
			end
		end
	end
	Expect.near(hits / 4096, 0.25, 0.03, "Anteil")
end

tests["Daten: gültig, je Wald-Ebene ein Eintrag, die Testwelt ohne"] = function()
	local config = realConfig()
	for _, entry in forestLayers() do
		Expect.truthy(config.levels[entry.level] ~= nil, "Eintrag für " .. entry.level)
	end
	Expect.isNil(config.levels.testwelt, "Testwelt bleibt unverändert")
	local surfaces, err = ForestDecorator.surfaces(config)
	Expect.truthy(surfaces ~= nil, "alle Materialien gibt es: " .. tostring(err))

	local broken, message = DecorRules.readConfig({ props = {}, styles = {} })
	Expect.isNil(broken, "unvollständige Daten")
	Expect.contains(message, "layerDecor.json", "Meldung nennt die Datei")
end

tests["ohne Modelle oder ohne Eintrag entsteht kein Plan"] = function()
	local config = realConfig()
	local level = dataLevel("wald01_lindenrast")
	Expect.isNil(
		DecorRules.plan(level, config, contextFor(1, "wald01_lindenrast", {})),
		"keine Modelle"
	)
	Expect.isNil(
		DecorRules.plan(dataLevel("testwelt"), config, contextFor(1, "testwelt", allProps(config))),
		"Testwelt"
	)
end

tests["gleiche Eingaben ergeben in jeder Wald-Ebene denselben Plan"] = function()
	for _, entry in forestLayers() do
		local _, first = planFor(entry.layer, entry.level)
		local _, second = planFor(entry.layer, entry.level)
		Expect.deepEqual(second, first, entry.level)
		Expect.truthy(first.instances > 0, entry.level .. " hat Dekoration")
	end
end

tests["unsichtbar ist nur eine Wand mit Baum auf ihrem Feld"] = function()
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local trees: { [number]: boolean } = {}
		for _, placement in plan.placements do
			if placement.category == "tree" then
				trees[DecorRules.indexOf(level.width, placement.column, placement.row)] = true
				Expect.equal(placement.bottom, 0, "Baum steht auf dem Boden")
			end
		end
		local cells = cellsByIndex(level)
		for index, style in plan.structureStyles do
			if style == DecorRules.HIDDEN then
				Expect.equal(cells[index].kind, "wall", entry.level .. ": nur Wände")
				Expect.truthy(trees[index], entry.level .. ": Baum auf unsichtbarer Wand")
			else
				Expect.truthy(not trees[index], entry.level .. ": kein Baum in sichtbarer Wand")
			end
		end
		for _, cell in level.cells do
			if cell.kind == "wall" or cell.kind == "block" then
				local index = DecorRules.indexOf(level.width, cell.column, cell.row)
				Expect.truthy(
					plan.structureStyles[index],
					entry.level .. ": jede Wand hat einen Stil"
				)
			end
		end
	end
end

tests["ohne Baum-Modelle bleibt jede Wand sichtbar"] = function()
	local config = realConfig()
	local level = dataLevel("wald06_nachtforst")
	local plan = DecorRules.plan(
		level,
		config,
		contextFor(6, "wald06_nachtforst", { Bush1 = true, GrassTuft = true })
	)
	assert(plan, "kein Plan")
	for _, style in plan.structureStyles do
		Expect.truthy(style ~= DecorRules.HIDDEN, "keine unsichtbare Wand")
	end
	for _, placement in plan.placements do
		Expect.truthy(
			placement.prop == "Bush1" or placement.prop == "GrassTuft",
			"nur vorhandene Modelle: " .. placement.prop
		)
	end
end

tests["Bodendeko: nur freier Boden, nie nahe an Spielpunkten, Ankunft, Händlern oder Arena"] = function()
	local config = realConfig()
	local raw: any = require(data.balance.world) :: any
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local cells = cellsByIndex(level)

		local forbidden: { { column: number, row: number, radius: number } } = {}
		for _, cell in level.cells do
			local radius = config.keepOut[cell.kind]
			if radius then
				table.insert(forbidden, { column = cell.column, row = cell.row, radius = radius })
			end
		end
		for _, destination in { "start", "returnPoint", "exitDown", "exitUp" } do
			local spot = LayerArrival.find(level, destination :: any, raw.arrivalDistanceCells)
			if spot then
				table.insert(
					forbidden,
					{ column = spot.column, row = spot.row, radius = config.keepOut.arrival }
				)
			end
		end
		for _, spot in reserved(entry.layer) do
			table.insert(
				forbidden,
				{ column = spot.column, row = spot.row, radius = config.keepOut.npc }
			)
		end

		local floorCount = 0
		for _, placement in plan.placements do
			if placement.category ~= "floor" then
				continue
			end
			floorCount += 1
			local label = string.format(
				"%s: %s bei %d/%d",
				entry.level,
				placement.prop,
				placement.column,
				placement.row
			)
			local cell = cells[DecorRules.indexOf(level.width, placement.column, placement.row)]
			Expect.equal(cell.kind, "floor", label)
			for _, spot in forbidden do
				local distance = math.max(
					math.abs(spot.column - placement.column),
					math.abs(spot.row - placement.row)
				)
				Expect.truthy(distance > spot.radius, label .. " zu nah an einem Spielpunkt")
			end
			-- Die Requisite ragt nicht über ihr Feld hinaus (Mitte).
			local world = worldConfig()
			local centerX = (placement.column - (level.width + 1) / 2) * world.cellSize
			local centerZ = (placement.row - (level.height + 1) / 2) * world.cellSize
			Expect.truthy(math.abs(placement.x - centerX) <= world.cellSize / 2, label .. " X")
			Expect.truthy(math.abs(placement.z - centerZ) <= world.cellSize / 2, label .. " Z")
		end
		Expect.truthy(floorCount > 0, entry.level .. " hat Bodendeko")
		Expect.truthy(floorCount <= config.maxFloorDecor, entry.level .. ": Obergrenze Bodendeko")
	end
end

tests["große Stücke stehen nie in einem schmalen Gang"] = function()
	-- Drei lange Gänge: Reihen 2 bis 3 und 5 bis 6 sind zwei Felder breit, Reihen 8 bis 10 drei.
	local wall = string.rep("#", 64)
	local lane = "#" .. string.rep(".", 62) .. "#"
	local level = parseOk(table.concat({
		wall,
		"#P" .. string.rep(".", 61) .. "#",
		lane,
		wall,
		lane,
		lane,
		wall,
		lane,
		lane,
		lane,
		wall,
	}, "\n"))
	local config = realConfig()
	local plan =
		DecorRules.plan(level, config, contextFor(5, "wald05_dornenhecken", { Stump = true }))
	assert(plan, "kein Plan")
	local wide = 0
	for _, placement in plan.placements do
		if placement.category == "floor" then
			Expect.truthy(placement.row >= 8, "Stumpf in Reihe " .. placement.row)
			Expect.truthy(placement.row ~= 9, "nicht in der Mitte des Gangs")
			wide += 1
		end
	end
	Expect.truthy(wide > 0, "Gegenprobe: im breiten Gang steht einer")
end

tests["Budget: jede Wald-Ebene höchstens 1500 zusätzlich, die Welt höchstens 20000"] = function()
	local config = realConfig()
	local surfaces = ForestDecorator.surfaces(config)
	assert(surfaces, "Stile")
	local world = worldConfig()
	local total = 0
	local layers = forestLayers()
	Expect.equal(#layers, FOREST_LAYERS, "Ebenen")
	for _, entry in layers do
		local level, plan = planFor(entry.layer, entry.level)
		Expect.truthy(plan.instances <= config.maxInstances, entry.level .. ": Obergrenze")
		local folder, stats = KitImporter.build(
			level,
			world,
			KitImporter.defaultRoots(),
			"BudgetTest",
			{ merge = true, surfaces = ForestDecorator.surfaceFunction(plan, surfaces) }
		)
		local added = plan.instances + 1 + stats.surfaceSplits
		Expect.truthy(
			added <= ADDED_PER_LAYER,
			string.format("%s: %d zusätzliche Instanzen", entry.level, added)
		)
		total += #folder:GetDescendants() + 1 + plan.instances + 1
		folder:Destroy()
	end
	Expect.truthy(total <= WORLD_INSTANCES, string.format("Welt: %d Instanzen", total))
end

type Solid = {
	height: number,
	bottom: number,
	collide: boolean,
	query: boolean,
	touch: boolean,
}

-- Je Feld und Bauteilart, was dort fest steht (unabhängig davon, wie zusammengefasst wurde).
local function solids(
	folder: Folder,
	level: LevelParser.Level,
	cellSize: number
): { [string]: Solid }
	local result: { [string]: Solid } = {}
	for _, instance in folder:GetChildren() do
		if not instance:IsA("BasePart") then
			continue
		end
		local prefix = string.match(instance.Name, "^(%a+)_")
		local columns = math.round(instance.Size.X / cellSize)
		local rows = math.round(instance.Size.Z / cellSize)
		if prefix == nil or columns < 1 or rows < 1 then
			continue
		end
		local firstColumn = math.round(
			(instance.Position.X - instance.Size.X / 2) / cellSize + (level.width + 1) / 2 + 0.5
		)
		local firstRow = math.round(
			(instance.Position.Z - instance.Size.Z / 2) / cellSize + (level.height + 1) / 2 + 0.5
		)
		for row = firstRow, firstRow + rows - 1 do
			for column = firstColumn, firstColumn + columns - 1 do
				result[string.format("%s_%d_%d", prefix, column, row)] = {
					height = instance.Size.Y,
					bottom = instance.Position.Y - instance.Size.Y / 2,
					collide = instance.CanCollide,
					query = instance.CanQuery,
					touch = instance.CanTouch,
				}
			end
		end
	end
	return result
end

tests["Kollision unverändert: gleiche Felder, Höhen und Abfragen mit und ohne Dekoration"] = function()
	local config = realConfig()
	local surfaces = ForestDecorator.surfaces(config)
	assert(surfaces, "Stile")
	local world = worldConfig()
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local plain = KitImporter.build(level, world, {}, "Ohne", { merge = true })
		local styled, stats = KitImporter.build(
			level,
			world,
			{},
			"Mit",
			{ merge = true, surfaces = ForestDecorator.surfaceFunction(plan, surfaces) }
		)
		Expect.equal(
			#styled:GetChildren() - #plain:GetChildren(),
			stats.surfaceSplits,
			entry.level .. ": nur die Aufteilung ändert die Anzahl"
		)
		Expect.deepEqual(
			solids(styled, level, world.cellSize),
			solids(plain, level, world.cellSize),
			entry.level
		)
		plain:Destroy()
		styled:Destroy()
	end
end

tests["Boss-Arena: Markierung unsichtbar, Bereich unverändert, darunter eigener erdiger Boden"] = function()
	local config = realConfig()
	local surfaces = ForestDecorator.surfaces(config)
	assert(surfaces, "Stile")
	local level, plan = planFor(10, "wald10_eichenthron")
	local world = worldConfig()
	local plain = KitImporter.build(level, world, {}, "Ohne", { merge = true })
	local styled = KitImporter.build(
		level,
		world,
		{},
		"Mit",
		{ merge = true, surfaces = ForestDecorator.surfaceFunction(plan, surfaces) }
	)

	local count = 0
	for _, before in plain:GetChildren() do
		if not CollectionService:HasTag(before, "BossArena") then
			continue
		end
		count += 1
		assert(before:IsA("BasePart"), before.Name .. " ist kein Part")
		local after = styled:FindFirstChild(before.Name)
		assert(after and after:IsA("BasePart"), "Arena-Teil fehlt: " .. before.Name)
		Expect.truthy(CollectionService:HasTag(after, "BossArena"), "Tag für den BossService")
		Expect.truthy(before.Transparency < 1, "ohne Dekoration sichtbar wie bisher")
		Expect.equal(after.Transparency, 1, "unsichtbar")
		Expect.equal(after.Size, before.Size, "Größe")
		Expect.equal(after.Position, before.Position, "Lage")
		Expect.equal(after.CanCollide, before.CanCollide, "Kollision")
		Expect.equal(after.CanQuery, before.CanQuery, "Abfragen")
		Expect.equal(after.CanTouch, before.CanTouch, "Touch")
	end
	Expect.truthy(count > 0, "Arena gebaut")

	local arenaStyle = config.levels.wald10_eichenthron.arenaFloor
	assert(arenaStyle, "arenaFloor fehlt")
	for _, cell in level.cells do
		local style = plan.floorStyles[DecorRules.indexOf(level.width, cell.column, cell.row)]
		if cell.kind == "bossArena" then
			Expect.equal(style, arenaStyle, "Arenaboden")
		elseif cell.kind == "floor" then
			Expect.truthy(style ~= arenaStyle, "übriger Boden anders")
		end
	end
	-- Erdton: weder Rot (Angriffswarnung) noch Violett (Boss-Farbe).
	local color = surfaces[arenaStyle].color
	Expect.truthy(color.R > color.G and color.G > color.B, "braun")
	Expect.truthy(color.G > color.R * 0.7, "nicht rot")
	plain:Destroy()
	styled:Destroy()
end

return tests

--!strict
-- Tests für Shared.DecorRules (Wald-Dekoration, T-0051b): Determinismus, Sperrfelder, Budget, Kollision an
-- Bäumen und Büschen, Tritte und Ufer (T-0060). Modelle werden hier nur als vorhanden gemeldet, gebaut wird keines.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local CrownRules = require(ReplicatedStorage.Shared.CrownRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LayerArrival = require(ReplicatedStorage.Shared.LayerArrival)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local ForestDecorator = require(ServerScriptService.Server.ForestDecorator)
local KitImporter = require(ServerScriptService.Server.KitImporter)

local tests: { [string]: () -> () } = {}

-- Vorgaben aus T-0051: zusätzliche Instanzen je Ebene (ohne Kollisionskörper) und Instanzen der ganzen Welt.
local ADDED_PER_LAYER = 1500
local WORLD_INSTANCES = 20000
local FOREST_LAYERS = 10
local LAYER_INSTANCES = 5000 -- design/art-style.md, Abschnitt 8
local JUMP_STUDS = 7.2 -- Standardsprung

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
		stepHeight = world.stepHeight,
		waterSurfaceDrop = world.waterSurfaceDrop,
		treeColliderHeight = world.treeColliderHeight,
		mergeMaxCells = world.mergeMaxCells,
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

tests["ohne Wand ist nur ein Wandfeld, auf dem ein Baum steht"] = function()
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
				Expect.truthy(trees[index], entry.level .. ": Baum auf Feld ohne Wand")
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
		Expect.truthy(style ~= DecorRules.HIDDEN, "keine Wand entfällt")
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
		local folder, stats =
			KitImporter.build(level, world, KitImporter.defaultRoots(), "BudgetTest", {
				merge = true,
				surfaces = ForestDecorator.surfaceFunction(plan, surfaces),
				omit = ForestDecorator.omitFunction(plan),
			})
		local added = plan.instances + 1 + stats.surfaceSplits
		Expect.truthy(
			added <= ADDED_PER_LAYER,
			string.format("%s: %d zusätzliche Instanzen", entry.level, added)
		)
		local crowns = CrownRules.boxes(level, world, function(cell: LevelParser.Cell): boolean
			return DecorRules.styleFor(plan, cell, "Wall") == DecorRules.HIDDEN
		end)
		-- Ordner: Ebene, Deko, Stämme, Büsche, Wandkronen.
		local whole = #folder:GetDescendants() + plan.instances + #plan.colliders + #crowns + 5
		Expect.truthy(
			whole <= LAYER_INSTANCES,
			string.format("%s: %d Instanzen", entry.level, whole)
		)
		total += whole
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

tests["Kollision: mit Dekoration fehlen nur die Wände unter Bäumen, alles andere bleibt gleich"] = function()
	local config = realConfig()
	local surfaces = ForestDecorator.surfaces(config)
	assert(surfaces, "Stile")
	local world = worldConfig()
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local plain = KitImporter.build(level, world, {}, "Ohne", { merge = true })
		local styled = KitImporter.build(level, world, {}, "Mit", {
			merge = true,
			surfaces = ForestDecorator.surfaceFunction(plan, surfaces),
			omit = ForestDecorator.omitFunction(plan),
		})
		local expected = solids(plain, level, world.cellSize)
		for _, collider in plan.colliders do
			if collider.kind == "tree" then
				local key = string.format("Wall_%d_%d", collider.column, collider.row)
				Expect.truthy(expected[key], entry.level .. ": Stamm auf einem Wandfeld")
				expected[key] = nil
			end
		end
		Expect.deepEqual(solids(styled, level, world.cellSize), expected, entry.level)
		plain:Destroy()
		styled:Destroy()
	end
end

-- Baumfelder (Zeichen "t") und das übrige Level aus einer Skizze.
local function sketch(rows: { string }): (LevelParser.Level, { LevelParser.Cell })
	local trees: { LevelParser.Cell } = {}
	local level = parseOk((string.gsub(table.concat(rows, "\n"), "t", "#")))
	for _, cell in level.cells do
		if string.sub(rows[cell.row], cell.column, cell.column) == "t" then
			table.insert(trees, cell)
		end
	end
	return level, trees
end

local function countOpen(rows: { string }): (number, number)
	local level, trees = sketch(rows)
	local count = 0
	for _ in DecorRules.openTrees(level, trees) do
		count += 1
	end
	return count, #trees
end

tests["Bäume öffnen, wenn man direkt außen herum kommt"] = function()
	local open, all = countOpen({
		"########",
		"#P.....#",
		"#..t...#",
		"#...tt.#",
		"#......#",
		"########",
	})
	Expect.equal(open, all, "freie Gruppe, auch über Eck")
	open, all = countOpen({
		"########",
		"#P.....#",
		"#t.....#",
		"#tt....#",
		"#......#",
		"########",
	})
	-- Links endet die Gruppe an der Wand, der Weg führt rechts herum.
	Expect.equal(open, all, "Gruppe an einer Wand")
end

tests["Bäume, die zwei Seiten trennen, bleiben eine geschlossene Wand"] = function()
	local open = countOpen({
		"########",
		"#P.....#",
		"#tttttt#",
		"#......#",
		"########",
	})
	Expect.equal(open, 0, "Reihe von Wand zu Wand")
	open = countOpen({
		"########",
		"#P.....#",
		"#......#",
		"#t.t.t.#",
		"#.t.t.t#",
		"#......#",
		"########",
	})
	Expect.equal(open, 0, "Kette nur über Eck")
	open = countOpen({
		"#########",
		"#P......#",
		"#..ttt..#",
		"#..t.t..#",
		"#..ttt..#",
		"#.......#",
		"#########",
	})
	Expect.equal(open, 0, "Ring um ein Feld")
	open = countOpen({
		"########",
		"#P.....#",
		"#..t...#",
		"#..3...#",
		"########",
	})
	Expect.equal(open, 1, "Gegenprobe: ein hoher Block daneben stört nicht")
	open = countOpen({
		"########",
		"#P.t...#",
		"#..3...#",
		"########",
	})
	Expect.equal(open, 0, "hoher Block versperrt den Weg außen herum")
end

tests["Stämme und Büsche: im eigenen Feld, an Größe und Versatz der Requisite"] = function()
	local config = realConfig()
	local world = worldConfig()
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local cells = cellsByIndex(level)
		local expected = 0
		for _, placement in plan.placements do
			if placement.category ~= "top" and config.props[placement.prop].collider then
				expected += 1
				local collider = plan.colliders[expected]
				local spec = config.props[placement.prop].collider :: DecorRules.ColliderSpec
				Expect.equal(collider.x, placement.x, "X wie die Requisite")
				Expect.equal(collider.z, placement.z, "Z wie die Requisite")
				Expect.near(
					collider.diameter,
					spec.diameter * placement.scale,
					1e-6,
					"Durchmesser folgt dem Maßstab"
				)
			end
		end
		Expect.equal(#plan.colliders, expected, entry.level .. ": ein Körper je Baum und Busch")

		for _, collider in plan.colliders do
			local label = string.format(
				"%s: %s %d/%d",
				entry.level,
				collider.kind,
				collider.column,
				collider.row
			)
			local index = DecorRules.indexOf(level.width, collider.column, collider.row)
			local half = world.cellSize / 2
			local dx = collider.x - (collider.column - (level.width + 1) / 2) * world.cellSize
			local dz = collider.z - (collider.row - (level.height + 1) / 2) * world.cellSize
			local onTree = plan.structureStyles[index] == DecorRules.HIDDEN
			if onTree then
				local reach = math.max(math.abs(dx), math.abs(dz)) + collider.diameter / 2
				Expect.truthy(reach <= half + 0.1, label .. " ragt in ein begehbares Feld")
			end
			if collider.kind == "tree" then
				Expect.truthy(onTree, label .. " steht auf einem Baumfeld")
				Expect.truthy(collider.diameter <= half, label .. " ist höchstens halb so breit")
				Expect.truthy(
					collider.height > world.wallHeight + JUMP_STUDS,
					label .. " ist nicht zu ersteigen"
				)
			else
				Expect.truthy(
					collider.height + JUMP_STUDS < world.wallHeight,
					label .. " ist keine Kletterhilfe"
				)
				for dRow = -1, 1 do
					for dColumn = -1, 1 do
						local column, row = collider.column + dColumn, collider.row + dRow
						local near = cells[DecorRules.indexOf(level.width, column, row)]
						Expect.truthy(
							near == nil or near.kind ~= "block",
							label .. " steht neben einem Block"
						)
					end
				end
				if not onTree then
					-- An der Wand, gegenüber ein freies Feld: Der Weg bleibt mindestens ein Feld breit.
					local column = collider.column - math.sign(math.round(dx))
					local row = collider.row - math.sign(math.round(dz))
					local across = cells[DecorRules.indexOf(level.width, column, row)]
					Expect.equal(across.kind, "floor", label .. ": Feld gegenüber frei")
				end
			end
		end
	end
end

tests["Tritte: jeder Block bekommt genau eine Platte auf seiner Höhe"] = function()
	local world = worldConfig()
	for _, entry in forestLayers() do
		local level, plan = planFor(entry.layer, entry.level)
		local expected: { [number]: number } = {}
		for _, cell in level.cells do
			if cell.kind == "block" then
				expected[cell.steps] = (expected[cell.steps] or 0) + 1
			end
		end
		local covered: { [number]: number } = {}
		for _, slab in plan.slabs do
			if slab.kind == "blockTop" then
				local steps = math.floor(slab.top / world.stepHeight)
				local lift = slab.top - steps * world.stepHeight
				Expect.truthy(lift > 0 and lift < 0.2, "knapp über der Trittfläche")
				local cells = math.round(slab.sizeX / world.cellSize)
					* math.round(slab.sizeZ / world.cellSize)
				covered[steps] = (covered[steps] or 0) + cells
			end
		end
		Expect.deepEqual(covered, expected, entry.level)
	end
end

tests["Ufer: Streifen an jeder Wasserkante, Wasser hebt sich vom Boden ab"] = function()
	local config = realConfig()
	local world = worldConfig()
	local level, plan = planFor(7, "wald07_keilersuhle")
	local cells = cellsByIndex(level)
	local edges = 0
	for _, cell in level.cells do
		if cell.kind == "water" then
			for _, step in { { 0, -1 }, { 0, 1 }, { -1, 0 }, { 1, 0 } } do
				local index =
					DecorRules.indexOf(level.width, cell.column + step[1], cell.row + step[2])
				if cells[index].kind ~= "water" then
					edges += 1
				end
			end
		end
	end
	Expect.truthy(edges > 0, "die Ebene hat Wasser")
	local covered = 0
	for _, slab in plan.slabs do
		if slab.kind == "shore" then
			covered += math.round(math.max(slab.sizeX, slab.sizeZ) / world.cellSize)
			Expect.truthy(slab.top > -world.waterSurfaceDrop, "über der Wasserfläche")
			Expect.truthy(slab.top < 0, "unter der Bodenkante")
		end
	end
	Expect.equal(covered, edges, "Kantenlänge in Feldern")

	for name, decor in config.levels do
		local water = Color3.fromHex(config.styles[decor.water].color)
		Expect.truthy(
			water.G > water.R and water.B > water.R,
			name .. ": Wasser ist blau bis grün, nicht erdfarben"
		)
		Expect.truthy(config.styles[decor.water].transparency < 0.4, name .. ": Wasser deckt genug")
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

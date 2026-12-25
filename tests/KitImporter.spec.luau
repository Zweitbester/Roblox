--!strict
-- Tests für ServerScriptService.Server.KitImporter (Kit-Modell oder Platzhalter, T-0020).
-- Baut nur in nicht eingehängte Ordner; das Kit sind selbst erzeugte Ordner (kein Eingriff in die Welt).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local KitImporter = require(ServerScriptService.Server.KitImporter)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local FOLDER_NAME = "TestLevel"
local NEAR = 0.001
local MERGE: KitImporter.BuildOptions = { merge = true }
-- Instanzziel je Ebene (design/art-style.md, Abschnitt 8) und Größe einer vollen Ebene (world.json mapGridSize).
local INSTANCE_BUDGET = 5000
local FULL_LAYER_SIZE = 64
local RANDOM_MULTIPLIER = 1103515245
local RANDOM_INCREMENT = 12345
local RANDOM_MODULUS = 2147483648

local CONFIG: KitMapping.Config = {
	cellSize = 8,
	floorThickness = 1,
	wallHeight = 12,
	stepHeight = 3,
	waterDepth = 3,
	waterSurfaceDrop = 0.5,
	waterSheetThickness = 0.3,
	markerHeight = 0.4,
	markerFootprint = 0.75,
	waystoneHeight = 6,
	waystoneFootprint = 0.5,
	gatherNodeHeight = 3,
	gatherNodeFootprint = 0.5,
	mergeMaxCells = 16,
	groupModels = {
		Portal = { widthFill = 0.75, maxScale = 2 },
		ThemeGate = { widthFill = 1, maxScale = 4 },
		ExitDown = { widthFill = 1, maxScale = 1.25 },
		ExitUp = { widthFill = 1, maxScale = 1.25, frontAwayFromSpawn = true },
	},
	gateBarrierHeight = 48,
	crownHeight = 48,
	treeColliderHeight = 128,
	hortNestEveryCells = 6,
}

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

local function readDataLevel(name: string): string
	local source = ReplicatedStorage.Data.levels:FindFirstChild(name)
	assert(source and source:IsA("StringValue"), "Datei data/levels/" .. name .. ".txt fehlt")
	return source.Value
end

local function expectNear(actual: Vector3, expected: Vector3, label: string)
	Expect.truthy(
		(actual - expected).Magnitude < NEAR,
		string.format("%s: erwartet %s, ist %s", label, tostring(expected), tostring(actual))
	)
end

local function child(folder: Instance, name: string): Instance
	local found = folder:FindFirstChild(name)
	assert(found, "Instanz fehlt: " .. name)
	return found
end

local function part(folder: Instance, name: string): BasePart
	local found = child(folder, name)
	assert(found:IsA("BasePart"), name .. " ist kein Part")
	return found
end

-- Ordner mit Kit-Bauteilen: Model "Wall" (Pivot = PrimaryPart) und Part "Block3".
local function makeKit(): Folder
	local kit = Instance.new("Folder")
	kit.Name = "Kit"

	local wallPart = Instance.new("Part")
	wallPart.Name = "Body"
	wallPart.Size = Vector3.new(8, 12, 8)
	wallPart.Anchored = false
	local wall = Instance.new("Model")
	wall.Name = "Wall"
	wallPart.Parent = wall
	wall.PrimaryPart = wallPart
	wall.Parent = kit

	local block = Instance.new("Part")
	block.Name = "Block3"
	block.Size = Vector3.new(8, 9, 8)
	block.Anchored = false
	block.Parent = kit
	return kit
end

local function build(text: string, roots: { Instance }): (Folder, KitImporter.Stats)
	return KitImporter.build(parseOk(text), CONFIG, roots, FOLDER_NAME)
end

local function buildMerged(text: string, roots: { Instance }): (Folder, KitImporter.Stats)
	return KitImporter.build(parseOk(text), CONFIG, roots, FOLDER_NAME, MERGE)
end

-- Summe der Grundflächen aller Parts, deren Name mit dem Anfang beginnt, in Feldern.
local function areaInCells(folder: Instance, prefix: string): number
	local area = 0
	for _, instance in folder:GetChildren() do
		if instance:IsA("BasePart") and string.sub(instance.Name, 1, #prefix) == prefix then
			area += instance.Size.X * instance.Size.Z / (CONFIG.cellSize * CONFIG.cellSize)
		end
	end
	return area
end

local function countKinds(level: LevelParser.Level, kinds: { [string]: boolean }): number
	local count = 0
	for _, cell in level.cells do
		if kinds[cell.kind] then
			count += 1
		end
	end
	return count
end

tests["ohne Kit entstehen Platzhalter mit richtiger Größe und Lage"] = function()
	-- Breite 5, Höhe 1: Spalte 3 liegt bei X = 0
	local folder, stats = build("#P.3#", {})
	Expect.equal(folder.Name, FOLDER_NAME, "Ordnername")
	Expect.equal(folder.Parent, nil, "nicht eingehängt")
	Expect.equal(#folder:GetChildren(), 8, "Anzahl Instanzen (2 + 1 + 1 + 2 + 2)")
	Expect.equal(stats.parts, 8, "Stats.parts")
	Expect.equal(stats.placeholders, 8, "Stats.placeholders")
	Expect.equal(stats.fromKit, 0, "Stats.fromKit")

	local spawnPart = child(folder, "Spawn_2_1")
	assert(spawnPart:IsA("SpawnLocation"), "Spawn_2_1 ist keine SpawnLocation")
	expectNear(spawnPart.Size, Vector3.new(8, 1, 8), "Spawn Größe")
	expectNear(spawnPart.Position, Vector3.new(-8, -0.5, 0), "Spawn Lage")
	Expect.equal(spawnPart.Anchored, true, "Spawn verankert")

	local block = part(folder, "Block_4_1")
	expectNear(block.Size, Vector3.new(8, 9, 8), "Block Größe")
	expectNear(block.Position, Vector3.new(8, 4.5, 0), "Block Lage")

	local wall = part(folder, "Wall_1_1")
	expectNear(wall.Size, Vector3.new(8, 12, 8), "Wand Größe")
	expectNear(wall.Position, Vector3.new(-16, 6, 0), "Wand Lage")

	local floor = part(folder, "Floor_3_1")
	expectNear(floor.Position, Vector3.new(0, -2, 0), "Boden Lage")
	folder:Destroy()
end

tests["ein Kit-Modell ersetzt den Platzhalter"] = function()
	local kit = makeKit()
	local folder, stats = build("#P.3#", { kit })

	local wall = child(folder, "Wall_1_1")
	assert(wall:IsA("Model"), "Wall_1_1 ist kein Model")
	expectNear(wall:GetPivot().Position, Vector3.new(-16, 0, 0), "Pivot auf der Unterkante")
	local body = wall:FindFirstChild("Body")
	assert(body and body:IsA("BasePart"), "Body fehlt")
	Expect.equal(body.Anchored, true, "Kit-Teile verankert")
	-- Das Kit selbst bleibt unverändert.
	local original = kit:FindFirstChild("Wall")
	assert(original and original:IsA("Model"), "Original fehlt")
	local originalBody = original:FindFirstChild("Body")
	assert(originalBody and originalBody:IsA("BasePart"), "Original-Body fehlt")
	Expect.equal(originalBody.Anchored, false, "Original unverändert")

	Expect.equal(stats.kitNamesUsed.Wall, 2, "zwei Wände aus dem Kit")
	Expect.equal(stats.kitNamesUsed.Block3, 1, "ein Block aus dem Kit")
	Expect.equal(stats.fromKit, 3, "Stats.fromKit")
	Expect.equal(stats.placeholders, 5, "Stats.placeholders")
	Expect.equal(stats.parts, stats.fromKit + stats.placeholders, "Summe")
	Expect.equal(stats.placeholderNames.Floor, 4, "Böden bleiben Platzhalter")
	kit:Destroy()
	folder:Destroy()
end

tests["ein Kit-Part (MeshPart-Fall) steht mit der Unterkante auf dem Bauteil-Boden"] = function()
	local kit = makeKit()
	local folder = build("#P.3#", { kit })
	local block = part(folder, "Block_4_1")
	-- Kit-Part ist 9 hoch: Mitte bei Unterkante 0 + 4.5
	expectNear(block.Position, Vector3.new(8, 4.5, 0), "Lage")
	Expect.equal(block.Anchored, true, "verankert")
	kit:Destroy()
	folder:Destroy()
end

tests["nur Model und BasePart zählen als Kit-Bauteil"] = function()
	local kit = Instance.new("Folder")
	local fake = Instance.new("Folder")
	fake.Name = "Wall"
	fake.Parent = kit
	local scriptChild = Instance.new("Script")
	scriptChild.Name = "Floor"
	scriptChild.Parent = kit
	Expect.isNil(KitImporter.findKitModel({ kit }, "Wall"), "Folder wird ignoriert")
	Expect.isNil(KitImporter.findKitModel({ kit }, "Floor"), "Script wird ignoriert")
	Expect.isNil(KitImporter.findKitModel({ kit }, "Gibtsnicht"), "unbekannter Name")

	local folder, stats = build("#P#", { kit })
	Expect.equal(stats.fromKit, 0, "alles Platzhalter")
	folder:Destroy()
	kit:Destroy()
end

tests["der erste Kit-Ordner in der Suchreihenfolge gewinnt"] = function()
	local first = Instance.new("Folder")
	local second = Instance.new("Folder")
	local modelA = Instance.new("Part")
	modelA.Name = "Wall"
	modelA.Parent = first
	local modelB = Instance.new("Part")
	modelB.Name = "Wall"
	modelB.Parent = second
	Expect.equal(KitImporter.findKitModel({ first, second }, "Wall"), modelA, "erster Ordner")
	Expect.equal(
		KitImporter.findKitModel({ second, first }, "Wall"),
		modelB,
		"zweiter Ordner zuerst"
	)

	local onlySecond = Instance.new("Folder")
	Expect.equal(
		KitImporter.findKitModel({ onlySecond, first }, "Wall"),
		modelA,
		"Rückfall auf den nächsten Ordner"
	)
	first:Destroy()
	second:Destroy()
	onlySecond:Destroy()
end

tests["Markierungen tragen ihre Tags"] = function()
	local folder = build("#PR<>MHW#", {})
	local expected: { [string]: string } = {
		Return_3_1 = "ReturnPoint",
		ExitDown_4_1 = "ExitDown",
		ExitUp_5_1 = "ExitUp",
		MonsterSpawn_6_1 = "MonsterSpawn",
		Hort_7_1 = "Hort",
		Waystone_8_1 = "Waystone",
	}
	for name, tag in expected do
		Expect.truthy(
			CollectionService:HasTag(child(folder, name), tag),
			name .. " hat Tag " .. tag
		)
	end
	local waystone = part(folder, "Waystone_8_1")
	expectNear(waystone.Size, Vector3.new(4, 6, 4), "Wegstein Größe")
	local marker = part(folder, "Return_3_1")
	expectNear(marker.Size, Vector3.new(6, 0.4, 6), "Markierung Größe")
	Expect.equal(marker.CanCollide, false, "Markierung ohne Kollision")
	folder:Destroy()
end

tests["Wasser: Bett unten, durchlässige Fläche bis knapp unter den Boden"] = function()
	local folder = build("#P~.#", {})
	local bed = part(folder, "WaterBed_3_1")
	expectNear(bed.Position, Vector3.new(0, -3.5, 0), "Bett Lage")
	local water = part(folder, "Water_3_1")
	expectNear(water.Size, Vector3.new(8, 0.3, 8), "Wasser Größe")
	expectNear(water.Position, Vector3.new(0, -0.65, 0), "Wasser Lage")
	Expect.equal(water.CanCollide, false, "Wasser ohne Kollision")
	Expect.truthy(water.Transparency > 0, "Wasser durchsichtig")
	Expect.isNil(folder:FindFirstChild("Floor_3_1"), "kein Boden unter dem Wasser")
	folder:Destroy()
end

tests["Spielerstart bleibt SpawnLocation, ein Kit-Modell kommt als Dekoration dazu"] = function()
	local kit = Instance.new("Folder")
	local decor = Instance.new("Part")
	decor.Name = "PlayerSpawn"
	decor.Size = Vector3.new(6, 2, 6)
	decor.Parent = kit

	local folder, stats = build("#P#", { kit })
	local spawnPart = child(folder, "Spawn_2_1")
	assert(spawnPart:IsA("SpawnLocation"), "Spawn_2_1 ist keine SpawnLocation")
	Expect.equal(spawnPart.Transparency, 1, "Platte unsichtbar")
	local model = part(folder, "SpawnModel_2_1")
	Expect.equal(model.Anchored, true, "Dekoration verankert")
	Expect.equal(stats.fromKit, 1, "Stats.fromKit")
	Expect.equal(stats.kitNamesUsed.PlayerSpawn, 1, "genutzt")
	Expect.equal(stats.parts, stats.fromKit + stats.placeholders + 1, "Platte zählt zusätzlich")
	kit:Destroy()
	folder:Destroy()
end

tests["Testwelt baut weiter wie vorher (nur Platzhalter, gleiche Namen)"] = function()
	local level = parseOk(readDataLevel("testwelt"))
	local folder, stats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME)

	local expected = 0
	for _, cell in level.cells do
		local hasStructure = cell.kind == "wall"
			or cell.kind == "block"
			or cell.kind == "gatherNode"
		expected += if hasStructure then 2 else 1
	end
	Expect.equal(#folder:GetChildren(), expected, "Anzahl Instanzen")
	Expect.equal(stats.parts, expected, "Stats.parts")
	Expect.equal(stats.fromKit, 0, "Stats.fromKit")

	local spawnPart = child(folder, "Spawn_4_3")
	assert(spawnPart:IsA("SpawnLocation"), "Spawn_4_3 ist keine SpawnLocation")
	-- Spalte 4 und Reihe 3 von 24 x 12: Mitte des Rasters liegt im Ursprung
	expectNear(spawnPart.Position, Vector3.new((4 - 12.5) * 8, -0.5, (3 - 6.5) * 8), "Spawn Lage")
	child(folder, "Wall_1_1")
	child(folder, "Block_23_6")
	folder:Destroy()
end

tests["Probewelt baut alle Zeichen"] = function()
	local level = parseOk(readDataLevel("probewelt"))
	local folder, stats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME)
	Expect.equal(#folder:GetChildren(), stats.parts, "Anzahl Instanzen")

	local counts: { [string]: number } = {}
	for _, instance in folder:GetChildren() do
		for _, tag in CollectionService:GetTags(instance) do
			counts[tag] = (counts[tag] or 0) + 1
		end
	end
	Expect.equal(counts.MonsterSpawn, 3, "Monster-Spawns")
	-- 3 x 3 Hort, in der Mitte steht ein M (ersetzt ein H-Feld): 8 Felder mit Hort-Tag
	Expect.equal(counts.Hort, 8, "Hort-Felder")
	Expect.equal(counts.ExitDown, 2, "Ausgänge unten")
	Expect.equal(counts.ExitUp, 2, "Ausgänge oben")
	Expect.equal(counts.ReturnPoint, 1, "Rückkehrpunkt")
	Expect.equal(counts.Waystone, 1, "Wegstein")
	for steps = 1, 9 do
		Expect.equal(stats.placeholderNames["Block" .. steps], 1, "Block" .. steps)
	end
	folder:Destroy()
end

tests["Zusammenfassen: Raum aus 5 x 5 Feldern wird zu 9 Parts"] = function()
	local folder, stats = buildMerged("#####\n#...#\n#.P.#\n#...#\n#####", {})
	-- Der Boden um den Start ist ein Ring: kleinste Zerlegung sind 4 Rechtecke (5x2 oben, 2x3 links,
	-- 2x3 rechts, 1x2 unter dem Start), nicht 3.
	Expect.equal(#folder:GetChildren(), 9, "Instanzen (4 Böden, 4 Wände, 1 Start)")
	Expect.equal(stats.parts, 9, "Stats.parts")
	Expect.equal(stats.placeholders, 9, "Stats.placeholders")
	-- 24 Böden + 16 Wände = 40 Bauteile, davon 8 Rechtecke: 32 gespart
	Expect.equal(stats.mergedAway, 32, "Stats.mergedAway")

	local top = part(folder, "Floor_1_1_5x2")
	expectNear(top.Size, Vector3.new(40, 4, 16), "Boden oben: Größe")
	expectNear(top.Position, Vector3.new(0, -2, -12), "Boden oben: Lage")
	part(folder, "Floor_1_3_2x3")
	part(folder, "Floor_4_3_2x3")
	part(folder, "Floor_3_4_1x2")

	local side = part(folder, "Wall_1_2_1x4")
	expectNear(side.Size, Vector3.new(8, 12, 32), "Seitenwand: Größe")
	expectNear(side.Position, Vector3.new(-16, 6, 4), "Seitenwand: Lage")
	Expect.equal(side.Anchored, true, "verankert")
	part(folder, "Wall_1_1_5x1")
	part(folder, "Wall_5_2_1x4")
	part(folder, "Wall_2_5_3x1")

	local spawnPart = child(folder, "Spawn_3_3")
	assert(spawnPart:IsA("SpawnLocation"), "Spawn_3_3 ist keine SpawnLocation")
	Expect.isNil(folder:FindFirstChild("Floor_3_3"), "kein Boden unter dem Start")
	folder:Destroy()
end

tests["omit lässt ein Bauteil weg, Boden und Nachbarn bleiben"] = function()
	local folder, stats = KitImporter.build(parseOk("#P##"), CONFIG, {}, FOLDER_NAME, {
		merge = true,
		omit = function(cell: LevelParser.Cell, piece: KitMapping.Piece): boolean
			return piece.kitName == "Wall" and cell.column == 3
		end,
	})
	Expect.isNil(folder:FindFirstChild("Wall_3_1"), "Wand entfällt")
	part(folder, "Wall_1_1")
	part(folder, "Wall_4_1")
	part(folder, "Floor_3_1_2x1")
	Expect.equal(stats.parts, 5, "2 Wände, 2 Böden, Start")
	folder:Destroy()
end

tests["Zusammenfassen: ein einzelnes Feld behält seinen Namen"] = function()
	local folder = buildMerged("P~~\n.~~", {})
	part(folder, "Floor_1_2")
	Expect.isNil(folder:FindFirstChild("Floor_1_2_1x1"), "kein Anhang bei einem Feld")
	local bed = part(folder, "WaterBed_2_1_2x2")
	expectNear(bed.Position, Vector3.new(4, -3.5, 0), "Bett: Lage")
	expectNear(bed.Size, Vector3.new(16, 1, 16), "Bett: Größe")
	local water = part(folder, "Water_2_1_2x2")
	expectNear(water.Size, Vector3.new(16, 0.3, 16), "Wasser: Größe")
	Expect.equal(water.CanCollide, false, "Wasser ohne Kollision")
	folder:Destroy()
end

tests["Zusammenfassen: Kit-Modelle bleiben einzeln, Platzhalter daneben werden zusammengefasst"] = function()
	local kit = makeKit()
	local folder, stats = buildMerged("#P.3#", { kit })
	local wall = child(folder, "Wall_1_1")
	assert(wall:IsA("Model"), "Wall_1_1 ist kein Model")
	child(folder, "Wall_5_1")
	part(folder, "Block_4_1")
	part(folder, "Floor_1_1")
	part(folder, "Floor_3_1_3x1")
	Expect.equal(#folder:GetChildren(), 6, "Instanzen (2 Wände, 1 Block, 2 Böden, 1 Start)")
	Expect.equal(stats.fromKit, 3, "Stats.fromKit")
	Expect.equal(stats.placeholders, 3, "Stats.placeholders (2 Boden-Rechtecke, Start)")
	Expect.equal(stats.kitNamesUsed.Wall, 2, "zwei Wände aus dem Kit")
	Expect.equal(stats.mergedAway, 2, "vier Böden zu zwei Rechtecken")
	kit:Destroy()
	folder:Destroy()
end

tests["Zusammenfassen: Markierungen bleiben einzeln mit Tag"] = function()
	local folder, stats = buildMerged("#PR<>MHW#", {})
	local expected: { [string]: string } = {
		Return_3_1 = "ReturnPoint",
		ExitDown_4_1 = "ExitDown",
		ExitUp_5_1 = "ExitUp",
		MonsterSpawn_6_1 = "MonsterSpawn",
		Hort_7_1 = "Hort",
		Waystone_8_1 = "Waystone",
	}
	for name, tag in expected do
		Expect.truthy(
			CollectionService:HasTag(child(folder, name), tag),
			name .. " hat Tag " .. tag
		)
	end
	-- 2 Boden-Rechtecke, 2 Wände, 6 Markierungen, 1 Start
	Expect.equal(stats.parts, 11, "Stats.parts")
	part(folder, "Floor_3_1_7x1")
	folder:Destroy()
end

tests["Zusammenfassen: Boss-Arena wird ein getaggter Bereich"] = function()
	local folder, stats = buildMerged("P.BBB\n..BBB", {})
	local arena = part(folder, "BossArena_3_1_3x2")
	Expect.truthy(CollectionService:HasTag(arena, "BossArena"), "Tag")
	expectNear(arena.Size, Vector3.new(24, 0.4, 16), "Größe (ganze Felder)")
	expectNear(arena.Position, Vector3.new(8, 0.2, 0), "Lage")
	Expect.equal(arena.CanCollide, false, "ohne Kollision")
	Expect.equal(stats.placeholderNames.BossArena, 1, "ein Bereich")
	folder:Destroy()

	-- ohne Zusammenfassen: ein Teil je Feld
	local single = build("P.BBB\n..BBB", {})
	local count = 0
	for _, instance in single:GetChildren() do
		if CollectionService:HasTag(instance, "BossArena") then
			count += 1
		end
	end
	Expect.equal(count, 6, "sechs Felder ohne Zusammenfassen")
	single:Destroy()
end

tests["Zusammenfassen: mergeMaxCells begrenzt die Kantenlänge"] = function()
	local config: KitMapping.Config = table.clone(CONFIG)
	config.mergeMaxCells = 2
	local folder = KitImporter.build(parseOk("P...."), config, {}, FOLDER_NAME, MERGE)
	part(folder, "Floor_2_1_2x1")
	part(folder, "Floor_4_1_2x1")
	folder:Destroy()
end

tests["Zusammenfassen ist nur auf Wunsch an (options.merge = true)"] = function()
	local text = "#####\n#...#\n#.P.#\n#...#\n#####"
	local plain = build(text, {})
	local withNil = KitImporter.build(
		parseOk(text),
		CONFIG,
		{},
		FOLDER_NAME,
		{ merge = nil } :: KitImporter.BuildOptions
	)
	local withFalse = KitImporter.build(
		parseOk(text),
		CONFIG,
		{},
		FOLDER_NAME,
		{ merge = false } :: KitImporter.BuildOptions
	)
	Expect.equal(#plain:GetChildren(), 41, "ohne Option: 24 + 16 + 1")
	Expect.equal(#withNil:GetChildren(), 41, "merge = nil gilt als aus")
	Expect.equal(#withFalse:GetChildren(), 41, "merge = false")
	plain:Destroy()
	withNil:Destroy()
	withFalse:Destroy()
end

tests["Zusammenfassen: Testwelt baut weiter, alle Böden und Wände bleiben bedeckt"] = function()
	local level = parseOk(readDataLevel("testwelt"))
	local plain, plainStats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME)
	local folder, stats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME, MERGE)
	Expect.truthy(stats.parts < plainStats.parts, "weniger Instanzen als einzeln")
	Expect.equal(#folder:GetChildren(), stats.parts, "Stats.parts")
	Expect.equal(stats.parts + stats.mergedAway, plainStats.parts, "Summe der Bauteile gleich")

	local spawnPart = child(folder, "Spawn_4_3")
	assert(spawnPart:IsA("SpawnLocation"), "Spawn_4_3 ist keine SpawnLocation")
	expectNear(spawnPart.Position, Vector3.new((4 - 12.5) * 8, -0.5, (3 - 6.5) * 8), "Spawn Lage")

	local floorCells =
		countKinds(level, { floor = true, wall = true, block = true, gatherNode = true })
	Expect.near(areaInCells(folder, "Floor_"), floorCells, NEAR, "Bodenfläche in Feldern")
	Expect.near(
		areaInCells(folder, "Wall_"),
		countKinds(level, { wall = true }),
		NEAR,
		"Wandfläche"
	)
	plain:Destroy()
	folder:Destroy()
end

tests["Zusammenfassen: Probewelt behält alle Markierungen"] = function()
	local level = parseOk(readDataLevel("probewelt"))
	local plain = KitImporter.build(level, CONFIG, {}, FOLDER_NAME)
	local folder, stats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME, MERGE)
	local function tagCounts(root: Instance): { [string]: number }
		local counts: { [string]: number } = {}
		for _, instance in root:GetChildren() do
			for _, tag in CollectionService:GetTags(instance) do
				counts[tag] = (counts[tag] or 0) + 1
			end
		end
		return counts
	end
	Expect.deepEqual(tagCounts(folder), tagCounts(plain), "gleiche Tags wie einzeln gebaut")
	for steps = 1, 9 do
		Expect.equal(
			stats.placeholderNames["Block" .. steps],
			1,
			"Block" .. steps .. " bleibt eigen"
		)
	end
	plain:Destroy()
	folder:Destroy()
end

tests["volle 64 x 64 Probeebene bleibt unter dem Instanzbudget"] = function()
	local level = parseOk(readDataLevel("probeebene"))
	Expect.equal(level.width, FULL_LAYER_SIZE, "Breite")
	Expect.equal(level.height, FULL_LAYER_SIZE, "Höhe")
	local ok, err = LevelParser.checkRules(level, "normal")
	Expect.equal(ok, true, "Probeebene erfüllt die Regeln: " .. tostring(err))

	local plain, plainStats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME)
	local folder, stats = KitImporter.build(level, CONFIG, {}, FOLDER_NAME, MERGE)
	Expect.equal(#folder:GetChildren(), stats.parts, "Anzahl Instanzen")
	Expect.truthy(stats.parts < INSTANCE_BUDGET, "unter 5000 Instanzen, ist " .. stats.parts)
	Expect.truthy(
		stats.parts * 4 < plainStats.parts,
		"mindestens 4 mal weniger als einzeln ("
			.. stats.parts
			.. " gegen "
			.. plainStats.parts
			.. ")"
	)
	local floorCells = FULL_LAYER_SIZE * FULL_LAYER_SIZE - 1 - countKinds(level, { water = true })
	Expect.near(areaInCells(folder, "Floor_"), floorCells, NEAR, "Boden lückenlos")
	plain:Destroy()
	folder:Destroy()
end

-- Schlechtester Fall ohne Wasser: jedes Feld ein anderer Aufbau (Wand, Block, Markierung, Boden).
-- Böden liegen unter allem und fassen sich trotzdem zusammen: höchstens ein Part je Feld plus wenige Böden.
tests["Zufallsebene 64 x 64 ohne Wasser bleibt unter dem Instanzbudget"] = function()
	local chars = { ".", "#", "1", "2", "3", "4", "5", "6", "7", "8", "9", "M" }
	local seed = 24
	local rows: { string } = {}
	for row = 1, FULL_LAYER_SIZE do
		local line: { string } = {}
		for column = 1, FULL_LAYER_SIZE do
			seed = (seed * RANDOM_MULTIPLIER + RANDOM_INCREMENT) % RANDOM_MODULUS
			local char = chars[(seed // 65536) % #chars + 1]
			table.insert(line, if row == 1 and column == 1 then "P" else char)
		end
		table.insert(rows, table.concat(line))
	end
	local folder, stats = buildMerged(table.concat(rows, "\n"), {})
	Expect.truthy(stats.parts < INSTANCE_BUDGET, "unter 5000 Instanzen, ist " .. stats.parts)
	folder:Destroy()
end

-- Kit mit Portal und Themen-Tor wie die echten Modelle: Pivot unten, Vorderseite -Z, Tor-Mesh mit
-- Kollision, Portal ohne.
local function makeGroupKit(): Folder
	local kit = Instance.new("Folder")
	kit.Name = "Kit"
	local function addModel(name: string, size: Vector3, canCollide: boolean)
		local body = Instance.new("Part")
		body.Name = name
		body.Size = size
		body.CFrame = CFrame.new(0, size.Y / 2, 0)
		body.PivotOffset = CFrame.new(0, -size.Y / 2, 0)
		body.CanCollide = canCollide
		local model = Instance.new("Model")
		model.Name = name
		body.Parent = model
		model.PrimaryPart = body
		model.Parent = kit
	end
	addModel("Portal", Vector3.new(6, 10, 2), false)
	addModel("ThemeGate", Vector3.new(8, 12, 3), true)
	return kit
end

local function tagged(folder: Instance, tag: string): ({ Model }, { BasePart })
	local models: { Model } = {}
	local parts: { BasePart } = {}
	for _, instance in folder:GetChildren() do
		if CollectionService:HasTag(instance, tag) then
			if instance:IsA("Model") then
				table.insert(models, instance)
			elseif instance:IsA("BasePart") then
				table.insert(parts, instance)
			end
		end
	end
	return models, parts
end

local function mainPart(model: Model): BasePart
	local primary = model.PrimaryPart
	assert(primary, model.Name .. " ohne PrimaryPart")
	return primary
end

local function expectBarrier(barrier: BasePart)
	Expect.equal(barrier:GetAttribute(KitMapping.BARRIER_ATTRIBUTE), true, "Attribut")
	Expect.equal(barrier.Transparency, 1, "unsichtbar")
	Expect.equal(barrier.CanCollide, true, "sperrt von Anfang an")
	Expect.equal(barrier.Anchored, true, "verankert")
end

tests["Gruppe mit Kit-Modell: ein Portal in der Mitte, gleichmäßig vergrößert"] = function()
	local kit = makeGroupKit()
	-- 2 x 2 O, Start darunter; Raster 4 x 5, die Gruppe liegt ein halbes Feld nördlich der Mitte
	local folder, stats = buildMerged("....\n.OO.\n.OO.\n.P..\n....", { kit })
	local models, parts = tagged(folder, "Portal")
	Expect.equal(#models, 1, "ein Modell")
	Expect.equal(#parts, 0, "keine Platzhalter, keine Sperre")
	Expect.equal(models[1].Name, "Portal_2_2_2x2", "Name")
	Expect.equal(stats.kitNamesUsed.Portal, 1, "genutzt")
	Expect.equal(stats.barriers, 0, "keine Sperre")
	Expect.equal(#folder:GetChildren(), stats.parts, "Stats.parts")

	-- 0.75 * 16 / 6 = 2
	local body = mainPart(models[1])
	expectNear(body.Size, Vector3.new(12, 20, 4), "Größe")
	expectNear(models[1]:GetPivot().Position, Vector3.new(0, 0, -4), "Mitte der Gruppe, unten")
	expectNear(body.Position, Vector3.new(0, 10, -4), "steht auf dem Boden")
	expectNear(body.CFrame.LookVector, Vector3.new(0, 0, 1), "Vorderseite zum Start")

	local original = kit:FindFirstChild("Portal")
	assert(original and original:IsA("Model"), "Original fehlt")
	expectNear(mainPart(original).Size, Vector3.new(6, 10, 2), "Vorlage unverändert")
	folder:Destroy()
	kit:Destroy()
end

tests["Gruppe mit Kit-Modell: Themen-Tor mit Sperre über die ganze Breite"] = function()
	local kit = makeGroupKit()
	-- 4 x 2 T; Raster 4 x 4
	local folder, stats = buildMerged("TTTT\nTTTT\n....\n.P..", { kit })
	local models, parts = tagged(folder, "ThemeGate")
	Expect.equal(#models, 1, "ein Modell")
	Expect.equal(#parts, 1, "eine Sperre")
	Expect.equal(models[1].Name, "ThemeGate_1_1_4x2", "Name")
	Expect.equal(stats.barriers, 1, "Stats.barriers")
	Expect.equal(stats.kitNamesUsed.ThemeGate, 1, "genutzt")
	Expect.equal(stats.parts, stats.fromKit + stats.placeholders + stats.barriers, "Summe")

	local body = mainPart(models[1])
	expectNear(body.Size, Vector3.new(32, 48, 12), "4-fach vergrößert")
	expectNear(models[1]:GetPivot().Position, Vector3.new(0, 0, -8), "Mitte der Gruppe")
	Expect.equal(body.CanCollide, false, "Mesh sperrt nicht, sonst bliebe das offene Tor zu")
	Expect.equal(body.CanQuery, false, "Mesh ohne Abfragen")

	local barrier = parts[1]
	Expect.equal(barrier.Name, "ThemeGateBarrier_1_1_4x2", "Name der Sperre")
	expectBarrier(barrier)
	expectNear(barrier.Size, Vector3.new(32, 48, 16), "ganze Gruppe")
	expectNear(barrier.Position, Vector3.new(0, 24, -8), "Lage")
	folder:Destroy()
	kit:Destroy()
end

tests["Gruppe ohne Kit-Modell: Platzhalter je Feld wie bisher, Sperre nur am Tor"] = function()
	local folder, stats = buildMerged("TTTT\nOO..\n.P..", {})
	local _, gateParts = tagged(folder, "ThemeGate")
	Expect.equal(#gateParts, 5, "4 Platzhalter und 1 Sperre")
	local plate = part(folder, "ThemeGate_2_1")
	expectNear(plate.Size, Vector3.new(6, 0.4, 6), "Platzhalter unverändert")
	Expect.isNil(plate:GetAttribute(KitMapping.BARRIER_ATTRIBUTE), "Platzhalter ist keine Sperre")
	local barrier = part(folder, "ThemeGateBarrier_1_1_4x1")
	expectBarrier(barrier)
	expectNear(barrier.Size, Vector3.new(32, 48, 8), "ganze Gruppe")

	local _, portalParts = tagged(folder, "Portal")
	Expect.equal(#portalParts, 2, "je Feld ein Platzhalter")
	Expect.equal(stats.barriers, 1, "Stats.barriers")
	Expect.equal(#folder:GetChildren(), stats.parts, "Stats.parts")
	folder:Destroy()
end

tests["Gruppe nicht rechteckig: ein Modell, die Sperre deckt genau die Gruppenfelder"] = function()
	local kit = makeGroupKit()
	-- L-Form: 3 Felder in Reihe 1, 1 Feld darunter
	local folder, stats = buildMerged("TTT.\nT...\n.P..", { kit })
	local models, parts = tagged(folder, "ThemeGate")
	Expect.equal(#models, 1, "ein Modell")
	Expect.equal(models[1].Name, "ThemeGate_1_1_3x2", "umschließendes Rechteck")
	Expect.equal(#parts, 2, "zwei Rechtecke")
	Expect.equal(stats.barriers, 2, "Stats.barriers")
	local area = 0
	for _, barrier in parts do
		expectBarrier(barrier)
		area += barrier.Size.X * barrier.Size.Z / (CONFIG.cellSize * CONFIG.cellSize)
	end
	Expect.near(area, 4, NEAR, "nur die vier T-Felder")
	part(folder, "ThemeGateBarrier_1_1_3x1")
	part(folder, "ThemeGateBarrier_1_2")
	folder:Destroy()
	kit:Destroy()
end

tests["Gruppe als Kit-Part: skaliert und auf dem Boden"] = function()
	local kit = Instance.new("Folder")
	local portal = Instance.new("Part")
	portal.Name = "Portal"
	portal.Size = Vector3.new(6, 10, 2)
	portal.Parent = kit
	local folder = buildMerged("OO\nOO\nP.", { kit })
	local placed = part(folder, "Portal_1_1_2x2")
	expectNear(placed.Size, Vector3.new(12, 20, 4), "Größe")
	expectNear(placed.Position, Vector3.new(0, 10, -4), "Lage")
	expectNear(portal.Size, Vector3.new(6, 10, 2), "Vorlage unverändert")
	folder:Destroy()
	kit:Destroy()
end

tests["Lindenrast: genau ein Portal, ohne Ausgangs-Modell Platzhalter je Feld"] = function()
	local kit = makeGroupKit()
	local level = parseOk(readDataLevel("wald01_lindenrast"))
	local folder, stats = KitImporter.build(level, CONFIG, { kit }, FOLDER_NAME, MERGE)
	local models, parts = tagged(folder, "Portal")
	Expect.equal(#models, 1, "ein Portal")
	Expect.equal(#parts, 0, "nichts weiter mit Tag Portal")
	Expect.equal(stats.kitNamesUsed.Portal, 1, "genutzt")
	Expect.equal(stats.barriers, 0, "keine Sperre")
	local _, exits = tagged(folder, "ExitUp")
	Expect.equal(#exits, 4, "Ausgang nach oben je Feld")
	folder:Destroy()
	kit:Destroy()
end

tests["Eichenthron: genau ein Themen-Tor und eine Sperre, ohne Ausgangs-Modell Platzhalter"] = function()
	local kit = makeGroupKit()
	local level = parseOk(readDataLevel("wald10_eichenthron"))
	local folder, stats = KitImporter.build(level, CONFIG, { kit }, FOLDER_NAME, MERGE)
	local models, parts = tagged(folder, "ThemeGate")
	Expect.equal(#models, 1, "ein Tor")
	Expect.equal(#parts, 1, "eine Sperre")
	Expect.equal(stats.kitNamesUsed.ThemeGate, 1, "genutzt")
	Expect.equal(stats.barriers, 1, "Stats.barriers")
	expectNear(parts[1].Size, Vector3.new(32, 48, 16), "Sperre über 4 x 2 Felder")
	local _, exits = tagged(folder, "ExitDown")
	Expect.equal(#exits, 4, "Ausgang nach unten je Feld")
	Expect.equal(
		models[1]:GetAttribute(KitMapping.GATE_MODEL_ATTRIBUTE),
		true,
		"Tor-Modell ist markiert"
	)
	folder:Destroy()
	kit:Destroy()
end

-- Kit mit den flachen Bodenplatten wie die echten Modelle: 6 x 6 Studs.
local function makeFlatKit(): Folder
	local kit = Instance.new("Folder")
	kit.Name = "Kit"
	for name, height in { ExitDown = 0.4, ExitUp = 1.4, Hort = 2 } do
		local body = Instance.new("Part")
		body.Name = name
		body.Size = Vector3.new(6, height, 6)
		body.CFrame = CFrame.new(0, height / 2, 0)
		body.PivotOffset = CFrame.new(0, -height / 2, 0)
		local model = Instance.new("Model")
		model.Name = name
		body.Parent = model
		model.PrimaryPart = body
		model.Parent = kit
	end
	return kit
end

tests["Ausgang mit Kit-Modell: ein Modell je Gruppe, bleibt in der schmalen Gruppe"] = function()
	local kit = makeFlatKit()
	-- je 1 x 4 am West- und Ostrand, Start in der Mitte; Raster 5 x 4
	local folder, stats = buildMerged("<...>\n<.P.>\n<...>\n<...>", { kit })
	for tag, expected in { ExitDown = -16, ExitUp = 16 } do
		local models, parts = tagged(folder, tag)
		Expect.equal(#models, 1, tag .. ": ein Modell")
		Expect.equal(#parts, 0, tag .. ": keine Platzhalter")
		local body = mainPart(models[1])
		Expect.near(body.Size.X, 7.5, NEAR, tag .. ": Breite unter der Feldbreite")
		Expect.near(body.Size.Z, 7.5, NEAR, tag .. ": Tiefe unter der Feldbreite")
		expectNear(
			models[1]:GetPivot().Position,
			Vector3.new(expected, 0, 0),
			tag .. ": Mitte der Gruppe"
		)
		Expect.equal(stats.kitNamesUsed[tag], 1, tag .. ": genutzt")
	end
	-- ExitDown (Pfeil nach hinten) schaut zum Start, ExitUp (Pfeil nach vorn) vom Start weg:
	-- beide Pfeile zeigen aus der Karte.
	local down = tagged(folder, "ExitDown")
	local up = tagged(folder, "ExitUp")
	expectNear(mainPart(down[1]).CFrame.LookVector, Vector3.new(1, 0, 0), "ExitDown nach Osten")
	expectNear(mainPart(up[1]).CFrame.LookVector, Vector3.new(1, 0, 0), "ExitUp nach Osten")
	Expect.equal(#folder:GetChildren(), stats.parts, "Stats.parts")
	folder:Destroy()
	kit:Destroy()
end

tests["Hort mit Kit-Modell: wenige Nester, jedes Feld bleibt getaggt"] = function()
	local kit = makeFlatKit()
	local text = "P......\n.HHHHHH\n.HHHHHH"
	local folder, stats = buildMerged(text, { kit })
	local models, markers = tagged(folder, "Hort")
	Expect.equal(#models, 2, "12 Felder, ein Nest je 6")
	Expect.equal(#markers, 10, "Rest als Markierung")
	Expect.equal(stats.markers, 10, "Stats.markers")
	Expect.equal(stats.kitNamesUsed.Hort, 2, "genutzt")
	Expect.equal(stats.parts, stats.fromKit + stats.placeholders + stats.markers, "Summe")
	Expect.equal(#folder:GetChildren(), stats.parts, "Stats.parts")
	for _, marker in markers do
		Expect.equal(marker.Transparency, 1, "unsichtbar")
		Expect.equal(marker.CanCollide, false, "ohne Kollision")
		Expect.equal(marker.CanQuery, false, "ohne Abfragen")
	end
	-- Je Feld genau eine Instanz mit dem Namen, den SpawnService liest.
	for row = 2, 3 do
		for column = 2, 7 do
			local instance = child(folder, string.format("Hort_%d_%d", column, row))
			Expect.truthy(CollectionService:HasTag(instance, "Hort"), "Tag")
		end
	end

	local again = buildMerged(text, { kit })
	for _, model in models do
		Expect.truthy(
			(again:FindFirstChild(model.Name) :: Instance):IsA("Model"),
			"gleiches Nest beim erneuten Bauen"
		)
	end
	again:Destroy()
	folder:Destroy()
	kit:Destroy()
end

tests["echte Ebenen: Ausgänge je Gruppe ein Modell, Hort-Felder vollzählig"] = function()
	local kit = makeFlatKit()
	local level = parseOk(readDataLevel("wald07_keilersuhle"))
	local folder, stats = KitImporter.build(level, CONFIG, { kit }, FOLDER_NAME, MERGE)
	Expect.equal(stats.kitNamesUsed.ExitDown, 1, "ein Ausgang nach unten")
	Expect.equal(stats.kitNamesUsed.ExitUp, 1, "ein Ausgang nach oben")
	local nests, markers = tagged(folder, "Hort")
	Expect.equal(#nests + #markers, #level.hortCells, "Tag je Hort-Feld")
	Expect.equal(#nests, math.ceil(#level.hortCells / CONFIG.hortNestEveryCells), "Nester")
	folder:Destroy()
	kit:Destroy()
end

tests["Versatz (origin) verschiebt jede Instanz um denselben Betrag, ohne die Höhe zu ändern"] = function()
	local kit = makeFlatKit()
	local level = parseOk(readDataLevel("wald07_keilersuhle"))
	local offset = Vector3.new(1536, 0, -768)
	local base = KitImporter.build(level, CONFIG, { kit }, FOLDER_NAME, MERGE)
	local moved = KitImporter.build(
		level,
		CONFIG,
		{ kit },
		FOLDER_NAME,
		{ merge = true, origin = offset }
	)
	local function positionOf(instance: Instance): Vector3
		if instance:IsA("Model") then
			return instance:GetPivot().Position
		end
		return (instance :: BasePart).Position
	end
	Expect.equal(#moved:GetChildren(), #base:GetChildren(), "gleich viele Instanzen")
	for _, instance in base:GetChildren() do
		local twin = child(moved, instance.Name)
		expectNear(positionOf(twin), positionOf(instance) + offset, instance.Name)
	end
	base:Destroy()
	moved:Destroy()
	kit:Destroy()
end

return tests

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

local CONFIG: KitMapping.Config = {
	cellSize = 8,
	floorThickness = 1,
	wallHeight = 12,
	stepHeight = 3,
	waterDepth = 3,
	waterSurfaceDrop = 0.5,
	markerHeight = 0.4,
	markerFootprint = 0.75,
	waystoneHeight = 6,
	waystoneFootprint = 0.5,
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
	expectNear(floor.Position, Vector3.new(0, -0.5, 0), "Boden Lage")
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
	expectNear(water.Size, Vector3.new(8, 2.5, 8), "Wasser Größe")
	expectNear(water.Position, Vector3.new(0, -3 + 1.25, 0), "Wasser Lage")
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
		expected += if cell.kind == "wall" or cell.kind == "block" then 2 else 1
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

return tests

--!strict
-- LevelBuilder: baut beim Serverstart aus den ASCII-Levels die Welt aus verankerten Parts.
-- Was gebaut wird, entscheidet LayerWorld.plan (T-0053): alle Ebenen eines Themas nebeneinander, eine einzelne
-- Ebene oder das Entwicklungs-Level (data/world/layers.json bzw. Thema des Places, places.json).
-- Level-Text: ReplicatedStorage.Data.levels.<Name> (StringValue aus data/levels/<name>.txt)
-- Maße: ReplicatedStorage.Data.balance.world (aus data/balance/world.json)
-- Koordinaten: Levelmitte = Versatz der Ebene (bei nur einer Ebene der Weltursprung), Bodenoberkante bei
-- Y = 0, Reihe nach unten = +Z. Je Ebene ein Ordner Workspace.Level.Layer_NN und GatherNodes.Layer_NN.
-- Zeichen -> Bauteile: KitMapping; Bauen (Kit-Modell oder Platzhalter, mit Zusammenfassen): KitImporter.
-- Wald-Dekoration (T-0051b): Shared.DecorRules plant, ForestDecorator setzt um (data/world/layerDecor.json);
-- je Ebene ein Unterordner Layer_NN.Decor. Fehlen die Daten oder die Modelle, entfällt nur die Dekoration.
-- Details: design/tech/architecture.md, Abschnitte „Level-Format und Aufbau“, „Wald-Dekoration“,
-- „Ebenen im selben Server“.
-- Sperren nur für Figuren (über Wandkronen, in Büschen; T-0060) liegen in Workspace.LayerEdges (EdgeWalls).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CrownRules = require(ReplicatedStorage.Shared.CrownRules)
local DecorRules = require(ReplicatedStorage.Shared.DecorRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local EdgeWalls = require(script.Parent.EdgeWalls)
local ForestDecorator = require(script.Parent.ForestDecorator)
local GatherNodeBuilder = require(script.Parent.GatherNodeBuilder)
local KitImporter = require(script.Parent.KitImporter)
local LayerWorld = require(script.Parent.LayerWorld)

local LEVEL_FOLDER_NAME = "Level"
local LOG_PREFIX = "[LevelBuilder]"

-- Fehlermeldung für error(..., 0): ohne Skriptpfad, mit Präfix und Hinweis.
local function failure(message: string): string
	return LOG_PREFIX .. " " .. message .. " Die Welt wurde nicht gebaut."
end

local function findChildOfClass(parent: Instance, name: string, className: string): Instance
	local child = parent:FindFirstChild(name)
	if child == nil or not child:IsA(className) then
		error(failure(string.format("%s fehlt: %s.%s", className, parent:GetFullName(), name)), 0)
	end
	return child
end

local function readData(folderName: string, name: string): any
	local data = findChildOfClass(ReplicatedStorage, "Data", "Folder")
	local folder = findChildOfClass(data, folderName, "Folder")
	return require(findChildOfClass(folder, name, "ModuleScript") :: ModuleScript)
end

local function readWorldConfig(): KitMapping.Config
	local config, err = KitMapping.readConfig(readData("balance", "world"))
	if config == nil then
		error(failure(err or "data/balance/world.json ist ungültig."), 0)
	end
	return config
end

local function readPlan(): LayerWorld.Plan
	local plan, err = LayerWorld.plan()
	if plan == nil then
		error(failure(err or "unbekannter Fehler"), 0)
	end
	return plan
end

-- Händler- und Werkbankfelder der Ebene (bleiben frei von Deko).
local function reservedSpots(raw: any, layer: number): { { column: number, row: number } }
	local spots: { { column: number, row: number } } = {}
	local entry = if type(raw) == "table" and type(raw.layers) == "table"
		then raw.layers[tostring(layer)]
		else nil
	if type(entry) == "table" then
		for _, list in { entry.vendors or {}, entry.stations or {} } do
			for _, spot in list do
				table.insert(spots, { column = spot.column, row = spot.row })
			end
		end
	end
	return spots
end

-- Dekorationsdaten und Modelle; nil, wenn sie fehlen oder fehlerhaft sind (die Welt wird trotzdem gebaut).
local function readDecor()
	local data = findChildOfClass(ReplicatedStorage, "Data", "Folder")
	local folder = findChildOfClass(data, "world", "Folder")
	local module = folder:FindFirstChild("layerDecor")
	if module == nil or not module:IsA("ModuleScript") then
		return nil
	end
	local config, err = DecorRules.readConfig(require(module) :: any)
	if config == nil then
		warn(LOG_PREFIX .. " " .. (err or "layerDecor.json ist ungültig"))
		return nil
	end
	local surfaces, surfaceError = ForestDecorator.surfaces(config)
	if surfaces == nil then
		warn(LOG_PREFIX .. " " .. (surfaceError or "layerDecor.json ist ungültig"))
		return nil
	end
	local props = ForestDecorator.props()
	return {
		config = config,
		surfaces = surfaces,
		props = props,
		available = ForestDecorator.available(props),
	}
end

-- Erst alles prüfen und vollständig aufbauen, dann in einem Schritt einhängen:
-- Bei einem Fehler entsteht keine halbe Welt.
local startedAt = os.clock()
local plan = readPlan()
local world = readWorldConfig()
local roots = KitImporter.defaultRoots()
local gatherInputs = {
	gatherRaw = readData("world", "layerGather"),
	materialsRaw = readData("items", "materials"),
	placesRaw = readData("world", "places"),
}

local decor = readDecor()
local npcsRaw = readData("world", "layerNpcs")

local levelRoot = Instance.new("Folder")
levelRoot.Name = LEVEL_FOLDER_NAME
local gatherRoot = Instance.new("Folder")
gatherRoot.Name = GatherNodeBuilder.folderName
local layerFolders: { [number]: Folder } = {}
EdgeWalls.setupGroups()
local characterFolders: { Folder } = {}
local totalParts, totalSlices = 0, 1
local sliceStartedAt = os.clock()

-- Gibt den Frame ab, wenn die Scheibe verbraucht ist.
local function pause()
	if os.clock() - sliceStartedAt >= plan.config.buildSliceSeconds then
		task.wait()
		totalSlices += 1
		sliceStartedAt = os.clock()
	end
end

for index, number in plan.order do
	local info = plan.layers[number]
	local level = info.level
	local folderName = LayerWorld.folderName(number)
	-- Dekoration nur für echte Ebenen (nicht für die Testwelt).
	local decorPlan: DecorRules.Plan? = nil
	if decor ~= nil and info.entryLayer ~= nil then
		decorPlan = DecorRules.plan(level, decor.config, {
			layer = info.entryLayer,
			levelName = info.levelName,
			cellSize = world.cellSize,
			wallHeight = world.wallHeight,
			stepHeight = world.stepHeight,
			waterSurfaceDrop = world.waterSurfaceDrop,
			treeColliderHeight = world.treeColliderHeight,
			mergeMaxCells = world.mergeMaxCells,
			arrivalDistanceCells = plan.config.arrivalDistanceCells,
			reserved = reservedSpots(npcsRaw, info.entryLayer),
			available = decor.available,
		})
	end

	local folder, stats = KitImporter.build(level, world, roots, folderName, {
		merge = true,
		origin = info.offset,
		surfaces = if decor ~= nil and decorPlan ~= nil
			then ForestDecorator.surfaceFunction(decorPlan, decor.surfaces)
			else nil,
		omit = if decorPlan ~= nil then ForestDecorator.omitFunction(decorPlan) else nil,
	})

	-- Wandkronen: auch ohne Dekoration (Testwelt).
	local isOpen: ((cell: LevelParser.Cell) -> boolean)? = nil
	if decorPlan ~= nil then
		local woods: DecorRules.Plan = decorPlan
		isOpen = function(cell: LevelParser.Cell): boolean
			return DecorRules.styleFor(woods, cell, "Wall") == DecorRules.HIDDEN
		end
	end
	table.insert(
		characterFolders,
		EdgeWalls.buildCrowns(
			CrownRules.boxes(level, world, isOpen),
			info.offset,
			string.format("Crowns_%02d", number)
		)
	)

	-- Sammelstellen (Zeichen G): Linie und Stufe zuordnen (T-0036).
	local gather, gatherError =
		GatherNodeBuilder.build(folder, level, info.entryLayer, info.levelName, gatherInputs)
	if gather == nil then
		error(failure("Sammelstellen: " .. (gatherError or "unbekannter Fehler")), 0)
	end
	for _, cell in gather.unassigned do
		warn(
			string.format(
				"%s Sammelstelle in Ebene %d, Spalte %d, Reihe %d liegt in keiner Zone von data/world/layerGather.json und wurde nicht gebaut.",
				LOG_PREFIX,
				number,
				cell.column,
				cell.row
			)
		)
	end
	if decor ~= nil and decorPlan ~= nil then
		local decorFolder =
			ForestDecorator.build(decorPlan, decor.props, decor.surfaces, info.offset, pause)
		decorFolder.Parent = folder
		ForestDecorator.buildTrunks(decorPlan, info.offset).Parent = folder
		table.insert(
			characterFolders,
			ForestDecorator.buildBushes(
				decorPlan,
				info.offset,
				string.format("Bushes_%02d", number)
			)
		)
		local added = #decorFolder:GetDescendants() + 1 + stats.surfaceSplits
		local counts = decorPlan.counts
		print(
			string.format(
				"%s Deko Ebene %d: %d zusätzliche Instanzen (%d Bäume, %d Unterholz, %d auf Wänden, %d Bodendeko, %d Streifen, %d Dachteile, %d Tritte und Ufer, %d durch geteilte Flächen).",
				LOG_PREFIX,
				number,
				added,
				counts.tree or 0,
				counts.underbrush or 0,
				counts.top or 0,
				counts.floor or 0,
				(counts.moss or 0) + (counts.edgeStrip or 0),
				counts.roof or 0,
				(counts.blockTop or 0) + (counts.shore or 0),
				stats.surfaceSplits
			)
		)
	end

	gather.folder.Name = folderName
	gather.folder.Parent = gatherRoot
	folder.Parent = levelRoot
	layerFolders[number] = folder
	totalParts += stats.parts

	local kind = if info.kind ~= nil then string.format(", Typ %s", info.kind) else ""
	print(
		string.format(
			"%s Level %q (Ebene %d%s) gebaut: %d x %d Felder, %d Bauteile (%d aus dem Kit, %d Platzhalter, %d unsichtbare Markierungen, %d durch Zusammenfassen gespart), %d Sammelstellen.",
			LOG_PREFIX,
			info.levelName,
			number,
			kind,
			level.width,
			level.height,
			stats.parts,
			stats.fromKit,
			stats.placeholders,
			stats.markers,
			stats.mergedAway,
			gather.assigned
		)
	)

	-- Aufbau über mehrere Frames verteilen.
	if index < #plan.order then
		pause()
	end
end

-- Neue Figuren erscheinen nur am Start der untersten Ebene; alle anderen SpawnLocations sind aus (sonst wählte
-- Roblox zufällig eine davon). Andere Ebenen erreicht man über LayerWorld.
for number, folder in layerFolders do
	-- Auch SpawnLocations, die ein Kit-Modell mitbringen.
	for _, instance in folder:GetDescendants() do
		if instance:IsA("SpawnLocation") then
			instance.Enabled = number == plan.startLayer
		end
	end
end

for _, oldName in { LEVEL_FOLDER_NAME, GatherNodeBuilder.folderName } do
	local old = Workspace:FindFirstChild(oldName)
	if old ~= nil then
		old:Destroy()
	end
end
levelRoot.Parent = Workspace
gatherRoot.Parent = Workspace
for _, folder in characterFolders do
	folder.Parent = EdgeWalls.folder()
end
LayerWorld.publish(layerFolders)

local modeName = if plan.mode == "theme"
	then string.format("Thema %d", plan.theme or 0)
	elseif plan.mode == "layer" then "Einzelebene"
	else "Entwicklungs-Level"
print(
	string.format(
		"%s Welt steht (%s): %d Ebenen, %d Bauteile, %d Instanzen, %.2f s Bauzeit über %d Frames.",
		LOG_PREFIX,
		modeName,
		#plan.order,
		totalParts,
		#levelRoot:GetDescendants() + #gatherRoot:GetDescendants(),
		os.clock() - startedAt,
		totalSlices
	)
)

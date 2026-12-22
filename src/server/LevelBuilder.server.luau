--!strict
-- LevelBuilder: baut beim Serverstart aus den ASCII-Levels die Welt aus verankerten Parts.
-- Was gebaut wird, entscheidet LayerWorld.plan (T-0053): alle Ebenen eines Themas nebeneinander, eine einzelne
-- Ebene oder das Entwicklungs-Level (data/world/layers.json bzw. Thema des Places, places.json).
-- Level-Text: ReplicatedStorage.Data.levels.<Name> (StringValue aus data/levels/<name>.txt)
-- Maße: ReplicatedStorage.Data.balance.world (aus data/balance/world.json)
-- Koordinaten: Levelmitte = Versatz der Ebene (bei nur einer Ebene der Weltursprung), Bodenoberkante bei
-- Y = 0, Reihe nach unten = +Z. Je Ebene ein Ordner Workspace.Level.Layer_NN und GatherNodes.Layer_NN.
-- Zeichen -> Bauteile: KitMapping; Bauen (Kit-Modell oder Platzhalter, mit Zusammenfassen): KitImporter.
-- Details: design/tech/architecture.md, Abschnitte „Level-Format und Aufbau“, „Ebenen im selben Server“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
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

local levelRoot = Instance.new("Folder")
levelRoot.Name = LEVEL_FOLDER_NAME
local gatherRoot = Instance.new("Folder")
gatherRoot.Name = GatherNodeBuilder.folderName
local layerFolders: { [number]: Folder } = {}
local totalParts, totalSlices = 0, 1
local sliceStartedAt = os.clock()

for index, number in plan.order do
	local info = plan.layers[number]
	local level = info.level
	local folderName = LayerWorld.folderName(number)
	local folder, stats =
		KitImporter.build(level, world, roots, folderName, { merge = true, origin = info.offset })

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
	if index < #plan.order and os.clock() - sliceStartedAt >= plan.config.buildSliceSeconds then
		task.wait()
		totalSlices += 1
		sliceStartedAt = os.clock()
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

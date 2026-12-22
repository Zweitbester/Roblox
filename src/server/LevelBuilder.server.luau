--!strict
-- LevelBuilder: baut beim Serverstart aus dem ASCII-Level eine Welt aus verankerten Parts.
-- Quelle: Ebenenliste data/world/layers.json (Ebene -> Typ -> Level), Auswahl, Parsen und Regelprüfung: LevelLoader;
-- Level-Text: ReplicatedStorage.Data.levels.<Name> (StringValue aus data/levels/<name>.txt)
-- Maße: ReplicatedStorage.Data.balance.world (aus data/balance/world.json)
-- Koordinaten: Levelmitte = Weltursprung, Bodenoberkante bei Y = 0, Reihe nach unten = +Z.
-- Zeichen -> Bauteile: KitMapping; Bauen (Kit-Modell oder Platzhalter, mit Zusammenfassen): KitImporter.
-- Details: design/tech/architecture.md, Abschnitte „Level-Format und Aufbau“ und „Modular-Kit“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local GatherNodeBuilder = require(script.Parent.GatherNodeBuilder)
local KitImporter = require(script.Parent.KitImporter)
local LevelLoader = require(script.Parent.LevelLoader)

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

local function readWorldConfig(): KitMapping.Config
	local raw: any = require(ReplicatedStorage.Data.balance.world)
	local config, err = KitMapping.readConfig(raw)
	if config == nil then
		error(failure(err or "data/balance/world.json ist ungültig."), 0)
	end
	return config
end

-- Welches Level gebaut wird, steht in data/world/layers.json (devLevel oder buildLayer).
local function loadLevel(): LevelLoader.Loaded
	local data = findChildOfClass(ReplicatedStorage, "Data", "Folder")
	local levels = findChildOfClass(data, "levels", "Folder")
	local worldData = findChildOfClass(data, "world", "Folder")
	local function readModule(name: string): any
		return require(findChildOfClass(worldData, name, "ModuleScript") :: ModuleScript)
	end
	local loaded, err = LevelLoader.load({
		layersRaw = readModule("layers"),
		settlementsRaw = readModule("settlements"),
		placesRaw = readModule("places"),
		levels = levels,
	})
	if loaded == nil then
		error(failure(err or "unbekannter Fehler"), 0)
	end
	return loaded
end

-- Erst alles prüfen und vollständig aufbauen, dann in einem Schritt einhängen:
-- Bei einem Fehler entsteht keine halbe Welt.
local world = readWorldConfig()
local loaded = loadLevel()
local level = loaded.level
local folder, stats =
	KitImporter.build(level, world, KitImporter.defaultRoots(), LEVEL_FOLDER_NAME, { merge = true })

-- Sammelstellen (Zeichen G): Linie und Stufe zuordnen und in Workspace.GatherNodes sammeln (T-0036).
local function buildGatherNodes(): GatherNodeBuilder.Result
	local data = findChildOfClass(ReplicatedStorage, "Data", "Folder")
	local worldData = findChildOfClass(data, "world", "Folder")
	local itemData = findChildOfClass(data, "items", "Folder")
	local function readModule(parent: Instance, name: string): any
		return require(findChildOfClass(parent, name, "ModuleScript") :: ModuleScript)
	end
	local result, err = GatherNodeBuilder.build(folder, level, loaded.layer, loaded.levelName, {
		gatherRaw = readModule(worldData, "layerGather"),
		materialsRaw = readModule(itemData, "materials"),
		placesRaw = readModule(worldData, "places"),
	})
	if result == nil then
		error(failure("Sammelstellen: " .. (err or "unbekannter Fehler")), 0)
	end
	return result
end
local gather = buildGatherNodes()
for _, cell in gather.unassigned do
	warn(
		string.format(
			"%s Sammelstelle in Spalte %d, Reihe %d liegt in keiner Zone von data/world/layerGather.json und wurde nicht gebaut.",
			LOG_PREFIX,
			cell.column,
			cell.row
		)
	)
end

for _, oldName in { LEVEL_FOLDER_NAME, GatherNodeBuilder.folderName } do
	local old = Workspace:FindFirstChild(oldName)
	if old ~= nil then
		old:Destroy()
	end
end
folder.Parent = Workspace
gather.folder.Parent = Workspace

local layerInfo = ""
if loaded.layer ~= nil and loaded.kind ~= nil then
	layerInfo = string.format(" (Ebene %d, Typ %s)", loaded.layer, loaded.kind)
end
local summary = string.format(
	"%s Level %q%s gebaut: %d x %d Felder, %d Bauteile (%d aus dem Kit, %d Platzhalter, %d unsichtbare Markierungen, %d durch Zusammenfassen gespart), %d Sammelstellen.",
	LOG_PREFIX,
	loaded.levelName,
	layerInfo,
	level.width,
	level.height,
	stats.parts,
	stats.fromKit,
	stats.placeholders,
	stats.markers,
	stats.mergedAway,
	gather.assigned
)
print(summary)

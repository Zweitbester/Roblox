--!strict
-- LevelBuilder: baut beim Serverstart aus dem ASCII-Level eine Welt aus verankerten Parts.
-- Quelle: ReplicatedStorage.Data.levels.<LEVEL_NAME> (StringValue aus data/levels/<name>.txt)
-- Maße: ReplicatedStorage.Data.balance.world (aus data/balance/world.json)
-- Koordinaten: Levelmitte = Weltursprung, Bodenoberkante bei Y = 0, Reihe nach unten = +Z.
-- Zeichen -> Bauteile: KitMapping; Bauen (Kit-Modell oder Platzhalter): KitImporter.
-- Details: design/tech/architecture.md, Abschnitte „Level-Format und Aufbau“ und „Modular-Kit“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local KitImporter = require(ServerScriptService.Server.KitImporter)

local LEVEL_NAME = "testwelt"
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

local function readLevel(): LevelParser.Level
	local data = findChildOfClass(ReplicatedStorage, "Data", "Folder")
	local levels = findChildOfClass(data, "levels", "Folder")
	local source = findChildOfClass(levels, LEVEL_NAME, "StringValue") :: StringValue
	local level, err = LevelParser.parse(source.Value)
	if level == nil then
		local reason = err or "unbekannter Fehler"
		error(failure(string.format("Level %q ist ungültig: %s", LEVEL_NAME, reason)), 0)
	end
	return level
end

-- Erst alles prüfen und vollständig aufbauen, dann in einem Schritt einhängen:
-- Bei einem Fehler entsteht keine halbe Welt.
local world = readWorldConfig()
local level = readLevel()
local folder, stats = KitImporter.build(level, world, KitImporter.defaultRoots(), LEVEL_FOLDER_NAME)

local oldFolder = Workspace:FindFirstChild(LEVEL_FOLDER_NAME)
if oldFolder ~= nil then
	oldFolder:Destroy()
end
folder.Parent = Workspace

local summary = string.format(
	"%s Level %q gebaut: %d x %d Felder, %d Bauteile (%d aus dem Kit, %d Platzhalter).",
	LOG_PREFIX,
	LEVEL_NAME,
	level.width,
	level.height,
	stats.parts,
	stats.fromKit,
	stats.placeholders
)
print(summary)

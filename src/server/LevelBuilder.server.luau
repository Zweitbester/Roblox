--!strict
-- LevelBuilder: baut beim Serverstart aus dem ASCII-Level eine Welt aus verankerten Parts.
-- Quelle: ReplicatedStorage.Data.levels.<LEVEL_NAME> (StringValue aus data/levels/<name>.txt)
-- Maße: ReplicatedStorage.Data.balance.world (aus data/balance/world.json)
-- Koordinaten: Levelmitte = Weltursprung, Bodenoberkante bei Y = 0, Reihe nach unten = +Z.
-- Details: design/tech/architecture.md, Abschnitt „Level-Format und Aufbau“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local LEVEL_NAME = "testwelt"
local LEVEL_FOLDER_NAME = "Level"
local LOG_PREFIX = "[LevelBuilder]"

type WorldConfig = {
	cellSize: number,
	floorThickness: number,
	wallHeight: number,
	stepHeight: number,
}

type PartStyle = {
	color: BrickColor,
	material: Enum.Material,
}

local WORLD_KEYS: { string } = { "cellSize", "floorThickness", "wallHeight", "stepHeight" }

-- Nur zur Unterscheidung im Test, kein Art-Style.
local STYLE: { [string]: PartStyle } = {
	floor = { color = BrickColor.new("Medium stone grey"), material = Enum.Material.Concrete },
	spawn = { color = BrickColor.new("Bright green"), material = Enum.Material.SmoothPlastic },
	wall = { color = BrickColor.new("Dark stone grey"), material = Enum.Material.Brick },
	block = { color = BrickColor.new("Bright orange"), material = Enum.Material.Wood },
}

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

local function readWorldConfig(): WorldConfig
	local raw: any = require(ReplicatedStorage.Data.balance.world)
	if typeof(raw) ~= "table" then
		error(failure("data/balance/world.json enthält keine Tabelle."), 0)
	end
	for _, key in WORLD_KEYS do
		local value = raw[key]
		if typeof(value) ~= "number" or value <= 0 then
			local message = string.format(
				"data/balance/world.json: %q muss eine Zahl größer 0 sein (ist %s).",
				key,
				tostring(value)
			)
			error(failure(message), 0)
		end
	end
	return {
		cellSize = raw.cellSize,
		floorThickness = raw.floorThickness,
		wallHeight = raw.wallHeight,
		stepHeight = raw.stepHeight,
	}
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

local function applyStyle(
	part: BasePart,
	style: PartStyle,
	name: string,
	size: Vector3,
	position: Vector3
)
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.Position = position
	part.BrickColor = style.color
	part.Material = style.material
end

local function buildLevel(level: LevelParser.Level, world: WorldConfig): Folder
	local folder = Instance.new("Folder")
	folder.Name = LEVEL_FOLDER_NAME

	-- Mitte des Rasters liegt im Ursprung.
	local centerColumn = (level.width + 1) / 2
	local centerRow = (level.height + 1) / 2
	local floorSize = Vector3.new(world.cellSize, world.floorThickness, world.cellSize)

	for _, cell in level.cells do
		local x = (cell.column - centerColumn) * world.cellSize
		local z = (cell.row - centerRow) * world.cellSize
		local cellName = string.format("%d_%d", cell.column, cell.row)
		local floorPosition = Vector3.new(x, -world.floorThickness / 2, z)

		-- Jedes Feld hat Boden; der Spielerstart ist selbst die Bodenplatte.
		if cell.kind == "spawn" then
			local spawnLocation = Instance.new("SpawnLocation")
			applyStyle(spawnLocation, STYLE.spawn, "Spawn_" .. cellName, floorSize, floorPosition)
			spawnLocation.Neutral = true
			spawnLocation.Parent = folder
		else
			local floor = Instance.new("Part")
			applyStyle(floor, STYLE.floor, "Floor_" .. cellName, floorSize, floorPosition)
			floor.Parent = folder
		end

		-- Aufbauten stehen auf der Bodenoberkante (Y = 0).
		local height = 0
		local style = STYLE.floor
		local prefix = ""
		if cell.kind == "wall" then
			height = world.wallHeight
			style = STYLE.wall
			prefix = "Wall_"
		elseif cell.kind == "block" then
			height = cell.steps * world.stepHeight
			style = STYLE.block
			prefix = "Block_"
		end
		if height > 0 then
			local part = Instance.new("Part")
			local size = Vector3.new(world.cellSize, height, world.cellSize)
			applyStyle(part, style, prefix .. cellName, size, Vector3.new(x, height / 2, z))
			part.Parent = folder
		end
	end

	return folder
end

-- Erst alles prüfen und vollständig aufbauen, dann in einem Schritt einhängen:
-- Bei einem Fehler entsteht keine halbe Welt.
local world = readWorldConfig()
local level = readLevel()
local folder = buildLevel(level, world)

local oldFolder = Workspace:FindFirstChild(LEVEL_FOLDER_NAME)
if oldFolder ~= nil then
	oldFolder:Destroy()
end
folder.Parent = Workspace

local summary = string.format(
	"%s Level %q gebaut: %d x %d Felder, %d Parts.",
	LOG_PREFIX,
	LEVEL_NAME,
	level.width,
	level.height,
	#folder:GetChildren()
)
print(summary)

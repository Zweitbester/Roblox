--!strict
-- Tests für Shared.CrownRules (T-0060): Sperren über Wandkronen decken jede Wand und sonst nichts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local CrownRules = require(ReplicatedStorage.Shared.CrownRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local JUMP_STUDS = 7.2 -- Standardsprung

local data = ReplicatedStorage.Data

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

tests["Lage: beginnt auf der Wandkrone, Mitte wie die Wand"] = function()
	local boxes = CrownRules.boxes(parseOk("##P.#"), worldConfig())
	Expect.equal(#boxes, 2, "zwei Wandstücke")
	local first = boxes[1]
	Expect.equal(first.width, 2, "zusammengefasst")
	Expect.equal(first.size, Vector3.new(16, 48, 8), "Größe")
	Expect.equal(first.center, Vector3.new(-12, 36, 0), "Lage")
	Expect.equal(first.center.Y - first.size.Y / 2, 12, "Unterkante = Wandhöhe")
end

tests["Baumfelder ohne Wand bekommen keine Sperre"] = function()
	local boxes = CrownRules.boxes(
		parseOk("##P.#"),
		worldConfig(),
		function(cell: LevelParser.Cell): boolean
			return cell.column == 5
		end
	)
	Expect.equal(#boxes, 1, "nur die linke Wand")
end

tests["alle Wald-Ebenen: jede Wand gedeckt, nie Boden oder Blöcke, höher als jeder Sprung"] = function()
	local config = worldConfig()
	local layers: any = require(data.world.layers) :: any
	for _, entry in layers.layers do
		local source = data.levels:FindFirstChild(entry.level)
		assert(source and source:IsA("StringValue"), entry.level .. " fehlt")
		local level = parseOk(source.Value)
		local covered: { [string]: boolean } = {}
		for _, box in CrownRules.boxes(level, config) do
			for row = box.row, box.row + box.depth - 1 do
				for column = box.column, box.column + box.width - 1 do
					covered[column .. "/" .. row] = true
				end
			end
		end
		local highest = config.waystoneHeight
		for _, cell in level.cells do
			local label = string.format("%s: Feld %d/%d", entry.level, cell.column, cell.row)
			Expect.equal(
				covered[cell.column .. "/" .. cell.row] == true,
				cell.kind == "wall",
				label
			)
			highest = math.max(highest, cell.steps * config.stepHeight)
		end
		Expect.truthy(
			highest + JUMP_STUDS < config.wallHeight + config.crownHeight,
			entry.level .. ": Sprung vom höchsten Block reicht nicht darüber"
		)
	end
end

return tests

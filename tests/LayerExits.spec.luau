--!strict
-- Tests für ReplicatedStorage.Shared.LayerExits (Auslösebereiche, Ziele, Abklingzeit, Rand, T-0053).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LayerArrival = require(ReplicatedStorage.Shared.LayerArrival)
local LayerExits = require(ReplicatedStorage.Shared.LayerExits)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local CELL = 8
local LEVELS = {
	"wald01_lindenrast",
	"wald02_birkenallee",
	"wald03_pilzgrund",
	"wald04_raeuberschlucht",
	"wald05_dornenhecken",
	"wald06_nachtforst",
	"wald07_keilersuhle",
	"wald08_hexenhain",
	"wald09_wipfelweg",
	"wald10_eichenthron",
}

local function realConfig(): LayerExits.Config
	local module = ReplicatedStorage.Data.balance:FindFirstChild("world")
	assert(module and module:IsA("ModuleScript"), "data/balance/world.json fehlt")
	local config, err = LayerExits.readConfig(require(module) :: any)
	assert(config, tostring(err))
	return config
end

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

local function testConfig(): LayerExits.Config
	local config = table.clone(realConfig())
	config.depthCells = 1.5
	config.portalMarginCells = 0.5
	config.travelCooldownSeconds = 3
	config.hintCooldownSeconds = 8
	return config
end

tests["Werte: Tiefe über 2 Felder und zu tiefe Rettungshöhe werden abgelehnt"] = function()
	local module = ReplicatedStorage.Data.balance:FindFirstChild("world") :: ModuleScript
	local raw = table.clone(require(module) :: any)
	raw.exitTriggerDepthCells = 2.5
	Expect.isNil(LayerExits.readConfig(raw), "Tiefe")
	raw.exitTriggerDepthCells = 2
	raw.fallRescueY = -(raw.edgeWallDepth + 1)
	Expect.isNil(LayerExits.readConfig(raw), "Rettungshöhe")
end

tests["Ausgang: ganze Breite der Öffnung, von der Kante nach innen"] = function()
	-- 5 x 4 Felder, "<" links über 2 Reihen, ">" rechts; Versatz 100 / 200.
	local level = parseOk(table.concat({ "#####", "<...>", "<.P.>", "#####" }, "\n"))
	local zones = LayerExits.zones(level, CELL, Vector3.new(100, 0, 200), testConfig())
	Expect.equal(#zones, 2, "Anzahl")
	local up, down = zones[1].bounds, zones[2].bounds
	Expect.equal(down.minX, 80, "linke Kante")
	Expect.equal(down.maxX, 92, "1,5 Felder tief")
	Expect.equal(down.minZ, 192, "oben")
	Expect.equal(down.maxZ, 208, "unten: beide Felder")
	Expect.equal(up.minX, 108, "rechts nach innen")
	Expect.equal(up.maxX, 120, "rechte Kante")
	Expect.equal(LayerExits.zoneAt(zones, Vector3.new(81, 50, 207)), "exitDown", "Ecke")
	Expect.equal(LayerExits.zoneAt(zones, Vector3.new(119, 3, 193)), "exitUp", "rechts")
	Expect.isNil(LayerExits.zoneAt(zones, Vector3.new(100, 3, 200)), "Mitte")
end

tests["Portal mit Rand, Themen-Tor nur auf seinen Feldern"] = function()
	local level = parseOk(table.concat({ ".TT.", ".P..", ".O..", "...." }, "\n"))
	local zones = LayerExits.zones(level, CELL, Vector3.zero, testConfig())
	Expect.equal(LayerExits.zoneAt(zones, Vector3.new(0, 0, -12)), "themeGate", "Tor")
	Expect.isNil(LayerExits.zoneAt(zones, Vector3.new(0, 0, -7)), "vor dem Tor")
	Expect.equal(LayerExits.zoneAt(zones, Vector3.new(-11, 0, 4)), "portal", "Rand des Portals")
end

tests["Ziel: > führt hinauf, < hinab; Portal und Tor haben keins"] = function()
	local layer, destination = LayerExits.target("exitUp", 4)
	Expect.equal(layer, 5, "hinauf")
	Expect.equal(destination, "exitDown", "Ankunft")
	layer, destination = LayerExits.target("exitDown", 4)
	Expect.equal(layer, 3, "hinab")
	Expect.equal(destination, "exitUp", "Ankunft")
	Expect.isNil(LayerExits.target("portal", 1), "Portal")
	Expect.isNil(LayerExits.target("themeGate", 10), "Tor")
end

tests["Abklingzeit: Ausgang erst wieder danach, Hinweis nur beim Betreten"] = function()
	local config = testConfig()
	local state = LayerExits.newState()
	Expect.equal(LayerExits.step(state, "exitUp", 10, config), "travel", "erster Takt")
	Expect.isNil(LayerExits.step(state, "exitUp", 11, config), "Abklingzeit")
	Expect.isNil(LayerExits.step(state, nil, 12, config), "draußen")
	Expect.equal(LayerExits.step(state, "exitDown", 13, config), "travel", "danach")
	Expect.equal(LayerExits.step(state, "portal", 20, config), "hint", "betreten")
	Expect.isNil(LayerExits.step(state, "portal", 40, config), "stehen bleiben")
	LayerExits.step(state, nil, 41, config)
	Expect.equal(LayerExits.step(state, "portal", 42, config), "hint", "erneut betreten")
	LayerExits.step(state, nil, 43, config)
	Expect.isNil(LayerExits.step(state, "portal", 44, config), "zu oft")
end

tests["Randwände schließen die Karte, Weg bis zur Kante"] = function()
	local config = testConfig()
	local level = parseOk("P...\n....")
	local map = LayerExits.mapBounds(level, CELL, Vector3.zero)
	local boxes = LayerExits.wallBoxes(map, config)
	Expect.equal(#boxes, 4, "Anzahl")
	Expect.equal(boxes[1].center.X + boxes[1].size.X / 2, -16, "links bündig")
	Expect.equal(boxes[2].center.X - boxes[2].size.X / 2, 16, "rechts bündig")
	Expect.equal(boxes[3].center.Z + boxes[3].size.Z / 2, -8, "oben bündig")
	Expect.equal(boxes[4].center.Z - boxes[4].size.Z / 2, 8, "unten bündig")
	Expect.equal(boxes[1].center.Y + boxes[1].size.Y / 2, config.wallHeight, "Oberkante")
	Expect.equal(
		LayerExits.edgeDistance(map, Vector3.new(10, 3, 0), Vector3.new(1, 0, 0)),
		6,
		"rechts"
	)
	Expect.equal(
		LayerExits.edgeDistance(map, Vector3.new(0, 3, 0), Vector3.new(0, 0, -1)),
		8,
		"oben"
	)
	Expect.isNil(LayerExits.edgeDistance(map, Vector3.zero, Vector3.zero), "ohne Richtung")
end

tests["echte Ebenen 1-10: keine Ankunft liegt in einem Auslösebereich"] = function()
	local config = realConfig()
	for index, name in LEVELS do
		local source = ReplicatedStorage.Data.levels:FindFirstChild(name)
		assert(source and source:IsA("StringValue"), "Datei fehlt: " .. name)
		local level = parseOk(source.Value)
		local zones = LayerExits.zones(level, CELL, Vector3.zero, config)
		local destinations: { LayerArrival.Destination } = { "start", "returnPoint" }
		if index > 1 then
			table.insert(destinations, "exitDown")
		end
		if index < #LEVELS then
			table.insert(destinations, "exitUp")
		end
		for _, destination in destinations do
			local arrival, err = LayerArrival.find(level, destination, 3)
			assert(arrival, name .. " " .. destination .. ": " .. tostring(err))
			local position = Vector3.new(
				(arrival.column - (level.width + 1) / 2) * CELL,
				0,
				(arrival.row - (level.height + 1) / 2) * CELL
			)
			Expect.isNil(LayerExits.zoneAt(zones, position), name .. " " .. destination)
		end
		for _, exits in { level.exitsDown, level.exitsUp } do
			for _, cell in exits do
				local center = Vector3.new(
					(cell.column - (level.width + 1) / 2) * CELL,
					0,
					(cell.row - (level.height + 1) / 2) * CELL
				)
				Expect.truthy(LayerExits.zoneAt(zones, center), name .. ": Ausgangsfeld abgedeckt")
			end
		end
	end
end

return tests

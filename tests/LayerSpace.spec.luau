--!strict
-- Tests für ReplicatedStorage.Shared.LayerSpace (Versatz je Ebene, Position -> Ebene, T-0053).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LayerSpace = require(ReplicatedStorage.Shared.LayerSpace)

local tests: { [string]: () -> () } = {}

local CONFIG: LayerSpace.Config = {
	spacingStuds = 1536,
	columns = 4,
	arrivalDistanceCells = 3,
	buildSliceSeconds = 0.03,
}
local LAYERS = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }
-- Halbe Kantenlänge einer Ebene (64 Felder zu 8 Studs).
local HALF_LAYER = 256

local function offsetOf(space: LayerSpace.Space, layer: number): Vector3
	local offset = LayerSpace.offsetOf(space, layer)
	assert(offset, "kein Versatz für Ebene " .. layer)
	return offset
end

tests["Raster: kompakt um den Ursprung, zeilenweise, ohne Höhenversatz"] = function()
	local space = LayerSpace.grid(LAYERS, CONFIG)
	Expect.equal(offsetOf(space, 1), Vector3.new(-2304, 0, -1536), "Ebene 1 links oben")
	Expect.equal(offsetOf(space, 4), Vector3.new(2304, 0, -1536), "Ebene 4 rechts oben")
	Expect.equal(offsetOf(space, 5), Vector3.new(-2304, 0, 0), "Ebene 5 neue Reihe")
	Expect.equal(offsetOf(space, 10), Vector3.new(-768, 0, 1536), "Ebene 10")
	Expect.isNil(LayerSpace.offsetOf(space, 11), "fremde Ebene")
end

tests["Nachbarebenen halten mindestens den Abstand"] = function()
	local space = LayerSpace.grid(LAYERS, CONFIG)
	for _, first in LAYERS do
		for _, second in LAYERS do
			if first ~= second then
				local delta = offsetOf(space, first) - offsetOf(space, second)
				Expect.truthy(
					math.max(math.abs(delta.X), math.abs(delta.Z)) >= CONFIG.spacingStuds,
					string.format("Ebenen %d und %d", first, second)
				)
			end
		end
	end
end

tests["Position -> Ebene: Mitte und Ecken jeder Ebene, die Höhe zählt nicht"] = function()
	local space = LayerSpace.grid(LAYERS, CONFIG)
	for _, layer in LAYERS do
		local offset = offsetOf(space, layer)
		for _, x in { -HALF_LAYER, 0, HALF_LAYER } do
			for _, z in { -HALF_LAYER, 0, HALF_LAYER } do
				Expect.equal(
					LayerSpace.layerAt(space, offset + Vector3.new(x, -400, z)),
					layer,
					"Ebene " .. layer
				)
			end
		end
	end
end

tests["Position -> Ebene: außerhalb aller Ebenen und keine Zahl ergeben nil"] = function()
	local space = LayerSpace.grid(LAYERS, CONFIG)
	Expect.isNil(LayerSpace.layerAt(space, Vector3.new(10000, 0, 0)), "weit weg")
	-- Freie Plätze 11 und 12 des Rasters.
	Expect.isNil(LayerSpace.layerAt(space, Vector3.new(2304, 0, 1536)), "leerer Platz")
	Expect.isNil(LayerSpace.layerAt(space, Vector3.new(0 / 0, 0, 0)), "nan")
end

tests["eine einzelne Ebene liegt im Ursprung und gilt überall"] = function()
	local space = LayerSpace.single(7)
	Expect.equal(offsetOf(space, 7), Vector3.zero, "Versatz")
	Expect.equal(LayerSpace.layerAt(space, Vector3.new(99999, 5, -99999)), 7, "überall")
end

tests["ungültige Werte werden mit dem Schlüssel gemeldet"] = function()
	local good = {
		layerSpacingStuds = 1536,
		layerGridColumns = 4,
		arrivalDistanceCells = 3,
		buildSliceSeconds = 0.03,
	}
	Expect.truthy(LayerSpace.readConfig(good), "gültig")
	for key in good do
		for _, value in { 0, -1, "4" } do
			local raw: any = table.clone(good)
			raw[key] = value
			local config, err = LayerSpace.readConfig(raw)
			Expect.isNil(config, key)
			Expect.contains(err, key, "Meldung")
		end
	end
end

tests["echte Werte: Lücke größer als die Streaming-Reichweite, Koordinaten bleiben klein"] = function()
	local world: any = require(ReplicatedStorage.Data.balance.world)
	local config, err = LayerSpace.readConfig(world)
	Expect.isNil(err, "world.json")
	assert(config, "Werte fehlen")
	local extent = world.mapGridSize * world.cellSize
	-- StreamingTargetRadius in default.project.json (768); der Abgleich mit der Datei: check_balance_data.py.
	Expect.truthy(config.spacingStuds - extent >= 768 + 128, "Lücke zwischen den Ebenen")
	local space = LayerSpace.grid(LAYERS, config)
	for _, layer in LAYERS do
		local offset = offsetOf(space, layer)
		Expect.truthy(
			math.max(math.abs(offset.X), math.abs(offset.Z)) + extent / 2 <= 5000,
			"nah am Ursprung: " .. layer
		)
	end
end

return tests

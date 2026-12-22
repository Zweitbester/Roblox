--!strict
-- LayerSpace: wo welche Ebene im Raum liegt (T-0053). Ein Place baut alle Ebenen seines Themas gleichzeitig,
-- jede um einen eigenen Versatz (nur X/Z) verschoben, in einem kompakten Raster um den Weltursprung (kleine
-- Koordinaten, damit die Gleitkomma-Genauigkeit reicht).
-- Position -> Ebene: LayerSpace.layerAt, Ebene -> Versatz: LayerSpace.offsetOf. Werte: data/balance/world.json.
-- Rein (keine Roblox-Dienste); Tests: tests/LayerSpace.spec.luau.

export type Config = {
	spacingStuds: number, -- Abstand der Ebenen-Mitten in X und Z
	columns: number, -- höchste Zahl Ebenen nebeneinander
	arrivalDistanceCells: number, -- Ankunft mindestens so viele Felder vom Ausgang entfernt (LayerArrival)
	buildSliceSeconds: number, -- Aufbau: nach so viel Rechenzeit einen Frame abgeben
}

export type Space = {
	spacing: number?, -- nil: nur eine Ebene, sie gilt überall
	layers: { number }, -- aufsteigend
	offsets: { [number]: Vector3 },
}

local LayerSpace = {}

local function isPositive(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

local function isCount(value: any): boolean
	return isPositive(value) and value % 1 == 0
end

-- Prüft die Ebenen-Werte aus data/balance/world.json. Fehler: (nil, Meldung).
function LayerSpace.readConfig(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "data/balance/world.json enthält keine Tabelle."
	end
	for _, key in { "layerSpacingStuds", "buildSliceSeconds" } do
		if not isPositive(raw[key]) then
			return nil,
				string.format("data/balance/world.json: %q muss eine Zahl größer 0 sein.", key)
		end
	end
	for _, key in { "layerGridColumns", "arrivalDistanceCells" } do
		if not isCount(raw[key]) then
			return nil,
				string.format("data/balance/world.json: %q muss eine ganze Zahl ab 1 sein.", key)
		end
	end
	return {
		spacingStuds = raw.layerSpacingStuds,
		columns = raw.layerGridColumns,
		arrivalDistanceCells = raw.arrivalDistanceCells,
		buildSliceSeconds = raw.buildSliceSeconds,
	},
		nil
end

-- Eine einzige Ebene um den Ursprung (Testwelt, Einzelebenen-Modus): jede Position gehört zu ihr.
function LayerSpace.single(layer: number): Space
	return { spacing = nil, layers = { layer }, offsets = { [layer] = Vector3.zero } }
end

-- Mehrere Ebenen zeilenweise in einem um den Ursprung zentrierten Raster (kleinste Ebene links oben).
function LayerSpace.grid(layers: { number }, config: Config): Space
	local sorted = table.clone(layers)
	table.sort(sorted)
	local columns = math.min(config.columns, #sorted)
	local rows = math.ceil(#sorted / config.columns)
	local offsets: { [number]: Vector3 } = {}
	for index, layer in sorted do
		local column = (index - 1) % config.columns
		local row = (index - 1) // config.columns
		offsets[layer] = Vector3.new(
			(column - (columns - 1) / 2) * config.spacingStuds,
			0,
			(row - (rows - 1) / 2) * config.spacingStuds
		)
	end
	return { spacing = config.spacingStuds, layers = sorted, offsets = offsets }
end

-- Versatz der Ebene; nil, wenn sie in diesem Raum nicht liegt.
function LayerSpace.offsetOf(space: Space, layer: number): Vector3?
	return space.offsets[layer]
end

-- Ebene, in deren Rasterzelle (Kantenlänge spacing um den Versatz) die Position liegt. Die Höhe zählt nicht.
-- nil: außerhalb aller Zellen oder keine gültige Zahl.
function LayerSpace.layerAt(space: Space, position: Vector3): number?
	local spacing = space.spacing
	if spacing == nil then
		return space.layers[1]
	end
	local half = spacing / 2
	for _, layer in space.layers do
		local offset = space.offsets[layer]
		if math.abs(position.X - offset.X) <= half and math.abs(position.Z - offset.Z) <= half then
			return layer
		end
	end
	return nil
end

return LayerSpace

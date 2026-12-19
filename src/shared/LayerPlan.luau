--!strict
-- LayerPlan: die Ebenenliste (Ebene -> Typ -> Level-Datei) aus data/world/layers.json.
-- Rein: keine Roblox-Dienste; Tests in tests/LayerPlan.spec.luau (T-0024).
-- Der Typ jeder Ebene folgt aus dem Weltplan (design/world/world-plan.md) und wird beim Laden gegen
-- die Ebenennummer geprüft: Hauptstadt, Boss-Ebene, Wegstein-Ebene, Dorf (aus settlements.json), sonst normal.

local LevelParser = require(script.Parent.LevelParser)

export type Entry = {
	layer: number, -- globale Ebenennummer, 1-basiert
	kind: LevelParser.LayerKind,
	level: string, -- Dateiname in data/levels/ ohne ".txt"
}

export type Plan = {
	devLevel: string, -- Level, wenn buildLayer 0 ist (Entwicklung, keine Ebenenregeln)
	buildLayer: number, -- Ebene, die der LevelBuilder baut; 0 = devLevel
	entries: { Entry }, -- nach Ebene sortiert
	byLayer: { [number]: Entry },
}

export type Rules = {
	maxLayer: number, -- höchste gültige Ebene (Themen x Ebenen je Thema)
	layersPerTheme: number,
	villageLayers: { [number]: boolean }, -- Ebenen mit Dorf (aus settlements.json)
}

local SUPPORTED_VERSION = 1
-- Stellung innerhalb eines Themas (world-plan.md): 1 = Hauptstadt, letzte = Boss, 5 = Wegstein.
local CAPITAL_POSITION = 1
local WAYSTONE_POSITION = 5
local LEVEL_NAME_PATTERN = "^[%w_%-]+$"

local LayerPlan = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

local function isLevelName(value: any): boolean
	return type(value) == "string" and string.match(value, LEVEL_NAME_PATTERN) ~= nil
end

-- Der Typ, den der Weltplan für die Ebene vorgibt. Hauptstadt, Boss und Wegstein gehen dem Dorf vor.
function LayerPlan.expectedKind(
	layer: number,
	layersPerTheme: number,
	villageLayers: { [number]: boolean }
): LevelParser.LayerKind
	local position = (layer - 1) % layersPerTheme + 1
	if position == CAPITAL_POSITION then
		return "capital"
	elseif position == layersPerTheme then
		return "boss"
	elseif position == WAYSTONE_POSITION then
		return "waystone"
	elseif villageLayers[layer] == true then
		return "village"
	end
	return "normal"
end

-- Ebenen mit Dorf aus data/world/settlements.json (Einträge mit type "village"). Fehler: (nil, Meldung).
function LayerPlan.villageLayers(settlementsRaw: any): ({ [number]: boolean }?, string?)
	if type(settlementsRaw) ~= "table" then
		return nil, "settlements.json: enthält keine Liste"
	end
	local result: { [number]: boolean } = {}
	for index, settlement in settlementsRaw do
		if type(settlement) ~= "table" or not isWholeNumber(settlement.level) then
			return nil,
				string.format(
					"settlements.json: Eintrag %s hat keine ganze Zahl in level",
					tostring(index)
				)
		end
		if settlement.type == "village" then
			result[settlement.level] = true
		end
	end
	return result, nil
end

-- Prüft data/world/layers.json. Fehler: (nil, Meldung mit Ebene bzw. Eintrag).
function LayerPlan.load(raw: any, rules: Rules): (Plan?, string?)
	if type(raw) ~= "table" then
		return nil, "layers.json: enthält keine Tabelle"
	end
	if raw.version ~= SUPPORTED_VERSION then
		return nil,
			string.format(
				"layers.json: version %s wird nicht unterstützt (erwartet %d)",
				tostring(raw.version),
				SUPPORTED_VERSION
			)
	end
	if not isLevelName(raw.devLevel) then
		return nil,
			"layers.json: devLevel muss ein Level-Dateiname sein (Buchstaben, Ziffern, _ und -)"
	end
	local buildLayer = raw.buildLayer
	if not isWholeNumber(buildLayer) or buildLayer < 0 or buildLayer > rules.maxLayer then
		return nil,
			string.format(
				"layers.json: buildLayer muss eine ganze Zahl von 0 bis %d sein (ist %s)",
				rules.maxLayer,
				tostring(buildLayer)
			)
	end
	if type(raw.layers) ~= "table" then
		return nil, "layers.json: Feld layers fehlt"
	end

	local entries: { Entry } = {}
	local byLayer: { [number]: Entry } = {}
	local layerOfLevel: { [string]: number } = {}
	for index, item in raw.layers do
		local label = string.format("layers.json: Eintrag %s", tostring(index))
		if type(item) ~= "table" then
			return nil, label .. " ist keine Tabelle"
		end
		local layer = item.layer
		if not isWholeNumber(layer) or layer < 1 or layer > rules.maxLayer then
			return nil,
				string.format(
					"%s: layer muss eine ganze Zahl von 1 bis %d sein (ist %s)",
					label,
					rules.maxLayer,
					tostring(layer)
				)
		end
		if byLayer[layer] ~= nil then
			return nil, string.format("layers.json: Ebene %d steht mehrfach in der Liste", layer)
		end
		if not isLevelName(item.level) then
			return nil,
				string.format("layers.json: Ebene %d: level muss ein Level-Dateiname sein", layer)
		end
		local usedBy = layerOfLevel[item.level]
		if usedBy ~= nil then
			return nil,
				string.format(
					"layers.json: Level %q wird von Ebene %d und Ebene %d benutzt",
					item.level,
					usedBy,
					layer
				)
		end
		if not LevelParser.isLayerKind(item.kind) then
			return nil,
				string.format(
					"layers.json: Ebene %d: unbekannter Typ %s",
					layer,
					tostring(item.kind)
				)
		end
		local expected = LayerPlan.expectedKind(layer, rules.layersPerTheme, rules.villageLayers)
		if item.kind ~= expected then
			return nil,
				string.format(
					'layers.json: Ebene %d hat Typ "%s", der Weltplan verlangt "%s"',
					layer,
					item.kind,
					expected
				)
		end

		local entry: Entry = { layer = layer, kind = item.kind, level = item.level }
		table.insert(entries, entry)
		byLayer[layer] = entry
		layerOfLevel[item.level] = layer
	end
	table.sort(entries, function(a: Entry, b: Entry): boolean
		return a.layer < b.layer
	end)

	if buildLayer > 0 and byLayer[buildLayer] == nil then
		return nil,
			string.format("layers.json: buildLayer %d hat keinen Eintrag in layers", buildLayer)
	end

	return {
		devLevel = raw.devLevel,
		buildLayer = buildLayer,
		entries = entries,
		byLayer = byLayer,
	},
		nil
end

-- Was der LevelBuilder baut: (Levelname, Eintrag). Ohne buildLayer: (devLevel, nil).
function LayerPlan.selectBuild(plan: Plan): (string, Entry?)
	if plan.buildLayer == 0 then
		return plan.devLevel, nil
	end
	local entry = plan.byLayer[plan.buildLayer]
	if entry == nil then
		return plan.devLevel, nil
	end
	return entry.level, entry
end

return LayerPlan

--!strict
-- LevelLoader: wählt die zu bauenden Levels (Ebenenliste), liest die Texte, parst sie und prüft die
-- Ebenenregeln (LevelParser.checkRules), wenn ein Level zu einer Ebene gehört (T-0024).
-- Nimmt rohe Daten und einen Ordner mit StringValues entgegen, damit Tests ohne die echten Daten laufen.
-- loadWorld lädt alles, was ein Server baut (T-0053): ein ganzes Thema, eine Ebene oder das Entwicklungs-Level.
-- Tests: tests/LevelLoader.spec.luau. Details: design/tech/architecture.md, Abschnitt „Ebenenliste“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local LayerPlan = require(ReplicatedStorage.Shared.LayerPlan)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)

export type Inputs = {
	layersRaw: any, -- data/world/layers.json
	settlementsRaw: any, -- data/world/settlements.json
	placesRaw: any, -- data/world/places.json
	levels: Instance, -- Ordner mit einem StringValue je Level (data/levels/)
}

export type Loaded = {
	levelName: string,
	layer: number?, -- nil bei einem Entwicklungs-Level
	kind: LevelParser.LayerKind?, -- nil bei einem Entwicklungs-Level
	level: LevelParser.Level,
}

local LevelLoader = {}

export type World = {
	mode: LayerPlan.Mode,
	theme: number?, -- nur bei "theme"
	layers: { Loaded }, -- nach Ebene sortiert
}

type Context = {
	plan: LayerPlan.Plan,
	layersPerTheme: number,
}

local function readPlan(inputs: Inputs): (Context?, string?)
	local placeTable, placeError = PlaceRules.load(inputs.placesRaw)
	if placeTable == nil then
		return nil, placeError or "places.json ist ungültig"
	end
	local villageLayers, villageError = LayerPlan.villageLayers(inputs.settlementsRaw)
	if villageLayers == nil then
		return nil, villageError or "settlements.json ist ungültig"
	end
	local plan, planError = LayerPlan.load(inputs.layersRaw, {
		maxLayer = placeTable.themeCount * placeTable.levelsPerTheme,
		layersPerTheme = placeTable.levelsPerTheme,
		villageLayers = villageLayers,
	})
	if plan == nil then
		return nil, planError or "layers.json ist ungültig"
	end
	return { plan = plan, layersPerTheme = placeTable.levelsPerTheme }, nil
end

-- Liest, parst und prüft ein Level; entry = nil: Entwicklungs-Level ohne Ebenenregeln.
local function loadOne(
	levels: Instance,
	levelName: string,
	entry: LayerPlan.Entry?
): (Loaded?, string?)
	local source = levels:FindFirstChild(levelName)
	if source == nil or not source:IsA("StringValue") then
		return nil,
			string.format(
				"Level-Datei data/levels/%s.txt fehlt (StringValue %s.%s)",
				levelName,
				levels:GetFullName(),
				levelName
			)
	end

	local level, parseError = LevelParser.parse((source :: StringValue).Value)
	if level == nil then
		return nil,
			string.format(
				"Level %q ist ungültig: %s",
				levelName,
				parseError or "unbekannter Fehler"
			)
	end

	if entry ~= nil then
		local ok, ruleError = LevelParser.checkRules(level, entry.kind)
		if not ok then
			return nil,
				string.format(
					"Level %q (Ebene %d) verletzt die Ebenenregeln: %s",
					levelName,
					entry.layer,
					ruleError or "unbekannter Fehler"
				)
		end
	end

	return {
		levelName = levelName,
		layer = if entry ~= nil then entry.layer else nil,
		kind = if entry ~= nil then entry.kind else nil,
		level = level,
	},
		nil
end

-- Alles, was dieser Server baut. placeTheme: Thema des Places, 0 bei Entwicklung und Hub.
-- Ein Fehler in einem Level verwirft alle (keine halbe Welt). Fehler: (nil, Meldung ohne Präfix).
function LevelLoader.loadWorld(inputs: Inputs, placeTheme: number): (World?, string?)
	local context, contextError = readPlan(inputs)
	if context == nil then
		return nil, contextError
	end
	local selection, selectionError =
		LayerPlan.selectWorld(context.plan, placeTheme, context.layersPerTheme)
	if selection == nil then
		return nil, selectionError
	end
	local layers: { Loaded } = {}
	if selection.mode == "dev" then
		local loaded, err = loadOne(inputs.levels, context.plan.devLevel, nil)
		if loaded == nil then
			return nil, err
		end
		table.insert(layers, loaded)
	end
	for _, entry in selection.entries do
		local loaded, err = loadOne(inputs.levels, entry.level, entry)
		if loaded == nil then
			return nil, err
		end
		table.insert(layers, loaded)
	end
	return { mode = selection.mode, theme = selection.theme, layers = layers }, nil
end

return LevelLoader

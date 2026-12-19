--!strict
-- LevelLoader: wählt das zu bauende Level (Ebenenliste), liest den Text, parst ihn und prüft die
-- Ebenenregeln (LevelParser.checkRules), wenn das Level zu einer Ebene gehört (T-0024).
-- Nimmt rohe Daten und einen Ordner mit StringValues entgegen, damit Tests ohne die echten Daten laufen.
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

-- Fehler: (nil, Meldung ohne Präfix).
function LevelLoader.load(inputs: Inputs): (Loaded?, string?)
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

	local levelName, entry = LayerPlan.selectBuild(plan)
	local source = inputs.levels:FindFirstChild(levelName)
	if source == nil or not source:IsA("StringValue") then
		return nil,
			string.format(
				"Level-Datei data/levels/%s.txt fehlt (StringValue %s.%s)",
				levelName,
				inputs.levels:GetFullName(),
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

return LevelLoader

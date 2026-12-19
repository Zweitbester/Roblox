--!strict
-- GatherNodeBuilder: macht aus den Sammelstellen eines gebauten Levels (Zeichen „G“, Tag GatherNode) den
-- Ordner Workspace.GatherNodes (T-0036 Teil a). Vertrag mit dem GatherService (Teil b):
--  * Ordner `GatherNodes` direkt unter Workspace (immer vorhanden, bei einem Level ohne „G“ leer);
--  * jedes Kind ist eine Sammelstelle (Part oder, mit Kit-Modell, Model) mit den Attributen
--    `Line` (string, Rohstofflinie aus materials.json) und `Tier` (number, Themenstufe der Ebene);
--  * der Tag `GatherNode` bleibt erhalten, der Name ist `GatherNode_<Spalte>_<Reihe>`.
-- Zonen und Stufe: GatherRules (data/world/layerGather.json). Ein Feld ohne Zone ergibt keine Sammelstelle
-- (der Part wird entfernt) und steht im Ergebnis unter `unassigned`.
-- Tests: tests/GatherNodeBuilder.spec.luau. Details: design/tech/architecture.md, „Sammelstellen“.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GatherRules = require(ReplicatedStorage.Shared.GatherRules)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)
local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)

export type Inputs = {
	gatherRaw: any, -- data/world/layerGather.json
	materialsRaw: any, -- data/items/materials.json
	placesRaw: any, -- data/world/places.json
}

export type Result = {
	folder: Folder, -- noch nicht eingehängt
	assigned: number, -- Sammelstellen mit Linie und Stufe
	unassigned: { LevelParser.Cell }, -- Felder „G“ ohne Zone (nicht gebaut)
	tier: number,
}

local FOLDER_NAME = "GatherNodes"
local TAG = "GatherNode"
local ATTRIBUTE_LINE = "Line"
local ATTRIBUTE_TIER = "Tier"

local GatherNodeBuilder = {}

GatherNodeBuilder.folderName = FOLDER_NAME
GatherNodeBuilder.tag = TAG

local function cellKey(column: number, row: number): string
	return string.format("%d_%d", column, row)
end

-- Verschiebt die Sammelstellen aus levelFolder (vom KitImporter gebaut) in einen neuen Ordner und setzt
-- die Attribute. layer = nil: Entwicklungs-Level (Zonen unter dev im Levelnamen). Fehler: (nil, Meldung).
function GatherNodeBuilder.build(
	levelFolder: Folder,
	level: LevelParser.Level,
	layer: number?,
	levelName: string,
	inputs: Inputs
): (Result?, string?)
	local placeTable, placeError = PlaceRules.load(inputs.placesRaw)
	if placeTable == nil then
		return nil, placeError or "places.json ist ungültig"
	end
	local config, configError = GatherRules.load(inputs.gatherRaw, inputs.materialsRaw)
	if config == nil then
		return nil, configError or "layerGather.json ist ungültig"
	end
	local zones, tier, zoneError = GatherRules.zonesFor(config, placeTable, layer, levelName)
	if zones == nil or tier == nil then
		return nil, zoneError or "keine Sammel-Zonen"
	end
	local assigned, unassigned = GatherRules.assign(level.gatherNodes, zones, tier)

	-- Vorhandene Sammelstellen im Level nach Feld ordnen.
	local byCell: { [string]: Instance } = {}
	for _, child in levelFolder:GetChildren() do
		if CollectionService:HasTag(child, TAG) then
			local column, row = string.match(child.Name, "_(%d+)_(%d+)$")
			if column ~= nil and row ~= nil then
				byCell[cellKey(tonumber(column) :: number, tonumber(row) :: number)] = child
			end
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, entry in assigned do
		local node = byCell[cellKey(entry.column, entry.row)]
		if node == nil then
			folder:Destroy()
			return nil,
				string.format(
					"Sammelstelle in Spalte %d, Reihe %d fehlt im gebauten Level",
					entry.column,
					entry.row
				)
		end
		node:SetAttribute(ATTRIBUTE_LINE, entry.line)
		node:SetAttribute(ATTRIBUTE_TIER, entry.tier)
		node.Parent = folder
	end
	for _, cell in unassigned do
		local node = byCell[cellKey(cell.column, cell.row)]
		if node ~= nil then
			node:Destroy()
		end
	end

	return {
		folder = folder,
		assigned = #assigned,
		unassigned = unassigned,
		tier = tier,
	},
		nil
end

return GatherNodeBuilder

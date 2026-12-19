--!strict
-- CraftText: Anzeigetexte des Craftings (T-0029): Rezeptnamen, Zutatenzeilen, Qualität, Antwortcodes. Nur Darstellung;
-- alle Texte über UiText (data/localization/crafting.json), Gegenstandsnamen über ItemText.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local ItemText = require(script.Parent.ItemText)
local UiText = require(script.Parent.UiText)

local CraftText = {}

-- Name des Gegenstands, den das Rezept herstellt.
function CraftText.recipeName(recipe: CraftRules.Recipe): string
	return ItemText.instanceName({
		kind = "equipment",
		slot = recipe.slot,
		armorClass = recipe.armorClass,
	})
end

function CraftText.profession(id: string): string
	return UiText.get("craft.prof." .. id)
end

-- Zutatenzeile "Name vorhanden/nötig, …" (feste Reihenfolge nach Stapel-Id).
function CraftText.inputsLine(recipe: CraftRules.Recipe, have: (string) -> number): string
	local ids: { string } = {}
	for stackId in recipe.inputs do
		table.insert(ids, stackId)
	end
	table.sort(ids)
	local parts: { string } = {}
	for _, stackId in ids do
		table.insert(
			parts,
			UiText.get("craft.recipe.input", {
				name = ItemText.stackName(stackId),
				have = have(stackId),
				need = recipe.inputs[stackId],
			})
		)
	end
	return table.concat(parts, ", ")
end

-- Qualitätsname mit Symbol (Farbe nie allein): Anzeige in der Ergebniszeile.
function CraftText.quality(qualityId: string): string
	return ItemText.quality(qualityId)
end

-- Antwortcode des Servers als Text (unbekannter Code: "invalid"). Gegenstandscodes (noSpace …) kommen
-- aus dem Inventar-Text.
function CraftText.answer(code: string): string
	local key = "craft.answer." .. code
	local text = UiText.get(key)
	if text ~= key then
		return text
	end
	return ItemText.answer(code)
end

return CraftText

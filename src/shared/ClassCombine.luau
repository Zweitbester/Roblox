--!strict
-- ClassCombine: Klassen nach Rezept kombinieren (T-0028, classes.md „Kombinationsregeln“, D-0008 Punkt 4).
-- Beide Eingangsklassen müssen Meisterschaft haben und das Rezept muss bekannt sein; sie gehen in der
-- neuen Klasse auf (verlassen die Sammlung). Rein: Zeit und Gold kommen als Argument; Material, Prüfungen
-- und Einklangsstein liefert der Aufrufer als Wahrheitswerte (`met`), die der Server selbst bestimmt.
-- Tests: tests/ClassCombine.spec.luau.

local ClassCatalog = require(script.Parent.ClassCatalog)
local ClassState = require(script.Parent.ClassState)

local SECONDS_PER_DAY = 86400

-- Anforderungen jenseits von Gold und Stufe, die der Server nachweisen muss.
local REQUIREMENT_NAMES = { "themeMaterial", "soloExam", "attunementStone", "groupExam" }

export type Context = {
	level: number,
	gold: number,
	now: number, -- Unix-Sekunden
	met: { [string]: boolean }, -- erfüllte Anforderungen: themeMaterial, soloExam, attunementStone, groupExam
}

export type Plan = {
	recipe: ClassCatalog.Recipe,
	result: string,
	resultRarity: string,
	cost: ClassCatalog.CombineCost,
	required: { string }, -- Anforderungen, die der Aufrufer nachweisen und verbrauchen muss
}

-- Eintrag der Rezeptliste (Silhouette mit „?“ solange Rezept unbekannt).
export type RecipeView = {
	recipeId: string,
	result: string,
	inputs: { string },
	known: boolean,
	ready: boolean, -- beide Eingänge in der Sammlung auf Meisterschaft
}

local ClassCombine = {}

-- Namen der nachzuweisenden Anforderungen (Kopie).
function ClassCombine.requirementNames(): { string }
	return table.clone(REQUIREMENT_NAMES)
end

local function masteredInputs(
	catalog: ClassCatalog.Config,
	state: ClassState.State,
	recipe: ClassCatalog.Recipe
): number
	local count = 0
	for _, id in recipe.inputs do
		if ClassState.rankOf(catalog, state, id) >= catalog.combination.requiredInputRank then
			count += 1
		end
	end
	return count
end

-- Rezepte, die der Charakter sehen darf: bekannte immer, unbekannte erst, wenn ein Eingang gemeistert ist
-- (Silhouette). Reihenfolge: nach Rezept-Id.
function ClassCombine.visible(catalog: ClassCatalog.Config, state: ClassState.State): { RecipeView }
	local list: { RecipeView } = {}
	for _, recipeId in catalog.recipeIds do
		local recipe = catalog.recipes[recipeId]
		local known = state.recipes[recipeId] == true
		local mastered = masteredInputs(catalog, state, recipe)
		if known or mastered >= 1 then
			table.insert(list, {
				recipeId = recipeId,
				result = recipe.result,
				inputs = table.clone(recipe.inputs),
				known = known,
				ready = mastered == 2
					and ClassState.isLearned(state, recipe.inputs[1])
					and ClassState.isLearned(state, recipe.inputs[2]),
			})
		end
	end
	return list
end

-- Prüft eine Kombination. a und b sind die vom Spieler gewählten Eingänge (Reihenfolge egal), recipeId das
-- Rezept. Rückgabe: (Plan, nil) oder (nil, Code). Codes (in dieser Reihenfolge geprüft): "invalid",
-- "unknownRecipe", "inputsMismatch", "recipeUnknown" (Rezept noch nicht entdeckt), "notOwned",
-- "notMastered" (Rang unter Meisterschaft oder noch in Aneignung), "alreadyOwned" (Ergebnis schon in der
-- Sammlung), "tooLowLevel", "cooldown" (epische Kombination höchstens alle cooldownDays), "noGold",
-- "requirementMissing:<Name>".
function ClassCombine.check(
	catalog: ClassCatalog.Config,
	state: ClassState.State,
	a: any,
	b: any,
	recipeId: any,
	context: Context
): (Plan?, string?)
	if type(a) ~= "string" or type(b) ~= "string" or type(recipeId) ~= "string" then
		return nil, "invalid"
	end
	local recipe = catalog.recipes[recipeId]
	if recipe == nil then
		return nil, "unknownRecipe"
	end
	local same = (a == recipe.inputs[1] and b == recipe.inputs[2])
		or (a == recipe.inputs[2] and b == recipe.inputs[1])
	if not same then
		return nil, "inputsMismatch"
	end
	if state.recipes[recipeId] ~= true then
		return nil, "recipeUnknown"
	end
	for _, id in recipe.inputs do
		if state.owned[id] == nil then
			return nil, "notOwned"
		end
	end
	for _, id in recipe.inputs do
		if ClassState.rankOf(catalog, state, id) < catalog.combination.requiredInputRank then
			return nil, "notMastered"
		end
	end
	if state.owned[recipe.result] ~= nil then
		return nil, "alreadyOwned"
	end
	local resultInfo = catalog.classes[recipe.result]
	local cost = catalog.combination.costs[resultInfo.rarity]
	if context.level < cost.minLevel then
		return nil, "tooLowLevel"
	end
	if cost.cooldownDays > 0 and state.lastEpicCombineAt ~= nil then
		if context.now < state.lastEpicCombineAt + cost.cooldownDays * SECONDS_PER_DAY then
			return nil, "cooldown"
		end
	end
	if context.gold < cost.gold then
		return nil, "noGold"
	end
	local required: { string } = {}
	for _, name in REQUIREMENT_NAMES do
		local needed = false
		if name == "themeMaterial" then
			needed = cost.themeMaterial
		elseif name == "soloExam" then
			needed = cost.soloExam
		elseif name == "attunementStone" then
			needed = cost.attunementStone > 0
		elseif name == "groupExam" then
			needed = cost.groupExam
		end
		if needed then
			table.insert(required, name)
			if context.met[name] ~= true then
				return nil, "requirementMissing:" .. name
			end
		end
	end
	return {
		recipe = recipe,
		result = resultInfo.id,
		resultRarity = resultInfo.rarity,
		cost = cost,
		required = required,
	},
		nil
end

-- Führt die Kombination aus (nach check): Eingänge verlassen die Sammlung, das Ergebnis kommt voll gelernt
-- auf Rang 1. War eine Eingangsklasse Haupt- oder Nebenklasse, übernimmt das Ergebnis diese Rolle. Epische
-- Ergebnisse (Abklingzeit) merken sich `now`. Gold und Anforderungen zieht der Aufrufer ab.
function ClassCombine.apply(state: ClassState.State, plan: Plan, now: number): ClassState.State
	local updated = ClassState.copy(state)
	for _, id in plan.recipe.inputs do
		updated.owned[id] = nil
	end
	updated.owned[plan.result] = { kp = 0 }
	local inputs = plan.recipe.inputs
	local function isInput(id: string?): boolean
		return id ~= nil and (id == inputs[1] or id == inputs[2])
	end
	local main = updated.main
	local sub = updated.sub
	if isInput(main) then
		updated.main = plan.result
		if isInput(sub) then
			updated.sub = nil
		end
	elseif isInput(sub) then
		updated.sub = plan.result
	end
	if plan.cost.cooldownDays > 0 then
		updated.lastEpicCombineAt = now
	end
	return updated
end

return ClassCombine

--!strict
-- GatherActionRules: Regeln für Sammeln und Veredeln (T-0036 Teil b). Rein: keine Roblox-Dienste. Alle
-- Funktionen ändern ihre Eingaben nie; Änderungen am Inventar liefern einen neuen InventoryRules.State.
-- (Nicht zu verwechseln mit GatherRules aus Teil a: das ordnet Sammelstellen im Level einer Linie zu.)
-- Daten: data/items/materials.json (gathering, processing, lines) und data/balance/gathering.json.
-- Antwortcodes: invalidNode, noTool, toolTooLow, noSpace, nothing.
-- Tests: tests/GatherActionRules.spec.luau. Regeln: design/systems/items.md (Abschnitt Material).

local InventoryRules = require(script.Parent.InventoryRules)
local ItemCatalog = require(script.Parent.ItemCatalog)

export type Config = {
	tierMin: number,
	tierMax: number,
	lines: { [string]: { toolId: string, intermediate: string } },
	yieldMin: number,
	yieldMax: number,
	respawnSeconds: number,
	secondsPerNode: number,
	lossEveryGathers: number,
	toolMustReachTier: boolean,
	holdToleranceSeconds: number,
	minSecondsBetweenGathers: number,
	minSecondsBetweenProcessing: number,
	brokenYieldFactor: number,
	durabilityLoss: number,
}

export type Raw = {
	materials: any,
	gathering: any,
}

local GatherActionRules = {}

local DURABILITY_LOSS = 1 -- Punkte je Verlust (items.md: „1 Haltbarkeitspunkt“)

local function fail(message: string): (nil, string)
	return nil, message
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value and math.abs(value) ~= math.huge
end

local function isWhole(value: any): boolean
	return isNumber(value) and value % 1 == 0
end

-- Lädt und prüft die Daten. Fehler: (nil, Meldung).
function GatherActionRules.load(raw: Raw, items: ItemCatalog.Config): (Config?, string?)
	local materials, extra = raw.materials, raw.gathering
	if type(materials) ~= "table" or type(extra) ~= "table" then
		return fail("GatherActionRules: materials.json oder gathering.json fehlt")
	end
	local gathering = materials.gathering
	if
		type(gathering) ~= "table"
		or type(gathering.yieldPerNode) ~= "table"
		or not isWhole(gathering.yieldPerNode.min)
		or not isWhole(gathering.yieldPerNode.max)
		or gathering.yieldPerNode.min < 1
		or gathering.yieldPerNode.max < gathering.yieldPerNode.min
		or not isNumber(gathering.nodeRespawnSeconds)
		or gathering.nodeRespawnSeconds <= 0
		or not isNumber(gathering.secondsPerNode)
		or gathering.secondsPerNode <= 0
		or not isWhole(gathering.toolDurabilityLossEveryNGathers)
		or gathering.toolDurabilityLossEveryNGathers < 1
		or type(gathering.toolTierMustBeAtLeastMaterialTier) ~= "boolean"
	then
		return fail("materials.json: gathering ungültig")
	end
	local validation, tool = extra.validation, extra.tool
	if
		type(validation) ~= "table"
		or not isNumber(validation.holdToleranceSeconds)
		or not isNumber(validation.minSecondsBetweenGathers)
		or not isNumber(validation.minSecondsBetweenProcessing)
		or type(tool) ~= "table"
		or not isNumber(tool.brokenYieldFactor)
		or tool.brokenYieldFactor <= 0
		or tool.brokenYieldFactor > 1
	then
		return fail("gathering.json: validation oder tool ungültig")
	end
	local lines: { [string]: { toolId: string, intermediate: string } } = {}
	if type(materials.lines) ~= "table" then
		return fail("materials.json: lines fehlt")
	end
	for line, def in materials.lines do
		if
			type(def) ~= "table"
			or type(def.gatherTool) ~= "string"
			or not items.toolIds[def.gatherTool]
			or items.lines[line] ~= def.intermediate
		then
			return fail(
				string.format("materials.json: lines.%s passt nicht zum Katalog", tostring(line))
			)
		end
		lines[line] = { toolId = def.gatherTool, intermediate = def.intermediate }
	end
	return {
		tierMin = items.tierMin,
		tierMax = items.tierMax,
		lines = lines,
		yieldMin = gathering.yieldPerNode.min,
		yieldMax = gathering.yieldPerNode.max,
		respawnSeconds = gathering.nodeRespawnSeconds,
		secondsPerNode = gathering.secondsPerNode,
		lossEveryGathers = gathering.toolDurabilityLossEveryNGathers,
		toolMustReachTier = gathering.toolTierMustBeAtLeastMaterialTier,
		holdToleranceSeconds = validation.holdToleranceSeconds,
		minSecondsBetweenGathers = validation.minSecondsBetweenGathers,
		minSecondsBetweenProcessing = validation.minSecondsBetweenProcessing,
		brokenYieldFactor = tool.brokenYieldFactor,
		durabilityLoss = DURABILITY_LOSS,
	},
		nil
end

-- Sammelstelle ----------------------------------------------------------------------------------------------

-- True, wenn Line und Tier (Attribute des Parts) eine gültige Sammelstelle beschreiben.
function GatherActionRules.validNode(config: Config, line: any, tier: any): boolean
	return type(line) == "string"
		and config.lines[line] ~= nil
		and isWhole(tier)
		and tier >= config.tierMin
		and tier <= config.tierMax
end

function GatherActionRules.rawStackId(line: string, tier: number): string
	return ItemCatalog.stackId("raw", line, tier)
end

-- Wählt das Werkzeug: passende Art, Stufe >= Materialstufe; die niedrigste ausreichende Stufe, bei Gleichstand
-- die höhere Haltbarkeit. Rückgabe: (Werkzeug, "ok") oder (nil, "noTool" | "toolTooLow" | "invalidNode").
function GatherActionRules.pickTool(
	config: Config,
	state: InventoryRules.State,
	line: string,
	tier: number
): (ItemCatalog.Instance?, string)
	local def = config.lines[line]
	if def == nil then
		return nil, "invalidNode"
	end
	local best: ItemCatalog.Instance? = nil
	local anyOfKind = false
	for _, item in state.items do
		if item.kind == "tool" and item.toolId == def.toolId and item.tier ~= nil then
			anyOfKind = true
			if not config.toolMustReachTier or item.tier >= tier then
				if
					best == nil
					or (item.tier :: number) < (best.tier :: number)
					or (item.tier == best.tier and item.durability > best.durability)
				then
					best = item
				end
			end
		end
	end
	if best then
		return best, "ok"
	end
	return nil, if anyOfKind then "toolTooLow" else "noTool"
end

-- Höchste Stufe je Werkzeugart im Inventar: [toolId] = Stufe (Art ohne Werkzeug fehlt). Der Server veröffentlicht
-- das als Spieler-Attribute, damit der Client vor dem Halten prüfen kann (T-0039).
function GatherActionRules.toolTiers(state: InventoryRules.State): { [string]: number }
	local tiers: { [string]: number } = {}
	for _, item in state.items do
		if item.kind == "tool" and item.toolId ~= nil and item.tier ~= nil then
			local id: string = item.toolId
			tiers[id] = math.max(tiers[id] or 0, item.tier)
		end
	end
	return tiers
end

-- Vorabprüfung nur aus der besten Stufe der Art (nil/0 = keines): "ok", "noTool" oder "toolTooLow".
-- Entspricht der Entscheidung von pickTool; der Server prüft beim Abschluss trotzdem selbst.
function GatherActionRules.checkTool(
	mustReachTier: boolean,
	bestTier: number?,
	nodeTier: number
): string
	if bestTier == nil or bestTier <= 0 then
		return "noTool"
	end
	if mustReachTier and bestTier < nodeTier then
		return "toolTooLow"
	end
	return "ok"
end

-- Ertrag einer Sammelstelle aus roll in [0, 1]: ganzzahlig gleichverteilt, bei Haltbarkeit 0 gemindert.
function GatherActionRules.yield(config: Config, roll: number, toolDurability: number): number
	local span = config.yieldMax - config.yieldMin + 1
	local base = config.yieldMin + math.min(span - 1, math.floor(math.clamp(roll, 0, 1) * span))
	if toolDurability <= 0 then
		return math.max(1, math.ceil(base * config.brokenYieldFactor))
	end
	return base
end

-- Zähler und Haltbarkeit nach einem erfolgreichen Sammelvorgang: Rückgabe (neue gathers, neue Haltbarkeit).
function GatherActionRules.afterGather(
	config: Config,
	gathers: number,
	durability: number
): (number, number)
	local count = gathers + 1
	if count >= config.lossEveryGathers then
		return 0, math.max(0, durability - config.durabilityLoss)
	end
	return count, durability
end

-- Führt einen Sammelvorgang im Inventar aus: Rohstoff gutschreiben, Werkzeug abnutzen. Rückgabe:
-- (State, "ok", Menge, Stapel-Id) oder (nil, Code). Bei vollem Inventar bleibt alles unverändert (noSpace).
function GatherActionRules.gather(
	config: Config,
	items: ItemCatalog.Config,
	state: InventoryRules.State,
	line: string,
	tier: number,
	roll: number
): (InventoryRules.State?, string, number?, string?)
	if not GatherActionRules.validNode(config, line, tier) then
		return nil, "invalidNode", nil, nil
	end
	local tool, toolCode = GatherActionRules.pickTool(config, state, line, tier)
	if tool == nil then
		return nil, toolCode, nil, nil
	end
	local amount = GatherActionRules.yield(config, roll, tool.durability)
	local stackId = GatherActionRules.rawStackId(line, tier)
	local result, code = InventoryRules.addStack(items, state, stackId, amount)
	if result == nil then
		return nil, code, nil, nil
	end
	local gathers, durability =
		GatherActionRules.afterGather(config, tool.gathers or 0, tool.durability)
	local worn: ItemCatalog.Instance = table.clone(tool)
	worn.durability = durability
	worn.gathers = gathers
	for index, item in result.items do
		if item.id == tool.id then
			result.items[index] = worn
			break
		end
	end
	return result, "ok", amount, stackId
end

-- Zeit und Rate -----------------------------------------------------------------------------------------------

-- Erneuerung: nil oder Zeitpunkt in der Vergangenheit = bereit.
function GatherActionRules.isReady(readyAt: number?, now: number): boolean
	return readyAt == nil or now >= readyAt
end

function GatherActionRules.respawnAt(config: Config, now: number): number
	return now + config.respawnSeconds
end

-- Rate: seit dem letzten Sammeln muss minSecondsBetweenGathers vergangen sein.
function GatherActionRules.rateOk(config: Config, lastAt: number?, now: number): boolean
	return lastAt == nil or now - lastAt >= config.minSecondsBetweenGathers
end

-- Haltedauer: der Spieler muss den Prompt (fast) die ganze Sammeldauer gehalten haben. Gemessen wird bis zum
-- Loslassen (endedAt) oder, solange er noch hält, bis jetzt; so hilft ein später ausgelöstes Triggered nach
-- einem kurzen Halten nicht.
function GatherActionRules.holdOk(
	config: Config,
	beganAt: number?,
	endedAt: number?,
	now: number
): boolean
	if beganAt == nil then
		return false
	end
	local held = (if endedAt ~= nil and endedAt >= beganAt then endedAt else now) - beganAt
	return held >= config.secondsPerNode - config.holdToleranceSeconds
end

-- Veredeln ----------------------------------------------------------------------------------------------------

export type ProcessResult = {
	converted: { [string]: number }, -- [Rohstoff-Stapel-Id] = Anzahl
	total: number,
}

-- Zwischenprodukt-Stapel zu einem Rohstoff-Stapel (1 : 1, gleiche Stufe), nil bei fremder Id.
function GatherActionRules.intermediateId(
	config: Config,
	items: ItemCatalog.Config,
	rawId: string
): string?
	local info = ItemCatalog.info(items, rawId)
	if info == nil or info.kind ~= "raw" or info.tier == nil then
		return nil
	end
	local def = config.lines[info.a]
	if def == nil then
		return nil
	end
	return ItemCatalog.stackId("mid", def.intermediate, info.tier)
end

-- Veredelt alle Rohstoffe 1 : 1. Was wegen Platzmangel nicht geht (Zwischenprodukt-Stapel würde einen Platz
-- mehr brauchen), bleibt unverändert. Rückgabe: (State, "ok", ProcessResult) oder (nil, "nothing").
function GatherActionRules.processAll(
	config: Config,
	items: ItemCatalog.Config,
	state: InventoryRules.State
): (InventoryRules.State?, string, ProcessResult?)
	local ids: { string } = {}
	for id in state.stacks do
		if GatherActionRules.intermediateId(config, items, id) then
			table.insert(ids, id)
		end
	end
	table.sort(ids)
	local current = state
	local converted: { [string]: number } = {}
	local total = 0
	for _, rawId in ids do
		local amount = current.stacks[rawId] or 0
		local midId = GatherActionRules.intermediateId(config, items, rawId)
		if amount >= 1 and midId then
			local removed = InventoryRules.removeStack(current, rawId, amount)
			local added = if removed
				then InventoryRules.addStack(items, removed, midId, amount)
				else nil
			if added then
				current = added
				converted[rawId] = amount
				total += amount
			end
		end
	end
	if total == 0 then
		return nil, "nothing", nil
	end
	return current, "ok", { converted = converted, total = total }
end

return GatherActionRules

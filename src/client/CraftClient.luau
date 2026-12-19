--!strict
-- CraftClient: Client-Schnittstelle des Craftings (T-0029). Hält die Regeln (CraftRules aus den Daten, nur zur
-- Anzeige von Rezepten und Zutaten), den Berufsstand des Servers und ruft die Aktionen auf. Der Client meldet
-- nie ein Ergebnis oder eine Qualität: nur den Zeitpunkt der Eingabe je Schlag (CraftRound).
--   CraftClient.getRules(): CraftRules.Config?       -- Rezepte, Stationen (nil, wenn die Daten nicht laden)
--   CraftClient.getView(): CraftView?                -- Berufe, gelernte Rezepte, Ruhiger Modus
--   CraftClient.refresh(): CraftView?                -- holt den Stand neu
--   CraftClient.start(stationId, recipeId, calm, catalystId?) -- (ok, Code, StartInfo?)
--   CraftClient.round(sessionId, round, pressMs?, pressCount) -- (ok, Code, RoundInfo?)
--   CraftClient.finish(sessionId, abort)             -- (ok, Code, Result?)
--   CraftClient.onEvent(fn): Ereignisse für Ton und Effekte: "StrikeResolved" { hit, points }, "Crafted" { result }

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

export type ProfessionView = {
	level: number,
	xp: number,
	xpToNext: number?,
	cap: number,
	main: boolean,
}

export type CraftView = {
	professions: { [string]: ProfessionView },
	learned: { [string]: boolean },
	calm: boolean,
}

export type StartInfo = {
	sessionId: number,
	recipeId: string,
	stationId: string,
	calm: boolean,
	strikes: number,
	pendulumSeconds: number,
	zoneWidth: number,
	coreWidth: number,
	nearMargin: number,
	roundSeconds: number,
	firstZone: number,
	calmSeconds: number,
	expireSeconds: number,
}

export type Result = {
	quality: string,
	e: number,
	score: number,
	bonus: number,
	catalystBonus: number,
	recipeId: string,
	itemLevel: number,
	itemId: string?,
	xp: number,
	level: number,
	levelsGained: number,
	reason: string,
}

export type RoundInfo = {
	hit: string,
	points: number,
	plausible: boolean,
	nextZone: number?,
	done: boolean,
	result: Result?,
}

type Listener = (eventName: string, data: { [string]: any }) -> ()

local LOG_PREFIX = "[CraftClient]"
local NO_PRESS = -1

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getCrafting = remotes:WaitForChild("GetCrafting") :: RemoteFunction
local craftStart = remotes:WaitForChild("CraftStart") :: RemoteFunction
local craftRound = remotes:WaitForChild("CraftRound") :: RemoteFunction
local craftFinish = remotes:WaitForChild("CraftFinish") :: RemoteFunction

local CraftClient = {}

local rules: CraftRules.Config? = nil
local view: CraftView? = nil
local listeners: { Listener } = {}

local function dataModule(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function loadRules()
	local ok, result = pcall(function(): CraftRules.Config
		local items, itemsError = ItemCatalog.load({
			equipment = dataModule("items", "equipment"),
			materials = dataModule("items", "materials"),
			consumables = dataModule("items", "consumables"),
			recipes = dataModule("items", "recipes"),
			uniques = dataModule("items", "uniques"),
			market = dataModule("balance", "market"),
			crafting = dataModule("balance", "crafting"),
			inventory = dataModule("balance", "inventory"),
		})
		local itemConfig = assert(items, itemsError)
		local config, configError = CraftRules.load({
			crafting = dataModule("balance", "crafting"),
			mvp = dataModule("balance", "craftingMvp"),
			recipes = dataModule("items", "recipes"),
		}, itemConfig)
		return assert(config, configError)
	end)
	if ok then
		rules = result
	else
		warn(string.format("%s Regeln nicht geladen: %s", LOG_PREFIX, tostring(result)))
	end
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Listener: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

local function invoke(remote: RemoteFunction, ...: any): (boolean, string, any)
	local args = table.pack(...)
	local invoked, ok, code, extra = pcall(function(): (any, any, any)
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not invoked or type(ok) ~= "boolean" or type(code) ~= "string" then
		return false, "noResponse", nil
	end
	return ok, code, extra
end

function CraftClient.getRules(): CraftRules.Config?
	return rules
end

function CraftClient.getView(): CraftView?
	return view
end

function CraftClient.refresh(): CraftView?
	local ok, _, result = invoke(getCrafting)
	if ok and type(result) == "table" then
		view = result :: CraftView
	end
	return view
end

function CraftClient.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

function CraftClient.start(
	stationId: string,
	recipeId: string,
	calm: boolean,
	catalystId: string?
): (boolean, string, StartInfo?)
	local ok, code, info = invoke(craftStart, stationId, recipeId, calm, catalystId)
	if ok and type(info) == "table" then
		return true, code, info :: StartInfo
	end
	return false, code, nil
end

-- pressMs: Zeitpunkt der ersten Eingabe seit Schlagbeginn (ms); nil = keine Eingabe (Schlag ausgelaufen).
function CraftClient.round(
	sessionId: number,
	round: number,
	pressMs: number?,
	pressCount: number
): (boolean, string, RoundInfo?)
	local ok, code, info =
		invoke(craftRound, sessionId, round, if pressMs then pressMs else NO_PRESS, pressCount)
	if ok and type(info) == "table" then
		local detail = info :: RoundInfo
		emit("StrikeResolved", { hit = detail.hit, points = detail.points })
		if detail.result then
			emit("Crafted", { result = detail.result })
			CraftClient.refresh()
		end
		return true, code, detail
	end
	return false, code, nil
end

function CraftClient.finish(sessionId: number, abort: boolean): (boolean, string, Result?)
	local ok, code, result = invoke(craftFinish, sessionId, abort)
	if ok and type(result) == "table" then
		emit("Crafted", { result = result })
		CraftClient.refresh()
		return true, code, result :: Result
	end
	return ok, code, nil
end

loadRules()
task.spawn(function()
	CraftClient.refresh()
end)

return CraftClient

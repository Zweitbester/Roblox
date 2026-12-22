--!strict
-- ConsumableClient: Client-Schnittstelle für Verbrauchsgüter (T-0055). Ruft UseItem auf, verhindert
-- Doppelsenden und liest die Abklingzeit aus den Attributen des Spielers. Nur Absicht und Anzeige: Wirkung,
-- Verbrauch und Abklingzeit entscheidet der Server (ConsumableService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ConsumableRules = require(ReplicatedStorage.Shared.ConsumableRules)
local PotionChoice = require(ReplicatedStorage.Shared.PotionChoice)

local LOG_PREFIX = "[ConsumableClient]"
local COOLDOWN_ATTRIBUTE_PREFIX = "ItemCooldownEndsAt_"

local raw: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("consumables") :: ModuleScript
)
local loaded, loadError = ConsumableRules.load(raw)
if loaded == nil then
	warn(string.format("%s %s", LOG_PREFIX, tostring(loadError)))
end
local config: ConsumableRules.Config = loaded
	or { potions = {}, staleLevelGap = 0, staleEffectFactor = 1 }

local useItem = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseItem") :: RemoteFunction

local ConsumableClient = {}

local pending = false
local durations: { [string]: number } = {} -- volle Dauer der laufenden Abklingzeit je Gruppe

function ConsumableClient.getConfig(): ConsumableRules.Config
	return config
end

-- Restzeit und volle Dauer der Abklingzeit einer Gruppe in Sekunden (0 = bereit).
function ConsumableClient.cooldown(group: string): (number, number)
	local endsAt = Players.LocalPlayer:GetAttribute(COOLDOWN_ATTRIBUTE_PREFIX .. group)
	if type(endsAt) ~= "number" then
		return 0, 0
	end
	local remaining = math.max(0, endsAt - Workspace:GetServerTimeNow())
	return remaining, math.max(remaining, durations[group] or remaining)
end

-- Benutzt einen Stapel. Rückgabe: (ok, code, Menge, Gruppe). Alles nil: nichts anzeigen (Anfrage läuft
-- noch, Rate-Grenze oder keine Antwort).
function ConsumableClient.use(stackId: string): (boolean?, string?, number?, string?)
	if pending then
		return nil, nil, nil, nil
	end
	pending = true
	local invoked, ok, code, info = pcall(function(): (any, any, any)
		return useItem:InvokeServer(stackId)
	end)
	pending = false
	if not invoked or type(ok) ~= "boolean" or type(code) ~= "string" then
		return nil, nil, nil, nil
	end
	local potion = PotionChoice.potionOf(config, stackId)
	local group = if potion then potion.group else nil
	local amount: number? = nil
	if type(info) == "table" then
		if group and type(info.cooldownSeconds) == "number" and ok then
			durations[group] = info.cooldownSeconds
		end
		if type(info.amount) == "number" then
			amount = info.amount
		end
	end
	return ok, code, amount, group
end

return ConsumableClient

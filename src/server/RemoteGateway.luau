--!strict
-- RemoteGateway: legt alle Remotes aus ReplicatedStorage.Shared.RemoteDefinitions an und prüft jeden
-- Client-Aufruf zentral, bevor ein Handler läuft: (1) Rate-Limit je Spieler und Remote,
-- (2) Argumente nach Definition (RemoteValidator). Abgelehnte Aufrufe erreichen nie einen Handler.
-- Berechtigung und Spielregeln (Abstand, Besitz, Gold …) prüft der Handler selbst.
-- Regeln und Remote-Liste: design/tech/architecture.md, Abschnitt „Remotes“.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RateLimiter = require(ReplicatedStorage.Shared.RateLimiter)
local RemoteValidator = require(ReplicatedStorage.Shared.RemoteValidator)

local FOLDER_NAME = "Remotes"
local LOG_PREFIX = "[RemoteGateway]"
local REJECT_LOG_INTERVAL = 10 -- Sekunden: höchstens eine Warnung je Spieler und Remote in diesem Abstand

type Handler = (player: Player, ...any) -> ...any

type Entry = {
	definition: RemoteValidator.RemoteDefinition,
	instance: Instance,
	limiter: RateLimiter.RateLimiter,
	handler: Handler?,
	rejectLoggedAt: { [Player]: number },
}

local RemoteGateway = {}

local entries: { [string]: Entry } = {}
local started = false

local function reject(entry: Entry, player: Player, reason: string)
	local now = os.clock()
	local last = entry.rejectLoggedAt[player]
	if last == nil or now - last >= REJECT_LOG_INTERVAL then
		entry.rejectLoggedAt[player] = now
		warn(
			string.format(
				"%s %s von %d abgelehnt: %s",
				LOG_PREFIX,
				entry.definition.name,
				player.UserId,
				reason
			)
		)
	end
end

-- Rate und Argumente prüfen. True = Handler darf laufen.
local function admit(entry: Entry, player: Player, args: { n: number, [number]: any }): boolean
	if not RateLimiter.allow(entry.limiter, player, os.clock()) then
		reject(entry, player, "Rate-Limit")
		return false
	end
	local ok, reason = RemoteValidator.validateArgs(entry.definition.params, args, args.n)
	if not ok then
		reject(entry, player, reason or "ungültige Argumente")
		return false
	end
	if entry.handler == nil then
		reject(entry, player, "kein Handler registriert")
		return false
	end
	return true
end

local function createInstance(definition: RemoteValidator.RemoteDefinition): Instance
	if definition.kind == "function" then
		return Instance.new("RemoteFunction")
	elseif definition.kind == "unreliable" then
		return Instance.new("UnreliableRemoteEvent")
	end
	return Instance.new("RemoteEvent")
end

local function connect(entry: Entry)
	local name = entry.definition.name
	local instance = entry.instance
	if instance:IsA("RemoteFunction") then
		instance.OnServerInvoke = function(player: Player, ...: any): ...any
			local args = table.pack(...)
			if not admit(entry, player, args) then
				return nil
			end
			local results =
				table.pack(pcall(entry.handler :: Handler, player, table.unpack(args, 1, args.n)))
			if not results[1] then
				warn(string.format("%s Handler %s: %s", LOG_PREFIX, name, tostring(results[2])))
				return nil
			end
			return table.unpack(results, 2, results.n)
		end
		return
	end

	local function onEvent(player: Player, ...: any)
		local args = table.pack(...)
		if not admit(entry, player, args) then
			return
		end
		local ok, err = pcall(entry.handler :: Handler, player, table.unpack(args, 1, args.n))
		if not ok then
			warn(string.format("%s Handler %s: %s", LOG_PREFIX, name, tostring(err)))
		end
	end
	-- RemoteEvent und UnreliableRemoteEvent haben dasselbe OnServerEvent.
	local eventRemote: any = instance
	eventRemote.OnServerEvent:Connect(onEvent)
end

-- Legt ReplicatedStorage.Remotes mit allen Remotes an. Fehlerhafte Definitionen brechen den Start ab.
function RemoteGateway.start(definitions: { RemoteValidator.RemoteDefinition }): ()
	assert(not started, "RemoteGateway.start wurde zweimal aufgerufen")
	started = true

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for _, definition in definitions do
		local err = RemoteValidator.checkDefinition(definition)
		if err then
			error(string.format("%s %s", LOG_PREFIX, err), 0)
		end
		if entries[definition.name] then
			error(
				string.format("%s Remote %s ist doppelt definiert", LOG_PREFIX, definition.name),
				0
			)
		end
		local instance = createInstance(definition)
		instance.Name = definition.name
		local entry: Entry = {
			definition = definition,
			instance = instance,
			limiter = RateLimiter.new(definition.rate.burst, definition.rate.perSecond),
			handler = nil,
			rejectLoggedAt = {},
		}
		entries[definition.name] = entry
		connect(entry)
		instance.Parent = folder
	end
	folder.Parent = ReplicatedStorage

	Players.PlayerRemoving:Connect(function(player: Player)
		for _, entry in entries do
			RateLimiter.forget(entry.limiter, player)
			entry.rejectLoggedAt[player] = nil
		end
	end)
end

local function getEntry(name: string): Entry
	local entry = entries[name]
	if entry == nil then
		error(string.format("%s unbekannte Remote %s (RemoteDefinitions?)", LOG_PREFIX, name), 2)
	end
	return entry
end

-- Registriert den einzigen Handler einer Remote. handler(player, …geprüfte Argumente).
function RemoteGateway.on(name: string, handler: Handler): ()
	local entry = getEntry(name)
	if entry.handler ~= nil then
		error(string.format("%s Remote %s hat schon einen Handler", LOG_PREFIX, name), 2)
	end
	entry.handler = handler
end

-- Event-Instanz einer Remote (RemoteEvent oder UnreliableRemoteEvent, beide mit gleicher API).
local function eventInstance(name: string): any
	local instance = getEntry(name).instance
	if not (instance:IsA("RemoteEvent") or instance:IsA("UnreliableRemoteEvent")) then
		error(string.format("%s Remote %s ist keine Event-Remote", LOG_PREFIX, name), 3)
	end
	return instance
end

-- Sendet an einen Client (nur event und unreliable).
function RemoteGateway.fireClient(name: string, player: Player, ...: any): ()
	eventInstance(name):FireClient(player, ...)
end

-- Sendet an alle Clients (nur event und unreliable).
function RemoteGateway.fireAllClients(name: string, ...: any): ()
	eventInstance(name):FireAllClients(...)
end

return RemoteGateway

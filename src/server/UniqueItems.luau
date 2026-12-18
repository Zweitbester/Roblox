--!strict
-- UniqueItems: Registry besonderer Items im DataStore "UniqueItems" (Schlüssel = uid, feasibility.md 1.3).
-- Jeder Schreibvorgang ist ein UpdateAsync mit Vergleich (UniqueItemRules); Wiederholung bei Fehlern.
-- Der Speicher wird übergeben (echter DataStore oder tests/FakeDataStore), damit die Logik ohne
-- API-Zugriff testbar ist. Tests: tests/UniqueItems.spec.luau. API: design/tech/architecture.md.

local HttpService = game:GetService("HttpService")

local UniqueItemRules = require(script.Parent.UniqueItemRules)

-- Gemeinsame Schnittstelle von DataStore und FakeDataStore (nur, was hier gebraucht wird).
export type Store = {
	UpdateAsync: (
		self: any,
		key: string,
		transform: (current: any, keyInfo: any) -> ...any
	) -> ...any,
	GetAsync: (self: any, key: string) -> ...any,
}

export type Options = {
	retries: number?, -- weitere Versuche nach einem Fehler (Standard 3)
	retryDelay: number?, -- Sekunden vor dem ersten Wiederholen, danach verdoppelt (Standard 1)
	now: (() -> number)?, -- Zeitquelle (Standard os.time)
	newUid: (() -> string)?, -- uid-Quelle (Standard HttpService:GenerateGUID(false))
}

-- Fehlercodes zusätzlich zu UniqueItemRules.TransferError.
export type ServiceError =
	UniqueItemRules.TransferError
	| "notFound"
	| "uidExists"
	| "storeError"
	| "invalid"

export type Service = {
	create: (item: UniqueItemRules.NewItem) -> (UniqueItemRules.Record?, ServiceError?),
	transfer: (
		uid: string,
		request: UniqueItemRules.TransferRequest
	) -> (UniqueItemRules.Record?, ServiceError?),
	get: (uid: string) -> (UniqueItemRules.Record?, ServiceError?),
}

local STORE_NAME = "UniqueItems"
local DEFAULT_RETRIES = 3
local DEFAULT_RETRY_DELAY = 1
local LOG_PREFIX = "[UniqueItems]"

local UniqueItems = {}

UniqueItems.STORE_NAME = STORE_NAME

function UniqueItems.new(store: Store, options: Options?): Service
	local retries = options and options.retries or DEFAULT_RETRIES
	local retryDelay = options and options.retryDelay or DEFAULT_RETRY_DELAY
	local now: () -> number = options and options.now or function(): number
		return os.time()
	end
	local newUid: () -> string = options and options.newUid
		or function(): string
			return HttpService:GenerateGUID(false)
		end

	-- Ruft fn mit Wiederholung auf. Rückgabe: (true, Ergebnis) oder (false, letzter Fehler).
	local function withRetry(what: string, key: string, fn: () -> any): (boolean, any)
		local attempt = 0
		while true do
			attempt += 1
			local ok, result = pcall(fn)
			if ok then
				return true, result
			end
			if attempt > retries then
				warn(
					string.format(
						"%s %s %s endgültig fehlgeschlagen: %s",
						LOG_PREFIX,
						what,
						key,
						tostring(result)
					)
				)
				return false, result
			end
			warn(
				string.format(
					"%s %s %s Versuch %d fehlgeschlagen: %s",
					LOG_PREFIX,
					what,
					key,
					attempt,
					tostring(result)
				)
			)
			if retryDelay > 0 then
				task.wait(retryDelay * 2 ^ (attempt - 1))
			end
		end
	end

	local service = {} :: Service

	function service.create(item: UniqueItemRules.NewItem): (UniqueItemRules.Record?, ServiceError?)
		local uid = newUid()
		local record, err = UniqueItemRules.create(uid, item, now())
		if record == nil then
			warn(string.format("%s Anlegen abgelehnt: %s", LOG_PREFIX, tostring(err)))
			return nil, "invalid"
		end
		local newRecord: UniqueItemRules.Record = record
		local outcome: ServiceError? = nil
		local ok = withRetry("Anlegen", uid, function()
			return store:UpdateAsync(uid, function(current: any, _keyInfo: any): ...any
				outcome = nil
				if current ~= nil then
					outcome = "uidExists"
					return nil
				end
				return newRecord, UniqueItemRules.userIds(newRecord)
			end)
		end)
		if not ok then
			return nil, "storeError"
		end
		if outcome ~= nil then
			return nil, outcome
		end
		return newRecord, nil
	end

	function service.transfer(
		uid: string,
		request: UniqueItemRules.TransferRequest
	): (UniqueItemRules.Record?, ServiceError?)
		-- Der Callback kann mehrfach laufen (UpdateAsync bei gleichzeitigen Schreibern): Ergebnis je Lauf neu setzen.
		local outcome: ServiceError? = nil
		local written: UniqueItemRules.Record? = nil
		local ok = withRetry("Besitzwechsel", uid, function()
			return store:UpdateAsync(uid, function(current: any, _keyInfo: any): ...any
				outcome = nil
				written = nil
				if current == nil then
					outcome = "notFound"
					return nil
				end
				if UniqueItemRules.alreadyApplied(current, request) then
					written = current -- früherer Versuch ist angekommen: nichts schreiben, Erfolg melden
					return nil
				end
				local nextRecord, reason = UniqueItemRules.transfer(current, request, now())
				if nextRecord == nil then
					outcome = reason
					return nil
				end
				written = nextRecord
				return nextRecord, UniqueItemRules.userIds(nextRecord)
			end)
		end)
		if not ok then
			return nil, "storeError"
		end
		if outcome ~= nil then
			return nil, outcome
		end
		return written, nil
	end

	function service.get(uid: string): (UniqueItemRules.Record?, ServiceError?)
		local ok, value = withRetry("Lesen", uid, function()
			return store:GetAsync(uid)
		end)
		if not ok then
			return nil, "storeError"
		end
		if value == nil then
			return nil, "notFound"
		end
		local err = UniqueItemRules.checkRecord(value)
		if err then
			warn(string.format("%s Datensatz %s ungültig: %s", LOG_PREFIX, uid, err))
			return nil, "invalid"
		end
		return value :: UniqueItemRules.Record, nil
	end

	return service
end

return UniqueItems

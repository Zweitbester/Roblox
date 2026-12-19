--!strict
-- VendorShelf: Regal „Besondere Ware“ je Händler im DataStore "VendorShelf" (Schlüssel shelf_<vendorId>),
-- T-0030. Das Regal ist nur ein Verzeichnis: Die Wahrheit über den Besitz hat die Registry (UniqueItems).
-- Jeder Schreibvorgang ist ein UpdateAsync mit Wiederholung; add und remove sind idempotent.
-- Tests: tests/VendorTrade.spec.luau (mit FakeDataStore). Regeln: design/systems/market.md „Unikate“.

export type Store = {
	UpdateAsync: (
		self: any,
		key: string,
		transform: (current: any, keyInfo: any) -> ...any
	) -> ...any,
	GetAsync: (self: any, key: string) -> ...any,
}

export type Entry = {
	templateId: string,
	since: number, -- Unix-Sekunden
	from: string, -- Vorbesitzer ("player:<userId>")
}

export type Options = {
	retries: number?,
	retryDelay: number?,
}

export type Shelf = {
	list: (vendorId: string) -> ({ [string]: Entry }?, string?),
	add: (vendorId: string, uid: string, entry: Entry, maxCount: number) -> (boolean, string),
	remove: (vendorId: string, uid: string) -> (boolean, string),
}

local VendorShelf = {}

VendorShelf.STORE_NAME = "VendorShelf"

local KEY_PREFIX = "shelf_"
local RECORD_VERSION = 1
local DEFAULT_RETRIES = 3
local DEFAULT_RETRY_DELAY = 1
local LOG_PREFIX = "[VendorShelf]"

local function countEntries(uniques: { [string]: Entry }): number
	local count = 0
	for _ in uniques do
		count += 1
	end
	return count
end

function VendorShelf.new(store: Store, options: Options?): Shelf
	local retries = options and options.retries or DEFAULT_RETRIES
	local retryDelay = options and options.retryDelay or DEFAULT_RETRY_DELAY

	local function withRetry(what: string, key: string, fn: () -> any): (boolean, any)
		local attempt = 0
		while true do
			attempt += 1
			local ok, result = pcall(fn)
			if ok then
				return true, result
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
			if attempt > retries then
				return false, result
			end
			if retryDelay > 0 then
				task.wait(retryDelay * 2 ^ (attempt - 1))
			end
		end
	end

	local shelf = {} :: Shelf

	function shelf.list(vendorId: string): ({ [string]: Entry }?, string?)
		local key = KEY_PREFIX .. vendorId
		local ok, value = withRetry("Lesen", key, function()
			return store:GetAsync(key)
		end)
		if not ok then
			return nil, "storeError"
		end
		if value == nil then
			return {}, nil
		end
		if type(value) ~= "table" or type(value.uniques) ~= "table" then
			return nil, "invalid"
		end
		return value.uniques, nil
	end

	function shelf.add(
		vendorId: string,
		uid: string,
		entry: Entry,
		maxCount: number
	): (boolean, string)
		local key = KEY_PREFIX .. vendorId
		local outcome = "ok"
		local ok = withRetry("Einstellen", key, function()
			return store:UpdateAsync(key, function(current: any, _keyInfo: any): ...any
				outcome = "ok"
				local record = current
				if record == nil then
					record = { v = RECORD_VERSION, uniques = {} }
				elseif type(record) ~= "table" or type(record.uniques) ~= "table" then
					outcome = "invalid"
					return nil
				end
				if record.uniques[uid] ~= nil then
					return nil -- schon eingetragen (Wiederholung)
				end
				if countEntries(record.uniques) >= maxCount then
					outcome = "full"
					return nil
				end
				record.uniques[uid] = {
					templateId = entry.templateId,
					since = entry.since,
					from = entry.from,
				}
				return record
			end)
		end)
		if not ok then
			return false, "storeError"
		end
		return outcome == "ok", outcome
	end

	function shelf.remove(vendorId: string, uid: string): (boolean, string)
		local key = KEY_PREFIX .. vendorId
		local outcome = "ok"
		local ok = withRetry("Entfernen", key, function()
			return store:UpdateAsync(key, function(current: any, _keyInfo: any): ...any
				outcome = "ok"
				if current == nil then
					return nil
				end
				if type(current) ~= "table" or type(current.uniques) ~= "table" then
					outcome = "invalid"
					return nil
				end
				if current.uniques[uid] == nil then
					return nil
				end
				current.uniques[uid] = nil
				return current
			end)
		end)
		if not ok then
			return false, "storeError"
		end
		return outcome == "ok", outcome
	end

	return shelf
end

return VendorShelf

--!strict
-- UniqueItemRules: Regeln für die Registry besonderer Items (Unikate, feasibility.md 1.3).
-- Rein: keine Roblox-Dienste, Zeit als Argument; Tests in tests/UniqueItemRules.spec.luau.
-- Die Registry ist die Wahrheit über den Besitz. Ein Besitzwechsel gelingt nur, wenn der erwartete
-- Besitzer noch stimmt (Vergleichen und Tauschen; der Aufruf läuft im UpdateAsync-Callback von
-- UniqueItems und darf deshalb nicht yielden und keine Seiteneffekte haben).
-- Datensatz: design/tech/architecture.md, Abschnitt „Item-Registry“.

export type OwnerKind = "player" | "vendor" | "kontor" | "mailbox" | "destroyed"
export type AcquiredVia = "vendor" | "trade" | "kontor" | "craft" | "drop"

export type Owner = {
	kind: OwnerKind,
	id: string, -- userId als Text, vendorId, kontorId; bei "destroyed" leer
}

export type HistoryEntry = {
	t: number, -- Unix-Sekunden
	from: string, -- "<kind>:<id>", bei Erzeugung ""
	to: string,
	reason: string,
}

export type Record = {
	v: number,
	uid: string,
	templateId: string,
	createdAt: number,
	origin: string, -- "boss:<id>" | "craft:<userId>" | …
	owner: Owner,
	acquired: { via: AcquiredVia, from: string? }, -- letzter Erwerb (Inaktivität, 5.6)
	worldQuest: { source: string }?, -- fehlt = kein Welt-Quest-Item
	location: { place: string, city: string? }?,
	rev: number,
	history: { HistoryEntry }, -- höchstens HISTORY_LIMIT Einträge, älteste fallen heraus
}

export type NewItem = {
	templateId: string,
	origin: string,
	owner: Owner,
	via: AcquiredVia,
	worldQuest: { source: string }?,
	location: { place: string, city: string? }?,
}

export type TransferRequest = {
	expected: Owner, -- Besitzer, den der Aufrufer zu kennen glaubt
	to: Owner,
	reason: string, -- z. B. "sell:<vendorId>", "trade:<tradeId>"
	via: AcquiredVia?, -- Pflicht, wenn to.kind == "player"
	location: { place: string, city: string? }?,
}

export type TransferError =
	"invalidRecord"
	| "invalidRequest"
	| "ownerMismatch"
	| "destroyed"
	| "sameOwner"

local RECORD_VERSION = 1
local HISTORY_LIMIT = 20 -- feasibility.md 1.3 und 1.5 (Speicherlimit)
local MAX_KEY_LENGTH = 50 -- DataStore-Schlüssellänge (L2)
local MAX_TEXT_LENGTH = 100 -- templateId, origin, reason, Besitzer-ids

local OWNER_KINDS: { [string]: boolean } =
	{ player = true, vendor = true, kontor = true, mailbox = true, destroyed = true }
local VIA: { [string]: boolean } =
	{ vendor = true, trade = true, kontor = true, craft = true, drop = true }

local UniqueItemRules = {}

UniqueItemRules.RECORD_VERSION = RECORD_VERSION
UniqueItemRules.HISTORY_LIMIT = HISTORY_LIMIT

local function isText(value: any, maxLength: number): boolean
	return type(value) == "string" and #value >= 1 and #value <= maxLength
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

-- Prüft einen Besitzer. Rückgabe: Fehlermeldung oder nil.
function UniqueItemRules.checkOwner(owner: any): string?
	if type(owner) ~= "table" or not OWNER_KINDS[owner.kind] then
		return "unbekannte Besitzer-Art"
	end
	if owner.kind == "destroyed" then
		return if owner.id == "" then nil else "zerstörte Items haben keine Besitzer-id"
	end
	if not isText(owner.id, MAX_TEXT_LENGTH) then
		return "Besitzer-id fehlt"
	end
	if
		(owner.kind == "player" or owner.kind == "mailbox") and not string.match(owner.id, "^%d+$")
	then
		return "Spieler-Besitzer braucht eine userId"
	end
	return nil
end

-- Kurzform "<kind>:<id>" für die Historie.
function UniqueItemRules.ownerKey(owner: Owner): string
	return owner.kind .. ":" .. owner.id
end

function UniqueItemRules.sameOwner(a: Owner, b: Owner): boolean
	return a.kind == b.kind and a.id == b.id
end

-- Prüft einen geladenen Datensatz (Form und Pflichtfelder). Rückgabe: Fehlermeldung oder nil.
function UniqueItemRules.checkRecord(record: any): string?
	if type(record) ~= "table" then
		return "Datensatz ist keine Tabelle"
	end
	if record.v ~= RECORD_VERSION then
		return "unbekannte Datensatz-Version " .. tostring(record.v)
	end
	if not isText(record.uid, MAX_KEY_LENGTH) or not isText(record.templateId, MAX_TEXT_LENGTH) then
		return "uid oder templateId fehlt"
	end
	local ownerError = UniqueItemRules.checkOwner(record.owner)
	if ownerError then
		return ownerError
	end
	if type(record.acquired) ~= "table" or not VIA[record.acquired.via] then
		return "acquired.via fehlt"
	end
	if
		not isFiniteNumber(record.rev)
		or not isFiniteNumber(record.createdAt)
		or type(record.history) ~= "table"
	then
		return "rev, createdAt oder history fehlt"
	end
	return nil
end

-- Neuer Datensatz. uid kommt vom Aufrufer (HttpService:GenerateGUID im Dienst).
function UniqueItemRules.create(uid: string, item: NewItem, now: number): (Record?, string?)
	if not isText(uid, MAX_KEY_LENGTH) then
		return nil, "uid fehlt oder ist länger als 50 Zeichen"
	end
	if not isText(item.templateId, MAX_TEXT_LENGTH) or not isText(item.origin, MAX_TEXT_LENGTH) then
		return nil, "templateId oder origin fehlt"
	end
	local ownerError = UniqueItemRules.checkOwner(item.owner)
	if ownerError then
		return nil, ownerError
	end
	if item.owner.kind == "destroyed" then
		return nil, "ein neues Item kann nicht zerstört sein"
	end
	if not VIA[item.via] then
		return nil, "unbekannter Erwerbsweg"
	end
	if not isFiniteNumber(now) then
		return nil, "Zeit fehlt"
	end

	local owner: Owner = { kind = item.owner.kind, id = item.owner.id }
	return {
		v = RECORD_VERSION,
		uid = uid,
		templateId = item.templateId,
		createdAt = now,
		origin = item.origin,
		owner = owner,
		acquired = { via = item.via },
		worldQuest = deepCopy(item.worldQuest),
		location = deepCopy(item.location),
		rev = 1,
		history = {
			{
				t = now,
				from = "",
				to = UniqueItemRules.ownerKey(owner),
				reason = "create:" .. item.origin,
			},
		},
	},
		nil
end

-- Besitzwechsel. Erfolg: (neuer Datensatz, nil); sonst (nil, Grund). record bleibt unverändert.
function UniqueItemRules.transfer(
	record: any,
	request: TransferRequest,
	now: number
): (Record?, TransferError?)
	if UniqueItemRules.checkRecord(record) ~= nil then
		return nil, "invalidRecord"
	end
	if
		UniqueItemRules.checkOwner(request.expected) ~= nil
		or UniqueItemRules.checkOwner(request.to) ~= nil
		or not isText(request.reason, MAX_TEXT_LENGTH)
		or not isFiniteNumber(now)
	then
		return nil, "invalidRequest"
	end
	if request.via ~= nil and not VIA[request.via] then
		return nil, "invalidRequest"
	end
	-- Ohne Erwerbsweg wäre acquired.via veraltet (falsche Rückgabe bei Inaktivität, 5.6).
	if request.to.kind == "player" and request.via == nil then
		return nil, "invalidRequest"
	end

	local current = record :: Record
	if current.owner.kind == "destroyed" then
		return nil, "destroyed"
	end
	if not UniqueItemRules.sameOwner(current.owner, request.expected) then
		return nil, "ownerMismatch"
	end
	if UniqueItemRules.sameOwner(current.owner, request.to) then
		return nil, "sameOwner"
	end

	local nextRecord: Record = deepCopy(current)
	nextRecord.owner = { kind = request.to.kind, id = request.to.id }
	if request.via ~= nil then
		nextRecord.acquired = { via = request.via, from = UniqueItemRules.ownerKey(current.owner) }
	end
	if request.location ~= nil then
		nextRecord.location = deepCopy(request.location)
	end
	nextRecord.rev = current.rev + 1
	table.insert(nextRecord.history, {
		t = now,
		from = UniqueItemRules.ownerKey(current.owner),
		to = UniqueItemRules.ownerKey(nextRecord.owner),
		reason = request.reason,
	})
	while #nextRecord.history > HISTORY_LIMIT do
		table.remove(nextRecord.history, 1)
	end
	return nextRecord, nil
end

-- True, wenn genau dieser Besitzwechsel schon der letzte im Datensatz ist (gleiche Besitzer und gleicher
-- reason). Dient der Wiederholung nach einem Fehler, dessen Schreibvorgang doch angekommen ist.
-- reason muss dafür je Vorgang eindeutig sein (z. B. mit tradeId).
function UniqueItemRules.alreadyApplied(record: any, request: TransferRequest): boolean
	if
		UniqueItemRules.checkRecord(record) ~= nil
		or UniqueItemRules.checkOwner(request.to) ~= nil
	then
		return false
	end
	local current = record :: Record
	local last = current.history[#current.history]
	return UniqueItemRules.sameOwner(current.owner, request.to)
		and last ~= nil
		and last.from == UniqueItemRules.ownerKey(request.expected)
		and last.to == UniqueItemRules.ownerKey(request.to)
		and last.reason == request.reason
end

-- userIds für die DataStore-Metadaten (Löschanfragen, L28): der Spieler, dem das Item gehört.
function UniqueItemRules.userIds(record: Record): { number }
	if record.owner.kind == "player" or record.owner.kind == "mailbox" then
		local userId = tonumber(record.owner.id)
		if userId then
			return { userId }
		end
	end
	return {}
end

return UniqueItemRules

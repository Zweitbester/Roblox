--!strict
-- ThreatTable: Aggro-Tabelle eines Gegners (T-0027, design/systems/combat.md, Abschnitt „Aggro-Tabelle“).
-- Rein: Schlüssel sind Spieler-Ids (Zahlen). Werte aus data/balance/combat.json -> threat.
-- Tests: tests/ThreatTable.spec.luau.
-- Bedrohung = Schaden x perDamage + Heilung auf Verbündete x perHealing. Spott setzt den Spotter auf die
-- höchste Bedrohung der Tabelle. Ein anderer Spieler wird erst Ziel, wenn er switchFactor x Bedrohung des
-- aktuellen Ziels hat.

export type Config = {
	perDamage: number,
	perHealing: number,
	switchFactor: number,
	decayPerSecond: number,
	resetOnLeash: boolean,
}

export type Table = {
	entries: { [number]: number },
	current: number?,
}

local ThreatTable = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Prüft combat.json -> threat. Fehler: (nil, Meldung).
function ThreatTable.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, "combat.json: threat fehlt"
	end
	for _, key in { "perDamage", "perHealing", "decayPerSecond" } do
		if not isFiniteNumber(raw[key]) or raw[key] < 0 then
			return nil, string.format("combat.json: threat.%s fehlt oder ist negativ", key)
		end
	end
	if not isFiniteNumber(raw.switchFactor) or raw.switchFactor < 1 then
		return nil, "combat.json: threat.switchFactor fehlt oder ist kleiner als 1"
	end
	if type(raw.resetOnLeash) ~= "boolean" then
		return nil, "combat.json: threat.resetOnLeash fehlt"
	end
	return raw :: any, nil
end

function ThreatTable.new(): Table
	return { entries = {}, current = nil }
end

-- Keine Einträge: der Gegner hat keinen Kampfpartner.
function ThreatTable.isEmpty(threat: Table): boolean
	return next(threat.entries) == nil
end

-- Bedrohung eines Spielers (0, wenn er nicht in der Tabelle steht).
function ThreatTable.get(threat: Table, id: number): number
	return threat.entries[id] or 0
end

-- Höchste Bedrohung der Tabelle (0 bei leerer Tabelle).
function ThreatTable.highest(threat: Table): number
	local best = 0
	for _, value in threat.entries do
		if value > best then
			best = value
		end
	end
	return best
end

-- Rohe Bedrohung gutschreiben (Beträge <= 0 ändern nichts).
function ThreatTable.add(threat: Table, id: number, amount: number): ()
	if amount <= 0 then
		return
	end
	threat.entries[id] = (threat.entries[id] or 0) + amount
end

function ThreatTable.addDamage(threat: Table, config: Config, id: number, damage: number): ()
	ThreatTable.add(threat, id, damage * config.perDamage)
end

-- Heilung auf Verbündete (nicht auf sich selbst: das prüft der Aufrufer).
function ThreatTable.addHealing(threat: Table, config: Config, id: number, healing: number): ()
	ThreatTable.add(threat, id, healing * config.perHealing)
end

-- Spott: Der Spotter hat danach die höchste Bedrohung und ist sofort Ziel. Bei leerer Tabelle bekommt er
-- minimum (ohne Eintrag wäre er kein Ziel).
function ThreatTable.taunt(threat: Table, id: number, minimum: number): ()
	local highest = ThreatTable.highest(threat)
	threat.entries[id] = math.max(highest, minimum)
	threat.current = id
end

function ThreatTable.remove(threat: Table, id: number): ()
	threat.entries[id] = nil
	if threat.current == id then
		threat.current = nil
	end
end

function ThreatTable.reset(threat: Table): ()
	threat.entries = {}
	threat.current = nil
end

-- Bedrohung über dt Sekunden abbauen (decayPerSecond = Anteil je Sekunde; 0 = nie).
function ThreatTable.decay(threat: Table, config: Config, dt: number): ()
	if config.decayPerSecond <= 0 or dt <= 0 then
		return
	end
	local factor = math.max(0, 1 - config.decayPerSecond * dt)
	for id, value in threat.entries do
		threat.entries[id] = value * factor
	end
end

-- Wählt das Ziel: Das aktuelle Ziel bleibt, solange es gültig ist und kein anderer gültiger Spieler
-- switchFactor x seine Bedrohung erreicht. eligible: nil = alle; ungültige Spieler (tot, weit weg)
-- bleiben in der Tabelle, werden aber nicht gewählt. Rückgabe: Spieler-Id oder nil.
function ThreatTable.target(
	threat: Table,
	config: Config,
	eligible: ((id: number) -> boolean)?
): number?
	local function valid(id: number): boolean
		return threat.entries[id] ~= nil and (eligible == nil or eligible(id))
	end

	-- Feste Reihenfolge nach Id: bei Gleichstand gewinnt die kleinere Id (reproduzierbar).
	local ids: { number } = {}
	for id in threat.entries do
		table.insert(ids, id)
	end
	table.sort(ids)
	local bestId: number? = nil
	local bestValue = -1
	for _, id in ids do
		local value = threat.entries[id]
		if valid(id) and value > bestValue then
			bestId = id
			bestValue = value
		end
	end

	local current = threat.current
	if current ~= nil and valid(current) then
		local currentValue = threat.entries[current]
		if
			bestId ~= nil
			and bestId ~= current
			and bestValue >= currentValue * config.switchFactor
		then
			threat.current = bestId
		end
		return threat.current
	end
	threat.current = bestId
	return bestId
end

return ThreatTable

--!strict
-- LayerActivity: welche Ebenen „wach“ sind (T-0053). Eine Ebene wird wach, sobald ein Spieler in ihr ist, und
-- ruht erst, wenn sie idleSeconds lang leer war (kurzes Hinausgehen baut die Gegner nicht neu auf).
-- Werte: data/balance/encounters.json -> layers. Rein; Tests: tests/LayerActivity.spec.luau.

export type Config = {
	activityPollSeconds: number, -- Abstand der Prüfungen, welche Ebenen belegt sind
	idleDespawnSeconds: number, -- so lange leer, dann verschwinden die Gegner der Ebene
	spawnGroupsPerFrame: number, -- Gruppen je Frame beim Aufwachen
	guardSeconds: number, -- Abstand der Prüfung, ob jeder Spieler in seiner Ebene ist
	streamTimeoutSeconds: number, -- höchstes Warten auf RequestStreamAroundAsync beim Versetzen
}

-- [Ebene] = Zeitpunkt, zu dem sie zuletzt belegt war; nur wache Ebenen stehen drin.
export type State = { [number]: number }

local LayerActivity = {}

local function isPositive(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

function LayerActivity.readConfig(raw: any): (Config?, string?)
	if type(raw) ~= "table" then
		return nil, 'data/balance/encounters.json: Abschnitt "layers" fehlt.'
	end
	for _, key in
		{
			"activityPollSeconds",
			"idleDespawnSeconds",
			"spawnGroupsPerFrame",
			"guardSeconds",
			"streamTimeoutSeconds",
		}
	do
		if not isPositive(raw[key]) then
			return nil,
				string.format(
					"data/balance/encounters.json: layers.%s muss eine Zahl größer 0 sein.",
					key
				)
		end
	end
	if raw.spawnGroupsPerFrame % 1 ~= 0 then
		return nil,
			"data/balance/encounters.json: layers.spawnGroupsPerFrame muss eine ganze Zahl sein."
	end
	return {
		activityPollSeconds = raw.activityPollSeconds,
		idleDespawnSeconds = raw.idleDespawnSeconds,
		spawnGroupsPerFrame = raw.spawnGroupsPerFrame,
		guardSeconds = raw.guardSeconds,
		streamTimeoutSeconds = raw.streamTimeoutSeconds,
	},
		nil
end

-- Führt den Zustand nach und liefert die aufzuweckenden und die ruhend gewordenen Ebenen (aufsteigend).
function LayerActivity.update(
	state: State,
	occupied: { [number]: boolean },
	now: number,
	idleSeconds: number
): ({ number }, { number })
	local wake: { number } = {}
	local sleep: { number } = {}
	for layer in occupied do
		if state[layer] == nil then
			table.insert(wake, layer)
		end
		state[layer] = now
	end
	for layer, lastOccupiedAt in state do
		if not occupied[layer] and now - lastOccupiedAt >= idleSeconds then
			table.insert(sleep, layer)
		end
	end
	for _, layer in sleep do
		state[layer] = nil
	end
	table.sort(wake)
	table.sort(sleep)
	return wake, sleep
end

return LayerActivity

--!strict
-- RemoteValidator: prüft Remote-Definitionen und die Argumente, die ein Client sendet.
-- Rein (nur Luau-Typen und Vector3); Tests in tests/RemoteValidator.spec.luau.
-- Format der Definitionen und Remote-Liste: design/tech/architecture.md, Abschnitt „Remotes“.
-- Grundsatz: Der Client sendet nur Absichten. Alles, was nicht ausdrücklich erlaubt ist, wird abgelehnt
-- (zu viele Argumente, NaN/inf, Kommazahlen statt ganzer Zahlen, Tabellen, Instanzen …).

export type ParamKind = "integer" | "number" | "string" | "boolean" | "enum" | "vector3"

export type ParamSpec = {
	kind: ParamKind,
	optional: boolean?, -- fehlt (nil) ist erlaubt
	min: number?, -- integer, number: Pflicht
	max: number?, -- integer, number: Pflicht
	maxLength: number?, -- string: Pflicht (Bytes)
	minLength: number?, -- string: optional (Bytes, Standard 0)
	values: { string }?, -- enum: Pflicht, nicht leer
	maxMagnitude: number?, -- vector3: Pflicht
}

export type RemoteKind = "event" | "function" | "unreliable"

export type RateSpec = {
	burst: number, -- so viele Aufrufe direkt hintereinander
	perSecond: number, -- Auffüllrate danach
}

export type RemoteDefinition = {
	name: string,
	kind: RemoteKind,
	params: { ParamSpec },
	rate: RateSpec,
}

local KINDS: { [string]: boolean } = {
	integer = true,
	number = true,
	string = true,
	boolean = true,
	enum = true,
	vector3 = true,
}

local REMOTE_KINDS: { [string]: boolean } = { event = true, ["function"] = true, unreliable = true }

local RemoteValidator = {}

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isPositiveNumber(value: any): boolean
	return isFiniteNumber(value) and value > 0
end

local function checkParamSpec(spec: any, index: number): string?
	local where = string.format("Parameter %d", index)
	if type(spec) ~= "table" or not KINDS[spec.kind] then
		return where .. ": unbekannte Art " .. tostring(type(spec) == "table" and spec.kind or spec)
	end
	local kind: string = spec.kind
	if kind == "integer" or kind == "number" then
		if not isFiniteNumber(spec.min) or not isFiniteNumber(spec.max) or spec.min > spec.max then
			return where .. ": min und max fehlen oder min > max"
		end
	elseif kind == "string" then
		if not isPositiveNumber(spec.maxLength) or spec.maxLength % 1 ~= 0 then
			return where .. ": maxLength fehlt"
		end
	elseif kind == "enum" then
		if type(spec.values) ~= "table" or #spec.values == 0 then
			return where .. ": values fehlt oder ist leer"
		end
	elseif kind == "vector3" then
		if not isPositiveNumber(spec.maxMagnitude) then
			return where .. ": maxMagnitude fehlt"
		end
	end
	return nil
end

-- Prüft eine Definition beim Serverstart. Rückgabe: Fehlermeldung oder nil.
function RemoteValidator.checkDefinition(definition: any): string?
	if type(definition) ~= "table" then
		return "Definition ist keine Tabelle"
	end
	local name = definition.name
	if type(name) ~= "string" or not string.match(name, "^%u%w*$") then
		return "Name muss PascalCase sein (Buchstaben und Ziffern): " .. tostring(name)
	end
	local prefix = "Remote " .. name .. ": "
	if not REMOTE_KINDS[definition.kind] then
		return prefix .. "kind muss event, function oder unreliable sein"
	end
	if type(definition.params) ~= "table" then
		return prefix .. "params fehlt"
	end
	for index, spec in definition.params do
		local err = checkParamSpec(spec, index)
		if err then
			return prefix .. err
		end
	end
	local rate = definition.rate
	if type(rate) ~= "table" or not isPositiveNumber(rate.perSecond) then
		return prefix .. "rate.perSecond fehlt"
	end
	if not isFiniteNumber(rate.burst) or rate.burst < 1 or rate.burst % 1 ~= 0 then
		return prefix .. "rate.burst muss eine ganze Zahl >= 1 sein"
	end
	return nil
end

local function checkValue(spec: ParamSpec, value: any): string?
	local kind = spec.kind
	if kind == "integer" or kind == "number" then
		if not isFiniteNumber(value) then
			return "keine endliche Zahl"
		end
		if kind == "integer" and value % 1 ~= 0 then
			return "keine ganze Zahl"
		end
		local min = spec.min :: number
		local max = spec.max :: number
		if value < min or value > max then
			return string.format("außerhalb %s bis %s", tostring(min), tostring(max))
		end
	elseif kind == "string" then
		if type(value) ~= "string" then
			return "kein Text"
		end
		local maxLength = spec.maxLength :: number
		if #value > maxLength or #value < (spec.minLength or 0) then
			return string.format("Länge %d nicht erlaubt (höchstens %d Bytes)", #value, maxLength)
		end
		if utf8.len(value) == nil then
			return "kein gültiges UTF-8"
		end
	elseif kind == "boolean" then
		if type(value) ~= "boolean" then
			return "kein Wahrheitswert"
		end
	elseif kind == "enum" then
		if type(value) ~= "string" or table.find(spec.values :: { string }, value) == nil then
			return "kein erlaubter Wert"
		end
	elseif kind == "vector3" then
		if typeof(value) ~= "Vector3" then
			return "kein Vector3"
		end
		local vector = value :: Vector3
		if
			not (isFiniteNumber(vector.X) and isFiniteNumber(vector.Y) and isFiniteNumber(vector.Z))
		then
			return "Vector3 nicht endlich"
		end
		if vector.Magnitude > (spec.maxMagnitude :: number) then
			return "Vector3 zu lang"
		end
	end
	return nil
end

-- Prüft die Argumente eines Client-Aufrufs. args = table.pack(...) (ohne den Spieler).
-- Rückgabe: (true, nil) oder (false, Grund).
function RemoteValidator.validateArgs(
	params: { ParamSpec },
	args: { [any]: any },
	count: number
): (boolean, string?)
	if count > #params then
		return false, string.format("zu viele Argumente (%d, erlaubt %d)", count, #params)
	end
	for index, spec in params do
		local value = args[index]
		if value == nil then
			if not spec.optional then
				return false, string.format("Argument %d fehlt", index)
			end
		else
			local err = checkValue(spec, value)
			if err then
				return false, string.format("Argument %d: %s", index, err)
			end
		end
	end
	return true, nil
end

return RemoteValidator

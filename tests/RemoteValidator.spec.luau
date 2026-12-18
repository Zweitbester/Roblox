--!strict
-- Tests für ReplicatedStorage.Shared.RemoteValidator (Gateway-Prüfung, T-0016).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local RemoteDefinitions = require(ReplicatedStorage.Shared.RemoteDefinitions)
local RemoteValidator = require(ReplicatedStorage.Shared.RemoteValidator)

local tests: { [string]: () -> () } = {}

local SELL_PARAMS: { RemoteValidator.ParamSpec } = {
	{ kind = "string", maxLength = 8 },
	{ kind = "integer", min = 1, max = 20 },
	{ kind = "boolean", optional = true },
}

local function check(params: { RemoteValidator.ParamSpec }, ...: any): (boolean, string?)
	local args = table.pack(...)
	return RemoteValidator.validateArgs(params, args, args.n)
end

tests["gültige Argumente werden angenommen"] = function()
	local ok, err = check(SELL_PARAMS, "haendler", 5, true)
	Expect.truthy(ok, "mit optionalem Argument")
	Expect.isNil(err, "Fehler")
	Expect.truthy((check(SELL_PARAMS, "haendler", 20)), "ohne optionales Argument, Obergrenze")
end

tests["falsche Typen und fehlende Pflichtargumente werden abgelehnt"] = function()
	local ok, err = check(SELL_PARAMS, 5, 5)
	Expect.equal(ok, false, "Zahl statt Text")
	Expect.contains(err, "Argument 1", "Meldung")
	Expect.equal((check(SELL_PARAMS, "haendler", "5")), false, "Text statt Zahl")
	Expect.equal((check(SELL_PARAMS, "haendler", { 5 })), false, "Tabelle statt Zahl")
	Expect.equal((check(SELL_PARAMS, "haendler")), false, "Pflichtargument fehlt")
	Expect.equal((check(SELL_PARAMS, "haendler", 5, "ja")), false, "Text statt Wahrheitswert")
end

tests["Bereich, Kommazahlen, NaN und inf werden abgelehnt"] = function()
	Expect.equal((check(SELL_PARAMS, "haendler", 0)), false, "unter min")
	Expect.equal((check(SELL_PARAMS, "haendler", 21)), false, "über max")
	Expect.equal((check(SELL_PARAMS, "haendler", 2.5)), false, "Kommazahl")
	Expect.equal((check(SELL_PARAMS, "haendler", 0 / 0)), false, "NaN")
	Expect.equal((check(SELL_PARAMS, "haendler", math.huge)), false, "inf")
	local numberParams: { RemoteValidator.ParamSpec } = { { kind = "number", min = -1, max = 1 } }
	Expect.truthy((check(numberParams, 0.25)), "Kommazahl bei number")
	Expect.equal((check(numberParams, -math.huge)), false, "-inf bei number")
end

tests["zu viele Argumente werden abgelehnt"] = function()
	local ok, err = check(SELL_PARAMS, "haendler", 5, true, "extra")
	Expect.equal(ok, false, "viertes Argument")
	Expect.contains(err, "zu viele Argumente", "Meldung")
end

tests["Textlänge, UTF-8 und Enum werden geprüft"] = function()
	Expect.equal((check(SELL_PARAMS, "zu-langer-text", 5)), false, "zu lang")
	Expect.equal((check(SELL_PARAMS, "\255\254", 5)), false, "ungültiges UTF-8")
	local enumParams: { RemoteValidator.ParamSpec } =
		{ { kind = "enum", values = { "nest", "hoard" } } }
	Expect.truthy((check(enumParams, "hoard")), "erlaubter Wert")
	Expect.equal((check(enumParams, "boss")), false, "nicht erlaubter Wert")
end

tests["Vector3 wird auf Typ, Endlichkeit und Länge geprüft"] = function()
	local params: { RemoteValidator.ParamSpec } = { { kind = "vector3", maxMagnitude = 10 } }
	Expect.truthy((check(params, Vector3.new(3, 4, 0))), "gültig")
	Expect.equal((check(params, Vector3.new(100, 0, 0))), false, "zu lang")
	Expect.equal((check(params, Vector3.new(0 / 0, 0, 0))), false, "NaN")
	Expect.equal((check(params, CFrame.new())), false, "CFrame statt Vector3")
end

tests["fehlerhafte Definitionen werden erkannt"] = function()
	local good: any = {
		name = "VendorSell",
		kind = "event",
		params = SELL_PARAMS,
		rate = { burst = 5, perSecond = 2 },
	}
	Expect.isNil(RemoteValidator.checkDefinition(good), "gültige Definition")

	local badName = table.clone(good)
	badName.name = "vendor sell"
	Expect.truthy(RemoteValidator.checkDefinition(badName), "Name nicht PascalCase")

	local noRange = table.clone(good)
	noRange.params = { { kind = "integer", min = 1 } }
	Expect.contains(RemoteValidator.checkDefinition(noRange), "min und max", "integer ohne max")

	local noRate = table.clone(good)
	noRate.rate = { burst = 0, perSecond = 2 }
	Expect.contains(RemoteValidator.checkDefinition(noRate), "burst", "burst 0")
end

tests["alle Einträge in RemoteDefinitions sind gültig und eindeutig"] = function()
	local seen: { [string]: boolean } = {}
	for _, definition in RemoteDefinitions do
		Expect.isNil(RemoteValidator.checkDefinition(definition), definition.name)
		Expect.isNil(seen[definition.name], "doppelt: " .. definition.name)
		seen[definition.name] = true
	end
end

return tests

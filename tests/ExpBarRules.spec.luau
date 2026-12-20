--!strict
-- Tests für ReplicatedStorage.Shared.ExpBarRules (T-0038): Anzeigewerte der EXP-Leiste.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local ExpBarRules = require(ReplicatedStorage.Shared.ExpBarRules)

local tests: { [string]: () -> () } = {}

tests["halbe Stufe: Anteil 0,5, keine Schuld"] = function()
	local model = assert(ExpBarRules.model(3, 50, 100, nil), "model")
	Expect.equal(model.fraction, 0.5, "fraction")
	Expect.equal(model.debt, 0, "debt")
	Expect.equal(model.debtFraction, 0, "debtFraction")
	Expect.equal(model.maxLevel, false, "maxLevel")
end

tests["Schuld wird als Anteil der Stufe gedeckelt"] = function()
	local model = assert(ExpBarRules.model(5, 10, 200, 50), "model")
	Expect.equal(model.debt, 50, "debt")
	Expect.equal(model.debtFraction, 0.25, "debtFraction")
	local over = assert(ExpBarRules.model(5, 10, 200, 900), "over")
	Expect.equal(over.debtFraction, 1, "gedeckelt")
end

tests["Erfahrung über Bedarf wird auf voll begrenzt"] = function()
	local model = assert(ExpBarRules.model(2, 150, 100, 0), "model")
	Expect.equal(model.fraction, 1, "fraction")
end

tests["Höchststufe: voll, ohne Bedarf, keine Schuldanteil"] = function()
	local model = assert(ExpBarRules.model(30, 7, nil, 12), "model")
	Expect.equal(model.maxLevel, true, "maxLevel")
	Expect.equal(model.fraction, 1, "fraction")
	Expect.equal(model.debtFraction, 0, "debtFraction")
	Expect.equal(model.debt, 12, "debt bleibt sichtbar")
end

tests["ungültige Werte ergeben nil"] = function()
	Expect.equal(ExpBarRules.model(0, 0, 100, 0), nil, "Stufe 0")
	Expect.equal(ExpBarRules.model(1, -1, 100, 0), nil, "negative EP")
	Expect.equal(ExpBarRules.model(1, 0, 0, 0), nil, "Bedarf 0")
	Expect.equal(ExpBarRules.model(1, 0, 100, -5), nil, "negative Schuld")
	Expect.equal(ExpBarRules.model("1", 0, 100, 0), nil, "Text als Stufe")
	Expect.equal(ExpBarRules.model(1, 0 / 0, 100, 0), nil, "NaN")
end

tests["Kommazahlen werden abgerundet"] = function()
	local model = assert(ExpBarRules.model(2, 10.9, 100.7, 3.5), "model")
	Expect.equal(model.xp, 10, "xp")
	Expect.equal(model.xpToNext, 100, "xpToNext")
	Expect.equal(model.debt, 3, "debt")
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.CharacterPreview (T-0017 UI): Zahlenformate und Vorschau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterPreview = require(ReplicatedStorage.Shared.CharacterPreview)
local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function rules(): CharacterRules.Rules
	local loaded, err = CharacterRules.load(CharacterTestData.raw())
	return assert(loaded, err)
end

tests["Zahlen und Prozent werden gerundet"] = function()
	Expect.equal(CharacterPreview.formatNumber(12, 0), "12", "ganze Zahl")
	Expect.equal(CharacterPreview.formatNumber(1.26, 1), "1.3", "eine Stelle")
	Expect.equal(CharacterPreview.formatPercent(0.05), "5%", "fünf Prozent")
	Expect.equal(CharacterPreview.formatPercent(0.0525), "5.3%", "Rundung")
end

tests["Ork Krieger: Attributzeilen mit Boni, Reihenfolge wie stats.json"] = function()
	local r = rules()
	local preview = assert(CharacterPreview.build(r, "ork", "krieger"))
	Expect.equal(#preview.attributes, #r.stats.attributes, "Anzahl")
	local strength = preview.attributes[1]
	Expect.equal(strength.id, "strength", "erstes Attribut")
	Expect.equal(strength.value, 15, "STÄ 10 + 3 + 2")
	Expect.equal(strength.raceBonus, 3, "Rassenbonus")
	Expect.equal(strength.classBonus, 2, "Klassenbonus")
	Expect.equal(preview.attributes[3].value, 12, "KON 10 + 2")
end

tests["Vorschau enthält alle abgeleiteten Werte als Text"] = function()
	local preview = assert(CharacterPreview.build(rules(), "mensch", "magier"))
	Expect.equal(#preview.derived, 7, "Anzahl")
	for _, row in preview.derived do
		Expect.truthy(row.display ~= "", row.id)
	end
	Expect.equal(preview.derived[1].id, "hp", "LP zuerst")
end

tests["Unbekannte Rasse oder Klasse liefern einen Code"] = function()
	local r = rules()
	local _, raceCode = CharacterPreview.build(r, "drache", "krieger")
	Expect.equal(raceCode, "unknownRace", "Rasse")
	local _, classCode = CharacterPreview.build(r, "ork", "waechter")
	Expect.equal(classCode, "unknownClass", "Nur Startklassen")
end

return tests

--!strict
-- CharacterTestData: Balancing-Daten für die Charakter-Tests (T-0017). Kein Test (Name ohne .spec).
-- Liefert tiefe Kopien der JSON-Module aus ReplicatedStorage.Data.balance, damit Tests Werte verändern
-- dürfen, ohne andere Tests oder das Spiel zu beeinflussen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)

local CharacterTestData = {}

function CharacterTestData.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = CharacterTestData.deepCopy(item)
	end
	return copy
end

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

-- Frische Kopien aller Rohdaten.
function CharacterTestData.raw(): CharacterRules.RawBalance
	return {
		stats = balance("stats"),
		progression = balance("progression"),
		races = balance("races"),
		raceAccessories = balance("raceAccessories"),
		classes = balance("classes"),
		skillCast = balance("skillCast"),
	}
end

-- Geprüfte Regeln aus den echten Daten (Fehler beim Laden = Testfehler).
function CharacterTestData.rules(): CharacterRules.Rules
	local rules, err = CharacterRules.load(CharacterTestData.raw())
	return assert(rules, err)
end

return CharacterTestData

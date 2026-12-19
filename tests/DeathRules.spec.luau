--!strict
-- Tests für ReplicatedStorage.Shared.DeathRules (D-0021, T-0027): Todesregeln.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local DeathRules = require(ReplicatedStorage.Shared.DeathRules)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function raw(): any
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	local copy: any = CharacterTestData.deepCopy(require(module :: ModuleScript))
	return copy.death
end

local function config(): DeathRules.Config
	local loaded, err = DeathRules.load(raw())
	return assert(loaded, err)
end

tests["load: echte Daten (Ebene 10 frei, 5 %, Deckel 15 %, Tilgung 50 %); Fehler werden abgelehnt"] = function()
	local c = config()
	Expect.equal(c.freeUntilLayer, 10)
	Expect.equal(c.debtFractionOfLevelXp, 0.05)
	Expect.equal(c.maxDebtFractionOfLevelXp, 0.15)
	Expect.equal(c.repayShare, 0.5)
	Expect.truthy(select(2, DeathRules.load(nil)), "nil")
	local bad = raw()
	bad.repayShare = 1.5
	Expect.truthy(select(2, DeathRules.load(bad)), "repayShare über 1")
	local capBelow = raw()
	capBelow.maxDebtFractionOfLevelXp = 0.01
	Expect.truthy(select(2, DeathRules.load(capBelow)), "Deckel unter Schuld je Tod")
end

tests["Ebenen 1 bis 10 ohne Strafe, ab Ebene 11 mit"] = function()
	local c = config()
	Expect.equal(DeathRules.penaltyApplies(c, 1), false)
	Expect.equal(DeathRules.penaltyApplies(c, 10), false, "Boss-Ebene")
	Expect.truthy(DeathRules.penaltyApplies(c, 11))
	Expect.equal(DeathRules.debtAfterDeath(c, 10, 1000, 0), 0, "keine Schuld in Ebene 10")
end

tests["Schuld: 5 % der Stufen-Erfahrung je Tod, Deckel 15 %, mindestens 1"] = function()
	local c = config()
	Expect.equal(DeathRules.debtAfterDeath(c, 11, 1000, 0), 50, "erster Tod")
	Expect.equal(DeathRules.debtAfterDeath(c, 11, 1000, 50), 100, "zweiter Tod")
	Expect.equal(DeathRules.debtAfterDeath(c, 11, 1000, 140), 150, "auf den Deckel begrenzt")
	Expect.equal(DeathRules.debtAfterDeath(c, 11, 1000, 150), 150, "am Deckel: unverändert")
	Expect.equal(DeathRules.debtAfterDeath(c, 11, 10, 0), 1, "mindestens 1")
	Expect.equal(DeathRules.debtAfterDeath(c, 40, 0, 7), 7, "ohne Stufen-Erfahrung unverändert")
end

tests["Tilgung: die Hälfte jedes Gewinns geht in die Schuld, nie unter 0"] = function()
	local c = config()
	local granted, debt = DeathRules.applyGain(c, 50, 20)
	Expect.equal(granted, 10, "10 vergeben")
	Expect.equal(debt, 40, "10 getilgt")
	granted, debt = DeathRules.applyGain(c, 3, 20)
	Expect.equal(granted, 17, "Schuld nur 3")
	Expect.equal(debt, 0, "getilgt")
	granted, debt = DeathRules.applyGain(c, 0, 20)
	Expect.equal(granted, 20, "ohne Schuld alles")
	Expect.equal(debt, 0)
	granted, debt = DeathRules.applyGain(c, 10, 1)
	Expect.equal(granted, 1, "1 XP: floor(0,5) = 0 getilgt")
	Expect.equal(debt, 10)
end

return tests

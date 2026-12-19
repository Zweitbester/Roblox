--!strict
-- Tests für ReplicatedStorage.Shared.ThreatTable (T-0027): Aggro-Tabelle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterTestData = require(script.Parent.CharacterTestData)
local Expect = require(script.Parent.Expect)
local ThreatTable = require(ReplicatedStorage.Shared.ThreatTable)

local tests: { [string]: () -> () } = {}

local function config(): ThreatTable.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	local raw: any = CharacterTestData.deepCopy(require(module :: ModuleScript))
	local loaded, err = ThreatTable.load(raw.threat)
	return assert(loaded, err)
end

tests["load: echte Daten sind gültig, fehlerhafte werden abgelehnt"] = function()
	local c = config()
	Expect.equal(c.switchFactor, 1.3)
	Expect.truthy(select(2, ThreatTable.load(nil)), "nil")
	local bad = {
		perDamage = 1,
		perHealing = 0.5,
		switchFactor = 0.9,
		decayPerSecond = 0,
		resetOnLeash = true,
	}
	Expect.truthy(select(2, ThreatTable.load(bad)), "switchFactor unter 1")
end

tests["Schaden und Heilung: Bedrohung = Schaden x perDamage + Heilung x perHealing"] = function()
	local c = config()
	local t = ThreatTable.new()
	Expect.truthy(ThreatTable.isEmpty(t), "leer")
	ThreatTable.addDamage(t, c, 1, 100)
	ThreatTable.addHealing(t, c, 2, 100)
	Expect.equal(ThreatTable.get(t, 1), 100 * c.perDamage)
	Expect.equal(ThreatTable.get(t, 2), 100 * c.perHealing)
	Expect.equal(ThreatTable.get(t, 3), 0, "unbekannt")
	ThreatTable.addDamage(t, c, 1, -5)
	Expect.equal(ThreatTable.get(t, 1), 100 * c.perDamage, "negativer Schaden ändert nichts")
end

tests["target: höchste Bedrohung, bei Gleichstand die kleinere Id"] = function()
	local c = config()
	local t = ThreatTable.new()
	Expect.isNil(ThreatTable.target(t, c, nil), "leere Tabelle")
	ThreatTable.add(t, 7, 10)
	ThreatTable.add(t, 3, 10)
	Expect.equal(ThreatTable.target(t, c, nil), 3, "Gleichstand")
end

tests["target: Wechsel erst bei 130 % der Bedrohung des aktuellen Ziels"] = function()
	local c = config()
	local t = ThreatTable.new()
	ThreatTable.add(t, 1, 100)
	Expect.equal(ThreatTable.target(t, c, nil), 1)
	ThreatTable.add(t, 2, 129)
	Expect.equal(ThreatTable.target(t, c, nil), 1, "129 < 130")
	ThreatTable.add(t, 2, 1)
	Expect.equal(ThreatTable.target(t, c, nil), 2, "130 erreicht")
end

tests["target: ungültige Spieler werden übersprungen, bleiben aber in der Tabelle"] = function()
	local c = config()
	local t = ThreatTable.new()
	ThreatTable.add(t, 1, 500)
	ThreatTable.add(t, 2, 10)
	Expect.equal(ThreatTable.target(t, c, nil), 1)
	local only2 = function(id: number): boolean
		return id == 2
	end
	Expect.equal(ThreatTable.target(t, c, only2), 2, "1 ist ungültig")
	Expect.equal(ThreatTable.get(t, 1), 500, "Eintrag bleibt")
	Expect.equal(ThreatTable.target(t, c, nil), 1, "wieder gültig: höchste Bedrohung gewinnt")
end

tests["taunt: Spotter bekommt die höchste Bedrohung und ist sofort Ziel"] = function()
	local c = config()
	local t = ThreatTable.new()
	ThreatTable.add(t, 1, 100)
	ThreatTable.add(t, 2, 40)
	Expect.equal(ThreatTable.target(t, c, nil), 1)
	ThreatTable.taunt(t, 2, 1)
	Expect.equal(ThreatTable.get(t, 2), 100, "auf die höchste gesetzt")
	Expect.equal(ThreatTable.target(t, c, nil), 2, "sofort Ziel")
	local empty = ThreatTable.new()
	ThreatTable.taunt(empty, 5, 1)
	Expect.equal(ThreatTable.target(empty, c, nil), 5, "ohne Tabelle sofort Ziel")
end

tests["remove und reset: Spieler verlässt den Server, Leine"] = function()
	local c = config()
	local t = ThreatTable.new()
	ThreatTable.add(t, 1, 100)
	ThreatTable.add(t, 2, 50)
	Expect.equal(ThreatTable.target(t, c, nil), 1)
	ThreatTable.remove(t, 1)
	Expect.equal(ThreatTable.target(t, c, nil), 2, "nächster")
	ThreatTable.reset(t)
	Expect.truthy(ThreatTable.isEmpty(t), "leer")
	Expect.isNil(ThreatTable.target(t, c, nil))
end

tests["decay: 0 ändert nichts, sonst Anteil je Sekunde"] = function()
	local c = config()
	local t = ThreatTable.new()
	ThreatTable.add(t, 1, 100)
	ThreatTable.decay(t, c, 10)
	Expect.equal(ThreatTable.get(t, 1), 100, "decayPerSecond 0")
	local decaying: ThreatTable.Config = {
		perDamage = 1,
		perHealing = 0.5,
		switchFactor = 1.3,
		decayPerSecond = 0.1,
		resetOnLeash = true,
	}
	ThreatTable.decay(t, decaying, 2)
	Expect.near(ThreatTable.get(t, 1), 80, 1e-9, "2 s x 10 %")
end

return tests

--!strict
-- Tests für ReplicatedStorage.Shared.PotionChoice (T-0055, UI): Auswahlregel, Meldungen, Touch-Lage.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ConsumableRules = require(ReplicatedStorage.Shared.ConsumableRules)
local Expect = require(script.Parent.Expect)
local PotionChoice = require(ReplicatedStorage.Shared.PotionChoice)

local tests: { [string]: () -> () } = {}

local function config(): ConsumableRules.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("consumables")
	local raw: any = require(module :: ModuleScript)
	local loaded, err = ConsumableRules.load(raw)
	return assert(loaded, err)
end

local STACKS: { PotionChoice.Stack } = {
	{ id = "potion.healLarge.1", amount = 1 },
	{ id = "potion.healSmall.1", amount = 3 },
	{ id = "potion.heal.1", amount = 2 },
	{ id = "potion.mana.1", amount = 4 },
	{ id = "raw.herb.1", amount = 9 },
}

tests["Wenig fehlt: der kleinste Trank"] = function()
	local id = PotionChoice.choose(config(), STACKS, "heal", 1, 90, 100)
	Expect.equal(id, "potion.healSmall.1", "klein")
end

tests["Mehr fehlt: der kleinste, der auffüllt"] = function()
	local id = PotionChoice.choose(config(), STACKS, "heal", 1, 70, 100)
	Expect.equal(id, "potion.heal.1", "normal")
end

tests["Keiner reicht: der stärkste"] = function()
	local id = PotionChoice.choose(config(), STACKS, "heal", 1, 5, 100)
	Expect.equal(id, "potion.healLarge.1", "groß")
end

tests["Veralteter Trank zählt halb"] = function()
	local stacks: { PotionChoice.Stack } = {
		{ id = "potion.heal.1", amount = 1 },
		{ id = "potion.healSmall.3", amount = 1 },
	}
	-- Stufe 30: heal.1 (Stufe 5) wirkt nur 17,5 %, healSmall.3 (Stufe 25) 20 %.
	local id = PotionChoice.choose(config(), stacks, "heal", 30, 81, 100)
	Expect.equal(id, "potion.healSmall.3", "frischer Trank füllt")
end

tests["Ohne Trank der Gruppe keine Wahl, Anzahl je Gruppe"] = function()
	Expect.isNil(PotionChoice.choose(config(), {}, "heal", 1, 1, 100), "leer")
	Expect.equal(PotionChoice.count(config(), STACKS, "heal"), 6, "Heiltränke")
	Expect.equal(PotionChoice.count(config(), STACKS, "mana"), 4, "Manatränke")
end

tests["Nur Heil- und Manatränke sind benutzbar"] = function()
	Expect.isNil(PotionChoice.potionOf(config(), "potion.stamina.1"), "Ausdauer")
	Expect.isNil(PotionChoice.potionOf(config(), "raw.herb.1"), "Material")
	Expect.truthy(PotionChoice.potionOf(config(), "potion.manaSmall.2"), "Mana")
end

tests["Meldungsschlüssel; ohne Code keine Meldung"] = function()
	Expect.equal(PotionChoice.messageKey(true, "ok", "mana"), "item.use.ok.mana", "Erfolg")
	Expect.equal(
		PotionChoice.messageKey(false, "fullHealth", "heal"),
		"item.use.fullHealth",
		"Ablehnung"
	)
	Expect.isNil(PotionChoice.messageKey(nil, nil, nil), "Rate")
end

tests["Trank-Knöpfe liegen außerhalb des Bogens und überlappen nicht"] = function()
	local skills = { { x = -94, y = 0 }, { x = -166, y = 0 }, { x = 0, y = -166 } }
	local heal, mana = PotionChoice.touchPoints(skills, 64, 8, 180)
	Expect.near(heal.x, -238, 1e-6, "außen links")
	Expect.near(heal.y, 0, 1e-6, "auf Höhe des Angriffsknopfs")
	local distance = math.sqrt((heal.x - mana.x) ^ 2 + (heal.y - mana.y) ^ 2)
	Expect.near(distance, 72, 1e-6, "Abstand")
	Expect.near(mana.x, -310, 1e-6, "Mana weiter außen")
end

return tests

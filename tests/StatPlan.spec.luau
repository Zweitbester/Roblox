--!strict
-- Tests für ReplicatedStorage.Shared.StatPlan (T-0056): geplante Verteilung, Grenzen, Vorschau, Hinweis.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local Expect = require(script.Parent.Expect)
local StatPlan = require(ReplicatedStorage.Shared.StatPlan)

local tests: { [string]: () -> () } = {}

local function combat(rules: CharacterRules.Rules): CombatRules.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	local raw: any = require(module :: ModuleScript)
	local loaded, err = CombatRules.load(raw, CombatRules.primaryAttributes(rules.classes))
	return assert(loaded, err)
end

-- Server-Ansicht eines Ork-Kriegers auf Stufe 5 (8 freie Punkte).
local function view(rules: CharacterRules.Rules): StatPlan.CharacterInfo
	local data = assert(CharacterRules.create(rules, "ork", "krieger", 0))
	return {
		race = data.race,
		startClass = data.startClass,
		level = 5,
		freePoints = 8,
		allocated = data.allocated,
		attributes = CharacterRules.attributes(rules, data),
	}
end

local function row(preview: StatPlan.Preview, id: string): StatPlan.AttributeRow
	for _, entry in preview.attributes do
		if entry.id == id then
			return entry
		end
	end
	error("Attribut fehlt: " .. id)
end

local function derived(preview: StatPlan.Preview, id: string): StatPlan.DerivedRow
	for _, entry in preview.derived do
		if entry.id == id then
			return entry
		end
	end
	error("Wert fehlt: " .. id)
end

tests["Plus plant nur, solange freie Punkte da sind"] = function()
	local rules = CharacterTestData.rules()
	local character = view(rules)
	character.freePoints = 2
	local cap = rules.stats.attributeCap
	local plan: StatPlan.Plan = {}
	plan = StatPlan.change(plan, "strength", 1, character, cap)
	plan = StatPlan.change(plan, "wisdom", 1, character, cap)
	local after, changed = StatPlan.change(plan, "strength", 1, character, cap)
	Expect.equal(changed, false, "kein dritter Punkt")
	Expect.equal(StatPlan.total(after), 2, "Summe")
end

tests["Minus geht nicht unter null"] = function()
	local rules = CharacterTestData.rules()
	local character = view(rules)
	local cap = rules.stats.attributeCap
	local _, changed = StatPlan.change({}, "strength", -1, character, cap)
	Expect.equal(changed, false, "nichts zu entfernen")
	local plan = StatPlan.change({ strength = 1 }, "strength", -1, character, cap)
	Expect.isNil(plan.strength, "Eintrag entfernt")
end

tests["Obergrenze sperrt Plus"] = function()
	local rules = CharacterTestData.rules()
	local character = view(rules)
	local cap = rules.stats.attributeCap
	character.attributes.strength = cap - 1
	Expect.equal(StatPlan.canAdd({}, "strength", character, cap), true, "einer passt")
	Expect.equal(StatPlan.canAdd({ strength = 1 }, "strength", character, cap), false, "voll")
end

tests["Plan wird an weniger freie Punkte angepasst"] = function()
	local rules = CharacterTestData.rules()
	local character = view(rules)
	character.freePoints = 3
	local plan = StatPlan.reconcile(
		{ strength = 2, constitution = 2, charisma = 1 },
		character,
		rules.stats.attributeCap,
		rules.stats.attributes
	)
	Expect.deepEqual(plan, { strength = 2, constitution = 1 }, "gekürzt in Reihenfolge")
end

tests["Anfrage nennt jedes Attribut in der Reihenfolge von stats.json"] = function()
	local rules = CharacterTestData.rules()
	local args = StatPlan.request({ constitution = 3 }, rules.stats.attributes)
	Expect.deepEqual(args, { 0, 0, 3, 0, 0, 0 }, "Argumente")
end

tests["Vorschau: Hauptattribut empfohlen, LP und Schaden steigen"] = function()
	local rules = CharacterTestData.rules()
	local preview =
		StatPlan.preview(rules, combat(rules), view(rules), nil, { strength = 2, constitution = 1 })
	Expect.equal(row(preview, "strength").recommended, true, "STÄ empfohlen")
	Expect.equal(row(preview, "intelligence").recommended, false, "INT nicht")
	Expect.equal(row(preview, "strength").after - row(preview, "strength").current, 2, "plus 2")
	local hp = derived(preview, "hp")
	Expect.equal(hp.after - hp.before, rules.derived.hp.perConstitution, "LP je KON")
	local damage = derived(preview, "damage")
	Expect.truthy(damage.after > damage.before, "Schaden steigt")
end

tests["Vorschau ohne Kampfdaten hat keine Schadenszeile"] = function()
	local rules = CharacterTestData.rules()
	local preview = StatPlan.preview(rules, nil, view(rules), nil, {})
	for _, entry in preview.derived do
		Expect.truthy(entry.id ~= "damage", "keine Schadenszeile")
		Expect.equal(entry.after, entry.before, entry.id .. " unverändert ohne Plan")
	end
end

tests["Gelernte Hauptklasse bestimmt Empfehlung und Bonus"] = function()
	local rules = CharacterTestData.rules()
	local character = view(rules)
	local classes: StatPlan.ClassInfo = {
		main = "magier",
		attributeBonus = { intelligence = 2 },
		classes = { { id = "magier", acquiring = false } },
	}
	local preview = StatPlan.preview(rules, nil, character, classes, {})
	Expect.equal(preview.classId, "magier", "Klasse")
	Expect.equal(row(preview, "intelligence").recommended, true, "INT empfohlen")
	Expect.equal(
		row(preview, "intelligence").current,
		character.attributes.intelligence + 2,
		"mit Klassenbonus"
	)
end

tests["Klasse in Aneignung zählt nicht"] = function()
	local rules = CharacterTestData.rules()
	local profile = StatPlan.classProfile(rules, "krieger", {
		main = "magier",
		attributeBonus = { intelligence = 2 },
		classes = { { id = "magier", acquiring = true } },
	})
	Expect.equal(profile.classId, "krieger", "Startklasse")
	Expect.isNil(profile.attributeBonus.intelligence, "kein Bonus")
end

tests["Hinweis nur beim Stufenaufstieg"] = function()
	local rules = CharacterTestData.rules()
	local before = view(rules)
	local after = view(rules)
	after.level = before.level + 1
	after.freePoints = before.freePoints + 2
	Expect.equal(StatPlan.levelUpPoints(before, after), 2, "Aufstieg")
	Expect.equal(StatPlan.levelUpPoints(nil, after), 0, "erster Stand")
	Expect.equal(StatPlan.levelUpPoints(before, before), 0, "keine Änderung")
end

tests["Vorschau rechnet die Ausrüstung ein"] = function()
	local rules = CharacterTestData.rules()
	local gear = EquipmentStats.empty()
	gear.weaponDamage = 100
	gear.maxHpBonus = 0.1
	gear.evasionPenalty = 0.5
	local plain = StatPlan.preview(rules, combat(rules), view(rules), nil, {})
	local geared = StatPlan.preview(rules, combat(rules), view(rules), nil, {}, gear)
	Expect.truthy(derived(geared, "damage").before > derived(plain, "damage").before, "Waffe")
	Expect.equal(
		derived(geared, "hp").before,
		EquipmentStats.maxHp(derived(plain, "hp").before, gear),
		"LP-Bonus"
	)
	Expect.near(
		derived(geared, "evasion").before,
		derived(plain, "evasion").before * 0.5,
		1e-6,
		"Ausweich-Abzug"
	)
end

return tests

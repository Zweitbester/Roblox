--!strict
-- Tests für die Ausrüstung im Kampf (T-0054): Shared.EquipmentStats und die Anbindung in CombatRules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local Expect = require(script.Parent.Expect)
local InventoryTestData = require(script.Parent.InventoryTestData)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9
local NOW = 1_765_000_000

local function rules(): CharacterRules.Rules
	return CharacterTestData.rules()
end

local function combat(): CombatRules.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	local raw = CharacterTestData.deepCopy(require(module :: ModuleScript))
	local config, err = CombatRules.load(raw, CombatRules.primaryAttributes(rules().classes))
	return assert(config, err)
end

local function gearConfig(): EquipmentStats.Config
	local raw = InventoryTestData.raw()
	local config, err = EquipmentStats.load(raw.equipment, raw.crafting, raw.uniques)
	return assert(config, err)
end

local function item(
	slot: string,
	itemLevel: number,
	armorClass: string?,
	quality: string?
): ItemCatalog.Instance
	local inst, err =
		ItemCatalog.newEquipment(InventoryTestData.items(), slot, itemLevel, armorClass, quality)
	return assert(inst, err)
end

local function compute(
	equipment: { [string]: ItemCatalog.Instance },
	classId: string?
): EquipmentStats.Gear
	return EquipmentStats.compute(gearConfig(), rules().derived, equipment, classId or "krieger")
end

local function character(level: number): CharacterRules.CharacterData
	local data = assert(CharacterRules.create(rules(), "mensch", "krieger", NOW))
	data.level = level
	return data
end

local function damageWith(level: number, gear: EquipmentStats.Gear?): number
	local attacker = CombatRules.playerAttacker(rules(), combat(), character(level), nil, gear)
	return attacker.weaponDamage
end

tests["compute: nichts angelegt ergibt leere Werte"] = function()
	Expect.deepEqual(compute({}), EquipmentStats.empty())
end

tests["compute: Waffenschaden aus Stufe, Waffenfaktor und Qualität"] = function()
	local one = compute({ mainHand = item("oneHandedWeapon", 10) })
	Expect.near(one.weaponDamage, 22, EPSILON, "6 + 1,6 × 10")
	local two = compute({ mainHand = item("twoHandedWeapon", 10) })
	Expect.near(two.weaponDamage, 22 * 1.35, EPSILON, "Zweihand × 1,35")
	local quality = gearConfig().qualityFactor
	for id, factor in quality do
		local gear = compute({ mainHand = item("oneHandedWeapon", 10, nil, id) })
		Expect.near(gear.weaponDamage, 22 * factor, EPSILON, "Qualität " .. id)
	end
end

tests["compute: Haltbarkeit 0 halbiert Waffe und Rüstung"] = function()
	local sword = item("oneHandedWeapon", 10)
	sword.durability = 0
	local chest = item("chest", 10, "heavy")
	chest.durability = 0
	local gear = compute({ mainHand = sword, chest = chest })
	Expect.near(gear.weaponDamage, 11, EPSILON)
	Expect.near(gear.armor, 0.35 * 66 * 0.5, EPSILON)
end

tests["compute: voller schwerer Satz = Formel, Ausweichen −12 %"] = function()
	local gear = compute({
		head = item("helmet", 10, "heavy"),
		chest = item("chest", 10, "heavy"),
		legs = item("legs", 10, "heavy"),
		hands = item("gloves", 10, "heavy"),
		feet = item("boots", 10, "heavy"),
	})
	Expect.near(gear.armor, 66, EPSILON, "6 + 6 × 10")
	Expect.near(gear.evasionPenalty, 0.12, EPSILON)
	Expect.equal(gear.weaponDamage, 0, "Handschuhe sind für Krieger keine Waffe")
end

tests["compute: Schild gibt 15 % der schweren Formel"] = function()
	local gear = compute({ offHand = item("shield", 10) })
	Expect.near(gear.armor, 0.15 * 66, EPSILON)
	Expect.equal(gear.evasionPenalty, 0)
end

tests["compute: Faustkämpfer nutzt Handschuhe als Waffe"] = function()
	local equipment = { hands = item("gloves", 10, "light") }
	for _, classId in { "faustkaempfer", "windfaust", "klingenasket" } do
		Expect.near(compute(equipment, classId).weaponDamage, 22, EPSILON, classId)
	end
end

tests["compute: Unikat-Wirkungen (Brust: maximale LP, Zweihand: Schaden)"] = function()
	local items = InventoryTestData.items()
	local chest = assert(ItemCatalog.newUnique(items, "u.knorrmahd.5", "a"))
	local blade = assert(ItemCatalog.newUnique(items, "u.knorrmahd.2", "b"))
	local gear = compute({ chest = chest, mainHand = blade })
	Expect.near(gear.maxHpBonus, 0.044, EPSILON, "4 % + 0,4 % × Thema 1")
	Expect.near(gear.damageDealt, 0.044, EPSILON)
	Expect.truthy(gear.armor > 0, "Rüstungsart kommt aus der Vorlage")
	Expect.equal(EquipmentStats.maxHp(250, gear), 261)
	Expect.equal(EquipmentStats.maxHp(250, nil), 250)
end

tests["playerAttacker: waffenlos W der Stufe × 0,95"] = function()
	Expect.near(damageWith(10, nil), 22 * 0.95, EPSILON)
	Expect.near(damageWith(10, compute({})), 22 * 0.95, EPSILON)
end

tests["playerAttacker: gleichstufige Waffe ist in keiner Qualität schlechter als keine"] = function()
	local bare = damageWith(10, nil)
	for id in gearConfig().qualityFactor do
		local gear = compute({ mainHand = item("oneHandedWeapon", 10, nil, id) })
		Expect.truthy(damageWith(10, gear) >= bare - EPSILON, id)
	end
end

tests["playerAttacker: alte oder kaputte Waffe fällt nie unter waffenlos"] = function()
	local old = compute({ mainHand = item("oneHandedWeapon", 4) })
	Expect.near(damageWith(40, old), damageWith(40, nil), EPSILON)
end

tests["playerDefender: Rüstung und Ausweich-Abzug aus der Ausrüstung"] = function()
	local data = character(10)
	local bare = CombatRules.playerDefender(rules(), data, nil, nil)
	local gear = compute({ chest = item("chest", 10, "heavy") })
	local worn = CombatRules.playerDefender(rules(), data, nil, gear)
	Expect.equal(bare.armor, 0)
	Expect.near(worn.armor, 0.35 * 66, EPSILON)
	Expect.near(worn.evasion, bare.evasion * (1 - 0.35 * 0.12), EPSILON)
end

return tests

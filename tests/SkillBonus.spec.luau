--!strict
-- Tests für ReplicatedStorage.Shared.SkillBonus (T-0041): Rang-Boni aus data/balance/skillBonuses.json.
-- Freischaltung bei Rang 5, 8 und 10; nur umgesetzte Wirkungen gelten als aktiv.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)
local SkillTestData = require(script.Parent.SkillTestData)

local tests: { [string]: () -> () } = {}

local function data(): SkillBonus.Data
	local raw = SkillTestData.raw()
	local loaded, err = SkillBonus.load(raw.bonuses, raw.skills.rankUse.bonusRanks)
	return assert(loaded, err)
end

tests["load: echte Daten sind gültig, jeder Skill hat drei Boni"] = function()
	local d = data()
	Expect.deepEqual(d.bonusRanks, { 5, 8, 10 }, "Ränge")
	local count = 0
	for skillId, list in d.skills do
		count += 1
		Expect.equal(#list, 3, skillId .. " hat drei Boni")
	end
	Expect.truthy(count >= 24, "Zweig-Skills und Klassen-Skills vorhanden")
end

tests["load: fehlerhafte Daten werden abgelehnt"] = function()
	local raw = SkillTestData.raw()
	Expect.isNil(SkillBonus.load(nil, { 5, 8, 10 }), "nil")
	local missing = SkillTestData.raw()
	missing.bonuses.skills.wuchtschlag = { "gibtEsNicht", "costFactor", "critAdd" }
	Expect.isNil(
		SkillBonus.load(missing.bonuses, raw.skills.rankUse.bonusRanks),
		"unbekannte Wirkung"
	)
	local short = SkillTestData.raw()
	short.bonuses.skills.wuchtschlag = { "costFactor" }
	Expect.isNil(SkillBonus.load(short.bonuses, raw.skills.rankUse.bonusRanks), "zu wenige Boni")
end

tests["unlocked: Rang 4 keiner, Rang 5 einer, Rang 8 zwei, Rang 10 drei"] = function()
	local d = data()
	local skillId = "schildschlag"
	Expect.equal(#SkillBonus.unlocked(d, skillId, 1), 0, "Rang 1")
	Expect.equal(#SkillBonus.unlocked(d, skillId, 4), 0, "Rang 4")
	Expect.equal(#SkillBonus.unlocked(d, skillId, 5), 1, "Rang 5")
	Expect.equal(#SkillBonus.unlocked(d, skillId, 7), 1, "Rang 7")
	Expect.equal(#SkillBonus.unlocked(d, skillId, 8), 2, "Rang 8")
	Expect.equal(#SkillBonus.unlocked(d, skillId, 10), 3, "Rang 10")
	Expect.equal(SkillBonus.countUnlocked(d, skillId, 10), 3, "countUnlocked")
	Expect.equal(#SkillBonus.unlocked(d, "gibtEsNicht", 10), 0, "unbekannter Skill")
	Expect.equal(#SkillBonus.unlocked(nil, skillId, 10), 0, "ohne Daten")
end

tests["unlocked: Reihenfolge, Zahlen des Freischalt-Rangs, Kennzeichen umgesetzt"] = function()
	local d = data()
	local list = SkillBonus.unlocked(d, "schildschlag", 10)
	Expect.equal(list[1].index, 1, "Platz 1")
	Expect.equal(list[1].effectId, "rageOnHit", "erste Wirkung")
	Expect.equal(list[1].implemented, true, "rageOnHit umgesetzt")
	Expect.equal(list[2].effectId, "armorBreak", "zweite Wirkung")
	Expect.equal(list[3].effectId, "lifeSteal", "dritte Wirkung")
	Expect.equal(list[3].implemented, false, "lifeSteal noch ohne Wirkung")
	Expect.equal(SkillBonus.number(list[1], "gibtEsNicht"), 0, "fehlende Zahl = 0")
	Expect.isNil(SkillBonus.find(list, "lifeSteal"), "nicht umgesetzt wird nicht gefunden")
	Expect.truthy(SkillBonus.find(list, "armorBreak"), "umgesetzt wird gefunden")
	-- Änderungen an der Kopie verändern die Daten nicht.
	list[1].params.amount = 9999
	Expect.truthy(
		SkillBonus.number(SkillBonus.unlocked(d, "schildschlag", 10)[1], "amount") ~= 9999,
		"Kopie"
	)
end

tests["indexAtRank: nur 5, 8 und 10 schalten einen Bonus frei"] = function()
	local d = data()
	Expect.equal(SkillBonus.indexAtRank(d, 5), 1, "Rang 5")
	Expect.equal(SkillBonus.indexAtRank(d, 8), 2, "Rang 8")
	Expect.equal(SkillBonus.indexAtRank(d, 10), 3, "Rang 10")
	Expect.isNil(SkillBonus.indexAtRank(d, 6), "Rang 6")
	Expect.isNil(SkillBonus.indexAtRank(nil, 5), "ohne Daten")
end

tests["IMPLEMENTED: echo, stunOnHit, cooldownResetChance und weitere sind ausgenommen"] = function()
	for _, effectId in { "echo", "stunOnHit", "cooldownResetChance", "lifeSteal", "bonusVsLowHp" } do
		Expect.isNil(SkillBonus.IMPLEMENTED[effectId], effectId .. " nicht umgesetzt")
	end
	for _, effectId in { "costFactor", "cooldownFactor", "radiusAdd", "critAdd", "rageOnHit" } do
		Expect.equal(SkillBonus.IMPLEMENTED[effectId], true, effectId .. " umgesetzt")
	end
	local d = data()
	for effectId in SkillBonus.IMPLEMENTED do
		Expect.truthy(d.effects[effectId], effectId .. " steht in den Daten")
	end
end

return tests

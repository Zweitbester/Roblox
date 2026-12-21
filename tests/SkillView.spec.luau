--!strict
-- Tests für die reine Anzeigelogik der Skill-Oberfläche (StarterPlayerScripts.Client.ui.SkillView, T-0041 UI):
-- sichtbare Ressourcenbalken, fehlende Ressource, Rang-XP-Fortschritt, Bonus-Zeilen und Bonus-Zahlen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local Expect = require(script.Parent.Expect)
local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)
local SkillTestData = require(script.Parent.SkillTestData)
local SkillView = require(
	StarterPlayer:WaitForChild("StarterPlayerScripts")
		:WaitForChild("Client")
		:WaitForChild("ui")
		:WaitForChild("SkillView") :: ModuleScript
)

local tests: { [string]: () -> () } = {}

local function bonusData(): SkillBonus.Data
	local raw = SkillTestData.raw()
	local loaded, err = SkillBonus.load(raw.bonuses, raw.skills.rankUse.bonusRanks)
	return assert(loaded, err)
end

tests["numberText: ganze Zahlen ohne Nachkomma, sonst eine Stelle"] = function()
	Expect.equal(SkillView.numberText(5), "5", "ganz")
	Expect.equal(SkillView.numberText(-10), "-10", "negativ")
	Expect.equal(SkillView.numberText(1.5), "1.5", "halb")
	Expect.equal(SkillView.numberText(7.96), "8", "rundet auf ganz")
	Expect.equal(SkillView.numberText(0), "0", "null")
end

tests["fallbackName und displayName: fehlender Text zeigt die lesbare Id"] = function()
	Expect.equal(SkillView.fallbackName("wutstau"), "Wutstau", "einfach")
	Expect.equal(SkillView.fallbackName("bollwerkRuf"), "Bollwerk Ruf", "camelCase")
	Expect.equal(
		SkillView.displayName("Wuchtschlag", "skill.x.name", "x"),
		"Wuchtschlag",
		"Text da"
	)
	Expect.equal(
		SkillView.displayName("skill.x.name", "skill.x.name", "x"),
		"X",
		"Schlüssel = fehlt"
	)
end

tests["visibleResources: nur benutzte mit Höchstwert, ohne Skills alle mit Höchstwert"] = function()
	local maxima = { rage = 200, energy = 100, mana = 0 }
	Expect.deepEqual(SkillView.visibleResources({ rage = true }, maxima), { "rage" }, "Wut")
	Expect.deepEqual(
		SkillView.visibleResources({ rage = true, energy = true }, maxima),
		{ "rage", "energy" },
		"Reihenfolge fest"
	)
	Expect.deepEqual(
		SkillView.visibleResources({ mana = true }, maxima),
		{},
		"benutzt, aber Höchstwert 0"
	)
	Expect.deepEqual(
		SkillView.visibleResources({}, maxima),
		{ "rage", "energy" },
		"ohne Slots alle mit Höchstwert"
	)
end

tests["lacking: markiert nur Ressourcen belegter Slots ohne genug Vorrat"] = function()
	local result = SkillView.lacking({
		{ resource = "rage", state = "noResource" },
		{ resource = "energy", state = "ready" },
		{ resource = nil, state = "empty" },
		{ resource = "mana", state = "cooldown" },
	})
	Expect.deepEqual(result, { rage = true }, "nur Wut fehlt")
end

tests["progress: Anteil zwischen den Schwellen, Obergrenze = voll"] = function()
	local xpToRank = { 0, 12, 40, 110 }
	local half = SkillView.progress(xpToRank, 2, 26, 40)
	Expect.near(half.fraction, 0.5, 1e-9, "halber Weg zu Rang 3")
	Expect.equal(half.xp, 26, "XP")
	Expect.equal(half.nextXp, 40, "Ziel")
	Expect.near(SkillView.progress(xpToRank, 1, 0, 12).fraction, 0, 1e-9, "Anfang")
	Expect.near(
		SkillView.progress(xpToRank, 2, 99, 40).fraction,
		1,
		1e-9,
		"über dem Ziel gedeckelt"
	)
	local capped = SkillView.progress(xpToRank, 4, 500, nil)
	Expect.equal(capped.fraction, 1, "Obergrenze voll")
	Expect.isNil(capped.nextXp, "kein nächster Rang")
end

tests["displayRank: gespeicherter Rang bleibt nach dem Vergessen"] = function()
	Expect.equal(SkillView.displayRank({ a = 4 }, { a = true }, "a"), 4, "gelernt mit Rang")
	Expect.equal(SkillView.displayRank({ a = 4 }, {}, "a"), 4, "vergessen, Rang bleibt")
	Expect.equal(SkillView.displayRank({}, { a = true }, "a"), 1, "gelernt ohne Eintrag")
	Expect.equal(SkillView.displayRank({}, {}, "a"), 0, "nie gelernt")
end

tests["bonusRows: erreicht, offen, gedeckelt und Umsetzungsstand"] = function()
	local data = bonusData()
	local rows = SkillView.bonusRows(data, "wuchtschlag", 5, 5)
	Expect.equal(#rows, 3, "drei Boni")
	Expect.equal(rows[1].state, "reached", "Rang 5 erreicht")
	Expect.equal(rows[2].state, "capped", "Rang 8 über der Grenze 5")
	Expect.equal(rows[3].state, "capped", "Rang 10 über der Grenze 5")
	Expect.equal(rows[1].requiredRank, 5, "Rang des ersten")

	local open = SkillView.bonusRows(data, "wuchtschlag", 6, 10)
	Expect.equal(open[1].state, "reached", "erster bleibt erreicht")
	Expect.equal(open[2].state, "open", "Rang 8 erreichbar")
	Expect.equal(open[3].state, "open", "Rang 10 erreichbar")
	Expect.equal(open[3].effectId, "echo", "dritter Bonus von Wuchtschlag")
	Expect.equal(open[3].implemented, false, "echo ist noch nicht umgesetzt (bald verfügbar)")
	Expect.equal(open[1].implemented, true, "critAdd ist umgesetzt")
	Expect.equal(#SkillView.bonusRows(data, "gibtEsNicht", 10, 10), 0, "unbekannter Skill")
	Expect.equal(#SkillView.bonusRows(nil, "wuchtschlag", 10, 10), 0, "ohne Daten")
end

tests["bonusParams: Anteile werden zu Prozent"] = function()
	Expect.equal(SkillView.bonusParams("costFactor", { value = -0.1 }).percent, "-10", "Kosten")
	Expect.equal(SkillView.bonusParams("critAdd", { value = 0.05 }).percent, "5", "Krit")
	local slow = SkillView.bonusParams("slowOnHit", { slow = 0.15, seconds = 1.5 })
	Expect.equal(slow.percent, "15", "Verlangsamung")
	Expect.equal(slow.seconds, "1.5", "Sekunden")
	Expect.equal(
		SkillView.bonusParams("armorBreak", { fraction = 0.08, seconds = 4 }).percent,
		"8",
		"Rüstung"
	)
	local low = SkillView.bonusParams("bonusVsLowHp", { hpBelow = 0.3, bonus = 0.15 })
	Expect.equal(low.percent, "15", "Schaden")
	Expect.equal(low.hpPercent, "30", "Schwelle")
	Expect.equal(
		SkillView.bonusParams("echo", { factor = 0.35, delaySeconds = 1 }).percent,
		"35",
		"Echo"
	)
	Expect.equal(SkillView.bonusParams("distanceAdd", { studs = 2 }).studs, "2", "Zahl bleibt")
end

tests["bonusStatusKey: Schlüssel je Zustand"] = function()
	local base =
		{ index = 1, effectId = "critAdd", requiredRank = 5, implemented = true, params = {} }
	Expect.equal(
		SkillView.bonusStatusKey({
			state = "reached",
			index = 1,
			effectId = "x",
			requiredRank = 5,
			implemented = true,
			params = {},
		}),
		"skill.bonus.reached",
		"erreicht"
	)
	Expect.equal(
		SkillView.bonusStatusKey({
			state = "open",
			index = base.index,
			effectId = base.effectId,
			requiredRank = 5,
			implemented = true,
			params = {},
		}),
		"skill.bonus.locked",
		"offen"
	)
	Expect.equal(
		SkillView.bonusStatusKey({
			state = "capped",
			index = 1,
			effectId = "x",
			requiredRank = 8,
			implemented = true,
			params = {},
		}),
		"skill.bonus.needsAffinity",
		"gedeckelt"
	)
end

return tests

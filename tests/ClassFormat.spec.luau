--!strict
-- Tests für die reinen Hilfen der Klassen-Oberfläche (StarterPlayerScripts.Client.ui.ClassFormat, T-0034).

local StarterPlayer = game:GetService("StarterPlayer")

local Expect = require(script.Parent.Expect)
local ClassFormat = require(
	StarterPlayer:WaitForChild("StarterPlayerScripts")
		:WaitForChild("Client")
		:WaitForChild("ui")
		:WaitForChild("ClassFormat") :: ModuleScript
)

local tests: { [string]: () -> () } = {}

local function sampleView(): ClassFormat.ViewLike
	return {
		main = "krieger",
		sub = "magier",
		classes = {
			{ id = "ritter", rarity = "rare", rank = 10, acquiring = false },
			{ id = "krieger", rarity = "common", rank = 4, acquiring = false },
			{ id = "magier", rarity = "common", rank = 10, acquiring = false },
			{ id = "jaeger", rarity = "common", rank = 0, acquiring = true },
		},
	}
end

tests["rarityMark: Ziffer je Stufe, unbekannt ist ?"] = function()
	Expect.equal(ClassFormat.rarityMark("common"), "I", "gewöhnlich")
	Expect.equal(ClassFormat.rarityMark("epic"), "IV", "episch")
	Expect.equal(ClassFormat.rarityMark("legendary"), "V", "legendär")
	Expect.equal(ClassFormat.rarityMark("x"), "?", "unbekannt")
end

tests["percent: abgerundet, begrenzt, NaN ist 0"] = function()
	Expect.equal(ClassFormat.percent(0.5), 50, "halb")
	Expect.equal(ClassFormat.percent(0.999), 99, "knapp unter voll")
	Expect.equal(ClassFormat.percent(1.5), 100, "über 1")
	Expect.equal(ClassFormat.percent(-1), 0, "negativ")
	Expect.equal(ClassFormat.percent(0 / 0), 0, "NaN")
	Expect.equal(ClassFormat.percent(0.29), 29, "Gleitkomma 0.29")
end

tests["rankFraction: Meisterschaft voll, sonst Anteil des Rangs"] = function()
	Expect.equal(ClassFormat.rankFraction(50, 10, nil), 1, "Meisterschaft")
	Expect.equal(ClassFormat.rankFraction(50, 2, 100), 0, "Rang gerade erreicht")
	Expect.equal(ClassFormat.rankFraction(50, 2, 50), 0.5, "halb")
	Expect.equal(ClassFormat.rankFraction(50, 2, 0), 1, "fast fertig")
	Expect.equal(ClassFormat.rankFraction(50, 2, 500), 0, "über dem Rangbedarf")
	Expect.equal(ClassFormat.rankFraction(0, 2, 10), 0, "ohne Basis")
end

tests["duration: m:ss, aufgerundet, nie negativ"] = function()
	Expect.equal(ClassFormat.duration(0), "0:00", "null")
	Expect.equal(ClassFormat.duration(-4), "0:00", "negativ")
	Expect.equal(ClassFormat.duration(59.2), "1:00", "aufrunden")
	Expect.equal(ClassFormat.duration(605), "10:05", "zehn Minuten")
	Expect.equal(ClassFormat.duration(0 / 0), "0:00", "NaN")
end

tests["remaining und holdFraction"] = function()
	Expect.equal(ClassFormat.remaining(10, 20, 60), 50, "läuft")
	Expect.equal(ClassFormat.remaining(10, 100, 60), 0, "abgelaufen")
	Expect.equal(ClassFormat.holdFraction(0.5, 1), 0.5, "halb gehalten")
	Expect.equal(ClassFormat.holdFraction(3, 1), 1, "voll")
	Expect.equal(ClassFormat.holdFraction(0.2, 0), 1, "ohne Haltezeit")
end

tests["splitCode: Anforderung wird abgetrennt"] = function()
	local base, detail = ClassFormat.splitCode("requirementMissing:soloExam")
	Expect.equal(base, "requirementMissing", "Basis")
	Expect.equal(detail, "soloExam", "Detail")
	local plain, none = ClassFormat.splitCode("noGold")
	Expect.equal(plain, "noGold", "einfacher Code")
	Expect.equal(none, nil, "kein Detail")
end

tests["choice: Hauptklasse, Nebenklasse, Aneignung, fremde Klasse"] = function()
	local view = sampleView()
	local ritter = ClassFormat.choice(view, "ritter")
	Expect.equal(ritter.canMain, true, "Ritter als Hauptklasse")
	Expect.equal(ritter.canSub, true, "Ritter als Nebenklasse")
	local krieger = ClassFormat.choice(view, "krieger")
	Expect.equal(krieger.canMain, false, "Krieger ist schon Hauptklasse")
	Expect.equal(krieger.reasonMain, "alreadyMain", "Grund")
	Expect.equal(krieger.canSub, false, "Hauptklasse nicht zugleich Nebenklasse")
	Expect.equal(krieger.reasonSub, "sameClass", "Grund Nebenklasse")
	local magier = ClassFormat.choice(view, "magier")
	Expect.equal(magier.canMain, true, "Nebenklasse kann Hauptklasse werden")
	Expect.equal(magier.canSub, false, "ist schon Nebenklasse")
	Expect.equal(magier.reasonSub, "alreadySub", "Grund")
	local jaeger = ClassFormat.choice(view, "jaeger")
	Expect.equal(jaeger.canMain, false, "in Aneignung")
	Expect.equal(jaeger.reasonMain, "acquiring", "Grund Aneignung")
	local fremd = ClassFormat.choice(view, "barde")
	Expect.equal(fremd.reasonMain, "notOwned", "nicht in der Sammlung")
end

tests["sortRecipes: bereit, bekannt, Silhouette; dann Seltenheit"] = function()
	local order: { [string]: number } = { templer = 4, feldkaplan = 2, gaukler = 3, wildhueter = 3 }
	local function rarityOrder(id: string): number
		return order[id] or 0
	end
	local list = ClassFormat.sortRecipes({
		{ recipeId = "silhouette", result = "templer", known = false, ready = false },
		{ recipeId = "bekannt", result = "feldkaplan", known = true, ready = false },
		{ recipeId = "bereitB", result = "wildhueter", known = true, ready = true },
		{ recipeId = "bereitA", result = "gaukler", known = true, ready = true },
		{ recipeId = "bereitC", result = "templer", known = true, ready = true },
	}, rarityOrder)
	local ids: { string } = {}
	for _, recipe in list do
		table.insert(ids, recipe.recipeId)
	end
	Expect.equal(
		table.concat(ids, ","),
		"bereitC,bereitA,bereitB,bekannt,silhouette",
		"Reihenfolge"
	)
end

tests["teachable: nur voll gelernt und ab Mindestrang"] = function()
	local ids = ClassFormat.teachable(sampleView(), 10)
	Expect.equal(table.concat(ids, ","), "ritter,magier", "Rang 10")
	Expect.equal(#ClassFormat.teachable(sampleView(), 1), 3, "Rang 1: Aneignung zählt nie")
end

return tests

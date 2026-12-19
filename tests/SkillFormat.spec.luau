--!strict
-- Tests für die reinen Hilfen der Skill-Oberfläche (StarterPlayerScripts.Client.ui.SkillFormat, T-0019 UI):
-- Abklingzeit-Text, Füllstände, Tastennamen, Reihen, Rangpunkte, Lage der Touch-Knöpfe.

local StarterPlayer = game:GetService("StarterPlayer")

local Expect = require(script.Parent.Expect)
local SkillFormat = require(
	StarterPlayer:WaitForChild("StarterPlayerScripts")
		:WaitForChild("Client")
		:WaitForChild("ui")
		:WaitForChild("SkillFormat") :: ModuleScript
)

local tests: { [string]: () -> () } = {}

tests["cooldownText: bereit ist leer, unter 10 s mit Zehntel aufgerundet"] = function()
	Expect.equal(SkillFormat.cooldownText(0), "", "null")
	Expect.equal(SkillFormat.cooldownText(-1), "", "negativ")
	Expect.equal(SkillFormat.cooldownText(0 / 0), "", "NaN")
	Expect.equal(SkillFormat.cooldownText(0.01), "0.1", "winzig")
	Expect.equal(SkillFormat.cooldownText(3.41), "3.5", "aufrunden")
	Expect.equal(SkillFormat.cooldownText(3.4), "3.4", "genau")
	Expect.equal(SkillFormat.cooldownText(9.99), "10.0", "knapp unter 10")
end

tests["cooldownText: ab 10 s ganze Sekunden, ab einer Minute Minuten"] = function()
	Expect.equal(SkillFormat.cooldownText(10), "10", "10 s")
	Expect.equal(SkillFormat.cooldownText(10.2), "11", "aufrunden")
	Expect.equal(SkillFormat.cooldownText(45), "45", "45 s")
	Expect.equal(SkillFormat.cooldownText(60), "1:00", "eine Minute")
	Expect.equal(SkillFormat.cooldownText(65.5), "1:06", "Minute und Sekunden")
end

tests["cooldownFraction und barFraction bleiben zwischen 0 und 1"] = function()
	Expect.equal(SkillFormat.cooldownFraction(2, 4), 0.5, "halb")
	Expect.equal(SkillFormat.cooldownFraction(0, 4), 0, "bereit")
	Expect.equal(SkillFormat.cooldownFraction(9, 4), 1, "Rest über Gesamt (globale Zeit)")
	Expect.equal(SkillFormat.cooldownFraction(1, 0), 0, "Gesamt 0")
	Expect.equal(SkillFormat.barFraction(50, 200), 0.25, "Viertel")
	Expect.equal(SkillFormat.barFraction(300, 200), 1, "über Maximum")
	Expect.equal(SkillFormat.barFraction(5, 0), 0, "Maximum 0")
	Expect.equal(SkillFormat.barFraction(-5, 10), 0, "negativ")
end

tests["keyLabel und padLabel: Tasten und Gamepad-Belegung"] = function()
	Expect.equal(SkillFormat.keyLabel("One"), "1", "Zahl")
	Expect.equal(SkillFormat.keyLabel("ButtonX"), "X", "Knopf")
	Expect.equal(SkillFormat.keyLabel("ButtonR1"), "RB", "Schulter")
	Expect.equal(SkillFormat.keyLabel("K"), "K", "Buchstabe")
	local base = { "ButtonX", "ButtonY", "ButtonR1" }
	Expect.equal(SkillFormat.padLabel(1, base, "ButtonL1"), "X", "Slot 1")
	Expect.equal(SkillFormat.padLabel(3, base, "ButtonL1"), "RB", "Slot 3")
	Expect.equal(SkillFormat.padLabel(4, base, "ButtonL1"), "LB+X", "Slot 4")
	Expect.equal(SkillFormat.padLabel(6, base, "ButtonL1"), "LB+RB", "Slot 6")
	Expect.equal(SkillFormat.padLabel(7, base, "ButtonL1"), "", "Slot 7 ohne Belegung")
	Expect.equal(SkillFormat.padLabel(0, base, "ButtonL1"), "", "Slot 0")
	Expect.equal(SkillFormat.keyboardLabel(2, { "One", "Two" }), "2", "Tastatur")
	Expect.equal(SkillFormat.keyboardLabel(3, { "One", "Two" }), "", "Tastatur ohne Belegung")
end

tests["abbreviation: zwei Zeichen, erster Buchstabe groß, UTF-8 sicher"] = function()
	Expect.equal(SkillFormat.abbreviation("Wuchtschlag"), "Wu", "normal")
	Expect.equal(SkillFormat.abbreviation("fußtritt"), "Fu", "klein")
	Expect.equal(SkillFormat.abbreviation("Ärger"), "Är", "Umlaut als zweites Zeichen")
	Expect.equal(SkillFormat.abbreviation("Aö"), "Aö", "Umlaut am Ende")
	Expect.equal(SkillFormat.abbreviation("X"), "X", "ein Zeichen")
	Expect.equal(SkillFormat.abbreviation(""), "", "leer")
end

tests["rankDots: erreicht, möglich, über der Obergrenze"] = function()
	Expect.equal(SkillFormat.rankDots(0, 5, 5), "○○○○○", "nicht gelernt mit Affinität")
	Expect.equal(SkillFormat.rankDots(2, 3, 5), "●●○··", "ohne Affinität")
	Expect.equal(SkillFormat.rankDots(5, 5, 5), "●●●●●", "voll")
end

tests["tierRows: Skills je Reihe in Zweig-Reihenfolge"] = function()
	local config: SkillFormat.TierConfig = {
		tiers = { {}, {}, {}, {} },
		branches = { melee = { skillIds = { "a", "b", "c", "d" } }, ranged = { skillIds = {} } },
		skills = { a = { tier = 1 }, b = { tier = 2 }, c = { tier = 1 }, d = { tier = 4 } },
	}
	local rows = SkillFormat.tierRows(config, "melee")
	Expect.equal(#rows, 4, "vier Reihen")
	Expect.equal(table.concat(rows[1], ","), "a,c", "Reihe 1")
	Expect.equal(table.concat(rows[2], ","), "b", "Reihe 2")
	Expect.equal(#rows[3], 0, "Reihe 3 leer")
	Expect.equal(table.concat(rows[4], ","), "d", "Reihe 4")
	Expect.equal(#SkillFormat.tierRows(config, "unbekannt")[1], 0, "unbekannter Zweig")
end

local function minDistance(points: { SkillFormat.ArcPoint }): number
	local smallest = math.huge
	for i = 1, #points do
		for j = i + 1, #points do
			local dx = points[i].x - points[j].x
			local dy = points[i].y - points[j].y
			smallest = math.min(smallest, math.sqrt(dx * dx + dy * dy))
		end
	end
	return smallest
end

tests["arcLayout: sechs Knöpfe überlappen nicht und liegen links über dem Angriffsknopf"] = function()
	local layout = SkillFormat.arcLayout(100, 64, 8, 3, 2, 1000, 180, 90)
	Expect.equal(#layout.positions, 6, "sechs Positionen")
	Expect.equal(layout.slotSize, 64, "volle Größe bei viel Platz")
	Expect.truthy(minDistance(layout.positions) >= layout.slotSize, "Knöpfe überlappen nicht")
	for index, point in layout.positions do
		Expect.truthy(point.x <= 1e-6 and point.y <= 1e-6, "links oben, Slot " .. index)
		local distance = math.sqrt(point.x * point.x + point.y * point.y)
		Expect.truthy(
			distance >= 50 + layout.slotSize / 2,
			"frei vom Angriffsknopf, Slot " .. index
		)
	end
	Expect.truthy(layout.positions[1].y > layout.positions[3].y, "Slot 1 links unten, Slot 3 oben")
	Expect.truthy(layout.positions[4].x < layout.positions[1].x, "äußerer Ring weiter links")
end

tests["arcLayout: wenig Platz nach oben verkleinert die Knöpfe, nie unter 75 Prozent"] = function()
	local tight = SkillFormat.arcLayout(100, 64, 8, 3, 2, 180, 180, 90)
	Expect.truthy(tight.slotSize < 64, "geschrumpft")
	Expect.truthy(tight.slotSize >= 64 * 0.75 - 1e-6, "mindestens 75 Prozent")
	Expect.truthy(minDistance(tight.positions) >= tight.slotSize - 1e-6, "weiter ohne Überlappung")
	local tiny = SkillFormat.arcLayout(100, 64, 8, 3, 2, 10, 180, 90)
	Expect.near(tiny.slotSize, 48, 1e-6, "Untergrenze 48 Pixel")
	Expect.equal(#tiny.positions, 6, "immer sechs Positionen")
end

tests["arcLayout: Hochformat höher, bleibt links oben und überlappungsfrei"] = function()
	local layout = SkillFormat.arcLayout(100, 64, 8, 3, 2, 1000, 135, 45)
	Expect.equal(#layout.positions, 6, "sechs Positionen")
	Expect.truthy(
		minDistance(layout.positions) >= layout.slotSize - 1e-6,
		"Knöpfe überlappen nicht"
	)
	for index, point in layout.positions do
		Expect.truthy(point.x <= 1e-6 and point.y <= 1e-6, "links oben, Slot " .. index)
	end
	local flat = SkillFormat.arcLayout(100, 64, 8, 3, 2, 1000, 180, 90)
	Expect.truthy(
		layout.positions[4].y < flat.positions[4].y - 100,
		"äußerer Slot 4 liegt höher als im Querformat"
	)
end

return tests

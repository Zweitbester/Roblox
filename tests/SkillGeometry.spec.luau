--!strict
-- Tests für ReplicatedStorage.Shared.SkillGeometry (T-0019): Kreis, Linie, Kegel, Fächer, Kettenfolge,
-- Strecken an Wänden. Alle Flächen rechnen waagerecht und zählen den Körperradius des Ziels mit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillGeometry = require(ReplicatedStorage.Shared.SkillGeometry)

local tests: { [string]: () -> () } = {}

local ORIGIN = Vector3.new(0, 3, 0)
local AHEAD = Vector3.new(0, 0, -1) -- Blickrichtung (−Z)
local BODY = 2

local function target(id: number, x: number, z: number): SkillGeometry.Target
	return { id = id, position = Vector3.new(x, 3, z), radius = BODY }
end

tests["direction und flatten: waagerechte Einheitsrichtung, nil bei Länge 0"] = function()
	local direction = SkillGeometry.direction(ORIGIN, Vector3.new(0, 50, -10))
	assert(direction, "Richtung")
	Expect.near(direction.Z, -1, 1e-6, "Z")
	Expect.near(direction.Y, 0, 1e-6, "Höhe ignoriert")
	Expect.isNil(SkillGeometry.direction(ORIGIN, Vector3.new(0, 9, 0)), "übereinander")
	Expect.isNil(SkillGeometry.flatten(Vector3.new(0, 1, 0)), "senkrecht")
	local flat = SkillGeometry.flatten(Vector3.new(3, 4, 0))
	assert(flat, "flach")
	Expect.near(flat.X, 1, 1e-6, "X")
end

tests["inCircle: Körperradius zählt, Höhe nicht, Grenzwerte"] = function()
	Expect.equal(
		SkillGeometry.inCircle(ORIGIN, 8, Vector3.new(10, 3, 0), BODY),
		true,
		"genau 8 + 2"
	)
	Expect.equal(
		SkillGeometry.inCircle(ORIGIN, 8, Vector3.new(10.01, 3, 0), BODY),
		false,
		"knapp außen"
	)
	Expect.equal(
		SkillGeometry.inCircle(ORIGIN, 8, Vector3.new(0, 90, 6), BODY),
		true,
		"Höhe ignoriert"
	)
end

tests["inLine: Länge, Breite, Rückseite"] = function()
	local length, width = 16, 4
	local function inside(x: number, z: number): boolean
		return SkillGeometry.inLine(ORIGIN, AHEAD, length, width, Vector3.new(x, 3, z), BODY)
	end
	Expect.equal(inside(0, -10), true, "mitten in der Linie")
	Expect.equal(inside(0, -18), true, "Ende plus Körperradius")
	Expect.equal(inside(0, -18.1), false, "hinter dem Ende")
	Expect.equal(inside(4, -10), true, "Breite/2 + Körperradius = 4")
	Expect.equal(inside(4.1, -10), false, "zu weit seitlich")
	Expect.equal(inside(0, 5), false, "hinter dem Spieler")
	Expect.equal(inside(0, 1), true, "direkt am Körper")
end

tests["inCone: Öffnungswinkel, Reichweite, direkt am Körper"] = function()
	local function inside(x: number, z: number): boolean
		return SkillGeometry.inCone(ORIGIN, AHEAD, 40, 40, Vector3.new(x, 3, z), BODY)
	end
	Expect.equal(inside(0, -20), true, "geradeaus")
	-- Rand: halber Winkel 20° plus atan(2 / Abstand).
	Expect.equal(inside(20 * math.tan(math.rad(20)), -20), true, "auf dem Rand")
	Expect.equal(inside(20 * math.tan(math.rad(30)), -20), false, "30° daneben")
	Expect.equal(inside(0, -42), true, "Reichweite ab Körperrand")
	Expect.equal(inside(0, -42.1), false, "zu weit")
	Expect.equal(inside(0, 20), false, "hinter dem Spieler")
	Expect.equal(inside(1, 0), true, "am Körper")
end

tests["fanHits: 5 Geschosse im 40°-Kegel, Treffer nach Winkelfenster des Ziels"] = function()
	-- Weit weg: nur die mittlere Bahn trifft (Fenster atan(2/20) = 5,7°, Bahnen bei −20, −10, 0, 10, 20°).
	local far = SkillGeometry.fanHits(ORIGIN, AHEAD, 5, 40, 40, { target(1, 0, -20) })
	Expect.equal(far[1], 1, "nur die mittlere Bahn")
	-- Nah: Fenster atan(2/8) = 14°: Bahnen −10, 0, 10 treffen.
	local near = SkillGeometry.fanHits(ORIGIN, AHEAD, 5, 40, 40, { target(1, 0, -8) })
	Expect.equal(near[1], 3, "drei Bahnen")
	-- Direkt am Körper: alle fünf.
	local touching = SkillGeometry.fanHits(ORIGIN, AHEAD, 5, 40, 40, { target(1, 0, -1) })
	Expect.equal(touching[1], 5, "alle fünf Bahnen")
	-- Außerhalb der Reichweite.
	local none = SkillGeometry.fanHits(ORIGIN, AHEAD, 5, 40, 40, { target(1, 0, -60) })
	Expect.isNil(none[1], "zu weit")
end

tests["fanHits: das nähere Ziel auf der Bahn fängt das Geschoss ab; Summe nie über der Geschossanzahl"] = function()
	local hits =
		SkillGeometry.fanHits(ORIGIN, AHEAD, 5, 40, 40, { target(1, 0, -20), target(2, 0, -10) })
	Expect.isNil(hits[1], "verdecktes Ziel")
	Expect.truthy((hits[2] or 0) >= 1, "nahes Ziel")
	local total = 0
	for _, count in hits do
		total += count
	end
	Expect.truthy(total <= 5, "höchstens 5 Treffer")
	local single = SkillGeometry.fanHits(ORIGIN, AHEAD, 1, 40, 40, { target(1, 0, -20) })
	Expect.equal(single[1], 1, "ein Geschoss fliegt geradeaus")
end

tests["chain: nächstes Ziel zuerst, Sprungweite, Höchstzahl, Wiederholungen ausgeschlossen"] = function()
	local targets = {
		target(1, 0, -10),
		target(2, 8, -10),
		target(3, 16, -10),
		target(4, 34, -10),
		target(5, 0, -40),
	}
	Expect.deepEqual(SkillGeometry.chain(1, targets, 3, 20), { 1, 2, 3 }, "drei Ziele")
	Expect.deepEqual(SkillGeometry.chain(1, targets, 5, 20), { 1, 2, 3, 4 }, "Ziel 5 ist zu weit")
	Expect.deepEqual(SkillGeometry.chain(1, targets, 2, 20), { 1, 2 }, "höchstens 2")
	Expect.deepEqual(SkillGeometry.chain(3, targets, 3, 20), { 3, 2, 1 }, "Start in der Mitte")
	Expect.deepEqual(SkillGeometry.chain(9, targets, 3, 20), {}, "unbekanntes Startziel")
	Expect.deepEqual(SkillGeometry.chain(1, targets, 0, 20), {}, "keine Ziele erlaubt")
	-- Gleicher Abstand: die kleinere Id gewinnt.
	local tie = { target(1, 0, 0), target(5, 10, 0), target(3, -10, 0) }
	Expect.deepEqual(SkillGeometry.chain(1, tie, 2, 20), { 1, 3 }, "Gleichstand")
end

tests["travel: gewünschte Strecke, an Wänden gekürzt, nie negativ"] = function()
	Expect.equal(SkillGeometry.travel(15, nil, 2), 15, "frei")
	Expect.equal(SkillGeometry.travel(15, 30, 2), 15, "Wand weit weg")
	Expect.equal(SkillGeometry.travel(15, 10, 2), 8, "Wand bei 10, Abstand 2")
	Expect.equal(SkillGeometry.travel(15, 1, 2), 0, "Wand direkt davor")
	Expect.equal(SkillGeometry.travel(-3, nil, 2), 0, "negative Strecke")
end

tests["rotate: Drehung um die Hochachse"] = function()
	local rotated = SkillGeometry.rotate(AHEAD, 90)
	Expect.near(math.abs(rotated.X), 1, 1e-6, "90° ergibt ±X")
	Expect.near(rotated.Z, 0, 1e-6, "Z weg")
	local same = SkillGeometry.rotate(AHEAD, 0)
	Expect.near(same.Z, -1, 1e-6, "0° bleibt")
end

return tests

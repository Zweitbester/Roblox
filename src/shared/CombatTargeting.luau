--!strict
-- CombatTargeting: Zielhilfe für Touch und Gamepad (skills.md, „Steuerung“): nächster Gegner im Kegel
-- vor der Figur innerhalb der Reichweite. Rein (nur Vector3-Mathematik); Tests: tests/CombatTargeting.spec.luau.
-- Der Client benutzt das Ergebnis nur als Vorschlag; der Server prüft Reichweite und Sichtlinie selbst.

export type Candidate = {
	id: number,
	position: Vector3,
	radius: number, -- Körperradius: zählt vom Abstand ab
}

local CombatTargeting = {}

-- Vector3 rechnet mit 32 Bit: Grenzwinkel brauchen eine kleine Toleranz.
local DOT_TOLERANCE = 1e-4

-- Abstand vom Körperrand, nie negativ.
function CombatTargeting.edgeDistance(origin: Vector3, candidate: Candidate): number
	return math.max(0, (candidate.position - origin).Magnitude - candidate.radius)
end

-- Wählt das nächste Ziel im Kegel (Winkel zur Blickrichtung <= coneDegrees / 2) und in Reichweite.
-- look: Blickrichtung (wird auf die Waagerechte gelegt; Länge 0 = kein Ziel). Rückgabe: Ziel-Id oder nil.
-- Bei gleichem Abstand gewinnt die kleinere Id (stabil).
function CombatTargeting.pick(
	origin: Vector3,
	look: Vector3,
	candidates: { Candidate },
	range: number,
	coneDegrees: number
): number?
	local flatLook = Vector3.new(look.X, 0, look.Z)
	if flatLook.Magnitude < 1e-6 then
		return nil
	end
	flatLook = flatLook.Unit
	local minDot = math.cos(math.rad(coneDegrees / 2))
	local bestId: number? = nil
	local bestDistance = math.huge
	for _, candidate in candidates do
		local offset = candidate.position - origin
		local flatOffset = Vector3.new(offset.X, 0, offset.Z)
		local distance = CombatTargeting.edgeDistance(origin, candidate)
		if distance <= range then
			-- Direkt am Körper (Offset ~ 0) zählt immer als im Kegel.
			local inCone = flatOffset.Magnitude < 1e-6
				or flatOffset.Unit:Dot(flatLook) >= minDot - DOT_TOLERANCE
			if
				inCone
				and (
					distance < bestDistance
					or (distance == bestDistance and bestId ~= nil and candidate.id < bestId)
				)
			then
				bestId = candidate.id
				bestDistance = distance
			end
		end
	end
	return bestId
end

return CombatTargeting

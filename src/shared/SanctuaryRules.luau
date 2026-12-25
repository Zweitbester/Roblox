--!strict
-- SanctuaryRules: Schutzzonen um die Ankunftspunkte einer Ebene (Start, Rückkehrpunkt, Eingänge; T-0062).
-- Gegner greifen dort niemanden an und brechen die Verfolgung ab. Rein; Tests: tests/SanctuaryRules.spec.luau.

local SanctuaryRules = {}

-- Liegt position waagerecht höchstens radius von einem der Punkte entfernt?
function SanctuaryRules.contains(points: { Vector3 }, position: Vector3, radius: number): boolean
	for _, point in points do
		local x, z = position.X - point.X, position.Z - point.Z
		if x * x + z * z <= radius * radius then
			return true
		end
	end
	return false
end

return SanctuaryRules

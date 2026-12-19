--!strict
-- SkillGeometry: Flächen und Richtungen der Skills (T-0019): Kreis, Linie, Kegel, Fächer, Kettenfolge,
-- Strecken an Wänden kürzen. Rein (nur Vector3-Mathematik); Tests: tests/SkillGeometry.spec.luau.
-- Alle Flächen rechnen waagerecht (Höhe wird ignoriert) und zählen den Körperradius des Ziels mit.

export type Target = {
	id: number,
	position: Vector3,
	radius: number, -- Körperradius
}

local SkillGeometry = {}

-- Vector3 rechnet mit 32 Bit: Winkel- und Abstandsgrenzen brauchen eine kleine Toleranz.
local EPSILON = 1e-4
local MIN_LENGTH = 1e-6

local function flat(vector: Vector3): Vector3
	return Vector3.new(vector.X, 0, vector.Z)
end

-- Waagerechte Einheitsrichtung von `from` nach `to`; nil, wenn beide (fast) übereinanderliegen.
function SkillGeometry.direction(from: Vector3, to: Vector3): Vector3?
	local delta = flat(to - from)
	if delta.Magnitude < MIN_LENGTH then
		return nil
	end
	return delta.Unit
end

-- Waagerechte Einheitsrichtung eines Vektors (z. B. Blickrichtung); nil bei Länge 0 oder senkrecht.
function SkillGeometry.flatten(vector: Vector3): Vector3?
	local result = flat(vector)
	if result.Magnitude < MIN_LENGTH then
		return nil
	end
	return result.Unit
end

-- Dreht eine waagerechte Richtung um `degrees` um die Hochachse.
function SkillGeometry.rotate(direction: Vector3, degrees: number): Vector3
	local radians = math.rad(degrees)
	local cosine = math.cos(radians)
	local sine = math.sin(radians)
	return Vector3.new(
		direction.X * cosine + direction.Z * sine,
		0,
		-direction.X * sine + direction.Z * cosine
	)
end

-- Liegt das Ziel im Kreis um `center` (Radius ohne Körperradius)?
function SkillGeometry.inCircle(
	center: Vector3,
	radius: number,
	position: Vector3,
	bodyRadius: number
): boolean
	return flat(position - center).Magnitude <= radius + bodyRadius + EPSILON
end

-- Liegt das Ziel in der Linie ab `origin` in Richtung `direction` (Länge, Breite ohne Körperradius)?
function SkillGeometry.inLine(
	origin: Vector3,
	direction: Vector3,
	length: number,
	width: number,
	position: Vector3,
	bodyRadius: number
): boolean
	local offset = flat(position - origin)
	local along = offset:Dot(direction)
	if along < -bodyRadius - EPSILON or along > length + bodyRadius + EPSILON then
		return false
	end
	local sideways = (offset - direction * along).Magnitude
	return sideways <= width / 2 + bodyRadius + EPSILON
end

-- Winkel in Grad zwischen zwei waagerechten Einheitsrichtungen.
local function angleBetween(a: Vector3, b: Vector3): number
	return math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
end

-- Liegt das Ziel im Kegel (Öffnungswinkel coneDegrees, Länge range ab dem Körperrand)?
function SkillGeometry.inCone(
	origin: Vector3,
	direction: Vector3,
	coneDegrees: number,
	range: number,
	position: Vector3,
	bodyRadius: number
): boolean
	local offset = flat(position - origin)
	local distance = offset.Magnitude
	if distance - bodyRadius > range + EPSILON then
		return false
	end
	if distance <= bodyRadius then
		return true -- direkt am Körper
	end
	local halfWidth = coneDegrees / 2 + math.deg(math.atan(bodyRadius / distance))
	return angleBetween(offset.Unit, direction) <= halfWidth + EPSILON
end

-- Verteilt `count` Geschosse gleichmäßig über den Kegel; jedes trifft das nächste Ziel auf seiner Bahn
-- (Treffer, wenn der Winkel zum Ziel höchstens atan(Radius / Abstand) beträgt, Reichweite ab Körperrand).
-- Rückgabe: [Ziel-Id] = Anzahl der Treffer (nur Ziele mit mindestens einem Treffer).
function SkillGeometry.fanHits(
	origin: Vector3,
	direction: Vector3,
	count: number,
	coneDegrees: number,
	range: number,
	targets: { Target }
): { [number]: number }
	local hits: { [number]: number } = {}
	for index = 1, count do
		local offsetDegrees = 0
		if count > 1 then
			offsetDegrees = -coneDegrees / 2 + coneDegrees * (index - 1) / (count - 1)
		end
		local ray = SkillGeometry.rotate(direction, offsetDegrees)
		local bestId: number? = nil
		local bestDistance = math.huge
		for _, target in targets do
			local offset = flat(target.position - origin)
			local distance = offset.Magnitude
			if distance - target.radius <= range + EPSILON then
				local inside = distance <= target.radius
				local window = math.deg(math.atan(target.radius / math.max(distance, MIN_LENGTH)))
				if inside or angleBetween(offset.Unit, ray) <= window + EPSILON then
					if
						distance < bestDistance
						or (distance == bestDistance and bestId ~= nil and target.id < bestId)
					then
						bestId = target.id
						bestDistance = distance
					end
				end
			end
		end
		if bestId ~= nil then
			hits[bestId] = (hits[bestId] or 0) + 1
		end
	end
	return hits
end

-- Kettenfolge: beginnt beim Ziel `startId`, springt jeweils zum nächsten noch nicht getroffenen Ziel
-- innerhalb von jumpRange (Mittelpunktabstand), höchstens `count` Ziele. Gibt die Ids in Reihenfolge zurück
-- (leer, wenn startId nicht in der Liste ist). Bei gleichem Abstand gewinnt die kleinere Id.
function SkillGeometry.chain(
	startId: number,
	targets: { Target },
	count: number,
	jumpRange: number
): { number }
	local byId: { [number]: Target } = {}
	for _, target in targets do
		byId[target.id] = target
	end
	local order: { number } = {}
	local startTarget = byId[startId]
	if startTarget == nil or count < 1 then
		return order
	end
	local current: Target = startTarget
	local visited: { [number]: boolean } = { [startId] = true }
	table.insert(order, startId)
	while #order < count do
		local bestId: number? = nil
		local bestDistance = math.huge
		for _, target in targets do
			if not visited[target.id] then
				local distance = flat(target.position - current.position).Magnitude
				if
					distance <= jumpRange + EPSILON
					and (
						distance < bestDistance
						or (distance == bestDistance and bestId ~= nil and target.id < bestId)
					)
				then
					bestId = target.id
					bestDistance = distance
				end
			end
		end
		if bestId == nil then
			break
		end
		local nextTarget = byId[bestId]
		if nextTarget == nil then
			break
		end
		visited[bestId] = true
		table.insert(order, bestId)
		current = nextTarget
	end
	return order
end

-- Erlaubte Strecke: gewünschte Länge, gekürzt auf (Abstand zur Wand − Sicherheitsabstand), nie negativ.
-- blockedAt = Abstand zur ersten Wand auf der Strecke (nil = frei).
function SkillGeometry.travel(wanted: number, blockedAt: number?, clearance: number): number
	if blockedAt == nil then
		return math.max(0, wanted)
	end
	return math.max(0, math.min(wanted, blockedAt - clearance))
end

return SkillGeometry

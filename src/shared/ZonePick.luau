--!strict
-- ZonePick: wählt die kleinste Zone, die ein Feld enthält (Zonen dürfen sich überlappen), und meldet
-- gleich große Zonen, die das Feld ebenfalls enthalten (B-0002, T-0037). Die Auswahl bleibt deterministisch:
-- bei Gleichstand gewinnt die zuerst genannte Zone. Rein; Tests: tests/ZonePick.spec.luau.

export type Rect = { c0: number, r0: number, c1: number, r1: number }

local ZonePick = {}

function ZonePick.contains(zone: Rect, column: number, row: number): boolean
	return column >= zone.c0 and column <= zone.c1 and row >= zone.r0 and row <= zone.r1
end

function ZonePick.area(zone: Rect): number
	return (zone.c1 - zone.c0 + 1) * (zone.r1 - zone.r0 + 1)
end

-- Rückgabe: (gewählte Zone oder nil, Anzahl weiterer gleich großer Zonen mit dem Feld).
-- zones: Tabellen mit mindestens den Feldern von Rect (weitere Felder bleiben erhalten).
function ZonePick.smallest(zones: { any }, column: number, row: number): (any?, number)
	local best: Rect? = nil
	local ties = 0
	for _, zone in zones do
		if ZonePick.contains(zone, column, row) then
			if best == nil or ZonePick.area(zone) < ZonePick.area(best) then
				best = zone :: Rect
				ties = 0
			elseif ZonePick.area(zone) == ZonePick.area(best) then
				ties += 1
			end
		end
	end
	return best, ties
end

return ZonePick

--!strict
-- ExpBarRules: Anzeigewerte der EXP-Leiste (T-0038). Rein. Eingaben kommen vom Server (CharacterChanged:
-- level, xp, xpToNext; Attribut XpDebt am Spieler, D-0021). Hier wird nichts entschieden, nur geprüft
-- und in Anteile umgerechnet.

export type Model = {
	level: number,
	xp: number,
	xpToNext: number?, -- nil: Höchststufe
	debt: number,
	fraction: number, -- 0..1 gefüllter Anteil der Stufe (Höchststufe: 1)
	debtFraction: number, -- 0..1 Schuld im Verhältnis zur Stufe (Höchststufe: 0)
	maxLevel: boolean,
}

local ExpBarRules = {}

local function wholeNonNegative(value: any): number?
	if type(value) ~= "number" or value ~= value or value < 0 or value == math.huge then
		return nil
	end
	return math.floor(value)
end

-- level >= 1, xp >= 0, xpToNext > 0 oder nil, debt >= 0 oder nil (= 0). Ungültig: nil.
function ExpBarRules.model(level: any, xp: any, xpToNext: any, debt: any): Model?
	local lvl = wholeNonNegative(level)
	local current = wholeNonNegative(xp)
	if lvl == nil or lvl < 1 or current == nil then
		return nil
	end
	local owed = 0
	if debt ~= nil then
		local checked = wholeNonNegative(debt)
		if checked == nil then
			return nil
		end
		owed = checked
	end
	if xpToNext == nil then
		return {
			level = lvl,
			xp = current,
			xpToNext = nil,
			debt = owed,
			fraction = 1,
			debtFraction = 0,
			maxLevel = true,
		}
	end
	local needed = wholeNonNegative(xpToNext)
	if needed == nil or needed < 1 then
		return nil
	end
	return {
		level = lvl,
		xp = current,
		xpToNext = needed,
		debt = owed,
		fraction = math.clamp(current / needed, 0, 1),
		debtFraction = math.clamp(owed / needed, 0, 1),
		maxLevel = false,
	}
end

return ExpBarRules

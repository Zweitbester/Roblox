--!strict
-- StatusRules: Statuswirkungen auf Zeit als reine Regeln (T-0033, design/systems/class-skills.md,
-- skills.md „Kontrolleffekte“). Ein Store hält je Wirkungsart höchstens einen Eintrag (Stärke + Ablaufzeit);
-- Zeit kommt als Argument (Serverzeit in Sekunden). Gedacht für Spieler UND Gegner: Der CombatService hält
-- je Spieler und je Gegner einen Store; Skills, Gegnerfähigkeiten und Bosse nutzen dieselben Arten
-- (CombatService.applyPlayerStatus / applyMonsterStatus). Tests: tests/StatusRules.spec.luau.
--
-- Stapeln: Gleiche Wirkung aus verschiedenen Quellen stapelt nicht. Die größere Stärke gilt, die Dauer
-- reicht bis zum späteren Ablauf. Eine schwächere Wirkung verkürzt oder verwässert eine stärkere nie.

export type Entry = { value: number, expiresAt: number }
export type Store = { [string]: Entry }

local StatusRules = {}

-- Wirkungsarten auf Spieler. Stärke 0..1 (Anteil) außer bei hidden/ward (1 = aktiv).
StatusRules.PLAYER_KINDS = {
	lifesteal = "Anteil des verursachten Schadens, der den Spieler heilt",
	critBonus = "zusätzliche Kritchance (Anteil)",
	haste = "schneller laufen (Anteil)",
	weaken = "Schwäche: verursacht weniger Schaden (Anteil)",
	vulnerable = "erleidet mehr Schaden (Anteil)",
	hidden = "verborgen: Gegner nehmen den Spieler nicht wahr",
	ward = "überlebt den nächsten tödlichen Treffer mit 1 LP",
}

-- Wirkungsarten auf Gegner (Skills wie Misston).
StatusRules.MONSTER_KINDS = {
	weaken = "Gegner verursacht weniger Schaden (Anteil)",
	attackSlow = "Gegner greift seltener an (Anteil, 0.2 = 20 % längere Pause)",
	blind = "Angriffe des Gegners verfehlen zusätzlich mit dieser Wahrscheinlichkeit",
}

-- Schädliche Arten auf Spielern: Reinigung entfernt sie.
local HARMFUL: { [string]: boolean } = { weaken = true, vulnerable = true }

function StatusRules.newStore(): Store
	return {}
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Setzt eine Wirkung (ändert store). Ungültige Werte (nicht endlich, Dauer <= 0) werden ignoriert.
-- Rückgabe: wurde etwas gesetzt.
function StatusRules.apply(
	store: Store,
	kind: string,
	value: number,
	seconds: number,
	now: number
): boolean
	if not isFiniteNumber(value) or not isFiniteNumber(seconds) or seconds <= 0 or value <= 0 then
		return false
	end
	local current = store[kind]
	if current and current.expiresAt > now then
		store[kind] = {
			value = math.max(current.value, value),
			expiresAt = math.max(current.expiresAt, now + seconds),
		}
	else
		store[kind] = { value = value, expiresAt = now + seconds }
	end
	return true
end

-- Stärke der Wirkung zur Zeit now (0 = keine oder abgelaufen).
function StatusRules.get(store: Store, kind: string, now: number): number
	local entry = store[kind]
	if entry and entry.expiresAt > now then
		return entry.value
	end
	return 0
end

function StatusRules.isActive(store: Store, kind: string, now: number): boolean
	return StatusRules.get(store, kind, now) > 0
end

-- Restdauer in Sekunden (0 = keine).
function StatusRules.remaining(store: Store, kind: string, now: number): number
	local entry = store[kind]
	if entry and entry.expiresAt > now then
		return entry.expiresAt - now
	end
	return 0
end

-- Entfernt eine Wirkung. Rückgabe: war sie aktiv (nicht abgelaufen)? Gleich welcher Zeit: wahr, wenn ein
-- Eintrag existierte.
function StatusRules.remove(store: Store, kind: string): boolean
	local had = store[kind] ~= nil
	store[kind] = nil
	return had
end

-- Entfernt alle schädlichen Wirkungen (Reinigung). Rückgabe: Anzahl der entfernten aktiven Wirkungen.
function StatusRules.cleanse(store: Store, now: number): number
	local removed = 0
	for kind in HARMFUL do
		if StatusRules.isActive(store, kind, now) then
			removed += 1
		end
		store[kind] = nil
	end
	return removed
end

-- Räumt abgelaufene Einträge weg.
function StatusRules.prune(store: Store, now: number): ()
	for kind, entry in store do
		if entry.expiresAt <= now then
			store[kind] = nil
		end
	end
end

function StatusRules.clear(store: Store): ()
	for kind in store do
		store[kind] = nil
	end
end

-- Dauer des Spotts gegen ein Ziel: Bosse nehmen bossFactor der Dauer (class-skills.md Regel 8).
function StatusRules.tauntSeconds(seconds: number, bossFactor: number?, isBoss: boolean): number
	if isBoss then
		return seconds * (bossFactor or 1)
	end
	return seconds
end

-- Stärke einer Schwächung gegen ein Ziel: Bosse nehmen nur bossFactor der Stärke (Annahme T-0033,
-- wie die halbierte Verlangsamung; Wert classSkills.json -> cast.bossDebuffFactor).
function StatusRules.debuffValue(value: number, isBoss: boolean, bossFactor: number): number
	if isBoss then
		return value * bossFactor
	end
	return value
end

-- Schaden, der nach einer Reihe von Wirkungen ankommt: rohSchaden × (1 + vulnerable) gegen einen Spieler.
function StatusRules.incomingMultiplier(store: Store, now: number): number
	return 1 + StatusRules.get(store, "vulnerable", now)
end

-- Faktor auf den Schaden, den die Figur verursacht: 1 − weaken, nie unter 0.
function StatusRules.outgoingMultiplier(store: Store, now: number): number
	return math.max(0, 1 - StatusRules.get(store, "weaken", now))
end

-- Überlebt der Spieler einen Treffer von damage bei health LP dank Schutz (ward)? Rückgabe: (Schaden, Schutz
-- verbraucht). Bei tödlichem Schaden bleibt 1 LP; ohne Schutz oder bei nicht tödlichem Schaden ändert sich nichts.
function StatusRules.surviveLethal(
	store: Store,
	now: number,
	damage: number,
	health: number
): (number, boolean)
	if damage < health or not StatusRules.isActive(store, "ward", now) then
		return damage, false
	end
	store["ward"] = nil
	return math.max(0, health - 1), true
end

return StatusRules

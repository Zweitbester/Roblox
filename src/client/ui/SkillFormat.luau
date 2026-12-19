--!strict
-- SkillFormat: reine Hilfen für die Skill-Oberfläche (T-0019, UI): Abklingzeit-Text, Füllstände, Tastennamen,
-- Reihen des Skillbaums, Rangpunkte und die Lage der Touch-Knöpfe im Bogen. Keine Roblox-Dienste, keine
-- Texte (Beschriftungen kommen über UiText), damit alles in Studio-Tests prüfbar ist
-- (tests/SkillFormat.spec.luau).

export type TierConfig = {
	tiers: { any },
	branches: { [string]: { skillIds: { string } } },
	skills: { [string]: { tier: number } },
}

export type ArcPoint = { x: number, y: number } -- Abstand der Knopfmitte zur Mitte des Angriffsknopfs
export type ArcLayout = { slotSize: number, positions: { ArcPoint } }

local SkillFormat = {}

local SECONDS_PER_MINUTE = 60
local DECIMAL_LIMIT_SECONDS = 10 -- darunter eine Nachkommastelle
local TENTHS = 10
local PAD_PREFIX = "Button"
local ABBREV_LENGTH = 2
local MIN_ARC_SHRINK = 0.75 -- Knöpfe schrumpfen höchstens auf 75 % (48 von 64 Pixeln)
local ARC_SHRINK_STEP = 0.05

local KEY_NAMES: { [string]: string } = {
	One = "1",
	Two = "2",
	Three = "3",
	Four = "4",
	Five = "5",
	Six = "6",
	Seven = "7",
	Eight = "8",
	Nine = "9",
	Zero = "0",
	ButtonL1 = "LB",
	ButtonR1 = "RB",
	ButtonL2 = "LT",
	ButtonR2 = "RT",
	ButtonL3 = "LS",
	ButtonR3 = "RS",
	DPadUp = "↑",
	DPadDown = "↓",
	DPadLeft = "←",
	DPadRight = "→",
}

-- Restzeit als kurzer Text ohne Einheit: "" (bereit), "3.4" unter 10 s (aufgerundet auf Zehntel),
-- "12" bis 59 s (aufgerundet), "1:05" ab einer Minute.
function SkillFormat.cooldownText(remaining: number): string
	if remaining ~= remaining or remaining <= 0 then
		return ""
	end
	if remaining < DECIMAL_LIMIT_SECONDS then
		local tenths = math.ceil(remaining * TENTHS - 1e-9)
		return string.format("%d.%d", tenths // TENTHS, tenths % TENTHS)
	end
	local whole = math.ceil(remaining - 1e-9)
	if whole < SECONDS_PER_MINUTE then
		return tostring(whole)
	end
	return string.format("%d:%02d", whole // SECONDS_PER_MINUTE, whole % SECONDS_PER_MINUTE)
end

-- Füllstand der Abklingzeit-Anzeige: 1 = gerade gestartet, 0 = bereit (immer 0 bis 1).
function SkillFormat.cooldownFraction(remaining: number, total: number): number
	if total <= 0 or remaining ~= remaining or remaining <= 0 then
		return 0
	end
	return math.clamp(remaining / total, 0, 1)
end

-- Füllstand eines Ressourcenbalkens (0 bis 1; Höchstwert 0 = leer).
function SkillFormat.barFraction(current: number, maximum: number): number
	if maximum <= 0 or current ~= current then
		return 0
	end
	return math.clamp(current / maximum, 0, 1)
end

-- Kurzname einer Taste: One -> "1", ButtonX -> "X", ButtonR1 -> "RB", sonst der Name der Taste.
function SkillFormat.keyLabel(keyName: string): string
	local known = KEY_NAMES[keyName]
	if known then
		return known
	end
	if string.sub(keyName, 1, #PAD_PREFIX) == PAD_PREFIX then
		return string.sub(keyName, #PAD_PREFIX + 1)
	end
	return keyName
end

-- Gamepad-Hinweis für einen Slot: die ersten Slots direkt, die weiteren mit gehaltenem Zusatz ("LB+X").
-- Rückgabe "" für einen Slot ohne Belegung.
function SkillFormat.padLabel(slot: number, base: { string }, modifier: string): string
	if slot < 1 or slot % 1 ~= 0 or #base == 0 then
		return ""
	end
	if slot <= #base then
		return SkillFormat.keyLabel(base[slot])
	end
	local second = slot - #base
	if second <= #base then
		return SkillFormat.keyLabel(modifier) .. "+" .. SkillFormat.keyLabel(base[second])
	end
	return ""
end

-- Tastaturhinweis für einen Slot (Belegung aus skillCast.json) oder "".
function SkillFormat.keyboardLabel(slot: number, keyboard: { string }): string
	local name = keyboard[slot]
	return if name then SkillFormat.keyLabel(name) else ""
end

-- Platzhalter für das fehlende Symbol: die ersten Zeichen des Namens (UTF-8, erster Buchstabe groß).
function SkillFormat.abbreviation(name: string): string
	local length = utf8.len(name)
	if length == nil or length == 0 then
		return ""
	end
	local count = math.min(ABBREV_LENGTH, length)
	local endByte = utf8.offset(name, count + 1)
	local part = if endByte then string.sub(name, 1, endByte - 1) else name
	local firstEnd = utf8.offset(part, 2)
	if firstEnd == nil then
		return string.upper(part)
	end
	return string.upper(string.sub(part, 1, firstEnd - 1)) .. string.sub(part, firstEnd)
end

-- Rangpunkte als Text: ● erreicht, ○ noch möglich, · über der Obergrenze (ohne Affinität). Ohne Farbe lesbar.
function SkillFormat.rankDots(rank: number, cap: number, maxRank: number): string
	local parts: { string } = {}
	for index = 1, maxRank do
		if index <= rank then
			table.insert(parts, "●")
		elseif index <= cap then
			table.insert(parts, "○")
		else
			table.insert(parts, "·")
		end
	end
	return table.concat(parts)
end

-- Skills eines Zweigs nach Reihe (Tier) sortiert: { [1] = { id, id }, [2] = … }, Reihenfolge wie im Zweig.
function SkillFormat.tierRows(config: TierConfig, branchId: string): { { string } }
	local rows: { { string } } = {}
	for index = 1, #config.tiers do
		rows[index] = {}
	end
	local branch = config.branches[branchId]
	if branch == nil then
		return rows
	end
	for _, skillId in branch.skillIds do
		local info = config.skills[skillId]
		local row = if info then rows[info.tier] else nil
		if row then
			table.insert(row, skillId)
		end
	end
	return rows
end

-- Lage der sechs Touch-Knöpfe im Bogen links über dem Angriffsknopf (Pixel, Mitte = Mitte des Angriffsknopfs;
-- x nach rechts, y nach unten, also beide meist negativ). Slot 1 bis perRing innen, die nächsten außen,
-- Slot 1 bei startDegrees (180 = links), der letzte jedes Rings bei startDegrees - spanDegrees (90 = oben).
-- Querformat: 180 und 90; Hochformat: 135 und 45 (weiter nach oben statt nach links, damit das Daumenfeld des Joysticks frei bleibt).
-- Rechts unten bleibt der Sprungknopf frei. Passt der Bogen nicht in availableUp (Pixel über der Mitte des
-- Angriffsknopfs), schrumpfen die Knöpfe bis auf 75 %.
function SkillFormat.arcLayout(
	attackSize: number,
	slotSize: number,
	gap: number,
	perRing: number,
	rings: number,
	availableUp: number,
	startDegrees: number,
	spanDegrees: number
): ArcLayout
	local best: ArcLayout? = nil
	local shrink = 1.0
	while shrink >= MIN_ARC_SHRINK - 1e-9 do
		local size = slotSize * shrink
		local step = if perRing > 1 then spanDegrees / (perRing - 1) else 0
		local innerRadius = attackSize / 2 + size / 2 + gap
		if perRing > 1 then
			local chordRadius = (size + gap) / (2 * math.sin(math.rad(step) / 2))
			innerRadius = math.max(innerRadius, chordRadius)
		end
		local positions: { ArcPoint } = {}
		for ring = 1, rings do
			local radius = innerRadius + (ring - 1) * (size + gap)
			for index = 1, perRing do
				local angle = math.rad(startDegrees - (index - 1) * step)
				table.insert(
					positions,
					{ x = math.cos(angle) * radius, y = -math.sin(angle) * radius }
				)
			end
		end
		best = { slotSize = size, positions = positions }
		local top = 0
		for _, point in positions do
			top = math.max(top, -point.y + size / 2)
		end
		if top <= availableUp then
			return best
		end
		shrink -= ARC_SHRINK_STEP
	end
	return best :: ArcLayout
end

return SkillFormat

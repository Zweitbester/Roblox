--!strict
-- ClassFormat: reine Hilfen für die Klassen-Oberfläche (T-0034): Seltenheits-Marke, Fortschritt, Zeitanzeige,
-- Antwortcodes, Wahlmöglichkeiten für Haupt-/Nebenklasse, Reihenfolge der Rezepte. Keine Roblox-Dienste,
-- keine Texte (Beschriftungen kommen über UiText), damit alles in Studio-Tests prüfbar ist
-- (tests/ClassFormat.spec.luau).

export type EntryLike = {
	id: string,
	rarity: string,
	rank: number,
	acquiring: boolean,
}

export type ViewLike = {
	main: string?,
	sub: string?,
	classes: { EntryLike },
}

export type RecipeLike = {
	recipeId: string,
	result: string,
	known: boolean,
	ready: boolean,
}

export type Choice = {
	canMain: boolean,
	canSub: boolean,
	reasonMain: string?, -- Code für class.answer.<code>, wenn nicht wählbar
	reasonSub: string?,
}

local ClassFormat = {}

local SECONDS_PER_MINUTE = 60
local PERCENT = 100
local EPSILON = 1e-9

-- Seltenheits-Marke: Stufe als Ziffer in der Marke, damit die Seltenheit nie nur über Farbe erkennbar ist.
local RARITY_MARKS: { [string]: string } = {
	common = "I",
	uncommon = "II",
	rare = "III",
	epic = "IV",
	legendary = "V",
}

function ClassFormat.rarityMark(rarity: string): string
	return RARITY_MARKS[rarity] or "?"
end

-- Anteil 0..1 als ganze Prozent, abgerundet (99,9 % zeigen nie "100 %").
function ClassFormat.percent(share: number): number
	if share ~= share then
		return 0
	end
	return math.floor(math.clamp(share, 0, 1) * PERCENT + EPSILON)
end

-- Füllstand des aktuellen Rangs 0..1. kpToNext = fehlende Klassenpunkte bis zum nächsten Rang, nil bei
-- Meisterschaft (voll). Der Rang kostet kpBase * rank Punkte (classes.md).
function ClassFormat.rankFraction(kpBase: number, rank: number, kpToNext: number?): number
	if kpToNext == nil then
		return 1
	end
	local total = kpBase * math.max(rank, 1)
	if total <= 0 then
		return 0
	end
	return math.clamp(1 - kpToNext / total, 0, 1)
end

-- Dauer als "m:ss" (aufgerundet auf ganze Sekunden, nie negativ).
function ClassFormat.duration(seconds: number): string
	if seconds ~= seconds or seconds <= 0 then
		return "0:00"
	end
	local whole = math.ceil(seconds - EPSILON)
	return string.format("%d:%02d", whole // SECONDS_PER_MINUTE, whole % SECONDS_PER_MINUTE)
end

-- Verbleibende Sekunden eines Zeitraums (Angebot, Sitzung) ab startedAt.
function ClassFormat.remaining(startedAt: number, now: number, total: number): number
	return math.max(0, startedAt + total - now)
end

-- Fortschritt des Haltens 0..1.
function ClassFormat.holdFraction(elapsed: number, total: number): number
	if total <= 0 then
		return 1
	end
	return math.clamp(elapsed / total, 0, 1)
end

-- Zerlegt einen Antwortcode "requirementMissing:soloExam" in ("requirementMissing", "soloExam").
function ClassFormat.splitCode(code: string): (string, string?)
	local base, detail = string.match(code, "^([^:]+):(.+)$")
	if base then
		return base, detail
	end
	return code, nil
end

local function find(view: ViewLike, id: string): EntryLike?
	for _, entry in view.classes do
		if entry.id == id then
			return entry
		end
	end
	return nil
end

-- Was darf mit der Klasse `id` gewählt werden? Nur Vorschau (der Server prüft noch einmal; Ort und Kampf
-- kennt nur er): Codes wie class.answer.<code>.
function ClassFormat.choice(view: ViewLike, id: string): Choice
	local entry = find(view, id)
	local result: Choice = { canMain = false, canSub = false, reasonMain = nil, reasonSub = nil }
	if entry == nil then
		result.reasonMain = "notOwned"
		result.reasonSub = "notOwned"
		return result
	end
	if entry.acquiring then
		result.reasonMain = "acquiring"
		result.reasonSub = "acquiring"
		return result
	end
	if view.main == id then
		result.reasonMain = "alreadyMain"
		result.reasonSub = "sameClass"
		return result
	end
	result.canMain = true
	if view.sub == id then
		result.reasonSub = "alreadySub"
	else
		result.canSub = true
	end
	return result
end

-- Rezepte: bereit zuerst, dann bekannte, dann Silhouetten; innerhalb nach Seltenheit (selten zuerst) und Id.
function ClassFormat.sortRecipes(
	recipes: { RecipeLike },
	rarityOrder: (string) -> number
): { RecipeLike }
	local list = table.clone(recipes)
	local function group(recipe: RecipeLike): number
		if recipe.ready and recipe.known then
			return 1
		elseif recipe.known then
			return 2
		end
		return 3
	end
	table.sort(list, function(a: RecipeLike, b: RecipeLike): boolean
		local ga, gb = group(a), group(b)
		if ga ~= gb then
			return ga < gb
		end
		local oa, ob = rarityOrder(a.result), rarityOrder(b.result)
		if oa ~= ob then
			return oa > ob
		end
		return a.recipeId < b.recipeId
	end)
	return list
end

-- Klassen, die der Spieler als Lehrer anbieten könnte: voll gelernt (nicht in Aneignung) und mindestens
-- Rang `requiredRank`. Seltenste zuerst (Reihenfolge der Ansicht).
function ClassFormat.teachable(view: ViewLike, requiredRank: number): { string }
	local list: { string } = {}
	for _, entry in view.classes do
		if not entry.acquiring and entry.rank >= requiredRank then
			table.insert(list, entry.id)
		end
	end
	return list
end

return ClassFormat

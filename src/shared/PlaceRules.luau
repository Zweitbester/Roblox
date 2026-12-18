--!strict
-- PlaceRules: Aufteilung der Welt auf Places (Hub + ein Place je Thema, D-0008 Punkt 15).
-- Rein: keine Roblox-Dienste; Tests in tests/PlaceRules.spec.luau.
-- Daten: data/world/places.json. Alle Places nutzen denselben Build; welche Rolle ein Server hat,
-- entscheidet seine PlaceId. Unbekannte PlaceId (z. B. 0 in Studio) = Rolle "dev".
-- Einzelheiten: design/tech/architecture.md, Abschnitt „Places“.

export type PlaceKind = "hub" | "theme" | "dev"

export type PlaceInfo = {
	id: string,
	kind: PlaceKind,
	theme: number, -- 0 bei Hub und dev
	placeId: number, -- 0 = noch nicht veröffentlicht
}

export type PlaceTable = {
	levelsPerTheme: number,
	themeCount: number,
	places: { PlaceInfo },
	byPlaceId: { [number]: PlaceInfo },
	byTheme: { [number]: PlaceInfo },
	hub: PlaceInfo,
}

local DEV_PLACE: PlaceInfo =
	table.freeze({ id = "dev", kind = "dev" :: PlaceKind, theme = 0, placeId = 0 })

local PlaceRules = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

-- Prüft data/world/places.json und baut Nachschlagetabellen. Fehler: (nil, Meldung).
-- Regeln: genau ein Hub; Themen 1 bis n lückenlos und je genau einmal; ids eindeutig;
-- placeIds ganze Zahlen >= 0, ungleich 0 eindeutig.
function PlaceRules.load(raw: any): (PlaceTable?, string?)
	if type(raw) ~= "table" or type(raw.places) ~= "table" then
		return nil, "places.json: Feld places fehlt"
	end
	local levelsPerTheme = raw.levelsPerTheme
	if not isWholeNumber(levelsPerTheme) or levelsPerTheme < 1 then
		return nil, "places.json: levelsPerTheme muss eine ganze Zahl >= 1 sein"
	end

	local places: { PlaceInfo } = {}
	local byPlaceId: { [number]: PlaceInfo } = {}
	local byTheme: { [number]: PlaceInfo } = {}
	local ids: { [string]: boolean } = {}
	local hub: PlaceInfo? = nil

	for index, entry in raw.places do
		local where = string.format("places.json: Eintrag %d", index)
		if type(entry) ~= "table" or type(entry.id) ~= "string" or entry.id == "" then
			return nil, where .. ": id fehlt"
		end
		if ids[entry.id] or entry.id == DEV_PLACE.id then
			return nil, where .. ": id doppelt oder reserviert: " .. entry.id
		end
		ids[entry.id] = true
		if not isWholeNumber(entry.placeId) or entry.placeId < 0 then
			return nil, where .. ": placeId muss eine ganze Zahl >= 0 sein"
		end
		if entry.placeId ~= 0 and byPlaceId[entry.placeId] then
			return nil, where .. ": placeId doppelt"
		end

		local info: PlaceInfo
		if entry.kind == "hub" then
			if hub then
				return nil, where .. ": mehr als ein Hub"
			end
			info = { id = entry.id, kind = "hub", theme = 0, placeId = entry.placeId }
			hub = info
		elseif entry.kind == "theme" then
			if not isWholeNumber(entry.theme) or entry.theme < 1 then
				return nil, where .. ": theme muss eine ganze Zahl >= 1 sein"
			end
			if byTheme[entry.theme] then
				return nil, where .. ": Thema doppelt"
			end
			info = { id = entry.id, kind = "theme", theme = entry.theme, placeId = entry.placeId }
			byTheme[entry.theme] = info
		else
			return nil, where .. ": kind muss hub oder theme sein"
		end

		table.insert(places, info)
		if info.placeId ~= 0 then
			byPlaceId[info.placeId] = info
		end
	end

	if hub == nil then
		return nil, "places.json: kein Hub"
	end
	local themeCount = 0
	for _ in byTheme do
		themeCount += 1
	end
	for theme = 1, themeCount do
		if byTheme[theme] == nil then
			return nil, string.format("places.json: Thema %d fehlt", theme)
		end
	end

	return {
		levelsPerTheme = levelsPerTheme,
		themeCount = themeCount,
		places = places,
		byPlaceId = byPlaceId,
		byTheme = byTheme,
		hub = hub,
	},
		nil
end

-- Rolle des Servers mit dieser PlaceId. Unbekannt oder 0: Rolle "dev".
function PlaceRules.resolve(placeTable: PlaceTable, placeId: number): PlaceInfo
	if placeId ~= 0 then
		local info = placeTable.byPlaceId[placeId]
		if info then
			return info
		end
	end
	return DEV_PLACE
end

-- Thema einer Ebene (1 bis themeCount × levelsPerTheme). Ungültig: nil.
function PlaceRules.themeOfLevel(placeTable: PlaceTable, level: number): number?
	if
		not isWholeNumber(level)
		or level < 1
		or level > placeTable.themeCount * placeTable.levelsPerTheme
	then
		return nil
	end
	return (level - 1) // placeTable.levelsPerTheme + 1
end

-- Erste und letzte Ebene eines Themas. Ungültig: nil.
function PlaceRules.levelRange(placeTable: PlaceTable, theme: number): (number?, number?)
	if placeTable.byTheme[theme] == nil then
		return nil, nil
	end
	local last = theme * placeTable.levelsPerTheme
	return last - placeTable.levelsPerTheme + 1, last
end

-- Place, auf dem eine Ebene liegt. Ungültig: nil.
function PlaceRules.placeForLevel(placeTable: PlaceTable, level: number): PlaceInfo?
	local theme = PlaceRules.themeOfLevel(placeTable, level)
	if theme == nil then
		return nil
	end
	return placeTable.byTheme[theme]
end

return PlaceRules

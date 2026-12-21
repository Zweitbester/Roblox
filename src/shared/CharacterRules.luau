--!strict
-- CharacterRules: Charakter-Datensatz und alle Regeln, die Rasse, Klasse, Attribute, Stufe und Erfahrung
-- verbinden (design/systems/stats.md, races.md). Rein: keine Roblox-Dienste, keine Zeit (now kommt als
-- Argument). Alle Funktionen ändern ihre Eingaben nie, sie liefern neue Datensätze.
-- Server: ServerScriptService.Server.CharacterService; Tests: tests/CharacterRules.spec.luau.
-- Der Client darf dieselben Funktionen für Vorschauen nutzen (nur Anzeige, der Server entscheidet).

local ClassBonus = require(script.Parent.ClassBonus)
local ClassRules = require(script.Parent.ClassRules)
local DerivedStats = require(script.Parent.DerivedStats)
local Progression = require(script.Parent.Progression)
local RaceRules = require(script.Parent.RaceRules)
local StatRules = require(script.Parent.StatRules)

-- Gespeichert im Profil unter ProfileData.character (fehlt = Charakter noch nicht erstellt).
export type CharacterData = {
	race: string, -- Rassen-Id (races.json)
	startClass: string, -- Startklasse; bestimmt den Bonus auf das Hauptattribut. Die aktive Hauptklasse
	-- verwaltet später das Klassen-System (profile.classes).
	level: number,
	xp: number, -- Erfahrung in der aktuellen Stufe (Überschuss bleibt erhalten)
	freePoints: number, -- noch nicht verteilte Statpunkte
	allocated: StatRules.Attributes, -- verteilte Statpunkte je Attribut (alle Attribute vorhanden)
	classPointsPending: number, -- Überlauf auf Stufe 100, wartet auf das Klassen-System
	createdAt: number, -- Unix-Sekunden
	lastRespecAt: number?, -- Unix-Sekunden des letzten Umverteilens
}

export type Rules = {
	stats: StatRules.Config,
	progression: Progression.Config,
	races: RaceRules.Config,
	classes: ClassRules.Config,
	derived: DerivedStats.Config,
}

export type RawBalance = {
	stats: any,
	progression: any,
	races: any,
	raceAccessories: any,
	classes: any,
	skillCast: any, -- skillCast.json (resources.energy für den Energie-Höchstwert)
}

export type AddXpResult = {
	character: CharacterData,
	levelsGained: number,
	pointsGained: number,
	classPointsGained: number,
}

export type RespecResult = {
	character: CharacterData,
	cost: number, -- Gold, vom Aufrufer abzuziehen
}

export type Summary = {
	attributes: StatRules.Attributes, -- Startwert + verteilt (ohne Ausrüstung)
	hp: number,
	mana: number,
	manaRegen: number, -- je Sekunde außerhalb des Kampfes
	energy: number,
	accuracy: number,
	evasion: number, -- ohne Ausrüstung
	critChance: number,
	merchantDiscount: number,
	carryCapacity: number,
	armorClass: string?, -- Rüstungsart der Hauptklasse (nur mit Klassenprofil)
}

-- Wirkung der Hauptklasse auf die Werte (ClassBonus.build): Attributbonus, LP-Faktor, Rüstungsart.
export type ClassProfile = ClassBonus.Profile

local CharacterRules = {}

local function isWholeNumber(value: any): boolean
	return type(value) == "number" and value % 1 == 0
end

-- Lädt und prüft alle Balancing-Daten. Fehler: (nil, Meldung); der Server bricht dann den Start ab.
function CharacterRules.load(raw: RawBalance): (Rules?, string?)
	local stats, statsError = StatRules.load(raw.stats)
	if stats == nil then
		return nil, statsError
	end
	local progression, progressionError = Progression.load(raw.progression, raw.stats)
	if progression == nil then
		return nil, progressionError
	end
	local races, racesError = RaceRules.load(raw.races, raw.raceAccessories, stats.attributes)
	if races == nil then
		return nil, racesError
	end
	local classes, classesError = ClassRules.load(raw.classes, stats.attributes)
	if classes == nil then
		return nil, classesError
	end
	local derived, derivedError = DerivedStats.load(raw.stats, raw.skillCast)
	if derived == nil then
		return nil, derivedError
	end
	return {
		stats = stats,
		progression = progression,
		races = races,
		classes = classes,
		derived = derived,
	},
		nil
end

local function copyCharacter(character: CharacterData): CharacterData
	local copy = table.clone(character)
	copy.allocated = table.clone(character.allocated)
	return copy
end

-- Startwerte eines Charakters: Grundwert + Rassenbonus + Bonus auf das Hauptattribut der Startklasse.
-- Rasse und Klasse müssen gültig sein (validate / create haben das geprüft).
local function startAttributes(rules: Rules, character: CharacterData): StatRules.Attributes
	local bonus = RaceRules.attributeBonus(rules.races, character.race)
	local classStats = ClassRules.stats(rules.classes, character.startClass)
	assert(bonus and classStats, "CharacterRules: Rasse oder Startklasse unbekannt")
	return StatRules.startAttributes(rules.stats, bonus, classStats.primaryAttribute)
end

-- Neuer Charakter: Stufe 1, keine Punkte (Statpunkte gibt es erst ab Stufe 2).
-- Fehlercodes: "unknownRace", "unknownClass" (nur Startklassen erlaubt), "invalidTime".
function CharacterRules.create(
	rules: Rules,
	raceId: any,
	classId: any,
	now: number
): (CharacterData?, string?)
	if RaceRules.get(rules.races, raceId) == nil then
		return nil, "unknownRace"
	end
	if not ClassRules.isStarter(rules.classes, classId) then
		return nil, "unknownClass"
	end
	if not isWholeNumber(now) or now < 0 then
		return nil, "invalidTime"
	end
	return {
		race = raceId :: string,
		startClass = classId :: string,
		level = 1,
		xp = 0,
		freePoints = StatRules.totalPointsAtLevel(rules.stats, 1),
		allocated = StatRules.filled(rules.stats, 0),
		classPointsPending = 0,
		createdAt = now,
		lastRespecAt = nil,
	},
		nil
end

-- Prüft einen gespeicherten Datensatz auf Gültigkeit und Stimmigkeit (Schutz vor beschädigten Daten).
-- Invariante: verteilte + freie Punkte = Punkte bis zur Stufe; Startwert + verteilt <= Obergrenze.
-- Rückgabe: Fehlermeldung oder nil. Der Aufrufer ändert bei einem Fehler nichts am Datensatz.
function CharacterRules.validate(rules: Rules, character: any): string?
	if type(character) ~= "table" then
		return "Charakter ist keine Tabelle"
	end
	if RaceRules.get(rules.races, character.race) == nil then
		return "unbekannte Rasse"
	end
	if not ClassRules.isStarter(rules.classes, character.startClass) then
		return "unbekannte Startklasse"
	end
	local level = character.level
	if not isWholeNumber(level) or level < 1 or level > rules.stats.levelCap then
		return "ungültige Stufe"
	end
	local xp = character.xp
	if not isWholeNumber(xp) or xp < 0 then
		return "ungültige Erfahrung"
	end
	local need = Progression.xpToNext(rules.progression, level)
	if need ~= nil and xp >= need then
		return "Erfahrung reicht für die nächste Stufe (nicht aufgestiegen)"
	end
	if
		not isWholeNumber(character.freePoints)
		or character.freePoints < 0
		or not isWholeNumber(character.classPointsPending)
		or character.classPointsPending < 0
		or not isWholeNumber(character.createdAt)
	then
		return "ungültige Punkte oder Zeit"
	end
	if
		character.lastRespecAt ~= nil
		and (not isWholeNumber(character.lastRespecAt) or character.lastRespecAt < 0)
	then
		return "ungültiges lastRespecAt"
	end
	if type(character.allocated) ~= "table" then
		return "allocated fehlt"
	end

	local start = startAttributes(rules, character :: CharacterData)
	local allocatedSum = 0
	for id, amount in character.allocated do
		if
			not StatRules.isAttribute(rules.stats, id)
			or not isWholeNumber(amount)
			or amount < 0
		then
			return "ungültige verteilte Punkte"
		end
	end
	for _, id in rules.stats.attributes do
		local amount = character.allocated[id]
		if amount == nil then
			return "verteilte Punkte fehlen für " .. id
		end
		allocatedSum += amount
		if start[id] + amount > rules.stats.attributeCap then
			return "Attribut über der Obergrenze: " .. id
		end
	end
	if allocatedSum + character.freePoints ~= StatRules.totalPointsAtLevel(rules.stats, level) then
		return "Punktesumme passt nicht zur Stufe"
	end
	return nil
end

-- Gesamtwerte der Attribute ohne Ausrüstung (Startwert + verteilte Punkte). Mit Klassenprofil kommt der
-- Attributbonus der Hauptklasse dazu (Seltenheit, 2 : 1); er zählt zur Obergrenze (Annahme T-0033: der
-- Bonus ist keine Ausrüstung, die Obergrenze 150 gilt auch mit Bonus).
function CharacterRules.attributes(
	rules: Rules,
	character: CharacterData,
	profile: ClassProfile?
): StatRules.Attributes
	local totals =
		StatRules.totals(rules.stats, startAttributes(rules, character), character.allocated)
	if profile then
		for id, amount in profile.attributeBonus do
			if totals[id] ~= nil then
				totals[id] = math.min(rules.stats.attributeCap, totals[id] + amount)
			end
		end
	end
	return totals
end

-- Verteilt freie Punkte. request = zusätzliche Punkte je Attribut. Fehlercodes: siehe StatRules.allocate.
function CharacterRules.allocate(
	rules: Rules,
	character: CharacterData,
	request: StatRules.Attributes
): (CharacterData?, string?)
	local result, err = StatRules.allocate(
		rules.stats,
		startAttributes(rules, character),
		character.allocated,
		character.freePoints,
		request
	)
	if result == nil then
		return nil, err
	end
	local updated = copyCharacter(character)
	updated.allocated = result.allocated
	updated.freePoints = result.freePoints
	return updated, nil
end

-- Fügt Erfahrung hinzu (ganze Zahl >= 0): Aufstiege nacheinander, Punkte summiert, Überlauf auf der
-- Höchststufe als Klassenpunkte vorgemerkt. Fehler: (nil, "invalid").
function CharacterRules.addXp(
	rules: Rules,
	character: CharacterData,
	amount: number
): (AddXpResult?, string?)
	local result, err = Progression.addXp(rules.progression, character.level, character.xp, amount)
	if result == nil then
		return nil, err
	end
	local updated = copyCharacter(character)
	local pointsGained = StatRules.totalPointsAtLevel(rules.stats, result.level)
		- StatRules.totalPointsAtLevel(rules.stats, character.level)
	updated.level = result.level
	updated.xp = result.xp
	updated.freePoints += pointsGained
	updated.classPointsPending += result.classPointsGained
	return {
		character = updated,
		levelsGained = result.levelsGained,
		pointsGained = pointsGained,
		classPointsGained = result.classPointsGained,
	},
		nil
end

-- Umverteilen: Kosten und Sperre prüfen, alle Punkte zurücksetzen (freePoints = alle Punkte der Stufe).
-- Kosten: frei bis Stufe 10, danach 50 × Stufe Gold, höchstens einmal je 24 h (die Sperre gilt nur für
-- kostenpflichtiges Umverteilen). Gold wird hier nicht abgezogen, das macht der Aufrufer mit result.cost.
-- Fehlercodes: "noGold", "cooldown", "invalid".
function CharacterRules.respec(
	rules: Rules,
	character: CharacterData,
	gold: number,
	now: number
): (RespecResult?, string?)
	if not isWholeNumber(gold) or gold < 0 or not isWholeNumber(now) or now < 0 then
		return nil, "invalid"
	end
	local cost = StatRules.respecCost(rules.stats, character.level)
	if cost > 0 and character.lastRespecAt ~= nil then
		local readyAt = character.lastRespecAt + StatRules.respecCooldownSeconds(rules.stats)
		if now < readyAt then
			return nil, "cooldown"
		end
	end
	if gold < cost then
		return nil, "noGold"
	end
	local updated = copyCharacter(character)
	updated.allocated = StatRules.filled(rules.stats, 0)
	updated.freePoints = StatRules.totalPointsAtLevel(rules.stats, character.level)
	updated.lastRespecAt = now
	return { character = updated, cost = cost }, nil
end

-- Alle abgeleiteten Werte eines Charakters für die Anzeige und als Grundlage für den Kampf.
-- classId: Klasse für LP-Faktor und Aktionsattribut; ohne Angabe das Klassenprofil (Hauptklasse), sonst die
-- Startklasse. profile: Wirkung der Hauptklasse (Attributbonus, LP-Faktor, Rüstungsart). Ausrüstung ist nicht
-- enthalten.
function CharacterRules.summary(
	rules: Rules,
	character: CharacterData,
	classId: string?,
	profile: ClassProfile?
): Summary
	local usedClass = classId or (if profile then profile.classId else nil) or character.startClass
	local classStats = ClassRules.stats(rules.classes, usedClass)
	assert(classStats, "CharacterRules: unbekannte Klasse")
	local attributes = CharacterRules.attributes(rules, character, profile)
	local derived = rules.derived
	local mana =
		DerivedStats.mana(derived, attributes.intelligence, attributes.wisdom, character.level)
	local carryBonus = RaceRules.traitValue(rules.races, character.race, "carryCapacityBonus")
	return {
		attributes = attributes,
		hp = DerivedStats.hp(
			derived,
			attributes.constitution,
			classStats.lpFactor,
			character.level
		),
		mana = mana,
		manaRegen = DerivedStats.manaRegen(derived, mana, attributes.wisdom, false),
		energy = DerivedStats.energy(derived, attributes.constitution, attributes.dexterity),
		accuracy = DerivedStats.accuracy(
			derived,
			character.level,
			attributes.dexterity,
			attributes[classStats.primaryAttribute]
		),
		evasion = DerivedStats.evasion(derived, character.level, attributes.dexterity, 0),
		critChance = DerivedStats.critChance(derived, attributes.dexterity),
		merchantDiscount = DerivedStats.merchantDiscount(derived, attributes.charisma),
		carryCapacity = DerivedStats.carryCapacity(
			derived,
			attributes.strength,
			if type(carryBonus) == "number" then carryBonus else nil
		),
		armorClass = if profile then profile.armorClass else classStats.armorClass,
	}
end

return CharacterRules

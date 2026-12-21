--!strict
-- ClassState: Klassensammlung eines Charakters (T-0028, design/systems/classes.md): Klassenpunkte, Ränge,
-- Aneignung (Teil-Erlernen), Haupt-/Nebenklasse, Attributbonus, freigeschaltete Klassen-Skills, Lernen
-- beim Lehrer und auf dem Klassenpfad. Rein: keine Roblox-Dienste, keine Zeit (Tagesnummer und Zeitpunkt
-- kommen als Argument). Alle Funktionen ändern ihre Eingaben nie und liefern neue Tabellen.
-- Gespeichert im Profil unter ProfileData.classes (Migration v3 -> v4, ProfileMigrations).
-- Tests: tests/ClassState.spec.luau. Server: ServerScriptService.Server.ClassService.

local ClassCatalog = require(script.Parent.ClassCatalog)

-- Fortschritt einer Klasse, die erst teilweise erlernt ist (Buch/Training): erst bei 100 % nutzbar.
export type Acquiring = {
	transfer: number, -- Anteil aus Buch und Training (0 bis Obergrenze der Seltenheit)
	earnedKp: number, -- selbst erspielte Klassenpunkte seit dem Start der Aneignung
}

export type Entry = {
	kp: number, -- Klassenpunkte (Rang folgt daraus); bei Aneignung 0
	acquiring: Acquiring?, -- nil = voll gelernt
}

-- Zähler für die Weitergabe per Training, je UTC-Tag.
export type Training = {
	day: number, -- Tagesnummer (UTC), auf die sich learned und taught beziehen
	learned: { [string]: boolean }, -- als Schüler heute geübte Klassen
	taught: number, -- als Lehrer heute unterrichtete Schüler
	lastEpicTaughtAt: number?, -- Unix-Sekunden der letzten epischen Sitzung als Lehrer
}

export type State = {
	owned: { [string]: Entry }, -- Klassensammlung
	main: string?, -- Hauptklasse
	sub: string?, -- Nebenklasse
	recipes: { [string]: boolean }, -- bekannte Rezepte (Ids aus classes.json)
	lastEpicCombineAt: number?, -- Unix-Sekunden der letzten epischen Kombination
	training: Training,
}

export type Progress = {
	classId: string,
	rankBefore: number, -- 0 = noch nicht voll gelernt
	rankAfter: number,
	kp: number,
	completed: boolean, -- Aneignung hat 100 % erreicht
}

export type LearnContext = {
	level: number,
	gold: number,
	taskDone: boolean?, -- Aufgabe/Prüfung beim Lehrer oder Meister bestanden (liefert der Aufruf)
}

export type SkillEntry = {
	skillId: string,
	unlockRank: number, -- Klassenrang, ab dem der Skill frei ist
}

export type EntryView = {
	id: string,
	rarity: string,
	rank: number, -- 0 bei Aneignung
	kp: number,
	kpToNext: number?, -- nil bei Meisterschaft oder Aneignung
	acquiring: boolean,
	share: number, -- Aneignung 0..1 (1 = voll gelernt)
	skills: { SkillEntry }, -- Klassen-Skills in Datenreihenfolge mit Freischalt-Rang (T-0045)
}

-- Was der Client sieht (Antwort von GetClasses, Inhalt von ClassesChanged).
export type View = {
	main: string?,
	sub: string?,
	classes: { EntryView }, -- seltenste zuerst, dann nach Id
	recipes: { [string]: boolean },
	lastEpicCombineAt: number?,
}

local ClassState = {}

local EPSILON = 1e-9

local function isFinite(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

local function isWhole(value: any): boolean
	return isFinite(value) and value % 1 == 0
end

-- Leere Sammlung (Profil ohne Charakter).
function ClassState.newState(): State
	return {
		owned = {},
		recipes = {},
		training = { day = 0, learned = {}, taught = 0 },
	}
end

-- Tiefe Kopie (State enthält nur Tabellen, Zahlen und Texte).
function ClassState.copy(state: State): State
	local owned: { [string]: Entry } = {}
	for id, entry in state.owned do
		local acquiring: Acquiring? = nil
		if entry.acquiring then
			acquiring = {
				transfer = entry.acquiring.transfer,
				earnedKp = entry.acquiring.earnedKp,
			}
		end
		owned[id] = { kp = entry.kp, acquiring = acquiring }
	end
	return {
		owned = owned,
		main = state.main,
		sub = state.sub,
		recipes = table.clone(state.recipes),
		lastEpicCombineAt = state.lastEpicCombineAt,
		training = {
			day = state.training.day,
			learned = table.clone(state.training.learned),
			taught = state.training.taught,
			lastEpicTaughtAt = state.training.lastEpicTaughtAt,
		},
	}
end

-- Sammlung mit der Startklasse (voll gelernt, Rang 1, Hauptklasse). Fehler: "unknownClass", "notStarter".
function ClassState.withStarter(
	catalog: ClassCatalog.Config,
	state: State,
	classId: any
): (State?, string?)
	local info = if type(classId) == "string" then catalog.classes[classId] else nil
	if info == nil then
		return nil, "unknownClass"
	end
	if info.kind ~= "base" then
		return nil, "notStarter"
	end
	local updated = ClassState.copy(state)
	if updated.owned[info.id] == nil then
		updated.owned[info.id] = { kp = 0 }
	end
	if updated.main == nil then
		updated.main = info.id
	end
	return updated, nil
end

function ClassState.isOwned(state: State, classId: any): boolean
	return type(classId) == "string" and state.owned[classId] ~= nil
end

-- Voll gelernt (nicht in Aneignung).
function ClassState.isLearned(state: State, classId: any): boolean
	local entry = if type(classId) == "string" then state.owned[classId] else nil
	return entry ~= nil and entry.acquiring == nil
end

-- Klassenrang 1 bis Meisterschaft; 0, wenn die Klasse fehlt oder noch in Aneignung ist.
function ClassState.rankOf(catalog: ClassCatalog.Config, state: State, classId: any): number
	if not ClassState.isLearned(state, classId) then
		return 0
	end
	local id = classId :: string
	return ClassCatalog.rankForKp(catalog, id, state.owned[id].kp)
end

-- Aneignung in Anteilen 0..1 (1 = voll gelernt; 0 bei unbekannter oder fehlender Klasse).
function ClassState.share(catalog: ClassCatalog.Config, state: State, classId: any): number
	local entry = if type(classId) == "string" then state.owned[classId] else nil
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	if entry == nil or rarity == nil then
		return 0
	end
	local acquiring = entry.acquiring
	if acquiring == nil then
		return 1
	end
	local need = rarity.acquisitionNeedKp or math.huge
	return math.min(1, acquiring.transfer + acquiring.earnedKp / need)
end

-- Klassenpunkte bis zum nächsten Rang; nil bei Meisterschaft oder Aneignung.
function ClassState.kpToNext(catalog: ClassCatalog.Config, state: State, classId: string): number?
	local rank = ClassState.rankOf(catalog, state, classId)
	if rank < 1 or rank >= catalog.maxRank then
		return nil
	end
	return ClassCatalog.kpForRank(catalog, classId, rank + 1) - state.owned[classId].kp
end

-- Prüft einen gespeicherten Stand auf Gültigkeit. Rückgabe: Fehlermeldung oder nil. Der Aufrufer ändert
-- bei einem Fehler nichts am Datensatz.
function ClassState.validate(catalog: ClassCatalog.Config, state: any): string?
	if type(state) ~= "table" then
		return "classes ist keine Tabelle"
	end
	if type(state.owned) ~= "table" or type(state.recipes) ~= "table" then
		return "owned oder recipes fehlt"
	end
	local legendaryCount = 0
	for id, entry in state.owned do
		local info = if type(id) == "string" then catalog.classes[id] else nil
		if info == nil then
			return "unbekannte Klasse: " .. tostring(id)
		end
		if type(entry) ~= "table" or not isFinite(entry.kp) or entry.kp < 0 then
			return "ungültige Klassenpunkte bei " .. id
		end
		if entry.kp > ClassCatalog.masteryKp(catalog, id) + EPSILON then
			return "Klassenpunkte über der Meisterschaft bei " .. id
		end
		if info.rarity == "legendary" then
			legendaryCount += 1
		end
		if entry.acquiring ~= nil then
			local acquiring = entry.acquiring
			local rarity = catalog.rarities[info.rarity]
			if type(acquiring) ~= "table" or rarity.acquisitionNeedKp == nil or entry.kp ~= 0 then
				return "ungültige Aneignung bei " .. id
			end
			if
				not isFinite(acquiring.transfer)
				or acquiring.transfer < 0
				or acquiring.transfer > 1
				or not isFinite(acquiring.earnedKp)
				or acquiring.earnedKp < 0
			then
				return "ungültige Aneignungswerte bei " .. id
			end
			if
				acquiring.transfer + acquiring.earnedKp / rarity.acquisitionNeedKp
				>= 1 + EPSILON
			then
				return "Aneignung über 100 % bei " .. id
			end
		end
	end
	if legendaryCount > catalog.legendary.maxPerPlayer then
		return "mehr legendäre Klassen als erlaubt"
	end
	if state.main ~= nil and (type(state.main) ~= "string" or state.owned[state.main] == nil) then
		return "Hauptklasse nicht in der Sammlung"
	end
	if state.sub ~= nil then
		if type(state.sub) ~= "string" or state.owned[state.sub] == nil then
			return "Nebenklasse nicht in der Sammlung"
		end
		if state.main == nil or state.sub == state.main then
			return "Nebenklasse ohne Hauptklasse oder gleich der Hauptklasse"
		end
	end
	for id, known in state.recipes do
		if type(id) ~= "string" or catalog.recipes[id] == nil or known ~= true then
			return "unbekanntes Rezept: " .. tostring(id)
		end
	end
	if state.lastEpicCombineAt ~= nil and not isFinite(state.lastEpicCombineAt) then
		return "lastEpicCombineAt ungültig"
	end
	local training = state.training
	if
		type(training) ~= "table"
		or not isWhole(training.day)
		or training.day < 0
		or type(training.learned) ~= "table"
		or not isWhole(training.taught)
		or training.taught < 0
		or (training.lastEpicTaughtAt ~= nil and not isFinite(training.lastEpicTaughtAt))
	then
		return "training ungültig"
	end
	for id, flag in training.learned do
		if type(id) ~= "string" or catalog.classes[id] == nil or flag ~= true then
			return "training.learned ungültig"
		end
	end
	return nil
end

-- Klassenpunkte einer Quelle. source: "kill" (levelDifference = Gegnerstufe − Spielerstufe), "task", "boss".
-- Kills außerhalb des Stufenfensters bringen nichts.
function ClassState.kpFor(
	catalog: ClassCatalog.Config,
	source: string,
	levelDifference: number?
): number
	local kp = catalog.kp
	if source == "kill" then
		local difference = levelDifference or 0
		return if math.abs(difference) <= kp.killLevelWindow then kp.perKill else 0
	elseif source == "task" then
		return kp.perTask
	elseif source == "boss" then
		return kp.perBoss
	end
	return 0
end

-- Schreibt Klassenpunkte einer Klasse gut. Voll gelernte Klassen steigen im Rang (höchstens bis zur
-- Meisterschaft); Klassen in Aneignung füllen den Anteil, bei 100 % wird der Rest zu Klassenpunkten.
-- Fehler: (nil, "notOwned" | "invalid").
function ClassState.addKp(
	catalog: ClassCatalog.Config,
	state: State,
	classId: any,
	amount: any
): (State?, Progress?, string?)
	if not isFinite(amount) or amount < 0 then
		return nil, nil, "invalid"
	end
	local entry = if type(classId) == "string" then state.owned[classId] else nil
	if entry == nil then
		return nil, nil, "notOwned"
	end
	local id = classId :: string
	local rarity = catalog.rarities[catalog.classes[id].rarity]
	local updated = ClassState.copy(state)
	local rankBefore = ClassState.rankOf(catalog, state, id)
	local completed = false
	local acquiring = entry.acquiring
	if acquiring ~= nil and rarity.acquisitionNeedKp ~= nil then
		local need = rarity.acquisitionNeedKp
		local earned = acquiring.earnedKp + amount
		local share = acquiring.transfer + earned / need
		if share >= 1 - EPSILON then
			completed = true
			local excess = math.max(0, (share - 1) * need)
			updated.owned[id] = { kp = math.min(excess, ClassCatalog.masteryKp(catalog, id)) }
		else
			updated.owned[id] = {
				kp = 0,
				acquiring = { transfer = acquiring.transfer, earnedKp = earned },
			}
		end
	else
		updated.owned[id] =
			{ kp = math.min(entry.kp + amount, ClassCatalog.masteryKp(catalog, id)) }
	end
	local rankAfter = ClassState.rankOf(catalog, updated, id)
	return updated,
		{
			classId = id,
			rankBefore = rankBefore,
			rankAfter = rankAfter,
			kp = updated.owned[id].kp,
			completed = completed,
		},
		nil
end

-- Verteilt Klassenpunkte auf Haupt- und Nebenklasse (Nebenklasse mit subClass.kpFactor, hier 50 %).
function ClassState.grantActive(
	catalog: ClassCatalog.Config,
	state: State,
	amount: any
): (State?, { Progress }?, string?)
	if not isFinite(amount) or amount < 0 then
		return nil, nil, "invalid"
	end
	local current = state
	local progress: { Progress } = {}
	local main = state.main
	local sub = state.sub
	if main ~= nil and amount > 0 then
		local updated, result = ClassState.addKp(catalog, current, main, amount)
		if updated and result then
			current = updated
			table.insert(progress, result)
		end
	end
	if sub ~= nil and amount > 0 then
		local updated, result =
			ClassState.addKp(catalog, current, sub, amount * catalog.sub.kpFactor)
		if updated and result then
			current = updated
			table.insert(progress, result)
		end
	end
	return current, progress, nil
end

-- Setzt Haupt- und Nebenklasse (sub nil oder "" = keine). Beide müssen in der Sammlung sein (auch in
-- Aneignung), nicht dieselbe. Ort und Kampfzustand prüft der Server. Codes: "invalid", "notOwned", "sameClass".
function ClassState.setActive(
	catalog: ClassCatalog.Config,
	state: State,
	main: any,
	sub: any
): (State?, string?)
	if type(main) ~= "string" or (sub ~= nil and type(sub) ~= "string") then
		return nil, "invalid"
	end
	if
		catalog.classes[main] == nil or (sub ~= nil and sub ~= "" and catalog.classes[sub] == nil)
	then
		return nil, "unknownClass"
	end
	if state.owned[main] == nil or (sub ~= nil and sub ~= "" and state.owned[sub] == nil) then
		return nil, "notOwned"
	end
	if sub == main then
		return nil, "sameClass"
	end
	local updated = ClassState.copy(state)
	updated.main = main
	updated.sub = if sub == nil or sub == "" then nil else sub
	return updated, nil
end

-- Attributbonus der Hauptklasse nach Seltenheit, im Verhältnis main : secondary (2 : 1), Hauptanteil
-- gerundet, Rest auf das Zweitattribut (Summe bleibt der Bonus). Leer bei Bonus 0.
function ClassState.attributeBonus(
	catalog: ClassCatalog.Config,
	classId: any,
	primary: string,
	secondary: string
): { [string]: number }
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	local result: { [string]: number } = {}
	if rarity == nil or rarity.attributeBonus <= 0 then
		return result
	end
	local split = catalog.split
	local mainPart =
		math.floor(rarity.attributeBonus * split.main / (split.main + split.secondary) + 0.5)
	result[primary] = mainPart
	result[secondary] = (result[secondary] or 0) + (rarity.attributeBonus - mainPart)
	if result[primary] == 0 then
		result[primary] = nil
	end
	if result[secondary] == 0 then
		result[secondary] = nil
	end
	return result
end

-- Klassen-Skills, die der Charakter nutzen darf: [skillId] = "main" (Hauptklasse) oder "sub" (nur
-- Nebenklasse). Nur voll gelernte Klassen zählen; ein Skill ist ab seinem Freischalt-Rang frei.
function ClassState.unlockedSkills(catalog: ClassCatalog.Config, state: State): { [string]: string }
	local result: { [string]: string } = {}
	local function add(classId: string?, role: string)
		if classId == nil then
			return
		end
		local rank = ClassState.rankOf(catalog, state, classId)
		if rank < 1 then
			return
		end
		for skillId, required in catalog.classes[classId].unlockRank do
			if rank >= required and result[skillId] == nil then
				result[skillId] = role
			end
		end
	end
	add(state.main, "main")
	add(state.sub, "sub")
	return result
end

-- Anteil der Passivwirkungen: Hauptklasse 1, Nebenklasse subClass.passiveFactor (Halbelf-Bonus ist ein
-- Rassenmerkmal und kommt vom Aufrufer).
function ClassState.passiveFactor(catalog: ClassCatalog.Config, role: string): number
	return if role == "main" then 1 else catalog.sub.passiveFactor
end

-- Tageszähler für die Weitergabe: gilt der Zähler nicht für `today`, beginnt er neu (lastEpicTaughtAt bleibt).
function ClassState.trainingFor(state: State, today: number): Training
	local training = state.training
	if training.day == today then
		return {
			day = training.day,
			learned = table.clone(training.learned),
			taught = training.taught,
			lastEpicTaughtAt = training.lastEpicTaughtAt,
		}
	end
	return { day = today, learned = {}, taught = 0, lastEpicTaughtAt = training.lastEpicTaughtAt }
end

-- Prüft, ob eine Klasse beim Lehrer (gewöhnlich) oder auf dem Klassenpfad (ungewöhnlich, selten) gelernt
-- werden darf. Rückgabe: (ok, Code, Goldkosten). Codes: "ok", "unknownClass", "alreadyKnown",
-- "legendary" (nur über Meilenstein), "needsRecipe" (Kombinationsklassen nur per Rezept), "tooLowLevel",
-- "taskMissing", "needsBase" (Grundklasse zu niedrig), "needsPrevious" (Vorstufe zu niedrig), "noGold".
function ClassState.checkLearn(
	catalog: ClassCatalog.Config,
	state: State,
	classId: any,
	context: LearnContext
): (boolean, string, number)
	local info = if type(classId) == "string" then catalog.classes[classId] else nil
	if info == nil then
		return false, "unknownClass", 0
	end
	if state.owned[info.id] ~= nil then
		return false, "alreadyKnown", 0
	end
	if info.kind == "legendary" then
		return false, "legendary", 0
	end
	if info.kind == "combination" then
		return false, "needsRecipe", 0
	end
	local rarity = catalog.rarities[info.rarity]
	if info.kind == "base" then
		if context.level < catalog.teacher.minLevel then
			return false, "tooLowLevel", 0
		end
		if context.taskDone ~= true then
			return false, "taskMissing", 0
		end
		if context.gold < catalog.teacher.gold then
			return false, "noGold", 0
		end
		return true, "ok", catalog.teacher.gold
	end
	-- Pfadklasse
	if context.level < (rarity.minLevelToLearn or 1) then
		return false, "tooLowLevel", 0
	end
	local base = info.pathBase :: string
	if info.pathPrevious ~= nil then
		if ClassState.rankOf(catalog, state, info.pathPrevious) < catalog.pathPreviousRank then
			return false, "needsPrevious", 0
		end
	elseif ClassState.rankOf(catalog, state, base) < catalog.pathBaseRank then
		return false, "needsBase", 0
	end
	if context.taskDone ~= true then
		return false, "taskMissing", 0
	end
	return true, "ok", 0
end

-- Lernt die Klasse (nach checkLearn): voll gelernt, Rang 1. Rückgabe: (neuer Stand, Gold) oder (nil, Code).
function ClassState.learn(
	catalog: ClassCatalog.Config,
	state: State,
	classId: any,
	context: LearnContext
): (State?, number, string?)
	local ok, code, gold = ClassState.checkLearn(catalog, state, classId, context)
	if not ok then
		return nil, 0, code
	end
	local updated = ClassState.copy(state)
	updated.owned[classId :: string] = { kp = 0 }
	if updated.main == nil then
		updated.main = classId :: string
	end
	return updated, gold, nil
end

-- Schaltet ein Rezept frei (Hinweis, Buch, Ordenshalle). Fehler: "unknownRecipe".
function ClassState.learnRecipe(
	catalog: ClassCatalog.Config,
	state: State,
	recipeId: any
): (State?, string?)
	if type(recipeId) ~= "string" or catalog.recipes[recipeId] == nil then
		return nil, "unknownRecipe"
	end
	local updated = ClassState.copy(state)
	updated.recipes[recipeId] = true
	return updated, nil
end

-- Ansicht für den Client: Sammlung mit Rang, Fortschritt und Aneignung.
function ClassState.describe(catalog: ClassCatalog.Config, state: State): View
	local list: { EntryView } = {}
	for id, entry in state.owned do
		local info = catalog.classes[id]
		local skills: { SkillEntry } = {}
		for _, skillId in info.skills do
			table.insert(skills, { skillId = skillId, unlockRank = info.unlockRank[skillId] })
		end
		table.insert(list, {
			skills = skills,
			id = id,
			rarity = info.rarity,
			rank = ClassState.rankOf(catalog, state, id),
			kp = entry.kp,
			kpToNext = ClassState.kpToNext(catalog, state, id),
			acquiring = entry.acquiring ~= nil,
			share = ClassState.share(catalog, state, id),
		})
	end
	table.sort(list, function(a: EntryView, b: EntryView): boolean
		local orderA = catalog.rarities[a.rarity].order
		local orderB = catalog.rarities[b.rarity].order
		if orderA ~= orderB then
			return orderA > orderB
		end
		return a.id < b.id
	end)
	return {
		main = state.main,
		sub = state.sub,
		classes = list,
		recipes = table.clone(state.recipes),
		lastEpicCombineAt = state.lastEpicCombineAt,
	}
end

return ClassState

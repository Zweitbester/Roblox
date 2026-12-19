--!strict
-- ClassTransfer: Klassen per Buch oder Training weitergeben (T-0028, classes.md „Weitergabe“). Der Schüler
-- lernt teilweise (Aneignung in %): Buch und Training zusammen höchstens bis zur Obergrenze der Seltenheit
-- (gewöhnlich bis selten 60 %, episch 50 %), den Rest erspielt er selbst (ClassState.addKp). Nachtrainieren
-- erhöht den Anteil an späteren Tagen. Rein: Tagesnummer und Zeit kommen als Argument; Nähe und
-- Aktivität misst der Server. Tests: tests/ClassTransfer.spec.luau.

local ClassCatalog = require(script.Parent.ClassCatalog)
local ClassState = require(script.Parent.ClassState)

local SECONDS_PER_DAY = 86400
local ROUNDING_EPSILON = 1e-9

export type TrainingContext = {
	studentLevel: number,
	today: number, -- Tagesnummer (UTC), wie ClassState.Training.day
	now: number, -- Unix-Sekunden
}

export type TrainingResult = {
	gain: number, -- Anteil, der gutgeschrieben wurde (0..1), schon auf die Obergrenze gekürzt
	share: number, -- Aneignung danach (0..1)
	completed: boolean, -- 100 % erreicht
}

local ClassTransfer = {}

-- Obergrenze für Buch + Training einer Klasse (z. B. 0,6; episch 0,5). nil, wenn die Klasse nicht
-- weitergegeben werden kann (unbekannt, legendär).
function ClassTransfer.cap(catalog: ClassCatalog.Config, classId: any): number?
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	if rarity == nil or not rarity.transferable then
		return nil
	end
	return rarity.acquisitionCap
end

-- Start-Lernanteil per Buch: Buchqualität × Seltenheitsfaktor der Klasse, auf ganze Prozent gerundet (ab 0,5
-- auf). Das ist der Wert der Tabelle in classes.md; die Obergrenze (cap) wird beim Lesen angewendet.
-- Codes: "unknownClass", "notTransferable", "trainingOnly" (episch), "bookNotAllowed", "unknownQuality".
function ClassTransfer.bookShare(
	catalog: ClassCatalog.Config,
	classId: any,
	quality: any
): (number?, string?)
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	if rarity == nil then
		return nil, "unknownClass"
	end
	if not rarity.transferable then
		return nil, "notTransferable"
	end
	if rarity.trainingOnly then
		return nil, "trainingOnly"
	end
	if not catalog.books.allowedRarities[rarity.id] or rarity.learnRarityFactor == nil then
		return nil, "bookNotAllowed"
	end
	local share = if type(quality) == "string" then catalog.books.qualityShare[quality] else nil
	if share == nil then
		return nil, "unknownQuality"
	end
	return math.floor(share * rarity.learnRarityFactor * 100 + 0.5 + ROUNDING_EPSILON) / 100, nil
end

-- Liest ein Klassenbuch: die Klasse kommt als „in Aneignung“ in die Sammlung. Das Buch wird nur vom
-- Aufrufer verbraucht, wenn das Ergebnis kein Fehler ist. Rückgabe: (neuer Stand, Anteil nach dem Lesen)
-- oder (nil, Code). Codes: wie bookShare, dazu "alreadyKnown" (auch bei Aneignung), "tooLowLevel".
function ClassTransfer.readBook(
	catalog: ClassCatalog.Config,
	state: ClassState.State,
	classId: any,
	quality: any,
	level: number
): (ClassState.State?, number?, string?)
	local share, err = ClassTransfer.bookShare(catalog, classId, quality)
	if share == nil then
		return nil, nil, err
	end
	local id = classId :: string
	if state.owned[id] ~= nil then
		return nil, nil, "alreadyKnown"
	end
	local rarity = catalog.rarities[catalog.classes[id].rarity]
	if level < (rarity.minLevelToLearn or 1) then
		return nil, nil, "tooLowLevel"
	end
	local transfer = math.min(share, rarity.acquisitionCap or 1)
	local updated = ClassState.copy(state)
	updated.owned[id] = { kp = 0, acquiring = { transfer = transfer, earnedKp = 0 } }
	return updated, transfer, nil
end

-- Anteil einer Trainingssitzung nach gemeinsamer aktiver Zeit: gewöhnlich bis selten sharePerSession ×
-- Seltenheitsfaktor, episch fester Anteil; ab halfEffectFromMinutes die Hälfte, ab sessionMinutes voll,
-- darunter 0.
function ClassTransfer.sessionGain(
	catalog: ClassCatalog.Config,
	classId: any,
	minutes: number
): number
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	if rarity == nil or not rarity.transferable then
		return 0
	end
	local full = rarity.trainingSharePerSession
	if full == nil then
		if rarity.learnRarityFactor == nil then
			return 0
		end
		full = catalog.training.sharePerSession * rarity.learnRarityFactor
	end
	if minutes >= catalog.training.sessionMinutes then
		return full
	elseif minutes >= catalog.training.halfEffectFromMinutes then
		return full / 2
	end
	return 0
end

-- Prüft, ob der Lehrer die Klasse an den Schüler weitergeben darf. Rückgabe: (ok, Code). Codes: "ok",
-- "unknownClass", "notTransferable" (legendär), "teacherNotMaster" (Lehrer braucht Meisterschaft, voll gelernt),
-- "tooLowLevel", "alreadyKnown" (Schüler hat die Klasse voll), "needsInputRank" (episch: Eingangsklasse auf
-- Rang 10), "studentLimit" (Schüler heute schon geübt), "teacherLimit" (Lehrer heute schon 3 Schüler),
-- "epicTeacherLimit" (Lehrer gab in den letzten 7 Tagen schon eine epische Sitzung), "capReached".
function ClassTransfer.checkTraining(
	catalog: ClassCatalog.Config,
	teacher: ClassState.State,
	student: ClassState.State,
	classId: any,
	context: TrainingContext
): (boolean, string)
	local rarity = ClassCatalog.rarityOf(catalog, classId)
	if rarity == nil then
		return false, "unknownClass"
	end
	if not rarity.transferable then
		return false, "notTransferable"
	end
	local id = classId :: string
	if ClassState.rankOf(catalog, teacher, id) < catalog.maxRank then
		return false, "teacherNotMaster"
	end
	if context.studentLevel < (rarity.minLevelToLearn or 1) then
		return false, "tooLowLevel"
	end
	if ClassState.isLearned(student, id) then
		return false, "alreadyKnown"
	end
	if rarity.trainingOnly then
		-- Episch: Schüler braucht eine Eingangsklasse (laut Rezept) auf Rang 10.
		local qualified = false
		for _, recipe in catalog.recipes do
			if recipe.result == id then
				for _, input in recipe.inputs do
					if
						ClassState.rankOf(catalog, student, input)
						>= catalog.training.studentNeedsInputClassRank
					then
						qualified = true
					end
				end
			end
		end
		if not qualified then
			return false, "needsInputRank"
		end
	end
	local studentTraining = ClassState.trainingFor(student, context.today)
	if studentTraining.learned[id] then
		return false, "studentLimit"
	end
	local teacherTraining = ClassState.trainingFor(teacher, context.today)
	if teacherTraining.taught >= catalog.training.teacherMaxStudentsPerDay then
		return false, "teacherLimit"
	end
	if rarity.trainingOnly and teacher.training.lastEpicTaughtAt ~= nil then
		local readyAt = teacher.training.lastEpicTaughtAt
			+ catalog.training.epicTeacherDays * SECONDS_PER_DAY
		if context.now < readyAt then
			return false, "epicTeacherLimit"
		end
	end
	local entry = student.owned[id]
	local transfer = if entry and entry.acquiring then entry.acquiring.transfer else 0
	if transfer >= (rarity.acquisitionCap or 1) - ROUNDING_EPSILON then
		return false, "capReached"
	end
	return true, "ok"
end

-- Wertet eine Trainingssitzung nach `minutes` gemeinsamer aktiver Zeit. Rückgabe: (Lehrer, Schüler, Ergebnis)
-- oder (nil, nil, nil, Code); zusätzlich zu den Codes von checkTraining "tooShort" (unter der halben
-- Wirkung zählt die Sitzung nicht, kein Tageskontingent wird verbraucht).
function ClassTransfer.applyTraining(
	catalog: ClassCatalog.Config,
	teacher: ClassState.State,
	student: ClassState.State,
	classId: any,
	minutes: number,
	context: TrainingContext
): (
	ClassState.State?,
	ClassState.State?,
	TrainingResult?,
	string?
)
	local ok, code = ClassTransfer.checkTraining(catalog, teacher, student, classId, context)
	if not ok then
		return nil, nil, nil, code
	end
	local id = classId :: string
	local rarity = catalog.rarities[catalog.classes[id].rarity]
	local gain = ClassTransfer.sessionGain(catalog, id, minutes)
	if gain <= 0 then
		return nil, nil, nil, "tooShort"
	end

	local newStudent = ClassState.copy(student)
	local entry = newStudent.owned[id]
	local cap = rarity.acquisitionCap or 1
	local before = if entry and entry.acquiring then entry.acquiring.transfer else 0
	local transfer = math.min(cap, before + gain)
	local earned = if entry and entry.acquiring then entry.acquiring.earnedKp else 0
	newStudent.owned[id] = { kp = 0, acquiring = { transfer = transfer, earnedKp = earned } }
	local trainingStudent = ClassState.trainingFor(newStudent, context.today)
	trainingStudent.learned[id] = true
	newStudent.training = trainingStudent
	-- Erreicht transfer + erspielter Anteil 100 %, wird die Klasse voll gelernt.
	local settled = ClassState.addKp(catalog, newStudent, id, 0)
	if settled then
		newStudent = settled
	end

	local newTeacher = ClassState.copy(teacher)
	local trainingTeacher = ClassState.trainingFor(newTeacher, context.today)
	trainingTeacher.taught += 1
	if rarity.trainingOnly then
		trainingTeacher.lastEpicTaughtAt = context.now
	end
	newTeacher.training = trainingTeacher

	return newTeacher,
		newStudent,
		{
			gain = transfer - before,
			share = ClassState.share(catalog, newStudent, id),
			completed = ClassState.isLearned(newStudent, id),
		},
		nil
end

return ClassTransfer

--!strict
-- Tests für ReplicatedStorage.Shared.ClassTransfer (T-0028): Weitergabe per Buch und Training, Teil-
-- Erlernen nach Qualität, Obergrenze, Nachtrainieren an späteren Tagen. Regeln: classes.md „Weitergabe“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local ClassTransfer = require(ReplicatedStorage.Shared.ClassTransfer)
local Expect = require(script.Parent.Expect)

local SECONDS_PER_DAY = 86400
local NOW = 10000000
local TODAY = 100
local TOLERANCE = 1e-9

local tests: { [string]: () -> () } = {}

local function catalog(): ClassCatalog.Config
	return ClassTestData.catalog()
end

local function context(level: number, today: number?): ClassTransfer.TrainingContext
	return { studentLevel = level, today = today or TODAY, now = NOW }
end

tests["cap: gewöhnlich bis selten 60 %, episch 50 %, legendär und unbekannt nicht weitergebbar"] = function()
	local c = catalog()
	Expect.equal(ClassTransfer.cap(c, "krieger"), 0.6, "gewöhnlich")
	Expect.equal(ClassTransfer.cap(c, "waechter"), 0.6, "ungewöhnlich")
	Expect.equal(ClassTransfer.cap(c, "ritter"), 0.6, "selten")
	Expect.equal(ClassTransfer.cap(c, "templer"), 0.5, "episch")
	Expect.isNil(ClassTransfer.cap(c, "weltenwanderer"), "legendär")
	Expect.isNil(ClassTransfer.cap(c, "gibtEsNicht"), "unbekannt")
	Expect.isNil(ClassTransfer.cap(c, 5), "keine Klassen-Id")
end

tests["bookShare: stimmt für alle Seltenheiten und Qualitäten mit der Tabelle aus classes.json überein"] = function()
	local c = catalog()
	local raw = ClassTestData.raw()
	local table_ = raw.classes.books.startShareTable
	local samples = { common = "krieger", uncommon = "waechter", rare = "ritter" }
	local checked = 0
	for rarity, classId in samples do
		for quality, expected in table_[rarity] do
			local share, code = ClassTransfer.bookShare(c, classId, quality)
			assert(share, string.format("%s/%s: %s", rarity, quality, tostring(code)))
			Expect.near(share, expected, TOLERANCE, rarity .. "/" .. quality)
			checked += 1
		end
	end
	Expect.equal(checked, 15, "3 Seltenheiten × 5 Qualitäten")
end

tests["bookShare: Fehlercodes"] = function()
	local c = catalog()
	local _, unknown = ClassTransfer.bookShare(c, "gibtEsNicht", "rare")
	Expect.equal(unknown, "unknownClass", "unbekannte Klasse")
	local _, epic = ClassTransfer.bookShare(c, "templer", "rare")
	Expect.equal(epic, "trainingOnly", "episch nur per Training")
	local _, legendary = ClassTransfer.bookShare(c, "weltenwanderer", "rare")
	Expect.equal(legendary, "notTransferable", "legendär")
	local _, quality = ClassTransfer.bookShare(c, "krieger", "mythisch")
	Expect.equal(quality, "unknownQuality", "unbekannte Qualität")
	local _, number = ClassTransfer.bookShare(c, "krieger", 3)
	Expect.equal(number, "unknownQuality", "Qualität keine Zeichenkette")
end

tests["readBook: Klasse kommt in Aneignung mit dem Buchanteil, Eingabe bleibt unverändert"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger" })
	local updated, share, code = ClassTransfer.readBook(c, state, "ritter", "rare", 30)
	assert(updated and share, tostring(code))
	Expect.near(share, 0.35, TOLERANCE, "Anteil")
	local entry = updated.owned.ritter
	Expect.equal(entry.kp, 0, "keine Klassenpunkte")
	Expect.near(entry.acquiring and entry.acquiring.transfer or -1, 0.35, TOLERANCE, "Aneignung")
	Expect.equal(entry.acquiring and entry.acquiring.earnedKp, 0, "nichts erspielt")
	Expect.equal(ClassState.rankOf(c, updated, "ritter"), 0, "noch nicht nutzbar")
	Expect.isNil(state.owned.ritter, "Eingabe unverändert")
	Expect.isNil(ClassState.validate(c, updated), "gültiger Stand")
end

tests["readBook: Buch und Training zusammen höchstens bis zur Obergrenze (60 %)"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "magier" })
	local share = ClassTransfer.bookShare(c, "krieger", "legendary")
	Expect.near(share or 0, 0.8, TOLERANCE, "Tabellenwert 80 %")
	local updated, applied = ClassTransfer.readBook(c, state, "krieger", "legendary", 5)
	assert(updated and applied, "sollte gehen")
	Expect.near(applied, 0.6, TOLERANCE, "gekürzt auf 60 %")
	Expect.near(
		updated.owned.krieger.acquiring and updated.owned.krieger.acquiring.transfer or -1,
		0.6,
		TOLERANCE,
		"gespeichert"
	)
end

tests["readBook: Fehlerfälle (Stufe, schon bekannt, auch in Aneignung)"] = function()
	local c = catalog()
	local state = ClassTestData.owning(c, { "krieger" })
	local _, _, lowLevel = ClassTransfer.readBook(c, state, "ritter", "rare", 29)
	Expect.equal(lowLevel, "tooLowLevel", "Stufe 29 für seltene Klasse")
	local _, _, known = ClassTransfer.readBook(c, state, "krieger", "common", 50)
	Expect.equal(known, "alreadyKnown", "voll gelernt")
	state.owned.ritter = { kp = 0, acquiring = { transfer = 0.2, earnedKp = 0 } }
	local _, _, partial = ClassTransfer.readBook(c, state, "ritter", "rare", 50)
	Expect.equal(partial, "alreadyKnown", "in Aneignung")
	local _, _, epic = ClassTransfer.readBook(c, state, "templer", "rare", 80)
	Expect.equal(epic, "trainingOnly", "episch")
	local updated, share, code = ClassTransfer.readBook(c, state, "gibtEsNicht", "rare", 50)
	Expect.isNil(updated, "unbekannte Klasse")
	Expect.isNil(share, "kein Anteil")
	Expect.equal(code, "unknownClass", "Code")
end

tests["sessionGain: voller Anteil ab 10 Minuten, halber ab 5, darunter nichts"] = function()
	local c = catalog()
	local expected = { krieger = 0.1, waechter = 0.085, ritter = 0.07, templer = 0.05 }
	for classId, full in expected do
		Expect.near(
			ClassTransfer.sessionGain(c, classId, 10),
			full,
			TOLERANCE,
			classId .. " 10 min"
		)
		Expect.near(
			ClassTransfer.sessionGain(c, classId, 60),
			full,
			TOLERANCE,
			classId .. " länger"
		)
		Expect.near(
			ClassTransfer.sessionGain(c, classId, 9.99),
			full / 2,
			TOLERANCE,
			classId .. " 9,99 min"
		)
		Expect.near(
			ClassTransfer.sessionGain(c, classId, 5),
			full / 2,
			TOLERANCE,
			classId .. " 5 min"
		)
		Expect.equal(ClassTransfer.sessionGain(c, classId, 4.99), 0, classId .. " 4,99 min")
		Expect.equal(ClassTransfer.sessionGain(c, classId, 0), 0, classId .. " 0 min")
	end
	Expect.equal(ClassTransfer.sessionGain(c, "weltenwanderer", 10), 0, "legendär")
	Expect.equal(ClassTransfer.sessionGain(c, "gibtEsNicht", 10), 0, "unbekannt")
end

tests["checkTraining: gewöhnliche Klasse, Erfolg und alle Fehlercodes"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	local ok, code = ClassTransfer.checkTraining(c, teacher, student, "krieger", context(5))
	Expect.truthy(ok, "Erfolg")
	Expect.equal(code, "ok", "Code")

	local function codeFor(
		t: ClassState.State,
		s: ClassState.State,
		classId: any,
		level: number
	): string
		local _, result = ClassTransfer.checkTraining(c, t, s, classId, context(level))
		return result
	end
	Expect.equal(codeFor(teacher, student, "gibtEsNicht", 5), "unknownClass", "unbekannt")
	Expect.equal(codeFor(teacher, student, "weltenwanderer", 5), "notTransferable", "legendär")
	Expect.equal(
		codeFor(ClassTestData.owning(c, { "krieger" }), student, "krieger", 5),
		"teacherNotMaster",
		"Lehrer Rang 1"
	)
	Expect.equal(
		codeFor(ClassTestData.owning(c, { "magier" }), student, "krieger", 5),
		"teacherNotMaster",
		"Lehrer ohne Klasse"
	)
	Expect.equal(codeFor(teacher, student, "krieger", 4), "tooLowLevel", "Schüler Stufe 4")

	local knowing = ClassTestData.owning(c, { "krieger" })
	Expect.equal(
		codeFor(teacher, knowing, "krieger", 5),
		"alreadyKnown",
		"Schüler kann die Klasse schon"
	)

	local practised = ClassTestData.owning(c, { "magier" })
	practised.training = { day = TODAY, learned = { krieger = true }, taught = 0 }
	Expect.equal(
		codeFor(teacher, practised, "krieger", 5),
		"studentLimit",
		"Schüler heute schon geübt"
	)
	practised.training.day = TODAY - 1
	Expect.equal(codeFor(teacher, practised, "krieger", 5), "ok", "gestern geübt zählt nicht")

	local busy = ClassTestData.mastered(c, { "krieger" })
	busy.training = { day = TODAY, learned = {}, taught = 3 }
	Expect.equal(
		codeFor(busy, student, "krieger", 5),
		"teacherLimit",
		"Lehrer hat heute 3 Schüler"
	)
	busy.training.taught = 2
	Expect.equal(codeFor(busy, student, "krieger", 5), "ok", "2 Schüler: noch einer geht")

	local capped = ClassTestData.owning(c, { "magier" })
	capped.owned.krieger = { kp = 0, acquiring = { transfer = 0.6, earnedKp = 0 } }
	Expect.equal(codeFor(teacher, capped, "krieger", 5), "capReached", "60 % erreicht")
	capped.owned.krieger = { kp = 0, acquiring = { transfer = 0.5, earnedKp = 0 } }
	Expect.equal(codeFor(teacher, capped, "krieger", 5), "ok", "50 %: Nachtrainieren erlaubt")
end

tests["checkTraining: epische Klasse braucht eine Eingangsklasse auf Rang 10 und höchstens eine Sitzung je 7 Tage"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "templer" })
	local qualified = ClassTestData.mastered(c, { "ritter" })
	local unqualified = ClassTestData.mastered(c, { "krieger" })
	local rank9 = ClassTestData.mastered(c, { "ritter" })
	rank9.owned.ritter.kp = ClassCatalog.kpForRank(c, "ritter", 9)

	local function codeFor(t: ClassState.State, s: ClassState.State, level: number): string
		local _, code = ClassTransfer.checkTraining(c, t, s, "templer", context(level))
		return code
	end
	Expect.equal(
		codeFor(teacher, qualified, 60),
		"ok",
		"Eingangsklasse Ritter auf Rang 10, Stufe 60"
	)
	Expect.equal(codeFor(teacher, qualified, 59), "tooLowLevel", "Stufe 59")
	Expect.equal(codeFor(teacher, unqualified, 60), "needsInputRank", "keine Eingangsklasse")
	Expect.equal(codeFor(teacher, rank9, 60), "needsInputRank", "Eingangsklasse nur Rang 9")

	teacher.training =
		{ day = TODAY, learned = {}, taught = 0, lastEpicTaughtAt = NOW - 6 * SECONDS_PER_DAY }
	Expect.equal(codeFor(teacher, qualified, 60), "epicTeacherLimit", "vor 6 Tagen")
	teacher.training.lastEpicTaughtAt = NOW - 7 * SECONDS_PER_DAY
	Expect.equal(codeFor(teacher, qualified, 60), "ok", "genau 7 Tage her")
end

tests["applyTraining: Sitzung bringt den Anteil, verbraucht die Tageskontingente, Eingaben bleiben unverändert"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	local newTeacher, newStudent, result, code =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5))
	assert(newTeacher and newStudent and result, tostring(code))
	Expect.near(result.gain, 0.1, TOLERANCE, "Zuwachs")
	Expect.near(result.share, 0.1, TOLERANCE, "Anteil")
	Expect.equal(result.completed, false, "nicht fertig")
	local acquiring = newStudent.owned.krieger.acquiring
	Expect.near(acquiring and acquiring.transfer or -1, 0.1, TOLERANCE, "Aneignung")
	Expect.truthy(newStudent.training.learned.krieger, "Schüler heute geübt")
	Expect.equal(newStudent.training.day, TODAY, "Tag")
	Expect.equal(newTeacher.training.taught, 1, "Lehrer hat einen Schüler")
	Expect.isNil(newTeacher.training.lastEpicTaughtAt, "nicht episch")
	Expect.isNil(student.owned.krieger, "Schüler unverändert")
	Expect.equal(teacher.training.taught, 0, "Lehrer unverändert")
	Expect.isNil(ClassState.validate(c, newStudent), "Schüler gültig")
	Expect.isNil(ClassState.validate(c, newTeacher), "Lehrer gültig")

	local _, _, again, againCode =
		ClassTransfer.applyTraining(c, newTeacher, newStudent, "krieger", 10, context(5))
	Expect.isNil(again, "zweite Sitzung am selben Tag")
	Expect.equal(againCode, "studentLimit", "Code")
end

tests["Nachtrainieren: an späteren Tagen wächst der Anteil bis zur Obergrenze, danach capReached"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	local shares: { number } = {}
	for day = TODAY, TODAY + 5 do
		local newTeacher, newStudent, result =
			ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5, day))
		assert(newTeacher and newStudent and result, "Tag " .. day)
		teacher = newTeacher
		student = newStudent
		table.insert(shares, result.share)
	end
	Expect.equal(#shares, 6, "sechs Tage")
	Expect.near(shares[1], 0.1, TOLERANCE, "Tag 1")
	Expect.near(shares[2], 0.2, TOLERANCE, "Tag 2")
	Expect.near(shares[6], 0.6, TOLERANCE, "Tag 6 = Obergrenze")
	local _, _, blocked, code =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5, TODAY + 6))
	Expect.isNil(blocked, "über der Obergrenze")
	Expect.equal(code, "capReached", "Code")
end

tests["applyTraining: letzte Sitzung vor der Obergrenze wird gekürzt"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	student.owned.krieger = { kp = 0, acquiring = { transfer = 0.55, earnedKp = 0 } }
	local _, newStudent, result =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5))
	assert(newStudent and result, "sollte gehen")
	Expect.near(result.gain, 0.05, TOLERANCE, "nur der Rest bis 60 %")
	Expect.near(result.share, 0.6, TOLERANCE, "Anteil")
end

tests["applyTraining: halbe Wirkung ab 5 Minuten, kürzere Sitzungen zählen nicht und verbrauchen nichts"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	local _, half, halfResult =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 5, context(5))
	assert(half and halfResult, "5 Minuten")
	Expect.near(halfResult.gain, 0.05, TOLERANCE, "halber Zuwachs")
	local newTeacher, newStudent, result, code =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 4.9, context(5))
	Expect.isNil(newTeacher, "Lehrer")
	Expect.isNil(newStudent, "Schüler")
	Expect.isNil(result, "Ergebnis")
	Expect.equal(code, "tooShort", "Code")
	Expect.equal(teacher.training.taught, 0, "Kontingent unberührt")
end

tests["applyTraining: Fehlercodes von checkTraining werden durchgereicht"] = function()
	local c = catalog()
	local teacher = ClassTestData.owning(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	local _, _, result, code =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5))
	Expect.isNil(result, "kein Ergebnis")
	Expect.equal(code, "teacherNotMaster", "Code")
end

tests["applyTraining: erreicht Aneignung plus erspielter Anteil 100 %, wird die Klasse voll gelernt"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "krieger" })
	local student = ClassTestData.owning(c, { "magier" })
	-- 50 % Weitergabe + 270 / 600 = 45 % erspielt = 95 %; die Sitzung bringt 10 % → 105 %.
	student.owned.krieger = { kp = 0, acquiring = { transfer = 0.5, earnedKp = 270 } }
	Expect.isNil(ClassState.validate(c, student), "Ausgangsstand gültig")
	local _, newStudent, result =
		ClassTransfer.applyTraining(c, teacher, student, "krieger", 10, context(5))
	assert(newStudent and result, "sollte gehen")
	Expect.equal(result.completed, true, "voll gelernt")
	Expect.isNil(newStudent.owned.krieger.acquiring, "Aneignung beendet")
	Expect.near(newStudent.owned.krieger.kp, 30, 1e-6, "Überschuss 5 % von 600 = 30 Klassenpunkte")
	Expect.equal(ClassState.rankOf(c, newStudent, "krieger"), 1, "Rang 1")
	Expect.isNil(ClassState.validate(c, newStudent), "gültiger Stand")
end

tests["applyTraining: epische Sitzung bringt 5 % und sperrt den Lehrer für 7 Tage"] = function()
	local c = catalog()
	local teacher = ClassTestData.mastered(c, { "templer" })
	local first = ClassTestData.mastered(c, { "ritter" })
	local second = ClassTestData.mastered(c, { "priester" })
	local newTeacher, newStudent, result =
		ClassTransfer.applyTraining(c, teacher, first, "templer", 10, context(60))
	assert(newTeacher and newStudent and result, "sollte gehen")
	Expect.near(result.gain, 0.05, TOLERANCE, "fester Anteil 5 %")
	Expect.equal(newTeacher.training.lastEpicTaughtAt, NOW, "Sperre beginnt")
	Expect.truthy(ClassState.isOwned(newStudent, "templer"), "Schüler hat die Klasse in Aneignung")
	Expect.isNil(ClassState.validate(c, newStudent), "Schüler gültig")
	local _, _, blocked, code =
		ClassTransfer.applyTraining(c, newTeacher, second, "templer", 10, context(60))
	Expect.isNil(blocked, "zweiter Schüler")
	Expect.equal(code, "epicTeacherLimit", "Code")
end

return tests

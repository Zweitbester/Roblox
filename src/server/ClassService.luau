--!strict
-- ClassService: Klassensammlung auf dem Server (T-0028). Der Client schickt nur Absichten (Haupt-/Nebenklasse
-- wählen, kombinieren, Buch lesen, Training anbieten/starten); der Server prüft Charakter, Rang, Rezept,
-- Gold, Ort, Kampfzustand, Abklingzeit und Tageskontingente. Alle Regeln liegen in den reinen Modulen
-- ReplicatedStorage.Shared.ClassCatalog/ClassState/ClassCombine/ClassTransfer (getestet); dieses Modul ist
-- die dünne Roblox-Anbindung (Profil, Remotes, Training-Sitzungen, Hooks).
-- Zustand: ProfileData.classes (Migration v3 -> v4). Details: design/tech/architecture.md, „Klassen“.
--
-- Hooks für andere Systeme (alle optional, ohne Hook ist die Funktion gesperrt):
--   setRequirementProvider(name, { has, take })  Themenmaterial, Prüfungen, Einklangsstein (Inventar: T-0030)
--   setBookProvider({ peek, consume })           Klassenbücher aus dem Inventar (T-0030)
--   setWorldClaimProvider(fn)                    legendäre Klassen, weltweit einmalig (Phase 3, Weltzustand)
--   setLocationCheck(fn)                         Städte/Rastpunkte, Ordenshalle, Trainingsplatz (Welt-Tickets)
-- onEvent(listener) meldet ClassesChanged, RankUp, AcquisitionComplete, ClassLearned, Combined, BookRead,
-- TrainingEnded, LegendaryGranted an Effekte, Sound und UI.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassBonus = require(ReplicatedStorage.Shared.ClassBonus)
local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassCombine = require(ReplicatedStorage.Shared.ClassCombine)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTransfer = require(ReplicatedStorage.Shared.ClassTransfer)
local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterService = require(script.Parent.CharacterService)
local CombatService = require(script.Parent.CombatService)
local PlayerData = require(script.Parent.PlayerData)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[ClassService]"
local SECONDS_PER_DAY = 86400
local PUSH_DELAY_SECONDS = 2 -- Klassenpunkte sammeln, bevor die Ansicht gesendet wird
local TRAINING_TICK_SECONDS = 1
local SECONDS_PER_MINUTE = 60

-- Was der Client sieht (Antwort von GetClasses, Inhalt von ClassesChanged).
export type ClassView = {
	main: string?,
	sub: string?,
	classes: { ClassState.EntryView },
	recipes: { ClassCombine.RecipeView }, -- bekannte und als Silhouette sichtbare Rezepte
	lastEpicCombineAt: number?,
	attributeBonus: { [string]: number }, -- Bonus der Hauptklasse (steckt seit T-0033 in den Kampfwerten)
}

-- Klassen-Skills und aktive Klassen eines Spielers (für SkillService).
export type Active = {
	main: string?,
	sub: string?,
	unlocked: { [string]: string }, -- [skillId] = "main" | "sub"
}

export type RequirementProvider = {
	has: (player: Player) -> boolean,
	take: (player: Player) -> (), -- darf nicht yielden; wird direkt nach has aufgerufen
}

export type BookInfo = { classId: string, quality: string }

export type BookProvider = {
	peek: (player: Player, itemId: string) -> BookInfo?,
	consume: (player: Player, itemId: string) -> boolean, -- darf nicht yielden
}

type Listener = (eventName: string, data: { [string]: any }) -> ()

type Found = {
	data: ProfileTemplate.ProfileData,
	character: CharacterRules.CharacterData,
	state: ClassState.State,
}

type Offer = { teacher: Player, classId: string, expiresAt: number }

type Session = {
	teacher: Player,
	student: Player,
	classId: string,
	seconds: number, -- gemeinsame Zeit in Reichweite
}

local ClassService = {}

local catalog: ClassCatalog.Config? = nil
local classStats: ClassRules.Config? = nil
local skillDefs: { [string]: { [string]: any } } = {} -- Rohwerte der Klassen-Skills (classSkills.json)
local profileCache: { [Player]: { state: ClassState.State, profile: ClassBonus.Profile } } = {}
local combatSeconds = 0
local started = false
local listeners: { Listener } = {}
local warnedCorrupt: { [Player]: boolean } = {}
local lastCombatAt: { [Player]: number } = {}
local pushScheduled: { [Player]: boolean } = {}
local requirementProviders: { [string]: RequirementProvider } = {}
local bookProvider: BookProvider? = nil
local worldClaim: ((player: Player, classId: string) -> boolean)? = nil
local locationCheck: (player: Player, place: string) -> boolean = function(
	_player: Player,
	_place: string
): boolean
	return true
end
local offers: { [Player]: Offer } = {} -- Angebote nach Schüler
local sessions: { [Player]: Session } = {} -- Sitzungen nach Lehrer und nach Schüler (dasselbe Objekt)

local function balanceModule(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getCatalog(): ClassCatalog.Config
	return assert(catalog, "ClassService.start wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in listeners do
		local ok, err = pcall(listener, eventName, data)
		if not ok then
			warn(string.format("%s Hook %s: %s", LOG_PREFIX, eventName, tostring(err)))
		end
	end
end

-- Registriert einen Hook. listener(eventName, data); data enthält je nach Ereignis player, classId, rank,
-- recipeId, code.
function ClassService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

-- Nachweis und Verbrauch einer Anforderung der Kombination: "themeMaterial", "soloExam", "attunementStone",
-- "groupExam". Ohne Provider gilt die Anforderung als nicht erfüllt.
function ClassService.setRequirementProvider(name: string, provider: RequirementProvider?): ()
	requirementProviders[name] = provider
end

-- Klassenbücher aus dem Inventar (T-0030). Ohne Provider ist ReadBook gesperrt (Antwort "unavailable").
function ClassService.setBookProvider(provider: BookProvider?): ()
	bookProvider = provider
end

-- Weltweiter Anspruch auf eine legendäre Klasse (Phase 3). fn(player, classId) gibt true zurück, wenn der
-- Spieler die Klasse bekommt (atomar im Weltzustand). Ohne Provider ist grantLegendary gesperrt.
function ClassService.setWorldClaimProvider(fn: ((player: Player, classId: string) -> boolean)?): ()
	worldClaim = fn
end

-- Ort-Prüfung: place ist "switch" (Haupt-/Nebenklasse wechseln: Stadt oder Rastpunkt), "orderHall"
-- (Kombinieren) oder "trainingGround". Standard: überall erlaubt, bis es Städte gibt (Annahme).
function ClassService.setLocationCheck(fn: (player: Player, place: string) -> boolean): ()
	locationCheck = fn
end

local function today(): number
	return math.floor(os.time() / SECONDS_PER_DAY)
end

local function inCombat(player: Player): boolean
	local last = lastCombatAt[player]
	return last ~= nil and os.clock() - last < combatSeconds
end

-- Zustand ----------------------------------------------------------------------------------------

-- Charakter, Profil und geprüfte Klassensammlung. Zweiter Wert: Antwortcode bei Fehlern ("notLoaded",
-- "noCharacter", "corrupt"). Eine leere Sammlung (Charakter gerade erstellt) beginnt mit der Startklasse.
-- Eine beschädigte Sammlung wird nie verändert.
local function lookup(player: Player): (Found?, string?)
	local data = PlayerData.get(player)
	if data == nil then
		return nil, "notLoaded"
	end
	local character = CharacterService.get(player)
	if character == nil then
		return nil, "noCharacter"
	end
	local cat = getCatalog()
	local raw: any = data.classes
	if
		type(raw) == "table"
		and type(raw.owned) == "table"
		and next(raw.owned) == nil
		and raw.main == nil
	then
		local seeded = ClassState.withStarter(cat, raw :: ClassState.State, character.startClass)
		if seeded then
			data.classes = seeded
		end
	end
	local problem = ClassState.validate(cat, data.classes)
	if problem then
		if not warnedCorrupt[player] then
			warnedCorrupt[player] = true
			warn(
				string.format(
					"%s Klassensammlung von %d beschädigt: %s",
					LOG_PREFIX,
					player.UserId,
					problem
				)
			)
		end
		return nil, "corrupt"
	end
	return { data = data, character = character, state = data.classes }, nil
end

local function bonusOf(state: ClassState.State): { [string]: number }
	local main = state.main
	local stats = classStats
	if main == nil or stats == nil or not ClassState.isLearned(state, main) then
		return {}
	end
	local classInfo = ClassRules.stats(stats, main)
	if classInfo == nil then
		return {}
	end
	return ClassState.attributeBonus(
		getCatalog(),
		main,
		classInfo.primaryAttribute,
		classInfo.secondaryAttribute
	)
end

local function buildView(found: Found): ClassView
	local cat = getCatalog()
	local described = ClassState.describe(cat, found.state)
	return {
		main = described.main,
		sub = described.sub,
		classes = described.classes,
		recipes = ClassCombine.visible(cat, found.state),
		lastEpicCombineAt = described.lastEpicCombineAt,
		attributeBonus = bonusOf(found.state),
	}
end

local function pushNow(player: Player)
	pushScheduled[player] = nil
	local found = lookup(player)
	if found then
		RemoteGateway.fireClient("ClassesChanged", player, buildView(found))
	end
end

-- Sendet die Ansicht gleich (nach Änderungen, die der Spieler sehen muss) und meldet sie den Hooks.
local function changed(player: Player)
	profileCache[player] = nil
	emit("ClassesChanged", { player = player })
	pushNow(player)
end

-- Sendet die Ansicht verzögert (viele kleine Änderungen, z. B. Klassenpunkte je Kill).
local function pushLater(player: Player)
	if pushScheduled[player] then
		return
	end
	pushScheduled[player] = true
	task.delay(PUSH_DELAY_SECONDS, function()
		if pushScheduled[player] and player.Parent ~= nil then
			pushNow(player)
		end
		pushScheduled[player] = nil
	end)
end

local function feedback(
	player: Player,
	eventName: string,
	classId: string,
	value: number,
	code: string
)
	RemoteGateway.fireClient("ClassFeedback", player, eventName, classId, value, code)
end

local function saveSoon(player: Player)
	task.spawn(PlayerData.save, player)
end

-- Ansicht eines Spielers, wie sie der Client bekommt; nil, wenn nicht geladen, ohne Charakter oder beschädigt.
function ClassService.getView(player: Player): ClassView?
	local found = lookup(player)
	if found == nil then
		return nil
	end
	return buildView(found)
end

-- Aktive Klassen und freigeschaltete Klassen-Skills für SkillService; nil ohne gültige Sammlung (dann gilt
-- die Startklasse als Hauptklasse und es gibt keine Klassen-Skills).
function ClassService.getActive(player: Player): Active?
	local found = lookup(player)
	if found == nil then
		return nil
	end
	local state = found.state
	-- Eine Klasse in Aneignung ist noch nicht nutzbar (erst bei 100 %): sie zählt hier nicht.
	return {
		main = if ClassState.isLearned(state, state.main) then state.main else nil,
		sub = if ClassState.isLearned(state, state.sub) then state.sub else nil,
		unlocked = ClassState.unlockedSkills(getCatalog(), state),
	}
end

-- Wirkung der Hauptklasse auf die Kampfwerte (T-0033): Attributbonus, LP-Faktor, Rüstungsart, Passive
-- (Nebenklasse zu 50 %). Wird als Anbieter in CharacterService eingetragen; nil ohne gültige Sammlung (dann
-- gilt die Startklasse ohne Bonus). Das Ergebnis wird je Sammlung gemerkt.
function ClassService.profile(player: Player): ClassBonus.Profile?
	-- Schneller Weg: dieselbe (schon geprüfte) Sammlung wie beim letzten Aufruf.
	local data = PlayerData.get(player)
	local cached = profileCache[player]
	if data and cached and cached.state == data.classes then
		return cached.profile
	end
	local found = lookup(player)
	if found == nil then
		return nil
	end
	local stats = assert(classStats, "ClassService.start wurde nicht aufgerufen")
	local profile =
		ClassBonus.build(getCatalog(), stats, skillDefs, found.state, found.character.startClass)
	profileCache[player] = { state = found.state, profile = profile }
	return profile
end

-- Attributbonus der Hauptklasse (Seltenheit, 2 : 1); steckt in CharacterService.summary und den Kampfwerten.
function ClassService.attributeBonus(player: Player): { [string]: number }
	local found = lookup(player)
	if found == nil then
		return {}
	end
	return bonusOf(found.state)
end

-- Hauptklasse wechseln -----------------------------------------------------------------------------

-- Wählt Haupt- und Nebenklasse (sub nil oder "" = keine). Antwort (ok, code): "ok", "notLoaded",
-- "noCharacter", "corrupt", "invalid", "unknownClass", "notOwned", "sameClass", "inCombat", "notAllowedHere".
function ClassService.setActive(player: Player, main: string, sub: string?): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	if inCombat(player) then
		return false, "inCombat"
	end
	if not locationCheck(player, "switch") then
		return false, "notAllowedHere"
	end
	local updated, err = ClassState.setActive(getCatalog(), found.state, main, sub)
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.classes = updated
	changed(player)
	return true, "ok"
end

-- Klassenpunkte ---------------------------------------------------------------------------------------

-- Schreibt Klassenpunkte (Hauptklasse voll, Nebenklasse 50 %) gut und meldet Aufstiege. amount >= 0.
local function grantAmount(player: Player, amount: number): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, progress, err = ClassState.grantActive(getCatalog(), found.state, amount)
	if updated == nil or progress == nil then
		return false, err or "invalid"
	end
	found.data.classes = updated
	local structural = false
	for _, entry in progress do
		if entry.completed then
			structural = true
			emit("AcquisitionComplete", { player = player, classId = entry.classId })
			feedback(player, "AcquisitionComplete", entry.classId, 1, "")
		end
		if entry.rankAfter > entry.rankBefore and entry.rankBefore >= 1 then
			structural = true
			emit("RankUp", { player = player, classId = entry.classId, rank = entry.rankAfter })
			feedback(player, "RankUp", entry.classId, entry.rankAfter, "")
		end
	end
	if structural then
		changed(player)
		saveSoon(player)
	elseif #progress > 0 then
		pushLater(player)
	end
	return true, "ok"
end

-- Holt den Überlauf der Stufe 100 (character.classPointsPending) ab und schreibt ihn der Hauptklasse gut.
local function claimPending(player: Player)
	local found = lookup(player)
	if found == nil or found.state.main == nil then
		return
	end
	local pending = found.character.classPointsPending
	if pending <= 0 then
		return
	end
	local copy = table.clone(found.character)
	copy.classPointsPending = 0
	found.data.character = copy
	grantAmount(player, pending)
end

-- Vergibt Klassenpunkte einer Quelle: source "kill" (levelDifference = Gegnerstufe − Spielerstufe),
-- "task" oder "boss". Für Aufgaben und Bosse (Gameplay-Tickets). Antwort (ok, code).
function ClassService.grantKp(
	player: Player,
	source: string,
	levelDifference: number?
): (boolean, string)
	local amount = ClassState.kpFor(getCatalog(), source, levelDifference)
	if amount <= 0 then
		return true, "ok"
	end
	local ok, code = grantAmount(player, amount)
	claimPending(player)
	return ok, code
end

-- Klassen lernen, Rezepte ----------------------------------------------------------------------------

-- Lernt eine Klasse beim Lehrer (gewöhnlich: Stufe 5, 200 Gold, Aufgabe) oder auf dem Klassenpfad
-- (ungewöhnlich: Grundklasse Rang 5, Stufe 15; selten: ungewöhnliche Vorstufe Rang 10, Stufe 30). Die Aufgabe
-- oder Prüfung bestätigt der aufrufende NPC-Dienst mit options.taskDone. Nur Server-intern (kein Remote).
-- Antwort (ok, code): Codes von ClassState.checkLearn plus "notLoaded", "noCharacter", "corrupt".
function ClassService.learnClass(
	player: Player,
	classId: string,
	options: { taskDone: boolean? }?
): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, gold, err = ClassState.learn(getCatalog(), found.state, classId, {
		level = found.character.level,
		gold = found.data.gold,
		taskDone = options ~= nil and options.taskDone == true,
	})
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.gold -= gold
	found.data.classes = updated
	emit("ClassLearned", { player = player, classId = classId })
	changed(player)
	saveSoon(player)
	return true, "ok"
end

-- Schaltet ein Kombinationsrezept frei (Hinweis eines NPCs, Buch, Ordenshalle). Nur Server-intern.
-- Antwort (ok, code): "ok", "unknownRecipe", "notLoaded", "noCharacter", "corrupt".
function ClassService.learnRecipe(player: Player, recipeId: string): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local updated, err = ClassState.learnRecipe(getCatalog(), found.state, recipeId)
	if updated == nil then
		return false, err or "invalid"
	end
	found.data.classes = updated
	changed(player)
	return true, "ok"
end

-- Kombinieren -------------------------------------------------------------------------------------------

-- Kombiniert zwei gemeisterte Klassen nach Rezept; die Eingänge gehen in der neuen Klasse auf. Antwort
-- (ok, code): "ok", Codes von ClassCombine.check, dazu "notLoaded", "noCharacter", "corrupt", "inCombat",
-- "notAllowedHere"; fehlt eine Anforderung, lautet der Code "requirementMissing:<Name>".
function ClassService.combine(
	player: Player,
	a: string,
	b: string,
	recipeId: string
): (boolean, string)
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	if inCombat(player) then
		return false, "inCombat"
	end
	if not locationCheck(player, "orderHall") then
		return false, "notAllowedHere"
	end
	local met: { [string]: boolean } = {}
	for _, name in ClassCombine.requirementNames() do
		local provider = requirementProviders[name]
		met[name] = provider ~= nil and provider.has(player) == true
	end
	local now = os.time()
	local plan, err = ClassCombine.check(getCatalog(), found.state, a, b, recipeId, {
		level = found.character.level,
		gold = found.data.gold,
		now = now,
		met = met,
	})
	if plan == nil then
		return false, err or "invalid"
	end
	-- Ab hier gibt es keinen Yield mehr: Prüfung und Abzug bilden einen Schritt.
	found.data.gold -= plan.cost.gold
	for _, name in plan.required do
		local provider = requirementProviders[name]
		if provider then
			provider.take(player)
		end
	end
	found.data.classes = ClassCombine.apply(found.state, plan, now)
	emit("Combined", {
		player = player,
		classId = plan.result,
		recipeId = recipeId,
		rarity = plan.resultRarity,
	})
	feedback(player, "Combined", plan.result, 1, "")
	changed(player)
	saveSoon(player)
	return true, "ok"
end

-- Klassenbuch -----------------------------------------------------------------------------------------

-- Liest ein Klassenbuch aus dem Inventar: die Klasse kommt zu einem Teil (nach Buchqualität) in die Sammlung
-- und muss danach erspielt werden. Das Buch wird nur bei Erfolg verbraucht. Antwort (ok, code): "ok",
-- "unavailable" (kein Inventar-Hook), "noBook", Codes von ClassTransfer.readBook, "notLoaded",
-- "noCharacter", "corrupt".
function ClassService.readBook(player: Player, itemId: string): (boolean, string)
	local provider = bookProvider
	if provider == nil then
		return false, "unavailable"
	end
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	local book = provider.peek(player, itemId)
	if book == nil then
		return false, "noBook"
	end
	local updated, share, err = ClassTransfer.readBook(
		getCatalog(),
		found.state,
		book.classId,
		book.quality,
		found.character.level
	)
	if updated == nil or share == nil then
		return false, err or "invalid"
	end
	if not provider.consume(player, itemId) then
		return false, "noBook"
	end
	found.data.classes = updated
	emit("BookRead", { player = player, classId = book.classId, share = share })
	feedback(player, "BookRead", book.classId, share, "")
	changed(player)
	saveSoon(player)
	return true, "ok"
end

-- Legendäre Klassen (Datenhaken) ---------------------------------------------------------------------

-- Vergibt eine legendäre Klasse, nachdem der Meilenstein erfüllt ist (Phase 3). Weltweit einmalig und
-- höchstens eine je Spieler: Der Anspruch läuft über den Provider (atomar im Weltzustand). Antwort (ok,
-- code): "ok", "notLegendary", "alreadyKnown", "alreadyLegend" (Spieler besitzt schon eine),
-- "worldStateUnavailable" (kein Provider), "claimDenied" (jemand war schneller), "notLoaded", ...
function ClassService.grantLegendary(player: Player, classId: string): (boolean, string)
	local cat = getCatalog()
	local info = cat.classes[classId]
	if info == nil or info.kind ~= "legendary" then
		return false, "notLegendary"
	end
	local found, problem = lookup(player)
	if found == nil then
		return false, problem or "notLoaded"
	end
	if found.state.owned[classId] ~= nil then
		return false, "alreadyKnown"
	end
	local count = 0
	for id in found.state.owned do
		if cat.classes[id].kind == "legendary" then
			count += 1
		end
	end
	if count >= cat.legendary.maxPerPlayer then
		return false, "alreadyLegend"
	end
	local claim = worldClaim
	if claim == nil then
		return false, "worldStateUnavailable"
	end
	if not claim(player, classId) then
		return false, "claimDenied"
	end
	-- Der Anspruch kann yielden: Zustand neu holen.
	local again = lookup(player)
	if again == nil then
		return false, "notLoaded"
	end
	local updated = ClassState.copy(again.state)
	updated.owned[classId] = { kp = 0 }
	again.data.classes = updated
	emit("LegendaryGranted", { player = player, classId = classId })
	changed(player)
	saveSoon(player)
	return true, "ok"
end

-- Training ----------------------------------------------------------------------------------------------

local function playerByUserId(userId: number): Player?
	for _, other in Players:GetPlayers() do
		if other.UserId == userId then
			return other
		end
	end
	return nil
end

local function distanceBetween(a: Player, b: Player): number?
	local characterA = a.Character
	local characterB = b.Character
	local rootA = if characterA then characterA:FindFirstChild("HumanoidRootPart") else nil
	local rootB = if characterB then characterB:FindFirstChild("HumanoidRootPart") else nil
	if rootA == nil or rootB == nil or not rootA:IsA("BasePart") or not rootB:IsA("BasePart") then
		return nil
	end
	return (rootA.Position - rootB.Position).Magnitude
end

local function alive(player: Player): boolean
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return humanoid ~= nil and humanoid.Health > 0
end

local function trainingContext(student: Found): ClassTransfer.TrainingContext
	return { studentLevel = student.character.level, today = today(), now = os.time() }
end

-- Bietet einem Spieler eine Trainingssitzung an (Lehrer). Antwort (ok, code): "ok", Codes von
-- ClassTransfer.checkTraining, dazu "unknownPlayer", "invalid" (Lehrer = Schüler), "busy", "tooFar",
-- "inCombat", "notAllowedHere", "notLoaded", "noCharacter", "corrupt".
function ClassService.offerTraining(
	teacher: Player,
	studentUserId: number,
	classId: string
): (boolean, string)
	local student = playerByUserId(studentUserId)
	if student == nil then
		return false, "unknownPlayer"
	end
	if student == teacher then
		return false, "invalid"
	end
	if sessions[teacher] ~= nil or sessions[student] ~= nil then
		return false, "busy"
	end
	local teacherFound, teacherProblem = lookup(teacher)
	if teacherFound == nil then
		return false, teacherProblem or "notLoaded"
	end
	local studentFound = lookup(student)
	if studentFound == nil then
		return false, "unknownPlayer"
	end
	if inCombat(teacher) or inCombat(student) then
		return false, "inCombat"
	end
	if
		not locationCheck(teacher, "trainingGround")
		or not locationCheck(student, "trainingGround")
	then
		return false, "notAllowedHere"
	end
	local distance = distanceBetween(teacher, student)
	if distance == nil or distance > getCatalog().training.proximityStuds then
		return false, "tooFar"
	end
	local ok, code = ClassTransfer.checkTraining(
		getCatalog(),
		teacherFound.state,
		studentFound.state,
		classId,
		trainingContext(studentFound)
	)
	if not ok then
		return false, code
	end
	offers[student] = {
		teacher = teacher,
		classId = classId,
		expiresAt = os.clock() + getCatalog().training.offerSeconds,
	}
	feedback(student, "TrainingOffered", classId, teacher.UserId, "")
	return true, "ok"
end

local function endSession(session: Session, reason: string)
	if sessions[session.teacher] ~= session and sessions[session.student] ~= session then
		return
	end
	sessions[session.teacher] = nil
	sessions[session.student] = nil
	local minutes = session.seconds / SECONDS_PER_MINUTE
	local teacher = session.teacher
	local student = session.student
	local teacherFound = lookup(teacher)
	local studentFound = lookup(student)
	local code = reason
	local gain = 0
	if teacherFound and studentFound then
		local newTeacher, newStudent, result, err = ClassTransfer.applyTraining(
			getCatalog(),
			teacherFound.state,
			studentFound.state,
			session.classId,
			minutes,
			trainingContext(studentFound)
		)
		if newTeacher and newStudent and result then
			teacherFound.data.classes = newTeacher
			studentFound.data.classes = newStudent
			gain = result.gain
			code = if result.completed then "completed" else reason
			emit("TrainingEnded", {
				player = student,
				teacher = teacher,
				classId = session.classId,
				gain = result.gain,
				completed = result.completed,
			})
			if result.completed then
				emit("AcquisitionComplete", { player = student, classId = session.classId })
			end
			changed(student)
			changed(teacher)
			saveSoon(student)
			saveSoon(teacher)
		else
			code = err or reason
		end
	else
		code = "left"
	end
	if teacher.Parent ~= nil then
		feedback(teacher, "TrainingEnded", session.classId, gain, code)
	end
	if student.Parent ~= nil then
		feedback(student, "TrainingEnded", session.classId, gain, code)
	end
end

-- Startet die Sitzung, die ein Lehrer angeboten hat (Schüler). Lehrer und Schüler müssen sessionMinutes in
-- Reichweite bleiben; verlässt einer die Reichweite oder das Spiel, wird die Sitzung nach der bisherigen Zeit
-- gewertet (ab halfEffectFromMinutes halbe Wirkung, darunter keine, kein Kontingent verbraucht). Antwort (ok,
-- code): "ok", "noOffer", "unknownPlayer", "busy", "tooFar", "inCombat", Codes von checkTraining, "notLoaded".
function ClassService.startTraining(
	student: Player,
	teacherUserId: number,
	classId: string
): (boolean, string)
	local offer = offers[student]
	if
		offer == nil
		or offer.teacher.UserId ~= teacherUserId
		or offer.classId ~= classId
		or os.clock() > offer.expiresAt
		or offer.teacher.Parent == nil
	then
		offers[student] = nil
		return false, "noOffer"
	end
	local teacher = offer.teacher
	offers[student] = nil
	if sessions[teacher] ~= nil or sessions[student] ~= nil then
		return false, "busy"
	end
	local teacherFound, teacherProblem = lookup(teacher)
	local studentFound, studentProblem = lookup(student)
	if teacherFound == nil or studentFound == nil then
		return false, teacherProblem or studentProblem or "notLoaded"
	end
	if inCombat(teacher) or inCombat(student) then
		return false, "inCombat"
	end
	local distance = distanceBetween(teacher, student)
	if distance == nil or distance > getCatalog().training.proximityStuds then
		return false, "tooFar"
	end
	local ok, code = ClassTransfer.checkTraining(
		getCatalog(),
		teacherFound.state,
		studentFound.state,
		classId,
		trainingContext(studentFound)
	)
	if not ok then
		return false, code
	end
	local session: Session =
		{ teacher = teacher, student = student, classId = classId, seconds = 0 }
	sessions[teacher] = session
	sessions[student] = session
	feedback(teacher, "TrainingStarted", classId, student.UserId, "")
	feedback(student, "TrainingStarted", classId, teacher.UserId, "")
	return true, "ok"
end

-- Beendet die laufende Sitzung des Spielers (als Lehrer oder Schüler) und wertet sie. Antwort (ok, code).
function ClassService.stopTraining(player: Player): (boolean, string)
	local session = sessions[player]
	if session == nil then
		return false, "noSession"
	end
	endSession(session, "stopped")
	return true, "ok"
end

local function trainingTick()
	local limit = getCatalog().training.proximityStuds
	local full = getCatalog().training.sessionMinutes * SECONDS_PER_MINUTE
	local now = os.clock()
	local seen: { [Session]: boolean } = {}
	for _, session in sessions do
		if not seen[session] then
			seen[session] = true
			local distance = distanceBetween(session.teacher, session.student)
			if
				session.teacher.Parent == nil
				or session.student.Parent == nil
				or distance == nil
				or distance > limit
				or not alive(session.teacher)
				or not alive(session.student)
			then
				endSession(session, "leftRange")
			else
				session.seconds += TRAINING_TICK_SECONDS
				if session.seconds >= full then
					endSession(session, "done")
				end
			end
		end
	end
	for student, offer in offers do
		if now > offer.expiresAt or student.Parent == nil then
			offers[student] = nil
		end
	end
end

-- Start ---------------------------------------------------------------------------------------------------

local function watchCombat()
	CombatService.onEvent(function(eventName: string, data: { [string]: any })
		local player = data.player
		if typeof(player) ~= "Instance" or not player:IsA("Player") then
			return
		end
		if eventName == "HitLanded" or eventName == "PlayerHurt" then
			lastCombatAt[player] = os.clock()
		elseif eventName == "TargetDied" then
			lastCombatAt[player] = os.clock()
			local level = data.level
			local character = CharacterService.get(player)
			if type(level) == "number" and character then
				ClassService.grantKp(player, "kill", level - character.level)
			end
		end
	end)
end

-- Lädt und prüft classes.json und classSkills.json, legt die Handler an und verbindet sich mit dem Kampf
-- (Klassenpunkte je Gegner). Einmal aus Bootstrap aufrufen, nach CharacterService und CombatService.
-- Fehlerhafte Daten brechen den Serverstart ab.
function ClassService.start(): ()
	assert(not started, "ClassService.start wurde zweimal aufgerufen")
	started = true

	local classesRaw = balanceModule("classes")
	local loaded, loadError = ClassCatalog.load(classesRaw, balanceModule("classSkills"))
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(loadError)), 0)
	end
	catalog = loaded
	local stats, statsError = ClassRules.load(classesRaw, balanceModule("stats").attributes)
	if stats == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(statsError)), 0)
	end
	classStats = stats
	skillDefs = balanceModule("classSkills").skills
	CharacterService.setClassProfileProvider(ClassService.profile)
	combatSeconds = balanceModule("skillCast").combatSeconds

	RemoteGateway.on("GetClasses", function(player: Player): ...any
		return ClassService.getView(player)
	end)
	RemoteGateway.on("SetClasses", function(player: Player, ...: any): ...any
		local main: string, sub: string? = ...
		return ClassService.setActive(player, main, sub)
	end)
	RemoteGateway.on("CombineClasses", function(player: Player, ...: any): ...any
		local a: string, b: string, recipeId: string = ...
		return ClassService.combine(player, a, b, recipeId)
	end)
	RemoteGateway.on("ReadBook", function(player: Player, ...: any): ...any
		local itemId: string = ...
		return ClassService.readBook(player, itemId)
	end)
	RemoteGateway.on("OfferTraining", function(player: Player, ...: any): ...any
		local studentUserId: number, classId: string = ...
		return ClassService.offerTraining(player, studentUserId, classId)
	end)
	RemoteGateway.on("StartTraining", function(player: Player, ...: any): ...any
		local teacherUserId: number, classId: string = ...
		return ClassService.startTraining(player, teacherUserId, classId)
	end)
	RemoteGateway.on("StopTraining", function(player: Player): ...any
		return ClassService.stopTraining(player)
	end)

	watchCombat()
	PlayerData.onLoaded(function(player: Player)
		pushNow(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local session = sessions[player]
		if session then
			endSession(session, "left")
		end
		offers[player] = nil
		for student, offer in offers do
			if offer.teacher == player then
				offers[student] = nil
			end
		end
		lastCombatAt[player] = nil
		profileCache[player] = nil
		warnedCorrupt[player] = nil
		pushScheduled[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(TRAINING_TICK_SECONDS)
			local ok, err = pcall(trainingTick)
			if not ok then
				warn(string.format("%s Training: %s", LOG_PREFIX, tostring(err)))
			end
		end
	end)
end

return ClassService

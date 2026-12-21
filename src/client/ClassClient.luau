--!strict
-- ClassClient: Client-Schnittstelle des Klassen-Systems (T-0034) für Klassenfenster und Hinweise.
-- Hält den Stand, den der Server schickt (GetClasses, ClassesChanged), und den Zustand von Training
-- (Angebot, eigenes Angebot, laufende Sitzung) aus den Rückmeldungen (ClassFeedback). Nur Anzeige und
-- Absichten: Wahl, Kombination, Buch und Training entscheidet der Server (ClassService).
--
-- Für die UI:
--   ClassClient.getView(): ClassView?              -- Sammlung, Haupt-/Nebenklasse, Rezepte (nil ohne Charakter)
--   ClassClient.getClassSkills(classId): { ClassSkillView.Row } -- Klassen-Skills mit Freischalt-Rang, Rang, Rang-XP,
--                                                  -- Obergrenze, Slot (T-0045; Vertrag: handoffs/T-0045.md)
--   ClassClient.getClassInfo(id) / getRarityInfo(r) / getCombineCost(resultId) / getTrainingConfig()
--   ClassClient.choose(main, sub?) / combine(a, b, recipeId) / readBook(itemId?)
--   ClassClient.offerTraining(userId, classId) / acceptOffer() / stopTraining()
--   ClassClient.getTraining(): TrainingState       -- incoming (Angebot an mich), outgoing, session
--   ClassClient.setBookSource(fn)                  -- Inventar (T-0030) liefert die Klassenbücher
--   ClassClient.onChanged(fn) / onFeedback(fn)     -- Stand geändert / Rückmeldung (RankUp, Combined ...)
-- Antworten der Aufrufe: (ok, code); Codes stehen als Text unter class.answer.<code> in client.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassSkillView = require(ReplicatedStorage.Shared.ClassSkillView)
local SkillClient = require(script.Parent.SkillClient)

local LOG_PREFIX = "[ClassClient]"
local VIEW_RETRY_SECONDS = 1.5 -- über der Rate-Grenze von GetClasses (1/s)
local VIEW_RETRIES = 3
local SECONDS_PER_MINUTE = 60
local BOOK_FALLBACK_ID = "classBook" -- ohne Inventar: der Server antwortet dann mit noBook

export type EntryView = {
	id: string,
	rarity: string,
	rank: number,
	kp: number,
	kpToNext: number?,
	acquiring: boolean,
	share: number,
	skills: { { skillId: string, unlockRank: number } }, -- Klassen-Skills mit Freischalt-Rang (T-0045)
}

export type RecipeView = {
	recipeId: string,
	result: string,
	inputs: { string },
	known: boolean,
	ready: boolean,
}

export type ClassView = {
	main: string?,
	sub: string?,
	classes: { EntryView },
	recipes: { RecipeView },
	lastEpicCombineAt: number?,
	attributeBonus: { [string]: number },
}

export type BookEntry = { itemId: string, label: string? }

-- Zeiten sind os.clock()-Werte dieses Clients.
export type Incoming = { teacherUserId: number, classId: string, expiresAt: number }
export type Outgoing = { studentUserId: number, classId: string, expiresAt: number }
export type Session = { partnerUserId: number, classId: string, startedAt: number, total: number }
export type TrainingState = { incoming: Incoming?, outgoing: Outgoing?, session: Session? }

type Listener = () -> ()
type FeedbackListener = (eventName: string, classId: string, value: number, code: string) -> ()

local balance: any = require(
	(
			ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("classes")
		) :: ModuleScript
)

local catalog: ClassCatalog.Config? = nil
do
	local classSkillsModule =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("classSkills")
	local loaded, loadError = ClassCatalog.load(balance, require(classSkillsModule :: ModuleScript))
	if loaded then
		catalog = loaded
	else
		warn(string.format("%s Klassenkatalog: %s", LOG_PREFIX, tostring(loadError)))
	end
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getClasses = remotes:WaitForChild("GetClasses") :: RemoteFunction
local setClasses = remotes:WaitForChild("SetClasses") :: RemoteFunction
local combineClasses = remotes:WaitForChild("CombineClasses") :: RemoteFunction
local readBookRemote = remotes:WaitForChild("ReadBook") :: RemoteFunction
local offerTrainingRemote = remotes:WaitForChild("OfferTraining") :: RemoteFunction
local startTrainingRemote = remotes:WaitForChild("StartTraining") :: RemoteFunction
local stopTrainingRemote = remotes:WaitForChild("StopTraining") :: RemoteFunction
local classesChanged = remotes:WaitForChild("ClassesChanged") :: RemoteEvent
local classFeedback = remotes:WaitForChild("ClassFeedback") :: RemoteEvent
local characterChanged = remotes:WaitForChild("CharacterChanged") :: RemoteEvent

local ClassClient = {}

local view: ClassView? = nil
local incoming: Incoming? = nil
local outgoing: Outgoing? = nil
local session: Session? = nil
local bookSource: (() -> { BookEntry })? = nil
local changedListeners: { Listener } = {}
local feedbackListeners: { FeedbackListener } = {}
local fetching = false

local function notifyChanged()
	for _, listener in changedListeners do
		local ok, err = pcall(listener)
		if not ok then
			warn(string.format("%s Listener: %s", LOG_PREFIX, tostring(err)))
		end
	end
end

local function answer(ok: any, code: any): (boolean, string)
	return ok == true, if type(code) == "string" then code else "noAnswer"
end

local function invoke(remote: RemoteFunction, ...: any): (boolean, string)
	local args = table.pack(...)
	local called, ok, code = pcall(function(): (any, any)
		return remote:InvokeServer(table.unpack(args, 1, args.n))
	end)
	if not called then
		return false, "noAnswer"
	end
	return answer(ok, code)
end

-- Statische Daten -------------------------------------------------------------------------------------

-- Eintrag aus classes.json (Seltenheit, Zweige, Rezept-Eingänge ...) oder nil.
function ClassClient.getClassInfo(classId: string): any?
	return balance.classes[classId]
end

function ClassClient.getRarityInfo(rarity: string): any?
	return balance.rarities[rarity]
end

-- Sortierwert der Seltenheit (1 = gewöhnlich ... 5 = legendär); 0 für unbekannt.
function ClassClient.rarityOrder(classId: string): number
	local info = balance.classes[classId]
	local rarity = if info then balance.rarities[info.rarity] else nil
	return if rarity then rarity.order else 0
end

-- Kosten der Kombination mit diesem Ergebnis (gold, minLevel, cooldownDays, Anforderungen) oder nil.
function ClassClient.getCombineCost(resultId: string): any?
	local info = balance.classes[resultId]
	return if info then balance.combination.costs[info.rarity] else nil
end

function ClassClient.getCombineConfig(): any
	return balance.combination
end

function ClassClient.getTrainingConfig(): any
	return balance.training
end

function ClassClient.getMasteryRank(): number
	return balance.ranks.masteryRank
end

-- Stand und Zustand ---------------------------------------------------------------------------------------

function ClassClient.getView(): ClassView?
	return view
end

function ClassClient.getEntry(classId: string): EntryView?
	if view == nil then
		return nil
	end
	for _, entry in view.classes do
		if entry.id == classId then
			return entry
		end
	end
	return nil
end

-- Klassen-Skills einer Klasse für das Klassenfenster: Freischalt-Rang (unlockRank), Rang, Rang-XP, Obergrenze,
-- Slot und Freischaltzustand (siehe ClassSkillView). Besitzt der Spieler die Klasse, kommen die Freischalt-Ränge
-- aus der Server-Ansicht (ClassView), sonst aus den Katalogdaten. Leer bei unbekannter Klasse.
function ClassClient.getClassSkills(classId: string): { ClassSkillView.Row }
	local entry = ClassClient.getEntry(classId)
	local skills: { { skillId: string, unlockRank: number } } = {}
	if entry then
		skills = entry.skills
	else
		local info = if catalog then catalog.classes[classId] else nil
		if info == nil then
			return {}
		end
		for _, skillId in info.skills do
			table.insert(skills, { skillId = skillId, unlockRank = info.unlockRank[skillId] })
		end
	end
	local rank = if entry then entry.rank else 0
	return ClassSkillView.build(SkillClient.getConfig(), skills, rank, SkillClient.getView())
end

-- Training: Angebote laufen ab; abgelaufene werden hier verworfen.
function ClassClient.getTraining(): TrainingState
	local now = os.clock()
	if incoming and incoming.expiresAt <= now then
		incoming = nil
	end
	if outgoing and outgoing.expiresAt <= now then
		outgoing = nil
	end
	return { incoming = incoming, outgoing = outgoing, session = session }
end

function ClassClient.onChanged(listener: Listener): () -> ()
	table.insert(changedListeners, listener)
	return function()
		local index = table.find(changedListeners, listener)
		if index then
			table.remove(changedListeners, index)
		end
	end
end

function ClassClient.onFeedback(listener: FeedbackListener): () -> ()
	table.insert(feedbackListeners, listener)
	return function()
		local index = table.find(feedbackListeners, listener)
		if index then
			table.remove(feedbackListeners, index)
		end
	end
end

-- Das Inventar (T-0030) meldet hier, welche Klassenbücher der Spieler besitzt.
function ClassClient.setBookSource(source: (() -> { BookEntry })?)
	bookSource = source
	notifyChanged()
end

function ClassClient.getBooks(): { BookEntry }
	local source = bookSource
	if source == nil then
		return {}
	end
	local ok, list = pcall(source)
	return if ok and type(list) == "table" then list else {}
end

-- Aktionen (Antwort: ok, Code) -----------------------------------------------------------------------------

function ClassClient.choose(main: string, sub: string?): (boolean, string)
	return invoke(setClasses, main, sub or "")
end

function ClassClient.combine(a: string, b: string, recipeId: string): (boolean, string)
	return invoke(combineClasses, a, b, recipeId)
end

-- Liest ein Buch (itemId aus dem Inventar). Ohne Angabe: erstes Buch der Quelle, sonst der Platzhalter;
-- der Server meldet dann noBook.
function ClassClient.readBook(itemId: string?): (boolean, string)
	local id = itemId
	if id == nil then
		local books = ClassClient.getBooks()
		id = if books[1] then books[1].itemId else BOOK_FALLBACK_ID
	end
	return invoke(readBookRemote, id)
end

function ClassClient.offerTraining(studentUserId: number, classId: string): (boolean, string)
	local ok, code = invoke(offerTrainingRemote, studentUserId, classId)
	if ok then
		outgoing = {
			studentUserId = studentUserId,
			classId = classId,
			expiresAt = os.clock() + balance.training.offerSeconds,
		}
		notifyChanged()
	end
	return ok, code
end

-- Nimmt das Angebot an, das ClassFeedback gemeldet hat.
function ClassClient.acceptOffer(): (boolean, string)
	local offer = incoming
	if offer == nil or offer.expiresAt <= os.clock() then
		incoming = nil
		notifyChanged()
		return false, "noOffer"
	end
	local ok, code = invoke(startTrainingRemote, offer.teacherUserId, offer.classId)
	if ok then
		incoming = nil
		notifyChanged()
	end
	return ok, code
end

-- Verwirft das Angebot nur auf diesem Client (der Server lässt es nach offerSeconds verfallen).
function ClassClient.dismissOffer()
	incoming = nil
	notifyChanged()
end

function ClassClient.stopTraining(): (boolean, string)
	return invoke(stopTrainingRemote)
end

-- Server-Ereignisse -----------------------------------------------------------------------------------------

local function fetchView()
	if fetching then
		return
	end
	fetching = true
	for attempt = 1, VIEW_RETRIES do
		local ok, result = pcall(function(): any
			return getClasses:InvokeServer()
		end)
		if ok and type(result) == "table" then
			view = result :: ClassView
			notifyChanged()
			break
		end
		if attempt < VIEW_RETRIES then
			task.wait(VIEW_RETRY_SECONDS)
		end
	end
	fetching = false
end

classesChanged.OnClientEvent:Connect(function(newView: any)
	if type(newView) == "table" then
		view = newView :: ClassView
		notifyChanged()
	end
end)

classFeedback.OnClientEvent:Connect(function(eventName: any, classId: any, value: any, code: any)
	if type(eventName) ~= "string" or type(classId) ~= "string" then
		return
	end
	local amount = if type(value) == "number" then value else 0
	local reason = if type(code) == "string" then code else ""
	local now = os.clock()
	if eventName == "TrainingOffered" then
		-- value = UserId des Lehrers
		incoming = {
			teacherUserId = amount,
			classId = classId,
			expiresAt = now + balance.training.offerSeconds,
		}
	elseif eventName == "TrainingStarted" then
		-- value = UserId des Gegenübers
		incoming = nil
		outgoing = nil
		session = {
			partnerUserId = amount,
			classId = classId,
			startedAt = now,
			total = balance.training.sessionMinutes * SECONDS_PER_MINUTE,
		}
	elseif eventName == "TrainingEnded" then
		session = nil
	end
	notifyChanged()
	for _, listener in feedbackListeners do
		local ok, err = pcall(listener, eventName, classId, amount, reason)
		if not ok then
			warn(string.format("%s Rückmeldung: %s", LOG_PREFIX, tostring(err)))
		end
	end
end)

characterChanged.OnClientEvent:Connect(function()
	if view == nil then
		task.spawn(fetchView)
	end
end)

-- Geht ein Spieler, dessen Angebot offen ist, verwerfen wir es hier; das Ende einer Sitzung meldet der Server.
Players.PlayerRemoving:Connect(function(leaving: Player)
	if incoming and incoming.teacherUserId == leaving.UserId then
		incoming = nil
		notifyChanged()
	end
	if outgoing and outgoing.studentUserId == leaving.UserId then
		outgoing = nil
		notifyChanged()
	end
end)

task.spawn(fetchView)

return ClassClient

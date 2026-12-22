--!strict
-- CraftService: Crafting im Spielerprofil (T-0029). Der Server ist allein zuständig: Der Client schickt nur
-- Absichten und Eingabe-Zeitpunkte, der Server prüft Station, Rezept, Berufsstufe und Zutaten, bewertet jeden
-- Schlag selbst (CraftSession, CraftRules) und berechnet Qualität und Berufs-XP. Zutaten werden erst beim
-- Abschluss verbraucht (bis dahin nur reserviert: eine offene Sitzung je Spieler), das Ergebnis kommt in
-- einem einzigen Inventar-Commit (InventoryService.transact), also nie als Duplikat.
-- Regeln: CraftRules/CraftSession (rein). Remotes: GetCrafting, CraftStart, CraftRound, CraftFinish.
-- Antwortcodes: notLoaded, noCharacter, noStation, tooFar, wrongStation, tooSoon, busy, noSession, expired,
-- badRound, wrongMode, tooEarly, unknownRecipe, notKnown, levelTooLow, notEnough, badCatalyst, noSpace.
-- Ereignisse (onEvent) für Effekte, Ton und UI: "Started" { player, recipeId, calm },
-- "StrikeResolved" { player, round, hit, points, plausible }, "Crafted" { player, recipeId, quality, itemId,
-- score, levelsGained }, "Aborted" { player, recipeId }, "Anomaly" { player, kind, detail }.
-- Platzhalter-Stationen (einfache Quader mit ProximityPrompt) stehen in Workspace.CraftStations.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local CraftRules = require(ReplicatedStorage.Shared.CraftRules)
local CraftSession = require(ReplicatedStorage.Shared.CraftSession)
local CharacterService = require(script.Parent.CharacterService)
local InventoryService = require(script.Parent.InventoryService)
local LayerWorld = require(script.Parent.LayerWorld)
local NpcWorld = require(script.Parent.NpcWorld)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[CraftService]"
local STATION_COLOR = Color3.fromRGB(110, 96, 84)
local SEED_MAX = 1073741823 -- 2^30 - 1
local NO_PRESS = -1

export type Listener = (eventName: string, data: { [string]: any }) -> ()

export type ProfessionView = {
	level: number,
	xp: number,
	xpToNext: number?, -- nil auf der Obergrenze
	cap: number,
	main: boolean,
}

export type CraftView = {
	professions: { [string]: ProfessionView },
	learned: { [string]: boolean },
	calm: boolean,
}

export type Result = {
	quality: string,
	e: number,
	score: number,
	bonus: number,
	catalystBonus: number,
	recipeId: string,
	itemLevel: number,
	itemId: string?,
	xp: number,
	level: number,
	levelsGained: number,
	reason: string,
}

local CraftService = {}

local config: CraftRules.Config? = nil
local sessions: { [Player]: CraftSession.Session } = {}
local lastStart: { [Player]: number } = {}
local streaks: { [Player]: number } = {}
local listeners: { Listener } = {}
local nextSessionId = 0
local started = false
local stationFolderName = "CraftStations"
local promptName = "CraftPrompt"
local random = Random.new()

local function dataModule(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getConfig(): CraftRules.Config
	return assert(config, "CraftService.start wurde nicht aufgerufen")
end

local function emit(eventName: string, data: { [string]: any })
	for _, listener in table.clone(listeners) do
		task.spawn(listener, eventName, data)
	end
end

-- Profilzugriff ---------------------------------------------------------------------------------------------

-- profile.crafting mit allen Teilen (legt fehlende Teile an; ein beschädigtes Feld wird nie überschrieben).
local function craftingTable(data: any): any?
	if data.crafting == nil then
		data.crafting = {}
	end
	local crafting = data.crafting
	if type(crafting) ~= "table" then
		return nil
	end
	if crafting.professions == nil then
		crafting.professions = {}
	end
	if crafting.recipes == nil then
		crafting.recipes = {}
	end
	if crafting.calm == nil then
		crafting.calm = false
	end
	return crafting
end

local function rootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root.Position
	end
	return nil
end

-- Plätze der Werkbänke dieses Servers (data/world/layerNpcs.json, T-0037), je Ebene einer; ohne Eintrag keine Station.
local stationSpots: { NpcWorld.Spot } = {}

-- Öffentliche API -------------------------------------------------------------------------------------------

function CraftService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

function CraftService.getConfig(): CraftRules.Config
	return getConfig()
end

function CraftService.getView(player: Player): CraftView?
	local data: any = PlayerData.get(player)
	if data == nil then
		return nil
	end
	local cfg = getConfig()
	local crafting = CraftRules.fromProfile(data)
	local professions: { [string]: ProfessionView } = {}
	for _, id in cfg.professions do
		local progress = CraftRules.progressOf(cfg, crafting, id)
		local cap = CraftRules.levelCap(cfg, progress.main)
		professions[id] = {
			level = progress.level,
			xp = progress.xp,
			xpToNext = if progress.level < cap
				then CraftRules.xpToNext(cfg, progress.level)
				else nil,
			cap = cap,
			main = progress.main,
		}
	end
	return {
		professions = professions,
		learned = table.clone(crafting.recipes),
		calm = crafting.calm,
	}
end

-- Rezept lernen (Berufslehrer, Beute, Schriftrolle: später). Rückgabe: (ok, code).
function CraftService.learnRecipe(player: Player, recipeId: string): (boolean, string)
	local data: any = PlayerData.get(player)
	if data == nil then
		return false, "notLoaded"
	end
	if getConfig().recipes[recipeId] == nil then
		return false, "unknownRecipe"
	end
	local crafting = craftingTable(data)
	if crafting == nil then
		return false, "notLoaded"
	end
	crafting.recipes[recipeId] = true
	return true, "ok"
end

-- Abschluss -------------------------------------------------------------------------------------------------

-- Verbraucht die Zutaten, erzeugt den Gegenstand und bucht die Berufs-XP. Rückgabe: (Ergebnis, "ok") oder
-- (nil, Code); bei einem Fehler bleiben die Zutaten erhalten. Die Sitzung endet in jedem Fall.
local function finalize(
	player: Player,
	session: CraftSession.Session,
	reason: string
): (Result?, string)
	sessions[player] = nil
	local cfg = getConfig()
	local items = InventoryService.getItemConfig()
	local data: any = PlayerData.get(player)
	local recipe = cfg.recipes[session.recipeId]
	if data == nil or recipe == nil then
		return nil, "notLoaded"
	end
	local crafting = craftingTable(data)
	if crafting == nil then
		return nil, "notLoaded"
	end
	local progress = CraftRules.progressOf(cfg, CraftRules.fromProfile(data), recipe.profession)
	local score = CraftSession.score(cfg, session)
	local catalystKey = if session.catalystId
		then CraftRules.catalystKey(items, session.catalystId)
		else nil
	local quality = CraftRules.quality(cfg, {
		minigameScore = score,
		professionLevel = progress.level,
		recipeLevel = recipe.recipeLevel,
		catalyst = catalystKey,
		coreRecipe = false, -- Kernrezepte sind nicht Teil des MVP
		isMain = progress.main,
	})
	local product, productError = CraftRules.product(items, recipe, quality.tier)
	if product == nil then
		warn(string.format("%s Gegenstand nicht erzeugbar: %s", LOG_PREFIX, tostring(productError)))
		return nil, "unknownRecipe"
	end

	local itemId: string? = nil
	local ok, code = InventoryService.transact(player, function(state, cfgItems)
		local result, resultCode, id =
			CraftRules.settle(cfgItems, state, recipe, session.catalystId, product)
		itemId = id
		return result, resultCode
	end)
	if not ok then
		return nil, code
	end

	local gainedXp = CraftRules.craftXp(cfg, recipe.recipeLevel, progress.level)
	local advanced, levelsGained = CraftRules.addXp(cfg, progress, gainedXp)
	crafting.professions[recipe.profession] =
		{ level = advanced.level, xp = advanced.xp, main = advanced.main }

	local result: Result = {
		quality = quality.tier,
		e = quality.e,
		score = score,
		bonus = quality.bonus,
		catalystBonus = quality.catalystBonus,
		recipeId = recipe.id,
		itemLevel = recipe.itemLevel,
		itemId = itemId,
		xp = gainedXp,
		level = advanced.level,
		levelsGained = levelsGained,
		reason = reason,
	}
	emit("Crafted", {
		player = player,
		recipeId = recipe.id,
		quality = quality.tier,
		itemId = itemId,
		score = score,
		levelsGained = levelsGained,
	})
	return result, "ok"
end

-- Meldung bei Auffälligkeiten (nur Protokoll und Ereignis, keine automatische Strafe; Spec Schritt 7).
local function noteAnomaly(player: Player, kind: string, detail: string)
	warn(
		string.format("%s Auffälligkeit von %d: %s (%s)", LOG_PREFIX, player.UserId, kind, detail)
	)
	emit("Anomaly", { player = player, kind = kind, detail = detail })
end

-- Beendet eine Sitzung mit den bisherigen Schlägen. Ohne einen gewerteten Schlag (oder im Ruhigen Modus
-- vor dem Ablauf) wird verworfen: nichts verbraucht, nichts erzeugt.
local function closeOut(
	player: Player,
	session: CraftSession.Session,
	reason: string
): (Result?, string)
	if session.calm or #session.points == 0 then
		sessions[player] = nil
		emit("Aborted", { player = player, recipeId = session.recipeId })
		return nil, "aborted"
	end
	local previous = streaks[player] or 0
	streaks[player] = CraftSession.coreStreak(session, previous)
	if streaks[player] >= getConfig().anomalyStreak then
		noteAnomaly(player, "coreStreak", tostring(streaks[player]))
	end
	return finalize(player, session, reason)
end

-- Starten und Schläge ---------------------------------------------------------------------------------------

export type StartInfo = {
	sessionId: number,
	recipeId: string,
	stationId: string,
	calm: boolean,
	strikes: number,
	pendulumSeconds: number,
	zoneWidth: number,
	coreWidth: number,
	nearMargin: number,
	roundSeconds: number,
	firstZone: number,
	calmSeconds: number,
	expireSeconds: number,
}

function CraftService.begin(
	player: Player,
	stationId: string,
	recipeId: string,
	calm: boolean,
	catalystId: string?
): (boolean, string, StartInfo?)
	local cfg = getConfig()
	local data: any = PlayerData.get(player)
	if data == nil then
		return false, "notLoaded", nil
	end
	if CharacterService.get(player) == nil then
		return false, "noCharacter", nil
	end
	local station = cfg.stations[stationId]
	local position = rootPosition(player)
	local placed, near = false, false
	for _, spot in stationSpots do
		if spot.id == stationId then
			placed = true
			if position ~= nil and (position - spot.position).Magnitude <= cfg.reachStuds then
				near = true
				break
			end
		end
	end
	if station == nil or not placed then
		return false, "noStation", nil
	end
	if not near then
		return false, "tooFar", nil
	end
	local recipe = cfg.recipes[recipeId]
	if recipe ~= nil and recipe.profession ~= station.profession then
		return false, "wrongStation", nil
	end
	local now = os.clock()
	local last = lastStart[player]
	if last ~= nil and now - last < cfg.minSecondsBetweenStarts then
		return false, "tooSoon", nil
	end
	local open = sessions[player]
	if open ~= nil then
		if not CraftSession.isExpired(open, now) then
			return false, "busy", nil
		end
		closeOut(player, open, "expired")
	end

	local state = InventoryService.getState(player)
	local crafting = craftingTable(data)
	if state == nil or crafting == nil then
		return false, "notLoaded", nil
	end
	local checked, code = CraftRules.checkStart(
		cfg,
		InventoryService.getItemConfig(),
		CraftRules.fromProfile(data),
		state,
		recipeId,
		catalystId
	)
	if checked == nil then
		return false, code, nil
	end

	lastStart[player] = now
	nextSessionId += 1
	local session = CraftSession.new(cfg, checked, {
		id = nextSessionId,
		stationId = stationId,
		calm = calm,
		seed = random:NextInteger(1, SEED_MAX),
		now = now,
		catalystId = catalystId,
	})
	sessions[player] = session
	crafting.calm = calm
	emit("Started", { player = player, recipeId = recipeId, calm = calm })
	return true,
		"ok",
		{
			sessionId = session.id,
			recipeId = recipeId,
			stationId = stationId,
			calm = calm,
			strikes = session.params.strikes,
			pendulumSeconds = session.params.pendulumSeconds,
			zoneWidth = session.params.zoneWidth,
			coreWidth = session.params.coreWidth,
			nearMargin = session.params.nearMargin,
			roundSeconds = session.params.roundSeconds,
			firstZone = CraftSession.currentZone(cfg, session),
			calmSeconds = cfg.calmSeconds,
			expireSeconds = cfg.expireSeconds,
		}
end

export type RoundInfo = {
	hit: string,
	points: number,
	plausible: boolean,
	nextZone: number?,
	done: boolean,
	result: Result?,
}

local function openSession(player: Player, sessionId: number): CraftSession.Session?
	local session = sessions[player]
	if session == nil or session.id ~= sessionId then
		return nil -- fremde oder alte Sitzungs-Id zählt nie
	end
	return session
end

-- pressMs: Zeitpunkt der ersten Eingabe (-1 = keine), pressCount: Anzahl Eingaben des Schlags.
function CraftService.round(
	player: Player,
	sessionId: number,
	round: number,
	pressMs: number,
	pressCount: number
): (boolean, string, RoundInfo?)
	local session = openSession(player, sessionId)
	if session == nil then
		return false, "noSession", nil
	end
	local ok, code, detail = CraftSession.submitRound(
		getConfig(),
		session,
		round,
		if pressMs == NO_PRESS then nil else pressMs,
		pressCount,
		os.clock(),
		player:GetNetworkPing()
	)
	if code == "expired" then
		closeOut(player, session, "expired")
		return false, "expired", nil
	end
	if not ok or detail == nil then
		return false, code, nil
	end
	local judgement = detail.judgement
	emit("StrikeResolved", {
		player = player,
		round = round,
		hit = judgement.hit,
		points = judgement.points,
		plausible = judgement.plausible,
	})
	if not judgement.plausible then
		noteAnomaly(player, judgement.reason or "implausible", string.format("round %d", round))
	end
	local result: Result? = nil
	if detail.done then
		local finalResult, finalCode = closeOut(player, session, "completed")
		if finalResult == nil then
			return false, finalCode, nil
		end
		result = finalResult
	end
	return true,
		"ok",
		{
			hit = judgement.hit,
			points = judgement.points,
			plausible = judgement.plausible,
			nextZone = detail.nextZone,
			done = detail.done,
			result = result,
		}
end

-- Ruhiger Modus abschließen (abort = false) oder abbrechen (abort = true).
function CraftService.finish(
	player: Player,
	sessionId: number,
	abort: boolean
): (boolean, string, Result?)
	local session = openSession(player, sessionId)
	if session == nil then
		return false, "noSession", nil
	end
	if abort then
		local result, code = closeOut(player, session, "aborted")
		if result == nil then
			return code == "aborted", code, nil
		end
		return true, "ok", result
	end
	local ok, code = CraftSession.finishCalm(getConfig(), session, os.clock())
	if not ok then
		if code == "expired" then
			sessions[player] = nil
		end
		return false, code, nil
	end
	local result, resultCode = finalize(player, session, "completed")
	if result == nil then
		return false, resultCode, nil
	end
	return true, "ok", result
end

-- Stationen in der Welt (Platzhalter) ---------------------------------------------------------------------

local function buildStations(mvp: any)
	local old = Workspace:FindFirstChild(stationFolderName)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = stationFolderName
	local body = mvp.service.stationBody
	for _, spot in stationSpots do
		local station = getConfig().stations[spot.id]
		local at = spot.position
		local layerName = LayerWorld.folderName(spot.layer)
		local layerFolder = folder:FindFirstChild(layerName)
		if layerFolder == nil then
			layerFolder = Instance.new("Folder")
			layerFolder.Name = layerName
			layerFolder.Parent = folder
		end
		local model = Instance.new("Model")
		model.Name = station.id
		local part = Instance.new("Part")
		part.Name = "Body"
		part.Size = Vector3.new(body.width, body.height, body.depth)
		part.Anchored = true
		part.Color = STATION_COLOR
		part.Material = Enum.Material.Slate
		part.Position = at + Vector3.new(0, body.height / 2, 0)
		part.Parent = model
		model.PrimaryPart = part
		model:SetAttribute("StationId", station.id)
		model:SetAttribute("NameKey", station.nameKey)
		model:SetAttribute("Profession", station.profession)
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = promptName
		prompt.ActionText = "" -- Beschriftung setzt der Client (UiText)
		prompt.MaxActivationDistance = getConfig().reachStuds
		prompt.RequiresLineOfSight = false
		prompt.Parent = part
		model.Parent = layerFolder
	end
	folder.Parent = Workspace
end

-- Start -------------------------------------------------------------------------------------------------------

-- Lädt und prüft die Daten, legt Handler und Platzhalter-Stationen an. Einmal aus Bootstrap aufrufen, nach
-- InventoryService. Fehlerhafte Daten brechen den Serverstart ab.
function CraftService.start(): ()
	assert(not started, "CraftService.start wurde zweimal aufgerufen")
	started = true
	local mvp = dataModule("balance", "craftingMvp")
	local loaded, loadError = CraftRules.load({
		crafting = dataModule("balance", "crafting"),
		mvp = mvp,
		recipes = dataModule("items", "recipes"),
	}, InventoryService.getItemConfig())
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(loadError)), 0)
	end
	config = loaded
	stationFolderName = mvp.service.stationFolder
	promptName = mvp.service.promptName

	RemoteGateway.on("GetCrafting", function(player: Player): ...any
		local view = CraftService.getView(player)
		return view ~= nil, if view then "ok" else "notLoaded", view
	end)
	RemoteGateway.on("CraftStart", function(player: Player, ...: any): ...any
		local stationId: string, recipeId: string, calm: boolean, catalystId: string? = ...
		return CraftService.begin(player, stationId, recipeId, calm, catalystId)
	end)
	RemoteGateway.on("CraftRound", function(player: Player, ...: any): ...any
		local sessionId: number, round: number, pressMs: number, pressCount: number = ...
		return CraftService.round(player, sessionId, round, pressMs, pressCount)
	end)
	RemoteGateway.on("CraftFinish", function(player: Player, ...: any): ...any
		local sessionId: number, abort: boolean = ...
		return CraftService.finish(player, sessionId, abort)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		-- Das Profil ist beim Verlassen schon freigegeben: nichts verbraucht, nichts erzeugt (nur reserviert).
		sessions[player] = nil
		lastStart[player] = nil
		streaks[player] = nil
	end)

	-- Verfallene Sitzungen werten (ein Abbruch durch Nichtstun bringt keinen Vorteil, siehe closeOut).
	task.spawn(function()
		while true do
			task.wait(mvp.service.sweepIntervalSeconds)
			local now = os.clock()
			for player, session in table.clone(sessions) do
				if CraftSession.isExpired(session, now) then
					closeOut(player, session, "expired")
				end
			end
		end
	end)

	local knownStations: { [string]: boolean } = {}
	for stationId in loaded.stations do
		knownStations[stationId] = true
	end
	stationSpots = NpcWorld.positions(nil, knownStations).stations
	buildStations(mvp)
end

return CraftService

--!strict
-- CharacterService: Charakter im Spielerprofil (T-0017, Logik-Teil). Der Server ist allein zuständig:
-- Erstellen, Statpunkte verteilen, Erfahrung vergeben, Umverteilen. Alle Regeln liegen in den reinen Modulen
-- (ReplicatedStorage.Shared.CharacterRules und Co.); dieses Modul verbindet sie mit Profil und Remotes.
-- Remotes und Antwortcodes: design/tech/architecture.md, Abschnitt „Charakter“.
-- Der Charakter liegt in ProfileData.character; fehlt er, ist die Charaktererstellung noch offen.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local EquipmentStats = require(ReplicatedStorage.Shared.EquipmentStats)
local Progression = require(ReplicatedStorage.Shared.Progression)
local RaceRules = require(ReplicatedStorage.Shared.RaceRules)
local StatRules = require(ReplicatedStorage.Shared.StatRules)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGateway = require(script.Parent.RemoteGateway)

local LOG_PREFIX = "[CharacterService]"

-- Was der Client sieht (Antwort von GetCharacter und Inhalt von CharacterChanged).
export type CharacterView = {
	race: string,
	startClass: string,
	level: number,
	xp: number,
	xpToNext: number?, -- nil auf der Höchststufe
	freePoints: number,
	allocated: StatRules.Attributes,
	attributes: StatRules.Attributes, -- Startwert + verteilt
	classPointsPending: number,
	accessories: { RaceRules.Accessory }, -- Datenhaken fürs Rassen-Zubehör
}

local CharacterService = {}

local rules: CharacterRules.Rules? = nil
local started = false
local profileProvider: ((player: Player) -> CharacterRules.ClassProfile?)? = nil
local gearProvider: ((player: Player) -> EquipmentStats.Gear?)? = nil
local gearListeners: { (player: Player) -> () } = {}

local function balanceModule(folder: string, name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild(folder):WaitForChild(name)
	return require(module :: ModuleScript)
end

local function getRules(): CharacterRules.Rules
	return assert(rules, "CharacterService.start wurde nicht aufgerufen")
end

-- Ansicht eines gültigen Charakters für den Client.
local function toView(character: CharacterRules.CharacterData): CharacterView
	local r = getRules()
	return {
		race = character.race,
		startClass = character.startClass,
		level = character.level,
		xp = character.xp,
		xpToNext = Progression.xpToNext(r.progression, character.level),
		freePoints = character.freePoints,
		allocated = table.clone(character.allocated),
		attributes = CharacterRules.attributes(r, character),
		classPointsPending = character.classPointsPending,
		accessories = RaceRules.accessories(r.races, character.race) or {},
	}
end

-- Liefert den geprüften Charakter eines Spielers samt Profil. Zweiter Wert: Antwortcode bei Fehlern
-- ("notLoaded", "noCharacter", "corrupt"). Ein beschädigter Datensatz wird nie verändert.
local function lookup(player: Player): (CharacterRules.CharacterData?, any?, string?)
	local data = PlayerData.get(player)
	if data == nil then
		return nil, nil, "notLoaded"
	end
	if data.character == nil then
		return nil, data, "noCharacter"
	end
	local problem = CharacterRules.validate(getRules(), data.character)
	if problem then
		warn(
			string.format("%s Charakter von %d beschädigt: %s", LOG_PREFIX, player.UserId, problem)
		)
		return nil, data, "corrupt"
	end
	return data.character, data, nil
end

local function push(player: Player, character: CharacterRules.CharacterData)
	RemoteGateway.fireClient("CharacterChanged", player, toView(character))
end

-- Charakter eines Spielers (nur lesen), nil wenn nicht geladen, nicht erstellt oder beschädigt.
function CharacterService.get(player: Player): CharacterRules.CharacterData?
	local character = lookup(player)
	return character
end

-- Ansicht eines Spielers, wie sie der Client bekommt; nil wie bei get.
function CharacterService.getView(player: Player): CharacterView?
	local character = lookup(player)
	if character == nil then
		return nil
	end
	return toView(character)
end

-- Rassen-Zubehör, das am Avatar des Spielers sichtbar sein soll (Datenhaken, keine Modelle).
function CharacterService.accessories(player: Player): { RaceRules.Accessory }
	local character = lookup(player)
	if character == nil then
		return {}
	end
	return RaceRules.accessories(getRules().races, character.race) or {}
end

-- Meldet den Anbieter der Ausrüstungswerte (InventoryService, T-0054). Ein Anbieter statt eines require, weil
-- CombatService den InventoryService nicht laden darf (Zyklus über ClassService).
function CharacterService.setGearProvider(provider: ((player: Player) -> EquipmentStats.Gear?)?): ()
	gearProvider = provider
end

-- Werte der angelegten Ausrüstung, immer frisch berechnet; nil ohne Anbieter oder ohne Charakter.
function CharacterService.gear(player: Player): EquipmentStats.Gear?
	local provider = gearProvider
	if provider == nil then
		return nil
	end
	return provider(player)
end

-- Ausrüstung oder Inventar haben sich geändert (InventoryService); Zuhörer übernehmen die Werte sofort.
function CharacterService.onGearChanged(listener: (player: Player) -> ()): ()
	table.insert(gearListeners, listener)
end

function CharacterService.gearChanged(player: Player): ()
	for _, listener in gearListeners do
		task.spawn(listener, player)
	end
end

-- Meldet den Anbieter des Klassenprofils (Hauptklasse: Attributbonus, LP-Faktor, Rüstungsart, Passive).
-- Setzt ClassService beim Start; ohne Anbieter gilt die Startklasse ohne Bonus (T-0033).
function CharacterService.setClassProfileProvider(provider: (
	(player: Player) -> CharacterRules.ClassProfile?
)?): ()
	profileProvider = provider
end

-- Wirkung der Hauptklasse auf die Werte des Spielers; nil ohne Anbieter oder ohne gültige Klassensammlung.
function CharacterService.classProfile(player: Player): CharacterRules.ClassProfile?
	local provider = profileProvider
	if provider == nil then
		return nil
	end
	return provider(player)
end

-- Abgeleitete Werte (ohne Ausrüstung) des Spielers mit der Wirkung der Hauptklasse, siehe
-- CharacterRules.summary.
function CharacterService.summary(player: Player): CharacterRules.Summary?
	local character = lookup(player)
	if character == nil then
		return nil
	end
	return CharacterRules.summary(getRules(), character, nil, CharacterService.classProfile(player))
end

-- Erstellt den Charakter: genau einmal je Profil, nur Startklassen. Antwort (ok, code):
-- "ok", "notLoaded", "alreadyCreated", "unknownRace", "unknownClass".
function CharacterService.create(player: Player, raceId: string, classId: string): (boolean, string)
	local data = PlayerData.get(player)
	if data == nil then
		return false, "notLoaded"
	end
	if data.character ~= nil then
		return false, "alreadyCreated"
	end
	local character, err = CharacterRules.create(getRules(), raceId, classId, os.time())
	if character == nil then
		return false, err or "invalid"
	end
	data.character = character
	push(player, character)
	-- Sofort sichern: Rasse und Klasse sind endgültig.
	task.spawn(PlayerData.save, player)
	return true, "ok"
end

-- Verteilt Statpunkte; request = zusätzliche Punkte je Attribut-Id. Antwort (ok, code):
-- "ok", "notLoaded", "noCharacter", "corrupt", "invalidRequest", "nothingToAllocate", "noPoints", "cap".
function CharacterService.allocate(player: Player, request: StatRules.Attributes): (boolean, string)
	local character, data, problem = lookup(player)
	if character == nil or data == nil then
		return false, problem or "notLoaded"
	end
	local updated, err = CharacterRules.allocate(getRules(), character, request)
	if updated == nil then
		return false, err or "invalidRequest"
	end
	data.character = updated
	push(player, updated)
	return true, "ok"
end

-- Vergibt Erfahrung (nur serverseitig aufrufen: Kämpfe, Aufgaben, Bosse). amount: ganze Zahl >= 0.
-- Bei einem Aufstieg wird sofort gespeichert. Rückgabe: Ergebnis oder (nil, Code).
function CharacterService.grantXp(
	player: Player,
	amount: number
): (CharacterRules.AddXpResult?, string?)
	local character, data, problem = lookup(player)
	if character == nil or data == nil then
		return nil, problem or "notLoaded"
	end
	local result, err = CharacterRules.addXp(getRules(), character, amount)
	if result == nil then
		return nil, err or "invalid"
	end
	data.character = result.character
	push(player, result.character)
	if result.levelsGained > 0 then
		task.spawn(PlayerData.save, player)
	end
	return result, nil
end

-- Verteilt alle Punkte neu: kostet Gold (data.gold) nach stats.json, mit 24-h-Sperre. Noch an keine
-- Bedienung angeschlossen (Ort des Umverteilens entscheidet das UI-Ticket). Antwort (ok, code):
-- "ok", "notLoaded", "noCharacter", "corrupt", "noGold", "cooldown", "invalid".
function CharacterService.respec(player: Player): (boolean, string)
	local character, data, problem = lookup(player)
	if character == nil or data == nil then
		return false, problem or "notLoaded"
	end
	local result, err = CharacterRules.respec(getRules(), character, data.gold, os.time())
	if result == nil then
		return false, err or "invalid"
	end
	data.gold -= result.cost
	data.character = result.character
	push(player, result.character)
	task.spawn(PlayerData.save, player)
	return true, "ok"
end

-- Lädt und prüft die Balancing-Daten, registriert die Remote-Handler. Einmal aus Bootstrap aufrufen,
-- nach RemoteGateway.start. Fehlerhafte Daten brechen den Serverstart mit Fehlermeldung ab.
function CharacterService.start(): ()
	assert(not started, "CharacterService.start wurde zweimal aufgerufen")
	started = true

	local loaded, loadError = CharacterRules.load({
		stats = balanceModule("balance", "stats"),
		progression = balanceModule("balance", "progression"),
		races = balanceModule("balance", "races"),
		raceAccessories = balanceModule("balance", "raceAccessories"),
		classes = balanceModule("balance", "classes"),
		skillCast = balanceModule("balance", "skillCast"),
	})
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(loadError)), 0)
	end
	rules = loaded
	local activeRules: CharacterRules.Rules = loaded

	RemoteGateway.on("CreateCharacter", function(player: Player, ...: any): ...any
		local raceId, classId = ...
		return CharacterService.create(player, raceId, classId)
	end)

	RemoteGateway.on("AllocateStats", function(player: Player, ...: any): ...any
		local args = table.pack(...)
		local request: StatRules.Attributes = {}
		for index, id in activeRules.stats.attributes do
			request[id] = args[index]
		end
		return CharacterService.allocate(player, request)
	end)

	RemoteGateway.on("GetCharacter", function(player: Player): ...any
		return CharacterService.getView(player)
	end)

	-- Erster Stand nach dem Laden des Profils (ohne Charakter bleibt der Client still: Erstellung offen).
	PlayerData.onLoaded(function(player: Player)
		local character = lookup(player)
		if character then
			push(player, character)
		end
	end)
end

return CharacterService

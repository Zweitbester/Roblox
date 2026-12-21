--!strict
-- CharacterCreation: Steuerung der Charaktererstellung (T-0017, UI-Teil). Fragt beim Beitritt den Charakter
-- beim Server ab; ohne Charakter erscheint der Erstellungsbildschirm (ui/CharacterCreationView).
-- Nur Darstellung und Navigation: Rasse und Klasse bestätigt der Server (CreateCharacter).
-- Ablauf und Wireframe: design/ui/character-creation.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterCreationView = require(script.Parent.ui.CharacterCreationView)

local LOG_PREFIX = "[CharacterCreation]"
local LOOKUP_ATTEMPTS = 3 -- GetCharacter: nil heißt "kein Charakter" oder "Profil lädt noch"
local LOOKUP_PAUSE_SECONDS = 1.5 -- über der Rate-Grenze von GetCharacter (1/s)

local function balance(name: string): any
	local module = ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name)
	return require(module :: ModuleScript)
end

local rules, loadError = CharacterRules.load({
	stats = balance("stats"),
	progression = balance("progression"),
	races = balance("races"),
	raceAccessories = balance("raceAccessories"),
	classes = balance("classes"),
	skillCast = balance("skillCast"),
})
if rules == nil then
	warn(string.format("%s Balancing-Daten ungültig: %s", LOG_PREFIX, tostring(loadError)))
	return
end

local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getCharacter = remotes:WaitForChild("GetCharacter") :: RemoteFunction
local createCharacter = remotes:WaitForChild("CreateCharacter") :: RemoteFunction
local characterChanged = remotes:WaitForChild("CharacterChanged") :: RemoteEvent

local hasCharacter = false
local view: CharacterCreationView.View? = nil

local function characterExists()
	hasCharacter = true
	if view then
		view.hide()
	end
end

-- Antwortcodes des Servers; keine Antwort (Fehler, Ratenlimit) = "noResponse".
local function confirm(raceId: string, classId: string): (boolean, string)
	local invoked, ok, code = pcall(function(): (any, any)
		return createCharacter:InvokeServer(raceId, classId)
	end)
	if not invoked or type(ok) ~= "boolean" or type(code) ~= "string" then
		return false, "noResponse"
	end
	if ok or code == "alreadyCreated" then
		characterExists()
		return true, "ok"
	end
	return false, code
end

characterChanged.OnClientEvent:Connect(characterExists)

view = CharacterCreationView.new(rules, confirm)

for attempt = 1, LOOKUP_ATTEMPTS do
	if hasCharacter then
		return
	end
	local invoked, character = pcall(function(): any
		return getCharacter:InvokeServer()
	end)
	if invoked and character ~= nil then
		characterExists()
		return
	end
	if attempt < LOOKUP_ATTEMPTS then
		task.wait(LOOKUP_PAUSE_SECONDS)
	end
end

if not hasCharacter and view then
	view.show()
end

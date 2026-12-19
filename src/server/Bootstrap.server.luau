--!strict
-- Bootstrap: startet die gemeinsamen Server-Dienste in fester Reihenfolge (T-0016).
-- 1. Place-Rolle bestimmen (data/world/places.json, PlaceId), 2. Remotes anlegen, 3. Spielerprofile,
-- 4. Charakter (T-0017: Regeln aus data/balance/, Handler für die Charakter-Remotes), 5. Kampf (T-0018),
-- 6. Klassen (T-0028), 7. Skills (T-0019; nutzt die aktiven Klassen).
-- Details: design/tech/architecture.md, Abschnitte „Places“, „Remotes“, „Spielerprofil“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)
local RemoteDefinitions = require(ReplicatedStorage.Shared.RemoteDefinitions)
local CharacterService = require(script.Parent.CharacterService)
local ClassService = require(script.Parent.ClassService)
local CombatService = require(script.Parent.CombatService)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGateway = require(script.Parent.RemoteGateway)
local SkillService = require(script.Parent.SkillService)

local LOG_PREFIX = "[Bootstrap]"

local placeTable, placeError = PlaceRules.load(require(ReplicatedStorage.Data.world.places) :: any)
if placeTable == nil then
	error(string.format("%s %s", LOG_PREFIX, tostring(placeError)), 0)
end
local place = PlaceRules.resolve(placeTable, game.PlaceId)
print(string.format("%s Place-Rolle: %s (Thema %d)", LOG_PREFIX, place.id, place.theme))

RemoteGateway.start(RemoteDefinitions)
PlayerData.start()
CharacterService.start()
CombatService.start()
ClassService.start()
SkillService.start()

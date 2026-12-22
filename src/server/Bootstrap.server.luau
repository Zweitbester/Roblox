--!strict
-- Bootstrap: startet die gemeinsamen Server-Dienste in fester Reihenfolge (T-0016).
-- 1. Place-Rolle bestimmen (data/world/places.json, PlaceId), 2. Remotes anlegen, 3. Spielerprofile,
-- 3b. Ebenen und Spielerplätze (T-0053, LayerWorld; die Welt baut LevelBuilder.server),
-- 4. Charakter (T-0017: Regeln aus data/balance/, Handler für die Charakter-Remotes), 5. Kampf (T-0018),
-- 6. Klassen (T-0028), 6b. Inventar und Händler (T-0030), 6c. Crafting (T-0029), 6d. Sammeln und Veredeln (T-0036), 7. Skills (T-0019; nutzt die aktiven Klassen),
-- 8. Gegner, Tod und Boss (T-0027: Spawns, Todesregeln, Urahn Knorrmahd).
-- Details: design/tech/architecture.md, Abschnitte „Places“, „Remotes“, „Spielerprofil“.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PlaceRules = require(ReplicatedStorage.Shared.PlaceRules)
local RemoteDefinitions = require(ReplicatedStorage.Shared.RemoteDefinitions)
local CharacterService = require(script.Parent.CharacterService)
local ClassService = require(script.Parent.ClassService)
local BossService = require(script.Parent.BossService)
local CombatService = require(script.Parent.CombatService)
local ConsumableService = require(script.Parent.ConsumableService)
local CraftService = require(script.Parent.CraftService)
local DeathService = require(script.Parent.DeathService)
local ExitService = require(script.Parent.ExitService)
local GatherService = require(script.Parent.GatherService)
local InventoryService = require(script.Parent.InventoryService)
local LayerWorld = require(script.Parent.LayerWorld)
local PlayerData = require(script.Parent.PlayerData)
local RemoteGateway = require(script.Parent.RemoteGateway)
local SkillService = require(script.Parent.SkillService)
local SpawnService = require(script.Parent.SpawnService)

local LOG_PREFIX = "[Bootstrap]"

local placeTable, placeError = PlaceRules.load(require(ReplicatedStorage.Data.world.places) :: any)
if placeTable == nil then
	error(string.format("%s %s", LOG_PREFIX, tostring(placeError)), 0)
end
local place = PlaceRules.resolve(placeTable, game.PlaceId)
print(string.format("%s Place-Rolle: %s (Thema %d)", LOG_PREFIX, place.id, place.theme))

RemoteGateway.start(RemoteDefinitions)
PlayerData.start()
LayerWorld.start()
CharacterService.start()
CombatService.start()
ClassService.start()
InventoryService.start()
CraftService.start()
GatherService.start() -- T-0036: Sammeln und Veredeln, nach den Werkbänken
SkillService.start()
ConsumableService.start() -- T-0055: braucht Inventar, Kampf und Skills
SpawnService.start()
DeathService.start()
BossService.start()
ExitService.start() -- T-0053: Ausgänge, Rand; nach LayerWorld und BossService

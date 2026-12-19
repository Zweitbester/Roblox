--!strict
-- SpawnService: setzt die Gegner in die Welt (T-0027). Quellen:
--  * Marker `MonsterSpawn` (Zeichen M) und `Hort` (Zeichen H) im gebauten Level (Tags aus KitMapping);
--  * Gegnerarten je Zone: data/world/layerMonsters.json (T-0025); ohne Zone wählt ForestRules.pickFor
--    nach Ebene aus data/balance/forestMonsters.json;
--  * Test-Puppen aus data/balance/combat.json (dummies) im Entwicklungs-Level ohne Marker (testwelt).
-- Stufe = Ebenennummer, begrenzt auf levelMin..levelMax (ForestRules.levelFor). Gruppen erscheinen zusammen
-- (Größe zufällig), die Gruppe erscheint erst wieder, wenn alle Mitglieder tot sind (respawnSeconds).
-- Im Entwicklungs-Level (buildLayer 0) zählt encounters.json -> devLayer als Ebene.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local ZonePick = require(ReplicatedStorage.Shared.ZonePick)
local CombatService = require(script.Parent.CombatService)
local MonsterTypes = require(script.Parent.MonsterTypes)
local WorldLayer = require(script.Parent.WorldLayer)

local LOG_PREFIX = "[SpawnService]"
local LEVEL_FOLDER_NAME = "Level"
local TAG_SPAWN = "MonsterSpawn"
local TAG_HORT = "Hort"
local DUMMY_NAME_KEY = "Combat.DummyName"

type Zone = { c0: number, r0: number, c1: number, r1: number, species: { string } }

-- Ein Spawn-Platz: Ort, Auswahl der Arten, Zustand der Gruppe.
type Slot = {
	key: string,
	position: Vector3,
	species: { string },
	alive: number, -- lebende Mitglieder der aktuellen Gruppe
	level: number?, -- feste Stufe (Test-Puppen), sonst aus der Ebene
	dummy: ForestRules.MonsterDef?,
}

local SpawnService = {}

local random = Random.new()
local nextGroupId = 1
local forest: ForestRules.Config? = nil
local encounters: any = nil
local layer = 1
local slotCount = 0

local function balanceModule(name: string): any
	return require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild(name) :: ModuleScript
	)
end

-- Spalte und Reihe aus dem Namen "<Name>_<Spalte>_<Reihe>" (1-basiert wie der Parser).
local function cellOf(part: Instance): (number?, number?)
	local column, row = string.match(part.Name, "_(%d+)_(%d+)$")
	if column == nil or row == nil then
		return nil, nil
	end
	return tonumber(column), tonumber(row)
end

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

-- Kleinste Zone, die das Feld enthält (Zonen dürfen sich überlappen). Bei Gleichstand gewinnt die zuerst
-- genannte; `warnTies` meldet das (B-0002: gleich große Zonen sind ein Datenfehler).
local function smallestZone(zones: { Zone }, column: number, row: number, warnTies: boolean?): Zone?
	local picked, ties = ZonePick.smallest(zones, column, row)
	local zone: Zone? = picked
	if warnTies and ties > 0 then
		warn(
			string.format(
				"%s Spalte %d, Reihe %d liegt in %d gleich großen Zonen von layerMonsters.json (Ebene %d); es gilt die zuerst genannte.",
				LOG_PREFIX,
				column,
				row,
				ties + 1,
				layer
			)
		)
	end
	return zone
end

local function validSpecies(config: ForestRules.Config, list: { string }): { string }
	local result: { string } = {}
	for _, id in list do
		if config.monsters[id] ~= nil then
			table.insert(result, id)
		else
			warn(
				string.format(
					"%s Unbekannte Gegnerart %q in layerMonsters.json",
					LOG_PREFIX,
					tostring(id)
				)
			)
		end
	end
	return result
end

local spawnGroup: (slot: Slot) -> ()

-- Rückruf bei Tod eines Mitglieds: die Gruppe erscheint neu, wenn alle tot sind.
local function onMemberDied(slot: Slot, respawnSeconds: number)
	slot.alive -= 1
	if slot.alive <= 0 then
		task.delay(respawnSeconds, function()
			spawnGroup(slot)
		end)
	end
end

spawnGroup = function(slot: Slot)
	local config = assert(forest, "Wald-Regeln nicht geladen")
	local def: ForestRules.MonsterDef
	local level: number
	if slot.dummy then
		def = slot.dummy
		level = slot.level or 1
	else
		local id = slot.species[math.clamp(
			math.floor(random:NextNumber() * #slot.species) + 1,
			1,
			#slot.species
		)]
		def = config.monsters[id]
		level = ForestRules.levelFor(def, layer)
	end
	local size = if slot.dummy then 1 else ForestRules.groupSize(def, random:NextNumber())
	local groupId = nextGroupId
	nextGroupId += 1
	local hidden = ForestRules.abilityOfKind(def, "ambush") ~= nil
	slot.alive = 0
	for index = 1, size do
		local offset = Vector3.zero
		if index > 1 then
			local angle = random:NextNumber() * math.pi * 2
			local radius = random:NextNumber() * encounters.spawn.groupScatterStuds
			offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		end
		local spec: MonsterTypes.Spawn = {
			def = def,
			level = level,
			position = slot.position + offset,
			groupId = if size > 1 then groupId else nil,
			hidden = hidden,
			onDied = function(_info: MonsterTypes.DeathInfo)
				onMemberDied(slot, def.respawnSeconds)
			end,
		}
		if CombatService.spawnMonster(spec) then
			slot.alive += 1
		end
	end
	if slot.alive == 0 then
		-- Spawn nicht möglich (Dienst nicht bereit): später erneut versuchen.
		task.delay(def.respawnSeconds, function()
			spawnGroup(slot)
		end)
	end
end

local function addSlot(slots: { Slot }, slot: Slot)
	table.insert(slots, slot)
end

local function collectMarkerSlots(config: ForestRules.Config, slots: { Slot })
	local layerData: any = nil
	local monstersData: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("world"):WaitForChild("layerMonsters") :: ModuleScript
	)
	if not WorldLayer.isDevelopment() then
		layerData = monstersData.layers[tostring(layer)]
	end
	local zones: { Zone } = {}
	local hortZones: { Zone } = {}
	local hortSpecies: { string } = {}
	if layerData then
		for _, zone in layerData.zones do
			zone.species = validSpecies(config, zone.species)
			table.insert(zones, zone)
		end
		for _, zone in layerData.hort do
			table.insert(hortZones, zone)
		end
		hortSpecies = validSpecies(config, layerData.hortSpecies or {})
	end

	local function fallbackSpecies(elite: boolean): { string }
		local id = ForestRules.pickFor(config, layer, elite, random:NextNumber())
		return if id then { id } else {}
	end

	-- M-Felder
	for _, instance in CollectionService:GetTagged(TAG_SPAWN) do
		local position = positionOf(instance)
		local column, row = cellOf(instance)
		if position and instance:IsDescendantOf(Workspace) then
			local species: { string } = {}
			if column and row then
				local hort = smallestZone(hortZones, column, row)
				if hort and #hortSpecies > 0 then
					species = hortSpecies
				else
					local zone = smallestZone(zones, column, row, true)
					if zone then
						species = zone.species
					end
				end
			end
			if #species == 0 then
				species = fallbackSpecies(false)
			end
			if #species > 0 then
				addSlot(slots, {
					key = instance.Name,
					position = position,
					species = species,
					alive = 0,
				})
			end
		end
	end

	-- H-Felder in einem Hort-Bereich: jedes hortSpawnEveryCells-te Feld je Bereich bekommt eine Gruppe.
	if #hortZones > 0 and #hortSpecies > 0 then
		local perZone: { [Zone]: { { position: Vector3, column: number, row: number } } } = {}
		for _, instance in CollectionService:GetTagged(TAG_HORT) do
			local position = positionOf(instance)
			local column, row = cellOf(instance)
			if position and column and row and instance:IsDescendantOf(Workspace) then
				local zone = smallestZone(hortZones, column, row)
				if zone then
					perZone[zone] = perZone[zone] or {}
					table.insert(perZone[zone], { position = position, column = column, row = row })
				end
			end
		end
		for _, cells in perZone do
			table.sort(cells, function(a, b)
				if a.row ~= b.row then
					return a.row < b.row
				end
				return a.column < b.column
			end)
			for index = 1, #cells, encounters.spawn.hortSpawnEveryCells do
				local cell = cells[index]
				addSlot(slots, {
					key = string.format("Hort_%d_%d", cell.column, cell.row),
					position = cell.position,
					species = hortSpecies,
					alive = 0,
				})
			end
		end
	end
end

local function dummySlots(slots: { Slot })
	local combat = CombatService.combatConfig()
	local m = combat.monster
	local values: ForestRules.DummyValues = {
		aggroRange = m.aggroRange,
		attackRange = m.attackRange,
		leashDistance = m.leashDistance,
		attackIntervalSeconds = m.attackIntervalSeconds,
		moveSpeed = m.moveSpeed,
		respawnSeconds = m.respawnSeconds,
		armor = m.armor,
	}
	for index, dummy in combat.dummies do
		addSlot(slots, {
			key = string.format("Dummy_%d", index),
			position = Vector3.new(dummy.x, 0, dummy.z),
			species = {},
			alive = 0,
			level = dummy.level,
			dummy = ForestRules.dummyDef(values, dummy.elite, DUMMY_NAME_KEY),
		})
	end
end

-- Wartet auf das Level, sammelt Spawn-Plätze und setzt die ersten Gruppen. Einmal aus Bootstrap aufrufen,
-- nach CombatService.start.
function SpawnService.start(): ()
	forest = CombatService.forestConfig()
	encounters = balanceModule("encounters")
	layer = WorldLayer.current()
	task.spawn(function()
		Workspace:WaitForChild(LEVEL_FOLDER_NAME, encounters.spawn.levelWaitSeconds)
		local slots: { Slot } = {}
		collectMarkerSlots(assert(forest, "Wald-Regeln nicht geladen"), slots)
		if #slots == 0 and WorldLayer.isDevelopment() then
			dummySlots(slots)
		end
		slotCount = #slots
		for _, slot in slots do
			spawnGroup(slot)
		end
		print(string.format("%s Ebene %d: %d Spawn-Plätze.", LOG_PREFIX, layer, slotCount))
	end)
end

return SpawnService

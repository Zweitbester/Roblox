--!strict
-- SpawnService: setzt die Gegner in die Welt (T-0027). Quellen:
--  * Marker `MonsterSpawn` (Zeichen M) und `Hort` (Zeichen H) im gebauten Level (Tags aus KitMapping);
--  * Gegnerarten je Zone: data/world/layerMonsters.json (T-0025); ohne Zone wählt ForestRules.pickFor
--    nach Ebene aus data/balance/forestMonsters.json;
--  * Test-Puppen aus data/balance/combat.json (dummies) im Entwicklungs-Level ohne Marker (testwelt).
-- Stufe = Ebenennummer, begrenzt auf levelMin..levelMax (ForestRules.levelFor). Gruppen erscheinen zusammen
-- (Größe zufällig), die Gruppe erscheint erst wieder, wenn alle Mitglieder tot sind (respawnSeconds).
-- Im Entwicklungs-Level zählt encounters.json -> devLayer als Ebene.
--
-- T-0053: Plätze je Ebene. Gegner gibt es nur in „wachen“ Ebenen (LayerActivity): Die Ebene wacht auf, sobald
-- ein Spieler in ihr ist (Gruppen über mehrere Frames verteilt), und ruht nach idleDespawnSeconds ohne Spieler
-- (alle ihre Gegner verschwinden). Die Wartezeit bis zum Wiedererscheinen läuft auch im Ruhen weiter.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ForestRules = require(ReplicatedStorage.Shared.ForestRules)
local LayerActivity = require(ReplicatedStorage.Shared.LayerActivity)
local ZonePick = require(ReplicatedStorage.Shared.ZonePick)
local CombatService = require(script.Parent.CombatService)
local LayerWorld = require(script.Parent.LayerWorld)
local MonsterTypes = require(script.Parent.MonsterTypes)

local LOG_PREFIX = "[SpawnService]"
local TAG_SPAWN = "MonsterSpawn"
local TAG_HORT = "Hort"
local DUMMY_NAME_KEY = "Combat.DummyName"

type Zone = { c0: number, r0: number, c1: number, r1: number, species: { string } }

-- Ein Spawn-Platz: Ort, Auswahl der Arten, Zustand der Gruppe.
type Slot = {
	layer: number,
	key: string,
	position: Vector3,
	species: { string },
	alive: number, -- lebende Mitglieder der aktuellen Gruppe
	level: number?, -- feste Stufe (Test-Puppen), sonst aus der Ebene
	dummy: ForestRules.MonsterDef?,
	ids: { [number]: boolean }, -- Ids der lebenden Mitglieder
	readyAt: number, -- os.clock(), ab dem die nächste Gruppe erscheinen darf
	waiting: boolean, -- ein späterer Versuch ist schon geplant
}

local SpawnService = {}

local random = Random.new()
local nextGroupId = 1
local forest: ForestRules.Config? = nil
local encounters: any = nil
local slotsByLayer: { [number]: { Slot } } = {}
local awake: LayerActivity.State = {} -- wache Ebenen
local generations: { [number]: number } = {} -- zählt beim Ruhen hoch: laufendes Aufwachen bricht ab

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
-- warnLayer: bei Gleichstand warnen und diese Ebene nennen.
local function smallestZone(zones: { Zone }, column: number, row: number, warnLayer: number?): Zone?
	local picked, ties = ZonePick.smallest(zones, column, row)
	local zone: Zone? = picked
	if warnLayer and ties > 0 then
		warn(
			string.format(
				"%s Spalte %d, Reihe %d liegt in %d gleich großen Zonen von layerMonsters.json (Ebene %d); es gilt die zuerst genannte.",
				LOG_PREFIX,
				column,
				row,
				ties + 1,
				warnLayer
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

local trySpawn: (slot: Slot) -> ()

-- Nächster Versuch nach seconds (höchstens einer je Platz geplant).
local function retryLater(slot: Slot, seconds: number)
	if slot.waiting then
		return
	end
	slot.waiting = true
	task.delay(seconds, function()
		slot.waiting = false
		trySpawn(slot)
	end)
end

-- Rückruf bei Tod eines Mitglieds: die Gruppe erscheint neu, wenn alle tot sind.
local function onMemberDied(slot: Slot, id: number, respawnSeconds: number)
	slot.ids[id] = nil
	slot.alive -= 1
	if slot.alive <= 0 then
		slot.readyAt = os.clock() + respawnSeconds
		retryLater(slot, respawnSeconds)
	end
end

local function spawnGroup(slot: Slot)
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
		level = ForestRules.levelFor(def, slot.layer)
	end
	local size = if slot.dummy then 1 else ForestRules.groupSize(def, random:NextNumber())
	local groupId = nextGroupId
	nextGroupId += 1
	local hidden = ForestRules.abilityOfKind(def, "ambush") ~= nil
	slot.alive = 0
	slot.ids = {}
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
			onDied = function(info: MonsterTypes.DeathInfo)
				onMemberDied(slot, info.id, def.respawnSeconds)
			end,
		}
		local id = CombatService.spawnMonster(spec)
		if id then
			slot.ids[id] = true
			slot.alive += 1
		end
	end
	if slot.alive == 0 then
		-- Spawn nicht möglich (Dienst nicht bereit): später erneut versuchen.
		slot.readyAt = os.clock() + def.respawnSeconds
		retryLater(slot, def.respawnSeconds)
	end
end

-- Setzt die Gruppe, wenn die Ebene wach, der Platz leer und die Wartezeit um ist.
trySpawn = function(slot: Slot)
	if awake[slot.layer] == nil or slot.alive > 0 then
		return
	end
	local remaining = slot.readyAt - os.clock()
	if remaining > 0.05 then
		retryLater(slot, remaining)
		return
	end
	spawnGroup(slot)
end

local function addSlot(
	slots: { Slot },
	layer: number,
	key: string,
	position: Vector3,
	species: { string },
	level: number?,
	dummy: ForestRules.MonsterDef?
)
	table.insert(slots, {
		layer = layer,
		key = key,
		position = position,
		species = species,
		alive = 0,
		level = level,
		dummy = dummy,
		ids = {},
		readyAt = 0,
		waiting = false,
	})
end

-- Markierungen einer Ebene (direkte Kinder ihres Ordners).
local function marked(layerFolder: Instance, tag: string): { Instance }
	local list: { Instance } = {}
	for _, instance in layerFolder:GetChildren() do
		if CollectionService:HasTag(instance, tag) then
			table.insert(list, instance)
		end
	end
	return list
end

local function collectMarkerSlots(
	config: ForestRules.Config,
	layer: number,
	layerFolder: Instance,
	slots: { Slot }
)
	local layerData: any = nil
	local monstersData: any = require(
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("world"):WaitForChild("layerMonsters") :: ModuleScript
	)
	if not LayerWorld.isDevelopment() then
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
	for _, instance in marked(layerFolder, TAG_SPAWN) do
		local position = positionOf(instance)
		local column, row = cellOf(instance)
		if position then
			local species: { string } = {}
			if column and row then
				local hort = smallestZone(hortZones, column, row)
				if hort and #hortSpecies > 0 then
					species = hortSpecies
				else
					local zone = smallestZone(zones, column, row, layer)
					if zone then
						species = zone.species
					end
				end
			end
			if #species == 0 then
				species = fallbackSpecies(false)
			end
			if #species > 0 then
				addSlot(slots, layer, instance.Name, position, species)
			end
		end
	end

	-- H-Felder in einem Hort-Bereich: jedes hortSpawnEveryCells-te Feld je Bereich bekommt eine Gruppe.
	if #hortZones > 0 and #hortSpecies > 0 then
		local perZone: { [Zone]: { { position: Vector3, column: number, row: number } } } = {}
		for _, instance in marked(layerFolder, TAG_HORT) do
			local position = positionOf(instance)
			local column, row = cellOf(instance)
			if position and column and row then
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
				addSlot(
					slots,
					layer,
					string.format("Hort_%d_%d", cell.column, cell.row),
					cell.position,
					hortSpecies
				)
			end
		end
	end
end

local function dummySlots(layer: number, slots: { Slot })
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
	local offset = LayerWorld.offsetOf(layer) or Vector3.zero
	for index, dummy in combat.dummies do
		addSlot(
			slots,
			layer,
			string.format("Dummy_%d", index),
			offset + Vector3.new(dummy.x, 0, dummy.z),
			{},
			dummy.level,
			ForestRules.dummyDef(values, dummy.elite, DUMMY_NAME_KEY)
		)
	end
end

-- Alle Gegner der Ebene entfernen (ohne Tod, Erfahrung und Respawn-Wartezeit).
local function sleepLayer(layer: number)
	generations[layer] = (generations[layer] or 0) + 1
	for _, slot in slotsByLayer[layer] or {} do
		for id in slot.ids do
			CombatService.despawn(id)
		end
		slot.ids = {}
		slot.alive = 0
	end
end

-- Gruppen der Ebene setzen, spawnGroupsPerFrame je Frame.
local function wakeLayer(layer: number, perFrame: number)
	local generation = generations[layer] or 0
	for index, slot in slotsByLayer[layer] or {} do
		if (generations[layer] or 0) ~= generation then
			return
		end
		trySpawn(slot)
		if index % perFrame == 0 then
			task.wait()
		end
	end
end

local function activityLoop(config: LayerActivity.Config)
	while true do
		local wake, sleep = LayerActivity.update(
			awake,
			LayerWorld.occupied(),
			os.clock(),
			config.idleDespawnSeconds
		)
		for _, layer in sleep do
			sleepLayer(layer)
			print(string.format("%s Ebene %d ruht.", LOG_PREFIX, layer))
		end
		for _, layer in wake do
			local count = #(slotsByLayer[layer] or {})
			print(
				string.format("%s Ebene %d wacht auf (%d Spawn-Plätze).", LOG_PREFIX, layer, count)
			)
			task.spawn(wakeLayer, layer, config.spawnGroupsPerFrame)
		end
		task.wait(config.activityPollSeconds)
	end
end

-- Wartet auf die Welt, sammelt die Spawn-Plätze je Ebene und hält die belegten Ebenen wach. Einmal aus
-- Bootstrap aufrufen, nach CombatService.start und LayerWorld.start.
function SpawnService.start(): ()
	forest = CombatService.forestConfig()
	encounters = balanceModule("encounters")
	task.spawn(function()
		LayerWorld.awaitBuilt()
		local total = 0
		local perLayer: { string } = {}
		for _, layer in LayerWorld.layers() do
			local slots: { Slot } = {}
			local layerFolder = LayerWorld.folderOf(layer)
			if layerFolder then
				collectMarkerSlots(
					assert(forest, "Wald-Regeln nicht geladen"),
					layer,
					layerFolder,
					slots
				)
			end
			if #slots == 0 and LayerWorld.isDevelopment() then
				dummySlots(layer, slots)
			end
			slotsByLayer[layer] = slots
			total += #slots
			table.insert(perLayer, string.format("%d: %d", layer, #slots))
		end
		print(
			string.format(
				"%s %d Spawn-Plätze (Ebene: Anzahl %s).",
				LOG_PREFIX,
				total,
				table.concat(perLayer, ", ")
			)
		)
		activityLoop(assert(LayerWorld.activityConfig(), "LayerWorld.start wurde nicht aufgerufen"))
	end)
end

return SpawnService

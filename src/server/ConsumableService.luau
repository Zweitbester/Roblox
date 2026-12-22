--!strict
-- ConsumableService: Verbrauchsgüter benutzen (T-0055). Der Client schickt nur die Stapel-Id (Remote UseItem);
-- Besitz, Leben, Abklingzeit, Heilmenge und Verbrauch entscheidet der Server. Regeln: Shared.ConsumableRules.
-- Zwischen Prüfung, Verbrauch und Wirkung wird nie gewartet (kein yield): Ein zweiter Aufruf sieht immer den
-- neuen Stand. Schnittstelle für die UI: design/tech/architecture.md, Abschnitt „Verbrauchsgüter“.
-- Hooks: ConsumableService.onEvent meldet "ItemUsed" { player, itemId, effect, amount } für Ton und Effekte.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local ConsumableRules = require(ReplicatedStorage.Shared.ConsumableRules)
local ItemCatalog = require(ReplicatedStorage.Shared.ItemCatalog)
local CharacterService = require(script.Parent.CharacterService)
local CombatService = require(script.Parent.CombatService)
local InventoryService = require(script.Parent.InventoryService)
local RemoteGateway = require(script.Parent.RemoteGateway)
local SkillService = require(script.Parent.SkillService)

local LOG_PREFIX = "[ConsumableService]"
-- Am Player: Serverzeit, zu der die Abklingzeit der Gruppe endet (Name + Gruppe, z. B. ..._heal).
local COOLDOWN_ATTRIBUTE_PREFIX = "ItemCooldownEndsAt_"

export type Info = {
	itemId: string,
	group: string?, -- Abklinggruppe; nil, wenn der Gegenstand nicht benutzbar ist
	cooldownEndsAt: number, -- Serverzeit (Workspace:GetServerTimeNow); 0 = keine Abklingzeit
	cooldownSeconds: number, -- Dauer der Abklingzeit dieses Tranks
	count: number, -- Anzahl im Inventar nach dem Aufruf
	amount: number, -- geheilte LP bzw. erhaltenes Mana; 0 bei Ablehnung
}

type Listener = (eventName: string, data: { [string]: any }) -> ()

local ConsumableService = {}

local rules: ConsumableRules.Config? = nil
local listeners: { Listener } = {}
-- [UserId][Gruppe] = Ende (Serverzeit). Nach UserId, damit Wiederbetreten desselben Servers nichts löscht.
local cooldowns: { [number]: { [string]: number } } = {}
local started = false

function ConsumableService.onEvent(listener: Listener): ()
	table.insert(listeners, listener)
end

local function humanoidOf(player: Player): Humanoid?
	local avatar = player.Character
	local humanoid = avatar and avatar:FindFirstChildOfClass("Humanoid")
	return humanoid
end

-- Benutzt ein Stück des Stapels itemId. Rückgabe: (ok, code, Info).
function ConsumableService.use(player: Player, itemId: string): (boolean, string, Info)
	local config = assert(rules, "ConsumableService.start wurde nicht aufgerufen")
	local info: Info = {
		itemId = itemId,
		group = nil,
		cooldownEndsAt = 0,
		cooldownSeconds = 0,
		count = 0,
		amount = 0,
	}
	local state = InventoryService.getState(player)
	if state == nil then
		return false, "notLoaded", info
	end
	info.count = state.stacks[itemId] or 0
	local character = CharacterService.get(player)
	if character == nil then
		return false, "noCharacter", info
	end
	local stack = ItemCatalog.info(InventoryService.getItemConfig(), itemId)
	if stack == nil then
		return false, "invalidItem", info
	end
	local potion = ConsumableRules.potion(config, stack.kind, stack.a)
	if potion == nil or stack.tier == nil then
		return false, "notUsable", info
	end
	local now = Workspace:GetServerTimeNow()
	local own = cooldowns[player.UserId]
	local endsAt = if own then own[potion.group] else nil
	info.group = potion.group
	info.cooldownSeconds = potion.cooldownSeconds
	info.cooldownEndsAt = if endsAt and endsAt > now then endsAt else 0

	local humanoid = humanoidOf(player)
	local current, max = 0, 0
	if potion.effect == "heal" then
		if humanoid then
			current, max = humanoid.Health, humanoid.MaxHealth
		end
	else
		local mana, maxMana = SkillService.mana(player)
		if mana == nil or maxMana == nil then
			return false, "noCharacter", info
		end
		current, max = mana, maxMana
	end
	local plan, code = ConsumableRules.check(config, {
		kind = stack.kind,
		id = stack.a,
		itemLevel = ItemCatalog.consumableLevel(stack.tier),
		owned = info.count,
		alive = humanoid ~= nil and humanoid.Health > 0,
		playerLevel = character.level,
		current = current,
		max = max,
		healingFactor = CombatService.healingFactor(player),
		cooldownEndsAt = endsAt,
		now = now,
	})
	if plan == nil then
		return false, code, info
	end

	local taken, takeCode = InventoryService.takeStack(player, itemId, 1)
	if not taken then
		return false, takeCode, info
	end
	local groups = own or {}
	cooldowns[player.UserId] = groups
	groups[plan.group] = now + plan.cooldownSeconds
	player:SetAttribute(COOLDOWN_ATTRIBUTE_PREFIX .. plan.group, groups[plan.group])
	if plan.effect == "heal" then
		local target = humanoid :: Humanoid
		target.Health = math.min(target.MaxHealth, target.Health + plan.amount)
	else
		SkillService.restoreMana(player, plan.amount)
	end

	info.count -= 1
	info.cooldownEndsAt = groups[plan.group]
	info.amount = plan.amount
	for _, listener in listeners do
		task.spawn(listener, "ItemUsed", {
			player = player,
			itemId = itemId,
			effect = plan.effect,
			amount = plan.amount,
		})
	end
	return true, "ok", info
end

local function restoreAttributes(player: Player)
	for group, endsAt in cooldowns[player.UserId] or {} do
		player:SetAttribute(COOLDOWN_ATTRIBUTE_PREFIX .. group, endsAt)
	end
end

-- Lädt consumables.json und legt den Handler an. Einmal aus Bootstrap aufrufen, nach InventoryService,
-- CombatService und SkillService. Fehlerhafte Daten brechen den Serverstart ab.
function ConsumableService.start(): ()
	assert(not started, "ConsumableService.start wurde zweimal aufgerufen")
	started = true
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("consumables")
	local loaded, err = ConsumableRules.load(require(module :: ModuleScript))
	if loaded == nil then
		error(string.format("%s %s", LOG_PREFIX, tostring(err)), 0)
	end
	rules = loaded
	RemoteGateway.on("UseItem", function(player: Player, ...: any): ...any
		local itemId: string = ...
		return ConsumableService.use(player, itemId)
	end)
	Players.PlayerAdded:Connect(restoreAttributes)
end

return ConsumableService

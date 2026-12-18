--!strict
-- RemoteDefinitions: die einzige Liste aller Remotes mit ihren Prüfregeln.
-- Der Server (ServerScriptService.Server.RemoteGateway) legt daraus die Instanzen unter
-- ReplicatedStorage.Remotes an und prüft jeden Aufruf (Rate, Typ, Bereich), bevor ein Handler läuft.
-- Format und Regeln: design/tech/architecture.md, Abschnitt „Remotes“. Jede neue Remote dort eintragen.
--
-- Beispiel (nicht aktiv):
-- {
-- 	name = "VendorSell",
-- 	kind = "event",
-- 	params = {
-- 		{ kind = "string", maxLength = 40 }, -- vendorId
-- 		{ kind = "integer", min = 1, max = 200 }, -- slotIndex
-- 		{ kind = "integer", min = 1, max = 999 }, -- amount
-- 	},
-- 	rate = { burst = 5, perSecond = 2 },
-- },

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RemoteValidator = require(script.Parent.RemoteValidator)

-- Obergrenze und Anzahl der Attribute stammen aus den Balancing-Daten (data/balance/stats.json).
local statsModule = ReplicatedStorage:WaitForChild("Data")
	:WaitForChild("balance")
	:WaitForChild("stats") :: ModuleScript
local statsData: any = require(statsModule)

-- Obergrenze der Ziel-Ids im Kampf (T-0018, data/balance/combat.json).
local combatData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat") :: ModuleScript
)

local ID_MAX_LENGTH = 32 -- Bytes; Rassen- und Klassen-Ids (T-0017)

-- AllocateStats: je Attribut (Reihenfolge wie stats.json) die zusätzlichen Punkte, 0 bis Obergrenze.
local allocateParams: { RemoteValidator.ParamSpec } = {}
for _ = 1, #statsData.attributes do
	table.insert(allocateParams, {
		kind = "integer",
		min = 0,
		max = statsData.attributeCapWithoutEquipment,
	})
end

local definitions: { RemoteValidator.RemoteDefinition } = {
	-- T-0017 Charakter. Antworten (RemoteFunction): (ok: boolean, code: string); Codes in architecture.md.
	{
		name = "CreateCharacter",
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- raceId
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- classId (Startklasse)
		},
		rate = { burst = 2, perSecond = 0.5 },
	},
	{
		name = "AllocateStats",
		kind = "function",
		params = allocateParams,
		rate = { burst = 2, perSecond = 2 },
	},
	{
		name = "GetCharacter",
		kind = "function",
		params = {},
		rate = { burst = 3, perSecond = 1 },
	},
	-- Server -> Client: Charakter hat sich geändert (Argument: Ansicht des Charakters). Der Client sendet nie.
	{
		name = "CharacterChanged",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- T-0018 Kampf. Client -> Server: Absicht „Basisangriff auf Ziel“ (Ziel-Id aus dem Attribut CombatId
	-- des Gegner-Modells). Der Server prüft Charakter, Abklingzeit, Reichweite, Sichtlinie; keine Antwort.
	{
		name = "AttackIntent",
		kind = "event",
		params = {
			{ kind = "integer", min = 1, max = combatData.limits.maxTargetId }, -- targetId
		},
		rate = { burst = 5, perSecond = 10 },
	},
	-- Server -> Client: Kampf-Rückmeldung (eventName: string, targetId: number, amount: number,
	-- outcome: string). eventName: HitLanded (outcome hit/graze/crit), TargetDied, PlayerHurt (targetId 0),
	-- PlayerDied, AttackRejected (outcome = Grund). Der Client sendet nie.
	{
		name = "CombatFeedback",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
}

return definitions

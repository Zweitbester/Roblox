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

-- Slots, Rate und Obergrenze der Welt-Koordinaten der Skills (T-0019, data/balance/skills.json).
local skillsData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("skills") :: ModuleScript
)

-- Obergrenze der Menge je Anfrage und Marktrate (T-0030, data/balance/inventory.json, market.json).
local inventoryData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("inventory") :: ModuleScript
)
local marketData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("market") :: ModuleScript
)
local marketRate = marketData.limits.maxMarketActionsPerSecond

-- Obergrenze der Eingaben je Runde (T-0029, data/balance/crafting.json).
local craftingData: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("crafting") :: ModuleScript
)
local CRAFT_SESSION_ID_MAX = 1000000000 -- Sitzungs-Ids zählt der Server hoch
local CRAFT_ROUND_MAX = 10 -- größte erlaubte Schlag-/Rundennummer
local CRAFT_PRESS_MS_MAX = 60000 -- Sitzungen verfallen nach 60 s (crafting.json session.expireSeconds)

local ID_MAX_LENGTH = 32 -- Bytes; Rassen-, Klassen- und Skill-Ids (T-0017, T-0019)
local WORLD_MAX_MAGNITUDE = 100000 -- Studs: größte erlaubte Zielposition (Abstand zum Ursprung)
local ITEM_ID_MAX_LENGTH = 64 -- Bytes; Gegenstands-Ids (Klassenbücher, T-0028)
local USER_ID_MAX = 1e13 -- größte erlaubte Roblox-UserId in Anfragen (T-0028 Training)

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
	-- T-0019 Skills. Antworten der Funktionen: (ok: boolean, code: string); Codes in architecture.md.
	{
		name = "LearnSkill", -- lernt einen Skill (belegt Gedächtnispunkte; Ränge steigen durch Einsatz, T-0041)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- skillId
		},
		rate = { burst = 5, perSecond = 3 },
	},
	{
		name = "AssignSkillSlot", -- belegt einen Slot; leere skillId (oder fehlend) leert ihn
		kind = "function",
		params = {
			{ kind = "integer", min = 1, max = skillsData.maxActiveSlots }, -- slot
			{ kind = "string", maxLength = ID_MAX_LENGTH, optional = true }, -- skillId
		},
		rate = { burst = 6, perSecond = 3 },
	},
	{
		name = "ForgetSkill", -- vergisst einen gelernten Skill (gibt Gedächtnis frei; Rang und Rang-XP bleiben)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- skillId
		},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "ResetSkills", -- alle Skills vergessen (erstes Mal kostenlos, danach Gold; Ränge bleiben)
		kind = "function",
		params = {},
		rate = { burst = 1, perSecond = 0.1 },
	},
	{
		name = "GetSkills", -- aktueller Skill-Stand (SkillView) oder nil
		kind = "function",
		params = {},
		rate = { burst = 3, perSecond = 1 },
	},
	-- Server -> Client: Skill-Stand hat sich geändert (Argument: SkillView). Der Client sendet nie.
	{
		name = "SkillsChanged",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- Server -> Client: Skill hat einen neuen Rang erreicht (skillId: string, rank: number, bonusIndex: number?;
	-- bonusIndex 1..3, wenn der Rang einen Bonus freischaltet). Der Client sendet nie. (T-0041)
	{
		name = "SkillRankUp",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- Client -> Server: Absicht „Skill in Slot n einsetzen“ mit optionalem Ziel (Gegner-Id) und
	-- optionalem Zielpunkt in der Welt. Der Server prüft alles (Skill im Slot, Abklingzeit, Ressource,
	-- Reichweite, Sichtlinie, Rate); keine Antwort, Rückmeldung über SkillFeedback.
	{
		name = "UseSkill",
		kind = "event",
		params = {
			{ kind = "integer", min = 1, max = skillsData.maxActiveSlots }, -- slot
			{ kind = "integer", min = 1, max = combatData.limits.maxTargetId, optional = true }, -- targetId
			{ kind = "vector3", maxMagnitude = WORLD_MAX_MAGNITUDE, optional = true }, -- position
		},
		rate = {
			burst = skillsData.validation.maxRequestsPerSecond,
			perSecond = skillsData.validation.maxRequestsPerSecond,
		},
	},
	-- Server -> Client: Skill-Rückmeldung (eventName: string, slot: number, skillId: string,
	-- value: number, code: string). eventName: Cast (value = Abklingzeit in s), Charging (value =
	-- Aufladezeit), Cancelled, Rejected (code = Grund), Healed (value = Menge). Der Client sendet nie.
	{
		name = "SkillFeedback",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- T-0028 Klassen. Antworten der Funktionen: (ok: boolean, code: string); Codes in architecture.md.
	{
		name = "GetClasses", -- Klassensammlung (ClassView) oder nil
		kind = "function",
		params = {},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "SetClasses", -- Haupt- und Nebenklasse wählen (sub leer oder fehlend = keine)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- main
			{ kind = "string", maxLength = ID_MAX_LENGTH, optional = true }, -- sub
		},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "CombineClasses", -- zwei gemeisterte Klassen nach Rezept kombinieren
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- a
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- b
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- recipeId
		},
		rate = { burst = 2, perSecond = 0.5 },
	},
	{
		name = "ReadBook", -- ein Klassenbuch aus dem Inventar lesen (Inventar: T-0030)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ITEM_ID_MAX_LENGTH }, -- itemId
		},
		rate = { burst = 2, perSecond = 0.5 },
	},
	{
		name = "OfferTraining", -- Lehrer bietet einem Spieler eine Trainingssitzung an
		kind = "function",
		params = {
			{ kind = "integer", min = 1, max = USER_ID_MAX }, -- studentUserId
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- classId
		},
		rate = { burst = 2, perSecond = 0.5 },
	},
	{
		name = "StartTraining", -- Schüler nimmt das Angebot an und startet die Sitzung
		kind = "function",
		params = {
			{ kind = "integer", min = 1, max = USER_ID_MAX }, -- teacherUserId
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- classId
		},
		rate = { burst = 2, perSecond = 0.5 },
	},
	{
		name = "StopTraining", -- laufende Sitzung beenden (Lehrer oder Schüler)
		kind = "function",
		params = {},
		rate = { burst = 2, perSecond = 0.5 },
	},
	-- Server -> Client: Klassensammlung hat sich geändert (Argument: ClassView). Der Client sendet nie.
	{
		name = "ClassesChanged",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- T-0030 Inventar und Händler. Antworten der Funktionen: (ok: boolean, code: string[, Wert]).
	{
		name = "GetInventory", -- Inventar (InventoryView) oder nil
		kind = "function",
		params = {},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "EquipItem", -- Einzelstück (Instanz-Id) anlegen
		kind = "function",
		params = {
			{ kind = "string", minLength = 2, maxLength = ID_MAX_LENGTH }, -- itemId ("i<Nummer>")
		},
		rate = { burst = 5, perSecond = 3 },
	},
	{
		name = "UnequipItem", -- Ausrüstungsplatz ablegen
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- Platzschlüssel (mainHand …)
		},
		rate = { burst = 5, perSecond = 3 },
	},
	{
		name = "GetVendor", -- Angebot, Preise und Ankaufwerte eines Händlers in Reichweite
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- vendorId
		},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "BuyFromVendor", -- listingId "L<n>" (Festbestand) oder "U:<uid>" (Besondere Ware)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- vendorId
			{ kind = "string", minLength = 2, maxLength = ITEM_ID_MAX_LENGTH }, -- listingId
			{ kind = "integer", min = 1, max = inventoryData.limits.maxAmountPerRequest }, -- amount
		},
		rate = { burst = marketRate, perSecond = marketRate },
	},
	{
		name = "SellToVendor", -- Stapel-Id oder Instanz-Id verkaufen
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- vendorId
			{ kind = "string", minLength = 2, maxLength = ITEM_ID_MAX_LENGTH }, -- itemId
			{ kind = "integer", min = 1, max = inventoryData.limits.maxAmountPerRequest }, -- amount
		},
		rate = { burst = marketRate, perSecond = marketRate },
	},
	-- Server -> Client: Inventar hat sich geändert (Argument: InventoryView). Der Client sendet nie.
	{
		name = "InventoryChanged",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- T-0055 Verbrauchsgüter. Antwort: (ok: boolean, code: string, info: table); siehe architecture.md.
	{
		name = "UseItem",
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ITEM_ID_MAX_LENGTH }, -- Stapel-Id, z. B. potion.healSmall.1
		},
		rate = { burst = 3, perSecond = 2 },
	},
	-- T-0029 Crafting. Antworten der Funktionen: (ok: boolean, code: string[, Wert]).
	{
		name = "GetCrafting", -- Berufe, gelernte Rezepte, Ruhiger Modus (CraftView)
		kind = "function",
		params = {},
		rate = { burst = 3, perSecond = 1 },
	},
	{
		name = "CraftStart", -- Sitzung eröffnen; antwortet mit Parametern des Minispiels (nur Absicht, kein Ergebnis)
		kind = "function",
		params = {
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- stationId
			{ kind = "string", minLength = 1, maxLength = ID_MAX_LENGTH }, -- recipeId
			{ kind = "boolean" }, -- calm (Ruhiger Modus)
			{ kind = "string", optional = true, minLength = 1, maxLength = ITEM_ID_MAX_LENGTH }, -- Katalysator-Stapel
		},
		rate = { burst = 1, perSecond = 0.5 }, -- 1 Start je 2 s (crafting.json session.minSecondsBetweenStarts)
	},
	{
		name = "CraftRound", -- Schlag melden: Zeitpunkt der ersten Eingabe (-1 = keine), Anzahl Eingaben
		kind = "function",
		params = {
			{ kind = "integer", min = 1, max = CRAFT_SESSION_ID_MAX }, -- sessionId
			{ kind = "integer", min = 1, max = CRAFT_ROUND_MAX }, -- round
			{ kind = "integer", min = -1, max = CRAFT_PRESS_MS_MAX }, -- pressMs
			{ kind = "integer", min = 0, max = craftingData.session.maxInputsPerRound }, -- pressCount
		},
		rate = { burst = 6, perSecond = 4 },
	},
	{
		name = "CraftFinish", -- Ruhiger Modus abschließen oder Sitzung abbrechen (abort)
		kind = "function",
		params = {
			{ kind = "integer", min = 1, max = CRAFT_SESSION_ID_MAX }, -- sessionId
			{ kind = "boolean" }, -- abort
		},
		rate = { burst = 2, perSecond = 1 },
	},
	-- T-0036 Sammeln und Veredeln. Server -> Client: Rückmeldung (eventName: string, code: string, a: string,
	-- b: number). eventName: Gathered (a = Rohstoff-Stapel-Id, b = Menge), Processed (b = Anzahl),
	-- Rejected (code = Grund; bei noTool/toolTooLow a = Werkzeug-Id, b = nötige Stufe). Der Client sendet nie;
	-- ausgelöst wird über ProximityPrompt.Triggered (serverseitig geprüft, siehe GatherService).
	{
		name = "GatherFeedback",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
	-- Server -> Client: Klassen-Rückmeldung (eventName: string, classId: string, value: number, code:
	-- string). eventName: RankUp (value = neuer Rang), AcquisitionComplete, Combined (classId = Ergebnis),
	-- BookRead (value = Anteil), TrainingOffered, TrainingStarted, TrainingEnded (value = Anteil gutgeschrieben,
	-- code = Grund). Der Client sendet nie.
	{
		name = "ClassFeedback",
		kind = "event",
		params = {},
		rate = { burst = 1, perSecond = 1 },
	},
}

return definitions

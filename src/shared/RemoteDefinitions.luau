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

local RemoteValidator = require(script.Parent.RemoteValidator)

local definitions: { RemoteValidator.RemoteDefinition } = {
	-- Noch keine Remotes: T-0016 liefert nur das Gerüst. Die Feature-Tickets tragen ihre Remotes hier ein.
}

return definitions

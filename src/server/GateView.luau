--!strict
-- GateView: zeigt den Zustand des Themen-Tors an einer Instanz mit Tag `ThemeGate` (T-0052).
--  * Sperre (Attribut GateBarrier): nur Kollision; sie allein hält die Figur auf.
--  * Kit-Modell (Attribut GateModel): Flügel und Siegel bei offenem Tor ausblenden, sonst zeigen.
--    Rahmen, Farbe und Kollision bleiben. Fehlen die Teile (älteres Modell), ändert sich nichts.
--  * Platzhalter-Platte: Kollision, Durchsicht und Farbe.
-- Alle erhalten das Attribut GateState. Mehrfaches Anwenden ist unschädlich.
-- Tests: tests/GateView.spec.luau.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossRules = require(ReplicatedStorage.Shared.BossRules)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)

-- Teile des Tor-Modells, die nur beim geschlossenen Tor zu sehen sind.
local HIDDEN_WHEN_OPEN: { [string]: boolean } = {
	ThemeGate_DoorL = true,
	ThemeGate_DoorR = true,
	ThemeGate_Glow = true,
}
-- Merkt die Durchsicht des Modells, bevor das erste Mal ausgeblendet wird.
local SHOWN_ATTRIBUTE = "GateShownTransparency"
local HIDDEN = 1

export type Look = {
	closedTransparency: number,
	openTransparency: number,
	color: Color3,
}

local GateView = {}

GateView.STATE_ATTRIBUTE = "GateState"

local function setVisible(part: BasePart, visible: boolean)
	local shown = part:GetAttribute(SHOWN_ATTRIBUTE)
	if type(shown) ~= "number" then
		shown = part.Transparency
		part:SetAttribute(SHOWN_ATTRIBUTE, shown)
	end
	part.Transparency = if visible then shown :: number else HIDDEN
end

function GateView.apply(instance: Instance, state: BossRules.GateState, look: Look): ()
	local closed = state == "closed"
	if instance:GetAttribute(KitMapping.GATE_MODEL_ATTRIBUTE) == true then
		for _, descendant in instance:GetDescendants() do
			if descendant:IsA("BasePart") and HIDDEN_WHEN_OPEN[descendant.Name] then
				setVisible(descendant, closed)
			end
		end
	elseif instance:IsA("BasePart") then
		instance.CanCollide = closed
		if instance:GetAttribute(KitMapping.BARRIER_ATTRIBUTE) ~= true then
			instance.Transparency = if closed
				then look.closedTransparency
				else look.openTransparency
			instance.Color = look.color
		end
	end
	instance:SetAttribute(GateView.STATE_ATTRIBUTE, state)
end

return GateView

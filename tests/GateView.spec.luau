--!strict
-- Tests für ServerScriptService.Server.GateView (Aussehen des Themen-Tors, T-0052).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Expect = require(script.Parent.Expect)
local GateView = require(ServerScriptService.Server.GateView)
local KitMapping = require(ReplicatedStorage.Shared.KitMapping)

local tests: { [string]: () -> () } = {}

local LOOK: GateView.Look = {
	closedTransparency = 0.2,
	openTransparency = 0.8,
	color = Color3.fromRGB(90, 60, 40),
}
local FRAME_COLOR = Color3.fromRGB(10, 200, 10)

local function makePart(name: string, parent: Instance?): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Color = FRAME_COLOR
	part.CanCollide = false
	part.Parent = parent
	return part
end

local function makeGate(names: { string }): (Model, { [string]: BasePart })
	local model = Instance.new("Model")
	model:SetAttribute(KitMapping.GATE_MODEL_ATTRIBUTE, true)
	local parts: { [string]: BasePart } = {}
	for _, name in names do
		parts[name] = makePart(name, model)
	end
	return model, parts
end

local ALL_PARTS = { "ThemeGate", "ThemeGate_DoorL", "ThemeGate_DoorR", "ThemeGate_Glow" }
local MOVING_PARTS = { "ThemeGate_DoorL", "ThemeGate_DoorR", "ThemeGate_Glow" }

tests["Tor-Modell: offen ohne Flügel und Siegel, geschlossen wieder sichtbar"] = function()
	local model, parts = makeGate(ALL_PARTS)
	GateView.apply(model, "open", LOOK)
	GateView.apply(model, "open", LOOK)
	for _, name in MOVING_PARTS do
		Expect.equal(parts[name].Transparency, 1, name .. " ausgeblendet")
	end
	Expect.equal(parts.ThemeGate.Transparency, 0, "Rahmen bleibt")
	Expect.equal(model:GetAttribute(GateView.STATE_ATTRIBUTE), "open", "Zustand")

	GateView.apply(model, "closed", LOOK)
	for _, name in ALL_PARTS do
		Expect.equal(parts[name].Transparency, 0, name .. " sichtbar")
		Expect.equal(parts[name].Color, FRAME_COLOR, name .. " nicht umgefärbt")
		Expect.equal(parts[name].CanCollide, false, name .. " sperrt nie")
	end
	model:Destroy()
end

tests["Tor-Modell: kurz vor dem Erwachen offen dargestellt wie die Sperre"] = function()
	local model, parts = makeGate(ALL_PARTS)
	local barrier = makePart("Barrier", nil)
	barrier:SetAttribute(KitMapping.BARRIER_ATTRIBUTE, true)
	barrier.Transparency = 1
	GateView.apply(model, "awakeningSoon", LOOK)
	GateView.apply(barrier, "awakeningSoon", LOOK)
	Expect.equal(barrier.CanCollide, false, "Sperre offen")
	Expect.equal(parts.ThemeGate_DoorL.Transparency, 1, "Flügel passt zur Sperre")
	model:Destroy()
	barrier:Destroy()
end

tests["Tor-Modell ohne Türteile: fehlerfrei und unverändert"] = function()
	local model, parts = makeGate({ "ThemeGate" })
	GateView.apply(model, "open", LOOK)
	Expect.equal(parts.ThemeGate.Transparency, 0, "Rahmen bleibt")
	Expect.equal(parts.ThemeGate.Color, FRAME_COLOR, "Farbe bleibt")
	model:Destroy()
end

tests["Sperre: nur Kollision, bleibt unsichtbar"] = function()
	local barrier = makePart("Barrier", nil)
	barrier:SetAttribute(KitMapping.BARRIER_ATTRIBUTE, true)
	barrier.Transparency = 1
	GateView.apply(barrier, "closed", LOOK)
	Expect.equal(barrier.CanCollide, true, "zu")
	GateView.apply(barrier, "open", LOOK)
	Expect.equal(barrier.CanCollide, false, "offen")
	Expect.equal(barrier.Transparency, 1, "unsichtbar")
	Expect.equal(barrier.Color, FRAME_COLOR, "Farbe bleibt")
	barrier:Destroy()
end

tests["Platzhalter: Kollision, Durchsicht und Farbe folgen dem Zustand"] = function()
	local plate = makePart("ThemeGate_1_1", nil)
	GateView.apply(plate, "open", LOOK)
	Expect.near(plate.Transparency, 0.8, 0.001, "offen")
	Expect.equal(plate.CanCollide, false, "offen ohne Kollision")
	GateView.apply(plate, "closed", LOOK)
	Expect.near(plate.Transparency, 0.2, 0.001, "zu")
	Expect.equal(plate.CanCollide, true, "zu mit Kollision")
	Expect.equal(plate.Color, LOOK.color, "Farbe")
	plate:Destroy()
end

return tests

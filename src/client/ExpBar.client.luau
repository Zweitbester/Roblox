--!strict
-- ExpBar: Steuerung der EXP-Leiste (T-0038). Hört auf CharacterChanged (Stufe, Erfahrung, Bedarf; vom
-- Server) und auf das Attribut XpDebt am Spieler (Erfahrungsschuld, D-0021, vom Server). Hat der Client
-- den ersten Stand verpasst, fragt er GetCharacter mit Pause (Rate-Grenze 1 pro Sekunde). Das UI rechnet
-- nichts aus und entscheidet nichts. Wireframe: design/ui/hud.md. Texte: data/localization/hud.json.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ExpBarRules = require(ReplicatedStorage.Shared.ExpBarRules)
local ExpBarView = require(script.Parent.ui.ExpBarView)

local DEBT_ATTRIBUTE = "XpDebt"
local LOOKUP_ATTEMPTS = 4
local LOOKUP_PAUSE_SECONDS = 3

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("Remotes")
local getCharacter = remotes:WaitForChild("GetCharacter") :: RemoteFunction
local characterChanged = remotes:WaitForChild("CharacterChanged") :: RemoteEvent

local view = ExpBarView.new()
local character: any = nil

local function refresh()
	if type(character) ~= "table" then
		view.update(nil)
		return
	end
	view.update(
		ExpBarRules.model(
			character.level,
			character.xp,
			character.xpToNext,
			player:GetAttribute(DEBT_ATTRIBUTE)
		)
	)
end

characterChanged.OnClientEvent:Connect(function(newView: any)
	character = newView
	refresh()
end)
player:GetAttributeChangedSignal(DEBT_ATTRIBUTE):Connect(refresh)

task.spawn(function()
	for _ = 1, LOOKUP_ATTEMPTS do
		task.wait(LOOKUP_PAUSE_SECONDS)
		if character ~= nil then
			return
		end
		local invoked, answer = pcall(function(): any
			return getCharacter:InvokeServer()
		end)
		if invoked and answer ~= nil and character == nil then
			character = answer
			refresh()
			return
		end
	end
end)

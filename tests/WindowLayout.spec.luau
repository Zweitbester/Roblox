--!strict
-- Tests für ReplicatedStorage.Shared.WindowLayout (T-0038): Fensterfläche neben dem Chat.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local WindowLayout = require(ReplicatedStorage.Shared.WindowLayout)

local tests: { [string]: () -> () } = {}

local MARGIN = 12
local MIN_WIDTH = 480
local MIN_HEIGHT = 300

tests["ohne Chat: ganze Fläche"] = function()
	local area = WindowLayout.area(1920, 1080, nil, MARGIN, MIN_WIDTH, MIN_HEIGHT)
	Expect.equal(area.mode, "full", "mode")
	Expect.equal(area.rect.width, 1920, "Breite")
end

tests["PC: Chat oben links, Fenster rechts daneben"] = function()
	local chat: WindowLayout.Rect = { x = 0, y = 40, width = 600, height = 300 }
	local area = WindowLayout.area(1920, 1080, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT)
	Expect.equal(area.mode, "besideChat", "mode")
	Expect.equal(area.rect.x, 612, "x")
	Expect.equal(area.rect.width, 1308, "Breite")
	Expect.equal(area.rect.height, 1080, "Höhe")
end

tests["Handy hochkant: zu schmal daneben, also unter dem Chat"] = function()
	local chat: WindowLayout.Rect = { x = 0, y = 0, width = 160, height = 200 }
	local area = WindowLayout.area(390, 844, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT)
	Expect.equal(area.mode, "belowChat", "mode")
	Expect.equal(area.rect.y, 212, "y")
	Expect.equal(area.rect.height, 632, "Höhe")
	Expect.equal(area.rect.width, 390, "Breite")
end

tests["Handy quer: Chat nimmt so viel, dass nur ganze Fläche bleibt"] = function()
	local chat: WindowLayout.Rect = { x = 0, y = 0, width = 400, height = 200 }
	local area = WindowLayout.area(800, 360, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT)
	Expect.equal(area.mode, "full", "mode")
end

tests["Chat rechts: Fenster links daneben"] = function()
	local chat: WindowLayout.Rect = { x = 1400, y = 0, width = 520, height = 300 }
	local area = WindowLayout.area(1920, 1080, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT)
	Expect.equal(area.mode, "besideChat", "mode")
	Expect.equal(area.rect.x, 0, "x")
	Expect.equal(area.rect.width, 1388, "Breite")
end

tests["Chat außerhalb des Bildschirms oder leer: ganze Fläche"] = function()
	local away: WindowLayout.Rect = { x = 3000, y = 0, width = 100, height = 100 }
	Expect.equal(
		WindowLayout.area(1920, 1080, away, MARGIN, MIN_WIDTH, MIN_HEIGHT).mode,
		"full",
		"außen"
	)
	local empty: WindowLayout.Rect = { x = 0, y = 0, width = 0, height = 0 }
	Expect.equal(
		WindowLayout.area(1920, 1080, empty, MARGIN, MIN_WIDTH, MIN_HEIGHT).mode,
		"full",
		"leer"
	)
end

tests["union fasst Fenster und Eingabeleiste zusammen"] = function()
	local window: WindowLayout.Rect = { x = 0, y = 40, width = 400, height = 200 }
	local bar: WindowLayout.Rect = { x = 0, y = 240, width = 400, height = 30 }
	local merged = assert(WindowLayout.union(window, bar), "union")
	Expect.equal(merged.y, 40, "y")
	Expect.equal(merged.height, 230, "Höhe")
	Expect.equal(WindowLayout.union(nil, bar), bar, "nur eins")
	Expect.equal(WindowLayout.union(nil, nil), nil, "nichts")
end

tests["unterer HUD-Streifen bleibt frei (mit und ohne Chat)"] = function()
	local noChat = WindowLayout.area(1920, 1080, nil, MARGIN, MIN_WIDTH, MIN_HEIGHT, 200)
	Expect.equal(noChat.rect.height, 880, "Höhe ohne Chat")
	Expect.equal(noChat.rect.y, 0, "y ohne Chat")
	local chat: WindowLayout.Rect = { x = 0, y = 40, width = 600, height = 300 }
	local beside = WindowLayout.area(1920, 1080, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT, 200)
	Expect.equal(beside.mode, "besideChat", "mode")
	Expect.equal(beside.rect.height, 880, "Höhe neben Chat")
end

tests["Reserve entfällt, wenn zu wenig Höhe bliebe"] = function()
	local area = WindowLayout.area(800, 400, nil, MARGIN, MIN_WIDTH, MIN_HEIGHT, 200)
	Expect.equal(area.rect.height, 400, "volle Höhe")
end

tests["Chat unter dem Fenster-Bereich: Reserve wirkt auch bei belowChat"] = function()
	local chat: WindowLayout.Rect = { x = 0, y = 0, width = 160, height = 200 }
	local area = WindowLayout.area(390, 844, chat, MARGIN, MIN_WIDTH, MIN_HEIGHT, 200)
	Expect.equal(area.mode, "belowChat", "mode")
	Expect.equal(area.rect.y, 212, "y")
	Expect.equal(area.rect.height, 432, "Höhe")
end

return tests

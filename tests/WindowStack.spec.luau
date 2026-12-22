--!strict
-- Tests für ReplicatedStorage.Shared.WindowStack (T-0038): Fensterstapel für Esc/B.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local WindowStack = require(ReplicatedStorage.Shared.WindowStack)

local tests: { [string]: () -> () } = {}

tests["leerer Stapel hat kein oberstes Fenster"] = function()
	local stack = WindowStack.new()
	Expect.equal(WindowStack.top(stack), nil, "top")
	Expect.equal(WindowStack.count(stack), 0, "count")
end

tests["zuletzt geöffnetes Fenster ist oben"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "inventar")
	WindowStack.push(stack, "haendler")
	Expect.equal(WindowStack.top(stack), "haendler", "top")
	Expect.equal(WindowStack.count(stack), 2, "count")
end

tests["Schließen des obersten legt das darunterliegende frei"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "a")
	WindowStack.push(stack, "b")
	Expect.equal(WindowStack.remove(stack, "b"), true, "entfernt")
	Expect.equal(WindowStack.top(stack), "a", "top")
end

tests["Fenster in der Mitte schließen lässt die Reihenfolge der anderen"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "a")
	WindowStack.push(stack, "b")
	WindowStack.push(stack, "c")
	WindowStack.remove(stack, "b")
	Expect.equal(table.concat(stack.ids, ","), "a,c", "Reihenfolge")
end

tests["erneutes Öffnen rückt nach oben, ohne Doppelung"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "a")
	WindowStack.push(stack, "b")
	WindowStack.push(stack, "a")
	Expect.equal(table.concat(stack.ids, ","), "b,a", "Reihenfolge")
	Expect.equal(WindowStack.count(stack), 2, "count")
end

tests["unbekanntes Fenster entfernen ist harmlos"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "a")
	Expect.equal(WindowStack.remove(stack, "x"), false, "nicht vorhanden")
	Expect.equal(WindowStack.contains(stack, "a"), true, "a bleibt")
end

tests["others nennt alle anderen Fenster, oberstes zuerst"] = function()
	local stack = WindowStack.new()
	WindowStack.push(stack, "a")
	WindowStack.push(stack, "b")
	WindowStack.push(stack, "c")
	Expect.deepEqual(WindowStack.others(stack, "c"), { "b", "a" }, "ohne c")
	Expect.deepEqual(WindowStack.others(WindowStack.new(), "c"), {}, "leer")
end

return tests

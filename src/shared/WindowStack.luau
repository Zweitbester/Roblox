--!strict
-- WindowStack: Reihenfolge der offenen Fenster (T-0038). Rein, ohne Roblox-Dienste. Das zuletzt geöffnete
-- Fenster liegt oben; ESC/B schließt immer das oberste. Ein Fenster erscheint höchstens einmal.

export type Stack = {
	ids: { string },
}

local WindowStack = {}

function WindowStack.new(): Stack
	return { ids = {} }
end

local function indexOf(stack: Stack, id: string): number?
	return table.find(stack.ids, id)
end

-- Fenster geöffnet: nach oben (ein bereits offenes Fenster rückt nach oben).
function WindowStack.push(stack: Stack, id: string)
	local index = indexOf(stack, id)
	if index then
		table.remove(stack.ids, index)
	end
	table.insert(stack.ids, id)
end

-- Fenster geschlossen (an beliebiger Stelle). Ergebnis: war es offen?
function WindowStack.remove(stack: Stack, id: string): boolean
	local index = indexOf(stack, id)
	if index == nil then
		return false
	end
	table.remove(stack.ids, index)
	return true
end

-- Oberstes Fenster oder nil.
function WindowStack.top(stack: Stack): string?
	return stack.ids[#stack.ids]
end

-- Alle anderen offenen Fenster außer id, oberstes zuerst (es ist immer nur ein Fenster offen, T-0056).
function WindowStack.others(stack: Stack, id: string): { string }
	local result: { string } = {}
	for index = #stack.ids, 1, -1 do
		if stack.ids[index] ~= id then
			table.insert(result, stack.ids[index])
		end
	end
	return result
end

function WindowStack.count(stack: Stack): number
	return #stack.ids
end

function WindowStack.contains(stack: Stack, id: string): boolean
	return indexOf(stack, id) ~= nil
end

return WindowStack

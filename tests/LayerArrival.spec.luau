--!strict
-- Tests für ReplicatedStorage.Shared.LayerArrival (Ankunftsfeld beim Versetzen, T-0053).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local LayerArrival = require(ReplicatedStorage.Shared.LayerArrival)
local LevelParser = require(ReplicatedStorage.Shared.LevelParser)

local tests: { [string]: () -> () } = {}

local MIN_CELLS = 3
local STANDABLE: { [string]: boolean } =
	{ floor = true, spawn = true, returnPoint = true, waystone = true }
local LEVELS = {
	"wald01_lindenrast",
	"wald02_birkenallee",
	"wald03_pilzgrund",
	"wald04_raeuberschlucht",
	"wald05_dornenhecken",
	"wald06_nachtforst",
	"wald07_keilersuhle",
	"wald08_hexenhain",
	"wald09_wipfelweg",
	"wald10_eichenthron",
}

local function parseOk(text: string): LevelParser.Level
	local level, err = LevelParser.parse(text)
	assert(level, "Level ungültig: " .. tostring(err))
	return level
end

local function found(
	level: LevelParser.Level,
	destination: LayerArrival.Destination,
	minCells: number
): LayerArrival.Arrival
	local arrival, err = LayerArrival.find(level, destination, minCells)
	assert(arrival, destination .. ": " .. tostring(err))
	return arrival
end

local function kindAt(level: LevelParser.Level, column: number, row: number): string?
	for _, cell in level.cells do
		if cell.column == column and cell.row == row then
			return cell.kind
		end
	end
	return nil
end

tests["Start und Rückkehrpunkt; ohne R zählt der Start"] = function()
	local level = parseOk("P..R")
	Expect.equal(found(level, "start", MIN_CELLS).column, 1, "Start")
	Expect.equal(found(level, "returnPoint", MIN_CELLS).column, 4, "Rückkehrpunkt")
	Expect.equal(found(parseOk(".P.."), "returnPoint", MIN_CELLS).column, 2, "ohne R")
end

tests["neben dem Ausgang: Abstand eingehalten, Blick vom Ausgang weg"] = function()
	local level = parseOk("<.....P")
	local arrival = found(level, "exitDown", MIN_CELLS)
	Expect.equal(arrival.column, 4, "drei Schritte vom Ausgang")
	Expect.equal(arrival.row, 1, "Reihe")
	Expect.truthy(arrival.lookColumn > arrival.column, "Blick vom Ausgang weg")
end

tests["Weg um Wände herum, nicht durch sie hindurch"] = function()
	local level = parseOk(table.concat({ ">#...", ".#...", "....P" }, "\n"))
	local arrival = found(level, "exitUp", 4)
	Expect.equal(arrival.column, 3, "Spalte")
	Expect.equal(arrival.row, 3, "Reihe")
end

tests["Ankunft nie auf Gegner-Spawn, Wasser oder Block"] = function()
	local arrival = found(parseOk("<MMM.P"), "exitDown", 1)
	Expect.equal(arrival.column, 5, "erstes freies Bodenfeld")
	local blocked, err = LayerArrival.find(parseOk("<~2#P"), "exitDown", 1)
	Expect.isNil(blocked, "kein Weg")
	Expect.truthy(err, "Meldung")
end

tests["kleine Karte: das am weitesten entfernte Feld; fehlender Ausgang ist ein Fehler"] = function()
	Expect.equal(found(parseOk("<.P"), "exitDown", 10).column, 3, "weitestes Feld")
	local arrival, err = LayerArrival.find(parseOk("<.P"), "exitUp", MIN_CELLS)
	Expect.isNil(arrival, "kein Ausgang")
	Expect.contains(err, "exitUp", "Meldung")
	Expect.equal(LayerArrival.isDestination("portal"), false, "unbekanntes Ziel")
end

tests["echte Ebenen 1-10: jedes Ziel ergibt ein freies Feld mit Abstand zum Ausgang"] = function()
	for index, name in LEVELS do
		local source = ReplicatedStorage.Data.levels:FindFirstChild(name)
		assert(source and source:IsA("StringValue"), "Datei fehlt: " .. name)
		local level = parseOk(source.Value)
		local destinations: { LayerArrival.Destination } = { "start", "returnPoint" }
		if index > 1 then
			table.insert(destinations, "exitDown")
		end
		if index < #LEVELS then
			table.insert(destinations, "exitUp")
		end
		for _, destination in destinations do
			local arrival = found(level, destination, MIN_CELLS)
			local label = name .. " " .. destination
			local kind = kindAt(level, arrival.column, arrival.row)
			Expect.truthy(kind and STANDABLE[kind], label .. ": " .. tostring(kind))
			for _, exits in { level.exitsDown, level.exitsUp } do
				for _, cell in exits do
					Expect.truthy(
						math.abs(cell.column - arrival.column) + math.abs(cell.row - arrival.row)
							> 1,
						label .. ": neben einem Ausgang"
					)
				end
			end
		end
	end
end

return tests

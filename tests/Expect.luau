--!strict
-- Expect: kleine Prüf-Hilfen für die Studio-Tests in ServerScriptService.Tests.
-- Jede Funktion wirft bei Fehlschlag einen Fehler; der TestRunner fängt ihn je Test ab.

local Expect = {}

local function fail(label: string?, message: string)
	local text = if label then label .. ": " .. message else message
	-- Ebene 3: Fehlerort ist die Zeile im Test, nicht diese Hilfsfunktion.
	error(text, 3)
end

-- Prüft, dass value weder nil noch false ist.
function Expect.truthy(value: any, label: string?): ()
	if not value then
		fail(label, "erwartet wahr, ist " .. tostring(value))
	end
end

-- Prüft actual == expected.
function Expect.equal(actual: any, expected: any, label: string?): ()
	if actual ~= expected then
		fail(label, string.format("erwartet %s, ist %s", tostring(expected), tostring(actual)))
	end
end

-- Prüft, dass value nil ist.
function Expect.isNil(value: any, label: string?): ()
	if value ~= nil then
		fail(label, "erwartet nil, ist " .. tostring(value))
	end
end

-- Prüft, dass text den Teil part wörtlich enthält.
function Expect.contains(text: string?, part: string, label: string?): ()
	if text == nil or string.find(text, part, 1, true) == nil then
		fail(label, string.format("%q enthält nicht %q", tostring(text), part))
	end
end

return Expect

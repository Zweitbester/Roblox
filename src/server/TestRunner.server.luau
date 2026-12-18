--!strict
-- TestRunner: führt in Studio alle Module ServerScriptService.Tests.*.spec aus.
-- Läuft nur in Studio (Run oder Play), nie im veröffentlichten Spiel.
-- Jedes Spec-Modul gibt { [Testname]: () -> () } zurück; ein Test besteht, wenn er ohne Fehler endet.
-- Ausgabe: je fehlgeschlagenem Test eine warn-Zeile, am Ende „X bestanden, Y fehlgeschlagen“.
-- Details: design/tech/architecture.md, Abschnitt „Tests“.

local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local TESTS_FOLDER_NAME = "Tests"
local SPEC_SUFFIX = ".spec"
local LOG_PREFIX = "[Tests]"

type TestCases = { [string]: () -> () }

local passed = 0
local failed = 0

local function reportFailure(specName: string, testName: string?, message: any)
	failed += 1
	local where = if testName then specName .. " › " .. testName else specName
	warn(string.format("%s FEHLER %s: %s", LOG_PREFIX, where, tostring(message)))
end

local function isSpec(instance: Instance): boolean
	local name = instance.Name
	return instance:IsA("ModuleScript") and string.sub(name, -#SPEC_SUFFIX) == SPEC_SUFFIX
end

local function sortedKeys(cases: { [any]: any }): { string }
	local keys: { string } = {}
	for key in cases do
		table.insert(keys, tostring(key))
	end
	table.sort(keys)
	return keys
end

-- Lädt ein Spec-Modul; bei Ladefehler oder falscher Form zählt es als ein Fehlschlag.
local function loadSpec(module: ModuleScript): TestCases?
	local ok, result = pcall(require, module)
	if not ok then
		reportFailure(module.Name, nil, "Modul lädt nicht: " .. tostring(result))
		return nil
	end
	if typeof(result) ~= "table" then
		reportFailure(module.Name, nil, "Modul gibt keine Tabelle { [Testname]: Funktion } zurück")
		return nil
	end
	for name, case in result do
		if typeof(name) ~= "string" or typeof(case) ~= "function" then
			reportFailure(module.Name, tostring(name), "Eintrag ist keine Testfunktion")
			return nil
		end
	end
	return result :: TestCases
end

local function runSpec(module: ModuleScript)
	local cases = loadSpec(module)
	if cases == nil then
		return
	end
	for _, testName in sortedKeys(cases) do
		local ok, err = pcall(cases[testName])
		if ok then
			passed += 1
		else
			reportFailure(module.Name, testName, err)
		end
	end
end

local function runAll()
	local folder = ServerScriptService:FindFirstChild(TESTS_FOLDER_NAME)
	if folder == nil then
		warn(LOG_PREFIX .. " Ordner ServerScriptService." .. TESTS_FOLDER_NAME .. " fehlt.")
		return
	end

	local specs: { ModuleScript } = {}
	for _, child in folder:GetDescendants() do
		if isSpec(child) then
			table.insert(specs, child :: ModuleScript)
		end
	end
	table.sort(specs, function(a: ModuleScript, b: ModuleScript): boolean
		return a:GetFullName() < b:GetFullName()
	end)

	for _, module in specs do
		runSpec(module)
	end

	local summary = string.format("%s %d bestanden, %d fehlgeschlagen", LOG_PREFIX, passed, failed)
	if failed > 0 then
		warn(summary)
	else
		print(summary)
	end
end

if RunService:IsStudio() then
	-- Zurückgestellt: läuft nach den übrigen Startskripten und blockiert den Welt-Aufbau nicht.
	task.defer(runAll)
end

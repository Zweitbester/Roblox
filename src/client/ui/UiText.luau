--!strict
-- UiText: Texte der Oberfläche aus data/localization/client.json ({ [Schlüssel] = { de, en } }).
-- Vorrang hat eine Lokalisierungstabelle in Studio (Translator, gleicher Schlüssel); ohne Eintrag gilt
-- die JSON-Datei, Ersatzsprache Deutsch. Unbekannter Schlüssel: der Schlüssel selbst (sichtbar im Test).
-- Platzhalter: "{name}" wird durch params.name ersetzt.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FALLBACK_LANGUAGE = "de"
local LANGUAGE_CODE_LENGTH = 2

-- Textdateien in Suchreihenfolge: Oberfläche, Inventar und Händler (T-0030), Weltdialoge (Händlerin, Orte),
-- Crafting (T-0029), …, Statpunkte (T-0056).
local TEXT_FILES = {
	"client",
	"inventory",
	"world",
	"crafting",
	"gathering",
	"hud",
	"skills",
	"classSkills",
	"stats",
	"consumables",
	"server", -- Name der Übungspuppe (Lebensleiste, T-0062)
}
local localizationFolder = ReplicatedStorage:WaitForChild("Data"):WaitForChild("localization")
local textTables: { any } = {}
for _, name in TEXT_FILES do
	table.insert(textTables, require(localizationFolder:WaitForChild(name) :: ModuleScript))
end

local function findEntry(key: string): any
	for _, texts in textTables do
		local entry = texts[key]
		if type(entry) == "table" then
			return entry
		end
	end
	return nil
end

local translator: Translator? = nil
local translatorTried = false

local UiText = {}

local function getTranslator(): Translator?
	if not translatorTried then
		translatorTried = true
		local ok, result = pcall(
			LocalizationService.GetTranslatorForPlayerAsync,
			LocalizationService,
			Players.LocalPlayer
		)
		if ok then
			translator = result
		end
	end
	return translator
end

local function fill(text: string, params: { [string]: any }?): string
	if params == nil then
		return text
	end
	local result = string.gsub(text, "{(%w+)}", function(name: string): string?
		local value = params[name]
		return if value ~= nil then tostring(value) else nil
	end)
	return result
end

-- Text zu key; params ersetzt Platzhalter.
function UiText.get(key: string, params: { [string]: any }?): string
	local active = getTranslator()
	if active then
		local ok, text = pcall(active.FormatByKey, active, key, params)
		if ok and type(text) == "string" and text ~= "" then
			return text
		end
	end
	local entry = findEntry(key)
	if type(entry) ~= "table" then
		return key
	end
	local language = string.sub(Players.LocalPlayer.LocaleId, 1, LANGUAGE_CODE_LENGTH)
	local text = entry[language] or entry[FALLBACK_LANGUAGE]
	if type(text) ~= "string" then
		return key
	end
	return fill(text, params)
end

return UiText

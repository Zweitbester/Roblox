--!strict
-- ServerText: Texte, die der Server selbst anzeigt (z. B. Kick-Meldungen), nach Sprache des Spielers.
-- Vorrang hat eine Lokalisierungstabelle in Studio (Translator, gleicher Schlüssel). Ohne Eintrag dort
-- gilt data/localization/server.json: { [Schlüssel] = { de = "…", en = "…" } }, Ersatzsprache Deutsch.

local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FALLBACK_LANGUAGE = "de"

local texts: any = require(ReplicatedStorage.Data.localization.server)

local ServerText = {}

-- Text zu key für player. Yieldet (Translator). Unbekannter Schlüssel: der Schlüssel selbst.
function ServerText.get(player: Player, key: string): string
	local ok, translator =
		pcall(LocalizationService.GetTranslatorForPlayerAsync, LocalizationService, player)
	if ok and translator then
		local formatted, text = pcall(translator.FormatByKey, translator, key)
		if formatted and type(text) == "string" and text ~= "" then
			return text
		end
	end

	local entry = type(texts) == "table" and texts[key]
	if type(entry) ~= "table" then
		return key
	end
	local language = string.sub(player.LocaleId, 1, 2)
	local text = entry[language] or entry[FALLBACK_LANGUAGE]
	return if type(text) == "string" then text else key
end

return ServerText

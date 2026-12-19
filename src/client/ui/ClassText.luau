--!strict
-- ClassText: Textbausteine der Klassen-Oberfläche (T-0034) über UiText: Namen, Seltenheit, Antworten des
-- Servers, Spielernamen. Fehlt ein Name in client.json, erscheint ersatzweise die Klassen-Id.

local Players = game:GetService("Players")

local ClassClient = require(script.Parent.Parent.ClassClient)
local ClassFormat = require(script.Parent.ClassFormat)
local UiText = require(script.Parent.UiText)

local ClassText = {}

function ClassText.className(classId: string): string
	local key = "class." .. classId .. ".name"
	local text = UiText.get(key)
	return if text == key then classId else text
end

-- Kurzbeschreibung oder nil (nicht jede Klasse hat schon einen Text).
function ClassText.classDesc(classId: string): string?
	local key = "class." .. classId .. ".desc"
	local text = UiText.get(key)
	return if text == key then nil else text
end

-- "Selten (III)": Name und Ziffer, damit die Seltenheit nie nur über Farbe erkennbar ist.
function ClassText.rarity(rarity: string): string
	return UiText.get("class.rarity." .. rarity) .. " (" .. ClassFormat.rarityMark(rarity) .. ")"
end

-- Zweige der Klasse als "▲ Nahkampf, ◆ Magie".
function ClassText.affinity(classId: string, symbols: { [string]: string }): string
	local info = ClassClient.getClassInfo(classId)
	if info == nil or type(info.affinity) ~= "table" then
		local single = if info then info.affinity else nil
		if type(single) == "string" then
			return (symbols[single] or "") .. " " .. UiText.get("skill.branch." .. single)
		end
		return ""
	end
	local parts: { string } = {}
	for _, branch in info.affinity do
		table.insert(parts, (symbols[branch] or "") .. " " .. UiText.get("skill.branch." .. branch))
	end
	return table.concat(parts, ", ")
end

-- Antwort des Servers als Text; "requirementMissing:<Name>" nennt die fehlende Anforderung.
function ClassText.answer(code: string): string
	local base, detail = ClassFormat.splitCode(code)
	local key = "class.answer." .. base
	local text = UiText.get(key)
	if text == key then
		return UiText.get("class.answer.unknown")
	end
	if detail then
		local requirementKey = "class.requirement." .. detail
		local requirement = UiText.get(requirementKey)
		if requirement ~= requirementKey then
			return text .. " " .. requirement
		end
	end
	return text
end

function ClassText.playerName(userId: number): string
	local found = Players:GetPlayerByUserId(userId)
	return if found then found.DisplayName else UiText.get("ui.class.somebody")
end

return ClassText

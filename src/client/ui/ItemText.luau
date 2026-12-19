--!strict
-- ItemText: Anzeigetexte für Gegenstände (T-0030): Namen, Detailzeile, Vergleich, Antwortcodes. Nur Darstellung;
-- alle Texte über UiText (data/localization/inventory.json). Stapel-Ids und Instanzen: ReplicatedStorage.Shared.ItemCatalog.
-- Rohstoffnamen stammen aus data/items/materials.json (nur Deutsch, bis es Schlüssel dafür gibt).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassText = require(script.Parent.ClassText)
local UiText = require(script.Parent.UiText)

local ItemText = {}

local materials: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("items"):WaitForChild("materials") :: ModuleScript
)
local crafting: any = require(
	ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("crafting") :: ModuleScript
)

local PERCENT = 100
local EQUIP_KEYS =
	{ "mainHand", "offHand", "head", "chest", "legs", "hands", "feet", "ring1", "ring2", "neck" }

export type Instance = { [string]: any }

local function split(text: string, separator: string): { string }
	local parts: { string } = {}
	for part in string.gmatch(text, "[^" .. separator .. "]+") do
		table.insert(parts, part)
	end
	return parts
end

local function tierName(line: string, tier: number): string
	local def = materials.lines[line]
	if def == nil then
		return line
	end
	for _, entry in def.tiers do
		if entry.tier == tier then
			return entry.name
		end
	end
	return line
end

function ItemText.quality(quality: string): string
	return UiText.get("inv.quality." .. quality)
end

function ItemText.slotLabel(key: string): string
	return UiText.get("inv.slot." .. key)
end

-- Platzschlüssel, in den ein Ausrüstungsplatz (slot) gehört (für den Vergleich; Ringe gegen Ring 1).
local SLOT_TO_KEY: { [string]: string } = {
	oneHandedWeapon = "mainHand",
	twoHandedWeapon = "mainHand",
	staff = "mainHand",
	bow = "mainHand",
	crossbow = "mainHand",
	shield = "offHand",
	helmet = "head",
	chest = "chest",
	legs = "legs",
	gloves = "hands",
	boots = "feet",
	ring = "ring1",
	amulet = "neck",
}

function ItemText.equipKeyFor(slot: string): string?
	return SLOT_TO_KEY[slot]
end

function ItemText.equipKeys(): { string }
	return EQUIP_KEYS
end

-- Name einer Stapelware aus der Stapel-Id.
function ItemText.stackName(id: string): string
	local base, quality = id, nil :: string?
	local hash = string.find(id, "#", 1, true)
	if hash then
		base = string.sub(id, 1, hash - 1)
		quality = string.sub(id, hash + 1)
	end
	local parts = split(base, ".")
	local kind, a, b = parts[1], parts[2], parts[3]
	if kind == "raw" and a and b then
		return UiText.get("inv.name.raw", { name = tierName(a, tonumber(b) or 1) })
	elseif kind == "mid" and a and b then
		local line = "ore"
		for lineId, def in materials.lines do
			if def.intermediate == a then
				line = lineId
			end
		end
		return UiText.get("inv.name.mid", {
			raw = tierName(line, tonumber(b) or 1),
			part = UiText.get("inv.part." .. a),
		})
	elseif kind == "book" and a and b then
		local qualityText = ItemText.quality(quality or "common")
		if a == "class" then
			return UiText.get("inv.name.bookClass", {
				name = ClassText.className(b),
				quality = qualityText,
			})
		end
		local skillKey = "skill." .. b .. ".name"
		local skillName = UiText.get(skillKey)
		return UiText.get("inv.name.bookSkill", {
			name = if skillName == skillKey then b else skillName,
			quality = qualityText,
		})
	elseif kind == "core" and a then
		return UiText.get("inv.name.core." .. a)
	elseif a then
		return UiText.get("inv.name." .. kind .. "." .. a)
	end
	return id
end

-- Anzeigename eines Einzelstücks.
function ItemText.instanceName(inst: Instance): string
	if inst.kind == "tool" then
		return UiText.get("inv.name.tool", {
			name = UiText.get("inv.name.tool." .. tostring(inst.toolId)),
			tier = inst.tier,
		})
	end
	local slotName = UiText.get("inv.name.equip." .. tostring(inst.slot))
	if inst.kind == "unique" and inst.templateId then
		local key = "item." .. tostring(inst.templateId) .. ".name"
		local named = UiText.get(key)
		if named ~= key then
			return named
		end
		return UiText.get("inv.name.unique", { slot = slotName })
	end
	if inst.armorClass then
		return UiText.get("inv.name.armor", {
			slot = slotName,
			armor = UiText.get("inv.armorClass." .. tostring(inst.armorClass)),
		})
	end
	return slotName
end

-- Detailzeile: Stufe und Qualität (Einzelstück) bzw. Stufe und Haltbarkeit (Werkzeug).
function ItemText.instanceDetail(inst: Instance): string
	if inst.kind == "tool" then
		return UiText.get(
			"inv.detail.tool",
			{ tier = inst.tier, durability = math.floor(inst.durability) }
		)
	end
	local text = UiText.get(
		"inv.detail.item",
		{ level = inst.itemLevel, quality = ItemText.quality(tostring(inst.quality)) }
	)
	if inst.kind == "unique" then
		text ..= " · " .. UiText.get("inv.detail.unique")
	end
	return text
end

-- Grobe Güte für den Vergleich beim Ausrüsten: Gegenstandsstufe mal Qualitätsfaktor.
local function score(inst: Instance): number
	local factor = 1
	for _, tier in crafting.quality.tiers do
		if tier.id == inst.quality then
			factor = tier.factor
		end
	end
	return inst.itemLevel * factor
end

-- Vergleich mit dem angelegten Stück im selben Platz: Text mit Pfeil (nie nur Farbe).
function ItemText.compare(candidate: Instance, equipped: Instance?): string
	if equipped == nil then
		return UiText.get("inv.compare.new")
	end
	local a, b = score(candidate), score(equipped)
	if a > b then
		return UiText.get("inv.compare.better")
	elseif a < b then
		return UiText.get("inv.compare.worse")
	end
	return UiText.get("inv.compare.same")
end

-- Antwortcode des Servers als Text (unbekannter Code: "invalid").
function ItemText.answer(code: string): string
	local key = "inv.answer." .. code
	local text = UiText.get(key)
	if text == key then
		return UiText.get("inv.answer.invalid")
	end
	return text
end

function ItemText.percent(fraction: number): number
	return math.floor(fraction * PERCENT + 0.5)
end

return ItemText

--!strict
-- ConsumableRules: Regeln für das Benutzen von Verbrauchsgütern (T-0055). Rein: keine Roblox-Dienste, die Zeit
-- kommt als Argument. Zahlen: data/items/consumables.json (potions, staleRule). Spec: design/systems/items.md.
-- Benutzbar sind Heil- und Manatränke. Ausdauertrank (die Ressource gibt es nicht mehr), Gegengift (kein
-- Zustand „Schaden über Zeit“ am Spieler), Waffenöle, Katalysatoren und Munition antworten "notUsable".
-- Antwortcodes: ok, invalidItem, notUsable, notOwned, dead, cooldown, fullHealth, fullMana.
-- Tests: tests/ConsumableRules.spec.luau.

export type Potion = {
	effect: string,
	fraction: number, -- Anteil des Höchstwerts
	cooldownSeconds: number,
	group: string, -- gemeinsame Abklingzeit ("heal", "mana")
}

export type Config = {
	potions: { [string]: Potion },
	staleLevelGap: number,
	staleEffectFactor: number,
}

export type Request = {
	kind: string, -- Art des Stapels (ItemCatalog.info)
	id: string, -- Mittel-Id, z. B. "healSmall"
	itemLevel: number, -- Stufe des Verbrauchsguts
	owned: number, -- Anzahl im Inventar
	alive: boolean,
	playerLevel: number,
	current: number, -- LP bzw. Mana, je nach Wirkung
	max: number,
	healingFactor: number?, -- Heilfluch (< 1), nur für Heilung; nil = 1
	cooldownEndsAt: number?, -- Ende der laufenden Abklingzeit der Gruppe
	now: number,
}

export type Plan = {
	effect: string, -- "heal" oder "mana"
	group: string,
	cooldownSeconds: number,
	amount: number, -- ganze Zahl >= 1
}

local ConsumableRules = {}

-- Wirkung -> Datenfeld mit dem Anteil.
local FRACTION_FIELD: { [string]: string } = {
	heal = "fractionOfMaxHp",
	mana = "fractionOfMaxMana",
}
-- Weniger als ein ganzer Punkt fehlt: gilt als voll.
local FULL_TOLERANCE = 1

local function isPositive(value: any): boolean
	return type(value) == "number" and value > 0 and value < math.huge
end

-- Lädt und prüft consumables.json. Fehler: (nil, Meldung).
function ConsumableRules.load(raw: any): (Config?, string?)
	if type(raw) ~= "table" or type(raw.potions) ~= "table" then
		return nil, "consumables.json: potions fehlt"
	end
	local stale = raw.staleRule
	if
		type(stale) ~= "table"
		or not isPositive(stale.levelGap)
		or not isPositive(stale.effectFactor)
	then
		return nil, "consumables.json: staleRule ungültig"
	end
	local potions: { [string]: Potion } = {}
	for id, def in raw.potions do
		local field = if type(def) == "table" then FRACTION_FIELD[def.effect] else nil
		if field == nil then
			continue -- Wirkung noch ohne Umsetzung
		end
		if
			not isPositive(def[field])
			or not isPositive(def.cooldownSeconds)
			or type(def.cooldownGroup) ~= "string"
		then
			return nil, "consumables.json: potions." .. tostring(id) .. " ungültig"
		end
		potions[id] = {
			effect = def.effect,
			fraction = def[field],
			cooldownSeconds = def.cooldownSeconds,
			group = def.cooldownGroup,
		}
	end
	return {
		potions = potions,
		staleLevelGap = stale.levelGap,
		staleEffectFactor = stale.effectFactor,
	},
		nil
end

-- Der Trank zu einer Stapelware; nil, wenn sie nicht benutzbar ist.
function ConsumableRules.potion(config: Config, kind: string, id: string): Potion?
	if kind ~= "potion" then
		return nil
	end
	return config.potions[id]
end

-- Prüft den Einsatz und liefert den Plan. Ändert nichts: Verbrauch und Wirkung macht der Aufrufer.
function ConsumableRules.check(config: Config, request: Request): (Plan?, string)
	local potion = ConsumableRules.potion(config, request.kind, request.id)
	if potion == nil then
		return nil, "notUsable"
	end
	if request.owned < 1 then
		return nil, "notOwned"
	end
	if not request.alive then
		return nil, "dead"
	end
	if request.cooldownEndsAt ~= nil and request.now < request.cooldownEndsAt then
		return nil, "cooldown"
	end
	if request.max - request.current < FULL_TOLERANCE then
		return nil, if potion.effect == "heal" then "fullHealth" else "fullMana"
	end
	local amount = request.max * potion.fraction
	if request.itemLevel < request.playerLevel - config.staleLevelGap then
		amount *= config.staleEffectFactor
	end
	if potion.effect == "heal" then
		amount *= request.healingFactor or 1
	end
	return {
		effect = potion.effect,
		group = potion.group,
		cooldownSeconds = potion.cooldownSeconds,
		amount = math.max(1, math.floor(amount + 0.5)),
	},
		"ok"
end

return ConsumableRules

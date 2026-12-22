--!strict
-- PotionChoice: Auswahl, Meldungen und Lage für die Trank-Bedienung (T-0055, UI-Teil). Rein: keine
-- Roblox-Dienste. Ob ein Trank wirkt, entscheidet allein der Server (UseItem). Tests:
-- tests/PotionChoice.spec.luau.
-- Auswahlregel: Unter den vorhandenen Tränken der Gruppe den schwächsten nehmen, der das Fehlende ganz
-- auffüllt (spart die großen); reicht keiner, den stärksten. Bei gleicher Wirkung die niedrigere Stufe.
-- Veraltete Tränke zählen mit ihrer halben Wirkung (ConsumableRules).

local ConsumableRules = require(script.Parent.ConsumableRules)
local ItemCatalog = require(script.Parent.ItemCatalog)

export type Stack = { id: string, amount: number }
export type Point = { x: number, y: number }

local PotionChoice = {}

-- Mittel und Stufe einer Trank-Stapel-Id ("potion.healSmall.1"); nil, wenn sie nicht benutzbar ist.
function PotionChoice.potionOf(
	config: ConsumableRules.Config,
	stackId: string
): (ConsumableRules.Potion?, number?)
	local id, tierText = string.match(stackId, "^potion%.(%a+)%.(%d+)$")
	local tier = tonumber(tierText)
	if id == nil or tier == nil then
		return nil, nil
	end
	local potion = ConsumableRules.potion(config, "potion", id)
	if potion == nil then
		return nil, nil
	end
	return potion, tier
end

-- Anzahl aller Tränke einer Gruppe ("heal", "mana").
function PotionChoice.count(
	config: ConsumableRules.Config,
	stacks: { Stack },
	group: string
): number
	local total = 0
	for _, stack in stacks do
		local potion = PotionChoice.potionOf(config, stack.id)
		if potion and potion.group == group then
			total += stack.amount
		end
	end
	return total
end

-- Stapel-Id nach der Auswahlregel oder nil (kein Trank der Gruppe). current/max: LP bzw. Mana jetzt.
function PotionChoice.choose(
	config: ConsumableRules.Config,
	stacks: { Stack },
	group: string,
	playerLevel: number,
	current: number,
	max: number
): string?
	local missing = math.max(0, max - current)
	local best: { id: string, strength: number, tier: number, fills: boolean }? = nil
	for _, stack in stacks do
		local potion, tier = PotionChoice.potionOf(config, stack.id)
		if potion == nil or tier == nil or potion.group ~= group or stack.amount < 1 then
			continue
		end
		local strength = potion.fraction
		if ItemCatalog.consumableLevel(tier) < playerLevel - config.staleLevelGap then
			strength *= config.staleEffectFactor
		end
		local fills = strength * max >= missing
		local better = best == nil
		if best then
			if fills ~= best.fills then
				better = fills
			elseif strength ~= best.strength then
				better = if fills then strength < best.strength else strength > best.strength
			else
				better = tier < best.tier
			end
		end
		if better then
			best = { id = stack.id, strength = strength, tier = tier, fills = fills }
		end
	end
	return if best then best.id else nil
end

-- Textschlüssel zur Antwort des Servers. code nil (Rate-Grenze, Abbruch): keine Meldung.
function PotionChoice.messageKey(ok: boolean?, code: string?, group: string?): string?
	if code == nil then
		return nil
	end
	if ok then
		return "item.use.ok." .. (group or "heal")
	end
	return "item.use." .. code
end

-- Lage der beiden Trank-Knöpfe auf dem Touch-Bildschirm, relativ zur Mitte des Angriffsknopfs: außerhalb
-- des Skill-Bogens unter dem Winkel degrees (180 = links, 90 = oben). Der Heiltrank liegt innen, der
-- Manatrank in derselben Richtung weiter außen. skillPositions: Plätze des Bogens (SkillFormat.arcLayout).
function PotionChoice.touchPoints(
	skillPositions: { Point },
	size: number,
	gap: number,
	degrees: number
): (Point, Point)
	local outer = 0
	for _, point in skillPositions do
		outer = math.max(outer, math.sqrt(point.x * point.x + point.y * point.y))
	end
	local angle = math.rad(degrees)
	local function at(radius: number): Point
		return { x = math.cos(angle) * radius, y = -math.sin(angle) * radius }
	end
	local inner = outer + size + gap
	return at(inner), at(inner + size + gap)
end

return PotionChoice

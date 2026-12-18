--!strict
-- MonsterAI: Zustandsautomat der Gegner (T-0018, Grundgerüst). Rein: bekommt Abstände und Zeit, liefert
-- den nächsten Zustand und die gewünschte Aktion. Bewegung, Zielwahl und Schaden macht der Server
-- (CombatService). Tests: tests/MonsterAI.spec.luau.
-- Zustände: idle -> chase -> attack, bei Zielverlust oder zu weitem Weg (Leine) return -> idle.

export type State = "idle" | "chase" | "attack" | "return"
export type Action = "none" | "moveToTarget" | "moveHome" | "strike"

export type Config = {
	aggroRange: number,
	attackRange: number,
	leashDistance: number,
	attackIntervalSeconds: number,
	returnReachedDistance: number,
}

export type Input = {
	state: State,
	targetDistance: number?, -- Abstand zum gewählten Ziel (Körperrand); nil = kein gültiges Ziel
	provoked: boolean, -- Ziel hat das Monster getroffen: Aggro unabhängig vom Abstand
	distanceFromHome: number, -- Abstand zum Heimatpunkt
	now: number,
	lastStrikeAt: number?,
}

export type Output = { state: State, action: Action }

local MonsterAI = {}

-- Ein Schritt des Automaten.
function MonsterAI.step(config: Config, input: Input): Output
	if input.state == "return" then
		if input.distanceFromHome <= config.returnReachedDistance then
			return { state = "idle", action = "none" }
		end
		return { state = "return", action = "moveHome" }
	end

	local distance = input.targetDistance
	if input.state == "idle" then
		if distance == nil or not (input.provoked or distance <= config.aggroRange) then
			return { state = "idle", action = "none" }
		end
	end

	if distance == nil or input.distanceFromHome > config.leashDistance then
		return { state = "return", action = "moveHome" }
	end

	if distance <= config.attackRange then
		local last = input.lastStrikeAt
		if last == nil or input.now - last >= config.attackIntervalSeconds then
			return { state = "attack", action = "strike" }
		end
		return { state = "attack", action = "none" }
	end
	return { state = "chase", action = "moveToTarget" }
end

return MonsterAI

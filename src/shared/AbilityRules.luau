--!strict
-- AbilityRules: Zeitregeln der Gegner-Fähigkeiten (T-0027): Abklingzeit, Vorwarnung/Zauberzeit, Unterbrechen.
-- Rein: Zeit kommt als Argument (Serverzeit in Sekunden). Spec: design/systems/combat.md (Unterbrechen,
-- Vorwarnung). Tests: tests/AbilityRules.spec.luau.
-- Ablauf: bereit -> Vorwarnung/Zauber (Cast) -> Wirkung -> Abklingzeit. Wird ein Zauber unterbrochen, entfällt
-- die Wirkung, die Fähigkeit ist lockSeconds gesperrt und danach läuft die Abklingzeit.

export type State = {
	readyAt: number, -- frühester Beginn (nach Abklingzeit)
	lockedUntil: number, -- gesperrt bis (Unterbrechen)
}

export type Cast = {
	abilityId: string,
	startedAt: number,
	resolveAt: number,
	interruptible: boolean,
}

local AbilityRules = {}

function AbilityRules.newState(startReadyAt: number?): State
	return { readyAt = startReadyAt or 0, lockedUntil = 0 }
end

function AbilityRules.isReady(state: State, now: number): boolean
	return now >= state.readyAt and now >= state.lockedUntil
end

-- Beginnt eine Fähigkeit mit der Dauer windupSeconds (Vorwarnung oder Zauber). interruptible gilt nur für
-- Zauber (isCasting) und nie für Elite und Bosse (unbreakable).
function AbilityRules.startCast(
	abilityId: string,
	windupSeconds: number,
	isCasting: boolean,
	unbreakable: boolean,
	now: number
): Cast
	return {
		abilityId = abilityId,
		startedAt = now,
		resolveAt = now + math.max(0, windupSeconds),
		interruptible = isCasting and not unbreakable,
	}
end

-- Ist die Vorwarnung oder Zauberzeit abgelaufen?
function AbilityRules.isDue(cast: Cast, now: number): boolean
	return now >= cast.resolveAt
end

-- Wirkung ist eingetreten: Abklingzeit beginnt jetzt.
function AbilityRules.resolve(state: State, cooldownSeconds: number, now: number): ()
	state.readyAt = now + math.max(0, cooldownSeconds)
end

-- Unterbrechen: nur während der Zauberzeit und nur bei unterbrechbaren Fähigkeiten. Danach ist die Fähigkeit
-- lockSeconds gesperrt, erst dann läuft die Abklingzeit. Rückgabe: true, wenn unterbrochen.
function AbilityRules.interrupt(
	cast: Cast?,
	state: State,
	cooldownSeconds: number,
	lockSeconds: number,
	now: number
): boolean
	if cast == nil or not cast.interruptible or now >= cast.resolveAt then
		return false
	end
	state.lockedUntil = now + lockSeconds
	state.readyAt = state.lockedUntil + math.max(0, cooldownSeconds)
	return true
end

-- Wählt die erste bereite Fähigkeit in der Reihenfolge der Liste, für die eligible wahr ist.
function AbilityRules.pick(
	ids: { string },
	states: { [string]: State },
	now: number,
	eligible: (id: string) -> boolean
): string?
	for _, id in ids do
		local state = states[id]
		if state ~= nil and AbilityRules.isReady(state, now) and eligible(id) then
			return id
		end
	end
	return nil
end

return AbilityRules

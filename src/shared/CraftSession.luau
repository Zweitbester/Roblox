--!strict
-- CraftSession: reiner Ablauf einer Herstellungssitzung (T-0029): Schläge nacheinander annehmen, jeden
-- Schlag auf dem Server bewerten (CraftRules.judgeStrike) und die Minispiel-Wertung M bilden. Der Client
-- meldet nie ein Ergebnis, nur Zeitpunkte. Die Zeit (Serveruhr, Sekunden) kommt als Argument.
-- Codes: noSession, expired, wrongMode, badRound, tooEarly. Tests: tests/CraftSession.spec.luau.
-- Zustände (Spec): läuft (Schlag n) -> abgeschlossen; Abbruch und Verfall wertet der Dienst mit den
-- bisherigen Schlägen (fehlende = 0).

local CraftRules = require(script.Parent.CraftRules)

export type Session = {
	id: number,
	recipeId: string,
	stationId: string,
	calm: boolean,
	seed: number,
	catalystId: string?,
	params: CraftRules.StrikeParams,
	startedAt: number,
	expiresAt: number,
	roundStartedAt: number, -- Serveruhr beim Versand der letzten Antwort
	nextRound: number, -- 1 bis strikes; strikes + 1 = alle Schläge gewertet
	points: { number }, -- Punkte je gewertetem Schlag
	hits: { string },
	implausible: number, -- Schläge, die die Plausibilitätsprüfung nicht bestanden haben
	finished: boolean,
}

export type RoundResult = {
	judgement: CraftRules.StrikeJudgement,
	nextZone: number?, -- Mitte der Zone im nächsten Schlag; nil nach dem letzten Schlag
	done: boolean,
}

local CraftSession = {}

function CraftSession.new(
	config: CraftRules.Config,
	recipe: CraftRules.Recipe,
	args: {
		id: number,
		stationId: string,
		calm: boolean,
		seed: number,
		now: number,
		catalystId: string?,
	}
): Session
	return {
		id = args.id,
		recipeId = recipe.id,
		stationId = args.stationId,
		calm = args.calm,
		seed = args.seed,
		catalystId = args.catalystId,
		params = CraftRules.strikeParams(config, recipe.recipeLevel),
		startedAt = args.now,
		expiresAt = args.now + config.expireSeconds,
		roundStartedAt = args.now,
		nextRound = 1,
		points = {},
		hits = {},
		implausible = 0,
		finished = false,
	}
end

function CraftSession.isExpired(session: Session, now: number): boolean
	return now > session.expiresAt
end

-- Mitte der Zielzone im aktuellen (nächsten ungewerteten) Schlag.
function CraftSession.currentZone(config: CraftRules.Config, session: Session): number
	return CraftRules.zoneCenter(config, session.seed, session.nextRound, session.params.zoneWidth)
end

-- Nimmt den Schlag round an. pressMs: Zeitpunkt der ersten Eingabe (nil = keine), pressCount: alle Eingaben.
-- Fehler ändern den Zustand nicht, ein unplausibler Schlag zählt 0 Punkte und rückt trotzdem vor.
function CraftSession.submitRound(
	config: CraftRules.Config,
	session: Session,
	round: number,
	pressMs: number?,
	pressCount: number,
	now: number,
	ping: number
): (boolean, string, RoundResult?)
	if session.finished or session.nextRound > session.params.strikes then
		return false, "noSession", nil
	end
	if session.calm then
		return false, "wrongMode", nil
	end
	if CraftSession.isExpired(session, now) then
		return false, "expired", nil
	end
	if round ~= session.nextRound then
		return false, "badRound", nil
	end
	local zone = CraftSession.currentZone(config, session)
	local judgement = CraftRules.judgeStrike(config, session.params, zone, {
		pressMs = pressMs,
		pressCount = pressCount,
		serverElapsed = now - session.roundStartedAt,
		ping = ping,
	})
	table.insert(session.points, judgement.points)
	table.insert(session.hits, judgement.hit)
	if not judgement.plausible then
		session.implausible += 1
	end
	session.nextRound += 1
	session.roundStartedAt = now
	local done = session.nextRound > session.params.strikes
	if done then
		session.finished = true
	end
	return true,
		"ok",
		{
			judgement = judgement,
			nextZone = if done then nil else CraftSession.currentZone(config, session),
			done = done,
		}
end

-- Ruhiger Modus: abschließen, sobald die feste Dauer vorbei ist.
function CraftSession.finishCalm(
	config: CraftRules.Config,
	session: Session,
	now: number
): (boolean, string)
	if session.finished then
		return false, "noSession"
	end
	if not session.calm then
		return false, "wrongMode"
	end
	if CraftSession.isExpired(session, now) then
		return false, "expired"
	end
	if now - session.startedAt < config.calmSeconds - config.calmToleranceSeconds then
		return false, "tooEarly"
	end
	session.finished = true
	return true, "ok"
end

-- Minispiel-Ergebnis M (0 bis 100). Ruhiger Modus: fester Wert; sonst Summe der gewerteten Schläge.
function CraftSession.score(config: CraftRules.Config, session: Session): number
	if session.calm then
		return config.calmScore
	end
	local sum = 0
	for _, points in session.points do
		sum += points
	end
	return sum
end

-- Kern-Treffer in Folge nach dieser Sitzung (für die Auffälligkeitsmeldung, Spec Schritt 7): setzt die Serie
-- previous fort; ein anderer Treffer setzt sie auf 0.
function CraftSession.coreStreak(session: Session, previous: number): number
	local streak = previous
	for _, hit in session.hits do
		streak = if hit == "core" then streak + 1 else 0
	end
	return streak
end

return CraftSession

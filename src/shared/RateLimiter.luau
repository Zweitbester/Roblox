--!strict
-- RateLimiter: Token-Bucket je Schlüssel (z. B. je Spieler und Remote).
-- Rein: die Zeit kommt als Argument; Tests in tests/RateLimiter.spec.luau.
-- Ein Bucket fasst `burst` Aufrufe und füllt sich mit `perSecond` Aufrufen je Sekunde wieder auf.

type Bucket = {
	tokens: number,
	updatedAt: number,
}

export type RateLimiter = {
	burst: number,
	perSecond: number,
	buckets: { [any]: Bucket },
}

local RateLimiter = {}

-- burst: ganze Zahl >= 1; perSecond: Zahl > 0. Ungültige Werte sind ein Programmierfehler (error).
function RateLimiter.new(burst: number, perSecond: number): RateLimiter
	assert(
		type(burst) == "number" and burst >= 1 and burst % 1 == 0,
		"RateLimiter: burst muss eine ganze Zahl >= 1 sein"
	)
	assert(
		type(perSecond) == "number" and perSecond > 0 and perSecond < math.huge,
		"RateLimiter: perSecond muss eine Zahl > 0 sein"
	)
	return { burst = burst, perSecond = perSecond, buckets = {} }
end

-- Verbraucht einen Aufruf für key zum Zeitpunkt now (Sekunden). True = erlaubt.
function RateLimiter.allow(limiter: RateLimiter, key: any, now: number): boolean
	local bucket = limiter.buckets[key]
	if bucket == nil then
		bucket = { tokens = limiter.burst, updatedAt = now }
		limiter.buckets[key] = bucket
	end

	-- Läuft die Uhr rückwärts, wird nichts aufgefüllt.
	local elapsed = math.max(0, now - bucket.updatedAt)
	bucket.tokens = math.min(limiter.burst, bucket.tokens + elapsed * limiter.perSecond)
	bucket.updatedAt = math.max(bucket.updatedAt, now)

	if bucket.tokens >= 1 then
		bucket.tokens -= 1
		return true
	end
	return false
end

-- Entfernt den Bucket von key (z. B. wenn der Spieler den Server verlässt).
function RateLimiter.forget(limiter: RateLimiter, key: any): ()
	limiter.buckets[key] = nil
end

return RateLimiter

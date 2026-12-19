--!strict
-- Tests für ReplicatedStorage.Shared.BossRules (T-0027, D-0009): Urahn Knorrmahd aus bosses.json.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BossRules = require(ReplicatedStorage.Shared.BossRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local DerivedStats = require(ReplicatedStorage.Shared.DerivedStats)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local function raw(): any
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("bosses")
	return CharacterTestData.deepCopy(require(module :: ModuleScript))
end

local function config(): BossRules.Config
	local loaded, err = BossRules.load(raw(), "knorrmahd")
	return assert(loaded, err)
end

local function derived(): DerivedStats.Config
	return CharacterTestData.rules().derived
end

local function has(list: { BossRules.BossAbility }, id: string): boolean
	for _, ability in list do
		if ability.id == id then
			return true
		end
	end
	return false
end

tests["load: Knorrmahd mit 3 Phasen, Stufe 10, Respawn 8 h"] = function()
	local c = config()
	Expect.equal(#c.phases, 3)
	Expect.equal(c.level, 10)
	Expect.equal(c.respawnHours, 8)
	Expect.equal(c.invulnerableSeconds, 3)
	Expect.equal(c.raidMax, 20)
	Expect.equal(c.summonMonsterId, "wurzelkriecher")
end

tests["load: Lücke in den Phasen, zu kurze Vorwarnung und unbekannter Boss werden abgelehnt"] = function()
	local gap = raw()
	gap.profiles.knorrmahd.phases[2].fromLpFraction = 0.7
	Expect.truthy(select(2, BossRules.load(gap, "knorrmahd")), "Lücke")
	local short = raw()
	short.profiles.knorrmahd.phases[1].abilities[1].telegraphSeconds = 0.5
	Expect.contains(select(2, BossRules.load(short, "knorrmahd")), "Vorwarnung")
	Expect.truthy(select(2, BossRules.load(raw(), "unbekannt")), "unbekannter Boss")
end

tests["maxHp: n = 4 genau 58 800, sonst 210 x (n/4)^0,66 x ML(10) x hpFactor; n begrenzt auf 1..20"] = function()
	local c = config()
	local d = derived()
	Expect.equal(BossRules.maxHp(c, d, 4), 58800, "n = 4")
	for _, n in { 1, 2, 8, 20 } do
		local expected = 210 * (n / 4) ^ 0.66 * 140 * 2
		Expect.near(BossRules.maxHp(c, d, n), expected, 1, "n = " .. n)
	end
	Expect.equal(BossRules.maxHp(c, d, 25), BossRules.maxHp(c, d, 20), "höchstens 20")
	Expect.equal(BossRules.maxHp(c, d, 0), BossRules.maxHp(c, d, 1), "mindestens 1")
end

tests["damageFactor und weaponDamage: 2,0 + 0,05 x (n - 4), Phasenfaktor, Wut"] = function()
	local c = config()
	local d = derived()
	Expect.near(BossRules.damageFactor(c, 4), 2.0, 1e-9)
	Expect.near(BossRules.damageFactor(c, 1), 2.0, 1e-9, "unter 4 kein Abzug")
	Expect.near(BossRules.damageFactor(c, 20), 2.8, 1e-9)
	Expect.near(BossRules.weaponDamage(c, d, 1, 2, 1.0, 0), 64, 1e-9, "32 x 2,0 x 1,0")
	Expect.near(BossRules.weaponDamage(c, d, 1, 1, 1.0, 0), 57.6, 1e-9, "Phase 1: x 0,9")
	Expect.near(
		BossRules.weaponDamage(c, d, 1, 3, 0.7, 0),
		32 * 2 * 1.1 * 0.7,
		1e-9,
		"Phase 3, Wurzelruf"
	)
	Expect.near(BossRules.enrageFactor(c, 15 * 60), 1, 1e-9, "bis 15 min keine Wut")
	Expect.near(BossRules.enrageFactor(c, 16 * 60), 1.1, 1e-9, "+10 % je Minute")
end

tests["Brutwelle: 1 + floor(n / 3) Wurzelkriecher, höchstens 10 gleichzeitig"] = function()
	local c = config()
	Expect.equal(BossRules.summonCount(c, 1, 0), 1)
	Expect.equal(BossRules.summonCount(c, 4, 0), 2)
	Expect.equal(BossRules.summonCount(c, 20, 0), 7)
	Expect.equal(BossRules.summonCount(c, 20, 9), 1, "nur noch ein Platz")
	Expect.equal(BossRules.summonCount(c, 20, 10), 0, "voll")
end

tests["Wurzelruf: 1 + floor(n / 2) Markierungen, in Phase 3 eine mehr"] = function()
	local c = config()
	Expect.equal(BossRules.markerCount(c, 1, 0), 1)
	Expect.equal(BossRules.markerCount(c, 4, 0), 3)
	Expect.equal(BossRules.markerCount(c, 4, 1), 4, "Phase 3")
	Expect.equal(BossRules.markerCount(c, 20, nil), 11)
end

tests["phaseFor: Wechsel bei 66 % und 33 %"] = function()
	local c = config()
	Expect.equal(BossRules.phaseFor(c, 1.0), 1)
	Expect.equal(BossRules.phaseFor(c, 0.67), 1)
	Expect.equal(BossRules.phaseFor(c, 0.66), 2)
	Expect.equal(BossRules.phaseFor(c, 0.34), 2)
	Expect.equal(BossRules.phaseFor(c, 0.33), 3)
	Expect.equal(BossRules.phaseFor(c, 0), 3)
end

tests["Phasenwechsel: 3 s unverwundbar, immer nur ein Wechsel (Fake-Zeit)"] = function()
	local c = config()
	local fight = BossRules.newFight(c, 0)
	Expect.isNil(BossRules.advance(c, fight, 0.9, 5), "noch Phase 1")
	Expect.equal(BossRules.advance(c, fight, 0.65, 10), 2, "unter 66 %")
	Expect.truthy(BossRules.isInvulnerable(fight, 12.9), "unverwundbar")
	Expect.equal(BossRules.isInvulnerable(fight, 13), false, "nach 3 s verwundbar")
	-- Burst bis 20 %: erst muss die Unverwundbarkeit vorbei sein, dann folgt der nächste Wechsel.
	Expect.isNil(
		BossRules.advance(c, fight, 0.2, 11),
		"kein zweiter Wechsel während der Unverwundbarkeit"
	)
	Expect.equal(BossRules.advance(c, fight, 0.2, 13), 3, "danach Phase 3")
	Expect.equal(fight.phase, 3)
	Expect.isNil(BossRules.advance(c, fight, 0.01, 20), "Phase 3 ist die letzte")
end

tests["applyDamage: unverwundbar 0, Rindenhaut 70 %, LP fallen vor der letzten Phase nie unter 1"] = function()
	local c = config()
	local fight = BossRules.newFight(c, 0)
	local hp, applied = BossRules.applyDamage(c, fight, 1000, 100, 0, 1)
	Expect.equal(hp, 900)
	Expect.equal(applied, 100)
	hp, applied = BossRules.applyDamage(c, fight, 1000, 100, 2, 1)
	Expect.equal(applied, 70, "Rindenhaut: solange ein Add lebt")
	hp, applied = BossRules.applyDamage(c, fight, 10, 1000, 0, 1)
	Expect.equal(hp, 1, "Phase 1: nicht unter 1")
	Expect.equal(applied, 9)
	BossRules.advance(c, fight, 0.5, 10)
	hp, applied = BossRules.applyDamage(c, fight, 1000, 100, 0, 11)
	Expect.equal(applied, 0, "unverwundbar beim Wechsel")
	Expect.equal(hp, 1000)
	fight.phase = 3
	fight.invulnerableUntil = 0
	hp, applied = BossRules.applyDamage(c, fight, 10, 1000, 0, 50)
	Expect.equal(hp, 0, "letzte Phase: Tod möglich")
	Expect.equal(applied, 10)
end

tests["nextActions: Takt alle 2,5 s, jeder 3. Takt Stampfer, Wurzelruf alle 12 s (Phase 1)"] = function()
	local c = config()
	local fight = BossRules.newFight(c, 0)
	Expect.equal(#BossRules.nextActions(c, fight, 2.4, true), 0, "zu früh")
	Expect.truthy(has(BossRules.nextActions(c, fight, 2.5, true), "wurzelhieb"), "1. Takt")
	Expect.truthy(has(BossRules.nextActions(c, fight, 5, true), "wurzelhieb"), "2. Takt")
	local third = BossRules.nextActions(c, fight, 7.5, true)
	Expect.truthy(has(third, "stampfer"), "3. Takt: Stampfer")
	Expect.equal(has(third, "wurzelhieb"), false)
	Expect.truthy(has(BossRules.nextActions(c, fight, 10, true), "wurzelhieb"), "4. Takt")
	Expect.truthy(
		has(BossRules.nextActions(c, fight, 12, true), "wurzelruf"),
		"Wurzelruf nach 12 s"
	)
	Expect.equal(has(BossRules.nextActions(c, fight, 13, true), "wurzelruf"), false, "Abklingzeit")
end

tests["nextActions: ohne Ziel kein Takt-Angriff; während der Unverwundbarkeit nichts"] = function()
	local c = config()
	local fight = BossRules.newFight(c, 0)
	Expect.equal(#BossRules.nextActions(c, fight, 3, false), 0, "kein Ziel")
	BossRules.advance(c, fight, 0.5, 20)
	Expect.equal(#BossRules.nextActions(c, fight, 21, true), 0, "unverwundbar")
end

tests["Brutwelle: erste 3 s nach Beginn von Phase 2 (nach der Unverwundbarkeit)"] = function()
	local c = config()
	local fight = BossRules.newFight(c, 0)
	Expect.equal(BossRules.advance(c, fight, 0.5, 100), 2)
	Expect.equal(has(BossRules.nextActions(c, fight, 105.9, true), "broodWave"), false, "zu früh")
	Expect.truthy(has(BossRules.nextActions(c, fight, 106, true), "broodWave"), "103 + 3 s")
	Expect.equal(
		has(BossRules.nextActions(c, fight, 120, true), "broodWave"),
		false,
		"Abklingzeit 25 s"
	)
	Expect.truthy(has(BossRules.nextActions(c, fight, 131, true), "broodWave"), "nach 25 s wieder")
end

tests["rescale: mehr Teilnehmer sofort, weniger erst nach 30 s"] = function()
	local c = config()
	local r: BossRules.Rescale = { n = 1, pendingLowerSince = nil }
	Expect.truthy(BossRules.rescale(c, r, 3, 0), "mehr: sofort")
	Expect.equal(r.n, 3)
	Expect.equal(BossRules.rescale(c, r, 2, 10), false, "weniger: Verzögerung beginnt")
	Expect.equal(BossRules.rescale(c, r, 2, 39.9), false, "noch keine 30 s")
	Expect.truthy(BossRules.rescale(c, r, 2, 40), "30 s vorbei")
	Expect.equal(r.n, 2)
	Expect.equal(BossRules.rescale(c, r, 1, 50), false)
	Expect.equal(BossRules.rescale(c, r, 2, 60), false, "wieder gleich: Verzögerung verfällt")
	Expect.isNil(r.pendingLowerSince)
end

tests["Siegel nach 60 s, Scheitern nach 30 s ohne Lebende"] = function()
	local c = config()
	Expect.equal(BossRules.isSealed(c, 0, 59.9), false)
	Expect.truthy(BossRules.isSealed(c, 0, 60))
	Expect.equal(BossRules.isFailed(c, nil, 100), false, "es leben noch welche")
	Expect.equal(BossRules.isFailed(c, 10, 39.9), false)
	Expect.truthy(BossRules.isFailed(c, 10, 40))
end

tests["eligible: mindestens 50 % anwesend und in den letzten 60 s beigetragen"] = function()
	local c = config()
	Expect.truthy(BossRules.eligible(c, 60, 100, 95, 100), "berechtigt")
	Expect.equal(BossRules.eligible(c, 40, 100, 95, 100), false, "zu kurz da")
	Expect.equal(BossRules.eligible(c, 60, 100, 30, 100), false, "zu lange nichts beigetragen")
	Expect.equal(BossRules.eligible(c, 60, 100, nil, 100), false, "nie beigetragen")
end

tests["Themen-Tor: geschlossen, offen, kurz vor dem Respawn wieder 'awakeningSoon', danach geschlossen"] = function()
	local c = config()
	local win = 1_000_000
	Expect.equal(BossRules.gateState(c, nil, win), "closed", "noch kein Sieg")
	Expect.equal(BossRules.gateState(c, win, win), "open")
	local respawn = 8 * 3600
	Expect.equal(BossRules.gateState(c, win, win + respawn - 601), "open")
	Expect.equal(BossRules.gateState(c, win, win + respawn - 600), "awakeningSoon", "10 min vorher")
	Expect.equal(BossRules.gateState(c, win, win + respawn), "closed", "Boss ist zurück")
	Expect.equal(BossRules.respawnAt(c, win), win + respawn)
end

tests["rewardXp: xpMinutes x Erfahrung je Minute, gerundet"] = function()
	local c = config()
	Expect.equal(BossRules.rewardXp(c, 100.4), 2008)
end

return tests

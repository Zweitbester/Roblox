--!strict
-- Tests für ReplicatedStorage.Shared.SkillCast (T-0019): Abklingzeit, Ressourcen, Prüfung der
-- Einsatz-Absicht (Grenzwerte, manipulierte Anfragen), Wirkungsplan je Rang, Kontrolleffekte.
-- Regeln: design/systems/skills.md („Server / Client“, „Kontrolleffekte“).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local SkillBonus = require(ReplicatedStorage.Shared.SkillBonus)
local SkillCast = require(ReplicatedStorage.Shared.SkillCast)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)
local SkillTestData = require(script.Parent.SkillTestData)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9

local function config(): SkillRules.Config
	return SkillTestData.config()
end

-- Marker für „Wert auf nil setzen“ (ein nil in der Override-Tabelle überschreibt nichts).
local NONE = {}

local function check(overrides: { [string]: any }?): SkillCast.UseCheck
	local base: any = {
		skillId = "wuchtschlag",
		alive = true,
		stunned = false,
		casting = false,
		learnedRank = 1,
		now = 100,
		cooldowns = SkillCast.newCooldowns(),
		resource = 100,
		cost = 15,
		targeting = "target",
		aimAvailable = true,
		distance = 5,
		range = 8,
		lineOfSight = function(): boolean
			return true
		end,
	}
	for key, value in overrides or {} do
		base[key] = if value == NONE then nil else value
	end
	return base
end

local function rates(): SkillCast.Rates
	return {
		rageDecayPerSecond = 6,
		energyPerSecond = 20,
		energyDelaySeconds = 0.5,
		manaPerSecondIdle = 10,
		manaPerSecondCombat = 5,
		combatSeconds = 5,
	}
end

local CAPS: SkillCast.Caps = { rage = 100, energy = 100, mana = 200 }

tests["cooldownSeconds: Grundwert, Änderung je Rang (Phasenschritt −1 s), nie unter der globalen"] = function()
	local c = config()
	Expect.equal(SkillCast.cooldownSeconds(c, "wuchtschlag", 1), 4, "Wuchtschlag Rang 1")
	Expect.equal(SkillCast.cooldownSeconds(c, "wuchtschlag", 5), 4, "Wuchtschlag Rang 5")
	Expect.equal(SkillCast.cooldownSeconds(c, "phasenschritt", 1), 12, "Phasenschritt Rang 1")
	Expect.equal(SkillCast.cooldownSeconds(c, "phasenschritt", 3), 10, "Phasenschritt Rang 3")
	Expect.equal(SkillCast.cooldownSeconds(c, "phasenschritt", 5), 8, "Phasenschritt Rang 5")
	Expect.equal(SkillCast.cooldownSeconds(c, "funkenlanze", 1), 1.5, "Funkenlanze")
	-- Rang 10: Zahlenrang 7,5 ergäbe 5,5 s, die Untergrenze 50 % des Grundwerts hält bei 6 s.
	Expect.equal(SkillCast.cooldownSeconds(c, "phasenschritt", 10), 6, "Untergrenze 50 %")
	Expect.near(SkillCast.cooldownSeconds(c, "wuchtschlag", 1, -0.1), 3.6, EPSILON, "Bonus -10 %")
	local raw = SkillTestData.raw()
	raw.skills.branches.magic.skills.funkenlanze.cooldownSeconds = 0.1
	local fast = SkillRules.load(raw.skills, raw.cast, raw.classes)
	assert(fast, "Konfiguration")
	Expect.equal(
		SkillCast.cooldownSeconds(fast, "funkenlanze", 1),
		fast.globalCooldownSeconds,
		"mindestens die globale Abklingzeit"
	)
end

tests["Abklingzeit: Skill und global, mit Toleranz an der Grenze"] = function()
	local c = config()
	local tolerance = c.cast.cooldownToleranceSeconds
	local cooldowns = SkillCast.commit(c, SkillCast.newCooldowns(), "wuchtschlag", 1, 100)
	Expect.equal(
		SkillCast.isReady(c, cooldowns, "wuchtschlag", 100),
		false,
		"direkt nach dem Einsatz"
	)
	-- Anderer Skill: nur die globale Abklingzeit (0,5 s) zählt.
	local edge = 100 + c.globalCooldownSeconds - tolerance
	Expect.equal(
		SkillCast.isReady(c, cooldowns, "fusstritt", edge),
		true,
		"global: genau an der Grenze"
	)
	Expect.equal(
		SkillCast.isReady(c, cooldowns, "fusstritt", edge - 0.01),
		false,
		"global: knapp zu früh"
	)
	-- Derselbe Skill: 4 s.
	local own = 100 + 4 - tolerance
	Expect.equal(SkillCast.isReady(c, cooldowns, "wuchtschlag", own), true, "Skill: an der Grenze")
	Expect.equal(
		SkillCast.isReady(c, cooldowns, "wuchtschlag", own - 0.01),
		false,
		"Skill: knapp zu früh"
	)
	Expect.near(SkillCast.remaining(cooldowns, "wuchtschlag", 101), 3, EPSILON, "verbleibend")
	Expect.near(SkillCast.remaining(cooldowns, "fusstritt", 100.2), 0.3, 1e-6, "global verbleibend")
	Expect.equal(SkillCast.remaining(cooldowns, "wuchtschlag", 200), 0, "nie negativ")
end

tests["commit: liefert neue Tabellen, Eingabe bleibt unverändert"] = function()
	local c = config()
	local before = SkillCast.newCooldowns()
	local after = SkillCast.commit(c, before, "wuchtschlag", 1, 50)
	Expect.isNil(before.skillReadyAt.wuchtschlag, "Eingabe unverändert")
	Expect.equal(before.globalReadyAt, 0, "global unverändert")
	Expect.equal(after.skillReadyAt.wuchtschlag, 54, "Skill ab 54")
	Expect.equal(after.globalReadyAt, 50.5, "global ab 50,5")
	-- Zweiter Einsatz eines anderen Skills behält den ersten.
	local both = SkillCast.commit(c, after, "fusstritt", 1, 51)
	Expect.equal(both.skillReadyAt.wuchtschlag, 54, "erster Skill bleibt")
	Expect.equal(both.skillReadyAt.fusstritt, 59, "zweiter Skill 8 s")
end

tests["Ressourcen: Wut startet leer, Energie wartet nach Verbrauch, Mana im Kampf langsamer, Obergrenzen"] = function()
	local pools = SkillCast.newPools(CAPS)
	Expect.equal(pools.rage, 0, "Wut leer")
	Expect.equal(pools.energy, 100, "Energie voll")
	Expect.equal(pools.mana, 200, "Mana voll")

	local spent = SkillCast.spend(pools, "energy", 40, 10, 0.5)
	assert(spent, "genug Energie")
	Expect.equal(spent.energy, 60, "Energie 60")
	Expect.equal(pools.energy, 100, "Eingabe unverändert")
	Expect.equal(spent.energyBlockedUntil, 10.5, "Wartezeit 0,5 s")

	-- Während der Wartezeit keine Energie-Regeneration, danach 20/s (auch im Kampf).
	local waiting = SkillCast.regenerate(spent, CAPS, rates(), 10.25, 0.25, true)
	Expect.equal(waiting.energy, 60, "noch gesperrt")
	local regen = SkillCast.regenerate(spent, CAPS, rates(), 10.5, 1, true)
	Expect.near(regen.energy, 80, EPSILON, "20 je Sekunde")
	local capped = SkillCast.regenerate(spent, CAPS, rates(), 20, 100, true)
	Expect.equal(capped.energy, 100, "gedeckelt")

	-- Mana: im Kampf (Einsatz vor weniger als 5 s) halber Wert.
	local manaSpent = SkillCast.spend(pools, "mana", 100, 10, 0.5)
	assert(manaSpent, "genug Mana")
	Expect.equal(manaSpent.mana, 100, "Mana 100")
	Expect.equal(manaSpent.energyBlockedUntil, 0, "Mana-Verbrauch sperrt Energie nicht")
	local fight = SkillCast.regenerate(manaSpent, CAPS, rates(), 12, 1)
	Expect.near(fight.mana, 105, EPSILON, "im Kampf 5 je Sekunde")
	local calm = SkillCast.regenerate(manaSpent, CAPS, rates(), 15.5, 1)
	Expect.near(calm.mana, 110, EPSILON, "außerhalb des Kampfes 10 je Sekunde")

	-- Maximum sinkt (z. B. Gegenstand abgelegt): Wert wird gekürzt.
	local shrunk = SkillCast.regenerate(pools, { rage = 50, energy = 50, mana = 50 }, rates(), 1, 0)
	Expect.equal(shrunk.energy, 50, "Energie gekürzt")
	Expect.equal(shrunk.mana, 50, "Mana gekürzt")
end

tests["Wut: Zuwachs bis 100, Abbau nur außerhalb des Kampfes, nie unter 0, Verbrauch ohne Sperre"] = function()
	local pools = SkillCast.newPools(CAPS)
	local gained = SkillCast.gain(pools, CAPS, "rage", 4)
	Expect.equal(gained.rage, 4, "+4")
	Expect.equal(pools.rage, 0, "Eingabe unverändert")
	Expect.equal(SkillCast.gain(gained, CAPS, "rage", 500).rage, 100, "Obergrenze 100")
	Expect.equal(SkillCast.gain(gained, CAPS, "rage", -50).rage, 0, "nie unter 0")

	local full = SkillCast.gain(pools, CAPS, "rage", 100)
	local inFight = SkillCast.regenerate(full, CAPS, rates(), 5, 2, true)
	Expect.equal(inFight.rage, 100, "im Kampf kein Abbau")
	local outside = SkillCast.regenerate(full, CAPS, rates(), 5, 2, false)
	Expect.near(outside.rage, 88, EPSILON, "6 je Sekunde außerhalb")
	local empty = SkillCast.regenerate(full, CAPS, rates(), 5, 100, false)
	Expect.equal(empty.rage, 0, "nie unter 0")

	local spent = SkillCast.spend(full, "rage", 30, 10, 0.5)
	assert(spent, "genug Wut")
	Expect.equal(spent.rage, 70, "Wut 70")
	Expect.equal(spent.energyBlockedUntil, 0, "Wut sperrt nichts")
	Expect.isNil(SkillCast.spend(gained, "rage", 15, 10, 0.5), "zu wenig Wut")
	Expect.equal(SkillCast.available(full, "rage"), 100, "available")
	Expect.equal(SkillCast.available(full, "mana"), 200, "available Mana")
end

tests["rageFromHitTaken: min(12, 3 + 40 × Schaden / max. LP), Beispiele der Spec"] = function()
	local c = config()
	Expect.near(SkillCast.rageFromHitTaken(c, 20, 200), 7, EPSILON, "20 von 200 LP")
	Expect.near(SkillCast.rageFromHitTaken(c, 100, 200), 12, EPSILON, "100 von 200 LP: Obergrenze")
	Expect.equal(SkillCast.rageFromHitTaken(c, 0, 200), 0, "kein Schaden")
	Expect.equal(SkillCast.rageFromHitTaken(c, 10, 0), 0, "ohne LP")
	Expect.equal(c.rage.max, 100, "Höchstwert")
	Expect.equal(c.rage.gainBasicHit, 4, "Basisangriff +4")
	Expect.equal(c.rage.gainSkillHit, 2, "Skill +2")
end

tests["spend: genau passend geht, ein Hauch zu wenig nicht"] = function()
	local pools = SkillCast.newPools({ rage = 100, energy = 15, mana = 36 })
	Expect.truthy(SkillCast.spend(pools, "energy", 15, 1, 0.5), "Energie genau 15")
	Expect.isNil(SkillCast.spend(pools, "energy", 15.5, 1, 0.5), "Energie 15,5 von 15")
	Expect.truthy(SkillCast.spend(pools, "mana", 36, 1, 0.5), "Mana genau 36")
	Expect.isNil(SkillCast.spend(pools, "mana", 37, 1, 0.5), "Mana 37 von 36")
end

tests["checkUse: gültige Absicht"] = function()
	local ok, code = SkillCast.checkUse(config(), check())
	Expect.equal(ok, true)
	Expect.equal(code, "ok")
end

tests["checkUse: leerer Slot, tot, betäubt, schon beim Aufladen, nicht gelernt"] = function()
	local c = config()
	local function codeOf(overrides: { [string]: any }): string
		local _, code = SkillCast.checkUse(c, check(overrides))
		return code
	end
	Expect.equal(codeOf({ skillId = NONE }), "emptySlot", "leerer Slot")
	Expect.equal(codeOf({ alive = false }), "dead", "tot")
	Expect.equal(codeOf({ stunned = true }), "stunned", "betäubt")
	Expect.equal(codeOf({ casting = true }), "busy", "lädt gerade auf")
	Expect.equal(codeOf({ learnedRank = 0 }), "notLearned", "nicht gelernt")
end

tests["checkUse: Abklingzeit (Skill und global) mit Toleranz"] = function()
	local c = config()
	local cooldowns = SkillCast.commit(c, SkillCast.newCooldowns(), "wuchtschlag", 1, 100)
	local early, code = SkillCast.checkUse(c, check({ cooldowns = cooldowns, now = 100.1 }))
	Expect.equal(early, false, "Skill noch nicht bereit")
	Expect.equal(code, "cooldown")
	local other, otherCode =
		SkillCast.checkUse(c, check({ cooldowns = cooldowns, skillId = "fusstritt", now = 100.2 }))
	Expect.equal(other, false, "global noch nicht bereit")
	Expect.equal(otherCode, "cooldown")
	local ready =
		SkillCast.checkUse(c, check({ cooldowns = cooldowns, skillId = "fusstritt", now = 100.41 }))
	Expect.equal(ready, true, "global bereit (0,5 s minus 0,1 s Toleranz)")
	-- Manipulierte Anfrage: Taste halten und Anfragen im Takt schicken lässt den Skill nicht früher laufen.
	local spam = SkillCast.checkUse(c, check({ cooldowns = cooldowns, now = 103 }))
	Expect.equal(spam, false, "nach 3 s von 4 s")
end

tests["checkUse: Ressource genau passend, knapp zu wenig"] = function()
	local c = config()
	local exact = SkillCast.checkUse(c, check({ resource = 15, cost = 15 }))
	Expect.equal(exact, true, "genau")
	local short, code = SkillCast.checkUse(c, check({ resource = 14.9, cost = 15 }))
	Expect.equal(short, false, "knapp zu wenig")
	Expect.equal(code, "noResource")
end

tests["checkUse: Ziel fehlt, Reichweite (+4 Studs Toleranz), Sichtlinie"] = function()
	local c = config()
	local tolerance = c.validation.rangeToleranceStuds
	Expect.equal(tolerance, 4, "Toleranz aus den Daten")
	local _, none = SkillCast.checkUse(c, check({ aimAvailable = false }))
	Expect.equal(none, "noTarget", "kein Ziel")
	local _, noDistance = SkillCast.checkUse(c, check({ distance = NONE }))
	Expect.equal(noDistance, "noTarget", "ohne Abstand")

	local limit = 8 + tolerance
	local inside = SkillCast.checkUse(c, check({ range = 8, distance = limit }))
	Expect.equal(inside, true, "genau Reichweite + Toleranz")
	local outside, code = SkillCast.checkUse(c, check({ range = 8, distance = limit + 0.01 }))
	Expect.equal(outside, false, "knapp außerhalb")
	Expect.equal(code, "outOfRange")

	local blocked, blockedCode = SkillCast.checkUse(
		c,
		check({
			lineOfSight = function(): boolean
				return false
			end,
		})
	)
	Expect.equal(blocked, false, "Wand dazwischen")
	Expect.equal(blockedCode, "blocked")
end

tests["checkUse: Sichtlinie nur, wenn alles andere passt; nicht bei Flächen und Richtung"] = function()
	local c = config()
	local calls = 0
	local function sight(): boolean
		calls += 1
		return false
	end
	SkillCast.checkUse(c, check({ distance = 50, lineOfSight = sight }))
	SkillCast.checkUse(c, check({ resource = 0, lineOfSight = sight }))
	SkillCast.checkUse(c, check({ learnedRank = 0, lineOfSight = sight }))
	Expect.equal(calls, 0, "teure Prüfung wurde übersprungen")
	SkillCast.checkUse(c, check({ lineOfSight = sight }))
	Expect.equal(calls, 1, "bei sonst gültiger Absicht einmal geprüft")

	local ground = SkillCast.checkUse(c, check({ targeting = "ground", lineOfSight = sight }))
	Expect.equal(ground, true, "Bodenfläche braucht keine Sichtlinie")
	local direction = SkillCast.checkUse(
		c,
		check({ targeting = "direction", aimAvailable = false, distance = NONE })
	)
	Expect.equal(direction, true, "Richtungsskill braucht kein Ziel")
	local selfCast =
		SkillCast.checkUse(c, check({ targeting = "self", aimAvailable = false, distance = NONE }))
	Expect.equal(selfCast, true, "Selbstskill braucht kein Ziel")
	local _, groundMissing = SkillCast.checkUse(
		c,
		check({ targeting = "ground", aimAvailable = false, distance = NONE })
	)
	Expect.equal(groundMissing, "noTarget", "Bodenfläche ohne Zielpunkt")
	local _, groundFar = SkillCast.checkUse(c, check({ targeting = "ground", distance = 999 }))
	Expect.equal(groundFar, "outOfRange", "Zielpunkt zu weit weg")
end

tests["checkUse: Reihenfolge der Codes (billig vor teuer)"] = function()
	local c = config()
	local _, first = SkillCast.checkUse(
		c,
		check({ alive = false, learnedRank = 0, resource = 0, aimAvailable = false })
	)
	Expect.equal(first, "dead", "tot vor allem anderen")
	local _, second =
		SkillCast.checkUse(c, check({ learnedRank = 0, resource = 0, aimAvailable = false }))
	Expect.equal(second, "notLearned", "nicht gelernt vor Ressource")
	local _, third = SkillCast.checkUse(c, check({ resource = 0, aimAvailable = false }))
	Expect.equal(third, "noResource", "Ressource vor Ziel")
end

tests["plan: Skillfaktor wächst je Rang ab Rang 2 (Rang 1 = Grundwert)"] = function()
	local c = config()
	local function factor(id: string, rank: number): number
		return SkillCast.plan(c, id, rank).factor or -1
	end
	Expect.near(factor("wuchtschlag", 1), 1.8, EPSILON, "Wuchtschlag 1")
	Expect.near(factor("wuchtschlag", 5), 2.6, EPSILON, "Wuchtschlag 5")
	Expect.near(factor("wuchtschlag", 6), 2.7, EPSILON, "Wuchtschlag 6: Zahlenrang 5,5")
	Expect.near(factor("wuchtschlag", 10), 3.1, EPSILON, "Wuchtschlag 10: Zahlenrang 7,5")
	Expect.near(factor("erdspalter", 5), 3.7, EPSILON, "Erdspalter 5")
	Expect.near(factor("faecherschuss", 5), 0.92, EPSILON, "Fächerschuss je Geschoss")
	Expect.near(factor("heilendeHand", 3), 2.6, EPSILON, "Heilung")
	Expect.near(factor("segenskreis", 5), 4.6, EPSILON, "Segenskreis gesamt")
	Expect.near(factor("kettenblitz", 2), 1.35, EPSILON, "Kettenblitz")
	Expect.isNil(SkillCast.plan(c, "kampfschrei", 1).factor, "Kampfschrei ohne Schaden")
	Expect.isNil(SkillCast.plan(c, "fangnetz", 1).factor, "Fangnetz ohne Schaden")
end

tests["plan: Zuwächse je Rang bei Dauer, Bonus, Ziele und Schild"] = function()
	local c = config()
	local function plan(id: string, rank: number): SkillCast.Plan
		return SkillCast.plan(c, id, rank)
	end
	Expect.deepEqual({
		plan("kettenblitz", 1).targets,
		plan("kettenblitz", 2).targets,
		plan("kettenblitz", 3).targets,
		plan("kettenblitz", 4).targets,
		plan("kettenblitz", 5).targets,
	}, { 3, 3, 4, 4, 5 }, "Kettenblitz: Ziele nach Rang")
	Expect.equal(plan("kettenblitz", 10).targets, 5, "Kettenblitz: Tabelle endet bei Rang 5")
	Expect.near(plan("kettenblitz", 1).lossPerJump or -1, 0.2, EPSILON, "−20 % je Sprung")
	Expect.near(plan("fangnetz", 1).rootSeconds or -1, 2, EPSILON, "Festhalten Rang 1")
	Expect.near(plan("fangnetz", 5).rootSeconds or -1, 3, EPSILON, "Festhalten Rang 5")
	Expect.near(plan("markieren", 1).markBonus or -1, 0.08, EPSILON, "Markierung Rang 1")
	Expect.near(plan("markieren", 5).markBonus or -1, 0.16, EPSILON, "Markierung Rang 5")
	Expect.equal(plan("markieren", 1).markSeconds, 10, "Markierung 10 s")
	Expect.near(plan("kampfschrei", 1).buffValue or -1, 0.1, EPSILON, "Kampfschrei Rang 1")
	Expect.near(plan("kampfschrei", 5).buffValue or -1, 0.2, EPSILON, "Kampfschrei Rang 5")
	Expect.near(
		plan("kampfschrei", 10).buffValue or -1,
		0.1 + 6.5 * 0.025,
		EPSILON,
		"Kampfschrei Rang 10"
	)
	Expect.equal(plan("kampfschrei", 1).buffKind, "damageBonus", "Schadensbonus")
	Expect.near(plan("klingenfuror", 5).buffValue or -1, 0.6, EPSILON, "Klingenfuror Rang 5")
	Expect.equal(plan("klingenfuror", 1).buffKind, "attackSpeed", "Angriffstempo")
	Expect.near(plan("arkanerSchild", 1).shieldFraction or -1, 0.15, EPSILON, "Schild Rang 1")
	Expect.near(plan("arkanerSchild", 5).shieldFraction or -1, 0.27, EPSILON, "Schild Rang 5")
	Expect.near(plan("giftpfeil", 5).poisonTickFactor or -1, 0.5, EPSILON, "Gift je Tick Rang 5")
	Expect.equal(plan("giftpfeil", 1).poisonTicks, 5, "5 Gift-Ticks")
end

tests["plan: Flächen, Wellen, Aufladen und Segenskreis"] = function()
	local c = config()
	local hail = SkillCast.plan(c, "pfeilhagel", 1)
	Expect.equal(hail.hits, 6, "6 Wellen")
	Expect.near(hail.hitIntervalSeconds, 0.5, EPSILON, "in 3 s")
	Expect.equal(hail.radius, 6, "Durchmesser 12")
	Expect.equal(hail.targeting, "ground")
	local pillar = SkillCast.plan(c, "flammensaeule", 1)
	Expect.equal(pillar.hits, 8, "4 s alle 0,5 s")
	Expect.equal(pillar.radius, 4, "Durchmesser 8")
	Expect.equal(SkillCast.plan(c, "gezielterSchuss", 1).chargeSeconds, 0.8, "Aufladen")
	Expect.equal(SkillCast.plan(c, "wuchtschlag", 1).chargeSeconds, 0, "kein Aufladen")
	local circle = SkillCast.plan(c, "segenskreis", 1)
	Expect.equal(circle.healTotal, true, "Heilfaktor gilt für die ganze Dauer")
	Expect.equal(circle.healRadius, 15, "Umkreis 15")
	Expect.equal(circle.healSeconds, 6, "6 s")
	Expect.equal(SkillCast.plan(c, "heilendeHand", 1).healTotal, false, "Einzelheilung")
	local fan = SkillCast.plan(c, "faecherschuss", 1)
	Expect.equal(fan.projectiles, 5, "5 Geschosse")
	Expect.equal(fan.coneDegrees, 40, "40°-Kegel")
	Expect.equal(SkillCast.plan(c, "phasenschritt", 1).distance, 15, "15 Studs")
	Expect.equal(SkillCast.plan(c, "sturmlauf", 1).distance, 16, "Sprint bis 16 Studs")
end

tests["plan: für jeden Skill und jeden Rang berechenbar, Werte sinnvoll"] = function()
	local c = config()
	for skillId, info in c.skills do
		for rank = 1, c.maxRank do
			local plan = SkillCast.plan(c, skillId, rank)
			Expect.equal(plan.branch, info.branch, skillId .. " Zweig")
			Expect.truthy(plan.hits >= 1, skillId .. " Treffer")
			Expect.truthy((plan.factor or 0) >= 0, skillId .. " Faktor")
			Expect.truthy(
				SkillCast.cooldownSeconds(c, skillId, rank) >= c.globalCooldownSeconds,
				skillId .. " Abklingzeit"
			)
		end
		local targeting = c.cast.skills[skillId].targeting
		if targeting == "target" or targeting == "ground" then
			Expect.truthy(SkillCast.rangeOf(c, skillId) > 0, skillId .. " Reichweite")
		end
	end
end

tests["rangeOf: Reichweiten aus skills.json und skillCast.json"] = function()
	local c = config()
	Expect.equal(SkillCast.rangeOf(c, "gezielterSchuss"), 60, "Gezielter Schuss 60 Studs")
	Expect.equal(SkillCast.rangeOf(c, "funkenlanze"), 50, "Funkenlanze 50 Studs")
	Expect.equal(SkillCast.rangeOf(c, "pfeilhagel"), 50, "Pfeilhagel bis 50 Studs")
	Expect.equal(SkillCast.rangeOf(c, "sturmlauf"), 16, "Sturmlauf bis 16 Studs")
	Expect.equal(SkillCast.rangeOf(c, "wuchtschlag"), 8, "Nahkampf (Annahme)")
	Expect.equal(SkillCast.rangeOf(c, "wirbelhieb"), 0, "ohne Ziel")
end

tests["attributeOf: Zweig-Attribut, Heilung WEI, Faustkämpfer GES"] = function()
	local c = config()
	Expect.equal(SkillCast.attributeOf(c, "wuchtschlag", "krieger"), "strength", "Krieger")
	Expect.equal(
		SkillCast.attributeOf(c, "wuchtschlag", "faustkaempfer"),
		"dexterity",
		"Faustkämpfer"
	)
	Expect.equal(SkillCast.attributeOf(c, "gezielterSchuss", "jaeger"), "dexterity", "Fernkampf")
	Expect.equal(SkillCast.attributeOf(c, "funkenlanze", "magier"), "intelligence", "Magie")
	Expect.equal(SkillCast.attributeOf(c, "heilendeHand", "magier"), "wisdom", "Heilung")
	Expect.equal(SkillCast.attributeOf(c, "segenskreis", "kleriker"), "wisdom", "Gruppenheilung")
end

tests["resourceOf: Nahkampf Wut, Fernkampf Energie, Magie Mana"] = function()
	local c = config()
	Expect.equal(SkillCast.resourceOf(c, "wuchtschlag"), "rage")
	Expect.equal(SkillCast.resourceOf(c, "gezielterSchuss"), "energy")
	Expect.equal(SkillCast.resourceOf(c, "funkenlanze"), "mana")
end

tests["control: Elite halbe Dauer, Boss immun gegen Festhalten/Betäuben, Verlangsamung halbiert"] = function()
	local c = config()
	local duration, strength = SkillCast.control(c, "root", 1, 2, "normal", false)
	Expect.equal(duration, 2, "normal: volle Dauer")
	Expect.equal(strength, 1, "Festhalten ohne Stärke")
	Expect.equal((SkillCast.control(c, "root", 1, 2, "elite", false)), 1, "Elite: halbe Dauer")
	Expect.equal(
		(SkillCast.control(c, "root", 1, 2, "boss", false)),
		0,
		"Boss immun gegen Festhalten"
	)
	Expect.equal(
		(SkillCast.control(c, "stun", 1, 2, "boss", false)),
		0,
		"Boss immun gegen Betäuben"
	)
	Expect.equal(
		(SkillCast.control(c, "stun", 1, 2, "elite", false)),
		1,
		"Elite betäubbar, halbe Dauer"
	)

	local slowDuration, slowStrength = SkillCast.control(c, "slow", 0.4, 2, "boss", false)
	Expect.equal(slowDuration, 2, "Boss: Verlangsamung volle Dauer")
	Expect.near(slowStrength, 0.2, EPSILON, "Boss: Stärke halbiert")
	local _, normalStrength = SkillCast.control(c, "slow", 0.4, 2, "normal", false)
	Expect.equal(normalStrength, 0.4, "normal: volle Stärke")
end

tests["control: gleicher Effekt binnen 10 s auf dasselbe Ziel wirkt nur halb so lange"] = function()
	local c = config()
	Expect.equal(c.control.repeatWindowSeconds, 10, "Fenster 10 s")
	Expect.equal((SkillCast.control(c, "slow", 0.5, 3, "normal", true)), 1.5, "wiederholt")
	Expect.equal(
		(SkillCast.control(c, "slow", 0.5, 3, "elite", true)),
		0.75,
		"Elite und wiederholt"
	)
	Expect.equal((SkillCast.control(c, "root", 1, 2, "boss", true)), 0, "Boss bleibt immun")
end

tests["applyBonuses: Kosten, Abklingzeit, Reichweite, Radius, Dauer, Ziele, Krit, Erstattung, Schild, Tempo"] = function()
	local c = config()
	local function bonus(id: string, rank: number): SkillBonus.Bonus
		local data = assert(c.bonuses, "Boni fehlen")
		return {
			index = 1,
			effectId = id,
			params = table.clone(data.effects[id].values[tostring(rank)]),
			implemented = SkillBonus.IMPLEMENTED[id] == true,
		}
	end
	local costFactor, cooldownFactor = SkillCast.bonusFactors({
		bonus("costFactor", 5),
		bonus("cooldownFactor", 10),
	})
	Expect.near(costFactor, -0.1, EPSILON, "Kosten Rang 5")
	Expect.near(cooldownFactor, -0.15, EPSILON, "Abklingzeit Rang 10")
	Expect.equal(select(1, SkillCast.bonusFactors({})), 0, "ohne Boni")

	local base = SkillCast.plan(c, "pfeilhagel", 1)
	local radius = SkillCast.applyBonuses(base, { bonus("radiusAdd", 8) })
	Expect.near((radius.radius or 0) - (base.radius or 0), 3, EPSILON, "Radius +3 Studs")
	Expect.isNil(base.selfShieldFraction, "Eingabe unverändert")

	local pillar = SkillCast.plan(c, "flammensaeule", 1)
	local longer = SkillCast.applyBonuses(pillar, { bonus("durationFactor", 10) })
	Expect.near(
		longer.hitIntervalSeconds,
		pillar.hitIntervalSeconds * 1.3,
		EPSILON,
		"Takt wächst mit"
	)

	local rangeBase = SkillCast.plan(c, "gezielterSchuss", 1)
	local ranged =
		SkillCast.applyBonuses(rangeBase, { bonus("distanceAdd", 10), bonus("critAdd", 5) })
	Expect.equal(ranged.rangeAdd, 6, "Reichweite +6")
	Expect.equal(SkillCast.rangeOf(c, "gezielterSchuss", ranged.rangeAdd), 66, "rangeOf mit Bonus")
	Expect.near(ranged.critAdd, 0.05, EPSILON, "Krit +5 %")

	local chain =
		SkillCast.applyBonuses(SkillCast.plan(c, "kettenblitz", 1), { bonus("extraTargets", 10) })
	Expect.equal(chain.targets, 5, "3 + 2 Ziele")
	local fan =
		SkillCast.applyBonuses(SkillCast.plan(c, "faecherschuss", 1), { bonus("extraTargets", 8) })
	Expect.equal(fan.projectiles, 6, "5 + 1 Geschosse")

	local shielded = SkillCast.applyBonuses(SkillCast.plan(c, "wuchtschlag", 1), {
		bonus("selfShield", 5),
		bonus("moveSpeedOnUse", 8),
		bonus("damageReductionOnUse", 10),
		bonus("resourceRefund", 10),
	})
	Expect.near(shielded.selfShieldFraction or -1, 0.03, EPSILON, "Schild 3 %")
	Expect.equal(shielded.selfShieldSeconds, 4, "Schild 4 s")
	Expect.near(shielded.selfSpeedValue or -1, 0.15, EPSILON, "Tempo +15 %")
	Expect.near(shielded.selfReductionValue or -1, 0.15, EPSILON, "weniger Schaden 15 %")
	Expect.near(shielded.refundFraction, 0.3, EPSILON, "Erstattung 30 %")

	local aimed = SkillCast.applyBonuses(
		SkillCast.plan(c, "gezielterSchuss", 1),
		{ bonus("chargeFactor", 10), bonus("slowOnHit", 10) }
	)
	Expect.near(aimed.chargeSeconds, 0.8 * 0.7, EPSILON, "Aufladezeit -30 %")
	Expect.near(aimed.slow or -1, 0.35, EPSILON, "Verlangsamung 35 %")
	Expect.equal(aimed.slowSeconds, 2.5, "für 2,5 s")

	-- Nicht umgesetzte Wirkungen ändern nichts.
	local ignored = SkillCast.applyBonuses(
		SkillCast.plan(c, "wuchtschlag", 1),
		{ bonus("echo", 10), bonus("stunOnHit", 10), bonus("cooldownResetChance", 10) }
	)
	Expect.deepEqual(
		ignored,
		SkillCast.plan(c, "wuchtschlag", 1),
		"echo, stunOnHit, cooldownResetChance ohne Wirkung"
	)
end

return tests

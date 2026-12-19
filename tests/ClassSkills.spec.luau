--!strict
-- Tests für die Klassen-Skills als zweite Skill-Quelle (T-0028): SkillRules (Laden, Freischaltung, Slots,
-- Nebenklassen-Grenze, Prüfung), ClassSkillCast (Einsatzdaten aus classSkills.json) und SkillCast.plan.
-- Regeln: design/systems/class-skills.md, classes.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ClassSkillCast = require(ReplicatedStorage.Shared.ClassSkillCast)
local ClassTestData = require(script.Parent.ClassTestData)
local Expect = require(script.Parent.Expect)
local SkillCast = require(ReplicatedStorage.Shared.SkillCast)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

local TOLERANCE = 1e-9
local CLASS_SKILL_COUNT = 132
local PASSIVE_COUNT = 9
local ZONE_RANGE = 30

local tests: { [string]: () -> () } = {}

local function config(): SkillRules.Config
	return ClassTestData.skillConfig()
end

local function has(list: { string }, key: string): boolean
	return table.find(list, key) ~= nil
end

tests["load: 132 Klassen-Skills ohne Tiers, davon 9 passiv; Zweig-Skills bleiben unverändert"] = function()
	local c = config()
	local total, passive = 0, 0
	for id, info in c.classSkills do
		total += 1
		Expect.equal(info.id, id, id .. " Id")
		Expect.equal(info.isClass, true, id .. " Klassen-Skill")
		Expect.equal(info.tier, 0, id .. " ohne Tier")
		Expect.truthy(info.cast, id .. " Einsatzdaten")
		if info.passive then
			passive += 1
			Expect.equal(info.supported, false, id .. " passiv: nicht einsetzbar")
		end
		Expect.equal(
			info.supported,
			info.cast ~= nil and info.cast.shape ~= "unsupported" and info.cast.shape ~= "passive",
			id .. " supported passt zur Ausführungsart"
		)
		Expect.isNil(c.skills[id], id .. " nicht auch Zweig-Skill")
	end
	Expect.equal(total, CLASS_SKILL_COUNT, "Anzahl")
	Expect.equal(passive, PASSIVE_COUNT, "passive Skills")
	for id, info in c.skills do
		Expect.equal(info.isClass, false, id .. " Zweig-Skill")
		Expect.equal(info.supported, true, id .. " einsetzbar")
		Expect.equal(info.passive, false, id .. " nicht passiv")
	end
	Expect.equal(c.maxSubSkills, 2, "Nebenklassen-Skills in Slots")
end

tests["load: Mehrheit der Klassen-Skills ist einsetzbar, der Rest ist ehrlich als unsupported markiert"] = function()
	local c = config()
	local supported, unsupported = 0, 0
	for _, info in c.classSkills do
		if info.supported then
			supported += 1
		elseif not info.passive then
			unsupported += 1
		end
	end
	Expect.equal(supported + unsupported + PASSIVE_COUNT, CLASS_SKILL_COUNT, "Summe")
	Expect.truthy(supported >= 70, "mindestens 70 einsetzbar, sind " .. supported)
	Expect.truthy(unsupported >= 1, "es gibt Skills ohne Ausführung")
end

tests["load ohne classSkills.json: keine Klassen-Skills, Zweig-Skills wie zuvor"] = function()
	local raw = ClassTestData.skillRaw()
	local c = assert(SkillRules.load(raw.skills, raw.cast, raw.classes))
	Expect.isNil(next(c.classSkills), "keine Klassen-Skills")
	Expect.isNil(SkillRules.skillInfo(c, "schildschlag"), "unbekannt")
	Expect.equal(SkillRules.isClassSkill(c, "schildschlag"), false, "kein Klassen-Skill")
	local _, code = SkillRules.assign(
		c,
		SkillRules.newState(),
		ClassTestData.skillContext(10, { schildschlag = "main" }),
		1,
		"schildschlag"
	)
	Expect.equal(code, "unknownSkill", "Zuweisung")
end

tests["load: fehlerhafte classSkills.json werden mit Meldung abgelehnt"] = function()
	local function loadWith(change: (any) -> ()): (SkillRules.Config?, string?)
		local raw = ClassTestData.skillRaw()
		change(raw.classSkills)
		return SkillRules.load(raw.skills, raw.cast, raw.classes, raw.classSkills)
	end
	local c, err = loadWith(function(data)
		data.skills.wuchtschlag = table.clone(data.skills.schildschlag)
	end)
	Expect.isNil(c, "Id doppelt")
	Expect.contains(err, "wuchtschlag", "Meldung nennt den Skill")

	c, err = loadWith(function(data)
		data.skills.schildschlag.branch = "gibtEsNicht"
	end)
	Expect.isNil(c, "Zweig unbekannt")
	Expect.contains(err, "schildschlag", "Meldung nennt den Skill")

	c = loadWith(function(data)
		data.skills.schildschlag.cooldownSeconds = 0
	end)
	Expect.isNil(c, "einsetzbarer Skill ohne Abklingzeit")

	c = loadWith(function(data)
		data.skills.schildschlag.cost = nil
	end)
	Expect.isNil(c, "Kosten fehlen")

	c = loadWith(function(data)
		data.cast = nil
	end)
	Expect.isNil(c, "cast fehlt")

	c = loadWith(function(data)
		data.cast.zoneRangeStuds = 0
	end)
	Expect.isNil(c, "Zonenreichweite 0")

	c = loadWith(function(data)
		data.skills = nil
	end)
	Expect.isNil(c, "skills fehlt")
end

tests["Einsatzdaten: Ausführungsart, Zielart und Reichweite aus den Daten"] = function()
	local c = config()
	local expected = {
		schildschlag = { "strike", "target", 4 },
		lanzenangriff = { "dash", "target", 20 },
		elementarschlag = { "strike", "target", 40 },
		tausendFaeuste = { "strike", "target", 4 },
		sturmDerElemente = { "ground", "ground", 40 },
		heiligesFeuer = { "ground", "ground", 35 },
		windstoss = { "sector", "direction", 10 },
		sturmflut = { "line", "direction", 20 },
		pfeilDerElemente = { "line", "direction", 40 },
		rankenbett = { "ground", "ground", ZONE_RANGE },
		brandfackel = { "ground", "ground", ZONE_RANGE },
		lichtsegen = { "healZone", "self", nil },
		waldregen = { "healZone", "self", nil },
		schutzsiegel = { "shield", "self", nil },
		bollwerkRuf = { "shield", "self", nil },
		schildwall = { "buff", "self", nil },
		kampflied = { "buff", "self", nil },
	}
	for id, row in expected do
		local info = c.classSkills[id]
		assert(info and info.cast, id .. " fehlt")
		Expect.equal(info.cast.shape, row[1], id .. " Art")
		Expect.equal(info.cast.targeting, row[2], id .. " Ziel")
		Expect.equal(info.cast.rangeStuds, row[3], id .. " Reichweite")
		Expect.equal(info.supported, true, id .. " einsetzbar")
		if row[3] ~= nil then
			Expect.equal(SkillCast.rangeOf(c, id), row[3], id .. " rangeOf")
		end
	end
end

tests["nicht ausführbare Skills: Spott, Beschwörung, Falle sind unsupported, Passive haben keinen Slot"] = function()
	local c = config()
	for _, id in { "herausfordern", "tierruf", "dornenfalle", "verschwinden", "ehrenduell" } do
		local info = c.classSkills[id]
		assert(info and info.cast, id .. " fehlt")
		Expect.equal(info.supported, false, id .. " nicht einsetzbar")
		Expect.equal(info.cast.shape, "unsupported", id .. " Art")
		Expect.equal(info.passive, false, id .. " nicht passiv")
	end
	for _, id in { "wutstau", "schwererBolzen" } do
		local info = c.classSkills[id]
		assert(info and info.cast, id .. " fehlt")
		Expect.equal(info.passive, true, id .. " passiv")
		Expect.equal(info.cast.shape, "passive", id .. " Art")
	end
end

tests["derive: Zusatzeffekte ohne Wirkung stehen in ignored"] = function()
	local c = config()
	Expect.truthy(has(c.classSkills.schildschlag.ignored, "stunSeconds"), "Betäubung")
	Expect.truthy(has(c.classSkills.elementarschlag.ignored, "elementEffect"), "Elementeffekt")
	Expect.truthy(has(c.classSkills.henkersschlag.ignored, "bonusVsLowHp"), "Bonus gegen Schwache")
	Expect.truthy(has(c.classSkills.eisenwall.ignored, "extra"), "Zusatz")
	Expect.equal(#c.classSkills.tausendFaeuste.ignored, 0, "alles umgesetzt")
end

tests["derive: Voraussetzung und Nachteil machen einen Skill unsupported statt ihn zu verfälschen"] = function()
	local config_ = { zoneRangeStuds = ZONE_RANGE }
	local base = {
		branch = "melee",
		kind = "strike",
		cost = 10,
		cooldownSeconds = 5,
		factor = 1,
		rangeStuds = 4,
	}
	local plain = ClassSkillCast.derive(base, config_)
	Expect.equal(plain.supported, true, "Grundfall")
	local requires = ClassSkillCast.derive({
		branch = "melee",
		kind = "strike",
		cost = 10,
		cooldownSeconds = 5,
		factor = 1,
		rangeStuds = 4,
		requires = "behind",
	}, config_)
	Expect.equal(requires.supported, false, "requires")
	Expect.equal(requires.reason, "requires", "Grund")
	local drawback = ClassSkillCast.derive({
		branch = "melee",
		kind = "buff",
		cost = 10,
		cooldownSeconds = 5,
		effect = "damageDealt",
		value = 0.1,
		drawback = {},
	}, config_)
	Expect.equal(drawback.supported, false, "drawback")
	local delayed = ClassSkillCast.derive({
		branch = "melee",
		kind = "strike",
		cost = 10,
		cooldownSeconds = 5,
		factor = 1,
		rangeStuds = 4,
		delaySeconds = 2,
	}, config_)
	Expect.equal(delayed.reason, "delay", "Verzögerung")
	local unknownBuff = ClassSkillCast.derive({
		branch = "melee",
		kind = "buff",
		cost = 10,
		cooldownSeconds = 5,
		effect = "moveSpeed",
		value = 0.1,
	}, config_)
	Expect.equal(unknownBuff.supported, false, "unbekannte Buff-Wirkung")
	local zoneWithoutEffect = ClassSkillCast.derive(
		{ branch = "magic", kind = "zone", cost = 10, cooldownSeconds = 5, radiusStuds = 5 },
		config_
	)
	Expect.equal(zoneWithoutEffect.reason, "noEffect", "Zone ohne Wirkung")
	local healWithoutFactor = ClassSkillCast.derive(
		{ branch = "magic", kind = "heal", cost = 10, cooldownSeconds = 5 },
		config_
	)
	Expect.equal(healWithoutFactor.reason, "noFactor", "Heilung ohne Faktor")
	local unknownKind = ClassSkillCast.derive(
		{ branch = "melee", kind = "gibtEsNicht", cost = 1, cooldownSeconds = 1 },
		config_
	)
	Expect.equal(unknownKind.reason, "kind", "unbekannte Art")
end

tests["ClassSkillCast.load: nur eine positive Zonenreichweite ist gültig"] = function()
	Expect.truthy(ClassSkillCast.load({ zoneRangeStuds = 30 }), "gültig")
	Expect.isNil(ClassSkillCast.load({ zoneRangeStuds = 0 }), "0")
	Expect.isNil(ClassSkillCast.load({ zoneRangeStuds = -5 }), "negativ")
	Expect.isNil(ClassSkillCast.load({ zoneRangeStuds = math.huge }), "unendlich")
	Expect.isNil(ClassSkillCast.load({ zoneRangeStuds = 0 / 0 }), "NaN")
	Expect.isNil(ClassSkillCast.load({ zoneRangeStuds = "30" }), "Text")
	Expect.isNil(ClassSkillCast.load(nil), "fehlt")
end

tests["usableRank: Klassen-Skill 1 nur bei Freischaltung, Passive nie, Zweig-Skills wie zuvor"] = function()
	local c = config()
	local state = SkillRules.newState()
	Expect.equal(
		SkillRules.usableRank(c, state, ClassTestData.skillContext(10, nil), "schildschlag"),
		0,
		"ohne Klassen"
	)
	Expect.equal(
		SkillRules.usableRank(c, state, ClassTestData.skillContext(10, {}), "schildschlag"),
		0,
		"nicht freigeschaltet"
	)
	Expect.equal(
		SkillRules.usableRank(
			c,
			state,
			ClassTestData.skillContext(10, { schildschlag = "main" }),
			"schildschlag"
		),
		1,
		"Hauptklasse"
	)
	Expect.equal(
		SkillRules.usableRank(
			c,
			state,
			ClassTestData.skillContext(10, { schildschlag = "sub" }),
			"schildschlag"
		),
		1,
		"Nebenklasse"
	)
	Expect.equal(
		SkillRules.usableRank(
			c,
			state,
			ClassTestData.skillContext(10, { wutstau = "main" }),
			"wutstau"
		),
		0,
		"passiv"
	)
	Expect.equal(
		SkillRules.usableRank(c, state, ClassTestData.skillContext(10, nil), "wuchtschlag"),
		0,
		"Zweig-Skill ungelernt"
	)
	state.ranks.wuchtschlag = 2
	Expect.equal(
		SkillRules.usableRank(c, state, ClassTestData.skillContext(10, nil), "wuchtschlag"),
		2,
		"Zweig-Skill gelernt"
	)
end

tests["assign: Klassen-Skill in einen Slot legen, Fehlercodes"] = function()
	local c = config()
	local state = SkillRules.newState()
	local ctx = ClassTestData.skillContext(
		10,
		{ schildschlag = "main", lanzenangriff = "main", wutstau = "main" }
	)
	local updated, code = SkillRules.assign(c, state, ctx, 2, "schildschlag")
	assert(updated, tostring(code))
	Expect.equal(updated.slots["2"], "schildschlag", "Slot 2")
	Expect.isNil(state.slots["2"], "Eingabe unverändert")

	local moved = assert(SkillRules.assign(c, updated, ctx, 4, "schildschlag"))
	Expect.isNil(moved.slots["2"], "alter Slot leer")
	Expect.equal(moved.slots["4"], "schildschlag", "neuer Slot")

	local _, passive = SkillRules.assign(c, state, ctx, 1, "wutstau")
	Expect.equal(passive, "passive", "passiver Skill")
	local _, locked = SkillRules.assign(c, state, ctx, 1, "lichtsegen")
	Expect.equal(locked, "notLearned", "nicht freigeschaltet")
	local _, unknown = SkillRules.assign(c, state, ctx, 1, "gibtEsNicht")
	Expect.equal(unknown, "unknownSkill", "unbekannt")
	local _, slot = SkillRules.assign(c, state, ctx, 7, "schildschlag")
	Expect.equal(slot, "invalidSlot", "Slot 7")
	local cleared = assert(SkillRules.assign(c, updated, ctx, 2, nil))
	Expect.isNil(cleared.slots["2"], "Slot leeren")
end

tests["assign: höchstens zwei Skills, die nur die Nebenklasse liefert, in den Slots"] = function()
	local c = config()
	local ctx = ClassTestData.skillContext(10, {
		schildschlag = "sub",
		lanzenangriff = "sub",
		elementarschlag = "sub",
		sprungtritt = "main",
	})
	local state = SkillRules.newState()
	state = assert(SkillRules.assign(c, state, ctx, 1, "schildschlag"))
	state = assert(SkillRules.assign(c, state, ctx, 2, "lanzenangriff"))
	local blocked, code = SkillRules.assign(c, state, ctx, 3, "elementarschlag")
	Expect.isNil(blocked, "dritter Nebenklassen-Skill")
	Expect.equal(code, "subLimit", "Code")
	local mainOk = SkillRules.assign(c, state, ctx, 3, "sprungtritt")
	Expect.truthy(mainOk, "Hauptklassen-Skill geht immer")
	Expect.equal(SkillRules.subSkillsInSlots(c, state, ctx), 2, "Zählung")
	-- Einen vorhandenen Nebenklassen-Skill in einen anderen Slot zu ziehen bleibt erlaubt.
	local swapped = SkillRules.assign(c, state, ctx, 5, "schildschlag")
	Expect.truthy(swapped, "umlegen")
end

tests["pruneClassSlots: nicht mehr freigeschaltete Klassen-Skills verlassen die Slots, Zweig-Skills bleiben"] = function()
	local c = config()
	local state = SkillRules.newState()
	state.ranks.wuchtschlag = 1
	state.slots = { ["1"] = "schildschlag", ["2"] = "lanzenangriff", ["3"] = "wuchtschlag" }
	local ctx = ClassTestData.skillContext(10, { schildschlag = "main" })
	local pruned, changed = SkillRules.pruneClassSlots(c, state, ctx)
	Expect.equal(changed, true, "geändert")
	Expect.equal(pruned.slots["1"], "schildschlag", "bleibt")
	Expect.isNil(pruned.slots["2"], "entfernt")
	Expect.equal(pruned.slots["3"], "wuchtschlag", "Zweig-Skill bleibt")
	Expect.equal(state.slots["2"], "lanzenangriff", "Eingabe unverändert")

	local same, unchanged = SkillRules.pruneClassSlots(c, pruned, ctx)
	Expect.equal(unchanged, false, "nichts mehr zu tun")
	Expect.deepEqual(same.slots, pruned.slots, "Slots gleich")

	local noClass, all = SkillRules.pruneClassSlots(c, pruned, ClassTestData.skillContext(10, nil))
	Expect.equal(all, true, "ohne Klassen fallen alle Klassen-Skills heraus")
	Expect.isNil(noClass.slots["1"], "Slot 1 leer")
	Expect.equal(noClass.slots["3"], "wuchtschlag", "Zweig-Skill bleibt")
end

tests["pruneClassSlots: zu viele Nebenklassen-Skills, die höchsten Slots fallen zuerst heraus"] = function()
	local c = config()
	local state = SkillRules.newState()
	state.slots = {
		["1"] = "schildschlag",
		["3"] = "lanzenangriff",
		["5"] = "elementarschlag",
		["6"] = "sprungtritt",
	}
	local ctx = ClassTestData.skillContext(10, {
		schildschlag = "sub",
		lanzenangriff = "sub",
		elementarschlag = "sub",
		sprungtritt = "main",
	})
	local pruned, changed = SkillRules.pruneClassSlots(c, state, ctx)
	Expect.equal(changed, true, "geändert")
	Expect.equal(pruned.slots["1"], "schildschlag", "Slot 1")
	Expect.equal(pruned.slots["3"], "lanzenangriff", "Slot 3")
	Expect.isNil(pruned.slots["5"], "Slot 5 überzählig")
	Expect.equal(pruned.slots["6"], "sprungtritt", "Hauptklassen-Skill bleibt")
end

tests["validate: Klassen-Skill im Slot ist gültig, passiver oder unbekannter nicht"] = function()
	local c = config()
	local ctx = ClassTestData.skillContext(10, nil)
	local state = SkillRules.newState()
	state.slots = { ["1"] = "schildschlag" }
	Expect.isNil(SkillRules.validate(c, state, ctx), "Klassen-Skill ohne gekauften Rang")
	state.slots = { ["1"] = "wutstau" }
	Expect.contains(SkillRules.validate(c, state, ctx), "passiv", "passiv")
	state.slots = { ["1"] = "gibtEsNicht" }
	Expect.truthy(SkillRules.validate(c, state, ctx), "unbekannt")
	state.slots = { ["1"] = "schildschlag", ["2"] = "schildschlag" }
	Expect.contains(SkillRules.validate(c, state, ctx), "zwei Slots", "doppelt")
end

tests["Kosten, Abklingzeit, Ressource und Attribut folgen den Daten des Klassen-Skills"] = function()
	local c = config()
	Expect.equal(SkillRules.resourceCost(c, "schildschlag", 10), 28, "Ausdauer fest")
	local divisor = c.manaCostLevelDivisor
	Expect.equal(
		SkillRules.resourceCost(c, "lichtsegen", 30),
		math.ceil(12 * (1 + 30 / divisor) - 1e-9),
		"Mana wächst mit der Stufe"
	)
	Expect.equal(SkillCast.cooldownSeconds(c, "schildschlag", 1), 14, "Abklingzeit")
	Expect.equal(SkillCast.cooldownSeconds(c, "schildschlag", 5), 14, "Rang ändert nichts")
	Expect.equal(SkillCast.resourceOf(c, "schildschlag"), "stamina", "Zweig melee")
	Expect.equal(SkillCast.resourceOf(c, "lichtsegen"), "mana", "Zweig magic")
	Expect.equal(
		SkillCast.attributeOf(c, "schildschlag", "krieger"),
		c.branches.melee.attribute,
		"Attribut"
	)
	Expect.equal(
		SkillCast.attributeOf(c, "lichtsegen", "kleriker"),
		c.branches.magic.attributeHealing,
		"Heilung nutzt das Heil-Attribut"
	)
end

tests["plan: Schlag mit mehreren Treffern, Anlauf, Gift"] = function()
	local c = config()
	local fists = SkillCast.plan(c, "tausendFaeuste", 1)
	Expect.equal(fists.shape, "strike", "Art")
	Expect.equal(fists.multiHit, 12, "12 Treffer")
	Expect.near(fists.factor or 0, 0.4, TOLERANCE, "Faktor je Treffer")
	Expect.equal(fists.rank, 1, "Rang 1")
	local double = SkillCast.plan(c, "doppelhieb", 1)
	Expect.equal(double.multiHit, 2, "zwei Treffer")
	local lance = SkillCast.plan(c, "lanzenangriff", 1)
	Expect.equal(lance.shape, "dash", "Anlauf")
	Expect.equal(lance.distance, 20, "Strecke")
	Expect.equal(lance.knockbackStuds, 3, "Rückstoß")
	local thorn = SkillCast.plan(c, "dornenpeitsche", 1)
	Expect.equal(thorn.poisonTicks, 3, "Gift-Takte")
	Expect.near(thorn.poisonTickFactor or 0, 0.2, TOLERANCE, "Gift-Faktor")
	Expect.equal(thorn.poisonSeconds, 3, "Gift-Dauer")
end

tests["plan: Fläche, Kegel, Linie und Bodenzonen"] = function()
	local c = config()
	local storm = SkillCast.plan(c, "sturmDerElemente", 1)
	Expect.equal(storm.shape, "ground", "Art")
	Expect.equal(storm.hits, 5, "fünf Wellen")
	Expect.near(storm.hitIntervalSeconds, 1, TOLERANCE, "Dauer / Wellen")
	Expect.equal(storm.radius, 12, "Radius")
	local wind = SkillCast.plan(c, "windstoss", 1)
	Expect.equal(wind.shape, "sector", "Kegel")
	Expect.equal(wind.coneDegrees, 90, "Winkel")
	Expect.equal(wind.knockbackStuds, 5, "Rückstoß")
	local line = SkillCast.plan(c, "sturmflut", 1)
	Expect.equal(line.shape, "line", "Linie")
	Expect.equal(line.length, 20, "Länge")
	local snare = SkillCast.plan(c, "rankenbett", 1)
	Expect.equal(snare.shape, "ground", "Zone")
	Expect.isNil(snare.factor, "ohne Schaden")
	Expect.near(snare.slow or 0, 0.4, TOLERANCE, "Verlangsamung")
	Expect.equal(snare.slowSeconds, 6, "für die Dauer der Zone")
	local roots = SkillCast.plan(c, "wurzelgriff", 1)
	Expect.near(roots.rootSeconds or 0, 2.5, TOLERANCE, "Festhalten")
end

tests["plan: Heilung, Schilde und Verstärkungen"] = function()
	local c = config()
	local single = SkillCast.plan(c, "lichtsegen", 1)
	Expect.equal(single.shape, "healZone", "Heilung über Zeit")
	Expect.equal(single.healTicks, 8, "acht Takte")
	Expect.equal(single.healSeconds, 8, "Dauer")
	Expect.equal(single.healSelfOnly, true, "Ziel „ally“ gilt als Selbst")
	Expect.equal(single.healTotal, true, "Faktor gilt für die ganze Dauer")
	local group = SkillCast.plan(c, "waldregen", 1)
	Expect.equal(group.healSelfOnly, false, "Gruppe")
	Expect.equal(group.healRadius, 12, "Radius")

	local own = SkillCast.plan(c, "schutzsiegel", 1)
	Expect.near(own.shieldFraction or 0, 0.12, TOLERANCE, "Anteil")
	Expect.equal(own.shieldSeconds, 8, "Dauer")
	Expect.isNil(own.shieldRadius, "nur auf sich")
	local wall = SkillCast.plan(c, "bollwerkRuf", 1)
	Expect.near(wall.shieldFraction or 0, 0.25, TOLERANCE, "Anteil des Wirkenden")
	Expect.equal(wall.shieldRadius, 20, "Gruppenschild")

	local reduce = SkillCast.plan(c, "schildwall", 1)
	Expect.equal(reduce.buffKind, "damageReduction", "Schadensminderung")
	Expect.near(reduce.buffValue or 0, 0.3, TOLERANCE, "Wert")
	Expect.equal(reduce.buffSeconds, 5, "Dauer")
	Expect.isNil(reduce.buffRadius, "nur auf sich")
	local song = SkillCast.plan(c, "kampflied", 1)
	Expect.equal(song.buffKind, "damageBonus", "Schadensbonus")
	Expect.equal(song.buffRadius, 20, "Gruppe")
	local drums = SkillCast.plan(c, "kriegstrommel", 1)
	Expect.equal(drums.buffKind, "attackSpeed", "Angriffstempo")
end

tests["plan: jeder einsetzbare Klassen-Skill ergibt einen Plan mit Rang 1 und passender Ausführungsart"] = function()
	local c = config()
	for id, info in c.classSkills do
		if info.supported then
			local plan = SkillCast.plan(c, id, 1)
			Expect.equal(plan.id, id, id .. " Id")
			Expect.equal(plan.rank, 1, id .. " Rang")
			Expect.equal(plan.shape, info.cast and info.cast.shape, id .. " Art")
			Expect.truthy(plan.multiHit >= 1, id .. " mindestens ein Treffer")
			Expect.truthy(plan.hits >= 1, id .. " mindestens eine Welle")
			if info.def.kind == "strike" or info.def.kind == "area" or info.def.kind == "zone" then
				Expect.truthy(
					plan.factor ~= nil or info.def.kind == "zone",
					id .. " Schaden hat einen Faktor"
				)
			end
			Expect.truthy(SkillCast.cooldownSeconds(c, id, 1) > 0, id .. " Abklingzeit")
		end
	end
end

return tests

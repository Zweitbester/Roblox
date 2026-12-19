--!strict
-- Tests für ReplicatedStorage.Shared.ClassBonus und die Einrechnung der Hauptklasse in
-- CharacterRules.summary und CombatRules (T-0033): Attributbonus nach Seltenheit (2 : 1), LP-Faktor,
-- Rüstungsart, Passive (Nebenklasse zu 50 %, D-0020). Beispielwerte: design/systems/classes.md
-- (gewöhnlich +0, ungewöhnlich +3, selten +6, episch +10, legendär +15) und stats.md.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local CharacterTestData = require(script.Parent.CharacterTestData)
local ClassBonus = require(ReplicatedStorage.Shared.ClassBonus)
local ClassCatalog = require(ReplicatedStorage.Shared.ClassCatalog)
local ClassRules = require(ReplicatedStorage.Shared.ClassRules)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ClassTestData = require(script.Parent.ClassTestData)
local CombatRules = require(ReplicatedStorage.Shared.CombatRules)
local Expect = require(script.Parent.Expect)

local tests: { [string]: () -> () } = {}

local EPSILON = 1e-9
local NOW = 1_765_000_000

local function rules(): CharacterRules.Rules
	return CharacterTestData.rules()
end

local function catalog(): ClassCatalog.Config
	return ClassTestData.catalog()
end

local function skillDefs(): { [string]: { [string]: any } }
	return ClassTestData.raw().classSkills.skills
end

local function create(
	r: CharacterRules.Rules,
	race: string,
	class: string
): CharacterRules.CharacterData
	local character, err = CharacterRules.create(r, race, class, NOW)
	return assert(character, err)
end

-- Profil für eine Sammlung, in der `main` Hauptklasse und (optional) `sub` Nebenklasse ist.
local function profileFor(main: string, sub: string?, startClass: string?): ClassBonus.Profile
	local cat = catalog()
	local ids = { main }
	if sub then
		table.insert(ids, sub)
	end
	local state = ClassTestData.owning(cat, ids)
	state.sub = sub
	return ClassBonus.build(cat, rules().classes, skillDefs(), state, startClass or "krieger")
end

local function baseSummary(r: CharacterRules.Rules, character: CharacterRules.CharacterData)
	return CharacterRules.summary(r, character)
end

-- Attributbonus ---------------------------------------------------------------------------------------

tests["Attributbonus: gewöhnliche Klasse bringt keinen Bonus"] = function()
	local profile = profileFor("krieger")
	Expect.isNil(next(profile.attributeBonus), "leer")
	Expect.equal(profile.fromMain, true, "Hauptklasse")
	Expect.equal(profile.classId, "krieger", "Klasse")
end

tests["Attributbonus: ungewöhnlich +3 im Verhältnis 2 : 1 (Wächter: STÄ +2, KON +1)"] = function()
	local profile = profileFor("waechter")
	Expect.equal(profile.attributeBonus.strength, 2, "Hauptattribut")
	Expect.equal(profile.attributeBonus.constitution, 1, "Zweitattribut")
end

tests["Attributbonus: selten +6 (Ritter: STÄ +4, KON +2)"] = function()
	local profile = profileFor("ritter")
	Expect.equal(profile.attributeBonus.strength, 4, "Hauptattribut")
	Expect.equal(profile.attributeBonus.constitution, 2, "Zweitattribut")
end

tests["Attributbonus: episch +10 (Templer: STÄ +7, WEI +3), Summe bleibt der Bonus"] = function()
	local profile = profileFor("templer")
	Expect.equal(profile.attributeBonus.strength, 7, "Hauptattribut (6,67 gerundet)")
	Expect.equal(profile.attributeBonus.wisdom, 3, "Zweitattribut")
	local sum = 0
	for _, amount in profile.attributeBonus do
		sum += amount
	end
	Expect.equal(sum, 10, "Summe")
end

tests["Attributbonus: Kombinationsklasse folgt der Seltenheit des Ergebnisses (Feldkaplan ungewöhnlich +3)"] = function()
	local profile = profileFor("feldkaplan")
	Expect.equal(profile.attributeBonus.strength, 2, "Hauptattribut von Eingang A")
	Expect.equal(profile.attributeBonus.wisdom, 1, "Zweitattribut = Hauptattribut von B")
end

tests["Zusammenfassung: Bonus steckt in den Attributen, nur dort wo die Klasse ihn vergibt"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger") -- STÄ 13, KON 11
	local plain = baseSummary(r, character)
	local withKnight = CharacterRules.summary(r, character, nil, profileFor("ritter"))
	Expect.equal(plain.attributes.strength, 13, "ohne Profil")
	Expect.equal(withKnight.attributes.strength, 13 + 4, "STÄ +4")
	Expect.equal(withKnight.attributes.constitution, 11 + 2, "KON +2")
	Expect.equal(withKnight.attributes.dexterity, plain.attributes.dexterity, "GES unverändert")
	Expect.equal(
		withKnight.attributes.intelligence,
		plain.attributes.intelligence,
		"INT unverändert"
	)
end

tests["Zusammenfassung: KON-Bonus erhöht die LP um 10 je Punkt (Ritter 172 + 20 = 192)"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger")
	Expect.equal(baseSummary(r, character).hp, 172, "Ausgang (stats.md)")
	Expect.equal(
		CharacterRules.summary(r, character, nil, profileFor("ritter")).hp,
		192,
		"mit Ritter"
	)
	Expect.equal(
		CharacterRules.summary(r, character, nil, profileFor("waechter")).hp,
		172 + 10,
		"Wächter KON +1"
	)
end

tests["Zusammenfassung: Mana, Genauigkeit und Ausweichen folgen den Attributen mit Bonus"] = function()
	local r = rules()
	local mage = create(r, "gnom", "magier") -- INT 14, WEI 10, GES 12
	local plain = baseSummary(r, mage)
	local archMage = CharacterRules.summary(r, mage, nil, profileFor("erzmagier", nil, "magier"))
	Expect.equal(archMage.attributes.intelligence, 14 + 4, "INT +4")
	Expect.equal(archMage.attributes.wisdom, 10 + 2, "WEI +2")
	Expect.equal(archMage.mana, plain.mana + 5 * 4 + 3 * 2, "Mana: 5 je INT, 3 je WEI")
	Expect.near(
		archMage.accuracy,
		plain.accuracy + 0.5 * 4,
		EPSILON,
		"Präzision: 0,5 × Aktionsattribut INT"
	)

	local fighter = create(r, "mensch", "faustkaempfer") -- GES 13
	local windfist =
		CharacterRules.summary(r, fighter, nil, profileFor("windfaust", nil, "faustkaempfer"))
	Expect.near(
		windfist.evasion,
		baseSummary(r, fighter).evasion + 2,
		EPSILON,
		"Ausweichen: GES +2 (Windfaust ungewöhnlich, GES/WEI)"
	)
end

tests["Zusammenfassung: Obergrenze 150 gilt auch mit Bonus"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger")
	local profile = ClassBonus.fallback(r.classes, "krieger")
	profile.attributeBonus = { strength = 500 }
	local summary = CharacterRules.summary(r, character, nil, profile)
	Expect.equal(summary.attributes.strength, r.stats.attributeCap, "auf die Obergrenze gekürzt")
end

tests["Zusammenfassung: unbekanntes Attribut im Bonus wird übergangen"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger")
	local profile = ClassBonus.fallback(r.classes, "krieger")
	profile.attributeBonus = { gibtEsNicht = 5 }
	local summary = CharacterRules.summary(r, character, nil, profile)
	Expect.isNil((summary.attributes :: any).gibtEsNicht, "nicht aufgenommen")
end

tests["Attribute ohne Profil bleiben wie vor T-0033"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger")
	Expect.deepEqual(
		CharacterRules.attributes(r, character),
		CharacterRules.attributes(r, character, nil),
		"gleich"
	)
	Expect.deepEqual(
		CharacterRules.summary(r, character).attributes,
		CharacterRules.summary(r, character, nil, ClassBonus.fallback(r.classes, "krieger")).attributes,
		"Rückfallprofil ändert nichts"
	)
end

-- LP-Faktor und Rüstungsart ---------------------------------------------------------------------------

tests["LP-Faktor: Hauptklasse bestimmt ihn, nicht die Startklasse (Gnom-Magier mit Feldkaplan: 12 statt 6)"] = function()
	local r = rules()
	local mage = create(r, "gnom", "magier") -- KON 11
	Expect.equal(baseSummary(r, mage).hp, 50 + 10 * 11 + 6, "Magier-Faktor 6")
	local profile = profileFor("feldkaplan", nil, "magier")
	Expect.equal(profile.classId, "feldkaplan", "Klasse des Profils")
	local summary = CharacterRules.summary(r, mage, nil, profile)
	Expect.equal(
		summary.hp,
		50 + 10 * 11 + 12,
		"Feldkaplan: (12 + 9) / 2 aufgerundet = 11, + 1 = 12"
	)
end

tests["LP-Faktor: Pfadklasse übernimmt den Faktor der Grundklasse, Kombination der Daten"] = function()
	local classes = rules().classes
	for _, id in { "krieger", "waechter", "ritter", "feldkaplan", "templer", "schwindler" } do
		local profile = profileFor(id)
		local stats = ClassRules.stats(classes, id)
		assert(stats, id)
		Expect.equal(profile.classId, id, id .. " Klasse")
		local character = create(rules(), "mensch", "krieger")
		local summary = CharacterRules.summary(rules(), character, nil, profile)
		local bonusKon = profile.attributeBonus.constitution or 0
		Expect.equal(
			summary.hp,
			50 + 10 * (11 + bonusKon) + stats.lpFactor * character.level,
			id .. " LP"
		)
	end
	Expect.equal(
		ClassRules.stats(classes, "waechter").lpFactor,
		ClassRules.stats(classes, "krieger").lpFactor,
		"Wächter = Krieger"
	)
end

tests["Rüstungsart: Hauptklasse nennt sie, Pfadklasse erbt von der Grundklasse, Kombination von Eingang A"] = function()
	Expect.equal(profileFor("krieger").armorClass, "heavy", "Krieger")
	Expect.equal(profileFor("magier").armorClass, "cloth", "Magier")
	Expect.equal(profileFor("schurke").armorClass, "light", "Schurke")
	Expect.equal(profileFor("jaeger").armorClass, "medium", "Jäger")
	Expect.equal(profileFor("waechter").armorClass, "heavy", "Wächter erbt von Krieger")
	Expect.equal(
		profileFor("feldkaplan").armorClass,
		"heavy",
		"Feldkaplan = Rüstung von A (Krieger)"
	)
	Expect.equal(profileFor("lichtmagus").armorClass, "cloth", "Lichtmagus")
end

tests["Rüstungsart: steht in der Zusammenfassung, mit Profil und ohne"] = function()
	local r = rules()
	local character = create(r, "mensch", "krieger")
	Expect.equal(baseSummary(r, character).armorClass, "heavy", "Startklasse")
	local mage = create(r, "mensch", "magier")
	Expect.equal(
		CharacterRules.summary(r, mage, nil, profileFor("krieger", nil, "magier")).armorClass,
		"heavy",
		"Hauptklasse Krieger bei Startklasse Magier"
	)
end

-- Rückfall ------------------------------------------------------------------------------------------

tests["Rückfall: Hauptklasse in Aneignung zählt noch nicht, es gilt die Startklasse ohne Bonus"] = function()
	local cat = catalog()
	local state = ClassTestData.owning(cat, { "krieger" })
	state.owned.ritter = { kp = 0, acquiring = { transfer = 0.5, earnedKp = 0 } }
	state.main = "ritter"
	local profile = ClassBonus.build(cat, rules().classes, skillDefs(), state, "krieger")
	Expect.equal(profile.fromMain, false, "Rückfall")
	Expect.equal(profile.classId, "krieger", "Startklasse")
	Expect.isNil(next(profile.attributeBonus), "kein Bonus")
	Expect.isNil(next(profile.passives), "keine Passive")
end

tests["Rückfall: legendäre Hauptklasse ohne Werte in classes.json fällt auf die Startklasse zurück"] = function()
	local cat = catalog()
	local state = ClassTestData.owning(cat, { "weltenwanderer" })
	local profile = ClassBonus.build(cat, rules().classes, skillDefs(), state, "magier")
	Expect.equal(profile.fromMain, false, "Rückfall")
	Expect.equal(profile.classId, "magier", "Startklasse")
	Expect.isNil(next(profile.attributeBonus), "kein Bonus")
end

tests["Rückfall: ohne Hauptklasse in der Sammlung gilt die Startklasse"] = function()
	local state = ClassState.newState()
	local profile = ClassBonus.build(catalog(), rules().classes, skillDefs(), state, "druide")
	Expect.equal(profile.classId, "druide", "Startklasse")
	Expect.equal(profile.armorClass, "light", "Rüstung des Druiden")
	Expect.equal(profile.fromMain, false, "Rückfall")
end

tests["fallback: Profil nur aus der Startklasse"] = function()
	local profile = ClassBonus.fallback(rules().classes, "barde")
	Expect.equal(profile.classId, "barde", "Klasse")
	Expect.equal(profile.armorClass, "light", "Rüstung")
	Expect.isNil(next(profile.attributeBonus), "kein Bonus")
	Expect.isNil(next(profile.passives), "keine Passive")
end

-- Passive --------------------------------------------------------------------------------------------

tests["Passive: Hauptklasse wirkt voll (Wutstau 2 % je Treffer, höchstens 20 %)"] = function()
	local profile = profileFor("berserker")
	local taken = profile.passives.hitTaken
	assert(taken, "Wutstau fehlt")
	Expect.near(taken.perHit, 0.02, EPSILON, "je Treffer")
	Expect.near(taken.maxBonus, 0.2, EPSILON, "Obergrenze")
	Expect.isNil(profile.passives.doubleStrike, "keine fremden Passive")
end

tests["Passive: Nebenklasse wirkt zur Hälfte (D-0020): Wutstau 1 % je Treffer, höchstens 10 %"] = function()
	local profile = profileFor("krieger", "berserker")
	local taken = profile.passives.hitTaken
	assert(taken, "Wutstau fehlt")
	Expect.near(taken.perHit, 0.01, EPSILON, "je Treffer")
	Expect.near(taken.maxBonus, 0.1, EPSILON, "Obergrenze")
end

tests["Passive: Nebenklasse – Schlagserie 2,0 wird 1,5, Schwerer Bolzen 1,5 wird 1,25 mit halbem Rückstoß"] = function()
	local fist = profileFor("krieger", "faustkaempfer").passives.doubleStrike
	assert(fist, "Schlagserie fehlt")
	Expect.equal(fist.every, 4, "jeder 4.")
	Expect.near(fist.multiplier, 1.5, EPSILON, "halber Zuschlag")
	local bolt = profileFor("krieger", "bolzenschuetze").passives.heavyBolt
	assert(bolt, "Schwerer Bolzen fehlt")
	Expect.equal(bolt.every, 5, "jeder 5.")
	Expect.near(bolt.multiplier, 1.25, EPSILON, "halber Zuschlag")
	Expect.near(bolt.knockbackStuds, 3, EPSILON, "halber Rückstoß")
	Expect.near(bolt.eliteKnockbackFactor, 0.5, EPSILON, "Elite")
	Expect.near(bolt.bossKnockbackFactor, 0, EPSILON, "Boss")
end

tests["Passive: Hinterhalt +50 % als Hauptklasse, +25 % als Nebenklasse"] = function()
	Expect.near(profileFor("schurke").passives.hiddenOpener or 0, 0.5, EPSILON, "Hauptklasse")
	Expect.near(
		profileFor("krieger", "schurke").passives.hiddenOpener or 0,
		0.25,
		EPSILON,
		"Nebenklasse"
	)
end

tests["Passive: dasselbe Passiv aus Haupt- und Nebenklasse – die Hauptklasse gewinnt"] = function()
	-- Sturmbrecher (Pfad von Berserker) hat Wutstau; die Nebenklasse Berserker bringt es noch einmal.
	local profile = profileFor("sturmbrecher", "berserker")
	local taken = profile.passives.hitTaken
	assert(taken, "Wutstau fehlt")
	Expect.near(taken.perHit, 0.02, EPSILON, "voller Wert")
end

tests["Passive: Pfad- und Kombinationsklassen erben die Passive ihrer Eingänge"] = function()
	Expect.truthy(profileFor("sturmbrecher").passives.hitTaken, "Sturmbrecher erbt Wutstau")
	Expect.truthy(profileFor("schwindler").passives.hiddenOpener, "Schwindler erbt Hinterhalt")
	Expect.truthy(profileFor("windfaust").passives.doubleStrike, "Windfaust erbt Schlagserie")
end

tests["Passive: Klassen ohne Passiv-Skill haben keine"] = function()
	Expect.isNil(next(profileFor("krieger").passives), "Krieger hat kein Passiv")
	Expect.isNil(next(profileFor("kleriker").passives), "Kleriker hat kein Passiv")
end

-- Passive im Treffer -----------------------------------------------------------------------------------

local function context(overrides: { [string]: any }?): ClassBonus.AttackContext
	local base: any = { hitsTaken = 0, basicIndex = nil, hidden = false, target = "normal" }
	for key, value in overrides or {} do
		base[key] = value
	end
	return base
end

tests["attackModifiers: ohne Passive nichts"] = function()
	local result =
		ClassBonus.attackModifiers({}, context({ hitsTaken = 50, basicIndex = 20, hidden = true }))
	Expect.equal(result.multiplier, 1, "Faktor")
	Expect.equal(result.knockbackStuds, 0, "Rückstoß")
	Expect.equal(result.usesHidden, false, "Hinterhalt")
end

tests["attackModifiers: Wutstau wächst je erlittenem Treffer bis zur Obergrenze"] = function()
	local passives = profileFor("berserker").passives
	Expect.equal(ClassBonus.attackModifiers(passives, context()).multiplier, 1, "kein Treffer")
	Expect.near(
		ClassBonus.attackModifiers(passives, context({ hitsTaken = 3 })).multiplier,
		1.06,
		EPSILON,
		"3 Treffer"
	)
	Expect.near(
		ClassBonus.attackModifiers(passives, context({ hitsTaken = 10 })).multiplier,
		1.2,
		EPSILON,
		"10 Treffer"
	)
	Expect.near(
		ClassBonus.attackModifiers(passives, context({ hitsTaken = 99 })).multiplier,
		1.2,
		EPSILON,
		"Obergrenze 20 %"
	)
	Expect.near(
		ClassBonus.attackModifiers(passives, context({ hitsTaken = -4 })).multiplier,
		1,
		EPSILON,
		"negativ wie 0"
	)
end

tests["attackModifiers: Schlagserie trifft jeden 4. Basisangriff doppelt, Skills zählen nicht"] = function()
	local passives = profileFor("faustkaempfer").passives
	for index = 1, 8 do
		local result = ClassBonus.attackModifiers(passives, context({ basicIndex = index }))
		Expect.near(
			result.multiplier,
			if index % 4 == 0 then 2 else 1,
			EPSILON,
			"Angriff " .. index
		)
	end
	Expect.equal(
		ClassBonus.attackModifiers(passives, context()).multiplier,
		1,
		"Skill-Treffer ohne Zähler"
	)
end

tests["attackModifiers: Schwerer Bolzen jeden 5. Basisangriff mit Faktor 1,5 und Rückstoß 6 (Elite 3, Boss 0)"] = function()
	local passives = profileFor("bolzenschuetze").passives
	Expect.equal(
		ClassBonus.attackModifiers(passives, context({ basicIndex = 4 })).knockbackStuds,
		0,
		"4. kein Rückstoß"
	)
	local normal = ClassBonus.attackModifiers(passives, context({ basicIndex = 5 }))
	Expect.near(normal.multiplier, 1.5, EPSILON, "Faktor")
	Expect.near(normal.knockbackStuds, 6, EPSILON, "Rückstoß")
	Expect.near(
		ClassBonus.attackModifiers(passives, context({ basicIndex = 10, target = "elite" })).knockbackStuds,
		3,
		EPSILON,
		"Elite"
	)
	local boss = ClassBonus.attackModifiers(passives, context({ basicIndex = 5, target = "boss" }))
	Expect.near(boss.knockbackStuds, 0, EPSILON, "Boss")
	Expect.near(boss.multiplier, 1.5, EPSILON, "Boss bekommt den Schaden trotzdem")
end

tests["attackModifiers: Hinterhalt nur aus dem Verborgenen"] = function()
	local passives = profileFor("schurke").passives
	local open = ClassBonus.attackModifiers(passives, context({ hidden = true }))
	Expect.near(open.multiplier, 1.5, EPSILON, "+50 %")
	Expect.equal(open.usesHidden, true, "nutzt den Hinterhalt")
	local plain = ClassBonus.attackModifiers(passives, context({ hidden = false }))
	Expect.equal(plain.multiplier, 1, "sichtbar: nichts")
	Expect.equal(plain.usesHidden, false, "nicht genutzt")
end

tests["attackModifiers: Passive aus Haupt- und Nebenklasse multiplizieren sich"] = function()
	local passives = profileFor("berserker", "faustkaempfer").passives
	local result = ClassBonus.attackModifiers(passives, context({ hitsTaken = 5, basicIndex = 4 }))
	-- Wutstau 5 × 2 % = +10 %; Schlagserie als Nebenklasse 1,5.
	Expect.near(result.multiplier, 1.1 * 1.5, EPSILON, "Produkt")
end

-- CombatRules mit Profil --------------------------------------------------------------------------------

local function combatConfig(): CombatRules.Config
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("combat")
	local raw = CharacterTestData.deepCopy(require(module :: ModuleScript))
	local config, err = CombatRules.load(raw, CombatRules.primaryAttributes(rules().classes))
	return assert(config, err)
end

tests["CombatRules.playerAttacker: Attribut mit Bonus und Reichweite der Hauptklasse"] = function()
	local r = rules()
	local config = combatConfig()
	local character = create(r, "mensch", "krieger")
	local plain, plainRange = CombatRules.playerAttacker(r, config, character)
	local knight, knightRange =
		CombatRules.playerAttacker(r, config, character, profileFor("ritter"))
	Expect.equal(plain.attribute, 13, "STÄ ohne Bonus")
	Expect.equal(knight.attribute, 17, "STÄ mit Ritter-Bonus")
	Expect.equal(knightRange, plainRange, "gleiches Hauptattribut, gleiche Reichweite")
	Expect.near(knight.accuracy, plain.accuracy + 0.5 * 4, EPSILON, "Präzision")
end

tests["CombatRules.playerAttacker: Startklasse Magier mit Hauptklasse Krieger kämpft mit STÄ und Nahkampfreichweite"] = function()
	local r = rules()
	local config = combatConfig()
	local mage = create(r, "mensch", "magier")
	local attacker, range =
		CombatRules.playerAttacker(r, config, mage, profileFor("krieger", nil, "magier"))
	Expect.equal(
		range,
		CombatRules.attackRange(config, "strength"),
		"Reichweite des Krieger-Hauptattributs"
	)
	Expect.equal(
		attacker.attribute,
		CharacterRules.attributes(r, mage).strength,
		"STÄ des Magiers"
	)
	local _, mageRange = CombatRules.playerAttacker(r, config, mage)
	Expect.equal(
		mageRange,
		CombatRules.attackRange(config, "intelligence"),
		"ohne Profil: Startklasse"
	)
end

tests["CombatRules.playerDefender: Ausweichen mit GES-Bonus der Hauptklasse"] = function()
	local r = rules()
	local fighter = create(r, "mensch", "faustkaempfer")
	local plain = CombatRules.playerDefender(r, fighter)
	local withProfile =
		CombatRules.playerDefender(r, fighter, profileFor("windfaust", nil, "faustkaempfer"))
	Expect.near(withProfile.evasion, plain.evasion + 2, EPSILON, "GES +2")
	Expect.equal(withProfile.armor, 0, "Rüstung kommt nur von der Ausrüstung")
	Expect.equal(withProfile.level, fighter.level, "Stufe")
end

return tests

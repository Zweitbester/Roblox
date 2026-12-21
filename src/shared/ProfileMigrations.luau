--!strict
-- ProfileMigrations: hebt gespeicherte Spielerprofile auf die aktuelle Version.
-- Rein: keine Roblox-Dienste; Tests in tests/ProfileMigrations.spec.luau (Studio-TestRunner).
-- Regeln: design/tech/architecture.md, Abschnitt „Spielerprofil“.
--   - Jede Migration ist eine reine Funktion v -> v + 1 und löscht nie ein Feld.
--   - Das Eingabeprofil wird nie verändert (Arbeit auf einer Kopie).
--   - Profile mit unbekannter, zu neuer oder ungültiger Version werden abgelehnt (nie Daten verlieren).

export type ProfileData = { [string]: any }

export type MigrationErrorCode = "invalid" | "tooNew" | "brokenChain"

export type MigrationError = {
	code: MigrationErrorCode,
	message: string,
}

-- Tabellen der Skill-Migration v6 -> v7 (T-0041): kommen aus data/balance/skills.json; Tests übergeben eigene.
export type SkillTables = {
	tierOf: { [string]: number }, -- [Zweig-Skill-Id] = Tier
	unlockCostByTier: { number }, -- Gedächtniskosten je Tier (memory.unlockCostByTier)
	xpToRank: { number }, -- Rang-XP je Rang (rankUse.xpToRank)
}

export type Options = { skills: SkillTables? }

type Migration = (ProfileData, Options) -> ProfileData

local CURRENT_VERSION = 7
-- Punkte, die ein Rang bis v6 kostete (alte Formel, Rang 1..5): nur für die Umrechnung der alten Stände.
local OLD_COST_PER_RANK = { 1, 1, 1, 2, 2 }
local INSTANCE_ID_PREFIX = "i" -- wie ItemCatalog.instanceId

local function isWholeNumber(value: any): boolean
	-- NaN und ±inf ergeben bei % 1 kein 0 und fallen damit heraus.
	return type(value) == "number" and value % 1 == 0
end

-- Tabellen aus den Balancing-Daten (ReplicatedStorage.Data.balance.skills); nur beim ersten Gebrauch geladen.
local function defaultSkillTables(): SkillTables
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local module =
		ReplicatedStorage:WaitForChild("Data"):WaitForChild("balance"):WaitForChild("skills")
	local raw: any = require(module :: ModuleScript)
	local tierOf: { [string]: number } = {}
	for _, branch in raw.branches do
		for skillId, def in branch.skills do
			tierOf[skillId] = def.tier
		end
	end
	return {
		tierOf = tierOf,
		unlockCostByTier = raw.memory.unlockCostByTier,
		xpToRank = raw.rankUse.xpToRank,
	}
end

-- migrations[v] hebt ein Profil von Version v auf v + 1.
local migrations: { [number]: Migration } = {
	-- v1 -> v2: Anwärter-Kandidaturen legendärer Klassen und persistente Abklingzeiten (T-0013 b, T-0014 a).
	[1] = function(data: ProfileData): ProfileData
		if data.anwaerter == nil then
			data.anwaerter = {}
		end
		if data.cooldowns == nil then
			data.cooldowns = {}
		end
		data.v = 2
		return data
	end,
	-- v2 -> v3: Skill-Stand (T-0019): skills bekommt ranks, slots, questPoints, resetUsed. Vorhandene
	-- Einträge bleiben; ist skills keine Tabelle (beschädigt), bleibt es unberührt (SkillRules.validate meldet es).
	[2] = function(data: ProfileData): ProfileData
		if data.skills == nil then
			data.skills = {}
		end
		local skills = data.skills
		if type(skills) == "table" then
			if skills.ranks == nil then
				skills.ranks = {}
			end
			if skills.slots == nil then
				skills.slots = {}
			end
			if skills.questPoints == nil then
				skills.questPoints = 0
			end
			if skills.resetUsed == nil then
				skills.resetUsed = false
			end
		end
		data.v = 3
		return data
	end,
	-- v3 -> v4: Klassensammlung (T-0028): classes bekommt owned, recipes, training (nur fehlende Teile). Hat der
	-- Charakter schon eine Startklasse und die Sammlung ist noch leer, beginnt sie mit dieser Klasse (voll
	-- gelernt, Rang 1, Hauptklasse). Ist classes keine Tabelle (beschädigt), bleibt es unberührt
	-- (ClassState.validate meldet es). Nichts wird gelöscht.
	[3] = function(data: ProfileData): ProfileData
		if data.classes == nil then
			data.classes = {}
		end
		local classes = data.classes
		if type(classes) == "table" then
			if classes.owned == nil then
				classes.owned = {}
			end
			if classes.recipes == nil then
				classes.recipes = {}
			end
			if classes.training == nil then
				classes.training = {}
			end
			local training = classes.training
			if type(training) == "table" then
				if training.day == nil then
					training.day = 0
				end
				if training.learned == nil then
					training.learned = {}
				end
				if training.taught == nil then
					training.taught = 0
				end
			end
			local character = data.character
			if
				type(character) == "table"
				and type(character.startClass) == "string"
				and type(classes.owned) == "table"
				and next(classes.owned) == nil
				and classes.main == nil
			then
				classes.owned[character.startClass] = { kp = 0 }
				classes.main = character.startClass
			end
		end
		data.v = 4
		return data
	end,
	-- v4 -> v5: Inventar (T-0030): equipment (angelegte Stücke), inventory.nextId (Zähler für Instanz-Ids) und
	-- xpDebt (Erfahrungsschuld, D-0021, Logik in T-0027). Einzelstücke in items ohne id bekommen eine
	-- ("i<Nummer>"). Vorhandene Felder bleiben; gold, stacks, items, uniques werden nie überschrieben.
	[4] = function(data: ProfileData): ProfileData
		if data.equipment == nil then
			data.equipment = {}
		end
		if data.xpDebt == nil then
			data.xpDebt = 0
		end
		if data.inventory == nil then
			data.inventory = {}
		end
		local inventory = data.inventory
		if type(inventory) == "table" then
			local nextId = if type(inventory.nextId) == "number" then inventory.nextId else 1
			local items = data.items
			if type(items) == "table" then
				for _, item in items do
					if type(item) == "table" and item.id == nil then
						item.id = INSTANCE_ID_PREFIX .. tostring(nextId)
						nextId += 1
					end
				end
			end
			inventory.nextId = nextId
		end
		data.v = 5
		return data
	end,
	-- v5 -> v6: Crafting (T-0029): crafting bekommt professions (Berufsstufe, XP, Hauptberuf), recipes (gelernte
	-- Rezepte) und calm (Ruhiger Modus). Vorhandene Teile bleiben; ist crafting keine Tabelle (beschädigt),
	-- bleibt es unberührt. Nichts wird gelöscht.
	[5] = function(data: ProfileData): ProfileData
		if data.crafting == nil then
			data.crafting = {}
		end
		local crafting = data.crafting
		if type(crafting) == "table" then
			if crafting.professions == nil then
				crafting.professions = {}
			end
			if crafting.recipes == nil then
				crafting.recipes = {}
			end
			if crafting.calm == nil then
				crafting.calm = false
			end
		end
		data.v = 6
		return data
	end,
	-- v6 -> v7: Skill-Ränge durch Nutzung, Gedächtnispunkte (T-0041, D-0026). Jeder bisher gekaufte Zweig-Skill
	-- wird gelernt (known) mit der Rang-XP seines alten Rangs; memoryBonus gleicht höhere Freischaltkosten aus,
	-- damit niemand Skills verliert. Klassen-Skills und unbekannte Ids bleiben unberührt (ohne Eintrag = Rang 1).
	[6] = function(data: ProfileData, options: Options): ProfileData
		local skills = data.skills
		if type(skills) == "table" then
			if skills.known == nil and type(skills.ranks) == "table" then
				local tables = options.skills or defaultSkillTables()
				local known: { [string]: boolean } = {}
				local rankXp: { [string]: number } = {}
				local oldSpent = 0
				local newSpent = 0
				for skillId, rank in skills.ranks do
					local tier = if type(skillId) == "string" then tables.tierOf[skillId] else nil
					if tier ~= nil and isWholeNumber(rank) and rank >= 1 then
						known[skillId] = true
						rankXp[skillId] = tables.xpToRank[math.min(rank, #tables.xpToRank)]
						for index = 1, math.min(rank, #OLD_COST_PER_RANK) do
							oldSpent += OLD_COST_PER_RANK[index]
						end
						newSpent += tables.unlockCostByTier[tier] or 0
					end
				end
				skills.known = known
				if skills.rankXp == nil then
					skills.rankXp = rankXp
				end
				if skills.memoryBonus == nil then
					skills.memoryBonus = math.max(0, newSpent - oldSpent)
				end
			end
			if skills.rankXp == nil then
				skills.rankXp = {}
			end
			if skills.known == nil then
				skills.known = {}
			end
			if skills.memoryBonus == nil then
				skills.memoryBonus = 0
			end
		end
		data.v = 7
		return data
	end,
}

local ProfileMigrations = {}

ProfileMigrations.CURRENT_VERSION = CURRENT_VERSION

local function deepCopy(value: any): any
	if typeof(value) == "buffer" then
		local copy = buffer.create(buffer.len(value))
		buffer.copy(copy, 0, value)
		return copy
	end
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, item in value do
		copy[key] = deepCopy(item)
	end
	return copy
end

local function fail(code: MigrationErrorCode, message: string): (nil, MigrationError)
	return nil, { code = code, message = message }
end

-- True, wenn es für Version v eine Migration auf v + 1 gibt.
function ProfileMigrations.hasMigration(version: number): boolean
	return migrations[version] ~= nil
end

-- Hebt data auf CURRENT_VERSION. Erfolg: (neues Profil, nil); Fehler: (nil, MigrationError).
-- Ein Profil, das schon aktuell ist, kommt als Kopie unverändert zurück.
-- options.skills: Tabellen für v6 -> v7 (ohne Angabe: aus data/balance/skills.json).
function ProfileMigrations.migrate(data: any, options: Options?): (ProfileData?, MigrationError?)
	if type(data) ~= "table" then
		return fail("invalid", "Profil ist keine Tabelle")
	end

	local version = data.v
	if not isWholeNumber(version) or version < 1 then
		return fail(
			"invalid",
			string.format("Profil hat keine gültige Version (v = %s)", tostring(version))
		)
	end
	if version > CURRENT_VERSION then
		return fail(
			"tooNew",
			string.format(
				"Profil-Version %d ist neuer als dieser Server (%d)",
				version,
				CURRENT_VERSION
			)
		)
	end

	local result: ProfileData = deepCopy(data)
	while result.v < CURRENT_VERSION do
		local before: number = result.v
		local step = migrations[before]
		if step == nil then
			return fail("brokenChain", string.format("Migration von v = %d fehlt", before))
		end
		result = step(result, options or {})
		if result.v ~= before + 1 then
			return fail(
				"brokenChain",
				string.format("Migration von v = %d setzt v nicht auf %d", before, before + 1)
			)
		end
	end

	return result, nil
end

return ProfileMigrations

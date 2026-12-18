--!strict
-- Tests für ReplicatedStorage.Shared.ProfileMigrations (T-0016; Testliste aus architecture.md „Spielerprofil“).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Expect = require(script.Parent.Expect)
local ProfileMigrations = require(ReplicatedStorage.Shared.ProfileMigrations)

local tests: { [string]: () -> () } = {}

local function profileV1(): { [string]: any }
	return {
		v = 1,
		gold = 250,
		stacks = { ["mat.eisenerz"] = 12 },
		items = { { templateId = "eq.schwert", quality = 3 } },
		betreten = { lindenrast = 1765000000 },
	}
end

tests["aktuelle Version ist 2"] = function()
	Expect.equal(ProfileMigrations.CURRENT_VERSION, 2, "CURRENT_VERSION")
end

tests["v1 ohne neue Felder wird zu v2 mit leeren Tabellen, Rest unverändert"] = function()
	local migrated, err = ProfileMigrations.migrate(profileV1())
	Expect.isNil(err, "Fehler")
	assert(migrated, "Profil fehlt")
	local expected = profileV1()
	expected.v = 2
	expected.anwaerter = {}
	expected.cooldowns = {}
	Expect.deepEqual(migrated, expected, "migriertes Profil")
end

tests["vorhandenes anwaerter bleibt unverändert"] = function()
	local input = profileV1()
	input.anwaerter = { ["leg.sturmherz"] = 1765000123 }
	local migrated = ProfileMigrations.migrate(input)
	assert(migrated, "Profil fehlt")
	Expect.deepEqual(migrated.anwaerter, { ["leg.sturmherz"] = 1765000123 }, "anwaerter")
	Expect.deepEqual(migrated.cooldowns, {}, "cooldowns")
end

tests["zweimal migrieren ergibt dasselbe (idempotent)"] = function()
	local once = ProfileMigrations.migrate(profileV1())
	assert(once, "erste Migration fehlt")
	local twice = ProfileMigrations.migrate(once)
	assert(twice, "zweite Migration fehlt")
	Expect.deepEqual(twice, once, "zweimal migriert")
	Expect.truthy(twice ~= once, "Ergebnis ist eine Kopie")
end

tests["Version größer als CURRENT_VERSION wird abgelehnt"] = function()
	local input = profileV1()
	input.v = ProfileMigrations.CURRENT_VERSION + 1
	local migrated, err = ProfileMigrations.migrate(input)
	Expect.isNil(migrated, "Profil")
	assert(err, "Fehler fehlt")
	Expect.equal(err.code, "tooNew", "Fehlercode")
	Expect.equal(input.v, ProfileMigrations.CURRENT_VERSION + 1, "Eingabe unverändert")
end

tests["fehlende oder ungültige Version wird abgelehnt"] = function()
	local badProfiles: { any } =
		{ {}, { v = 0 }, { v = 1.5 }, { v = "1" }, { v = 0 / 0 }, { v = math.huge } }
	for _, bad in badProfiles do
		local migrated, err = ProfileMigrations.migrate(bad)
		Expect.isNil(migrated, "Profil mit v = " .. tostring(bad.v))
		Expect.equal(err and err.code, "invalid", "Fehlercode bei v = " .. tostring(bad.v))
	end
	local _, notTable = ProfileMigrations.migrate("kein Profil")
	Expect.equal(notTable and notTable.code, "invalid", "keine Tabelle")
end

tests["Eingabe wird nicht verändert"] = function()
	local input = profileV1()
	ProfileMigrations.migrate(input)
	Expect.deepEqual(input, profileV1(), "Eingabe")
end

tests["Migrationskette ist lückenlos"] = function()
	for version = 1, ProfileMigrations.CURRENT_VERSION - 1 do
		Expect.truthy(ProfileMigrations.hasMigration(version), "Migration ab v = " .. version)
	end
end

return tests

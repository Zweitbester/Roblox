--!strict
-- ProfileTemplate: Grundprofil eines neuen Spielers (aktuelle Version, ProfileMigrations.CURRENT_VERSION).
-- ProfileStore legt damit neue Profile an und füllt nach der Migration fehlende Felder auf (Reconcile).
-- Felder und Herkunft: design/tech/architecture.md, Abschnitt „Spielerprofil“.
-- Regeln für Felder:
--   - Nur Zahlen, Texte, Wahrheitswerte, buffer und Tabellen (keine Instanzen, kein Vector3 usw.).
--   - Tabellen entweder als Liste (1..n ohne Lücken) oder mit Text-Schlüsseln, nie gemischt.
--     Zahlen-Schlüssel wie Ebenen deshalb als Text: fog["17"].
--   - Ein fehlendes Feld gilt als leer. Neue Felder nach dem ersten Live-Start nur mit neuer Version
--     und Migration (src/shared/ProfileMigrations.luau).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CharacterRules = require(ReplicatedStorage.Shared.CharacterRules)
local ClassState = require(ReplicatedStorage.Shared.ClassState)
local ProfileMigrations = require(ReplicatedStorage.Shared.ProfileMigrations)
local SkillRules = require(ReplicatedStorage.Shared.SkillRules)

export type ProfileData = {
	v: number, -- Profil-Version
	gold: number,
	stacks: { [string]: number }, -- Stapelware: [itemId] = Anzahl (feasibility.md 1.1)
	items: { { [string]: any } }, -- Einzelstücke: { templateId, quality, … } (1.1, 2.3)
	uniques: { [string]: boolean }, -- Verweise auf die Registry: [uid] = true (Cache, Wahrheit in UniqueItems)
	classes: ClassState.State, -- v4: Klassensammlung { owned, main, sub, recipes, training, … } (T-0028, 3.1)
	equipment: { [string]: { [string]: any } }, -- v5: angelegte Stücke: [Platzschlüssel] = Einzelstück (T-0030)
	inventory: { nextId: number }, -- v5: Zähler für Instanz-Ids der Einzelstücke (T-0030)
	crafting: { professions: { [string]: any }, recipes: { [string]: boolean }, calm: boolean }, -- v6: Berufe, gelernte Rezepte, Ruhiger Modus (T-0029)
	xpDebt: number, -- v5: Erfahrungsschuld (D-0021; Logik in T-0027)
	skills: SkillRules.State, -- v3: Skill-Stand { ranks, rankXp, known, slots, questPoints, resetUsed, memoryBonus } (T-0019, T-0041)
	betreten: { [string]: number }, -- betretene Hauptstädte: [siedlungId] = erstmals (Unix-Sekunden, 5.2)
	fog: { [string]: buffer }, -- erkundete Felder je Ebene: [ebene] = Bitfeld (2.2)
	fogFromMaps: { [string]: buffer }, -- aus Karten bekannte Felder je Ebene (2.2)
	journal: { [string]: number }, -- abgeschlossene tradeIds: [tradeId] = Zeitpunkt (1.3, Postfach)
	anwaerter: { [string]: number }, -- v2: [klassenId] = erfuelltAm (5.3)
	cooldowns: { [string]: number }, -- v2: [aktion] = erlaubtAb (2.7)
	legendary: string?, -- legendäre Klasse (Verweis, Wahrheit im Weltzustand, 5.3); fehlt = keine
	presenceDay: number?, -- Tagesnummer UTC des letzten Presence-Eintrags (5.6)
	character: CharacterRules.CharacterData?, -- Rasse, Startklasse, Stufe, Erfahrung, Statpunkte (T-0017); fehlt = noch nicht erstellt
}

local ProfileTemplate = {}

-- Gibt jedes Mal eine neue Tabelle zurück.
function ProfileTemplate.create(): ProfileData
	return {
		v = ProfileMigrations.CURRENT_VERSION,
		gold = 0,
		stacks = {},
		items = {},
		uniques = {},
		classes = ClassState.newState(),
		equipment = {},
		inventory = { nextId = 1 },
		xpDebt = 0,
		crafting = { professions = {}, recipes = {}, calm = false },
		skills = SkillRules.newState(),
		betreten = {},
		fog = {},
		fogFromMaps = {},
		journal = {},
		anwaerter = {},
		cooldowns = {},
	}
end

return ProfileTemplate

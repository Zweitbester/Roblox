--!strict
-- PlayerData: Spielerprofile über ProfileStore (src/server/Packages/ProfileStore.luau, D-0012).
-- Session-Sperre, Wiederholung, Autosave (alle 300 s) und Freigabe bei BindToClose übernimmt ProfileStore.
-- Dieses Modul: Laden beim Beitritt, Migration (ProfileMigrations), Freigabe beim Verlassen, Zugriff für
-- andere Server-Systeme. Ablauf und Regeln: design/tech/architecture.md, Abschnitt „Spielerprofil“.
-- In Studio ohne API-Zugriff arbeitet ProfileStore mit einem Speicher-Mock (nichts wird gespeichert).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProfileMigrations = require(ReplicatedStorage.Shared.ProfileMigrations)
local ProfileTemplate = require(script.Parent.ProfileTemplate)
local ServerText = require(script.Parent.ServerText)
-- Fremdmodul ohne --!strict: als any geladen, die genutzten Teile sind unten als Profile typisiert.
local ProfileStore: any = require(script.Parent.Packages.ProfileStore)

local STORE_NAME = "PlayerData"
local KEY_PREFIX = "player_"
local LOG_PREFIX = "[PlayerData]"

type Connection = { Disconnect: (self: any) -> () }

type Profile = {
	Data: { [string]: any },
	IsActive: (self: Profile) -> boolean,
	EndSession: (self: Profile) -> (),
	Save: (self: Profile) -> (),
	Reconcile: (self: Profile) -> (),
	AddUserId: (self: Profile, userId: number) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> Connection },
}

type LoadedListener = (player: Player, data: ProfileTemplate.ProfileData) -> ()

local PlayerData = {}

local store: any = nil
local profiles: { [Player]: Profile } = {}
local loadedListeners: { LoadedListener } = {}
local started = false

local function kick(player: Player, key: string)
	if player.Parent == Players then
		player:Kick(ServerText.get(player, key))
	end
end

local function notifyLoaded(player: Player, profile: Profile)
	for _, listener in table.clone(loadedListeners) do
		task.spawn(listener, player, profile.Data :: any)
	end
end

local function onPlayerAdded(player: Player)
	local ok, result = pcall(store.StartSessionAsync, store, KEY_PREFIX .. player.UserId, {
		-- Abbrechen, wenn der Spieler während des Ladens geht.
		Cancel = function(): boolean
			return player.Parent ~= Players
		end,
	})
	if not ok then
		warn(
			string.format(
				"%s StartSessionAsync für %d: %s",
				LOG_PREFIX,
				player.UserId,
				tostring(result)
			)
		)
	end
	local profile: Profile? = if ok then result else nil
	if profile == nil then
		if player.Parent ~= Players then
			return -- Spieler ist während des Ladens gegangen
		end
		-- DataStore nicht erreichbar oder Sperre nicht zu bekommen (ProfileStore wiederholt bis zu 120 s).
		warn(
			string.format(
				"%s Profil von %d konnte nicht geladen werden.",
				LOG_PREFIX,
				player.UserId
			)
		)
		kick(player, "PlayerData.LoadFailed")
		return
	end

	local migrated, migrationError = ProfileMigrations.migrate(profile.Data)
	if migrated == nil then
		-- Nie Daten verlieren: profile.Data bleibt unverändert, die Sitzung wird nur freigegeben.
		local reason = migrationError and migrationError.message or "unbekannt"
		warn(
			string.format(
				"%s Profil von %d abgelehnt: %s. Nichts geändert.",
				LOG_PREFIX,
				player.UserId,
				reason
			)
		)
		profile:EndSession()
		kick(
			player,
			if migrationError and migrationError.code == "tooNew"
				then "PlayerData.VersionTooNew"
				else "PlayerData.LoadFailed"
		)
		return
	end

	-- Migriertes Profil übernehmen; es wird beim nächsten Speichern mit der neuen Version geschrieben.
	profile.Data = migrated
	profile:Reconcile()
	profile:AddUserId(player.UserId) -- Zuordnung für Löschanfragen (L28)

	if player.Parent ~= Players then
		profile:EndSession()
		return
	end

	local activeProfile: Profile = profile
	profiles[player] = activeProfile
	activeProfile.OnSessionEnd:Connect(function()
		if profiles[player] ~= activeProfile then
			return -- selbst beendet (Spieler hat den Server verlassen)
		end
		profiles[player] = nil
		-- Endet die Sitzung, während der Spieler noch hier ist, hat ein anderer Server sie übernommen.
		if not ProfileStore.IsClosing then
			kick(player, "PlayerData.SessionEnded")
		end
	end)
	print(
		string.format("%s Profil von %d geladen (v = %d).", LOG_PREFIX, player.UserId, migrated.v)
	)
	notifyLoaded(player, profile)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if profile then
		profiles[player] = nil -- vor EndSession, damit OnSessionEnd nicht als Übernahme gilt
		profile:EndSession()
	end
end

-- Startet den Dienst (einmal, aus Bootstrap.server.luau).
function PlayerData.start(): ()
	assert(not started, "PlayerData.start wurde zweimal aufgerufen")
	started = true
	store = ProfileStore.New(STORE_NAME, ProfileTemplate.create())

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Spieler, die vor dem Start beigetreten sind (Play in Studio).
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

-- Profil eines geladenen Spielers, sonst nil. Änderungen an der Tabelle werden automatisch gespeichert,
-- solange die Sitzung aktiv ist. Nach einem yield erneut holen (die Sitzung kann inzwischen geendet haben).
function PlayerData.get(player: Player): ProfileTemplate.ProfileData?
	local profile = profiles[player]
	if profile and profile:IsActive() then
		return profile.Data :: any
	end
	return nil
end

-- Sofort speichern (z. B. nach einem Weltzustand-Schritt, feasibility.md 5.3). Sonst Autosave.
function PlayerData.save(player: Player): ()
	local profile = profiles[player]
	if profile and profile:IsActive() then
		profile:Save()
	end
end

-- listener(player, data) läuft für jeden Spieler, dessen Profil geladen ist (auch für bereits geladene).
-- Rückgabe: Funktion zum Abmelden.
function PlayerData.onLoaded(listener: LoadedListener): () -> ()
	table.insert(loadedListeners, listener)
	for player, profile in profiles do
		if profile:IsActive() then
			task.spawn(listener, player, profile.Data :: any)
		end
	end
	return function()
		local index = table.find(loadedListeners, listener)
		if index then
			table.remove(loadedListeners, index)
		end
	end
end

return PlayerData

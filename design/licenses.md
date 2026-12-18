# Lizenzen von Fremdcode und sonstigen Fremd-Assets

> Audio-Lizenzen stehen in `design/audio/licenses.md`. Hier: Code-Bibliotheken und alles andere, was nicht selbst erstellt wurde. Jeder Eintrag braucht eine Freigabe durch den Menschen (Entscheidung in `production/DECISIONS.md`).

| Name | Ablage im Repo | Quelle | Lizenz | Stand | Freigabe |
|---|---|---|---|---|---|
| ProfileStore (MAD STUDIO, loleris) | `src/server/Packages/ProfileStore.luau` | github.com/MadStudioRoblox/ProfileStore, Datei `ProfileStore.luau`, Branch `main` | Apache License 2.0 (Text: `design/licenses/ProfileStore-LICENSE.txt`) | Commit `9580f7c59cd3c04808e43c92e24b9afaefba679b` vom 2025-03-25 (letzte Änderung der Datei), heruntergeladen am 2026-12-18; SHA-256 der Datei `ad43737203688b8e88cab34ebe8c483000c157e53bfb41e35f1b49ee89d0c95f` | D-0012 (Mensch) |

## ProfileStore

**Pflichten aus Apache-2.0 (Abschnitt 4) und wie wir sie erfüllen:**
- Lizenztext mitgeben: liegt unverändert als `design/licenses/ProfileStore-LICENSE.txt` im Repo (SHA-256 `c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4`).
- Urheber- und Herkunftshinweise in der Datei erhalten: der Kopf der Datei (`MAD STUDIO (by loleris)`, `-[ProfileStore]-`) bleibt unverändert. Die Datei selbst enthält keinen eigenen Lizenzkopf; die Lizenz steht im Repo der Quelle.
- Geänderte Dateien kennzeichnen: wir ändern die Datei **nicht**. Sie ist von StyLua (`.styluaignore`) und Selene (`selene.toml`, `exclude`) ausgenommen, `.editorconfig` lässt Leerzeichen und Zeilenenden in Ruhe. Muss sie je geändert werden, kommt ein Hinweis „geändert von …, Datum, was“ an den Dateianfang, und dieser Eintrag wird ergänzt.
- NOTICE-Datei: Die Quelle hat keine (Stand oben), also nichts weiterzugeben.
- Marken: Der Name „ProfileStore“ wird nur intern als Modulname genutzt, nicht in Spielinhalten oder auf der Experience-Seite.

**Prüfung vor dem Einbau (2026-12-18, systems-programmer, T-0016):** Datei vollständig gelesen (2243 Zeilen).
- Genutzte Dienste: `DataStoreService`, `MessagingService` (Themen `PS_<SitzungsGUID>`, nur für die schnelle Übergabe der Session-Sperre), `RunService` (Heartbeat für Autosave, `IsStudio`), `HttpService` **nur** für `GenerateGUID(false)` (lokale Zufalls-ID der Sitzung, keine HTTP-Anfrage).
- Nicht vorhanden: HTTP-Anfragen (`GetAsync`/`PostAsync`/`RequestAsync` von HttpService), `require` per Asset-ID oder überhaupt ein `require` (einzige Fundstelle ist ein auskommentierter Beispielpfad), `loadstring`, `getfenv`/`setfenv`, `InsertService`, `MarketplaceService`, `TeleportService`, versteckte oder kodierte Zeichenketten.
- Seiteneffekte beim Laden: verbindet `RunService.Heartbeat` (Autosave-Rotation) und registriert `game:BindToClose` (gibt alle Profile frei). In Studio schreibt es einmal den Testschlüssel `____PS` in den DataStore `____PS`, um den API-Zugriff zu prüfen; ohne Zugriff arbeitet es mit einem Speicher-Mock und speichert nichts.
- Hinweis für Reviews: eine Funktion (`MoveVersionQueryQueue`) ist ohne `local` deklariert (Globale im Skript, harmlos). Die Datei hat kein `--!strict`; sie wird in `src/server/PlayerData.luau` als `any` geladen.

**Aktualisieren:** Neue Version in einen leeren Ordner unter `build/download/` laden, vollständig lesen (Liste oben), Datei ersetzen, Commit, Datum und SHA-256 hier eintragen, Studio-Tests und Playtest aus `production/handoffs/T-0016.md` wiederholen.

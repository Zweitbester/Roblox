# Architektur

> Verantwortlich: systems-programmer. Wird mit jedem Kernsystem ergänzt. Stand T-0020: Testwelt (T-0002), gemeinsame Bausteine (Spielerprofil, Remotes, Item-Registry, Regionen-Raster, Places) Level-Pipeline mit Modular-Kit und Charakter-Regeln (T-0017).

## Überblick

| Ort im Repo | Ziel in Studio (Rojo) | Inhalt |
|---|---|---|
| `src/shared/` | `ReplicatedStorage.Shared` | reine Module für Server und Client |
| `src/server/` | `ServerScriptService.Server` | Server-Skripte und Dienste |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Client-Skripte |
| `data/` | `ReplicatedStorage.Data` | Daten: `.json` → ModuleScript (Tabelle), `.txt` → StringValue |
| `tests/` | `ServerScriptService.Tests` | Test-Module (nur Server, für Clients unsichtbar) |

Grundsätze: Server ist Autorität. Logik ohne Roblox-Dienste liegt in reinen Modulen und wird in Studio mit dem TestRunner getestet (`tests/`, Abschnitt „Tests“). Werte für Balancing und Maße kommen aus `data/balance/`.

Remotes: zentrale Liste mit Prüfregeln (Abschnitt „Remotes“): Charakter, Kampf, Skills. DataStores: `PlayerData` (über ProfileStore, Abschnitt „Spielerprofil“), `UniqueItems` (Abschnitt „Item-Registry“).

Startreihenfolge auf dem Server: `Bootstrap.server.luau` bestimmt die Place-Rolle, legt die Remotes an und startet PlayerData. `LevelBuilder.server.luau` baut die Testwelt, `TestRunner.server.luau` läuft nur in Studio.

| Modul | Ort | Rein (testbar) | Test |
|---|---|---|---|
| `ProfileMigrations` | `src/shared/` | ja | `ProfileMigrations.spec` |
| `RemoteValidator`, `RateLimiter`, `RemoteDefinitions` | `src/shared/` | ja | `RemoteValidator.spec`, `RateLimiter.spec` |
| `LevelParser`, `KitMapping` | `src/shared/` | ja | `LevelParser.spec`, `KitMapping.spec` |
| `KitImporter` | `src/server/` | Instanzen ohne Welt (Studio) | `KitImporter.spec` |
| `RegionGrid` | `src/shared/` | ja | `RegionGrid.spec` |
| `PlaceRules` | `src/shared/` | ja | `PlaceRules.spec` |
| `UniqueItemRules` | `src/server/` | ja | `UniqueItemRules.spec` |
| `UniqueItems` | `src/server/` | mit `FakeDataStore` | `UniqueItems.spec` |
| `StatRules`, `Progression`, `RaceRules`, `ClassRules`, `DerivedStats`, `CharacterRules` | `src/shared/` | ja | `StatRules.spec`, `Progression.spec`, `RaceRules.spec`, `ClassRules.spec`, `DerivedStats.spec`, `CharacterRules.spec`, `CharacterRemotes.spec` |
| `CharacterService` | `src/server/` | nein (Regeln sind rein; Handler im Playtest) | – |
| `SkillRules`, `SkillCast`, `SkillGeometry` | `src/shared/` | ja | `SkillRules.spec`, `SkillCast.spec`, `SkillGeometry.spec` (Daten: `tests/SkillTestData.luau`) |
| `SkillService` | `src/server/` | nein (Regeln sind rein; Handler und Wirkungen im Playtest) | – |
| `SkillClient`, `SkillInput` | `src/client/` | nein (Playtest) | – |
| `PlayerData`, `ProfileTemplate`, `ServerText` | `src/server/` | nein (Playtest) | – |
| `RemoteGateway` | `src/server/` | nein (Prüfteile sind rein) | – |
| `Packages/ProfileStore` | `src/server/Packages/` | Fremdcode (D-0012) | – |

Geplante Weltarchitektur (noch nicht gebaut): `design/tech/feasibility.md`. Verbindliche Grundregeln daraus: DataStore ist die Wahrheit, MemoryStore nur schneller flüchtiger Zwischenspeicher, MessagingService nur Hinweis mit Polling-Fallback; jeder Besitz- und Zustandswechsel ist ein Vergleichen und Tauschen (`UpdateAsync`) auf genau einem Schlüssel; kein Server schreibt in das gesperrte Profil eines anderen Spielers (Postfach); 11 Places (ein Place je Thema plus Hub, D-0008). Weltzustand-Schlüssel (Themen-Tor, legendäre Klassen, Dörfer, Kontor, Presence): Abschnitte 1.7 und 5 der Studie. Geprüfte Roblox-Grenzwerte (Stand 2026-12-18): Tabelle L1–L32 dort.

## Level-Format und Aufbau

### Format (`data/levels/<name>.txt`)
- Eine Zeile = eine Rasterreihe (von oben nach unten), ein Zeichen = ein Feld (von links nach rechts). Zeilen dürfen unterschiedlich lang sein, fehlende Felder sind leer.
- Zeilenenden LF oder CRLF; eine UTF-8-BOM am Anfang wird ignoriert.
- Legende (verbindlich, ausführlich mit Regeln: `design/levels/legend.md`):

| Zeichen | Bedeutung | Anzahl |
|---|---|---|
| ` ` (Leerzeichen) | nichts | beliebig |
| `.` | Boden | beliebig |
| `#` | Boden mit Wand in voller Höhe (`wallHeight`) | beliebig |
| `1` bis `9` | Boden mit Block, so viele Stufen hoch wie die Ziffer (`stepHeight` je Stufe) | beliebig |
| `~` | Wasser (Bett statt Boden) | beliebig |
| `P` | Spielerstart (`SpawnLocation`) | genau 1 |
| `R` | Rückkehrpunkt | höchstens 1 |
| `W` | Wegstein | höchstens 1 |
| `M` | Monster-Spawnpunkt (Markierung) | beliebig |
| `H` | Hort-Bereich | beliebig, ein zusammenhängender Bereich |
| `<` / `>` | Ebenen-Ausgang nach n-1 / n+1 | je Zeichen eine zusammenhängende Gruppe |

### Weltwerte (`data/balance/world.json`)

| Schlüssel | Bedeutung | Startwert |
|---|---|---|
| `cellSize` | Kantenlänge eines Feldes in Studs (X und Z) | 8 |
| `floorThickness` | Dicke der Bodenplatte in Studs | 1 |
| `wallHeight` | Höhe einer Wand über dem Boden in Studs | 12 |
| `stepHeight` | Höhe einer Block-Stufe in Studs | 3 |
| `mapGridSize` | Kartenraster: Felder je Seite einer Ebene (RegionGrid, durch 4 teilbar) | 64 |
| `regionCells` | Felder je Regionsseite (RegionGrid, teilt `mapGridSize`) | 16 |
| `waterDepth` | Tiefe des Wasserbetts unter der Bodenoberkante | 3 |
| `waterSurfaceDrop` | Wasseroberfläche liegt so tief unter der Bodenoberkante (0 bis unter `waterDepth`) | 0.5 |
| `markerHeight` | Höhe der Markierungsplatten (`R`, `M`, `H`, `<`, `>`) | 0.4 |
| `markerFootprint` | Anteil der Feldkante, den eine Markierungsplatte belegt (über 0 bis 1) | 0.75 |
| `waystoneHeight` | Höhe des Wegstein-Platzhalters | 6 |
| `waystoneFootprint` | Anteil der Feldkante für den Wegstein (über 0 bis 1) | 0.5 |

`KitMapping.readConfig` prüft die Werte (Zahl, endlich, größer 0; `waterSurfaceDrop` von 0 bis unter `waterDepth`), sonst bricht der Aufbau mit Meldung ab. `mapGridSize` und `regionCells` prüft `RegionGrid.new`.

### Parser: `ReplicatedStorage.Shared.LevelParser` (`src/shared/LevelParser.luau`)
Rein (kein `game`, keine Dienste), getestet in `tests/LevelParser.spec.luau`.

```lua
LevelParser.parse(text: string): (Level?, string?)
-- Erfolg: (level, nil); Fehler: (nil, Fehlermeldung mit Reihe und Spalte)
LevelParser.checkRules(level: Level, layerKind: string): (boolean, string?)
-- layerKind: "normal" | "waystone" | "village" | "capital" | "boss"; Fehler: alle Verstöße in einer Meldung

type CellKind = "floor" | "wall" | "spawn" | "block" | "water" | "returnPoint" | "waystone"
	| "monsterSpawn" | "hort" | "exitDown" | "exitUp"
type Cell = { column: number, row: number, kind: CellKind, steps: number }
-- column/row 1-basiert; steps 1–9 bei Blöcken, sonst 0
type Level = {
	cells: { Cell }, width: number, height: number, spawn: Cell,
	returnPoint: Cell?, waystone: Cell?,
	monsterSpawns: { Cell }, hortCells: { Cell }, exitsDown: { Cell }, exitsUp: { Cell },
}
-- cells ohne Leerzeichen; width/height = größte belegte Spalte/Reihe
```

Fehlerfälle von `parse` (jeweils mit Reihe und Spalte): unbekanntes Zeichen (erstes gefundenes, mit Liste der erlaubten), kein `P`, mehr als ein `P`, mehr als ein `R` oder `W` (mit allen Positionen), `H`, `<` oder `>` in mehreren getrennten Gruppen (mit Anfangsfeld jeder Gruppe; zusammenhängend = Kantenberührung, nicht diagonal). `checkRules` prüft die Pflicht- und Verbotstabelle je Ebenentyp (`design/levels/legend.md`); der Ebenentyp kommt später aus der Ebenenliste, der LevelBuilder ruft `checkRules` noch nicht auf (Testwelt hat keinen Ebenentyp).

### Aufbau: `ServerScriptService.Server.LevelBuilder` (`src/server/LevelBuilder.server.luau`)
- Läuft einmal beim Serverstart. Liest `ReplicatedStorage.Data.levels.testwelt` (Levelname als Konstante `LEVEL_NAME` im Skript) und `ReplicatedStorage.Data.balance.world`.
- Erst alles prüfen und komplett in einem nicht eingehängten Ordner bauen, dann als `Workspace.Level` einhängen (ein vorhandener alter Ordner wird ersetzt). Bei jedem Fehler: rote Meldung `[LevelBuilder] … Die Welt wurde nicht gebaut.` im Output, keine halbe Welt.
- Koordinaten: Mitte des Rasters = Weltursprung (X/Z). Spalte nach rechts = +X, Reihe nach unten = +Z. Oberkante des Bodens bei Y = 0.
- Die Bauteile je Feld bestimmt `KitMapping`, gebaut werden sie vom `KitImporter` (nächster Abschnitt). Der Output meldet `Level "…" gebaut: B x H Felder, N Bauteile (K aus dem Kit, P Platzhalter).`
- Steuerung der Figur: Roblox-Standard (keine eigene Steuerung).

### Modular-Kit (T-0020)
**Zuordnung (`ReplicatedStorage.Shared.KitMapping`, rein):** `KitMapping.piecesFor(cell, config)` liefert je Feld die Bauteile von unten nach oben als `Piece`: `kitName` (Name im Kit), `partName` (Name der Instanz, z. B. `Wall_3_4`), `role` (`floor`, `structure`, `water`, `marker`, `spawn`), `style` (Platzhalter-Aussehen), `tag` (CollectionService-Tag, nur Markierungen), `bottom` (Y der Unterkante, Bodenoberkante = 0), `height`, `footprint` (Anteil der Feldkante). `KitMapping.kitNames()` liefert alle 20 Bauteil-Namen sortiert (Bestellliste für den 3d-artist): `Floor`, `Wall`, `Block1` bis `Block9`, `PlayerSpawn`, `Water`, `WaterBed`, `ReturnPoint`, `Waystone`, `MonsterSpawn`, `Hort`, `ExitDown`, `ExitUp`. Zeichen-zu-Bauteil-Tabelle: `design/levels/legend.md`.

**Bauen (`ServerScriptService.Server.KitImporter`):** `KitImporter.build(level, config, roots, folderName): (Folder, Stats)` baut in einen nicht eingehängten Ordner. `KitImporter.defaultRoots()` = `ReplicatedStorage.Kit` (falls vorhanden, Vorrang), dann `ReplicatedStorage` selbst. `KitImporter.findKitModel(roots, kitName)` nimmt je Wurzel das erste Kind mit dem Namen, das ein `Model` oder `BasePart` ist (Ordner, Skripte usw. zählen nicht). Gibt es ein Modell, wird es geklont, auf `Anchored = true` gesetzt und platziert; sonst entsteht ein Platzhalter-`Part` mit der Größe des Bauteils (Farben nur zur Unterscheidung, Signalfarben aus `design/art-style.md` Abschnitt 6 für Markierungen). `Stats` zählt `parts`, `fromKit`, `placeholders` und je Bauteil-Name `kitNamesUsed` bzw. `placeholderNames`.

**Regeln für Kit-Modelle (Auftrag an den 3d-artist):**
- Name = Bauteil-Name aus der Liste, Typ `Model` (Pivot/`PrimaryPart` in der Mitte der Unterkante) oder `MeshPart`/`Part` (Unterkante wird auf `bottom` gesetzt). Der Importer skaliert nichts: Maße wie der Platzhalter (Feld 8 × 8 Studs, `Wall` 12 hoch, `BlockN` N × 3 hoch, `Floor` 1 dick, `Water` 2,5 hoch, Markierungen siehe `world.json`).
- `Floor` und `WaterBed` liegen mit der Oberkante bei Y = 0 bzw. -`waterDepth`; ihre Unterkante (`bottom`) liegt `floorThickness` darunter.
- Der Importer verankert alles. Kollision der Modelle bestimmt der Artist (Dekoration ohne Kollision, `design/art-style.md` Abschnitt 2).
- `PlayerSpawn` ist nur Dekoration: Die Spiellogik bleibt eine unsichtbare `SpawnLocation` (neutral) mit der Größe des Platzhalters.
- Markierungen (`ReturnPoint`, `Waystone`, `MonsterSpawn`, `Hort`, `ExitDown`, `ExitUp`) bekommen den gleichnamigen CollectionService-Tag auf die Wurzel-Instanz; Spielcode sucht sie mit `CollectionService:GetTagged`. Hort-Felder tragen den Tag je Feld.
- Wo `ReplicatedStorage.Kit` entsteht (Studio-Datei oder Rojo-Pfad für `.rbxm` unter `assets/`), legen 3d-artist und Teamlead fest; bis dahin gibt es nur Platzhalter.

### Grenzen und Ausbau
- Ein bis zwei Instanzen je Feld (Boden plus Aufbau): bei 24 × 24 Feldern höchstens etwa 1150 – für Tests unkritisch. Ein volles Raster von 64 × 64 Feldern (4096) mit Wänden liegt über dem Instanzbudget aus `design/art-style.md` Abschnitt 8 (Ziel 5000, Grenze 8000): Beim Einsatz echter Ebenen müssen Böden zu größeren Teilen zusammengefasst oder Kit-Module mit mehreren Feldern gebaut werden (Folgearbeit, Messung im Playtest).
- Das Level wird nur beim Serverstart gebaut, nicht bei Rojo-Live-Sync neu.

## Spielerprofil (PlayerData, T-0016)

**Bausteine:** `ServerScriptService.Server.PlayerData` (Dienst), `ProfileTemplate` (Grundprofil), `ReplicatedStorage.Shared.ProfileMigrations` (rein), Fremdmodul `ServerScriptService.Server.Packages.ProfileStore` (D-0012, `design/licenses.md`).

**Speicher:** DataStore `PlayerData`, Schlüssel `player_<UserId>`. ProfileStore legt um `Data` einen eigenen Rahmen (`MetaData` mit Session-Sperre, `GlobalUpdates`, `UserIds`); unser Profil ist `Data`.

**Was ProfileStore übernimmt:** Session-Sperre (ein Profil ist nur auf einem Server offen; ein zweiter Server bittet per MessagingService um Freigabe und übernimmt nach spätestens ca. 40 s, ein abgestürzter Server gilt nach 630 s ohne Speichern als tot), Wiederholung mit wachsender Wartezeit (Laden bis 120 s, Speichern beim Beenden bis Erfolg), Autosave (alle Profile verteilt über 300 s), Freigabe aller Profile bei `BindToClose`. In Studio ohne API-Zugriff: Speicher-Mock, nichts wird gespeichert (Meldung im Output).

**Ablauf beim Beitritt (`PlayerData`):**
1. `StartSessionAsync("player_<UserId>")`, abgebrochen, wenn der Spieler geht. Scheitert es: Kick mit Text `PlayerData.LoadFailed`.
2. `ProfileMigrations.migrate(Data)` auf einer Kopie. Fehler (`tooNew`, `invalid`, `brokenChain`): `Data` bleibt unverändert, Sitzung wird freigegeben, Kick (`PlayerData.VersionTooNew` bzw. `PlayerData.LoadFailed`). Es wird nichts überschrieben.
3. `Data = migriert`, dann `Reconcile()` (füllt fehlende Felder aus `ProfileTemplate`, ändert nie vorhandene), `AddUserId(UserId)` für Löschanfragen (L28).
4. Profil ist verfügbar; `onLoaded`-Listener laufen.
- Verlassen: `EndSession()` (speichert und gibt die Sperre frei). Endet eine Sitzung, während der Spieler noch da ist (anderer Server hat übernommen), wird er mit `PlayerData.SessionEnded` gekickt (nicht beim Herunterfahren).

**API (`ServerScriptService.Server.PlayerData`):**
```lua
PlayerData.start(): ()                                   -- einmal, aus Bootstrap
PlayerData.get(player: Player): ProfileData?              -- nil, solange nicht geladen oder nach Sitzungsende
PlayerData.save(player: Player): ()                       -- sofort speichern (sonst Autosave)
PlayerData.onLoaded(listener: (Player, ProfileData) -> ()): () -> ()  -- auch für schon geladene; Rückgabe = abmelden
```
Änderungen an der Tabelle aus `get` werden gespeichert, solange die Sitzung aktiv ist. Nach jedem yield neu holen.

**Grundprofil (`ProfileTemplate.create()`, Version 2):**

| Feld | Inhalt | Quelle |
|---|---|---|
| `v` | Profil-Version (ganze Zahl) | – |
| `gold` | Gold | feasibility 1 |
| `stacks` | `{ [itemId] = Anzahl }` Stapelware | 1.1 |
| `items` | Liste der Einzelstücke `{ templateId, quality, … }` | 1.1, 2.3 |
| `uniques` | `{ [uid] = true }` Verweise auf die Registry (Cache) | 1.3 |
| `classes` | Aufbau im Klassen-Ticket | 3.1 |
| `skills` | v3: `{ ranks = { [skillId] = Rang }, slots = { ["1".."6"] = skillId }, questPoints, resetUsed }`, Abschnitt „Skills“ | 3.1, T-0019 |
| `betreten` | `{ [siedlungId] = erstmals }` betretene Hauptstädte | 5.2 |
| `fog`, `fogFromMaps` | `{ ["<ebene>"] = buffer }` Bitfelder | 2.2 |
| `journal` | `{ [tradeId] = Zeitpunkt }` abgeschlossene Buchungen | 1.3 |
| `anwaerter` | `{ [klassenId] = erfuelltAm }` (v2) | 5.3 |
| `cooldowns` | `{ [aktion] = erlaubtAb }` (v2) | 2.7 |
| `legendary` | optional, Klassen-Id | 5.3 |
| `presenceDay` | optional, Tagesnummer UTC | 5.6 |
| `character` | optional, Rasse/Startklasse/Stufe/XP/Statpunkte, Abschnitt „Charakter“ | stats.md, races.md (T-0017) |

Formregeln (ProfileStore/DataStore): nur Zahlen, Texte, Wahrheitswerte, `buffer`, Tabellen; Listen ohne Lücken oder nur Text-Schlüssel, nie gemischt (Ebenen-Schlüssel deshalb als Text); kein `nan`/`inf` (L27); Texte gültiges UTF-8.

**Version und Migration:**
- Jeder Profildatensatz trägt `v`. Ist `v` kleiner als `CURRENT_VERSION`, laufen `migrations[v]`, `migrations[v + 1]` … nacheinander. Jede Migration ist eine reine Funktion `(profil) -> profil` in `src/shared/ProfileMigrations.luau`, setzt `v` genau um 1 höher und löscht nie ein Feld (nur fehlende Felder anlegen). Ist `v` **größer** als bekannt (älterer Server nach einem Update), fehlt oder ist ungültig, wird das Profil abgelehnt (siehe Ablauf 2).
- Ein fehlendes Feld gilt als leer, nicht als Fehler. Das migrierte Profil wird beim nächsten Speichern mit der neuen Version geschrieben, nicht beim Laden.
- Bis zum ersten Live-Start dürfen neue Felder einfach ins `ProfileTemplate` (Reconcile füllt sie). Danach gilt für jedes neue Feld: Version + 1, Migration, Test.

| Version | Neue Felder | Migration | Quelle |
|---|---|---|---|
| 1 | Grundprofil (Tabelle oben ohne `anwaerter`, `cooldowns`) | – | feasibility 1–5 |
| 2 | `anwaerter`, `cooldowns` | `v1 → v2`: fehlen → `{}`; `v = 2` | 5.3, 2.7 (T-0013 b, T-0014 a) |
| 3 | `skills` (Aufbau: siehe Tabelle oben) | `v2 → v3`: `skills` fehlt → `{}`, dann `ranks`/`slots` → `{}`, `questPoints` → 0, `resetUsed` → false (nur fehlende Teile); ist `skills` keine Tabelle, bleibt es unberührt; `v = 3` | 3.1 (T-0019) |

Neue Profile entstehen direkt mit Version 3. Die Migrationen `v1 → v2`, `v2 → v3` und ihre Tests bleiben erhalten. Ein Server mit älterem Stand lehnt Profile der Version 3 ab (`tooNew`, Kick mit `PlayerData.VersionTooNew`).

**Server-Texte (`ServerScriptService.Server.ServerText`):** Kick-Meldungen kommen aus einer Lokalisierungstabelle in Studio (Schlüssel wie unten), sonst aus `data/localization/server.json` (`{ [Schlüssel] = { de, en } }`, Ersatzsprache Deutsch). Schlüssel: `PlayerData.LoadFailed`, `PlayerData.VersionTooNew`, `PlayerData.SessionEnded`.

**Teleport (noch nicht gebaut):** Vor einem Teleport `EndSession()`; der Ziel-Server lädt das Profil neu. Holt er es, bevor der Quell-Server fertig gespeichert hat, bittet ProfileStore per MessagingService um Freigabe und wartet. Teleport-Daten sind nie Quelle für Spielstand (L21).

## Remotes (RemoteGateway, T-0016)

**Bausteine:** Liste `ReplicatedStorage.Shared.RemoteDefinitions`, Prüfung `ReplicatedStorage.Shared.RemoteValidator` und `RateLimiter` (rein), Dienst `ServerScriptService.Server.RemoteGateway`.

**Ablauf:** `RemoteGateway.start(RemoteDefinitions)` prüft jede Definition (fehlerhaft oder doppelt: Serverstart bricht mit Fehler ab), legt `ReplicatedStorage.Remotes.<Name>` an (`RemoteEvent`, `RemoteFunction` oder `UnreliableRemoteEvent`) und verbindet sie. Jeder Client-Aufruf durchläuft in dieser Reihenfolge:
1. **Rate:** Token-Bucket je Spieler und Remote (`burst` Aufrufe sofort, dann `perSecond`).
2. **Argumente:** Anzahl (zu viele = abgelehnt), Typ, Bereich nach `params`.
3. **Handler vorhanden.**
Abgelehnte Aufrufe erreichen keinen Handler; `RemoteFunction` gibt dann `nil` zurück. Warnung `[RemoteGateway] <Name> von <UserId> abgelehnt: <Grund>` höchstens alle 10 s je Spieler und Remote. Fehler im Handler werden abgefangen und geloggt. **Berechtigung und Spielregeln** (Abstand, Besitz, Gold, Abklingzeit) prüft der Handler selbst – nur der Server entscheidet.

**API (Server):**
```lua
RemoteGateway.on(name: string, handler: (player: Player, ...any) -> ...any): ()  -- genau ein Handler je Remote
RemoteGateway.fireClient(name: string, player: Player, ...any): ()               -- nur event/unreliable
RemoteGateway.fireAllClients(name: string, ...any): ()
```
Client: `ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("<Name>")`.

**Definition** (`RemoteValidator.RemoteDefinition`): `{ name = "PascalCase", kind = "event" | "function" | "unreliable", params = { ParamSpec }, rate = { burst, perSecond } }`.

| `kind` in ParamSpec | Pflichtfelder | Prüfung |
|---|---|---|
| `integer` | `min`, `max` | Zahl, endlich, ganz, im Bereich |
| `number` | `min`, `max` | Zahl, endlich (kein NaN/inf), im Bereich |
| `string` | `maxLength` (Bytes), optional `minLength` | Text, Länge, gültiges UTF-8 |
| `boolean` | – | Wahrheitswert |
| `enum` | `values` (Liste von Texten) | einer der Werte |
| `vector3` | `maxMagnitude` | `Vector3`, endlich, Länge |
Jeder Parameter kann `optional = true` haben (fehlt = erlaubt). Tabellen und Instanzen vom Client sind bewusst nicht vorgesehen.

**Remote-Liste:**

| Name | Art | Parameter | Rate | Handler / Ticket |
|---|---|---|---|---|
| `CreateCharacter` | function | `raceId` string 1–32 Bytes, `classId` string 1–32 Bytes | 2 sofort, dann 0,5/s | `CharacterService.create`, T-0017 |
| `AllocateStats` | function | 6 × integer 0–150 (zusätzliche Punkte je Attribut, Reihenfolge wie `attributes` in `stats.json`) | 2 sofort, dann 2/s | `CharacterService.allocate`, T-0017 |
| `GetCharacter` | function | keine | 3 sofort, dann 1/s | `CharacterService.getView`, T-0017 |
| `CharacterChanged` | event (Server → Client) | Ansicht des Charakters (`CharacterView`) | – | `CharacterService` sendet nach jeder Änderung und nach dem Laden |
| `AttackIntent` | event | `targetId` integer 1–`limits.maxTargetId` (combat.json) | 5 sofort, dann 10/s | `CombatService`, T-0018 |
| `CombatFeedback` | event (Server → Client) | `eventName`, `targetId`, `amount`, `outcome` (siehe „Kampf“) | – | `CombatService` |
| `LearnSkill` | function | `skillId` string 1–32 Bytes | 5 sofort, dann 3/s | `SkillService.learn`, T-0019 |
| `AssignSkillSlot` | function | `slot` integer 1–6 (`maxActiveSlots`), `skillId` string 0–32 Bytes, optional (leer/fehlend = Slot leeren) | 6 sofort, dann 3/s | `SkillService.assign`, T-0019 |
| `ResetSkills` | function | keine | 1 sofort, dann 0,1/s | `SkillService.reset`, T-0019 |
| `GetSkills` | function | keine | 3 sofort, dann 1/s | `SkillService.getView`, T-0019 |
| `SkillsChanged` | event (Server → Client) | `SkillView` (siehe „Skills“) | – | `SkillService` |
| `UseSkill` | event | `slot` integer 1–6, `targetId` integer 1–`limits.maxTargetId` (optional), `position` Vector3 (optional, Länge ≤ 100000) | 10 sofort, dann 10/s (`validation.maxRequestsPerSecond`) | `SkillService`, T-0019 |
| `SkillFeedback` | event (Server → Client) | `eventName`, `slot`, `skillId`, `value`, `code` (siehe „Skills“) | – | `SkillService` |

## Item-Registry (UniqueItems, T-0016)

**Bausteine:** `ServerScriptService.Server.UniqueItemRules` (rein), `ServerScriptService.Server.UniqueItems` (Dienst mit DataStore oder `tests/FakeDataStore`). Nur Items der Klasse „Besonders“ (feasibility 1.1); Stapelware und Einzelstücke liegen nur im Profil.

**Speicher:** DataStore `UniqueItems`, Schlüssel = uid (`HttpService:GenerateGUID(false)`, 36 Zeichen). Die Registry ist die Wahrheit über den Besitz; das Profil hält nur `uniques[uid] = true`.

**Datensatz (v = 1):**
```
{ v = 1, uid, templateId, createdAt, origin = "boss:<id>" | "craft:<userId>" | …,
  owner = { kind = "player" | "vendor" | "kontor" | "mailbox" | "destroyed", id = "<userId|vendorId|kontorId>" | "" },
  acquired = { via = "vendor" | "trade" | "kontor" | "craft" | "drop", from = "<kind>:<id>"? },
  worldQuest = { source }?,            -- fehlt = kein Welt-Quest-Item
  location = { place, city? }?,
  rev, history = { { t, from = "<kind>:<id>", to = "<kind>:<id>", reason } } }   -- höchstens 20
```
Abweichung von feasibility 1.3: `worldQuest` fehlt statt `false`; `history.from/to` als Kurzform `"<kind>:<id>"`.

**Regeln (`UniqueItemRules.transfer`):** Besitzwechsel nur, wenn `owner` dem erwarteten Besitzer entspricht (`ownerMismatch` sonst); `destroyed` ist endgültig; gleicher Besitzer wird abgelehnt (`sameOwner`); an `player` nur mit `via` (sonst wäre `acquired.via` veraltet und die Inaktivitäts-Rückgabe 5.6 träfe falsche Items); `rev + 1`; Historie auf 20 begrenzt. Spieler- und Postfach-Besitzer brauchen eine numerische userId.

**Dienst (`UniqueItems.new(store, options?)`):**
```lua
service.create(item: NewItem): (Record?, ServiceError?)
service.transfer(uid: string, request: TransferRequest): (Record?, ServiceError?)
service.get(uid: string): (Record?, ServiceError?)
-- ServiceError: "ownerMismatch" | "destroyed" | "sameOwner" | "invalidRecord" | "invalidRequest"
--               | "notFound" | "uidExists" | "storeError" | "invalid"
```
- Jeder Schreibvorgang ist **ein** `UpdateAsync` auf dem Item-Schlüssel. Der Callback ruft nur die reine Regel auf (yieldet nicht), setzt sein Ergebnis bei jedem Lauf neu (UpdateAsync ruft ihn bei gleichzeitigem Schreiben erneut auf) und gibt `nil` zurück, um abzubrechen. Er liefert die userIds des Spieler-Besitzers als Metadaten (Löschanfragen, L28).
- Wiederholung bei DataStore-Fehlern: 3 weitere Versuche, Wartezeit 1, 2, 4 s; danach `storeError`.
- Idempotenz: Ist genau dieser Wechsel (gleiche Besitzer, gleicher `reason`) schon der letzte in der Historie, meldet `transfer` Erfolg ohne zu schreiben. `reason` deshalb je Vorgang eindeutig wählen (z. B. `trade:<tradeId>`).
- Geprüft am 2026-12-18 gegen die Doku (`GlobalDataStore:UpdateAsync`): Callback läuft bei gleichzeitigem Schreiben erneut, `nil` bricht ab, Callback darf nicht yielden (L9).

## Regionen-Raster (RegionGrid, T-0016)

`ReplicatedStorage.Shared.RegionGrid` (rein). Werte in `data/balance/world.json`: `mapGridSize` (64 Felder je Seite, durch 4 teilbar), `regionCells` (16 Felder je Regionsseite, muss `mapGridSize` teilen), `cellSize` (8 Studs). Ergibt 512 × 512 Studs je Ebene und 4 × 4 = 16 Regionen (feasibility 4.1: 10–20).
- Koordinaten wie beim LevelBuilder: Rastermitte = Weltursprung, Spalte → +X, Reihe → +Z; Spalte/Reihe/Region 1-basiert, Regionen zeilenweise von links oben.
```lua
RegionGrid.new(config): (Grid?, string?)
RegionGrid.worldToCell(grid, x, z): (column?, row?)          -- außerhalb/NaN/inf: nil
RegionGrid.cellCenter(grid, column, row): (x, z)
RegionGrid.cellIndex(grid, column, row): number?              -- 1..size², zeilenweise (Bitfelder)
RegionGrid.indexToCell(grid, index): (column?, row?)
RegionGrid.regionOfCell(grid, column, row): number?
RegionGrid.regionBounds(grid, region): (column0?, row0?, column1?, row1?)  -- einschließlich
```

## Places (PlaceRules, T-0016)

Ein Place je Thema plus Hub (D-0008 Punkt 15, D-0013). **Alle Places nutzen denselben Build** aus `default.project.json`; die Rolle eines Servers ergibt sich aus `game.PlaceId` über `data/world/places.json` (`ReplicatedStorage.Shared.PlaceRules`). PlaceId 0 oder unbekannt (Studio, unveröffentlicht) = Rolle `dev` (Testwelt). Der Bootstrap meldet `[Bootstrap] Place-Rolle: <id> (Thema <n>)`.
- `places.json`: `levelsPerTheme` (10) und `places = { { id, kind = "hub" | "theme", theme?, placeId } }`; genau ein Hub, Themen 1..n lückenlos, `placeId` 0 = noch nicht veröffentlicht (trägt der Mensch ein), sonst eindeutig.
```lua
PlaceRules.load(raw): (PlaceTable?, string?)
PlaceRules.resolve(placeTable, placeId): PlaceInfo           -- { id, kind, theme, placeId }
PlaceRules.themeOfLevel(placeTable, level): number?
PlaceRules.levelRange(placeTable, theme): (first?, last?)
PlaceRules.placeForLevel(placeTable, level): PlaceInfo?
```
- `Workspace.StreamingEnabled = true` im Projekt (feasibility 0, L22): Client-Code muss `WaitForChild` nutzen.
- Mehrere Place-Dateien sind derzeit nicht nötig. Braucht ein Place später eigenen Studio-Inhalt, bekommt er eine eigene Projektdatei `places/<id>.project.json` (gleiche `$path`-Einträge mit `../`, plus Place-Ordner) und wird mit `rojo build places/<id>.project.json -o build/<id>.rbxl` gebaut.

## Charakter (T-0017, Logik-Teil)

Quellen: `design/systems/stats.md`, `races.md`, `classes.md`. Alle Zahlen stehen in `data/balance/` (`stats.json`, `progression.json`, `races.json`, `raceAccessories.json`, `classes.json`); die Module enthalten keine Balancing-Zahlen. Die UI zur Charaktererstellung folgt im selben Ticket durch gameplay-programmer und ui-ux-designer.

**Reine Module (`ReplicatedStorage.Shared`, Server und Client; der Client rechnet nur Vorschauen):**

| Modul | Aufgabe | Wichtigste Funktionen |
|---|---|---|
| `StatRules` | Attribute, Statpunkte, Obergrenze, Umverteilen | `load`, `startAttributes`, `totalPointsAtLevel`, `pointsGainedAtLevel`, `allocate`, `respecCost`, `respecCooldownSeconds` |
| `Progression` | XP-Kurve, Aufstieg, Stufenunterschied | `load`, `xpToNext`, `xpCumulative`, `totalXpToReach`, `levelFromTotal`, `addXp`, `levelDifferenceFactor`, `xpForKill`, `starterFactor`, `xpPerMinute` |
| `RaceRules` | 12 Rassen, Boni, Merkmale, Zubehör-Haken | `load`, `ids`, `get`, `attributeBonus`, `accessories`, `traitValue` |
| `ClassRules` | Startklassen, Hauptattribut, LP-Faktor | `load`, `starterIds`, `isStarter`, `stats` |
| `DerivedStats` | alle Formeln aus „Abgeleitete Werte“ und „Gegner-Referenz“ | `hp`, `mana`, `manaRegen`, `stamina`, `weaponDamage`, `hitDamage`, `healing`, `protection`, `magicProtection`, `accuracy`, `evasion`, `hitChance`, `critChance`, `merchantDiscount`, `carryCapacity`, `monsterHp`, `monsterDamage` |
| `CharacterRules` | Charakter-Datensatz, verbindet alles | `load`, `create`, `validate`, `attributes`, `allocate`, `addXp`, `respec`, `summary` |

Jedes `load` prüft seine JSON-Datei und liefert `(Config?, Fehlertext?)`; `CharacterRules.load` fasst alle zusammen. Alle Funktionen verändern ihre Eingaben nie und liefern neue Tabellen. Zeit (`now`) kommt als Argument.

**Charakter-Datensatz (`ProfileData.character`, fehlt = Erstellung offen; kein Profil-Versionssprung, weil ein fehlendes Feld als leer gilt und das Feld vor dem ersten Live-Start entsteht):**
```
{ race, startClass, level, xp, freePoints, allocated = { [attributId] = n },
  classPointsPending, createdAt, lastRespecAt? }
```
- `xp` = Erfahrung innerhalb der Stufe (Überschuss bleibt); die Stufe ist aus der Gesamterfahrung ableitbar (`levelFromTotal`).
- Invariante (von `validate` geprüft): `Summe(allocated) + freePoints = totalPointsAtLevel(level)`; Startwert + `allocated` höchstens 150 je Attribut; `xp` kleiner als `xpToNext`. Ein beschädigter Datensatz wird vom Server nie verändert (Antwort `corrupt`, Warnung im Log).
- Startwerte: 10 + Rassenbonus + 2 auf das Hauptattribut der Startklasse (`stats.json`). Statpunkte: 2 je Aufstieg, +3 auf Stufe 10, 20 … 100; Summe bis Stufe 100 = 228. Stufe 1 hat 0 Punkte, bei der Erstellung wird nichts verteilt.
- Startklassen: Grundklassen der Seltenheit „gewöhnlich“ (10 Stück, `ClassRules.starterIds`, alphabetisch). `startClass` legt nur den Startbonus fest; die aktive Hauptklasse verwaltet später das Klassen-System in `profile.classes`.
- `classPointsPending`: Überlauf auf Stufe 100 (1 je 5 000 XP) wartet auf das Klassen-System.
- Umverteilen (`respec`): bis Stufe 10 kostenlos und unbegrenzt; danach `50 × Stufe` Gold, höchstens einmal je 24 h (Annahme: die Sperre gilt nur für das kostenpflichtige Umverteilen). Es setzt alle Punkte zurück; Gold zieht der Aufrufer (`CharacterService.respec`) ab.

**Rassen-Zubehör (Datenhaken):** `raceAccessories.json` ordnet jeder Rasse Zubehör-Ids zu; ein Eintrag hat `kind`, `attachment` (Roblox-Attachment am Avatar, z. B. `HatAttachment`) und `model` (leer, bis das Art-Team Assets liefert). `RaceRules.accessories(config, raceId)` und `CharacterService.accessories(player)` liefern Kopien. Regeln: Rassen-Zubehör hat Vorrang an seinem Befestigungspunkt (zwei Teile einer Rasse dürfen keinen Punkt teilen, sonst lehnt `load` ab), ist ausblendbar (nur Aussehen) und ändert nie Größe oder Trefferfläche. Die Zuordnung ist ein Platzhalter-Vorschlag. Anwenden am Avatar ist Aufgabe der Charaktererstellungs-UI/des Art-Teams.

**Rassenmerkmale:** `RaceRules.load` lehnt Merkmale ab, deren Wertnamen Sprunghöhe, Grundtempo oder Trefferfläche/Größe betreffen (Regel 3, Schlüsselwörter in `RaceRules`). Von den Merkmalen wirken in diesem Ticket nur Boni auf Attribute und die Traglast (`carryCapacityBonus`); alle anderen (Gift, Fall, Sicht, Heilung, Rassen-Skill …) setzen die jeweiligen Kampf-/Skill-/Welt-Tickets um und lesen sie über `RaceRules.traitValue`.

**Server (`ServerScriptService.Server.CharacterService`, gestartet in `Bootstrap` nach `RemoteGateway` und `PlayerData`):**
```lua
CharacterService.start(): ()                                  -- lädt/prüft Daten (Fehler = Serverstart bricht ab), registriert Handler
CharacterService.get(player): CharacterData?                  -- nil: nicht geladen, nicht erstellt oder beschädigt
CharacterService.getView(player): CharacterView?
CharacterService.summary(player): Summary?                    -- abgeleitete Werte ohne Ausrüstung
CharacterService.accessories(player): { Accessory }
CharacterService.create(player, raceId, classId): (boolean, string)
CharacterService.allocate(player, request: { [attributId]: number }): (boolean, string)
CharacterService.grantXp(player, amount): (AddXpResult?, string?)   -- nur Server-intern (Kampf, Aufgaben, Bosse)
CharacterService.respec(player): (boolean, string)            -- noch an keine Bedienung angeschlossen
```
`create` speichert sofort (Rasse und Klasse sind endgültig), `grantXp` bei Aufstieg, `respec` immer; sonst gilt der Autosave von ProfileStore. Jede Änderung geht per `CharacterChanged` an den Client.

**Remote-Antworten** (`CreateCharacter`, `AllocateStats` als `(ok: boolean, code: string)`): `ok`; `notLoaded` (Profil noch nicht da); `noCharacter`; `alreadyCreated`; `corrupt`; `unknownRace`; `unknownClass` (nur Startklassen); `invalidRequest`; `nothingToAllocate`; `noPoints` (Summe größer als freie Punkte); `cap` (150 überschritten). `GetCharacter` antwortet mit `CharacterView` oder `nil` (nicht geladen, keine Erstellung, abgelehnt). Das Gateway prüft vorher Rate, Anzahl, Ganzzahl und 0–150 je Attribut; Punktesumme, Obergrenze, Zustand „Erstellung“ prüft der Handler. Der Client bekommt Texte aus der Lokalisierungstabelle anhand des Codes.

`CharacterView`: `race, startClass, level, xp, xpToNext?, freePoints, allocated, attributes, classPointsPending, accessories`.

**Nicht Teil von T-0017 (Logik):** Boss-Skalierung und Belohnungen, Rassenwechsel (Regel 5), Merkmals-Wirkungen im Kampf, Klassenränge/Klassenpunkte, Ausrüstung in den Formeln, Charaktererstellungs-UI, Ausblend-Einstellung fürs Zubehör, Lokalisierungstexte.

## Kampf (T-0018, Basisangriff)

Der Client sendet nur die Absicht (`AttackIntent(targetId)`); der Server entscheidet alles. Werte: `data/balance/combat.json` (Platzhalter, wo keine Spec Zahlen nennt), Formeln: `DerivedStats`.

| Modul | Aufgabe |
|---|---|
| `Shared.CombatRules` (rein) | `load`, `attackRange`, `checkAttack` (Codes `ok`, `dead`, `noTarget`, `cooldown`, `outOfRange`, `blocked`), `resolveHit` (Würfe als Argument: Treffer/Streiftreffer/Krit, Schutz, Rundung), `playerAttacker`/`playerDefender`, `monsterAttacker`/`monsterDefender`, `monsterXp` |
| `Shared.MonsterAI` (rein) | Zustandsautomat `idle → chase → attack`, `return → idle`; Eingabe Abstände und Zeit, Ausgabe Zustand und Aktion |
| `Shared.CombatTargeting` (rein) | Zielhilfe: nächster Gegner im 60°-Kegel in Reichweite (nur Vorschlag des Clients) |
| `Server.CombatService` | Handler `AttackIntent`, Platzhalter-Gegner (Humanoid, Server-Physik), Lebenspunkte-Abgleich des Spielers, `onEvent`-Hooks |
| `Client.CombatInput` / `CombatNumbers` | ContextActionService (Linksklick, RT, Touch-Knopf), Schadenszahlen |

- Prüfung auf dem Server in dieser Reihenfolge: Charakter vorhanden, Figur lebt, Ziel existiert und lebt, Abklingzeit (Serverzeit, 0,1 s Toleranz), Reichweite (+4 Studs), Sichtlinie (Raycast gegen `Workspace.Level`). Abgelehnte Absichten ändern nichts; außer bei `cooldown` bekommt der Client `AttackRejected`.
- Trefferwurf: unter der Trefferchance = Treffer (Kritwurf gegen die Kritchance), sonst Streiftreffer (30 %, nie Krit). Schaden wird auf ganze Zahlen gerundet (mindestens 1).
- Gegner stehen als Modelle unter `Workspace.Monsters` mit den Attributen `CombatId`, `Level`, `Elite`, `NameKey`. Am Spieler setzt der Server das Attribut `AttackRange` (Zielhilfe des Clients).
- `CombatFeedback(eventName, targetId, amount, outcome)`: `HitLanded` (outcome `hit`/`graze`/`crit`), `TargetDied`, `PlayerHurt` (targetId 0), `PlayerDied`, `AttackRejected` (outcome = Grund). Dieselben Ereignisse (plus `LevelUp`) gehen an `CombatService.onEvent(listener)` als Hooks für Effekte, Sound und UI.
- Erfahrung: `CharacterService.grantXp` mit `CombatRules.monsterXp`; bei Aufstieg wird der Spieler voll geheilt.
- Annahmen (game-designer prüft): Reichweite des Basisangriffs je Hauptattribut, Abklingzeit 0,6 s, Waffen-Platzhalter mit Gegenstandsstufe = Charakterstufe, Gegner-Grund-XP 10, Aggro-/Leinenwerte. Skills (T-0019) bauen auf `resolveHit` und `checkAttack` auf.

## Skills (T-0019, Logik-Teil)

Quellen: `design/systems/skills.md`, `class-skills.md`. Zahlen: `data/balance/skills.json` (Zweige, Ränge, Tiers, Kosten, Wirkungen), `skillCast.json` (Annahmen zum Einsatz: Toleranz, Zuordnung `targeting`/`shape` je Skill, Reichweiten ohne Vorgabe, Tastenbelegung), `classes.json` (Affinitäten). Die Module enthalten keine Balancing-Zahlen. Klassen-Skills (`classSkills.json`) sind **nicht** Teil dieses Tickets: Es gibt noch keine Klassenränge (Klassen-System).

| Modul | Aufgabe | Wichtigste Funktionen |
|---|---|---|
| `Shared.SkillRules` (rein) | Punkte, Ränge, Tiers, Affinität, Slots, Zurücksetzen, Prüfung gespeicherter Stände | `load`, `newState`, `totalPoints`, `spentPoints`, `branchPoints`, `freePoints`, `rankCap`, `effectiveRank`, `tierStatus`, `canLearn`, `canLearnWithPoints`, `learn`, `assign`, `reset`, `resetCost`, `grantQuestPoints`, `validate`, `resourceCost`, `affinities` |
| `Shared.SkillCast` (rein) | Abklingzeit, Ressourcen, Prüfung der Einsatz-Absicht, Wirkungsplan je Rang, Kontrolleffekte | `cooldownSeconds`, `isReady`, `commit`, `remaining`, `newPools`, `regenerate`, `spend`, `checkUse`, `plan`, `control`, `rangeOf`, `attributeOf`, `resourceOf` |
| `Shared.SkillGeometry` (rein) | Kreis, Linie, Kegel, Fächer, Kettenfolge, Strecke an Wand kürzen | `inCircle`, `inLine`, `inCone`, `fanHits`, `chain`, `travel`, `direction`, `flatten`, `rotate` |
| `Server.SkillService` | Handler der Remotes, Ressourcen, Buffs/Schild/Haltung, Ausführung der Wirkung, Hooks | `start`, `learn`, `assign`, `reset`, `grantQuestPoints`, `getView`, `onEvent` |
| `Server.CombatService` (erweitert) | Schnittstelle für Skills | `getMonster`, `monstersWithin`, `hitMonster`, `applyStatus`, `push`, `lineOfSight`, `wallDistance`, `setModifiers` |
| `Client.SkillClient` (Modul) | Client-Schnittstelle für die UI | `getSlots`, `getResources`, `activate`, `learn`, `assign`, `reset`, `canLearn`, `getView`, `onChanged`, `onFeedback` |
| `Client.SkillInput` | Tasten 1–6, Gamepad (X, Y, RB; LB halten für 4–6) | – |

**Skill-Stand** (`ProfileData.skills`, Version 3): `ranks` (gekaufte Ränge), `slots` (Text-Schlüssel `"1"`–`"6"`), `questPoints` (0–10), `resetUsed`. Punkte werden **nicht** gespeichert, sondern aus der Charakterstufe berechnet: `1 je Aufstieg + 1 je 10. Stufe + Aufgabenpunkte (≤ 10) + Rassenbonus (Merkmal „vielseitig“: 1 je 20 Stufen, ≤ 5)`, minus die für Ränge ausgegebenen Punkte (Rang 1–3 je 1, Rang 4–5 je 2). Ein Skill liegt höchstens in einem Slot, höchstens 6 Slots. Rang-Obergrenze 5 im Zweig mit Affinität der Startklasse (Annahme: bis das Klassen-System die aktive Haupt-/Nebenklasse liefert), sonst 3 (`effectiveRank`; Klassenwechsel senkt nur die Wirkung, Punkte bleiben). Tier-Voraussetzung (Punkte im Zweig, Stufe) wird beim Kauf geprüft. Ein beschädigter Stand (`SkillRules.validate`: unbekannter Skill, Rang außerhalb 1–5, mehr Punkte als vorhanden, Slot mit ungelerntem oder doppeltem Skill …) wird nie verändert (Antwort `corrupt`).

**Einsatz** (`UseSkill(slot, targetId?, position?)`): Der Server holt den Skill aus dem Slot und prüft in dieser Reihenfolge (billig vor teuer): Slot belegt (`emptySlot`), Figur lebt (`dead`), nicht betäubt (`stunned`), nicht schon in der Aufladung (`busy`), gelernt (`notLearned`), Abklingzeit Skill und global 0,5 s mit 0,1 s Toleranz (`cooldown`, wird nicht zurückgemeldet), Ressource (`noResource`), Ziel vorhanden/Zielpunkt gegeben (`noTarget`), Reichweite + 4 Studs (`outOfRange`), Sichtlinie nur bei Zielskills (`blocked`). Richtungs- und Selbstskills brauchen kein Ziel; Linien enden an Wänden. Gezielter Schuss lädt 0,8 s auf: Kosten und Abklingzeit starten erst beim Auslösen, die Prüfung läuft danach erneut (Ziel tot oder außer Reichweite = `Cancelled`, keine Kosten). Rate: 10 Anfragen je Sekunde (Gateway).

**Ressourcen:** Ausdauer (Nahkampf, Fernkampf: feste Kosten) und Mana (Magie: Grundkosten × (1 + Stufe / 10), aufgerundet) liegen je Spieler im Server (nicht im Profil, bei neuer Figur voll). Regeneration im Takt von 0,25 s: Ausdauer 15/s nach 1 s ohne Verbrauch (`stats.json`), Mana aus `DerivedStats.manaRegen` (im Kampf, d. h. 5 s nach dem letzten Einsatz, halbiert). Anzeige: Attribute am Spieler `Stamina`, `MaxStamina`, `Mana`, `MaxMana`, `ShieldAmount`, `AttackSpeedBonus` (ganze Werte).

**Wirkung** (alle Werte aus `skills.json`, „je Rang“ ab Rang 2; Schaden über `CombatService.hitMonster` mit den Formeln aus `CombatRules.resolveHit`, Attribut des Zweigs, Heilung `DerivedStats.healing` mit WEI): `shape` je Skill in `skillCast.json`: `strike` (Einzelziel, optional Verlangsamung, Festhalten, Markierung, Rückstoß, Gift), `circle` (Wirbelhieb), `line` (Erdspalter, Durchschlagsschuss), `cone` (Fächerschuss), `chain` (Kettenblitz), `ground` (Pfeilhagel, Flammensäule: Wellen im Takt), `dash`, `hopShot`, `teleport` (Server verschiebt die Figur, an Wänden gekürzt), `buff` (Schadensbonus für Spieler im Umkreis, Angriffstempo), `stance` (Konterhaltung), `shield`, `heal`, `healZone`. Kontrolleffekte: Elite halbe Dauer, Boss immun gegen Festhalten/Betäuben und halbe Verlangsamung, gleicher Effekt binnen 10 s halbe Dauer (`SkillCast.control`; Bosse gibt es noch nicht, die Regel ist getestet). Schaden über Zeit (Gift) trifft immer, nie Krit.

**Client-Rückmeldung** `SkillFeedback(eventName, slot, skillId, value, code)`: `Cast` (value = Abklingzeit in s, startet Anzeige), `Charging` (value = Aufladezeit), `Cancelled` (code = Grund), `Rejected` (code = Grund aus der Liste oben), `Healed` (value = Menge). Treffer kommen wie beim Basisangriff als `CombatFeedback`/Hook `HitLanded` (zusätzlich `skillId` im Hook).

**Hooks** `SkillService.onEvent(listener)`: `SkillUsed`, `SkillRejected`, `SkillCharging`, `SkillCancelled`, `SkillLearned`, `SkillsReset`, `Healed`, `ShieldGained`, `BuffApplied`.

**Antwortcodes** (`LearnSkill`, `AssignSkillSlot`, `ResetSkills` als `(ok, code)`): `ok`, `notLoaded`, `noCharacter`, `corrupt`, `unknownSkill`, `maxRank`, `affinityCap`, `tierLevel`, `tierPoints`, `noPoints`, `invalidSlot`, `notLearned`, `nothingToReset`, `noGold`, `invalid`. Texte: `skill.answer.<code>`, `skill.reject.<code>` (client.json), `Skill.Answer.<code>`, `Skill.Reject.<code>` (server.json); Skill-Namen `skill.<id>.name` / `.desc`, Zweige `skill.branch.<zweig>`.

## Fremdcode

`src/server/Packages/` enthält unveränderten Fremdcode (derzeit nur ProfileStore, D-0012). Lizenz, Stand und Prüfung: `design/licenses.md`. Ausgenommen von StyLua (`.styluaignore`), Selene (`selene.toml`, `exclude`) und Editor-Bereinigung (`.editorconfig`). `.gitignore` ignoriert `Packages/` nur im Wurzelordner (Wally).

## Tests

Lune ist von der Windows-Anwendungssteuerung blockiert (D-0006). Logik-Tests laufen deshalb in Roblox Studio.

### Aufbau
- `tests/` wird über Rojo zu `ServerScriptService.Tests` (nur Server, nicht für Clients sichtbar).
- Test-Datei: `tests/<Name>.spec.luau` → ModuleScript `<Name>.spec`. Es gibt eine Tabelle `{ [Testname]: () -> () }` zurück. Ein Test besteht, wenn die Funktion ohne Fehler endet.
- Zu testende Module werden wie im Spiel geladen: `require(ReplicatedStorage.Shared.<Modul>)`. Prüf-Hilfen: `require(script.Parent.Expect)`.
- Neue Tests: Datei `tests/<Name>.spec.luau` anlegen – der Runner findet sie automatisch (auch in Unterordnern).
- Server-Module testen: `require(ServerScriptService.Server.<Modul>)`. Dienste mit DataStore bekommen den Speicher übergeben; in Tests `tests/FakeDataStore.luau` (gleiche Schnittstelle wie `UpdateAsync`/`GetAsync`, mit `failNext` für Ausfälle und `interleave` für einen gleichzeitig schreibenden zweiten Server).

### Prüf-Hilfen: `ServerScriptService.Tests.Expect` (`tests/Expect.luau`)

```lua
Expect.truthy(value: any, label: string?): ()            -- nicht nil und nicht false
Expect.equal(actual: any, expected: any, label: string?): () -- actual == expected
Expect.isNil(value: any, label: string?): ()
Expect.contains(text: string?, part: string, label: string?): () -- wörtlicher Teilstring
Expect.deepEqual(actual: any, expected: any, label: string?): () -- Tabellen rekursiv gleich
Expect.near(actual: number, expected: number, tolerance: number, label: string?): () -- |actual - expected| <= tolerance (Gleitkomma)
```

Bei Fehlschlag wirft jede Hilfe einen Fehler mit `label`, erwartetem und tatsächlichem Wert; der Fehlerort ist die Zeile im Test. `assert(x, "…")` geht ebenfalls (auch zum Verfeinern von Typen).

### Runner: `ServerScriptService.Server.TestRunner` (`src/server/TestRunner.server.luau`)
- Läuft nur, wenn `RunService:IsStudio()` wahr ist (Run oder Play in Studio). Im veröffentlichten Spiel tut er nichts.
- Startet per `task.defer` nach den übrigen Startskripten; beeinflusst das Spiel nicht und blockiert den Welt-Aufbau nicht.
- Sucht alle ModuleScripts unter `ServerScriptService.Tests`, deren Name auf `.spec` endet (Reihenfolge nach Pfad, Tests nach Name sortiert), und ruft jeden Test einzeln mit `pcall` auf.
- Ausgabe im Output:
  - je fehlgeschlagenem Test: `warn` `[Tests] FEHLER <Spec> › <Testname>: <Meldung>`
  - Modul lädt nicht oder hat die falsche Form: `warn` `[Tests] FEHLER <Spec>: …` (zählt als ein Fehlschlag)
  - am Ende: `[Tests] X bestanden, Y fehlgeschlagen` – als `print`, wenn alles besteht, sonst als `warn`
- Tests mit Roblox-Diensten sind möglich, sollen aber nichts in `Workspace` verändern. Ein Test, der hängt (z. B. `task.wait` in einer Schleife), hält die Zusammenfassung auf.

# Architektur

> Verantwortlich: systems-programmer. Wird mit jedem Kernsystem ergänzt. Stand T-0016: Testwelt (T-0002) und gemeinsame Bausteine (Spielerprofil, Remotes, Item-Registry, Regionen-Raster, Places).

## Überblick

| Ort im Repo | Ziel in Studio (Rojo) | Inhalt |
|---|---|---|
| `src/shared/` | `ReplicatedStorage.Shared` | reine Module für Server und Client |
| `src/server/` | `ServerScriptService.Server` | Server-Skripte und Dienste |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Client-Skripte |
| `data/` | `ReplicatedStorage.Data` | Daten: `.json` → ModuleScript (Tabelle), `.txt` → StringValue |
| `tests/` | `ServerScriptService.Tests` | Test-Module (nur Server, für Clients unsichtbar) |

Grundsätze: Server ist Autorität. Logik ohne Roblox-Dienste liegt in reinen Modulen und wird in Studio mit dem TestRunner getestet (`tests/`, Abschnitt „Tests“). Werte für Balancing und Maße kommen aus `data/balance/`.

Remotes: zentrale Liste mit Prüfregeln, derzeit leer (Abschnitt „Remotes“). DataStores: `PlayerData` (über ProfileStore, Abschnitt „Spielerprofil“), `UniqueItems` (Abschnitt „Item-Registry“).

Startreihenfolge auf dem Server: `Bootstrap.server.luau` bestimmt die Place-Rolle, legt die Remotes an und startet PlayerData. `LevelBuilder.server.luau` baut die Testwelt, `TestRunner.server.luau` läuft nur in Studio.

| Modul | Ort | Rein (testbar) | Test |
|---|---|---|---|
| `ProfileMigrations` | `src/shared/` | ja | `ProfileMigrations.spec` |
| `RemoteValidator`, `RateLimiter`, `RemoteDefinitions` | `src/shared/` | ja | `RemoteValidator.spec`, `RateLimiter.spec` |
| `RegionGrid` | `src/shared/` | ja | `RegionGrid.spec` |
| `PlaceRules` | `src/shared/` | ja | `PlaceRules.spec` |
| `UniqueItemRules` | `src/server/` | ja | `UniqueItemRules.spec` |
| `UniqueItems` | `src/server/` | mit `FakeDataStore` | `UniqueItems.spec` |
| `PlayerData`, `ProfileTemplate`, `ServerText` | `src/server/` | nein (Playtest) | – |
| `RemoteGateway` | `src/server/` | nein (Prüfteile sind rein) | – |
| `Packages/ProfileStore` | `src/server/Packages/` | Fremdcode (D-0012) | – |

Geplante Weltarchitektur (noch nicht gebaut): `design/tech/feasibility.md`. Verbindliche Grundregeln daraus: DataStore ist die Wahrheit, MemoryStore nur schneller flüchtiger Zwischenspeicher, MessagingService nur Hinweis mit Polling-Fallback; jeder Besitz- und Zustandswechsel ist ein Vergleichen und Tauschen (`UpdateAsync`) auf genau einem Schlüssel; kein Server schreibt in das gesperrte Profil eines anderen Spielers (Postfach); 11 Places (ein Place je Thema plus Hub, D-0008). Weltzustand-Schlüssel (Themen-Tor, legendäre Klassen, Dörfer, Kontor, Presence): Abschnitte 1.7 und 5 der Studie. Geprüfte Roblox-Grenzwerte (Stand 2026-12-18): Tabelle L1–L32 dort.

## Level-Format und Aufbau

### Format (`data/levels/<name>.txt`)
- Eine Zeile = eine Rasterreihe (von oben nach unten), ein Zeichen = ein Feld (von links nach rechts). Zeilen dürfen unterschiedlich lang sein, fehlende Felder sind leer.
- Zeilenenden LF oder CRLF; eine UTF-8-BOM am Anfang wird ignoriert.
- Legende (verbindlich, siehe auch `design/levels/legend.md`):

| Zeichen | Bedeutung |
|---|---|
| ` ` (Leerzeichen) | nichts |
| `.` | Boden |
| `#` | Boden mit Wand in voller Höhe (`wallHeight`) |
| `P` | Boden mit Spielerstart (`SpawnLocation`), genau einmal pro Level |
| `1`, `2`, `3` | Boden mit Block, so viele Stufen hoch wie die Ziffer (`stepHeight` je Stufe) |

### Weltwerte (`data/balance/world.json`)

| Schlüssel | Bedeutung | Startwert |
|---|---|---|
| `cellSize` | Kantenlänge eines Feldes in Studs (X und Z) | 8 |
| `floorThickness` | Dicke der Bodenplatte in Studs | 1 |
| `wallHeight` | Höhe einer Wand über dem Boden in Studs | 12 |
| `stepHeight` | Höhe einer Block-Stufe in Studs | 3 |
| `mapGridSize` | Kartenraster: Felder je Seite einer Ebene (RegionGrid, durch 4 teilbar) | 64 |
| `regionCells` | Felder je Regionsseite (RegionGrid, teilt `mapGridSize`) | 16 |

Die vier Maße des LevelBuilders müssen Zahlen größer 0 sein, sonst bricht der Aufbau mit Fehlermeldung ab. `mapGridSize` und `regionCells` prüft `RegionGrid.new`.

### Parser: `ReplicatedStorage.Shared.LevelParser` (`src/shared/LevelParser.luau`)
Rein (kein `game`, keine Dienste), getestet in `tests/LevelParser.spec.luau`.

```lua
LevelParser.parse(text: string): (Level?, string?)
-- Erfolg: (level, nil); Fehler: (nil, Fehlermeldung mit Reihe und Spalte)

type Cell = { column: number, row: number, kind: CellKind, steps: number }
-- column/row 1-basiert; kind: "floor" | "wall" | "spawn" | "block"; steps 1–3 bei Blöcken, sonst 0
type Level = { cells: { Cell }, width: number, height: number, spawn: Cell }
-- cells ohne Leerzeichen; width/height = größte belegte Spalte/Reihe
```

Fehlerfälle: unbekanntes Zeichen (erstes gefundenes, mit Position), kein `P`, mehr als ein `P` (mit allen Positionen).

### Aufbau: `ServerScriptService.Server.LevelBuilder` (`src/server/LevelBuilder.server.luau`)
- Läuft einmal beim Serverstart. Liest `ReplicatedStorage.Data.levels.testwelt` (Levelname als Konstante `LEVEL_NAME` im Skript) und `ReplicatedStorage.Data.balance.world`.
- Erst alles prüfen und komplett in einem nicht eingehängten Ordner bauen, dann als `Workspace.Level` einhängen (ein vorhandener alter Ordner wird ersetzt). Bei jedem Fehler: rote Meldung `[LevelBuilder] … Die Welt wurde nicht gebaut.` im Output, keine halbe Welt.
- Koordinaten: Mitte des Rasters = Weltursprung (X/Z). Spalte nach rechts = +X, Reihe nach unten = +Z. Oberkante des Bodens bei Y = 0.
- Pro Feld eine verankerte Bodenplatte `cellSize × floorThickness × cellSize`. Beim `P` ist die Bodenplatte selbst die `SpawnLocation` (neutral).
- Wand: zusätzlicher Part `cellSize × wallHeight × cellSize` auf dem Boden. Block: Part `cellSize × (Stufen × stepHeight) × cellSize` auf dem Boden.
- Part-Namen: `Floor_<Spalte>_<Reihe>`, `Spawn_…`, `Wall_…`, `Block_…`.
- Farben/Materialien sind nur Unterscheidungshilfen für Tests, kein Art-Style.
- Steuerung der Figur: Roblox-Standard (keine eigene Steuerung).

### Grenzen und Ausbau
- Ein Part pro Feld und Aufbau: bei 24 × 24 Feldern höchstens etwa 1150 Parts – für Tests unkritisch. Für große, prozedurale Welten später Felder zu größeren Parts zusammenfassen oder Modelle aus einem Kit verwenden.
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
| `classes`, `skills` | Aufbau im Klassen- bzw. Skill-Ticket | 3.1 |
| `betreten` | `{ [siedlungId] = erstmals }` betretene Hauptstädte | 5.2 |
| `fog`, `fogFromMaps` | `{ ["<ebene>"] = buffer }` Bitfelder | 2.2 |
| `journal` | `{ [tradeId] = Zeitpunkt }` abgeschlossene Buchungen | 1.3 |
| `anwaerter` | `{ [klassenId] = erfuelltAm }` (v2) | 5.3 |
| `cooldowns` | `{ [aktion] = erlaubtAb }` (v2) | 2.7 |
| `legendary` | optional, Klassen-Id | 5.3 |
| `presenceDay` | optional, Tagesnummer UTC | 5.6 |

Formregeln (ProfileStore/DataStore): nur Zahlen, Texte, Wahrheitswerte, `buffer`, Tabellen; Listen ohne Lücken oder nur Text-Schlüssel, nie gemischt (Ebenen-Schlüssel deshalb als Text); kein `nan`/`inf` (L27); Texte gültiges UTF-8.

**Version und Migration:**
- Jeder Profildatensatz trägt `v`. Ist `v` kleiner als `CURRENT_VERSION`, laufen `migrations[v]`, `migrations[v + 1]` … nacheinander. Jede Migration ist eine reine Funktion `(profil) -> profil` in `src/shared/ProfileMigrations.luau`, setzt `v` genau um 1 höher und löscht nie ein Feld (nur fehlende Felder anlegen). Ist `v` **größer** als bekannt (älterer Server nach einem Update), fehlt oder ist ungültig, wird das Profil abgelehnt (siehe Ablauf 2).
- Ein fehlendes Feld gilt als leer, nicht als Fehler. Das migrierte Profil wird beim nächsten Speichern mit der neuen Version geschrieben, nicht beim Laden.
- Bis zum ersten Live-Start dürfen neue Felder einfach ins `ProfileTemplate` (Reconcile füllt sie). Danach gilt für jedes neue Feld: Version + 1, Migration, Test.

| Version | Neue Felder | Migration | Quelle |
|---|---|---|---|
| 1 | Grundprofil (Tabelle oben ohne `anwaerter`, `cooldowns`) | – | feasibility 1–5 |
| 2 | `anwaerter`, `cooldowns` | `v1 → v2`: fehlen → `{}`; `v = 2` | 5.3, 2.7 (T-0013 b, T-0014 a) |

Neue Profile entstehen direkt mit Version 2. Die Migration `v1 → v2` und ihr Test bleiben trotzdem erhalten.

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
| – | – | noch keine | – | – |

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

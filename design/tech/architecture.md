# Architektur

> Verantwortlich: systems-programmer. Wird mit jedem Kernsystem ergänzt. Noch kein Spielkonzept – bisher nur die Testwelt (T-0002).

## Überblick

| Ort im Repo | Ziel in Studio (Rojo) | Inhalt |
|---|---|---|
| `src/shared/` | `ReplicatedStorage.Shared` | reine Module für Server und Client |
| `src/server/` | `ServerScriptService.Server` | Server-Skripte und Dienste |
| `src/client/` | `StarterPlayer.StarterPlayerScripts.Client` | Client-Skripte |
| `data/` | `ReplicatedStorage.Data` | Daten: `.json` → ModuleScript (Tabelle), `.txt` → StringValue |
| `tests/` | `ServerScriptService.Tests` | Test-Module (nur Server, für Clients unsichtbar) |

Grundsätze: Server ist Autorität. Logik ohne Roblox-Dienste liegt in reinen Modulen und wird in Studio mit dem TestRunner getestet (`tests/`, Abschnitt „Tests“). Werte für Balancing und Maße kommen aus `data/balance/`.

Remotes: noch keine. DataStore: noch keiner.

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

Alle Werte müssen Zahlen größer 0 sein, sonst bricht der Aufbau mit Fehlermeldung ab.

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

## Tests

Lune ist von der Windows-Anwendungssteuerung blockiert (D-0006). Logik-Tests laufen deshalb in Roblox Studio.

### Aufbau
- `tests/` wird über Rojo zu `ServerScriptService.Tests` (nur Server, nicht für Clients sichtbar).
- Test-Datei: `tests/<Name>.spec.luau` → ModuleScript `<Name>.spec`. Es gibt eine Tabelle `{ [Testname]: () -> () }` zurück. Ein Test besteht, wenn die Funktion ohne Fehler endet.
- Zu testende Module werden wie im Spiel geladen: `require(ReplicatedStorage.Shared.<Modul>)`. Prüf-Hilfen: `require(script.Parent.Expect)`.
- Neue Tests: Datei `tests/<Name>.spec.luau` anlegen – der Runner findet sie automatisch (auch in Unterordnern).

### Prüf-Hilfen: `ServerScriptService.Tests.Expect` (`tests/Expect.luau`)

```lua
Expect.truthy(value: any, label: string?): ()            -- nicht nil und nicht false
Expect.equal(actual: any, expected: any, label: string?): () -- actual == expected
Expect.isNil(value: any, label: string?): ()
Expect.contains(text: string?, part: string, label: string?): () -- wörtlicher Teilstring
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

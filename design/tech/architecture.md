# Architektur

> Verantwortlich: systems-programmer. Wird mit jedem Kernsystem ergänzt. Stand T-0020: Testwelt (T-0002), gemeinsame Bausteine (Spielerprofil, Remotes, Item-Registry, Regionen-Raster, Places) Level-Pipeline mit Modular-Kit und Charakter-Regeln (T-0017). Ergänzt T-0053a: alle Ebenen eines Themas in einem Server.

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

Startreihenfolge auf dem Server: `Bootstrap.server.luau` bestimmt die Place-Rolle, legt die Remotes an und startet PlayerData. `LevelBuilder.server.luau` baut die Welt (ein Thema, eine Ebene oder die Testwelt), `TestRunner.server.luau` läuft nur in Studio. Die Reihenfolge der beiden Skripte ist offen: Beide holen den Bauplan aus `LayerWorld.plan()`; wer die gebauten Instanzen braucht, wartet mit `LayerWorld.awaitBuilt()`.

| Modul | Ort | Rein (testbar) | Test |
|---|---|---|---|
| `ProfileMigrations` | `src/shared/` | ja | `ProfileMigrations.spec` |
| `RemoteValidator`, `RateLimiter`, `RemoteDefinitions` | `src/shared/` | ja | `RemoteValidator.spec`, `RateLimiter.spec` |
| `LevelParser`, `KitMapping`, `CellMerge`, `LayerPlan` | `src/shared/` | ja | `LevelParser.spec`, `KitMapping.spec`, `CellMerge.spec`, `LayerPlan.spec` |
| `LayerSpace`, `LayerArrival`, `LayerActivity` | `src/shared/` | ja | `LayerSpace.spec`, `LayerArrival.spec`, `LayerActivity.spec` |
| `LayerWorld` | `src/server/` | nein (Regeln sind rein; Versetzen im Playtest) | – |
| `KitImporter`, `LevelLoader` | `src/server/` | Instanzen ohne Welt (Studio) | `KitImporter.spec`, `LevelLoader.spec` |
| `GateView` | `src/server/` | Instanzen ohne Welt (Studio) | `GateView.spec` |
| `RegionGrid` | `src/shared/` | ja | `RegionGrid.spec` |
| `PlaceRules` | `src/shared/` | ja | `PlaceRules.spec` |
| `UniqueItemRules` | `src/server/` | ja | `UniqueItemRules.spec` |
| `UniqueItems` | `src/server/` | mit `FakeDataStore` | `UniqueItems.spec` |
| `StatRules`, `Progression`, `RaceRules`, `ClassRules`, `DerivedStats`, `CharacterRules` | `src/shared/` | ja | `StatRules.spec`, `Progression.spec`, `RaceRules.spec`, `ClassRules.spec`, `DerivedStats.spec`, `CharacterRules.spec`, `CharacterRemotes.spec` |
| `CharacterService` | `src/server/` | nein (Regeln sind rein; Handler im Playtest) | – |
| `ClassCatalog`, `ClassState`, `ClassCombine`, `ClassTransfer`, `ClassSkillCast` | `src/shared/` | ja | `ClassCatalog.spec`, `ClassState.spec`, `ClassCombine.spec`, `ClassTransfer.spec`, `ClassSkills.spec` (Daten: `tests/ClassTestData.luau`) |
| `ClassService` | `src/server/` | nein (Regeln sind rein; Handler, Training und Hooks im Playtest) | – |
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
| `O` | Portal (nur Hauptstadt-Ebene) | eine zusammenhängende Gruppe |
| `T` | Themen-Tor (nur Boss-Ebene, hinter der Arena) | eine zusammenhängende Gruppe |
| `B` | Boss-Arena (nur Boss-Ebene) | ein zusammenhängender Bereich |
| `G` | Sammelstelle (T-0036), Linie aus `layerGather.json`, Stufe aus der Themenstufe | beliebig |

### Weltwerte (`data/balance/world.json`)

| Schlüssel | Bedeutung | Startwert |
|---|---|---|
| `cellSize` | Kantenlänge eines Feldes in Studs (X und Z) | 8 |
| `floorThickness` | Dicke von Wasserbett und Spielerstart in Studs; Böden sind `waterDepth` + `floorThickness` dick | 1 |
| `wallHeight` | Höhe einer Wand über dem Boden in Studs | 12 |
| `stepHeight` | Höhe einer Block-Stufe in Studs | 3 |
| `mapGridSize` | Kartenraster: Felder je Seite einer Ebene (RegionGrid, durch 4 teilbar) | 64 |
| `regionCells` | Felder je Regionsseite (RegionGrid, teilt `mapGridSize`) | 16 |
| `waterDepth` | Tiefe des Wasserbetts unter der Bodenoberkante | 3 |
| `waterSurfaceDrop` | Wasseroberfläche liegt so tief unter der Bodenoberkante (0 bis unter `waterDepth`) | 0.5 |
| `waterSheetThickness` | Dicke der Wasserfläche (T-0060) | 0.3 |
| `crownHeight` | Höhe der Figuren-Sperre über jeder Wandkrone, ab `wallHeight` (T-0060) | 48 |
| `treeColliderHeight` | Höhe der Stamm-Kollision; über `wallHeight` und über dem Start der Bodenhöhen-Strahlen (100) (T-0060) | 128 |
| `markerHeight` | Höhe der Markierungsplatten (`R`, `M`, `H`, `<`, `>`) | 0.4 |
| `markerFootprint` | Anteil der Feldkante, den eine Markierungsplatte belegt (über 0 bis 1) | 0.75 |
| `waystoneHeight` | Höhe des Wegstein-Platzhalters | 6 |
| `waystoneFootprint` | Anteil der Feldkante für den Wegstein (über 0 bis 1) | 0.5 |
| `gatherNodeHeight` | Höhe der Sammelstellen-Platzhalter (`G`, T-0036) | 3 |
| `gatherNodeFootprint` | Anteil der Feldkante für die Sammelstelle (über 0 bis 1) | 0.5 |
| `mergeMaxCells` | größte Kantenlänge (ganze Felder) eines zusammengefassten Parts (T-0024) | 16 |

`KitMapping.readConfig` prüft die Werte (Zahl, endlich, größer 0; `waterSurfaceDrop` von 0 bis unter `waterDepth`), sonst bricht der Aufbau mit Meldung ab. `mapGridSize` und `regionCells` prüft `RegionGrid.new`.

### Parser: `ReplicatedStorage.Shared.LevelParser` (`src/shared/LevelParser.luau`)
Rein (kein `game`, keine Dienste), getestet in `tests/LevelParser.spec.luau`.

```lua
LevelParser.parse(text: string): (Level?, string?)
-- Erfolg: (level, nil); Fehler: (nil, Fehlermeldung mit Reihe und Spalte)
LevelParser.checkRules(level: Level, layerKind: string): (boolean, string?)
-- layerKind: "normal" | "waystone" | "village" | "capital" | "boss"; Fehler: alle Verstöße in einer Meldung

type CellKind = "floor" | "wall" | "spawn" | "block" | "water" | "returnPoint" | "waystone"
	| "monsterSpawn" | "hort" | "exitDown" | "exitUp" | "portal" | "themeGate" | "bossArena" | "gatherNode"
type Cell = { column: number, row: number, kind: CellKind, steps: number }
-- column/row 1-basiert; steps 1–9 bei Blöcken, sonst 0
type Level = {
	cells: { Cell }, width: number, height: number, spawn: Cell,
	returnPoint: Cell?, waystone: Cell?,
	monsterSpawns: { Cell }, hortCells: { Cell }, exitsDown: { Cell }, exitsUp: { Cell },
	portals: { Cell }, themeGates: { Cell }, bossArenaCells: { Cell }, gatherNodes: { Cell },
}
LevelParser.isLayerKind(name: any): boolean
-- cells ohne Leerzeichen; width/height = größte belegte Spalte/Reihe
```

Fehlerfälle von `parse` (jeweils mit Reihe und Spalte): unbekanntes Zeichen (erstes gefundenes, mit Liste der erlaubten), kein `P`, mehr als ein `P`, mehr als ein `R` oder `W` (mit allen Positionen), `H`, `<`, `>`, `O`, `T` oder `B` in mehreren getrennten Gruppen (mit Anfangsfeld jeder Gruppe; zusammenhängend = Kantenberührung, nicht diagonal). `checkRules` prüft die Pflicht- und Verbotstabelle je Ebenentyp (`design/levels/legend.md`); der Ebenentyp kommt aus der Ebenenliste (nächster Abschnitt), `LevelLoader` ruft `checkRules` für jedes Level auf, das zu einer Ebene gehört.

### Ebenenliste (`data/world/layers.json`, T-0024)
Ebene -> Typ -> Level-Datei als Daten; rein geprüft von `ReplicatedStorage.Shared.LayerPlan`, geladen von `ServerScriptService.Server.LevelLoader`.

```json
{ "version": 1, "devLevel": "testwelt", "buildTheme": 1, "buildLayer": 0,
  "layers": [ { "layer": 1, "kind": "capital", "level": "lindenrast" } ] }
```
- `layers`: je Eintrag `layer` (ganze Zahl 1 bis Themen x 10), `kind` (`normal`, `waystone`, `village`, `capital`, `boss`), `level` (Dateiname in `data/levels/` ohne `.txt`; Buchstaben, Ziffern, `_`, `-`). Jede Ebene und jede Level-Datei höchstens einmal.
- Der Typ wird beim Laden gegen den Weltplan geprüft (`LayerPlan.expectedKind`): Stellung 1 im Thema = `capital`, letzte (10) = `boss`, 5 = `waystone`, Ebenen mit `type: "village"` in `settlements.json` = `village`, sonst `normal`. Ein falscher Typ bricht mit Meldung ab.
- **Was ein Server baut (`LayerPlan.selectWorld`, T-0053):** Ein Themen-Place (`places.json`, PlaceId) baut immer sein Thema. Entwicklung (Studio, PlaceId 0) und Hub wählen per Datenwert, in dieser Reihenfolge:

| `buildTheme` | `buildLayer` | Ergebnis |
|---|---|---|
| 1–10 | beliebig | alle 10 Ebenen dieses Themas nebeneinander (**Stand heute: 1, die Wälder**) |
| 0 (oder fehlt) | 1–100 | nur diese Ebene um den Ursprung, mit Ebenenregeln |
| 0 (oder fehlt) | 0 | `devLevel` ohne Ebenenregeln (**Testwelt**) |

  **Zurück zur Testwelt:** in `data/world/layers.json` `buildTheme` und `buildLayer` auf 0 setzen und „Play“ neu starten.
  Ein Thema muss vollständig in `layers` stehen, sonst wird nichts gebaut (Meldung nennt die fehlenden Ebenen).
- `LevelLoader.loadWorld({ layersRaw, settlementsRaw, placesRaw, levels }, placeTheme): (World?, string?)` liefert `mode` (`theme`, `layer`, `dev`), `theme` und je Ebene `levelName`, `layer`, `kind`, `level`; oder die Fehlermeldung (Ebenenliste, fehlende Datei, Parserfehler, Regelverstoß). Ein fehlerhaftes Level verwirft alle.
- Eine Ebene eintragen (level-designer): `.txt` nach `data/levels/`, Zeile in `layers`, zum Ansehen `buildTheme` 0 und `buildLayer` auf die Nummer setzen; die Studio-Tests (`LayerPlan.spec`, `LevelLoader.spec`) prüfen die echten Daten.

### Aufbau: `ServerScriptService.Server.LevelBuilder` (`src/server/LevelBuilder.server.luau`)
- Läuft einmal beim Serverstart. Was gebaut wird, bestimmt `LayerWorld.plan()` (siehe Ebenenliste und „Ebenen im selben Server“).
- Erst alles prüfen und komplett in nicht eingehängten Ordnern bauen, dann in einem Schritt als `Workspace.Level` und `Workspace.GatherNodes` einhängen (vorhandene alte Ordner werden ersetzt), je Ebene ein Unterordner `Layer_NN`. Bei jedem Fehler: rote Meldung `[LevelBuilder] … Die Welt wurde nicht gebaut.` im Output, keine halbe Welt. Nach `buildSliceSeconds` Rechenzeit gibt der Aufbau einen Frame ab.
- Koordinaten: Mitte des Rasters = Versatz der Ebene (X/Z; bei nur einer Ebene der Weltursprung). Spalte nach rechts = +X, Reihe nach unten = +Z. Oberkante des Bodens bei Y = 0.
- Die Bauteile je Feld bestimmt `KitMapping`, gebaut werden sie vom `KitImporter` (nächster Abschnitt). Der Importer fasst Platzhalter zusammen (`{ merge = true }`). Der Output meldet je Ebene `Level "…" (Ebene n, Typ t) gebaut: B x H Felder, N Bauteile (K aus dem Kit, P Platzhalter, G durch Zusammenfassen gespart), S Sammelstellen.` und am Ende `Welt steht (…): E Ebenen, N Bauteile, I Instanzen, T s Bauzeit über F Frames.`
- Steuerung der Figur: Roblox-Standard (keine eigene Steuerung).
- Danach je Ebene die Wald-Dekoration (Abschnitt „Wald-Dekoration“).

### Modular-Kit (T-0020)
**Zuordnung (`ReplicatedStorage.Shared.KitMapping`, rein):** `KitMapping.piecesFor(cell, config)` liefert je Feld die Bauteile von unten nach oben als `Piece`: `kitName` (Name im Kit), `partName` (Name der Instanz, z. B. `Wall_3_4`), `role` (`floor`, `structure`, `water`, `marker`, `spawn`), `style` (Platzhalter-Aussehen), `tag` (CollectionService-Tag, nur Markierungen), `bottom` (Y der Unterkante, Bodenoberkante = 0), `height`, `footprint` (Anteil der Feldkante), `namePrefix` (Namensanfang), `mergeable` (darf mit Nachbarfeldern zusammengefasst werden), `grouped` (ein Kit-Modell je zusammenhängender Gruppe: Portal, Themen-Tor), `barrier` (Sperre über die Gruppe: Themen-Tor), `sparse` (Kit-Modell nur auf einem Teil der Felder: Hort). `grouped` sind auch die Ausgänge `ExitDown`/`ExitUp` (T-0052). `KitMapping.mergeKey(piece)` ist der Schlüssel fürs Zusammenfassen (Bauteil, Stil, Höhenlage, Größe). `KitMapping.kitNames()` liefert alle 24 Bauteil-Namen sortiert (Bestellliste für den 3d-artist): `Floor`, `Wall`, `Block1` bis `Block9`, `PlayerSpawn`, `Water`, `WaterBed`, `ReturnPoint`, `Waystone`, `MonsterSpawn`, `Hort`, `ExitDown`, `ExitUp`, `Portal`, `ThemeGate`, `BossArena`, `GatherNode`. Zeichen-zu-Bauteil-Tabelle: `design/levels/legend.md`.

**Bauen (`ServerScriptService.Server.KitImporter`):** `KitImporter.build(level, config, roots, folderName, options?): (Folder, Stats)` (`options = { merge = true, origin = Vector3 }`: `merge` schaltet das Zusammenfassen ein, Standard aus; `origin` verschiebt die Ebene in X/Z; der LevelBuilder setzt beides) baut in einen nicht eingehängten Ordner. `KitImporter.defaultRoots()` = `ReplicatedStorage.Kit` (falls vorhanden, Vorrang), dann `ReplicatedStorage` selbst. `KitImporter.findKitModel(roots, kitName)` nimmt je Wurzel das erste Kind mit dem Namen, das ein `Model` oder `BasePart` ist (Ordner, Skripte usw. zählen nicht). Gibt es ein Modell, wird es geklont, auf `Anchored = true` gesetzt und platziert; sonst entsteht ein Platzhalter-`Part` mit der Größe des Bauteils (Farben nur zur Unterscheidung, Signalfarben aus `design/art-style.md` Abschnitt 6 für Markierungen). `Stats` zählt `parts`, `fromKit`, `placeholders`, `barriers` (unsichtbare Sperren), `markers` (unsichtbare Hort-Markierungen), `mergedAway` (durch Zusammenfassen gesparte Instanzen) und je Bauteil-Name `kitNamesUsed` bzw. `placeholderNames`.

**Zusammenfassen (T-0024, `ReplicatedStorage.Shared.CellMerge`, rein):** Mit `merge = true` werden Platzhalter benachbarter Felder mit gleichem `mergeKey` zu einem Part. Zusammenfassbar sind `Floor`, `WaterBed`, `Water`, `Wall`, `Block1` bis `Block9` und `BossArena`; Markierungen (`R`, `W`, `M`, `H`, `<`, `>`, `O`, `T`, `G`) und der Spielerstart bleiben je Feld ein Part (Spielcode findet sie über Tags; Ausnahme Kit-Modelle für `O`, `T`, `<`, `>`, siehe Gruppen-Bauteile). `CellMerge.merge(items, maxSpan)` ist ein Greedy-Verfahren (Lesereihenfolge, erst nach rechts, dann nach unten) mit höchstens `mergeMaxCells` Feldern je Kante; jedes Feld liegt in genau einem Rechteck, die Reihenfolge ist fest. Namen: ein Feld behält `Name_Spalte_Reihe`, ein größeres Rechteck heißt `Name_Spalte_Reihe_BreitexTiefe` (linke obere Ecke, z. B. `Floor_1_3_2x3`). Liegt für einen Bauteil-Namen ein Kit-Modell vor, bleibt dieses Bauteil je Feld einzeln (Kit-Modelle werden nicht zusammengefasst). `BossArena` ist ein Bereich: ein Part je Rechteck mit Tag `BossArena`, ohne Rand und ohne Kollision (Spielcode prüft damit „Spieler in der Arena“).

**Gruppen-Bauteile und Tor-Sperre (T-0050):** `LevelParser.groups(cells): { { Cell } }` zerlegt Felder in über Kanten zusammenhängende Gruppen. Für `grouped`-Bauteile mit Kit-Modell setzt der Importer je Gruppe ein Modell (`Portal_<Spalte>_<Reihe>_<Breite>x<Tiefe>` des umschließenden Rechtecks) in dessen Mitte:
- `KitMapping.groupLayout(cells, spawn): GroupLayout` (rein): Rechteck, `frontCells` (Felder entlang der Vorderseite) und `yawDegrees`. Das Modell steht quer zur längeren Seite, bei Quadraten quer zur Richtung, in der der Spielerstart weiter weg liegt; die Vorderseite (-Z im Modell) zeigt zum Spielerstart.
- `KitMapping.groupScale(model, frontCells, cellSize, modelWidth): number` (rein): `min(frontCells * cellSize * widthFill / modelWidth, maxScale)`, auf alle Achsen (`Model:ScaleTo`). `widthFill` und `maxScale` stehen je Bauteil in `data/balance/world.json` (`groupModels`), `KitMapping.readConfig` prüft sie.
- Ohne Kit-Modell bleiben Platzhalter je Feld.

Am Themen-Tor (`barrier`) entsteht mit und ohne Kit-Modell eine unsichtbare Sperre über genau die Gruppenfelder (`CellMerge`, bei einem Rechteck ein Part `ThemeGateBarrier_...`), `gateBarrierHeight` hoch, `CanCollide = true`, `CanQuery = false`, Tag `ThemeGate`, Attribut `KitMapping.BARRIER_ATTRIBUTE` (`GateBarrier`). `BossService` schaltet an allen `BasePart` mit Tag `ThemeGate` `CanCollide` und `GateState`; Aussehen (Farbe, Durchsicht) ändert er an der Sperre nicht. Teile des Tor-Modells haben `CanCollide = false` und `CanQuery = false`, sonst bliebe das offene Tor versperrt. Das Modell trägt selbst den Tag und das Attribut `KitMapping.GATE_MODEL_ATTRIBUTE` (`GateModel`).

**Aussehen des Tors (T-0052, `ServerScriptService.Server.GateView`):** `GateView.apply(instance, state, look)` wird von `BossService` für jede Instanz mit Tag `ThemeGate` (Model oder Part) aufgerufen. Am Kit-Modell (`GateModel`) werden bei offenem Tor die Teile `ThemeGate_DoorL`, `ThemeGate_DoorR`, `ThemeGate_Glow` ausgeblendet (`Transparency` 1) und bei geschlossenem wiederhergestellt; Farbe und Kollision bleiben, ein Modell ohne diese Teile bleibt unverändert. Sperre: nur `CanCollide`. Platzhalter-Platte: `CanCollide`, Durchsicht, Farbe. Alle bekommen `GateState`. Test: `GateView.spec`.

**Ausgänge (T-0052):** `groupModels.ExitDown`/`ExitUp` mit `maxScale` 1,25 (6 Studs ergeben 7,5, unter `cellSize` 8). `frontAwayFromSpawn` (optional) dreht ein Gruppen-Modell um 180 Grad; bei `ExitDown` gesetzt, weil sein Pfeil zur Vorderseite zeigt, der von `ExitUp` nach hinten (in Studio geprüft, 2026-12-22). Kein Spielcode sucht die Ausgangs-Instanzen: Die Auslösebereiche kommen aus dem Level (T-0053, Abschnitt „Ausgänge, Rand und Hinweise“).

**Hort-Nester (T-0052):** `KitMapping.spreadCells(cells, every)` (rein) wählt je Gruppe `ceil(Felder / every)` Felder: zuerst das nächst der Mitte, dann jeweils das am weitesten von allen gewählten entfernte, bei Gleichstand in Lesereihenfolge. `every` = `hortNestEveryCells` in `data/balance/world.json`. Nur mit Kit-Modell; ohne Modell bleibt je Feld eine Platzhalter-Platte. Felder ohne Nest: unsichtbarer Part (`CanCollide`, `CanQuery`, `CanTouch` aus) mit Name `Hort_<Spalte>_<Reihe>` und Tag `Hort`.

**Regeln für Kit-Modelle (Auftrag an den 3d-artist):**
- Name = Bauteil-Name aus der Liste, Typ `Model` (Pivot/`PrimaryPart` in der Mitte der Unterkante) oder `MeshPart`/`Part` (Unterkante wird auf `bottom` gesetzt). Der Importer skaliert nur die Gruppen-Bauteile `Portal` und `ThemeGate` (Vorderseite nach -Z, Breite entlang X); alle anderen Maße wie der Platzhalter (Feld 8 × 8 Studs, `Wall` 12 hoch, `BlockN` N × 3 hoch, `Floor` 4 dick, `Water` 0,3 hoch, Markierungen siehe `world.json`).
- `Floor` und `WaterBed` liegen mit der Oberkante bei Y = 0 bzw. -`waterDepth`; beide enden unten auf gleicher Höhe (-`waterDepth` - `floorThickness`). Die Seiten der Böden sind so die Wände der Wasserbecken (T-0060).
- Der Importer verankert alles. Kollision der Modelle bestimmt der Artist (Dekoration ohne Kollision, `design/art-style.md` Abschnitt 2).
- `PlayerSpawn` ist nur Dekoration: Die Spiellogik bleibt eine unsichtbare `SpawnLocation` (neutral) mit der Größe des Platzhalters.
- Markierungen (`ReturnPoint`, `Waystone`, `MonsterSpawn`, `Hort`, `ExitDown`, `ExitUp`) bekommen den gleichnamigen CollectionService-Tag auf die Wurzel-Instanz; Spielcode sucht sie mit `CollectionService:GetTagged`. Hort-Felder tragen den Tag je Feld.
- Kit-Ablage (T-0024): Rojo bildet `assets/kit/` auf `ReplicatedStorage.Kit` ab (`default.project.json`); der Ordner ist bis zum ersten Modell leer (`.gitkeep`) und baut trotzdem. Anleitung für den Menschen: Modell in Studio importieren (3D-Importer), den Namen auf den Bauteil-Namen setzen (`Wall`, `Block3` ...), Pivot an die Unterkante (Model: `PrimaryPart`), im Explorer Rechtsklick › „Als Datei speichern“ (Save to File) › Format `.rbxm`, als `assets/kit/<Bauteil-Name>.rbxm` im Projekt ablegen (Dateiname = Instanzname, eine Datei je Bauteil; mehrere Bauteile in einer Datei ergeben ein Model mit Kindern, das der Importer nicht aufteilt). Rojo-Sync zeigt es unter `ReplicatedStorage.Kit`, der LevelBuilder nimmt es beim nächsten Start statt des Platzhalters. Binärdateien laufen über Git LFS.

### Sammelstellen (T-0036 Teil a)
Zeichen `G` (`gatherNode`, Bauteil `GatherNode`, Tag `GatherNode`, je Feld ein Part). Zuordnung zu Linie und Stufe in zwei Schritten:
- **Rein, `ReplicatedStorage.Shared.GatherRules`** (nicht zu verwechseln mit `GatherActionRules`, den Sammel-Regeln des GatherService): `GatherRules.load(raw, materialsRaw)` prüft `data/world/layerGather.json` (Zonen mit `c0`, `r0`, `c1`, `r1`, `line`; `layers` je Ebenennummer, `dev` je Levelname mit fester `tier`; Linien und Stufenbereich aus `materials.json`). `tierForLayer(config, placeTable, layer)` = Themenstufe (`PlaceRules.themeOfLevel`), `zonesFor(config, placeTable, layer?, levelName)` wählt Zonen und Stufe (Ebene oder Entwicklungs-Level, fehlender Eintrag = keine Zonen), `lineFor(zones, column, row)` = Linie der kleinsten Zone, `assign(cells, zones, tier)` = (zugeordnete Felder mit `line`/`tier`, Felder ohne Zone).
- **Server, `ServerScriptService.Server.GatherNodeBuilder`:** `build(levelFolder, level, layer?, levelName, { gatherRaw, materialsRaw, placesRaw }): (Result?, string?)` nimmt die vom KitImporter gebauten `GatherNode_<Spalte>_<Reihe>`-Instanzen aus dem Level-Ordner, setzt die Attribute `Line` (string) und `Tier` (number) und legt sie in einen neuen Ordner `GatherNodes`; Felder ohne Zone werden entfernt und im Ergebnis (`unassigned`) gemeldet. Der LevelBuilder hängt `Workspace.GatherNodes` zusammen mit `Workspace.Level` ein (der Ordner existiert immer, ein Fehler bricht den ganzen Aufbau ab).
- **Vertrag mit dem GatherService:** Die Sammelstellen (Kinder von `Workspace.GatherNodes.Layer_NN`) sind Part (Platzhalter) oder Model (Kit-Modell) mit den Attributen `Line` und `Tier` an der Wurzel-Instanz; Lage über `Position` bzw. `GetPivot()`. Sonst nichts lesen.
- Tests: `GatherRules.spec`, `GatherNodeBuilder.spec`, dazu Fälle in `LevelParser.spec`, `KitMapping.spec`, `KitImporter.spec`.

### Grenzen und Ausbau
- Instanzbudget (`design/art-style.md` Abschnitt 8: Ziel 5000, Grenze 8000): Einzeln gebaut kostet ein Feld bis zu zwei Instanzen (Boden plus Aufbau, Wasser: Bett plus Fläche); eine volle 64 × 64-Ebene käme auf rund 5000. Mit Zusammenfassen kosten Böden nur wenige Parts (je höchstens 16 × 16 Felder). Schlechtester Fall ohne Wasser: ein Part je Feld mit Aufbau plus wenige Böden, also unter 4200; jedes Wasserfeld kostet bis zu zwei Instanzen, wenn es nicht an Nachbarwasser grenzt. Gemessen (Python-Nachbau, gleiches Verfahren): `data/levels/probeebene.txt` (64 × 64, Wald mit 10 % Bäumen, Teichen, Hügeln, Hort) 4991 Instanzen einzeln, 402 zusammengefasst. Die Studio-Tests `KitImporter.spec` prüfen die Grenze (unter 5000) für diese Ebene und eine Zufallsebene.
- Mit **Kit-Modellen** zählt wieder jedes Feld einzeln (Modelle werden nicht zusammengefasst): Der 3d-artist liefert für große Flächen bei Bedarf Mehrfeld-Module (z. B. `Floor` über mehrere Felder ist heute nicht vorgesehen) oder der Importer bekommt eine Regel dafür. Bis dahin: Bauteile, die als Kit-Modell vorliegen, auf wenige Typen beschränken (Wand, Block) und `Floor` als Platzhalter lassen, oder Modelle erst nach Messung im Playtest einführen. Offener Punkt, Messung durch den Menschen.
- Das Level wird nur beim Serverstart gebaut, nicht bei Rojo-Live-Sync neu.

## Wald-Dekoration (T-0051b)

Macht aus den grauen Platzhaltern einen Wald (D-0035). Kollision an Bäumen und Büschen, Tritte und Ufer: D-0037, Abschnitt „Kollision und Sperren“ unten. Drei Teile:

| Teil | Ort | Aufgabe |
|---|---|---|
| `DecorRules` (rein) | `src/shared/` | Plan je Level: Aussehen je Feld, Platz jeder Requisite, Dächer |
| `ForestDecorator` | `src/server/` | Stile als `KitImporter.Surface`, Klonen der Requisiten, Dächer |
| `layerDecor.json` | `data/world/` | alle Werte: Grenzen, Maßstäbe, Stile, Wandarten, je Level Farben, Baumarten, Dichten, Zonen |

**Schnittstellen**
- `DecorRules.readConfig(raw): (Config?, string?)`; `DecorRules.plan(level, config, context): Plan?` mit `context = { layer, levelName, cellSize, wallHeight, stepHeight, waterSurfaceDrop, treeColliderHeight, mergeMaxCells, arrivalDistanceCells, reserved, available }`; `nil`, wenn das Level keinen Eintrag hat (Testwelt) oder kein einziges Modell vorhanden ist. `DecorRules.styleFor(plan, cell, kitName): string?`, `DecorRules.hash(layer, column, row, salt): number`.
- `ForestDecorator.props(folder?)` (Standard `ReplicatedStorage.Kit.props`), `.available`, `.surfaces(config)`, `.surfaceFunction(plan, surfaces)`, `.build(plan, props, surfaces, origin, pause?): Folder` (Name `Decor`, der LevelBuilder hängt ihn in `Layer_NN`).
- `KitImporter.BuildOptions.surfaces(cell, piece): Surface?` (`key`, `color`, `material`, `transparency`) gilt nur für Platzhalter. Zusammengefasst wird nur gleiches Aussehen; `Stats.surfaceSplits` zählt die zusätzlichen Parts.

**Deterministisch:** Jede Wahl kommt aus `hash(Ebene, Spalte, Reihe, Zweck)`. Kein Zufall zur Laufzeit.

**Wandfelder `#`:** zuerst die erste passende Zone der Ebene (`house`, `palisade`, `rock`, `roots`, `tent`, `tree`; Rechteck `c0/r0/c1/r1` oder Kreis `column/row/radius`, 1-basiert), sonst am Kartenrand `border`, sonst Gruppen bis `treeGroupMaxCells` Felder als Bäume, größere als Fläche `wall` (`forest`, `forestLight`, `forestDark`, `rock`, `hedge`, `canopy`). Baumfeld: Die Wand entfällt, dort steht ein Baum mit Stamm-Kollision, auf der begehbaren Seite daneben ein Busch (`underbrushShare`). Ohne Baum-Modell, über dem Budget oder in einer trennenden Gruppe bleibt das Feld eine sichtbare Wand. Flächen bekommen Farbe und Material, Bäume oder Büsche obenauf (nur bis `topReachCells` Felder vom begehbaren Feld), Moos- und Randstreifen (je Kantenstück bis `maxRunCells` Felder, nur `Size.X` gestreckt). Haus-Zonen bekommen ein Satteldach aus zwei `WedgePart`. Ändert sich ein Level (`make_waldebenen.py`), sind die Zonen mitzupflegen.

**Boss-Arena:** In dekorierten Ebenen sind die Platzhalter `BossArena_*` unsichtbar (`Transparency` 1); Größe, Lage, Kollision, Abfragen und Tag bleiben, `BossService` findet sie wie vorher. Der Boden darunter bekommt den Stil `arenaFloor` der Ebene (Erdton, weder Rot noch Violett, damit die Angriffswarnungen klar bleiben). Ohne Dekorationsplan (Testwelt, keine Modelle) bleibt die Markierung sichtbar.

**Bodendeko:** nur auf Feldern `.`, höchstens eine Requisite je Feld, nicht in `clear`-Zonen und nicht im Umkreis `keepOutCells` (Quadrat) um `P R W M H G < > O T B`, die Ankunftsfelder (`LayerArrival`) und Händler/Werkbänke. `free` = überall, `edge` = an einer Wand, `big` = an einer Wand und nur, wo in beiden Achsen mindestens drei freie Felder am Stück liegen.

**Requisiten ohne Kollision:** Alle Requisiten, Dächer und Platten haben `CanCollide`, `CanQuery`, `CanTouch` aus (die Modelle selbst bringen bei Bäumen, Steinen, Stumpf und Stamm Kollision mit, sie wird abgeschaltet). Sichtbare Wände, Blöcke, Böden und Wasser behalten Größe, Lage, Kollision und Abfragen.

### Kollision und Sperren (T-0060, D-0037)

| Körper | Wo | Hält auf | Ordner |
|---|---|---|---|
| Stamm (Zylinder, `treeColliderHeight` hoch) | Baumfeld, an Versatz und Maßstab des Baums | Figuren, Gegner, Sichtlinien, Skill-Strahlen | `Level.Layer_NN.Trunks` |
| Buschkern (Zylinder, rund 2,7 Studs hoch) | `Bush1`/`Bush2` am Boden und als Unterholz | nur Figuren | `LayerEdges.Bushes_NN` |
| Wandkrone (Quader, `crownHeight` hoch, zusammengefasst) | über jeder Wand, ab `wallHeight` | nur Figuren | `LayerEdges.Crowns_NN` |

- **Baumregel (`DecorRules.openTrees`, rein):** Bäume, die sich über Kante oder Ecke berühren, bilden eine Gruppe. Hängen die begehbaren Felder direkt um die Gruppe untereinander zusammen (Blöcke ab zwei Stufen zählen nicht als Weg), sperren nur die Stämme: Man kam ohnehin außen herum. Sonst trennt die Gruppe zwei Seiten und wird zur sichtbaren Wandfläche `wall`. Unsichtbare Wände gibt es dadurch nicht mehr. In den heutigen Ebenen betrifft das ein einziges Feld (Ebene 8, Spalte 63, Reihe 26).
- **Maße:** `props.<Name>.collider` in `layerDecor.json` (`diameter`, bei Büschen `height`, bei Maßstab 1). Nur wer den Eintrag hat, bekommt einen festen Kern; Pflicht für alle Einträge unter `trees` und `bushes`.
- **Büsche** am Boden stehen nur an einer Wand mit freiem Feld gegenüber (kein ein Feld breiter Gang wird enger), nie neben einem Block (keine Kletterhilfe) und wie jede Bodendeko nicht im Umkreis `keepOutCells`. Gegner und Strahlen übersehen sie; die Wegsuche kann sie trotzdem als Hindernis werten und geht dann außen herum.
- **Wandkronen (`Shared.CrownRules.boxes`, `EdgeWalls.buildCrowns`):** auch ohne Dekoration (Testwelt). Sie beginnen auf der Wand, liegen also nie über Boden oder Blöcken und stören keine Bodenwege. Gruppe `LayerEdge` wie die Randwände: Kamera, Mausziel und Raycasts übersehen sie. `EdgeWalls.distance` misst jetzt auch bis zur nächsten Wandkrone, Sprung-Skills aus der Luft enden davor.
- **`groundHeight`** beginnt 100 Studs über dem Boden, also in einem Stamm; Strahlen übersehen Teile, in denen sie beginnen, und treffen den Boden. Deshalb `treeColliderHeight` nicht unter 100 setzen.
- **Tritte (`plan.slabs`, `blockTop`):** helle Platte auf jedem Block; hell obenauf heißt begehbar. Stil je Ebene.
- **Wasser:** dünne Fläche aus `SmoothPlastic` in Blau bis Grün plus heller Uferstreifen (`shore`) an jeder Kante. Kein Terrain-Wasser (Gründe in D-0037).
- **Prüfung:** `.venv/Scripts/python tools/level/check_colliders.py` (Nachbau im 1-Stud-Raster: gleiche erreichbare Felder wie im Feldraster, Pflichtziele, Tor, Kletterhöhe, Instanzen; `--map <Ebene>` zeigt die Baumfelder). Wer `openTrees`, Busch- oder Baumplätze ändert, zieht das Skript nach. Tests: `DecorRules.spec`, `CrownRules.spec`, `ForestDecorator.spec`, `EdgeWalls.spec`, `KitMapping.spec`.

**Budget** je Ebene (`limits.maxInstancesPerLayer` 1400, Vorgabe 1500 samt Aufteilung), Rangfolge: Platten, Baumfelder, Dächer, Bodendeko (höchstens `maxFloorDecor`), Bäume auf Flächen, Unterholz, Streifen; knapp wird gleichmäßig ausgedünnt. Stämme, Buschkerne und Wandkronen zählen nicht zum Deko-Budget. Obergrenzen aus `check_colliders.py` (2026-12-23), alle Instanzen der Ebenen 1 bis 10: 1737, 3294, 2064, 644, 1255, 3524, 2015, 1961, 587, 1840; Welt zusammen höchstens rund 18 900 (Grenze 20 000). Der LevelBuilder meldet je Ebene `Deko Ebene n: … zusätzliche Instanzen (…)`.

**Fehlerfall:** Ungültige `layerDecor.json` oder unbekanntes Material: Warnung, die Welt wird ohne Dekoration gebaut.

## Gegner-Modelle und Animationen (T-0051d)

Der Server rechnet weiter mit dem Wurzelteil (`HumanoidRootPart`, Größe aus `combat.json`): Bewegung, Reichweite, Treffer, Zielwahl. Mit Kit-Modell ist es unsichtbar, und **jeder Client** stellt das Modell darauf (D-0036).

| Teil | Ort | Aufgabe |
|---|---|---|
| `monsterVisuals.json` | `data/world/` | je Gegner-Kennung `model`, `scale`, `clips` (`id`, `lengthSeconds`, `hitSeconds`, `studsPerSecond`); `settings` (Sichtweiten, Tempogrenzen, Haltezeit der Leiche, Aura) |
| `MonsterVisualRules` (rein) | `src/shared/` | `load`, `detail`, `baseClip`, `walkRate`, `attackPlan`, `anticipate`, `atTick`, `yawFor`, `turn`, `corpseSeconds` |
| `MonsterView` | `src/server/` | `attach`, `announce`, `announceCast`, `anticipateStrike`, `strike`, `cancelAttack`, `setTarget`, `toCorpse`; Zustand in `Monster.view` |
| `MonsterViews` / `MonsterVisuals.client` | `src/client/` | Klon aus `Kit.enemies` in `Workspace.MonsterVisuals`, Lage je Bild (`BulkMoveTo`), Spuren, Aura |

**Attribute am Gegner-Modell (Server → Client):** `Visual`, `VisualScale`, `HeadOffset` (Kopf über der Mitte des Wurzelteils), `AttackHitAt` (Serverzeit des Schadens, `GetServerTimeNow`), `Target` (UserId), `Hidden` (Hinterhalt), `Died` (Leiche); dazu wie bisher `Phase`, `Elite`, `Boss`.

- **Fehlende Daten:** Ohne Eintrag oder Kit-Modell bleibt der Platzhalter (Test-Puppen). Ohne `id` bleibt der Clip aus; der Server warnt einmal beim Start. Neue IDs nur in `monsterVisuals.json` nachtragen.
- **Trefferzeit:** Vorwarnung mit Tempo `hitSeconds / Vorwarnzeit` (begrenzt; ist sie zu lang, beginnt der Clip später). Fähigkeiten wirken im KI-Takt (0,25 s), deshalb zählt der erste Takt nach Ablauf. Der Basisschlag hat keine Vorwarnung: Er wird aus der laufenden Pause vorhergesagt. Nur der erste Schlag eines Kampfes beginnt direkt am Treffer. Der Schaden selbst ändert sich nicht.
- **Blickrichtung:** Vorderseite +Z (D-0031) in Laufrichtung, im Stand zum `Target`. Nur Darstellung.
- **Tod:** Der Gegner ist für alle Regeln sofort weg (`onDied`, Erfahrung, Respawn wie bisher). Das Server-Modell bleibt ohne `CombatId`, Kollision und Abfragen für Clip-Länge plus `corpseHoldSeconds` stehen; ohne Sterbe-Clip verschwindet es sofort.
- **Kosten:** 1 Server-Part je Gegner wie bisher; je Client 1 MeshPart, höchstens 4 geladene Spuren (Boss 5), erst bei Bedarf. Modell bis 450 Studs, Animation bis 120 Studs (`art-style.md`). Schlafende Ebenen haben keine Gegner, also auch keine Modelle.
- **Mausziel:** Das Client-Modell trägt `CombatId` und ist auf dem Client abfragbar; Reichweite und Sichtlinie prüft weiter der Server.

## Ebenen im selben Server (T-0053)

Ein Place je Thema: alle 10 Ebenen laufen im selben Server, jede um einen eigenen Versatz verschoben. Entscheidung: D-0033.

### Raster und reine Funktionen
`data/balance/world.json`: `layerSpacingStuds` 1536 (Abstand der Ebenen-Mitten; Lücke 1024 Studs zwischen 512 Studs großen Ebenen), `layerGridColumns` 4, `arrivalDistanceCells` 3, `buildSliceSeconds` 0.03. Die 10 Ebenen liegen in 4 Spalten × 3 Reihen um den Ursprung (Ebene 1–4, 5–8, 9–10); größte Koordinate 2560 Studs, die Gleitkomma-Genauigkeit reicht dort bei weitem.

```lua
-- Shared.LayerSpace (rein)
LayerSpace.layerAt(space, position: Vector3): number?   -- Position -> Ebene; nil zwischen den Ebenen; Höhe zählt nicht
LayerSpace.offsetOf(space, layer: number): Vector3?     -- Ebene -> Versatz (X/Z)
LayerSpace.single(layer) / LayerSpace.grid(layers, config) / LayerSpace.readConfig(world)
-- Shared.LayerArrival (rein)
LayerArrival.find(level, destination, minCells): ({ column, row, lookColumn, lookRow }?, string?)
-- Shared.LayerActivity (rein)
LayerActivity.update(state, occupied, now, idleSeconds): (wake: { number }, sleep: { number })
```
Bei nur einer Ebene (Einzelebene, Testwelt) liegt sie im Ursprung und gilt für jede Position. Wer das Regionen-Raster (`RegionGrid`, rechnet um den Ursprung) nutzt, zieht vorher den Versatz ab.

### Server: `ServerScriptService.Server.LayerWorld` (ersetzt `WorldLayer`)
```lua
LayerWorld.plan(): (Plan?, string?)          -- mode, theme, order, layers[n] = { layer, entryLayer?, levelName, kind?, level, offset }, startLayer
LayerWorld.layers(): { number }              -- LayerWorld.startLayer(), LayerWorld.isDevelopment()
LayerWorld.folderOf(layer): Folder?          -- Workspace.Level.Layer_NN (nach dem Aufbau)
LayerWorld.folderName(layer): string
LayerWorld.offsetOf(layer): Vector3?         -- LayerWorld.layerAt(position): number?
LayerWorld.cellPosition(layer, column, row): Vector3?   -- Feldmitte auf Bodenhöhe
LayerWorld.arrival(layer, destination): (CFrame?, string?)
LayerWorld.layerOfPlayer(player): number     -- Serverwahrheit; LayerWorld.occupied(): { [Ebene] = true }
LayerWorld.onLayerChanged(listener(player, layer, previous))   -- listener darf nicht yielden
LayerWorld.travel(player, layer, destination): (boolean, string)   -- yield
LayerWorld.setRespawn(player, destination)   -- nächste Figur in der aktuellen Ebene
LayerWorld.isBuilt() / awaitBuilt() / publish(folders) / start() / activityConfig()
```
- **Ebene je Spieler:** beim Beitritt die unterste Ebene (Wälder: 1). Sie ändert sich nur durch `travel`; die Position zählt nicht als Beweis. Steht eine lebende Figur nicht in ihrer Ebene (Manipulation, Ausbruch), versetzt der Server sie alle `guardSeconds` an deren Start zurück. Kein Profilfeld: Nach einem Neubeitritt beginnt man wieder in Ebene 1.
- **Client:** Attribut `Layer` (Zahl) am Player.
- **SpawnLocations:** nur die der untersten Ebene ist `Enabled`; alle anderen sind aus, sonst wählte Roblox zufällig eine. Wiedereinstieg in höheren Ebenen: Roblox setzt die Figur an den Start, `LayerWorld` versetzt sie sofort an ihr Ziel.
- **Tod:** `DeathService` ruft `setRespawn(player, "returnPoint")`; ohne `R` in der Ebene deren Start.

### Schnittstelle für die Übergänge (T-0053 Teil b)
`LayerWorld.travel(player, layer, destination)`, nur Server:

| `destination` | Ankunft | Verwendung |
|---|---|---|
| `"exitDown"` | neben `<` der Zielebene, Blick in die Ebene | Aufstieg n → n+1 |
| `"exitUp"` | neben `>` der Zielebene | Abstieg n → n−1 |
| `"returnPoint"` | auf `R`, ohne `R` der Start | Wiedereinstieg, Dorfrand |
| `"start"` | auf `P` | Start, Notfall |

Neben einem Ausgang heißt: erstes freies Bodenfeld mindestens `arrivalDistanceCells` (3) Schritte vom Ausgang, nie auf `M`, `H`, Wasser oder Block. Ein Auslöser am Ausgang darf also höchstens rund 2 Felder weit reichen.
Ablauf: Ziel bestimmen, `RequestStreamAroundAsync` (höchstens `streamTimeoutSeconds`), dann Ebene setzen und Figur versetzen. Codes: `ok`, `notBuilt`, `unknownLayer`, `noDestination` (z. B. kein `<` in Ebene 1), `noCharacter` (tot, ohne Figur), `busy` (läuft schon), `superseded` (neue Figur dazwischen).
**Der Aufrufer prüft** Freischaltung, Nähe zum Ausgang, Kampf-Sperre und Rate; `travel` prüft nichts davon. Kein Remote mit Zielebene vom Client ohne diese Prüfungen (am besten gar keins: Auslöser auf dem Server).
Studio-Test ohne Auslöser: während „Play“ in der Server-Ansicht am Player das Attribut `DevTravelTarget` (Text, optional) und dann `DevTravelLayer` (Zahl) setzen.

### Ausgänge, Rand und Hinweise (T-0053 Teil b)
| Baustein | Aufgabe |
|---|---|
| `Shared.LayerExits` (rein) | Auslösebereiche aus dem Level, Ziel-Ebene, Abklingzeiten, Kartenrand, Randwände, Weg bis zur Kante |
| `Server.ExitService` | alle `travelPollSeconds` je lebender Figur: Bereich ihrer Ebene prüfen, `travel` aufrufen, Hinweis setzen, Gefallene zurücksetzen |
| `Server.EdgeWalls` | Randwände, Wandkronen (T-0060), Kollisionsgruppen, `folder()`, `distance(position, direction)` |
| `Client.LayerNotice` | Einblendung beim Ebenenwechsel (Attribut `Layer`), Hinweis (Attribut `TravelHint`), `Mouse.TargetFilter` |

- **Auslöser ohne Remote:** Der Server liest die Lage der Figur. Ein Ausgangs-Bereich ist so breit wie die Öffnung und reicht von der Kartenkante `exitTriggerDepthCells` (1,5; erlaubt 1 bis 2) Felder hinein. `>` führt nach n+1 (`exitDown`), `<` nach n−1 (`exitUp`); danach `travelCooldownSeconds` Pause. Freischaltung zu Fuß gibt es nicht (D-0034).
- **Portal (`O`) und Themen-Tor (`T`, nur offen):** beim Betreten ein Hinweis, höchstens alle `travelHintCooldownSeconds`; ebenso an Ausgängen ohne Ziel (Einzelebene, Testwelt). Kein `TeleportService`.
- **Rand:** je Ebene vier Wände in `Workspace.LayerEdges.Layer_NN` (Innenseite auf der Kartenkante, `edgeWallHeight` 256 nach oben, `edgeWallDepth` 64 nach unten). Kollisionsgruppe `LayerEdge` kollidiert mit `Characters`, nicht mit `Default`: Raycasts, Sichtlinien, Prompts und Kamera übersehen sie. Figuren bekommen beim Erscheinen die Gruppe `Characters`.
- **Sprung-Skills** setzen die Figur per CFrame und sehen die Wände nicht: `SkillService` kürzt den Weg zusätzlich mit `EdgeWalls.distance`. Wer neue Figur-Versetzungen baut, muss das ebenso tun.
- **Sicherheitsnetz:** Figur unter `fallRescueY` (−40) wird verankert, an den Rückkehrpunkt ihrer Ebene versetzt und gelöst.
- **Beim Wechsel:** Bedrohung und Diener/Fallen wie unten; ein laufendes Aufladen verfällt ohne Kosten; Händler- und Werkbank-Fenster schließen.

### Gegner nur in belegten Ebenen
`data/balance/encounters.json` → `layers`: `activityPollSeconds` 0.5, `idleDespawnSeconds` 30, `spawnGroupsPerFrame` 6, `guardSeconds` 1, `streamTimeoutSeconds` 5.
- `SpawnService` sammelt die Spawn-Plätze je Ebene, setzt Gegner aber erst, wenn ein Spieler dort ist. 30 s nach dem letzten Spieler verschwinden sie (ohne Erfahrung, ohne Wartezeit). Die Wartezeit einer besiegten Gruppe läuft weiter.
- `CombatService` rechnet die KI nur für Gegner in belegten Ebenen; Bosse immer (der Kampf muss scheitern und zurückgesetzt werden können). Heilungs-Bedrohung wirkt nur in der Ebene des Heilers.
- Beim Ebenenwechsel: aus allen Bedrohungstabellen entfernt (`CombatService`), Diener und Fallen weg (`ClassEffects`).

### Was sonst je Ebene gilt
| System | Regel |
|---|---|
| Gegnerstufe, Starterbonus, Todesstrafe | Ebene des Gegners bzw. des Spielers |
| Händler, Werkbänke (`NpcWorld`) | je Ebene aus `layerNpcs.json`; dieselbe Id darf in mehreren Ebenen stehen; Ordner `Vendors.Layer_NN`, `CraftStations.Layer_NN` |
| Sammelstellen | `GatherNodes.Layer_NN` |
| Boss, Arena, Themen-Tor | nur wenn die Boss-Ebene gebaut ist, gesucht nur in ihrem Ordner |

### Streaming (`default.project.json`)
| Eigenschaft | Wert | Grund |
|---|---|---|
| `StreamingEnabled` | true | wie bisher |
| `StreamingTargetRadius` | 768 | deckt eine Ebene (512 × 512, Diagonale 724) und bleibt 256 unter der Lücke von 1024, also nie Teile einer Nachbarebene |
| `StreamOutBehavior` | `Opportunistic` | ohne dies behält der Client besuchte Ebenen und sähe sie in der Ferne |
| `StreamingIntegrityMode` | `MinimumRadiusPause` | nach dem Versetzen hält die Figur an, bis der Boden da ist, statt durchzufallen |
| `StreamingMinRadius` | Standard 64 | reicht für den Boden unter der Figur |

`tools/balance/check_balance_data.py` prüft Abstand gegen Radius. Folge für Client-Code: Teile kommen und gehen; `DescendantAdded` kann für dieselbe Instanz erneut feuern, Verbindungen deshalb nur einmal herstellen.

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

**Grundprofil (`ProfileTemplate.create()`, aktuelle Version):**

| Feld | Inhalt | Quelle |
|---|---|---|
| `v` | Profil-Version (ganze Zahl) | – |
| `gold` | Gold | feasibility 1 |
| `stacks` | `{ [itemId] = Anzahl }` Stapelware | 1.1 |
| `items` | Liste der Einzelstücke `{ templateId, quality, … }` | 1.1, 2.3 |
| `uniques` | `{ [uid] = true }` Verweise auf die Registry (Cache) | 1.3 |
| `classes` | v4: `{ owned = { [klassenId] = { kp, acquiring? = { transfer, earnedKp } } }, main?, sub?, recipes = { [rezeptId] = true }, lastEpicCombineAt?, training = { day, learned = { [klassenId] = true }, taught, lastEpicTaughtAt? } }`, Abschnitt „Klassen“ | 3.1, T-0028 |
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
| 4 | `classes` (Aufbau: siehe Tabelle oben) | `v3 → v4`: `classes` fehlt → `{}`, dann `owned`/`recipes` → `{}`, `training` → `{ day = 0, learned = {}, taught = 0 }` (nur fehlende Teile); hat der Charakter eine Startklasse und ist die Sammlung leer ohne Hauptklasse, beginnt sie mit `owned[startClass] = { kp = 0 }` und `main = startClass`; ist `classes` keine Tabelle, bleibt es unberührt; `v = 4` | 3.1 (T-0028) |

Neue Profile entstehen direkt mit Version 4. Die Migrationen `v1 → v2`, `v2 → v3`, `v3 → v4` und ihre Tests bleiben erhalten. Ein Server mit älterem Stand lehnt Profile der Version 4 ab (`tooNew`, Kick mit `PlayerData.VersionTooNew`). Eine Version 5 (T-0030, Inventar) kommt mit eigener Migration dazu.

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
| `GetClasses` | function | keine | 3 sofort, dann 1/s | `ClassService.getView`, T-0028 |
| `SetClasses` | function | `main` string 1–32 Bytes, `sub` string 0–32 Bytes, optional (leer/fehlend = keine Nebenklasse) | 3 sofort, dann 1/s | `ClassService.setActive` (nicht im Kampf, Ort „switch“), T-0028 |
| `CombineClasses` | function | `a`, `b`, `recipeId` je string 1–32 Bytes | 2 sofort, dann 0,5/s | `ClassService.combine` (nicht im Kampf, Ort „orderHall“), T-0028 |
| `ReadBook` | function | `itemId` string 1–64 Bytes | 2 sofort, dann 0,5/s | `ClassService.readBook` (Inventar-Hook, T-0030), T-0028 |
| `OfferTraining` | function | `studentUserId` integer 1–1e13, `classId` string 1–32 Bytes | 2 sofort, dann 0,5/s | `ClassService.offerTraining`, T-0028 |
| `StartTraining` | function | `teacherUserId` integer 1–1e13, `classId` string 1–32 Bytes | 2 sofort, dann 0,5/s | `ClassService.startTraining`, T-0028 |
| `StopTraining` | function | keine | 2 sofort, dann 0,5/s | `ClassService.stopTraining`, T-0028 |
| `ClassesChanged` | event (Server → Client) | `ClassView` (siehe „Klassen“) | – | `ClassService` |
| `ClassFeedback` | event (Server → Client) | `eventName`, `classId`, `value`, `code` (siehe „Klassen“) | – | `ClassService` |
| `UseItem` | function | `itemId` string 1–64 Bytes (Stapel-Id) | 3 sofort, dann 2/s | `ConsumableService.use` (siehe „Verbrauchsgüter“), T-0055 |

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
- `Workspace.StreamingEnabled = true` im Projekt (feasibility 0, L22): Client-Code muss `WaitForChild` nutzen. Weitere Streaming-Werte: Abschnitt „Ebenen im selben Server“.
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

## Statpunkte verteilen (UI, T-0056)

Der Client nutzt die vorhandene Schnittstelle (`CharacterChanged`, `GetCharacter`, `AllocateStats`); am Server ändert sich nichts.
- `Shared.StatPlan` (rein): geplante Verteilung (`change`, `canAdd`, `reconcile`, `request`), Vorschau (`preview`: Attribute mit Klassenbonus, abgeleitete Werte über `CharacterRules.summary` und `CombatRules.playerAttacker`, mit der angelegten Ausrüstung über `EquipmentStats.compute` aus der `InventoryView`), `levelUpPoints`.
- `Client.StatPoints` (Taste P, Gamepad Steuerkreuz rechts), Ansichten `ui/StatWindowView` (auf `ListWindow`), `ui/StatHintView`; `ui/SideBar` ist die gemeinsame Knopfleiste am linken Rand (Inventar, Werte).
- `WindowManager.opened` schließt alle anderen Fenster (nur eines zugleich). Fenster-Tasten auf dem Steuerkreuz melden `Pass`, solange in einem offenen Fenster die Gamepad-Auswahl steht (`WindowManager.isNavigating`).
- Texte: `data/localization/stats.json`.

## Kampf (T-0018, Basisangriff)

Der Client sendet nur die Absicht (`AttackIntent(targetId)`); der Server entscheidet alles. Werte: `data/balance/combat.json` (Platzhalter, wo keine Spec Zahlen nennt), Formeln: `DerivedStats`.

| Modul | Aufgabe |
|---|---|
| `Shared.CombatRules` (rein) | `load`, `attackRange`, `checkAttack` (Codes `ok`, `dead`, `noTarget`, `cooldown`, `outOfRange`, `blocked`), `resolveHit` (Würfe als Argument: Treffer/Streiftreffer/Krit, Schutz, Rundung), `playerAttacker`/`playerDefender`, `monsterAttacker`/`monsterDefender`, `monsterXp` |
| `Shared.MonsterAI` (rein) | Zustandsautomat `idle → chase → attack`, `return → idle`; Eingabe Abstände und Zeit, Ausgabe Zustand und Aktion |
| `Shared.CombatTargeting` (rein) | Zielhilfe: nächster Gegner im 60°-Kegel in Reichweite (nur Vorschlag des Clients) |
| `Server.CombatService` | Handler `AttackIntent`, Gegner (Wurzelteil mit Humanoid, Server-Physik; Aussehen siehe „Gegner-Modelle und Animationen“), Lebenspunkte-Abgleich des Spielers, `onEvent`-Hooks |
| `Client.CombatInput` / `CombatNumbers` | ContextActionService (Linksklick, RT, Touch-Knopf), Schadenszahlen |

- Prüfung auf dem Server in dieser Reihenfolge: Charakter vorhanden, Figur lebt, Ziel existiert und lebt, Abklingzeit (Serverzeit, 0,1 s Toleranz), Reichweite (+4 Studs), Sichtlinie (Raycast gegen `Workspace.Level`). Abgelehnte Absichten ändern nichts; außer bei `cooldown` bekommt der Client `AttackRejected`.
- Trefferwurf: unter der Trefferchance = Treffer (Kritwurf gegen die Kritchance), sonst Streiftreffer (30 %, nie Krit). Schaden wird auf ganze Zahlen gerundet (mindestens 1).
- Gegner stehen als Modelle unter `Workspace.Monsters` mit den Attributen `CombatId`, `Level`, `Elite`, `NameKey`. Am Spieler setzt der Server das Attribut `AttackRange` (Zielhilfe des Clients).
- `CombatFeedback(eventName, targetId, amount, outcome)`: `HitLanded` (outcome `hit`/`graze`/`crit`), `TargetDied`, `PlayerHurt` (targetId 0), `PlayerDied`, `AttackRejected` (outcome = Grund). Dieselben Ereignisse (plus `LevelUp`) gehen an `CombatService.onEvent(listener)` als Hooks für Effekte, Sound und UI.
- Erfahrung: `CharacterService.grantXp` mit `CombatRules.monsterXp`; bei Aufstieg wird der Spieler voll geheilt.
- Annahmen (game-designer prüft): Reichweite des Basisangriffs je Hauptattribut, Abklingzeit 0,6 s, Waffen-Platzhalter mit Gegenstandsstufe = Charakterstufe, Gegner-Grund-XP 10, Aggro-/Leinenwerte. Skills (T-0019) bauen auf `resolveHit` und `checkAttack` auf.

## Skills (T-0019, Logik-Teil)

Quellen: `design/systems/skills.md`, `class-skills.md`. Zahlen: `data/balance/skills.json` (Zweige, Ränge, Tiers, Kosten, Wirkungen), `skillCast.json` (Annahmen zum Einsatz: Toleranz, Zuordnung `targeting`/`shape` je Skill, Reichweiten ohne Vorgabe, Tastenbelegung), `classes.json` (Affinitäten). Die Module enthalten keine Balancing-Zahlen. Klassen-Skills (`classSkills.json`) laufen seit T-0028 als zweite Skill-Quelle durch dieselben Regeln (Abschnitt „Klassen“, „Klassen-Skills als zweite Skill-Quelle“).

| Modul | Aufgabe | Wichtigste Funktionen |
|---|---|---|
| `Shared.SkillRules` (rein) | Punkte, Ränge, Tiers, Affinität, Slots, Zurücksetzen, Prüfung gespeicherter Stände | `load`, `newState`, `totalPoints`, `spentPoints`, `branchPoints`, `freePoints`, `rankCap`, `effectiveRank`, `tierStatus`, `canLearn`, `canLearnWithPoints`, `learn`, `assign`, `reset`, `resetCost`, `grantQuestPoints`, `validate`, `resourceCost`, `affinities` |
| `Shared.SkillCast` (rein) | Abklingzeit, Ressourcen, Prüfung der Einsatz-Absicht, Wirkungsplan je Rang, Kontrolleffekte | `cooldownSeconds`, `isReady`, `commit`, `remaining`, `newPools`, `regenerate`, `spend`, `checkUse`, `plan`, `control`, `rangeOf`, `attributeOf`, `resourceOf` |
| `Shared.SkillGeometry` (rein) | Kreis, Linie, Kegel, Fächer, Kettenfolge, Strecke an Wand kürzen | `inCircle`, `inLine`, `inCone`, `fanHits`, `chain`, `travel`, `direction`, `flatten`, `rotate` |
| `Server.SkillService` | Handler der Remotes, Ressourcen, Buffs/Schild/Haltung, Ausführung der Wirkung, Hooks | `start`, `learn`, `assign`, `reset`, `grantQuestPoints`, `getView`, `onEvent` |
| `Server.CombatService` (erweitert) | Schnittstelle für Skills | `getMonster`, `monstersWithin`, `hitMonster`, `applyStatus`, `push`, `lineOfSight`, `wallDistance`, `setModifiers` |
| `Client.SkillClient` (Modul) | Client-Schnittstelle für die UI | `getSlots`, `getResources`, `activate`, `learn`, `assign`, `reset`, `canLearn`, `getView`, `onChanged`, `onFeedback` |
| `Client.SkillInput` | Tasten 1–6, Gamepad (X, Y, RB; LB halten für 4–6) | – |

**Skill-Stand** (`ProfileData.skills`, Version 3): `ranks` (gekaufte Ränge), `slots` (Text-Schlüssel `"1"`–`"6"`), `questPoints` (0–10), `resetUsed`. Punkte werden **nicht** gespeichert, sondern aus der Charakterstufe berechnet: `1 je Aufstieg + 1 je 10. Stufe + Aufgabenpunkte (≤ 10) + Rassenbonus (Merkmal „vielseitig“: 1 je 20 Stufen, ≤ 5)`, minus die für Ränge ausgegebenen Punkte (Rang 1–3 je 1, Rang 4–5 je 2). Ein Skill liegt höchstens in einem Slot, höchstens 6 Slots. Rang-Obergrenze 5 im Zweig mit Affinität der Hauptklasse (`ClassService.getActive`; ohne gültige Sammlung die Startklasse; Nebenklasse gibt keine Affinität, Annahme T-0028), sonst 3 (`effectiveRank`; Klassenwechsel senkt nur die Wirkung, Punkte bleiben). Tier-Voraussetzung (Punkte im Zweig, Stufe) wird beim Kauf geprüft. Ein beschädigter Stand (`SkillRules.validate`: unbekannter Skill, Rang außerhalb 1–5, mehr Punkte als vorhanden, Slot mit ungelerntem oder doppeltem Skill …) wird nie verändert (Antwort `corrupt`).

**Einsatz** (`UseSkill(slot, targetId?, position?)`): Der Server holt den Skill aus dem Slot und prüft in dieser Reihenfolge (billig vor teuer): Slot belegt (`emptySlot`), Figur lebt (`dead`), nicht betäubt (`stunned`), nicht schon in der Aufladung (`busy`), gelernt (`notLearned`), Abklingzeit Skill und global 0,5 s mit 0,1 s Toleranz (`cooldown`, wird nicht zurückgemeldet), Ressource (`noResource`), Ziel vorhanden/Zielpunkt gegeben (`noTarget`), Reichweite + 4 Studs (`outOfRange`), Sichtlinie nur bei Zielskills (`blocked`). Richtungs- und Selbstskills brauchen kein Ziel; Linien enden an Wänden. Gezielter Schuss lädt 0,8 s auf: Kosten und Abklingzeit starten erst beim Auslösen, die Prüfung läuft danach erneut (Ziel tot oder außer Reichweite = `Cancelled`, keine Kosten). Rate: 10 Anfragen je Sekunde (Gateway).

**Ressourcen:** Ausdauer (Nahkampf, Fernkampf: feste Kosten) und Mana (Magie: Grundkosten × (1 + Stufe / 10), aufgerundet) liegen je Spieler im Server (nicht im Profil, bei neuer Figur voll). Regeneration im Takt von 0,25 s: Ausdauer 15/s nach 1 s ohne Verbrauch (`stats.json`), Mana aus `DerivedStats.manaRegen` (im Kampf, d. h. 5 s nach dem letzten Einsatz, halbiert). Anzeige: Attribute am Spieler `Stamina`, `MaxStamina`, `Mana`, `MaxMana`, `ShieldAmount`, `AttackSpeedBonus` (ganze Werte).

**Wirkung** (alle Werte aus `skills.json`, „je Rang“ ab Rang 2; Schaden über `CombatService.hitMonster` mit den Formeln aus `CombatRules.resolveHit`, Attribut des Zweigs, Heilung `DerivedStats.healing` mit WEI): `shape` je Skill in `skillCast.json`: `strike` (Einzelziel, optional Verlangsamung, Festhalten, Markierung, Rückstoß, Gift), `circle` (Wirbelhieb), `line` (Erdspalter, Durchschlagsschuss), `cone` (Fächerschuss), `chain` (Kettenblitz), `ground` (Pfeilhagel, Flammensäule: Wellen im Takt), `dash`, `hopShot`, `teleport` (Server verschiebt die Figur, an Wänden gekürzt), `buff` (Schadensbonus für Spieler im Umkreis, Angriffstempo), `stance` (Konterhaltung), `shield`, `heal`, `healZone`. Kontrolleffekte: Elite halbe Dauer, Boss immun gegen Festhalten/Betäuben und halbe Verlangsamung, gleicher Effekt binnen 10 s halbe Dauer (`SkillCast.control`; Bosse gibt es noch nicht, die Regel ist getestet). Schaden über Zeit (Gift) trifft immer, nie Krit.

**Client-Rückmeldung** `SkillFeedback(eventName, slot, skillId, value, code)`: `Cast` (value = Abklingzeit in s, startet Anzeige), `Charging` (value = Aufladezeit), `Cancelled` (code = Grund), `Rejected` (code = Grund aus der Liste oben), `Healed` (value = Menge). Treffer kommen wie beim Basisangriff als `CombatFeedback`/Hook `HitLanded` (zusätzlich `skillId` im Hook).

**Hooks** `SkillService.onEvent(listener)`: `SkillUsed`, `SkillRejected`, `SkillCharging`, `SkillCancelled`, `SkillLearned`, `SkillsReset`, `Healed`, `ShieldGained`, `BuffApplied`.

**Antwortcodes** (`LearnSkill`, `AssignSkillSlot`, `ResetSkills` als `(ok, code)`): `ok`, `notLoaded`, `noCharacter`, `corrupt`, `unknownSkill`, `maxRank`, `affinityCap`, `tierLevel`, `tierPoints`, `noPoints`, `invalidSlot`, `notLearned`, `nothingToReset`, `noGold`, `invalid`, `passive` (Klassen-Skill ohne Slot), `subLimit` (mehr als 2 Nebenklassen-Skills in Slots). Ablehnung beim Einsatz zusätzlich `unsupported` (Klassen-Skill ohne Ausführung im Server, ohne Kosten). Texte: `skill.answer.<code>`, `skill.reject.<code>` (client.json), `Skill.Answer.<code>`, `Skill.Reject.<code>` (server.json); Skill-Namen `skill.<id>.name` / `.desc`, Zweige `skill.branch.<zweig>`.

## Klassen (T-0028, Logik-Teil)

Quellen: `design/systems/classes.md`, `class-skills.md`, D-0008 (Kombination verbraucht die Eingangsklassen), D-0009, D-0017, D-0020. Zahlen: `data/balance/classes.json` (Seltenheiten, Klassenpunkte, Aneignung, Bücher, Training, Kombination, Rezepte, Legendär-Haken) und `classSkills.json` (132 Klassen-Skills; Block `cast.zoneRangeStuds`). Die Module enthalten keine Balancing-Zahlen; fehlerhafte Daten brechen den Serverstart ab (`ClassCatalog.load` prüft u. a. jedes Rezept gegen die Kombinationsregel).

| Modul | Aufgabe | Wichtigste Funktionen |
|---|---|---|
| `Shared.ClassCatalog` (rein) | Laden und Prüfen der Daten, Klassenart (`base`/`path`/`combination`/`legendary`), Freischalt-Ränge der Skills, Rang aus Klassenpunkten, Seltenheit der Kombination | `load`, `kpForRank`, `masteryKp`, `rankForKp`, `combinedRarity`, `rarityOf`, `classIds` |
| `Shared.ClassState` (rein) | Sammlung: Klassenpunkte, Rang, Aneignung, Haupt-/Nebenklasse, Attributbonus, freigeschaltete Skills, Lernen (Lehrer, Klassenpfad), Rezepte, Ansicht, Prüfung gespeicherter Stände | `newState`, `copy`, `withStarter`, `rankOf`, `share`, `addKp`, `grantActive`, `setActive`, `attributeBonus`, `unlockedSkills`, `checkLearn`, `learn`, `learnRecipe`, `describe`, `validate`, `kpFor`, `trainingFor` |
| `Shared.ClassCombine` (rein) | Kombination nach Rezept: Prüfung in fester Reihenfolge, Ausführung | `check`, `apply`, `visible`, `requirementNames` |
| `Shared.ClassTransfer` (rein) | Weitergabe: Buchanteil nach Qualität, Training (Tageskontingente, halbe Wirkung ab 5 Minuten, Nachtrainieren), Obergrenze | `bookShare`, `readBook`, `sessionGain`, `checkTraining`, `applyTraining`, `cap` |
| `Shared.ClassSkillCast` (rein) | Leitet aus einem Klassen-Skill Zielart, Ausführungsart und Reichweite ab | `load`, `derive` |
| `Server.ClassService` | Profil, Remotes, Klassenpunkte je Kill, Training-Sitzungen, Hooks | `start`, `getView`, `getActive`, `setActive`, `grantKp`, `learnClass`, `learnRecipe`, `combine`, `readBook`, `grantLegendary`, `offerTraining`, `startTraining`, `stopTraining`, `attributeBonus`, `onEvent`, `setRequirementProvider`, `setBookProvider`, `setWorldClaimProvider`, `setLocationCheck` |

**Klassen-Stand** (`ProfileData.classes`, Version 4): siehe Profiltabelle. Eine Klasse in der Sammlung ist entweder voll gelernt (`kp` = Klassenpunkte, Rang daraus) oder in Aneignung (`acquiring`, `kp` = 0, kein Rang, keine Skills). Beschädigte Stände (`ClassState.validate`) werden nie verändert (Antwort `corrupt`). Reihenfolge beim Start: `Bootstrap` ruft `ClassService.start()` nach `CombatService.start()` und vor `SkillService.start()` (SkillService braucht ClassService, nie umgekehrt).

**Ränge:** Klassenpunkte bis Rang r = `kpBase × (r − 1) × r / 2`, Meisterschaft (Rang 10) = 45 × `kpBase` (gewöhnlich 50, ungewöhnlich 100, selten 200, episch 400, legendär 400). Punkte: 1 je Kill im Stufenfenster ±5, 10 je Aufgabe, 25 je Boss (`ClassService.grantKp`, Kills automatisch über `CombatService`-Ereignis `TargetDied`, das dafür `level` und `elite` trägt). Hauptklasse bekommt alles, Nebenklasse 50 %. Der Überlauf auf Stufe 100 (`character.classPointsPending`) wird bei der nächsten Gutschrift der Hauptklasse zugeschrieben. Nur eine Klasse in der Sammlung, die voll gelernt ist, sammelt Punkte; eine Klasse in Aneignung füllt ihren Anteil, solange sie Haupt- oder Nebenklasse ist, und wird bei 100 % voll (Überschuss wird zu Klassenpunkten).

**Seltenheit und Attribute:** gewöhnlich bis legendär (`order` 1–5). Attributbonus der Hauptklasse +0/+3/+6/+10/+15, verteilt 2 : 1 auf Haupt- und Zweitattribut (Hauptanteil gerundet, Rest auf das zweite). `ClassState.attributeBonus` liefert ihn; seit T-0033 ist er (zusammen mit LP-Faktor, Rüstungsart und Passiven der Hauptklasse) über `Shared.ClassBonus` (`Profile`) in `CharacterRules.summary` und `CombatRules.playerAttacker/playerDefender` eingerechnet; Nebenklassen-Passive wirken zu 50 % (D-0020). `CharacterService.classProfile(player)` liefert das Profil (Provider `ClassService.profile`), Rückfall: Startklasse ohne Bonus. Statuswirkungen auf Spieler und Gegner: `Shared.StatusRules` + `CombatService.applyPlayerStatus/applyMonsterStatus` (auch für Gegnerfähigkeiten); Diener und Fallen: `Server.ClassEffects`.

**Kombination** (`CombineClasses(a, b, recipeId)`, `ClassCombine.check`): Prüfreihenfolge `invalid`, `unknownRecipe`, `inputsMismatch`, `recipeUnknown` (Rezept nicht entdeckt), `notOwned`, `notMastered` (Rang 10 auf beiden, nicht in Aneignung), `alreadyOwned`, `tooLowLevel`, `cooldown` (episch: 14 Tage), `noGold`, `requirementMissing:<Name>`. Ergebnis-Seltenheit: gleich → eine Stufe höher, verschieden → die höhere, Episch ist die Obergrenze (epische und legendäre Eingänge sind nicht kombinierbar). Kosten je Ergebnis-Seltenheit: ungewöhnlich 500 Gold; selten 3000 Gold + Themenmaterial + Einzelprüfung; episch 20000 Gold + Einklangsstein + Gruppenprüfung (3–5 Spieler) + Stufe 60. Die Anforderungen (`themeMaterial`, `soloExam`, `attunementStone`, `groupExam`) stellt `ClassService.setRequirementProvider(name, { has, take })` bereit (Inventar/Prüfungen kommen mit T-0030 und Welt-Tickets; ohne Provider gilt die Anforderung als nicht erfüllt). `has` und `take` dürfen nicht yielden (Prüfung und Abzug sind ein Schritt). Beide Eingänge verlassen die Sammlung (D-0008); waren sie Haupt- oder Nebenklasse, übernimmt das Ergebnis die Rolle. Ort: `locationCheck("orderHall")`.

**Weitergabe:** Buch (`ReadBook`, nur gewöhnlich bis selten, Buch nur bei Erfolg verbraucht, Klassenbuch-Inventar über `setBookProvider({ peek, consume })`): Startanteil = Buchqualität × Seltenheitsfaktor (auf ganze Prozent gerundet, entspricht der Tabelle in classes.md), Buch + Training zusammen höchstens bis zur Obergrenze (gewöhnlich bis selten 60 %, episch 50 %). Training (`OfferTraining` → `StartTraining` → laufende Sitzung): Lehrer mit Meisterschaft (voll gelernt) bietet an, Schüler nimmt an; beide bleiben `proximityStuds` (30) nah und am Leben; nach 10 gemeinsamen Minuten voller Anteil (gewöhnlich bis selten 10 % × Seltenheitsfaktor, episch 5 %), ab 5 Minuten die Hälfte, darunter nichts und kein Kontingent verbraucht. Je Schüler und Klasse 1 Sitzung je UTC-Tag (Nachtrainieren an späteren Tagen), je Lehrer 3 Schüler je Tag, episch 1 Schüler je 7 Tage; episch braucht beim Schüler eine Eingangsklasse auf Rang 10. Tätigkeit im Training ist bisher nur Nähe + Leben (Annahme). Den Rest bis 100 % erspielt der Schüler selbst (Bedarf nach Seltenheit: 600/1500/4000/9000 Klassenpunkte).

**Lernen ohne Weitergabe** (`ClassService.learnClass`, nur Server-intern, NPC-Dienste rufen es): gewöhnlich beim Lehrer (Stufe 5, 200 Gold, Aufgabe), ungewöhnlich auf dem Klassenpfad (Grundklasse Rang 5, Stufe 15, Aufgabe), selten (Vorstufe Rang 10, Stufe 30, Prüfung); die Aufgabe bestätigt der Aufrufer mit `options.taskDone`. Kombinationsklassen nur per Rezept, legendäre nur über Meilensteine.

**Legendäre Klassen (nur Haken):** `ClassService.grantLegendary(player, classId)` prüft Klassenart, Besitz und `legendary.maxPerPlayer` (1) und ruft den Provider `setWorldClaimProvider(fn)` (atomar im Weltzustand, Phase 3). Ohne Provider antwortet es `worldStateUnavailable`; Meilensteine und Weltzustand gibt es noch nicht. Legendäre Klassen haben in `classes.json` weder Haupt-/Zweitattribut noch LP-Faktor noch Affinität (offener Punkt): Hauptklasse ohne Statswerte.

**Klassen-Skills als zweite Skill-Quelle:** `SkillRules.load(skills, cast, classes, classSkills?)` lädt zusätzlich `config.classSkills` (ohne Tiers, ohne Ränge). Ein Klassen-Skill ist nutzbar, wenn `Context.classSkills[skillId]` gesetzt ist (`ClassService.getActive().unlocked`: voll gelernte Haupt- oder Nebenklasse, Rang ≥ Freischalt-Rang; Grundklasse und legendär 1/3/6/10, Pfadklasse erbt die ersten beiden und bekommt eigene auf 6/10, Kombination alle geerbten ab Rang 1 und eigene auf 1/10). Haupt-Skills gehen immer in Slots, höchstens 2 Skills, die nur die Nebenklasse liefert (`subLimit`); Passive haben keinen Slot (`passive`). Bei Klassenwechsel, Rangänderung oder Kombination entfernt `SkillRules.pruneClassSlots` nicht mehr freigeschaltete Skills aus den Slots (SkillService hört auf `ClassesChanged`). Ausführung: `ClassSkillCast.derive` ordnet jeden Skill einer `shape` zu (`strike`, `dash`, `circle`, `ground`, `sector` (neuer Kegel), `line`, `heal`, `healZone`, `shield`, `buff` mit Schadensbonus, Angriffstempo oder Schadensminderung); seit T-0033 zusätzlich `taunt`, `hide`, `reveal`, `summon`, `debuff`, `trap`, `cleanse`, `ward`, Buffs mit Lebensraub, Kritchance, Lauftempo, `drawback` und `requires = hidden`; alles andere (Versetzen, Duell, Mana-Rückgewinn, Trugbild, verzögerte oder bedingte Treffer …, 14 Skills) bekommt `unsupported`: lernbar, aber der Server lehnt den Einsatz ohne Kosten ab. Datenfelder ohne Wirkung (z. B. `stunSeconds`, `elementEffect`, `extra`) stehen in `SkillInfo.ignored`. Klassen-Skills nutzen Zweig, Kosten und Abklingzeit aus ihren Daten, Schaden und Heilung mit dem Attribut des Zweigs (Heilung WEI).

**Hooks** `ClassService.onEvent(listener)`: `ClassesChanged`, `RankUp`, `AcquisitionComplete`, `ClassLearned`, `Combined`, `BookRead`, `TrainingEnded`, `LegendaryGranted`.

**Client-Rückmeldung** `ClassFeedback(eventName, classId, value, code)`: `RankUp` (value = Rang), `AcquisitionComplete`, `Combined` (classId = Ergebnis), `BookRead` (value = Anteil), `TrainingOffered` (value = UserId des Lehrers), `TrainingStarted`, `TrainingEnded` (value = gutgeschriebener Anteil, code = Grund: `done`, `stopped`, `leftRange`, `left`, `completed` oder ein Fehlercode).

**Antwortcodes** (`SetClasses`, `CombineClasses`, `ReadBook`, `OfferTraining`, `StartTraining`, `StopTraining` als `(ok, code)`): `ok`, `notLoaded`, `noCharacter`, `corrupt`, `invalid`, `unknownClass`, `notOwned`, `sameClass`, `inCombat`, `notAllowedHere`, `unknownRecipe`, `inputsMismatch`, `recipeUnknown`, `notMastered`, `alreadyOwned`, `tooLowLevel`, `cooldown`, `noGold`, `requirementMissing:<Name>`, `unavailable`, `noBook`, `unknownQuality`, `notTransferable`, `trainingOnly`, `bookNotAllowed`, `alreadyKnown`, `busy`, `noOffer`, `unknownPlayer`, `tooFar`, `teacherNotMaster`, `studentLimit`, `teacherLimit`, `epicTeacherLimit`, `capReached`, `needsInputRank`, `tooShort`, `noSession`. Nur Server-intern zusätzlich `taskMissing`, `needsBase`, `needsPrevious`, `legendary`, `needsRecipe`, `alreadyLegend`, `worldStateUnavailable`, `claimDenied`, `notLegendary`. Texte: `Class.Answer.<code>` (server.json), `class.answer.<code>` und Klassennamen `class.<id>.name` / `.desc` (client.json, narrative-designer).

## Inventar und Händler (T-0030)

- **Profil v5** (`ProfileMigrations`, Migration v4 → v5): `equipment` (`{ [mainHand|offHand|head|chest|legs|hands|feet|ring1|ring2|neck] = Einzelstück }`), `inventory.nextId`, `xpDebt` (Zahl, Standard 0, Profil-Wurzel; Logik in T-0027). `gold`, `stacks` (Stapel-Id → Anzahl), `items` (Einzelstücke mit `id` „i<n>“), `uniques` (Verweise auf die Registry) gab es schon.
- **Reine Module** (`src/shared/`): `ItemCatalog` (lädt `data/items/*`, `market.json`, `crafting.json`, `inventory.json`; Stapel-Ids, Grundwerte, Instanzen), `InventoryRules` (Gold, Stapel, 40 Plätze, Ausrüsten mit Stufe/Rüstungsart/Zweihand/Ringe), `MerchantRules` (Preise, Rabatt, Kaufen/Verkaufen, `vendors.json`).
- **Server** (`src/server/`): `InventoryService` (Profilzugriff, Remotes, Nähe-Prüfung, Platzhalter-Händler, Anbindung `ClassService.setBookProvider` und `setRequirementProvider("attunementStone")`; API `grantStack/takeStack/grantGold/takeGold/grantItem/grantUnique/getEquipment/getGold/onEvent`), `VendorTrade` (Kauf/Verkauf, Unikate über Registry + Regal, Rückabwicklung), `VendorShelf` (DataStore `VendorShelf`, Schlüssel `shelf_<vendorId>`).
- **Remotes:** `GetInventory`, `EquipItem(id)`, `UnequipItem(key)`, `GetVendor(vendorId)`, `BuyFromVendor(vendorId, listingId, amount)` (listingId `L<n>` oder `U:<uid>`), `SellToVendor(vendorId, itemId, amount)` (Stapel-Id oder Instanz-Id), Ereignis `InventoryChanged`. Marktrate 5/s aus `market.json`. Antworten `(ok, code[, Wert])`; Codes: invalidAmount, unknownItem, noSpace, notEnough, noGold, goldCap, notFound, notEquippable, tooLowLevel, armorTooHeavy, twoHanded, emptySlot, unknownVendor, noVendor, unknownListing, notSellable, worthless, isUnique, tooFar, notListed, soldOut, shelfFull, unavailable, busy, notOwner.
- **Unikat-Reihenfolge:** Verkauf: Stück aus dem Profil, Registry (Spieler → Händler), Regal, Gold. Kauf: Gold abziehen, Registry (Händler → Spieler), Stück ins Profil, Regal. Spätere Fehler werden rückabgewickelt; Besitz-Widerspruch (Registry sagt anderer Besitzer) lässt das Phantom-Stück entfernt.
- **Tests:** `ItemCatalog`, `InventoryRules`, `MerchantRules`, `VendorTrade`, `ProfileMigrations`.

## Ausrüstung im Kampf (T-0054)

- **Rechnung:** `Shared.EquipmentStats` (rein) macht aus den angelegten Stücken `Gear` (Waffenschaden, Rüstung, Ausweich-Abzug, Unikat-Wirkungen). `CombatRules.playerAttacker/playerDefender` nehmen `gear` als letztes Argument (nil = nichts angelegt). Es wird bei jedem Treffer neu berechnet, nichts wird zwischengespeichert.
- **Zugriff:** `CharacterService.gear(player)`; den Anbieter setzt `InventoryService.start` (kein require aus dem Kampf wegen Zyklus über `ClassService`). Jede Inventaränderung meldet `CharacterService.gearChanged`, der `CombatService` übernimmt die maximalen LP sofort. Mehr maximale LP füllen nichts auf, weniger kürzen die aktuellen LP.
- **Waffe:** `W = (6 + 1,6 × Gegenstandsstufe) × Waffenfaktor × Qualität` (Haltbarkeit 0: × 0,5). Faustkämpfer, Windfaust, Klingenasket (`equipment.json` → `weapons.fistsFromGloves.classes`): Handschuhe zählen als Waffe.
- **Waffenlos:** `W(Charakterstufe) × basicAttack.unarmedDamageFactor` (`combat.json`, 0,95). Es gilt das Maximum aus waffenlos und Waffe, eine Waffe ist nie schlechter als keine.
- **Rüstung:** je Teil Anteil × `(base + perItemLevel × Stufe)` × Qualität; Schild 15 % der schweren Formel; Ausweichen `E` sinkt um Anteil × `evasionModifier`. Ohne Rüstung 0.
- **Unikate:** `critChance`, `damageDealt`, `lifesteal`, `maxHpBonus`, `cooldownRecovery` (nur Skills), `damageTakenReduction`. Noch ohne Wirkung: Schmuck-Attribute und die Unikat-Wirkungen ab Thema 2 (`moveSpeed`, `manaRegenBonus`, `staminaRegenBonus`, `healingDone`, `thornsFactor`, `startShield`).

## Verbrauchsgüter (T-0055)

Regeln: `Shared.ConsumableRules` (rein, liest `data/items/consumables.json`), Dienst `Server.ConsumableService`. Benutzbar: `potion.healSmall|heal|healLarge.<stufe>` (Gruppe `heal`) und `potion.manaSmall|mana|manaLarge.<stufe>` (Gruppe `mana`). Menge = Anteil × Höchstwert, halbiert, wenn die Trankstufe (10 × Stufe − 5) unter Spielerstufe − 10 liegt; Heilfluch senkt die Heilung.

### Schnittstelle für die Bedienung

```lua
local UseItem = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("UseItem") :: RemoteFunction
local ok, code, info = UseItem:InvokeServer("potion.healSmall.1") -- Stapel-Id aus der InventoryView (stacks[i].id)
```

`ok`, `code`, `info` sind alle `nil`, wenn das Gateway den Aufruf ablehnt (Rate: 3 sofort, dann 2/s) oder der Handler abbricht; der Client zeigt dann nichts an.

| `info`-Feld | Typ | Bedeutung |
|---|---|---|
| `itemId` | string | die angefragte Stapel-Id |
| `group` | string? | `"heal"` oder `"mana"`; nil, wenn nicht benutzbar |
| `cooldownEndsAt` | number | Ende der Abklingzeit in Serverzeit (`Workspace:GetServerTimeNow()`), 0 = keine. Auch bei Ablehnung gefüllt |
| `cooldownSeconds` | number | volle Dauer dieses Tranks (30 oder 45), für die Füllanzeige |
| `count` | number | Anzahl dieses Stapels nach dem Aufruf |
| `amount` | number | geheilte LP bzw. erhaltenes Mana (gedeckelt wird erst beim Anwenden), 0 bei Ablehnung |

| `code` | Bedeutung (Trank bleibt erhalten, außer bei `ok`) |
|---|---|
| `ok` | benutzt und verbraucht |
| `notLoaded`, `noCharacter` | Profil oder Charakter noch nicht da |
| `invalidItem` | keine gültige Stapel-Id |
| `notUsable` | Gegenstand hat keine Benutzen-Wirkung (Ausdauertrank, Gegengift, Öle, Katalysatoren, Munition, Material …) |
| `notOwned` | Anzahl 0 |
| `dead` | Figur fehlt oder ist tot |
| `cooldown` | Gruppe noch gesperrt |
| `fullHealth`, `fullMana` | weniger als 1 Punkt fehlt |

- **Abklingzeit ohne Aufruf:** Attribute am `Player`: `ItemCooldownEndsAt_heal`, `ItemCooldownEndsAt_mana` (Serverzeit; liegt sie in der Vergangenheit, ist die Gruppe frei). Damit übersteht die Anzeige Respawn und neu gebaute UI. Die Abklingzeit gilt je Server.
- **Anzahl:** zusätzlich wie bisher über `InventoryChanged`.
- **Hook (Ton, Effekte):** `ConsumableService.onEvent` → `"ItemUsed"` `{ player, itemId, effect, amount }`.
- **Tests:** `ConsumableRules`, `EquipmentStats`.

**Bedienung (UI):** `Shared.PotionChoice` (Auswahlregel, Meldungsschlüssel, Touch-Lage), `Client.ConsumableClient` (`UseItem`, kein Doppelsenden, Abklingzeit aus den Attributen), `ui/PotionView` an der Skill-Leiste, "Benutzen" im Inventar. Wireframe: `design/ui/potions.md`.

## Crafting (T-0029)

- **Profil v6** (`ProfileMigrations`, Migration v5 → v6): `crafting = { professions = { [beruf] = { level, xp, main } }, recipes = { [rezeptId] = true }, calm }`.
- **Reine Module** (`src/shared/`): `CraftRules` (lädt `crafting.json`, `craftingMvp.json`, `recipes.json`; Rezepte, Berufs-XP, Startprüfung, Qualitätsformel, Taktschmieden-Wertung samt Plausibilitätsprüfung, Tausch Zutaten → Gegenstand), `CraftSession` (Ablauf der Schläge, Ruhiger Modus, Verfall).
- **Server:** `CraftService` (Remotes, Stationen als Platzhalter in `Workspace.CraftStations`, Abschluss; API `begin`, `round`, `finish`, `learnRecipe`, `getView`, `onEvent`). `InventoryService.transact(player, change)` ist die atomare Änderung für fremde Systeme (ein Commit, ein Push).
- **Remotes:** `GetCrafting`; `CraftStart(stationId, recipeId, calm, catalystId?)` (1 sofort, dann 0,5/s); `CraftRound(sessionId, round, pressMs (-1 = keine), pressCount 0–64)` (6 sofort, dann 4/s); `CraftFinish(sessionId, abort)`. Antworten `(ok, code[, Wert])`; Codes: notLoaded, noCharacter, noStation, tooFar, wrongStation, tooSoon, busy, noSession, expired, badRound, wrongMode, tooEarly, unknownRecipe, notKnown, levelTooLow, notEnough, badCatalyst, noSpace, aborted.
- **Ereignisse** (`CraftService.onEvent`): `Started`, `StrikeResolved`, `Crafted`, `Aborted`, `Anomaly` (für Effekte, Ton, Protokoll).
- **Tests:** `CraftRules`, `CraftSession`, `ProfileMigrations`.

## Sammeln und Veredeln (T-0036 Teil b)

- **Reine Regeln** (`src/shared/GatherActionRules`): lädt `materials.json` (`gathering`, `lines`) und `data/balance/gathering.json` (Nähe, Haltetoleranz, Rate, Prompt-Werte). Werkzeugwahl (niedrigste ausreichende Stufe), Ertrag 2–4, Haltbarkeit (Zähler `gathers` am Werkzeug, alle 4 Vorgänge −1), Haltedauer, Erneuerung, Veredeln 1 : 1.
- **Server:** `GatherService` beobachtet `Workspace.GatherNodes` (Parts mit Attributen `Line` und `Tier`, `DescendantAdded`) und `Workspace.CraftStations`. Auslösung nur über `ProximityPrompt.Triggered` (kein Client-Remote mit Eingabe): Der Server prüft Nähe, erfasste Haltedauer (`PromptButtonHoldBegan/Ended`), Rate, Erschöpfung (je Server, 180 s) und Werkzeugstufe, Ergebnis über `InventoryService.transact`. Veredeln: zweiter Prompt `ProcessPrompt` an jeder Station.
- **Remote:** `GatherFeedback` (Server -> Client, `eventName, code, a, b`).
- **Ereignisse** (`GatherService.onEvent`): `Gathered`, `Depleted`, `Respawned`, `Processed`, `Rejected`. Attribut `Depleted` am Part für Effekte.
- **Tests:** `GatherActionRules`.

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

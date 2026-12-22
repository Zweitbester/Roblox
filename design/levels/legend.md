# Legende der ASCII-Level

Gilt für alle Dateien in `data/levels/`. Eine Zeile = eine Rasterreihe, ein Zeichen = ein Feld (Größe `cellSize` aus `data/balance/world.json`). Zeilen dürfen unterschiedlich lang sein; fehlende Felder gelten als leer. Nur diese Zeichen sind erlaubt; jedes andere meldet der Parser mit Reihe und Spalte (`src/shared/LevelParser.luau`).

| Zeichen | Bedeutung | Anzahl je Level |
|---|---|---|
| ` ` (Leerzeichen) | nichts | beliebig |
| `.` | Boden | beliebig |
| `#` | Boden mit Wand in voller Höhe (`wallHeight`) | beliebig |
| `1` bis `9` | Block (Podest, Hügel, Klippe), so viele Stufen (`stepHeight`) hoch wie die Ziffer | beliebig |
| `~` | Wasser: Bett `waterDepth` unter dem Boden, durchlässige Fläche `waterSurfaceDrop` unter der Bodenkante | beliebig |
| `P` | Boden mit Spielerstart (`SpawnLocation`) | genau 1 |
| `R` | Boden mit Rückkehrpunkt (Versetzungsziel und Wiedereinstieg nach dem Tod). Kein Spawn, kein Wegstein, kein Portal. Regeln unten. | höchstens 1 |
| `W` | Boden mit Wegstein (Schnellreise-Punkt) | höchstens 1 |
| `M` | Boden mit Monster-Spawnpunkt (Markierung für das Monstersystem) | beliebig |
| `H` | Boden im Hort-Bereich (Hort/Brutstätte, bei Dörfern die Zone des Hort-Anführers nach Eroberung) | beliebig, aber ein zusammenhängender Bereich |
| `<` | Ebenen-Ausgang zur **niedrigeren** Ebene (n-1) | beliebig, eine zusammenhängende Gruppe |
| `>` | Ebenen-Ausgang zur **höheren** Ebene (n+1) | beliebig, eine zusammenhängende Gruppe |
| `O` | Portal der Hauptstadt (nur Ebene x1; Reise zwischen den Hauptstädten freigeschalteter Themen) | beliebig, eine zusammenhängende Gruppe |
| `T` | Themen-Tor (nur Boss-Ebene x0, **hinter** der Arena; führt in das nächste Thema) | beliebig, eine zusammenhängende Gruppe |
| `B` | Boss-Arena (Kampfbereich, nur Boss-Ebene x0; flacher Boden, ein Fokuspunkt) | beliebig, ein zusammenhängender Bereich |
| `G` | Sammelstelle (Rohstoff, T-0036): Boden mit einem Sammelpunkt; Linie (Erz, Holz, Kräuter ...) aus den Zonen in `data/world/layerGather.json`, Stufe aus der Themenstufe der Ebene. Kein Ebenentyp verlangt oder verbietet sie. | beliebig viele, je Feld eine (keine Gruppe nötig) |

Jedes Feld trägt genau ein Zeichen: Ein `M` mitten im Hort ersetzt dort ein `H` und zählt nicht als Hort-Feld (Hort-Felder = Felder mit `H`; der Bereich muss auch ohne das `M` zusammenhängen, z. B. als Ring).

**Zusammenhängend** heißt: Die Felder berühren sich an den Kanten (oben, unten, links, rechts); Ecken zählen nicht. Ein Ausgang ist also ein Tor oder eine Treppe aus mehreren Feldern, nie zwei getrennte Stellen. Ein Hort ist ein einziger Bereich.

**Zwei Ausgangszeichen statt einem:** Das Ticket sprach von „einem Zeichen“ für Ebenen-Ausgänge. Ein Zeichen allein sagt nicht, ob der Ausgang nach n-1 oder n+1 führt; ohne Zusatzdatei wäre die Richtung unbekannt. Darum zwei Zeichen (`<` und `>`), Annahme des systems-programmers (D-0015).

## Höhen
- Ein Block ist ein Quader über dem Boden: `1` = 3 Studs, `9` = 27 Studs (Startwert `stepHeight` 3).
- Mit der Standard-Sprunghöhe von Roblox (etwa 7,2 Studs) ist jede Stufe erreichbar, drei Stufen (9 Studs) auf einmal nicht. Treppen aus aufsteigenden Ziffern (`1` `2` `3` `4` ...) überwinden jede Höhe; Klippen (`7`, `8`, `9` ohne Treppe) sind nicht ersteigbar.
- Höhen, die sich um mehr als eine Stufe unterscheiden, sind für den Spieler eine Wand. Wo er hinauf soll, gehört eine Treppe hin.

## Wasser (`~`)
- Platzhalter-Wasser ist ein Part ohne Kollision; die Figur watet auf dem Bett (3 Studs tief, aus dem Wasser springbar). Echtes Schwimmen braucht Terrain-Wasser (Entscheidung offen, `design/art-style.md` Abschnitt 9, Punkt 1).
- Wasser ersetzt den Boden des Feldes (Bett statt Boden).

## Regeln für `R` (Rückkehrpunkt)
- **Dorf-Ebene** (Ebenen x2 bis x9 mit Dorf, 25 Stück, `design/world/world-plan.md`): genau **ein** `R` am Eingang zur niedrigeren Ebene (n-1). Nicht im Dorf selbst (Dienste, Händler, Kontor), nicht im Hort-Bereich.
- **Boss-Ebene** (x0): genau **ein** `R` direkt vor der Boss-Arena, außerhalb der Arena.
- **Alle anderen Ebenen:** kein `R`.
- Hauptstadt-Ebenen (x1) haben kein `R`; sie haben Portal und Wegstein.
- Der Parser prüft: höchstens ein `R` je Level (`LevelParser.parse`) und, je Ebenentyp, ob `R` Pflicht oder verboten ist (`LevelParser.checkRules`, Tabelle unten). Die Lage („am Eingang“, „außerhalb des Hort-Bereichs“, „vor der Arena“) bleibt Handarbeit beim Bau und im Playtest.
- Eine Dorf-Ebene, deren `R` durch den Hort besetzt ist, nutzt laut `world-plan.md` den Ebenen-Ausgang nach n-1 (`<`). Das `<` liegt deshalb auch auf Dorf-Ebenen immer am Eingang zur niedrigeren Ebene.

## Regeln je Ebenentyp (`LevelParser.checkRules`)
Pflicht (+), verboten (-), erlaubt (o). `P` ist immer Pflicht. Der Ebenentyp steht nicht im Level, sondern in der Ebenenliste (Folge-Ticket); `checkRules` bekommt ihn als Text.

| Ebenentyp (`layerKind`) | Ebenen | `R` | `W` | `<` | `>` | `H` | `O` | `T` | `B` |
|---|---|---|---|---|---|---|---|---|---|
| `normal` | alle übrigen (Erkundung, Hort) | - | - | + | + | o | - | - | - |
| `waystone` | 5, 15 ... 95 | - | + | + | + | o | - | - | - |
| `village` | 25 Dorf-Ebenen (x2 bis x9) | + | - | + | + | o | - | - | - |
| `capital` | Hauptstadt x1 (Zugang über Themen-Tor bzw. Portal) | - | + | o | + | - | + | - | - |
| `boss` | x0 (Ausgang nach oben ist das Themen-Tor hinter der Arena) | + | - | + | - | - | - | + | + |

Welche Ebene welchen Typ hat, steht in `data/world/layers.json` (Ebene -> Typ -> Level-Datei); der Typ wird dort gegen den Weltplan geprüft (Stellung 1 = `capital`, 10 = `boss`, 5 = `waystone`, Dörfer aus `data/world/settlements.json`). Der LevelBuilder ruft `checkRules` für jedes Level auf, das zu einer Ebene gehört; Entwicklungs-Level (`devLevel`, z. B. die Testwelt) werden nicht geprüft.

## Regeln für `O`, `T` und `B`
- **Portal `O`:** nur in der Hauptstadt-Ebene, Pflicht dort. Eine zusammenhängende Gruppe (ein Portal, z. B. 2 × 2 Felder). Dörfer haben kein Portal (`world-plan.md`).
- **Boss-Arena `B`:** nur in der Boss-Ebene, Pflicht dort. Ein zusammenhängender Bereich, flacher Kampfboden; der Rückkehrpunkt `R` liegt **vor** der Arena, außerhalb davon (Lage Handarbeit). Der Importer baut die Arena als **einen** durchlässigen Part je Rechteck mit Tag `BossArena` (Spielcode: „Spieler in der Arena“).
- **Themen-Tor `T`:** nur in der Boss-Ebene, Pflicht dort, **hinter** der Arena (am Ende des Wegs; Lage Handarbeit). Offen oder zu bestimmt der Weltzustand (D-0008), nicht das Level. Der Importer legt über die ganze Gruppe eine unsichtbare Sperre; sie reicht nicht über die Gruppe hinaus. Damit niemand seitlich vorbeiläuft, muss das Level das Tor mit Wänden (`#`) bis an die Gruppe einfassen.
- Alle drei gelten wie `H`, `<`, `>` als Gruppen: getrennte Stellen meldet der Parser mit dem Anfangsfeld jeder Gruppe.

## Bauteile (Modular-Kit)
Der LevelBuilder baut jedes Feld aus Kit-Bauteilen (`src/shared/KitMapping.luau`, `src/server/KitImporter.luau`). Liegt ein Modell mit dem Bauteil-Namen in `ReplicatedStorage.Kit` (Vorrang) oder direkt in `ReplicatedStorage`, wird es geklont; sonst steht ein Platzhalter-Part mit richtiger Größe da. Bauteil-Liste und Regeln für Modelle (Pivot, Maße): `design/tech/architecture.md`, Abschnitt „Modular-Kit“.

| Zeichen | Bauteile (von unten nach oben) |
|---|---|
| `.` | `Floor` |
| `#` | `Floor`, `Wall` |
| `1` bis `9` | `Floor`, `Block1` bis `Block9` |
| `~` | `WaterBed`, `Water` |
| `P` | `PlayerSpawn` (immer zusätzlich eine unsichtbare `SpawnLocation`) |
| `R` | `Floor`, `ReturnPoint` (Tag `ReturnPoint`) |
| `W` | `Floor`, `Waystone` (Tag `Waystone`) |
| `M` | `Floor`, `MonsterSpawn` (Tag `MonsterSpawn`) |
| `H` | `Floor`, `Hort` (Tag `Hort`) |
| `<` | `Floor`, `ExitDown` (Tag `ExitDown`) |
| `>` | `Floor`, `ExitUp` (Tag `ExitUp`) |
| `O` | `Floor`, `Portal` (Tag `Portal`) |
| `T` | `Floor`, `ThemeGate` (Tag `ThemeGate`) |
| `B` | `Floor`, `BossArena` (Tag `BossArena`, ganzes Feld, ein Part je zusammengefasstem Rechteck) |
| `G` | `Floor`, `GatherNode` (Tag `GatherNode`, je Feld ein Part, `gatherNodeFootprint` der Feldkante, `gatherNodeHeight` hoch) |

Spielcode findet Markierungen über `CollectionService:GetTagged(...)`, nicht über Namen.

**Gruppen-Bauteile (`O`, `T`, T-0050):** Liegt ein Kit-Modell `Portal` bzw. `ThemeGate` vor, steht je zusammenhängender Gruppe genau **ein** Modell in der Mitte des umschließenden Rechtecks, mit dem Tag auf dem Modell. Es steht quer zur längeren Seite (bei quadratischen Gruppen quer zur Richtung, in der `P` weiter weg liegt), die Vorderseite zeigt zur Seite von `P`. Es wird gleichmäßig vergrößert, bis es `widthFill` der Gruppenbreite füllt, höchstens `maxScale` (`groupModels` in `data/balance/world.json`; heute Portal 0,75 / 2, Themen-Tor 1 / 4). Ohne Modell bleibt je Feld eine Platzhalter-Platte. Am Themen-Tor kommt in beiden Fällen die Sperre dazu (`ThemeGateBarrier_...`, Tag `ThemeGate`, Höhe `gateBarrierHeight`). Bei offenem Tor verschwinden am Modell die Teile `ThemeGate_DoorL`, `ThemeGate_DoorR` und `ThemeGate_Glow`; der Rahmen bleibt.

**Ebenen-Ausgänge (`<`, `>`, T-0052):** ebenfalls ein Modell je Gruppe (`ExitDown`, `ExitUp`). Die 6 x 6 Studs große Platte wird höchstens 1,25-fach vergrößert (7,5 Studs), bleibt also auch in einer ein Feld breiten Gruppe innerhalb der Gruppenfelder. Beide Pfeile zeigen vom Spielerstart weg. Der Tag sitzt auf dem einen Modell, nicht auf jedem Feld; wertet künftig Spielcode den Ausgang als Bereich aus, braucht er dafür eine eigene Regel.

**Horte (`H`, T-0052):** Mit Kit-Modell `Hort` steht nur auf einem Teil der Felder ein Nest (eines je angefangene `hortNestEveryCells` Felder, heute 6), gleichmäßig verteilt und bei jedem Bau gleich. Die übrigen Felder tragen eine unsichtbare, kollisionsfreie Markierung mit Tag `Hort` und demselben Namensschema; für Spawns und Zählungen ändert sich nichts.

## Sammelstellen (`G`, T-0036)
- Jedes `G` ist ein eigener Part (nie zusammengefasst, auch nicht benachbarte), in Studio Platzhalter-Optik (grüner Brocken, 4 x 4 x 3 Studs); ein Kit-Modell `GatherNode` ersetzt ihn.
- **Linie** (`ore`, `wood`, `herb`, `hide`, `crystal` aus `data/items/materials.json`) bestimmt die Zone in `data/world/layerGather.json` (Rechtecke `c0`/`r0`/`c1`/`r1`, 1-basiert wie im Parser, Feld `line`; bei Überlappung gilt die kleinste Zone, bei gleicher Größe die zuerst genannte). Das Level selbst trägt nur das `G`.
- **Stufe** (`Tier`) ist die Themenstufe der Ebene (Ebenen 1 bis 10 = 1, 11 bis 20 = 2 ...). Entwicklungs-Level (Testwelt) tragen ihre Stufe im Abschnitt `dev` der Datei.
- Ein `G` ohne Zone wird nicht gebaut; der LevelBuilder warnt, `tools/level/check_levels.py` meldet es als Fehler. Ein Level ohne `G` braucht keinen Eintrag.
- Der LevelBuilder legt alle Sammelstellen in den Ordner `Workspace.GatherNodes` mit den Attributen `Line` (string) und `Tier` (number); der GatherService liest nur diese beiden Attribute. Der Ordner existiert immer, auch ohne `G`.
- Platzierung (level-designer): nicht in Engstellen (Sammelstelle belegt die Feldmitte, halbe Feldbreite), nicht auf Wegsteinen, Ausgängen und Händlerplätzen; Dichte laut Einkommensprüfung in `design/systems/items.md`.

**Zusammenfassen:** Der LevelBuilder fasst benachbarte Platzhalter gleicher Art zu einem Part zusammen (`Floor`, `Wall`, `Block1` bis `Block9`, `Water`, `WaterBed`, `BossArena`; höchstens 16 × 16 Felder je Part, `mergeMaxCells`). Namen: `Floor_3_4` (ein Feld) oder `Floor_3_4_5x2` (5 breit, 2 tief ab Spalte 3, Reihe 4). Markierungen und der Spielerstart bleiben je Feld. Kit-Modelle werden nie zusammengefasst. Eine volle 64 × 64-Ebene bleibt so unter dem Ziel von 5000 Instanzen.

Startwerte: `cellSize` 8, `floorThickness` 1, `wallHeight` 12, `stepHeight` 3 Studs; weitere Werte (`waterDepth`, `markerHeight`, `waystoneHeight` ...) stehen in `data/balance/world.json`.

## Testlevel
- `data/levels/testwelt.txt`: Laufen, Springen, Treppe (T-0002); `P`, `.`, `#`, `1`-`3`, dazu sechs Sammelstellen `G` im freien Ostteil (T-0036: 2 x Holz, 2 x Erz, 1 x Kräuter, 1 x Kristall, Stufe 1).
- `data/levels/probeebene.txt`: volle 64 × 64-Ebene (Wald mit 10 % Bäumen, Teichen, Hügeln, Hort, `<` und `>`), erzeugt von `tools/level/make_probeebene.py`; erfüllt die Regeln des Typs `normal`. Nur Messobjekt für das Instanzbudget (402 Instanzen zusammengefasst, 4991 einzeln).
- `data/levels/probewelt.txt`: ein Raum mit jedem Zeichen (Teich, Treppe `1` bis `9`, Hort mit `M`, `R`, `W`, `<`, `>`). Kein echtes Spiellevel und absichtlich nicht regelkonform für einen Ebenentyp (hat `R` und `W` zugleich). Für den Playtest in `data/world/layers.json` `devLevel` auf `"probewelt"` (oder `"probeebene"`) setzen, `buildLayer` bleibt 0.
- `data/levels/wald01_lindenrast.txt` bis `wald10_eichenthron.txt`: die zehn Wald-Ebenen (T-0025), in `data/world/layers.json` eingetragen. Beschreibung je Ebene: `design/levels/wald-ebenen.md`; Gegnerarten je Zone: `data/world/layerMonsters.json` (das Level trägt nur `M`). Erzeugung und Prüfung: `tools/level/make_waldebenen.py`, `tools/level/check_levels.py`. Die Legende selbst blieb unverändert.

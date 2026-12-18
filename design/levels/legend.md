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

| Ebenentyp (`layerKind`) | Ebenen | `R` | `W` | `<` | `>` | `H` |
|---|---|---|---|---|---|---|
| `normal` | alle übrigen (Erkundung, Hort) | - | - | + | + | o |
| `waystone` | 5, 15 ... 95 | - | + | + | + | o |
| `village` | 25 Dorf-Ebenen (x2 bis x9) | + | - | + | + | o |
| `capital` | Hauptstadt x1 (Zugang über Themen-Tor bzw. Portal) | - | + | o | + | - |
| `boss` | x0 (Ausgang nach oben ist das Themen-Tor hinter der Arena) | + | - | + | - | - |

Nicht abgedeckt (kein Zeichen): Portal der Hauptstadt, Themen-Tor, Boss-Arena. Sie bekommen ein Zeichen, wenn ihr Bau-Ticket es braucht.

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

Spielcode findet Markierungen über `CollectionService:GetTagged(...)`, nicht über Namen.

Startwerte: `cellSize` 8, `floorThickness` 1, `wallHeight` 12, `stepHeight` 3 Studs; weitere Werte (`waterDepth`, `markerHeight`, `waystoneHeight` ...) stehen in `data/balance/world.json`.

## Testlevel
- `data/levels/testwelt.txt`: Laufen, Springen, Treppe (T-0002); nur `P`, `.`, `#`, `1`-`3`.
- `data/levels/probewelt.txt`: ein Raum mit jedem Zeichen (Teich, Treppe `1` bis `9`, Hort mit `M`, `R`, `W`, `<`, `>`). Kein echtes Spiellevel und absichtlich nicht regelkonform für einen Ebenentyp (hat `R` und `W` zugleich). Für den Playtest in `LevelBuilder.server.luau` den Namen `LEVEL_NAME` auf `"probewelt"` setzen.

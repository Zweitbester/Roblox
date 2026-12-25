# Wald-Ebenen 1 bis 10 (Thema 1, Der Wispernde Forst)

Level-Dateien: `data/levels/wald01_lindenrast.txt` bis `wald10_eichenthron.txt`, eingetragen in `data/world/layers.json`. Erzeugt von `tools/level/make_waldebenen.py` (Skript = Quelle, Dateien = Ergebnis, reproduzierbar). Prüfung: `C:/Python315/python.exe tools/level/check_levels.py`. Quellen: `design/world/themes/01-waelder.md`, `world-plan.md`, `bestiary.md`, `data/balance/forestMonsters.json`, Legende `legend.md`.

Alle Ebenen sind 64 x 64 Felder (512 x 512 Studs bei `cellSize` 8). Angaben "Spalte/Reihe" sind 1-basiert wie in der Parser-Meldung. `#` heißt seit T-0063 nur noch Kartenrand, Gebäude (Haus, Zelt, Palisade), Arena mit Tor-Gang oder einzelner Baum. Übersichtsbilder mit Gelände und Spawns: `design/levels/preview/` (`tools/level/make_previews.py`).

## Gemeinsame Absicht
- **Offene Ebenen (T-0063, D-0038):** Alles ist begehbar. Gegliedert wird mit Gelände (Stufen, nie mehr als eine je Schritt), einzeln stehenden Bäumen (sperren nur am Stamm) und Wasser.
- **Einführung, Übung, Variation, Test** über die zehn Ebenen: 1 Bewegen/Kampf/Sammeln, 2 erstes Rudel und erster Hort, 3 Gift, erstes Dorf und erstes Räuberlager, 4 Fernkampf und Höhe, 5 Orientierung an Hecken mit Wegstein, 6 Sicht und Licht, 7 Elite-Rotte, 8 Ringe und zweites Dorf, 9 Wege zwischen Kronen, 10 Boss.
- **Spannungskurve:** ruhig (1) - anziehend (2) - Pause im Dorf (3) - Spitze (4) - Verschnaufen am Wegstein (5) - Spitze (6, 7) - Pause im Dorf (8) - Spitze (9) - Höhepunkt (10). Start mindestens 12 Felder, Rückkehrpunkt 10 Felder von jedem Gegner-Spawn.
- **Sichere Ankunft (T-0053):** Beim Ebenenwechsel erscheint man 3 Felder innerhalb von `<` bzw. `>` (`LayerArrival`). Um dieses Feld liegt in Luftlinie mindestens 6,63 Felder (53 Studs) kein `M` und kein `H`: größte Wahrnehmung 30 Studs (Nachtkauz, `forestMonsters.json`) + Körperradius 2 (`combat.json`, `monster.bodyRadius`) + Gruppenstreuung 5 (`encounters.json`, `spawn.groupScatterStuds`) + 16 Studs Puffer (2 Felder, rund 1 s Laufweg zum Umsehen). Wände zählen nicht, weil die Aggro keine Sicht prüft. Die Grenze gilt einheitlich für alle Arten, damit ein Artenwechsel in einer Zone sie nicht bricht; `check_levels.py` rechnet sie aus den Balance-Daten und prüft alle Ebenen.
- **Metriken:** Stufe = Ebenennummer, mindestens die Mindeststufe der Art (Server). Kein Schritt ist höher als eine Stufe (3 Studs); keine Sprünge über Lücken (Handy-tauglich). Kniehohe Hecken und Wälle (1 Stufe) werden mit dem normalen Sprung genommen.
- **Hort-Regel:** `M` im Hort ersetzt `H`; der Hort bleibt auch ohne die `M`-Felder ein zusammenhängender Bereich.

## Lebensräume der Gegner
Quelle: `tools/level/habitats.py` (Siedlungen, Lager, Wege, Pilz- und alte Haine je Ebene), Prüfung: `tools/level/check_habitats.py`. Kein Spawn in einer Siedlung oder näher als 3 Felder an ihrem Rand. Niedrigere Arten dürfen höher stehen, nie umgekehrt. Horte sind gesetzte Nester und nur an die Siedlungsregel gebunden.

| Art | Lebensraum | Nie in |
|---|---|---|
| Dornenhase | Wiese, lichter Wald | Lager, tiefem Wald |
| Wurzelkriecher | Wald (licht oder tief), Fels | Lager |
| Waldräuber | Räuberlager, Wegnähe (bis 4 Felder) | tiefem Wald |
| Grauwolf | Wald (licht oder tief) | Lager |
| Sporling | Pilzhain (Ebene 3 außerhalb des Walls, Ebene 8 Osthälfte) | Lager |
| Hornkeiler | Wasser, tiefer Wald, Fels | Lager |
| Baumhexe | alter Hain (Steinringe, Ebene 8) | Lager |
| Nachtkauz | tiefer Wald, Fels, Hain | Lager |
| Rindenwächter | tiefer Wald, Fels, Hain | Lager |
| Glühwisp | Wasser, tiefer Wald, Hain | Lager |

## Zahlen (`check_levels.py`, `check_colliders.py`)
| Ebene | Level | `M` | `H` | Arten an `M` |
|---|---|---|---|---|
| 1 | wald01_lindenrast | 7 | 0 | Dornenhase, Wurzelkriecher |
| 2 | wald02_birkenallee | 20 | 22 | Dornenhase, Grauwolf, Wurzelkriecher |
| 3 | wald03_pilzgrund | 15 | 36 | Sporling, Waldräuber, Wurzelkriecher, Dornenhase |
| 4 | wald04_raeuberschlucht | 12 | 64 | Waldräuber, Grauwolf, Hornkeiler, Wurzelkriecher |
| 5 | wald05_dornenhecken | 14 | 0 | Dornenhase, Wurzelkriecher, Grauwolf, Rindenwächter |
| 6 | wald06_nachtforst | 15 | 45 | Grauwolf, Glühwisp, Nachtkauz, Wurzelkriecher |
| 7 | wald07_keilersuhle | 14 | 68 | Hornkeiler, Grauwolf, Dornenhase, Wurzelkriecher |
| 8 | wald08_hexenhain | 15 | 36 | Baumhexe, Glühwisp, Sporling, Grauwolf, Wurzelkriecher |
| 9 | wald09_wipfelweg | 15 | 41 | Waldräuber, Nachtkauz, Rindenwächter, Grauwolf |
| 10 | wald10_eichenthron | 8 | 0 | Rindenwächter, Wurzelkriecher, Glühwisp |

Instanzen: höchstens 2672 je Ebene, Welt höchstens 19 554 (Grenze 20 000).

## Die Ebenen
| Ebene | Aufbau (Charakter) | Weg | Gefahren und Lage |
|---|---|---|---|
| 1 Lindenrast | Stadt mit Palisade (drei Tore) und Häusern, ringsum lichter Wald, Übungshügel im Süden | Südtor zur Übungswiese, Ost zum Ausgang, West in den Sammelwald | Drei Übungshasen hinter dem Südtor, zwei Hasen am Ostweg, Wurzelkriecher in den Südecken. In der Stadt nichts |
| 2 Birkenallee | Gerade Allee mit Birkenstämmen, dichter Birkenwald, Wolfsbau in einer Felsmulde (Zugang Süd) | Geradeaus, Abstecher in Hain und Lichtungen | Hasen und Wölfe über beide Hälften, Wolfsrudel am Bau |
| 3 Pilzgrund | Krater mit Dorf Moosbruck und Ringwall, außen Pilzwald; Räuberlager (vier Zelte) im Südosten am Ostweg | West nach Ost über den Wall | Sporlinge im ganzen Pilzwald, Räuber nur im Lager, Dorf frei |
| 4 Räuberschlucht | Gewundener Talgrund (Kies) zwischen begehbaren Felsterrassen (1-2-2-1), dahinter Bergwald, Lager im Kessel | Dem Talgrund folgen oder über die Terrassen abkürzen | Räuber im Lager und am Weg, Wölfe und Hornkeiler im Bergwald |
| 5 Dornenhecken | Kniehohe Hecken (1 Stufe) als offenes Labyrinth, Wegstein-Lichtung in der Mitte | Durch die Lücken oder über die Hecken | Hasen und Wurzelkriecher überall, Rindenwächter nahe der Mitte |
| 6 Nachtforst | Dunkler Wald, sechs Lampenlichtungen, Moortümpel, Felsbuckel, Kauzhorst im Nordosten | Von Lampe zu Lampe | Käuze und Wisps im tiefen Wald und an den Tümpeln, Lampen bleiben frei |
| 7 Keilersuhle | Offene Schlammarena mit Tümpeln, Hügeln und wenigen toten Bäumen, Wald am Rand | Quer durch die Suhle | Hornkeiler an den Tümpeln, Wölfe und Hasen am Waldrand, Hort im Süden |
| 8 Hexenhain | Weiler Eulenhalt mit Plattformen und Hütten, östlich drei niedrige Steinringe mit Menhiren und Bannsteinen | West nach Ost, durch die Ringlücken oder über die Wälle | Hexen, Wisps und Sporlinge im Hain, Wölfe nördlich und südlich des Dorfs |
| 9 Wipfelweg | Bohlenwege und Plattformen (zu ebener Erde), eingefasst von begehbaren Kronenhügeln, alte Bäume, Kronenstufen, Harzbaumnest | Den Bohlen folgen oder über die Kronen abkürzen | Räuber in den Ausguck-Lagern (Plattform E und F), Käuze und Wächter im Kronenwald |
| 10 Eichenthron | Offener Wald um die Wurzelarena; umwandet nur Arena und Tor-Gang | `<` -> Rückkehrpunkt -> Südtor -> Arena -> Nordgang -> Themen-Tor | Wächter, Kriecher und Wisps abseits des Zugangs |

## Sammelstellen (`G`, T-0036 Teil c)
Zeichen `G`, Zonen und Linien in `data/world/layerGather.json` (erzeugt von `make_waldebenen.py`, Tabelle `GATHER`; `dev` bleibt unberührt). Alle Ebenen haben Themenstufe 1 (Stufe-1-Rohstoffe: Raseneisen, Birkenholz, Heilkraut, Bernstein). Dichte: 11 bis 16 Stellen je Ebene; bei 180 s Erneuerung reichen sie für rund 15 Stellen pro Stunde (`items.md`), ohne dass ein Spieler auf eine Erneuerung warten muss. Regeln beim Setzen: nur Bodenfeld `.`, vom Start erreichbar, 3 Felder Abstand zu anderen `G`, 5 vom Start `P`, 4 von `<` `>` `R`, 2 von `M` und `H`; eine Sammelstelle darf nie einen Weg abschneiden (Gehbarkeit mit `G` als Hindernis wird geprüft). Keine `G` in Städten und Dörfern, in der Boss-Arena und hinter ihr. Häute (`hide`) fallen von Gegnern und haben keine Sammelstelle.

| Ebene | Holz | Erz | Kräuter | Kristall | Summe | Ort |
|---|---|---|---|---|---|---|
| 1 | 7 | 4 | 3 | 2 | 16 | Sammelwald West (Holz), Übungswiese Süd (Erz), Ostwald |
| 2 | 6 | 5 | 3 | 2 | 16 | Allee West (Holz), Allee Ost und Wolfsbau-Vorplatz (Erz), Birkenhain, Kräuterlichtung Süd |
| 3 | 3 | 3 | 6 | 2 | 14 | Außenwald um das Dorf (Pilzkräuter), Ostrand |
| 4 | 3 | 5 | 2 | 2 | 12 | Zugang und Südschlucht (Erz), erste Schlucht (Holz), Bogen (Kristall) |
| 5 | 3 | 3 | 4 | 2 | 12 | Labyrinth: Kräuter Nord, Holz Südwest, Erz Südost, Kristall Mittelband |
| 6 | 3 | 3 | 4 | 3 | 13 | Holz Nordwest, Erz Südwest, Kristall Nordost, Kräuter Südost |
| 7 | 3 | 3 | 4 | 3 | 13 | Rand West (Holz) und Ost (Erz), Arena Nord (Kräuter) und Süd (Kristall, riskant) |
| 8 | 4 | 3 | 3 | 3 | 13 | Waldstreifen Nord (Holz) und Süd (Kräuter), Steinringe (Erz West, Kristall Ost); Weiler frei |
| 9 | 4 | 5 | 2 | 3 | 14 | Plattformen A, B, C, D, E, F (nicht auf den Brücken) |
| 10 | 3 | 3 | 3 | 2 | 11 | Nur Zugangsbereich südlich der Wurzelwand; Arena und Bereich dahinter frei |

Anfänger-Versorgung: Ebene 1 und 2 haben zusammen 11 Holz- und 9 Erzstellen, genug für Barren und Bretter (Werkzeug: 3 Barren + 1 Brett) für Schmied und Lederer.

## Dienste und Gegnerzonen (T-0037)
**Händler und Werkbänke** stehen in `data/world/layerNpcs.json` (erzeugt von `make_waldebenen.py`, Spalte/Reihe 1-basiert, Weltposition = Feldmitte). Ebene 1 (Lindenrast): Händlerin Tilda `lindenrast.kraemer` Spalte 44/Reihe 14 vor ihrem Haus (NO, Hausblock Spalte 42-46/Reihe 9-12), Werkbänke `schmied.esse` 21/30 und `lederer.gerbtisch` 23/30 auf dem Handwerksplatz südlich des SW-Hauses (Spalte 19-23, Reihe 25-28). Alle drei auf freiem Boden, abseits der Straße (Reihe 19-22) und mindestens 8 Felder vom Start (32/30). `dev.testwelt`: Händlerin 6/3, Esse 6/2, Gerbtisch 7/2 (heutige Weltpositionen zurückgerechnet; die Werkbank-Z-Koordinate -40 liegt zwischen Reihe 1 und 2, daher Reihe 2). Moosbruck (3) und Eulenhalt (8) haben keinen Eintrag: Kräuter- und Jägerhändler sind in `vendors.json` nicht definiert, der "einfache Handwerksplatz" nennt keine der beiden MVP-Stationen, und beide Dörfer sind erobert zu werden vorgesehen (Dienste hängen am Eroberungsstand, Folge-Ticket). Alle anderen Ebenen: keine Dienste.

**Gegnerzonen (T-0063):** Je `M` eine 1 x 1-Zone mit genau einer Art (keine Überlappungen, B-0002). Platzierung nach Lebensraum, siehe oben.

## Offene Punkte
- Fluchzonen, Dornen- und Brandschaden, Wind, Nacht und Nebel brauchen Umwelt-/Wetterlogik (gameplay-programmer); das Level liefert dafür nur Ort (Ebene 5, 6, 8, 9).
- Lampen/Bannsteine (Ressourcenpunkte sind seit T-0036 das Zeichen `G`) (Ebene 6, 8): Folge-Ticket für systems-programmer und Legende.
- 3d-artist: Bauteile `Wall` in Varianten Baum, Fels, Hecke, Palisade, Hauswand (Wand ist heute eine Art); `Water` als Schlamm (Ebene 7); Block-Optik für Randwall (3), Felsvorsprung (4), Baumkrone/Brücke (9), Bannstein (8).

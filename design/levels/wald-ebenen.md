# Wald-Ebenen 1 bis 10 (Thema 1, Der Wispernde Forst)

Level-Dateien: `data/levels/wald01_lindenrast.txt` bis `wald10_eichenthron.txt`, eingetragen in `data/world/layers.json`. Erzeugt von `tools/level/make_waldebenen.py` (Skript = Quelle, Dateien = Ergebnis, reproduzierbar). Prüfung: `C:/Python315/python.exe tools/level/check_levels.py`. Quellen: `design/world/themes/01-waelder.md`, `world-plan.md`, `bestiary.md`, `data/balance/forestMonsters.json`, Legende `legend.md`.

Alle Ebenen sind 64 x 64 Felder (512 x 512 Studs bei `cellSize` 8). Angaben "Spalte/Reihe" sind 1-basiert wie in der Parser-Meldung. `#` heißt je nach Ort Baum, Fels, Hecke oder Hauswand.

## Gemeinsame Absicht
- **Einführung, Übung, Variation, Test** über die zehn Ebenen: 1 Bewegen/Kampf/Sammeln, 2 erstes Rudel und erster Hort, 3 Gift und erstes Dorf, 4 Fernkampf und Höhe, 5 Orientierung (Labyrinth) mit Wegstein, 6 Sicht und Licht, 7 Elite-Rotte, 8 Fluchzonen-Ringe und zweites Dorf, 9 Vertikalität, 10 Boss.
- **Spannungskurve:** ruhig (1) - anziehend (2) - Pause im Dorf (3) - Spitze (4) - Verschnaufen am Wegstein (5) - Spitze (6, 7) - Pause im Dorf (8) - Spitze (9) - Höhepunkt (10). Auf jeder Dorf- und Wegstein-Ebene ist der Start sicher; Gegner stehen mindestens 12 Felder (96 Studs) vom Start, 10 vom Rückkehrpunkt.
- **Sichere Ankunft (T-0053):** Beim Ebenenwechsel erscheint man 3 Felder innerhalb von `<` bzw. `>` (`LayerArrival`). Um dieses Feld liegt in Luftlinie mindestens 6,63 Felder (53 Studs) kein `M` und kein `H`: größte Wahrnehmung 30 Studs (Nachtkauz, `forestMonsters.json`) + Körperradius 2 (`combat.json`, `monster.bodyRadius`) + Gruppenstreuung 5 (`encounters.json`, `spawn.groupScatterStuds`) + 16 Studs Puffer (2 Felder, rund 1 s Laufweg zum Umsehen). Wände zählen nicht, weil die Aggro keine Sicht prüft. Die Grenze gilt einheitlich für alle Arten, damit ein Artenwechsel in einer Zone sie nicht bricht; `check_levels.py` rechnet sie aus den Balance-Daten und prüft alle Ebenen.
- **Metriken:** Stufe = Ebenennummer (Server). Höhenunterschiede sind nie größer als eine Stufe (3 Studs) je Schritt, Treppen immer 1-2-3; keine Sprünge über Lücken (Handy-tauglich). Die Erreichbarkeit prüft `check_levels.py` (Gehen mit höchstens 1 Stufe Höhenunterschied, Wasser watbar).
- **Hort-Regel:** `M` im Hort ersetzt `H`; der Hort bleibt auch ohne die `M`-Felder ein zusammenhängender Bereich (Ring bzw. Rand).
- **Gegnerarten je Zone** stehen in `data/world/layerMonsters.json` (Rechtecke mit Arten); das Level selbst trägt nur `M`.

## Zahlen (Prüfskript, Zusammenfassen wie `CellMerge`, Budget unter 5000)
| Ebene | Level | Typ | Instanzen | einzeln | `M` | `H` |
|---|---|---|---|---|---|---|
| 1 | wald01_lindenrast | capital | 313 | 4888 | 7 | 0 |
| 2 | wald02_birkenallee | normal | 573 | 5241 | 20 | 22 |
| 3 | wald03_pilzgrund | village | 571 | 5430 | 15 | 36 |
| 4 | wald04_raeuberschlucht | normal | 170 | 7441 | 12 | 64 |
| 5 | wald05_dornenhecken | waystone | 291 | 5511 | 14 | 0 |
| 6 | wald06_nachtforst | normal | 658 | 5413 | 15 | 41 |
| 7 | wald07_keilersuhle | normal | 553 | 5230 | 14 | 68 |
| 8 | wald08_hexenhain | village | 417 | 5033 | 15 | 36 |
| 9 | wald09_wipfelweg | normal | 142 | 7398 | 15 | 41 |
| 10 | wald10_eichenthron | boss | 370 | 5423 | 8 | 0 |

(`M`- und `H`-Felder zählen je Feld einzeln und sind in den Instanzen enthalten.)

---

## Ebene 1 - Lindenrast-Lichtung (Hauptstadt, Tutorial)
- **Aufbau:** Holzpalisade (Spalte 17-48, Reihe 7-33) mit drei Toren. In der Stadt: Marktplatz mit Portal `O` (Spalte 32-33, Reihe 12-13), Wegstein `W` (29/16), Häuser für Gilde (NW), Händlerin Tilda (NO), Handwerksplätze (SW), Handelskontor (SO). Spielerstart `P` (32/30) innen am Südtor. Kein `<` (Hauptstadt, Zugang über Portal), Ausgang `>` am Ostrand (Spalte 64, Reihe 19-22).
- **Weg:** Süd durch das Tor zur Übungswiese; Ost zum Ausgang; West in den Sammelwald (Sackgasse mit Holz und Heilkraut).
- **Gefahren:** In der Stadt keine. Die drei Dornenhasen für die Tutorial-Schritte "Ziel" und "Angriff" stehen direkt hinter dem Südtor (Spalte 29/38, 35/39, 31/43), etwa 8 bis 13 Felder vom Start und in Sichtweite. Wurzelkriecher am Wiesenrand, 2 Grauwölfe am Weg zum Ausgang (Spalte 52/19 und 54/22: 4 Felder östlich des Osttors und außer Reichweite der Ankunft am `>`).
- **Unterschiede:** L offene Lichtung mit drei kurzen Pfaden; W heller Tag; Z Tutorial und Stadt (Dienste, Portal, Wegstein); G nur Einsteigergegner. Übungshügel (Stufe 1 und 2, Spalte 36-41, Reihe 40-45) für den Sprungschritt.

## Ebene 2 - Birkenallee (Hort Wolfsbau)
- **Aufbau:** Lange, gerade Allee (Reihe 29-36, über die ganze Breite) mit Birkenstämmen am Rand, dichter Wald dahinter. Vier Abzweige: zwei nach Norden (Birkenhain, Rudel-Lichtung), zwei nach Süden (Kräuterlichtung, Wolfsbau).
- **Weg:** `<` (Spalte 1, Reihe 31-34) nach `>` (Spalte 64) einfach geradeaus; die Abzweige sind optional.
- **Gefahren:** Dornenhasen und Wurzelkriecher in der Allee, erstes Grauwolf-Rudel (2 bis 3) in den Lichtungen und in der Allee. Die letzten rund 10 Felder vor `>` sind frei (Ankunft). Hort Wolfsbau (Spalte 28-33, Reihe 53-56, klein, 22 Felder) am Ende des Südabzweigs, von Felsen umringt (zwei Zugänge).
- **Unterschiede:** L lineare Allee mit Abzweigen; W Morgennebel (Sichtweite mittel, Wetter-System); G erstes Rudel; Z Hort Wolfsbau.

## Ebene 3 - Pilzgrund (Dorf Moosbruck)
- **Aufbau:** Krater um die Mitte: Becken (Radius 14 Felder) mit Dorf, umgeben von einem Randwall aus Blöcken 1-2-3-2-1 (begehbar). Außen Wald mit Pilzkappen (2 x 2, Stufe 1). Dorf mit 9 Häusern, Marktplatz; östlicher Dorfplatz (Spalte 38-43, Reihe 30-35) ist die Hort-Zone `H` (Sporenmutter Ilzwe nach Eroberung).
- **Weg:** `<` (Spalte 1) und Start (4/32), Rückkehrpunkt `R` (7/35) am Eingang, durch den Wald über den Randwall ins Becken; `>` im Osten.
- **Gefahren:** Nur außerhalb des Walls: Sporlinge (Giftwolken, Heilen), Wurzelkriecher, Waldräuber. Im Dorf keine `M`. Die zwei Sporling-Spawns am Ostweg (Spalte 57/26 und 59/39) liegen seitlich des Wegs, damit die Ankunft am `>` frei bleibt.
- **Unterschiede:** L tiefe Senke mit Ringwall (Höhenstufen); U Sporenwolken, Sichtminderung; R Leuchtpilze, Sporenstaub; Dorf mit Gilden-Aushang und Kräuterhändler.

## Ebene 4 - Räuberschlucht (Hort Räuberlager)
- **Aufbau:** Enge Schlucht (6 Felder breit, Wände ringsum), vier Abschnitte: Zugang, Nord-Süd-Schlucht, Bogen zum Lagerkessel, Südschlucht zum Ausgang. Felsvorsprünge (Stufe 3) mit Treppen (1-2-3, "Leitern") am Rand der beiden Schluchten als Flankenwege.
- **Weg:** `<` (Spalte 1, Reihe 7-10) bis `>` (Spalte 64, Reihe 52-55) sind ein einziger Pfad.
- **Gefahren:** Waldräuber (Fernkampf) in jedem Abschnitt, Grauwölfe im Bogen und Lager, ein Hornkeiler (Elite) in der Südschlucht. Räuberlager (Hort, 64 Felder um ein Lagerfeuer, Zelte an den Ecken) mitten im Kessel: Gegner schießen von vorn, Weg führt am Lager vorbei, Räumen ist optional (Gilden-Auftrag).
- **Unterschiede:** L enge Schlucht mit Ebenen und Leitern; G fernkampflastig, Elite; Z Räuberlager ausheben; Ressourcen Leder, Roheisen.

## Ebene 5 - Dornenhecken (Wegstein-Ebene)
- **Aufbau:** Heckenlabyrinth aus 21 x 21 Zellen (Gang 2 Felder breit, Hecke 1 Feld) mit etwa 22 Zusatzdurchgängen (Schleifen). Mitte: Wegstein-Lichtung (8 x 8 Felder, Spalte 29-36, Reihe 29-36) mit `W` (32/32).
- **Weg:** Start `P` (3/2) oben links mit `<` (Spalte 1, Reihe 2-3), Ausgang `>` unten rechts (Spalte 64, Reihe 62-63); die Mitte liegt auf dem Weg, ist aber nur ein Umweg wert, wenn der Spieler sie finden will.
- **Gefahren:** Dornenhasen und Wurzelkriecher in den Gängen (Hinterhalt an Ecken), zwei Rindenwächter (rüstungsstark, langsam) auf der Wegstein-Lichtung. Hecken verletzen bei Berührung und sind brennbar (Umwelt-System, noch nicht umgesetzt: bis dahin nur Wand).
- **Unterschiede:** L Labyrinth (einziges Ebene mit Gangbreite 2); U Dornen und Feuer; R Beeren, Holz; Z Wegstein finden und freischalten.

## Ebene 6 - Nachtforst (Hort Kauzhorst)
- **Aufbau:** Dichter Wald (30 % Bäume), sechs Lampenlichtungen (Radius 4: Spalte 9/42, 21/53, 31/37, 25/19, 41/11, 47/49) auf zwei Wegen von `<` (Spalte 1, Reihe 41-44) nach `>` (Spalte 64, Reihe 31-34). Kauzhorst: große Lichtung (Radius 8) im Nordosten (Spalte 49-57, Reihe 15-23) mit Hort-Scheibe und Horstbaum in der Mitte.
- **Weg:** Von Lampe zu Lampe; der Nordweg führt am Kauzhorst vorbei, der Südweg ist ruhiger.
- **Gefahren:** Nacht (kleine Sicht), Nachtkäuze (Sturzflug), Glühwisps (Fernkampf), Grauwölfe. Lampenlichtungen und Bereich 6 Felder darum ohne `M` (Rastzonen, Z: Lampen anzünden).
- **Unterschiede:** W Nacht, Sicht klein; G Flug- und Geisterfeinde; Z Lampen anzünden, Hort; R Leuchtpilze, Federn.

## Ebene 7 - Keilersuhle (Hort Keilerrotte)
- **Aufbau:** Große Schlammarena (Spalte 12-55, Reihe 9-57) ohne Bäume: sechs Tümpel `~` (Wasser = Schlamm, watbar, bremst; 398 Felder), drei Hügel (Stufe 1-3), im Süden-Mitte der Hort (Spalte 35-44, Reihe 37-43, 68 Felder) mit zwei Spawns. Zufahrten (6 Felder breit) von West und Ost.
- **Weg:** Gerade durch die Arena (offen, Sicht frei) oder um die Tümpel.
- **Gefahren:** 3 Hornkeiler (Elite, Ansturm), Grauwölfe, Dornenhasen; keine Deckung, Ansturm-Linien sind lang.
- **Unterschiede:** L Schlammarena mit Hügeln; U Schlamm bremst; Z Jagdevent auf die Rotte, Hort Keilerrotte (Brut); R Keilerhauer, Leder.

## Ebene 8 - Hexenhain (Dorf Eulenhalt)
- **Aufbau:** Westen: Weiler Eulenhalt (Spalte 4-25, Reihe 15-51) mit vier Baumhaus-Plattformen (Stufe 2, Treppe 1), sechs Hütten, Lichtung mit Hort-Zone `H` (Spalte 18-23, Reihe 30-35, Rudelherr Scharfzahn). Osten: drei konzentrische Steinringe (Radius 6, 12, 18 um Spalte 45/Reihe 33) mit versetzten Lücken und vier Bannstein-Säulen (Stufe 3, Spalte 36/33, 54/33, 45/18, 45/48).
- **Weg:** `<` (Spalte 1), Start (4/32), `R` (7/34) -> durch das Dorf -> Außenring-Lücke West -> um den Ring herum (Band 12-18 Felder) -> Außenring-Lücke Ost -> `>` (Spalte 64). Die inneren Ringe sind Umwege mit den Bannsteinen.
- **Gefahren:** Baumhexen (Wurzeln, Heilfluch), Glühwisps, Sporlinge in den Ringen; Grauwölfe nördlich und südlich des Dorfs. Fluchzonen (Heilung -50 %) sind noch keine Kartenzeichen (Folge-Ticket).
- **Unterschiede:** L konzentrische Steinringe; U Fluchzonen; Z 4 Bannsteine zerstören; G Hexen und Geister statt Tiere; Dorf mit Jägerhändler und Rastplatz.

## Ebene 9 - Wipfelweg (Hort Harzbaumnest)
- **Aufbau:** Netz aus Plattformen (8 bis 11 Felder) und Hängebrücken (3 Felder breit, 8 bis 10 lang) in den Baumkronen; ringsum Blattwand `#`. Hauptweg von `<` (Spalte 1, Reihe 31-34): Plattform A -> Brücke -> Plattform B (Mitte) -> Südbrücke -> Plattform E -> Brücke -> Plattform F -> Rampe -> `>` (Spalte 64, Reihe 48-51). Nordast: Brücke -> Plattform C -> Brücke -> Plattform D mit Harzbaum (Spalte 51-57, Reihe 9-16). Ostast: Kronenstufen (Stufe 1, 2, 3 nebeneinander, Spalte 38-47, Reihe 30-35) als Treppe zur Aussichtskrone.
- **Gefahren:** Waldräuber auf den Plattformen, Nachtkäuze (Luft), Rindenwächter; Wind und Regen (Rutsch, Wetter-System). Hort (Harzbaumnest, 41 Felder) als Ring um den Stamm, Insekten und Rindenwächter.
- **Unterschiede:** L Baumkronen, Brücken, Treppen nach oben; W Wind und Regen; G Luftangriffe; Z Harzbaumnest.
- **Hinweis:** Es gibt kein Zeichen für "Abgrund". Wo Brücken enden, ist `#`. Ein Fallen vom Weg wäre ein Folge-Ticket (neues Zeichen).

## Ebene 10 - Eichenthron (Boss Urahn Knorrmahd)
- **Aufbau:** Zugangsweg von `<` (Spalte 1, Reihe 53-56) nach Osten, dann Nordweg (6 breit) zum Rückkehrpunkt `R` (33/38). Eine Wurzelwand quer über die Karte (Reihe 36-37) lässt nur das Südtor (Spalte 31-35) offen. Dahinter die runde Arena (Radius 11 Felder = 88 Studs, `B` 358 Felder) mit sechs Wurzelhindernissen (2 x 2 `#`), Mittelpunkt Spalte 33/Reihe 23 (`layerMonsters.json` -> `arena`). Nordtor, Gang und Themen-Tor `T` (Spalte 31-34, Reihe 3-4) hinter der Arena; zum `T` führt nur der Weg durch die Arena. Eine drei Felder tiefe Tor-Wand (Reihe 2-4) quer über den Nordrand fasst das Tor ein (T-0052): Nur durch `T` kommt man in die Nische dahinter (Spalte 31-34, Reihe 2), den Platz für den späteren Übergang ins nächste Thema. `check_levels.py` prüft das (`check_gate`). Kein `>`.
- **Gefahren:** Zugang mit 3 Rindenwächtern und 3 Wurzelkriechern (Warm-up vor `R`), Glühwisps am Anfang. Boss in drei Phasen; Adds (Brutwelle) kommen über den Arenarand (Server).
- **Unterschiede:** L runde Arena mit Wurzelhindernissen und Tor-Gang; Z Bosskampf, Rückkehrpunkt, Themen-Tor; U Wurzelstöße; G Adds (Rindenwächter, Wurzelkriecher, Glühwisp).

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

**Gegnerzonen (B-0002):** Jede Zone ist das Hüllrechteck der M-Felder einer Gruppe; gewinnt an einem M eine andere (kleinere) Zone, bekommt es eine eigene 1 x 1-Zone. `count` ist die Zahl der zugeordneten M. `check_levels.py` meldet gleich große, sich überlappende Zonen als Fehler. Arten je Ebene (M-Felder außerhalb des Horts): 1 Dornenhase 3, Wurzelkriecher 2, Grauwolf 2; 2 Dornenhase 6, Grauwolf 8, Wurzelkriecher 4; 6 Grauwolf 5, Glühwisp 4, Nachtkauz 3; 7 Hornkeiler 3, Grauwolf 5, Dornenhase 4; 8 Baumhexe 4, Glühwisp 4, Sporling 3, Grauwolf 4; 10 Rindenwächter 3, Wurzelkriecher 3, Glühwisp 2 (Ebene 3, 4, 5, 9 unverändert bis auf Randfälle).

## Offene Punkte
- Fluchzonen, Dornen- und Brandschaden, Wind, Nacht und Nebel brauchen Umwelt-/Wetterlogik (gameplay-programmer); das Level liefert dafür nur Ort (Ebene 5, 6, 8, 9).
- Kein Zeichen für Abgrund oder Fallzone (Ebene 9), Lampen/Bannsteine (Ressourcenpunkte sind seit T-0036 das Zeichen `G`) (Ebene 6, 8): Folge-Ticket für systems-programmer und Legende.
- 3d-artist: Bauteile `Wall` in Varianten Baum, Fels, Hecke, Palisade, Hauswand (Wand ist heute eine Art); `Water` als Schlamm (Ebene 7); Block-Optik für Randwall (3), Felsvorsprung (4), Baumkrone/Brücke (9), Bannstein (8).

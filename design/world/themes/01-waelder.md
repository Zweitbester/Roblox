# Thema 1 – Wälder: Der Wispernde Forst (Ebenen 1-10, Stufe 1-10)

**Stimmung:** Vertraut, grün, erst freundlich, später verwunschen. Lernkurve: Kampf, Sammeln, Handwerk, Wegsteine.
**Leitfamilien:** Waldtiere, Pflanzenwesen, Pilzvolk, Räuber, Waldgeister.
**Crafting-Ressourcen des Themas:** Holz, Birkenrinde, Heilkraut, Leuchtpilz, Sporenstaub, Leder, Keilerhauer, Harz, Hexenmoos.

**Rohstofflinien (Stufe 1, T-0013):** Erz Raseneisen, Holz Birkenholz, Kräuter Heilkraut, Häute Keilerhaut, Kristalle Bernstein (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).
**Aspekt-Kürzel:** L Layout, U Umwelt/Gefahr, W Wetter/Zeit, R Ressourcen, G Gegnermix, Z Ziel/Event.

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 1 | Lindenrast-Lichtung | L: offene Lichtung, 3 kurze Pfade; W: heller Tag; Z: Tutorial (Bewegen, Kampf, Sammeln), Stadt | Dornenhase, Wurzelkriecher, Grauwolf (Stadtrand) | Hauptstadt Lindenrast (Portal) | Holz, Heilkraut |
| 2 | Birkenallee | L: lange lineare Allee mit Abzweigen; W: Morgennebel (Sicht mittel); G: erstes Rudel | Dornenhase, Grauwolf, Wurzelkriecher | Hort: Wolfsbau (klein) | Birkenrinde, Heilkraut |
| 3 | Pilzgrund | L: tiefe Senken, Höhlenbögen; U: Sporenwolken (Gift-Dauerschaden, Sicht-); R: Pilze | Sporling, Wurzelkriecher, Waldräuber | Dorf: Moosbruck | Leuchtpilz, Sporenstaub |
| 4 | Räuberschlucht | L: enge Schlucht mit Ebenen und Leitern; G: Fernkampf-lastig; Z: Räuberlager ausheben | Waldräuber, Grauwolf, Hornkeiler (Elite) | Hort: Räuberlager (Menschen, kein Nachwuchs) | Leder, Roheisen |
| 5 | Dornenhecken | L: Heckenlabyrinth; U: Dornen verletzen bei Berührung, Hecken brennbar; R: Beeren; Wegstein | Dornenhase, Wurzelkriecher, Rindenwächter | – | Dornenbeere, Holz |
| 6 | Nachtforst | W: Nacht, Sicht klein, Lampenlichtungen als Rastzonen; G: Flug- und Geisterfeinde; Z: Lampen anzünden | Nachtkauz, Glühwisp, Grauwolf | Hort: Kauzhorst | Leuchtpilz, Federn |
| 7 | Keilersuhle | L: Schlammarena mit Hügeln; U: Schlamm bremst; Z: Jagdevent auf Rotte | Hornkeiler, Grauwolf, Dornenhase | Hort: Keilerrotte (Brut) | Keilerhauer, Leder |
| 8 | Hexenhain | L: konzentrische Steinringe; U: Fluchzonen (Heilung -50 %); Z: 4 Bannsteine zerstören | Baumhexe, Glühwisp, Sporling | Dorf: Eulenhalt | Hexenmoos, Sporenstaub |
| 9 | Wipfelweg | L: Baumkronen, Hängebrücken, Sprungpassagen; W: Wind und Regen (Rutsch); G: Luftangriffe | Nachtkauz, Waldräuber, Rindenwächter | Hort: Harzbaumnest (Insekten, Harz) | Harz, Federn |
| 10 | Eichenthron | L: runde Arena mit Wurzelhindernissen; Z: Bosskampf in 3 Phasen; U: Wurzelstöße | Rindenwächter, Wurzelkriecher, Glühwisp (Adds) | **Boss: Urahn Knorrmahd** | Seltenes Holz, Heilkraut-Elixier |

## Siedlungen (D-0008)

**Hauptstadt Lindenrast** (Ebene 1): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Moosbruck | 3 | Pilzdorf in einer Senke, weiche Dächer aus Moos | Gilden-Aushang, Kräuterhändler, Heilbett, Handwerksplatz (einfach) | Pilzvolk (Sporling) | Sporenmutter Ilzwe |
| Eulenhalt | 8 | Baumhaus-Weiler an einer Lichtung am Rand des Hexenhains | Gilden-Aushang, Jägerhändler, Rastplatz | Waldtiere (Grauwolf) | Rudelherr Scharfzahn |

**Erobernde Familien des Themas:** Waldtiere (Grauwolf, Hornkeiler), Pilzvolk (Sporling). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

# Thema 8 – Höhlen: Die Tiefen (Ebenen 71-80, Stufe 71-80)

**Stimmung:** Dunkel, eng, hallend. Lichtquellen sind Ressource; Echo und Einstürze; Magma und Pilze in der Tiefe.
**Leitfamilien:** Fledertiere, Steinwesen, Pilzwesen, Schattenwesen, Grubenräuber, Echogeister.
**Crafting-Ressourcen:** Tropfstein, Leuchtkristall, Höhlenpilz, Fledermausflügel, Tiefenerz, Edelsteinrohling, Magmakern, Schattenfaser, Silberschlamm.

**Rohstofflinien (Stufe 8, T-0013):** Erz Tiefenerz, Holz Pilzstamm, Kräuter Höhlenpilz, Häute Flughaut, Kristalle Leuchtkristall (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 71 | Tiefenlicht | L: Kristallkaverne, Stadt; W: Leuchtkristalle statt Sonne; Z: Hub, Edelsteinschleifer | Leuchtmade, Schreiflügler, Kalkkriecher (nur Rand) | Hauptstadt Tiefenlicht (Portal) | Leuchtkristall, Tropfstein |
| 72 | Tropfsteinhalle | L: weite Halle; U: Tropfsteine fallen (Vorwarnung); G: Nahkampf | Kalkkriecher, Schreiflügler, Blindmolch | Dorf: Tropfenheim | Tropfstein, Fledermausflügel |
| 73 | Fledermausschlot | L: vertikaler Schacht, Spiralweg; G: Luftangriffe; Z: Schlot erklimmen | Schreiflügler, Hallgeist, Grubenräuber | Hort: Fledermauskolonie | Fledermausflügel, Tiefenerz |
| 74 | Unterirdischer Strom | L: Flussgang, Stege und Boote; U: Strömung zieht mit; G: Molche | Blindmolch, Leuchtmade, Kalkkriecher | Dorf: Steinschlund | Silberschlamm, Höhlenpilz |
| 75 | Pilzkathedrale | L: Riesenpilze als Plattformen; U: Sporen (Verwirrung); Z: Sporenfürst vertreiben; Wegstein | Sporenfürst, Leuchtmade, Schattenschleicher | Hort: Sporenbrut | Höhlenpilz, Leuchtkristall |
| 76 | Grubenlager | L: Minencamp, Loren; G: Räuber mit Fallen; Z: Lorenfahrt (Strecke wählen) | Grubenräuber, Edelsteinwächter, Kalkkriecher | Hort: Räuberlager | Tiefenerz, Edelsteinrohling |
| 77 | Spiegelkammern | L: Kristallkammern, Spiegelrätsel; U: Blendung und Reflexions-Schaden; G: Magie | Edelsteinwächter, Hallgeist, Schattenschleicher | Dorf: Glimmerhain | Edelsteinrohling, Leuchtkristall |
| 78 | Magmaspalte | L: Brücken über Lava; U: Hitze, Lavaspritzer; G: Feuerwesen | Magmaschnecke, Edelsteinwächter, Grubenräuber | Hort: Schneckenbrut | Magmakern, Tiefenerz |
| 79 | Stilles Labyrinth | L: Labyrinth; W: völlige Dunkelheit (nur eigene Lichtquelle); G: Schatten und Echo | Schattenschleicher, Hallgeist, Blindmolch, Sporenfürst | Hort: Schattennest | Schattenfaser, Silberschlamm |
| 80 | Zhuls Nest | L: Kuppelhöhle mit Seitengängen; Z: Bosskampf; U: Dunkelphasen, Echo-Sprünge | Schattenschleicher, Schreiflügler, Hallgeist (Adds) | **Boss: Dunkelmutter Zhul** | Seltener Leuchtkristall, Schattenfaser |

## Siedlungen (D-0008)

**Hauptstadt Tiefenlicht** (Ebene 71): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Tropfenheim | 72 | Höhlenweiler unter Tropfsteinen | Gilden-Aushang, Pilzhändler, Heilbett | Fledertiere (Schreiflügler) | Schlotmatriarchin Kriichel |
| Steinschlund | 74 | Anlegestelle am unterirdischen Strom | Gilden-Aushang, Bootsbauer, Rastplatz | Amphibien (Blindmolch) | Molchfürst Blubbrok |
| Glimmerhain | 77 | Kristallweiler mit Spiegelsplittern | Gilden-Aushang, Kristallschleifer, Heilbett | Schattenwesen (Schattenschleicher) | Dunkelvogt Ssevar |

**Erobernde Familien des Themas:** Fledertiere (Schreiflügler), Amphibien (Blindmolch), Schattenwesen (Schattenschleicher). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

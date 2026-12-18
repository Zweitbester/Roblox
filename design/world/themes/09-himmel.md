# Thema 9 – Himmel: Die Schwebenden Reiche (Ebenen 81-90, Stufe 81-90)

**Stimmung:** Licht, Wind, Weite, Erhabenheit; Absturz ist Hauptgefahr (Absturz = Rücksetzen zum letzten sicheren Punkt, kein Tod), Sprungpassagen großzügig für Touch.
**Leitfamilien:** Windvögel, Gewitterwesen, Himmelswächter (Konstrukte), Lichtwesen, Falter.
**Crafting-Ressourcen:** Wolkenwatte, Windfeder, Sternenstaub, Donnerglas, Himmelskraut, Mondseide, Sonnenmetall, Lichtessenz, Ätherstein.

**Rohstofflinien (Stufe 9, T-0013):** Erz Sonnenerz, Holz Windholz, Kräuter Himmelskraut, Häute Windfeder, Kristalle Ätherstein (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 81 | Wolkenzinne | L: schwebende Insel, Windschiffhafen; W: klarer Tag; Z: Hub, Schnellreise per Windschiff | Windschwinge, Mondfalter, Sturmgeier (nur Rand) | Hauptstadt Wolkenzinne (Portal) | Wolkenwatte, Himmelskraut |
| 82 | Wolkenpfad | L: Wolkeninseln, Sprungpfad; U: Wolken tragen nur 3 s; G: Luftfeinde | Windschwinge, Sturmgeier, Mondfalter | Dorf: Federsteig | Wolkenwatte, Windfeder |
| 83 | Geiernest | L: Felsinseln mit Nestern; W: starker Seitenwind; Z: Eier stehlen oder zerstören | Sturmgeier, Windschwinge, Himmelsritter | Hort: Geiernest (Brut) | Windfeder, Sonnenmetall |
| 84 | Gewitterkamm | L: Inselkette mit Blitzmasten; W: Dauergewitter; U: Blitzschlag auf höchste Spieler | Gewitterbalg, Donnervogel, Wolkenwandler | Dorf: Blitzwarte | Donnerglas, Ätherstein |
| 85 | Regenbogenbrücke | L: lange Brücke, farbige Felder; U: Farbfelder wechseln Wirkung (Sprung, Heilung, Schaden); Wegstein | Lichtprediger, Mondfalter, Windschwinge | – | Lichtessenz, Himmelskraut |
| 86 | Schwebende Gärten | L: Gartenterrassen; R: Kräuter und Alchemie; G: Gärtner-Golems | Himmelsgolem, Mondfalter, Lichtprediger | Hort: Falterkokons (Brut, Entwicklung) | Himmelskraut, Mondseide |
| 87 | Sternenwarte | L: Turm mit Ebenen; W: Nacht, Sternenhimmel; U: Schwerkraftzonen (halbe Schwerkraft) | Sternenwächter, Himmelsritter, Wolkenwandler | Dorf: Sterngarten | Sternenstaub, Ätherstein |
| 88 | Wolkenmeer | L: weite Fläche, Nebel unten; U: Absturzgefahr überall; Z: Windschiff eskortieren | Wolkenwandler, Donnervogel, Sturmgeier | Hort: Wolkengeisterwiege | Wolkenwatte, Sternenstaub |
| 89 | Himmelsfestung | L: Festung auf Insel, Zinnen; G: Ritter und Wächter in Formation; Z: Tor erobern | Himmelsritter, Sternenwächter, Lichtprediger, Himmelsgolem | Hort: Wächterschmiede | Sonnenmetall, Lichtessenz |
| 90 | Sturmthron | L: Rundplattform im Sturm; Z: Bosskampf, Windphasen; U: Blitz- und Windzonen | Gewitterbalg, Donnervogel, Wolkenwandler (Adds) | **Boss: Windfürst Thalassar** | Seltener Sternenstaub, Donnerglas |

## Siedlungen (D-0008)

**Hauptstadt Wolkenzinne** (Ebene 81): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Federsteig | 82 | Wolkendorf auf kleinen Inseln | Gilden-Aushang, Federhändler, Rastplatz | Windvögel (Windschwinge) | Horstherr Kaldwing |
| Blitzwarte | 84 | Beobachterstation am Gewitterkamm | Gilden-Aushang, Donnerglas-Händler, Heilbett | Gewitterwesen (Donnervogel) | Donnerkönigin Zerrelle |
| Sterngarten | 87 | Schwebende Gartensiedlung bei der Sternenwarte | Gilden-Aushang, Himmelskräuter-Alchemist, Rastplatz | Falter (Mondfalter) | Falterkaiserin Selvira |

**Erobernde Familien des Themas:** Windvögel (Windschwinge), Gewitterwesen (Donnervogel), Falter (Mondfalter). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

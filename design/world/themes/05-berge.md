# Thema 5 – Berge: Das Steingebirge (Ebenen 41-50, Stufe 41-50)

**Stimmung:** Karg, hoch, windig. Absturz, Steinschlag, Höhenkämpfe; erste Drachenartige.
**Leitfamilien:** Bergtiere, Steinwesen (Golems), Greifvögel und Harpyien, Stollenräuber, Drachenartige, Gewitterwesen.
**Crafting-Ressourcen:** Eisenerz, Kupfer, Bergkristall, Adlerfeder, Gebirgskräuter, Schwarzstein, Blitzstein, Drachenschuppe (klein), Silberader.

**Rohstofflinien (Stufe 5, T-0013):** Erz Eisenerz, Holz Bergkiefer, Kräuter Gebirgskraut, Häute Bärenfell, Kristalle Bergkristall (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 41 | Hochgrat | L: Passfestung mit Zinnen; W: klare Kälte, Wind; Z: Hub, Schmiede, Erzmarkt | Felsbock, Klippenadler, Geröllkoloss (nur Rand) | Hauptstadt Hochgrat (Portal) | Eisenerz, Kupfer |
| 42 | Geröllhang | L: steiler Hang, Zickzack; U: Steinschlag mit Vorwarnung; G: Nahkampf | Felsbock, Geröllkoloss, Eisenbär | Dorf: Steinwacht | Eisenerz, Schwarzstein |
| 43 | Adlerhorst | L: Felsnadeln, Sprungpassagen; U: Wind drückt seitlich; G: Luftangriffe | Klippenadler, Grathexe, Felsbock | Hort: Adlerhorst (Brut) | Adlerfeder, Gebirgskräuter |
| 44 | Stollen der Alten | L: Minenstollen mit Loren; U: Einsturz-Segmente, Dunkelheit; Z: Mine befreien | Stollenräuber, Erzkäfer, Geröllkoloss | Hort: Räuberstollen | Kupfer, Silberader |
| 45 | Windpass | L: schmaler Grat, Absturz beidseitig; W: Sturm; Z: Karawane eskortieren; Wegstein | Grathexe, Klippenadler, Stollenräuber | – | Adlerfeder, Bergkristall |
| 46 | Kristallgrotte | L: offene Höhle mit Kristallen; U: Reflexionen blenden, Kristallsplitter; R: Magie | Erzkäfer, Donnerfunke, Geröllkoloss | Hort: Käferkolonie | Bergkristall, Blitzstein |
| 47 | Donnerjoch | L: Gipfelkette mit Blitzmasten; W: Gewitter; U: Blitze treffen Metallrüstung | Donnerfunke, Sturmschwinge, Grathexe | Dorf: Windhalm | Blitzstein, Silberader |
| 48 | Eisenbärental | L: weites Tal mit Höhlen; G: Rudelbären als Elite; Z: Jagd/Zähmen | Eisenbär, Felsbock, Stollenräuber | Hort: Bärenhöhle | Eisenerz, Gebirgskräuter |
| 49 | Gipfelhüne-Lager | L: Festungsruine auf dem Plateau; G: Riesen und Gefolge; Z: Tor sprengen | Gipfelhüne (Elite), Stollenräuber, Sturmschwinge | Hort: Riesenlager | Schwarzstein, Drachenschuppe |
| 50 | Wyrmgipfel | L: Rundarena, schwindende Plattformen; Z: Bosskampf, Flugphasen; U: Feuer-/Windstöße | Sturmschwinge, Grathexe, Klippenadler (Adds) | **Boss: Gipfelwyrm Vhaldrak** | Drachenschuppe, Silberader |

## Siedlungen (D-0008)

**Hauptstadt Hochgrat** (Ebene 41): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Steinwacht | 42 | Wachposten am Hang, Steinhütten | Gilden-Aushang, Erzhändler, Heilbett | Bergtiere (Eisenbär) | Bärenfürst Granitzahn |
| Windhalm | 47 | Hirtenweiler am Gipfeljoch, Windräder | Gilden-Aushang, Blitzglas-Händler, Rastplatz | Drachenartige (Sturmschwinge) | Sturmmutter Vilnara |

**Erobernde Familien des Themas:** Bergtiere (Eisenbär, Felsbock), Drachenartige (Sturmschwinge). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

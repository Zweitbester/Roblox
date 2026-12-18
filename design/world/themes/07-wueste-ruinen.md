# Thema 7 – Wüste & Ruinen: Das Verbrannte Reich (Ebenen 61-70, Stufe 61-70)

**Stimmung:** Hitze, Weite, uralte Ruinen. Durst-Meter tagsüber, Kälte nachts, Fallen und Rätsel in Tempeln.
**Leitfamilien:** Wüstentiere (Skorpione, Würmer), Untote des alten Reichs, Sandmagier, Konstrukte, Räubernomaden.
**Crafting-Ressourcen:** Sandglas, Wüstenkraut, Skorpiongift, Bandleinen, Reliktscherbe, Sandstein, Messing, Sonnenstein, Glutharz.

**Rohstofflinien (Stufe 7, T-0013):** Erz Messingerz, Holz Akazienholz, Kräuter Wüstenkraut, Häute Schakalhaut, Kristalle Sonnenstein (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 61 | Sandspund | L: Oasenstadt, Basar; W: heißer Tag; Z: Hub, Auktionshaus, Reliktforscher | Glutstachler, Gräberschakal, Schwärmkäfer (nur Rand) | Hauptstadt Sandspund (Portal) | Sandglas, Wüstenkraut |
| 62 | Dünenmeer | L: weite Dünen, wenige Landmarken; W: Hitze (Durst-Meter); G: Angriffe von unten | Dünenwurm, Glutstachler, Gräberschakal | Hort: Wurmnest | Sandglas, Skorpiongift |
| 63 | Schakalschlucht | L: Canyon mit Engstellen; G: Rudel; Z: Karawane schützen | Gräberschakal, Dünenreiter, Glutstachler | Hort: Schakalbau | Wüstenkraut, Sandstein |
| 64 | Sandsturm-Basar | L: Händlerruinen, Marktgassen; W: Sandsturm (Sicht schwankt); Z: versteckte Truhen | Dünenreiter, Staubweber, Schwärmkäfer | Dorf: Dornbrunn | Messing, Sandglas |
| 65 | Oase der Trugbilder | L: Inseloase; U: Fata Morgana (falsche Wege, echte erkennbar am Schatten); Wegstein | Glutgeist, Staubweber, Schwärmkäfer | – | Wüstenkraut, Sonnenstein |
| 66 | Vergessene Nekropole | L: Gräberstraßen, Seitenkammern; W: Nacht; G: Untote | Bandwandler, Grabpriester, Gräberschakal | Hort: Grabkammer (Brut Untoter) | Bandleinen, Reliktscherbe |
| 67 | Automatenhof | L: Rätselhof mit Plattformen; U: Laserfallen, Drehplatten; Z: Mechanismus aktivieren | Ruinenautomat, Glutgeist, Schwärmkäfer | Dorf: Kupferhof | Messing, Reliktscherbe |
| 68 | Skarabäusgrube | L: Trichtergrube, spiralförmig; U: Sand zieht nach unten; G: Schwärme | Schwärmkäfer, Glutstachler, Dünenwurm | Hort: Käferbrut (Brut, wächst) | Glutharz, Skorpiongift |
| 69 | Sonnentempel | L: Stufentempel; W: Mittagssonne; U: Lichtstrahlen verbrennen; Z: Spiegel ausrichten | Grabpriester, Glutgeist, Ruinenautomat, Bandwandler | Dorf: Sonnenwacht | Sonnenstein, Reliktscherbe |
| 70 | Thron des Verdorrten | L: Thronsaal mit Sandfallen; Z: Bosskampf; U: Sand flutet die Arena | Bandwandler, Schwärmkäfer, Grabpriester (Adds) | **Boss: Der Verdorrte Herrscher Khem-Sarat** | Seltene Reliktscherbe, Sonnenstein |

## Siedlungen (D-0008)

**Hauptstadt Sandspund** (Ebene 61): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Dornbrunn | 64 | Karawanserei an einem Brunnen, Zeltdächer | Gilden-Aushang, Wasserhändler, Rastplatz | Wüstentiere (Gräberschakal) | Schakalkhan Rasrokh |
| Kupferhof | 67 | Handwerkersiedlung bei den Automaten-Ruinen | Gilden-Aushang, Messingschmied, Relikt-Händler | Insekten (Glutstachler) | Stachelkönig Ssharak |
| Sonnenwacht | 69 | Tempelvorstadt mit Spiegelhöfen | Gilden-Aushang, Spiegelschleifer, Heilbett | Untote (Grabpriester) | Grabpriesterin Ommeth |

**Erobernde Familien des Themas:** Wüstentiere (Gräberschakal), Insekten (Glutstachler, Schwärmkäfer), Untote (Bandwandler, Grabpriester). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

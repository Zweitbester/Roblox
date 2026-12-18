# Thema 10 – Hölle: Das Aschereich (Ebenen 91-100, Stufe 91-100)

**Stimmung:** Endgame, Glut, Verzweiflung, Trotz. Kombiniert Gefahren aller Themen (Hitze, Sturz, Dunkelheit, Gift) in Reinform. Letzte Stadt wird regelmäßig belagert.
**Leitfamilien:** Teufelswesen, Aschetiere, verdammte Untote, Feuerelementare, Seelenwesen, Kettenwärter.
**Crafting-Ressourcen:** Höllenstein, Aschepulver, Schwefel, Dämonenkern, Seelensplitter, Obsidian, Glutstahl, Pech, Verdammniserz.

**Rohstofflinien (Stufe 10, T-0013):** Erz Verdammniserz, Holz Aschenholz, Kräuter Schwefelblüte, Häute Teufelshaut, Kristalle Obsidian (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 91 | Letzter Funke | L: ummauerte Zuflucht; W: Glutrot-Dämmerung; Z: Hub, Endgame-Händler, Verteidigungsevents | Funkenteufel, Aschenhund, Schwefelgeier (nur Rand) | Hauptstadt Letzter Funke (Portal) | Obsidian, Schwefel |
| 92 | Aschewüste | L: weite Ebene, Aschedünen; W: Aschesturm (Sicht-); G: Rudel | Aschenhund, Funkenteufel, Schwefelgeier | Hort: Hundezwinger (Brut) | Aschepulver, Schwefel |
| 93 | Lavaflüsse | L: Plattformsprünge über Lava; U: Lava = hoher Schaden, Hitzewellen; G: Feuerwesen | Lavaschlund, Funkenteufel, Höllenschmied | Dorf: Glutwacht | Obsidian, Höllenstein |
| 94 | Knochenfeld | L: Schlachtfeld mit Deckung; W: Nacht; G: Untote in Massen; Z: Welle 1 bis 5 überstehen | Schwurbrecher, Knochenschnitter, Seelenschinder | Hort: Knochengrube (Brut) | Seelensplitter, Aschepulver |
| 95 | Schmiedehöllen | L: Fabrikebenen, Förderbänder; U: Hämmer und Pressen im Takt; Wegstein | Höllenschmied, Kettenwärter, Funkenteufel | – | Glutstahl, Verdammniserz |
| 96 | Schreiende Schlucht | L: tiefe Schlucht, Hängebrücken; U: Seelendrain (Mana sinkt); G: Magie | Seelenschinder, Pechdämon, Schwurbrecher | Hort: Seelenpforte | Seelensplitter, Dämonenkern |
| 97 | Pechgruben | L: Pechseen mit Inseln; U: Klebrig, Feuer entzündet Pech; G: Flächenschaden | Pechdämon, Aschenhund, Lavaschlund | Hort: Pechbrut (Brut) | Pech, Schwefel |
| 98 | Kettenhof | L: Gefängnishof mit Käfigen; G: Wärter und Fernkämpfer; Z: Gefangene befreien | Kettenwärter, Knochenschnitter, Schwefelgeier | Dorf: Kettenrast | Verdammniserz, Glutstahl |
| 99 | Pforte des Zorns | L: Festungstor, Aufstieg in Wellen; G: alle Typen als Elite; Z: Sturmangriff abwehren und Tor brechen | Kettenwärter, Höllenschmied, Pechdämon, Seelenschinder | Hort: Dämonenschmiede | Dämonenkern, Höllenstein |
| 100 | Aschethron | L: Thronarena, 4 Phasen; Z: Endboss; U: alle Umweltgefahren kombiniert | Funkenteufel, Knochenschnitter, Kettenwärter (Adds) | **Boss: Aschefürst Vorthrax** | Seltener Dämonenkern, Höllenstein |

## Siedlungen (D-0008)

**Hauptstadt Letzter Funke** (Ebene 91): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Glutwacht | 93 | Befestigter Außenposten am Lavafluss | Gilden-Aushang, Hitzeschutz-Händler, Heilbett | Teufelswesen (Funkenteufel) | Funkenbaron Zischkar |
| Kettenrast | 98 | Rastlager am Kettenhof, vergittert | Gilden-Aushang, Rüstmeister, Rastplatz | Teufelswesen (Kettenwärter) | Zuchtmeister Karrgoth |

**Erobernde Familien des Themas:** Teufelswesen (Funkenteufel, Kettenwärter), Aschetiere (Aschenhund). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

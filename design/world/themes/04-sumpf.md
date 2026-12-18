# Thema 4 – Sumpf: Das Faule Moor (Ebenen 31-40, Stufe 31-40)

**Stimmung:** Trüb, giftig, unheimlich. Dauerschaden, schlechte Sicht, Krankheiten (Debuffs), Untote im Moor.
**Leitfamilien:** Sumpftiere, Seuchenwesen, Irrlichter, Moorhexen, Moorvolk (Mooraner).
**Crafting-Ressourcen:** Torf, Sumpfgas-Kristall, Fäulnispilz, Egelsekret, Moorholz, Krötenschleim, Hexenkraut, Knochenstaub, Glühmoos.

**Rohstofflinien (Stufe 4, T-0013):** Erz Sumpferz, Holz Moorholz, Kräuter Hexenkraut, Häute Krötenhaut, Kristalle Sumpfgas-Kristall (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 31 | Pfahlmoor | L: Pfahlbaustadt auf Stegen; W: Abendnebel; Z: Hub, Heilhaus (Seuchenheilung) | Saugwurm, Blähkröte, Fiebermücke (nur Rand) | Hauptstadt Pfahlmoor (Portal) | Moorholz, Torf |
| 32 | Torfpfade | L: schmale Trockenpfade durch Wasser; U: Absinken im Schlamm; G: Würmer und Leichen | Saugwurm, Torfwandler, Blähkröte | Dorf: Torfstieg | Torf, Egelsekret |
| 33 | Irrlichtwiese | L: offene Wiese mit Wasserlöchern; U: Irrlichter locken in Löcher; W: Dämmerung | Trugfunke, Blähkröte, Fiebermücke | Hort: Funkenbrut | Glühmoos, Sumpfgas-Kristall |
| 34 | Mückenschwarm | L: Schilftunnel; U: Fieber-Debuff stapelt; G: Schwärme, Fernkampf | Fiebermücke, Saugwurm, Schilfkrieger | Hort: Mückenbrutteich | Krötenschleim, Fäulnispilz |
| 35 | Krötenweiher | L: Teichkette mit Sprungsteinen; Z: Froschkönig-Nebenquest; U: Giftspucke; Wegstein | Blähkröte, Schlammbeißer, Schilfkrieger | – | Krötenschleim, Hexenkraut |
| 36 | Faulwald | L: abgestorbener Wald, enge Stämme; U: Sporen und Säure; G: Pflanzen und Untote | Faulstamm, Torfwandler, Pestbalg | Hort: Faulwurzel (Brut) | Fäulnispilz, Moorholz |
| 37 | Brackwasser-Delta | L: Flussarme, Boote/Stege; W: Gewitter; G: Krokodil-Hinterhalte | Schlammbeißer, Schilfkrieger, Fiebermücke | Dorf: Reusenau | Moorholz, Egelsekret |
| 38 | Hexenkessel | L: Hüttendorf mit Kesselplätzen; U: Hexenfeuer-Zonen; G: Magie; Z: Kessel zerstören | Brackhexe, Trugfunke, Pestbalg | Hort: Hexenzirkel | Hexenkraut, Sumpfgas-Kristall |
| 39 | Knochensumpf | L: Gräberfeld auf Inseln; W: Nacht, Nebel; G: Untotenmassen; Z: Wellen-Verteidigung | Torfwandler, Pestbalg, Faulstamm, Brackhexe | – | Knochenstaub, Glühmoos |
| 40 | Das Faulbecken | L: Arena mit Giftbecken; U: Gift-Pegel steigt; Z: Bosskampf, Heilzonen | Saugwurm, Pestbalg, Torfwandler (Adds) | **Boss: Morastmutter Brogga** | Seltener Torf, Sumpfgas-Kristall |

## Siedlungen (D-0008)

**Hauptstadt Pfahlmoor** (Ebene 31): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Torfstieg | 32 | Dörfchen auf Trockenpfaden, Torfstecher | Gilden-Aushang, Torfhändler, Heilbett (Fieber) | Würmer (Saugwurm) | Egelfürst Sauggrum |
| Reusenau | 37 | Fischerweiler im Brackwasser-Delta | Gilden-Aushang, Bootsbauer, Rastplatz | Reptilien (Schlammbeißer) | Panzerbeißer Grubbak |

**Erobernde Familien des Themas:** Würmer (Saugwurm), Reptilien (Schlammbeißer), Irrlichter (Trugfunke). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

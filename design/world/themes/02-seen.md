# Thema 2 – Seen: Das Spiegelwasser (Ebenen 11-20, Stufe 11-20)

**Stimmung:** Weite, Nebel, Stege und Inseln; Gefahr kommt aus dem Wasser und aus der Luft. Lernkurve: Distanzkampf, Wasserbewegung, Plattformen.
**Leitfamilien:** Krustentiere, Fische, Wassergeister, Seeräuber, Wasservögel.
**Crafting-Ressourcen:** Schilf, Perle, Muschelschale, Fischschuppe, Salzkristall, Seetang, Flussstahl, Teichlotos, Sturmglas.

**Rohstofflinien (Stufe 2, T-0013):** Erz Flusserz, Holz Schilf, Kräuter Teichlotos, Häute Fischschuppe, Kristalle Salzkristall (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 11 | Nebelsteg | L: Stelzenstadt, Stege; W: Dauernebel; Z: Hub, Hafenmarkt, Kartografenhaus | Uferkrebs, Tiefenaal, Uferplünderer (nur Stadtrand) | Hauptstadt Nebelsteg (Portal) | Schilf, Seetang |
| 12 | Krebsstrand | L: breiter Sandstrand mit Felsen; W: Tag, Gezeiten; G: Nahkampf-Krebse | Uferkrebs, Uferplünderer, Tiefenaal | Hort: Krebsgrube (Brut) | Muschelschale, Salzkristall |
| 13 | Schilfmeer | L: hohes Schilf, Versteckspiel; U: Sicht 5 Felder, Hinterhalte; G: Schützen | Uferplünderer, Gifthaube, Uferkrebs | Dorf: Schilfhain | Schilf, Teichlotos |
| 14 | Pfahldorf-Ruine | L: verfallene Stege, Lücken; U: Brüchige Planken fallen nach 2 s; Z: Truhen bergen | Nebelnixe, Uferplünderer, Sirenenrabe | – | Flussstahl, Perle |
| 15 | Wellenklippen | L: Klippenpfade; U: Wellen schieben zurück (Knockback); W: Sturmwind; Wegstein | Wellenbrecher, Sirenenrabe, Uferkrebs | Hort: Rabenhorst | Sturmglas, Salzkristall |
| 16 | Lotusteich | L: Seerosen-Plattformen (Sprungpuzzle); R: Alchemie; G: Gift und Heilung | Gifthaube, Nebelnixe, Perlenwächter | Dorf: Lotushalt | Teichlotos, Perle |
| 17 | Schlicksenke | L: Becken mit Schlammpfaden; U: Schlamm hält fest, Tiefenaale greifen an; G: tanklastig | Schlickgolem, Tiefenaal, Uferkrebs | Hort: Aalnest | Fischschuppe, Seetang |
| 18 | Mondsee | W: Nacht, spiegelnde Fläche; U: Nixen locken Spieler (Charm); Z: 3 Leuchtbojen reparieren | Nebelnixe, Gezeitenhexer, Gifthaube | Dorf: Mondsteg | Perle, Sturmglas |
| 19 | Piratenbucht | L: Schiffswracks, Docks, Mehrebenen; G: Plünderer in Gruppen mit Elite; Z: Kapitänstruhe | Uferplünderer, Wellenbrecher, Gezeitenhexer, Perlenwächter | Hort: Piratenlager | Flussstahl, Muschelschale |
| 20 | Tiefenthron | L: Plattformarena im Wasser, Pegel steigt; Z: Bosskampf, Wasser-Phase; U: Strömung | Gifthaube, Perlenwächter, Gezeitenhexer (Adds) | **Boss: Tiefenkönigin Orvela** | Seltene Perle, Sturmglas |

## Siedlungen (D-0008)

**Hauptstadt Nebelsteg** (Ebene 11): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Schilfhain | 13 | Dorf aus Schilfhütten auf Inseln im hohen Schilf | Gilden-Aushang, Fischhändler, Flickstube für Netze | Fische (Tiefenaal) | Aalbaron Glitschmar |
| Lotushalt | 16 | Gartensiedlung auf Seerosen-Plattformen | Gilden-Aushang, Alchemist (Lotus), Heilbett | Quallen (Gifthaube) | Schirmkönig Pallowen |
| Mondsteg | 18 | Fischerweiler am Mondsee, Laternen auf Pfählen | Gilden-Aushang, Laternenbauer, Rastplatz | Wasservögel (Sirenenrabe) | Rufmeisterin Kreischhild |

**Erobernde Familien des Themas:** Fische (Tiefenaal), Quallen (Gifthaube), Wasservögel (Sirenenrabe). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

# Thema 6 – Schnee: Das Ewige Weiß (Ebenen 51-60, Stufe 51-60)

**Stimmung:** Still, gleißend, lebensfeindlich. Kälte-Meter (Feuerstellen und Kälteschutz), Blizzards, Eis als Boden und Falle.
**Leitfamilien:** Frostwölfe, Eiswesen (Golems, Geister), Zotteltiere, Frostjäger, gefrorene Untote.
**Crafting-Ressourcen:** Frostwolle, Eiskristall, Schneebeere, Frosterz, Mammutelfenbein, Gletscherwasser, Wintermoos, Nordlichtstaub, Frostgusstahl.

**Rohstofflinien (Stufe 6, T-0013):** Erz Frosterz, Holz Frostkiefer, Kräuter Wintermoos, Häute Frostwolle, Kristalle Eiskristall (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 51 | Rauhfrost | L: Eishalle mit Feuerstellen; W: Dauerkälte (Wärmezonen); Z: Hub, Kälteschutz-Ausrüster | Rauhreifwolf, Eiswurm, Frostjäger (nur Rand) | Hauptstadt Rauhfrost (Portal) | Frostwolle, Wintermoos |
| 52 | Hohlweg im Schnee | L: Hohlweg mit Seitenhöhlen; W: leichter Schneefall; G: Wolfsrudel | Rauhreifwolf, Eiswurm, Frostjäger | Hort: Wolfshöhle (Brut) | Frostwolle, Schneebeere |
| 53 | Spaltenfeld | L: Gletscherspalten, Sprungpfade; U: dünne Eisbrücken brechen; G: Hinterhalte | Spaltenlauerer, Eiswurm, Rauhreifwolf | Dorf: Rauchfang | Eiskristall, Gletscherwasser |
| 54 | Blizzardebene | L: weite Ebene ohne Landmarken; W: Blizzard (Sicht 4 Felder); Z: Leuchtfeuerkette folgen | Wehenwisp, Rauhreifwolf, Frostjäger | – | Nordlichtstaub, Wintermoos |
| 55 | Zottelweide | L: Hochtal; G: tanklastig; Z: Herde schützen oder jagen; Wegstein | Zottelkoloss, Frostjäger, Rauhreifwolf | Hort: Mammutweide | Mammutelfenbein, Schneebeere |
| 56 | Eissee | L: Eisfläche mit Löchern; U: Rutschen, Eis bricht unter Last; G: Angriffe von unten | Eiswurm, Spaltenlauerer, Frostblock | Dorf: Tauspalt | Gletscherwasser, Eiskristall |
| 57 | Frostgießerei | L: Terrassen eines Steinbruchs; U: erwachende Eisblöcke; R: Frosterz; Z: Gießofen anheizen | Frostblock, Frostweberin, Frostjäger | Hort: Golem-Gießerei | Frosterz, Frostgusstahl |
| 58 | Schrathöhlen | L: Eishöhlen, verzweigt; W: dunkel; G: Elite-Rudel | Firnschrat (Elite), Rauhreifwolf, Eiswurm | Hort: Schratlager | Frostwolle, Eiskristall |
| 59 | Gefrorene Festung | L: Burgruine, mehrere Ebenen; G: Untote; Z: 3 Tore öffnen | Gefrorener Wächter, Frostweberin, Frostblock, Frostjäger | Hort: Wächtergruft | Frostgusstahl, Nordlichtstaub |
| 60 | Eisthron | L: Rundarena auf dünnem Eis; Z: Bosskampf, Eisphase; U: Eisbrüche | Frostblock, Wehenwisp, Gefrorener Wächter (Adds) | **Boss: Frostmatriarchin Hrelda** | Seltener Eiskristall, Mammutelfenbein |

## Siedlungen (D-0008)

**Hauptstadt Rauhfrost** (Ebene 51): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Rauchfang | 53 | Hütten um eine Dauerfeuerstelle am Spaltenfeld | Gilden-Aushang, Wärme-Ausrüster, Heilbett (Kälte) | Frostwölfe (Rauhreifwolf) | Eiswölfin Skarrva |
| Tauspalt | 56 | Fischerdorf am Eissee mit Eislöchern | Gilden-Aushang, Eisfischer, Rastplatz | Würmer (Eiswurm) | Wurmkönig Glatzmor |

**Erobernde Familien des Themas:** Frostwölfe (Rauhreifwolf), Würmer (Eiswurm). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

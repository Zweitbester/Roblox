# Thema 3 – Jungle: Das Grüne Dach (Ebenen 21-30, Stufe 21-30)

**Stimmung:** Schwül, laut, dicht. Vertikale Kämpfe, Schwärme, Gift, vergessene Tempel.
**Leitfamilien:** Insektenschwärme, Dschungelraubtiere, Pflanzenwürger, Stammeskrieger (Tahri-Volk), Tempelkonstrukte.
**Crafting-Ressourcen:** Lianenfaser, Giftdrüse, Blütenessenz, Bambus, Rohkautschuk, Jadesplitter, Kakaobohne, Raubtierkralle, Tempelgold.

**Rohstofflinien (Stufe 3, T-0013):** Erz Tempelgold, Holz Bambus, Kräuter Blütenessenz, Häute Raubtierhaut, Kristalle Jadesplitter (Zwischenprodukte Barren, Brett, Faser, Leder, Schliffstein; Linien nach `data/items/materials.json`).

| Nr. | Name | Unterscheidungsmerkmale | Gegner | Boss / Hort | Ressourcen |
|---|---|---|---|---|---|
| 21 | Schlingenwacht | L: Baumhausstadt, Seilbrücken; W: Dauerregen; Z: Hub, Giftalchemie | Kreischaffe, Pfeilunke, Lianenwürger (nur Rand) | Hauptstadt Schlingenwacht (Portal) | Bambus, Blütenessenz |
| 22 | Lianentunnel | L: enge Pfade unter Lianen; U: Lianen würgen (Fessel); G: Pflanzen | Lianenwürger, Pfeilunke, Schneideameise | Dorf: Lianenrast | Lianenfaser, Giftdrüse |
| 23 | Ameisenhügel | L: Hügel mit Tunnelnetz; U: Schwärme, Säureböden; Z: Königin-Kammer finden | Schneideameise, Lianenwürger, Kreischaffe | Hort: Ameisenbau (Brut, wächst) | Rohkautschuk, Säuredrüse |
| 24 | Wasserfallterrassen | L: gestufte Terrassen, Sprungpfad; W: Gischt, Rutschgefahr; R: Jade | Pfeilunke, Schattenpuma, Stammesjäger | Dorf: Terrassenhalt | Jadesplitter, Bambus |
| 25 | Kronenbrücke | L: Baumkronen in 20 Feldern Höhe; U: Fallgefahr, Wind; Wegstein | Webwitwe, Kreischaffe, Stammesjäger | Hort: Spinnenkrone | Spinnseide, Lianenfaser |
| 26 | Blütengarten | L: offene Wiese mit Riesenblumen; U: Pollen betäuben; R: Alchemie; G: Magie-Feinde | Blütenschamane, Lianenwürger, Pfeilunke | Dorf: Blütenwacht | Blütenessenz, Kakaobohne |
| 27 | Jägerpfad | L: Waldlager des Stammes mit Fallen; G: Fernkampf und Hinterhalt; Z: Jagdprüfung (3 Wellen) | Stammesjäger, Schattenpuma, Blütenschamane | Hort: Jägerlager | Raubtierkralle, Bambus |
| 28 | Gifthöhle | L: Höhle im Hang, dunkel; U: Giftgas-Kammern, Gasmaske/Alchemie hilft; G: Spinnen | Webwitwe, Pfeilunke, Kronenpython | – | Giftdrüse, Spinnseide |
| 29 | Idoltempel | L: Stufenpyramide mit Schaltern; U: Pfeilfallen, Drehplatten; Z: Rätsel (3 Idole) | Tempelwächter-Idol, Kronenpython, Stammesjäger | Hort: Schlangengrube | Tempelgold, Jadesplitter |
| 30 | Smaragdhöhe | L: Gipfelplateau, runde Arena; Z: Bosskampf mit Add-Wellen; U: Fallende Äste | Schattenpuma, Kreischaffe, Kronenpython (Adds) | **Boss: Smaragdtyrann Zukhar** | Seltene Jade, Raubtierkralle |

## Siedlungen (D-0008)

**Hauptstadt Schlingenwacht** (Ebene 21): Portal (einziges Portal des Themas), Abenteurergilde, Händler, Handwerksplätze, Handelskontor, Wegstein. Betreten der Hauptstadt schaltet Portal und Wegstein dauerhaft frei. Sichere Zone; wird nur belagert (Angriffsevents), fällt **nie dauerhaft**.

| Dorf | Ebene | Stimmung | Dienste (inkl. Handelskontor; kein Portal, kein Wegstein) | Erobernde Familie | Hort-Anführer |
|---|---|---|---|---|---|
| Lianenrast | 22 | Raststätte in Hängematten unter dichten Lianen | Gilden-Aushang, Kräuterhändler, Heilbett | Insekten (Schneideameise) | Sägekönigin Ssirrka |
| Terrassenhalt | 24 | Dorf auf den Terrassen neben dem Wasserfall | Gilden-Aushang, Jademetzger, Handwerksplatz | Affenvolk (Kreischaffe) | Affenhäuptling Brülltok |
| Blütenwacht | 26 | Dorf zwischen Riesenblumen, Pollenlaternen | Gilden-Aushang, Blütenalchemist, Rastplatz | Spinnen (Webwitwe) | Fadenmutter Nixel |

**Erobernde Familien des Themas:** Insekten (Schneideameise), Affenvolk (Kreischaffe), Spinnen (Webwitwe). Mehr zu Horten, Anführer-Fähigkeiten und Aussehen im Bestiarium (Abschnitt „Eroberung“).

**Eroberungszustand je Dorf:** frei -> bedroht (Vorboten, Patrouillen) -> erobert (Boss-Hort, Dienste gesperrt) -> befreit (Anführer besiegt, Dorf wird wieder aufgebaut). Die Fraktion kann von einem eroberten Dorf auf die anderen Dörfer des Themas übergreifen (Reihenfolge nach Nähe); die Hauptstadt ist ausgenommen.

**Themen-Tor:** Der Boss (Ebene x0) ist Gatekeeper. Nach seinem Sieg ist das Tor zum nächsten Thema für alle Spieler auf allen Servern offen, bis der Boss respawnt; es sperrt dann nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Direkt vor der Boss-Arena liegt ein Rückkehrpunkt (kein Wegstein). Gruppe empfohlen, Raids möglich. Zahlen: `design/systems/stats.md`.

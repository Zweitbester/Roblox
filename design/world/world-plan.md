# Weltplan – 100 Ebenen in 10 Themen

Grundlage: R-0001, D-0007, D-0008 (`production/DECISIONS.md`), `design/concept-brief.md`. Alle Namen, Orte und Kreaturen sind eigen. Zahlen sind Planwerte und werden später vom game-designer in `data/balance/` fixiert.

## Grundregeln
- Ebene 1 bis 100 sind global durchnummeriert. Thema *t* umfasst die Ebenen (t-1)*10+1 bis t*10.
- **Empfohlene Stufe = Ebenennummer** (Ebene 1 = Stufe 1, Ebene 100 = Endgame/Stufe 100). Annahme: Stufenobergrenze 100; wird T-0005 (`stats.md`) eine andere Grenze setzen, wird linear skaliert (Stufe = Ebene * Grenze / 100).
- Jede 10. Ebene eines Themas (10, 20 ... 100) ist eine **Boss-Ebene**.
- Jede 1. Ebene eines Themas (1, 11 ... 91) ist die **Hauptstadt-Ebene** (sichere Zone, Gilde, Händler, Handelskontor, Wegstein und das **Portal**). Ebene 1 ist zugleich Tutorial.
- **Dörfer** (2-3 je Thema, 25 insgesamt) liegen auf Ebenen x2 bis x9 (nie auf Hauptstadt-, Boss- oder Wegstein-Ebenen, nie auf Hort-Ebenen). Dörfer haben **kein Portal und keinen Wegstein**.
- **Portale** gibt es ausschließlich in den Hauptstädten (Ebene x1). Wegstein-Schnellreise und Ebenen-Ausgänge liegen außerhalb von Siedlungen.
- **Horte/Brutstätten** (3 bis 4 pro Thema) liegen auf normalen Ebenen. Sie sind Quest-Ziele der Gilde und Ausgangspunkte für Monster-Roaming (T-0007). Spalte "Boss / Hort" in den Themenlisten.
- Unterscheidung der Ebenen: Aspekte **L** Layout, **U** Umwelt/Gefahr, **W** Wetter/Tageszeit, **R** Ressourcen, **G** Gegnermix, **Z** Ziel/Event. Jede Ebene nennt mindestens 3 Aspekte; keine zwei Ebenen eines Themas haben dieselbe Aspektkombination (bei gleichem Layout-Typ unterscheiden sich mindestens Umwelt, Gegnermix und Ziel).
- Spielmetriken (Sprünge, Lücken) werden beim Bau der ASCII-Level aus `data/balance/` gelesen; Sprungpassagen bleiben touch-tauglich (großzügig).
- **Ebenengröße (Planwert, Annahme T-0014 b):** Kartenraster 64 × 64 Felder je Ebene (`design/tech/feasibility.md` 2.1), angenommen gleich dem ASCII-Raster der Ebene; bei `cellSize` 8 Studs also 512 × 512 Studs. Abgleich mit dem Schreiber-Aufdeckwert: `design/systems/scribe.md` (0,5 h je ganzer Ebene), siehe `production/handoffs/T-0014.md`, Teil b.

## Themenreihenfolge (Schwierigkeitskurve)
| Nr. | Thema | Ebenen | Stufen | Begründung der Position | Stadt (Ebene) | Boss (Ebene) |
|---|---|---|---|---|---|---|
| 1 | Wälder | 1-10 | 1-10 | vertraut, übersichtlich, Tutorial | Lindenrast (1) | Urahn Knorrmahd (10) |
| 2 | Seen | 11-20 | 11-20 | erste Wasser-/Distanzmechanik | Nebelsteg (11) | Tiefenkönigin Orvela (20) |
| 3 | Jungle | 21-30 | 21-30 | dichte Vertikalität, Schwärme | Schlingenwacht (21) | Smaragdtyrann Zukhar (30) |
| 4 | Sumpf | 31-40 | 31-40 | Dauerschaden, Sichtprobleme | Pfahlmoor (31) | Morastmutter Brogga (40) |
| 5 | Berge | 41-50 | 41-50 | Höhe, Absturz, Wind | Hochgrat (41) | Gipfelwyrm Vhaldrak (50) |
| 6 | Schnee | 51-60 | 51-60 | Kälte-Ressource, Blizzards | Rauhfrost (51) | Frostmatriarchin Hrelda (60) |
| 7 | Wüste & Ruinen | 61-70 | 61-70 | Hitze, Fallen, Rätsel | Sandspund (61) | Der Verdorrte Herrscher Khem-Sarat (70) |
| 8 | Höhlen | 71-80 | 71-80 | Dunkelheit, enge Räume | Tiefenlicht (71) | Dunkelmutter Zhul (80) |
| 9 | Himmel | 81-90 | 81-90 | Schwerelosigkeit-ähnliche Sprünge, Wind | Wolkenzinne (81) | Windfürst Thalassar (90) |
| 10 | Hölle | 91-100 | 91-100 | Endgame, alle Gefahren kombiniert | Letzter Funke (91) | Aschefürst Vorthrax (100) |

Dateien: `themes/01-waelder.md` bis `themes/10-hoelle.md`. Monsterverzeichnis: `bestiary.md`.

## Übergänge
- **Innerhalb eines Themas:** Ebene n -> n+1 über einen Ausgang am Ebenenende (Treppe, Tor, Höhleneingang). Jede Ebene hat Rückweg zu n-1.
- **Wegsteine:** auf jeder Hauptstadt-Ebene und auf jeder 5. Ebene (Ebene 5, 15 ... 95). Freigeschaltete Wegsteine erlauben Schnellreise (Server prüft Freischaltung).
- **Themenübergang:** Boss-Ebene (x0) -> Hauptstadt-Ebene (x1) des nächsten Themas durch ein Themen-Tor. Das Tor öffnet, wenn der Boss besiegt wurde, und ist dann **für alle Spieler auf allen Servern offen**, bis der Boss nach längerer Zeit respawnt (Weltzustand). Der Boss ist **Gatekeeper**: schwer, solo möglich aber extrem schwer, Gruppe empfohlen, Raids möglich, Werte skalieren mit der Gruppengröße; Belohnungen sind erneut erhältlich; Drops: einzigartige Gegenstände und Monsterkerne. Zahlen (Skalierung, Respawn-Zeit, Kerne): `design/systems/stats.md`, `crafting.md`. Das Tor sperrt nur Spieler, die die nächste Hauptstadt noch nie betreten haben. Wer sie einmal betreten hat, behält dort Portal und Wegstein, auch wenn das Tor wieder schließt.
- **Rückkehrpunkt:** Jede Boss-Arena (Ebene x0) hat direkt davor einen Rückkehrpunkt (kein Wegstein, nur Wiedereinstieg nach dem Tod). Legendenzeichen `R`, genau ein Stück je Boss-Ebene (`design/levels/legend.md`, Regeln für `R`).
  | Von -> Nach | Übergangsform |
  |---|---|
  | Wälder -> Seen | Wurzeltunnel, der unter den See führt |
  | Seen -> Jungle | Fluss, der in warme Dschungelmündung fließt (Floßfahrt) |
  | Jungle -> Sumpf | Verfallender Tempelweg sinkt ins Moor |
  | Sumpf -> Berge | Aufstieg über Pfahlbrücke zu Bergpfad |
  | Berge -> Schnee | Gipfelpass mit Kälte-Grenze |
  | Schnee -> Wüste | Eisentor in die Schmelzzone, Klimabruch (Rauch, Hitze) |
  | Wüste -> Höhlen | Verschütteter Grabschacht in die Tiefe |
  | Höhlen -> Himmel | Kristallschacht, Aufzug aus Licht |
  | Himmel -> Hölle | Absturz-Portal (Sturz durch zerrissenen Himmel) |
- **Bezug zu Städten:** je Thema eine Hauptstadt (x1) und 2-3 Dörfer. Die Hauptstadt hat die Gilde, Händler, Handwerksplätze, Handelskontor, Wegstein und Portal. Hauptstädte sind Ziel von Monster-Angriffsevents (T-0007, Belagerung, nie dauerhafter Fall); Dörfer können erobert werden. Ebenen mit Hort/Brutstätte liegen in 1 bis 4 Ebenen Entfernung der Hauptstadt.
- **Abenteurergilde:** je Hauptstadt Aufträge zu Horten ihres Themas (Jagd, Räumung, Brutstätte zerstören, Eskorte, Eier/Proben sammeln) sowie zu Dörfern (siehe unten).

## Dörfer und Eroberung (D-0008)
- **Eroberung:** Erobern Monster ein Dorf, wird es zum **Boss-Hort** mit einem benannten Anführer der erobernden Familie (Namen je Dorf in `bestiary.md`, Abschnitt „Eroberung“). Dienste des Dorfes sind gesperrt, die Familie breitet sich auf Nachbarebenen aus.
- **Fraktionsentwicklung:** Die erobernde Fraktion wächst mit jeder Eroberung und kann weitere **Dörfer desselben Themas** erobern (nie die Hauptstadt). Welche Familien erobern können, steht je Thema in `themes/*.md` und `bestiary.md`.
- **Rückeroberung:** Spieler besiegen den Hort-Anführer (Gruppe empfohlen); das Dorf wird befreit und die Fraktion fällt zurück. Zustand (frei, bedroht, erobert, befreit) ist Weltzustand auf allen Servern. Zahlen: game-designer.
- **Spieler im Dorf beim Fall (T-0013):** Wird ein Dorf `erobert`, erhalten alle Spieler im Dorf 10 s vorher eine Warnung (Sirene, Meldung) und werden beim Wechsel zum Zustand `erobert` zum **Dorfrand-Rückkehrpunkt** derselben Ebene versetzt (Markierung `R` am Eingang zur niedrigeren Ebene, genau eines je Dorf-Ebene, außerhalb des Hort-Bereichs; kein Verlust, Kampf wird beendet; Regeln in `design/levels/legend.md`). Dörfer haben keinen Wegstein, daher kein Ziel dort. Ist der Dorfrand durch den Hort besetzt, geht die Versetzung zum Ebenen-Ausgang nach n-1, bei Ebene x2 zur Hauptstadt des Themas. Wer sich im Zustand `erobert` einloggt und im Dorf gespeichert ist, wird ebenfalls zum Dorfrand versetzt. Wird ein Dorf `befreit`, bleiben Spieler stehen; Dienste öffnen sofort. Die Regel passt zu `design/systems/conquest.md` (Dorfrand).
- **Gilden-Aufträge zu Dörfern:** *Vorboten abwehren* (Patrouillen am bedrohten Dorf vertreiben), *Aufklärung* (Späher-Route zum Dorf, Lage melden), *Nachschub* (Waren in ein bedrohtes Dorf bringen), *Dorf zurückerobern* (Hort-Anführer besiegen, Gruppenauftrag), *Wiederaufbau* (nach Befreiung Material liefern). Belohnungen und Rang: game-designer.
- **Handelskontor:** in jeder Hauptstadt und in jedem Dorf (`market.md`). Bei Eroberung des Dorfs ist sein Kontor gesperrt (Ware bleibt erhalten), ebenso Gilden-Aushang und Händler.

### Dörfer-Überblick (25)
| Thema | Hauptstadt (x1, Portal) | Dörfer (Ebene) |
|---|---|---|
| Wälder | Lindenrast (1) | Moosbruck (3), Eulenhalt (8) |
| Seen | Nebelsteg (11) | Schilfhain (13), Lotushalt (16), Mondsteg (18) |
| Jungle | Schlingenwacht (21) | Lianenrast (22), Terrassenhalt (24), Blütenwacht (26) |
| Sumpf | Pfahlmoor (31) | Torfstieg (32), Reusenau (37) |
| Berge | Hochgrat (41) | Steinwacht (42), Windhalm (47) |
| Schnee | Rauhfrost (51) | Rauchfang (53), Tauspalt (56) |
| Wüste & Ruinen | Sandspund (61) | Dornbrunn (64), Kupferhof (67), Sonnenwacht (69) |
| Höhlen | Tiefenlicht (71) | Tropfenheim (72), Steinschlund (74), Glimmerhain (77) |
| Himmel | Wolkenzinne (81) | Federsteig (82), Blitzwarte (84), Sterngarten (87) |
| Hölle | Letzter Funke (91) | Glutwacht (93), Kettenrast (98) |

## Hauptstädte-Überblick
| Hauptstadt | Thema | Stimmung | Besonderheit (Dienste, alle mit Portal) |
|---|---|---|---|
| Lindenrast | Wälder | Holzdorf, Lichtung | Tutorial, Grundhandwerk |
| Nebelsteg | Seen | Stelzenstadt über Wasser | Hafenmarkt, Kartografenhaus |
| Schlingenwacht | Jungle | Baumhaussiedlung | Kräuter-/Gift-Alchemie |
| Pfahlmoor | Sumpf | Pfahlbausiedlung | Heilhaus gegen Seuchen |
| Hochgrat | Berge | Festung am Pass | Schmiede, Erzmarkt |
| Rauhfrost | Schnee | Eishalle mit Feuerstellen | Kälteschutz-Ausrüster |
| Sandspund | Wüste & Ruinen | Oasenstadt | Auktionshaus, Reliktforscher |
| Tiefenlicht | Höhlen | Kristallkaverne | Edelsteinschleifer |
| Wolkenzinne | Himmel | Schwebende Insel | Windschiffe (Schnellreise) |
| Letzter Funke | Hölle | Belagerte Zuflucht | Endgame-Händler, Verteidigungsevents |

## Rohstofflinien je Thema (T-0013)
Linien und Stufen nach `data/items/materials.json` und `design/systems/items.md` (Stufe = Themennummer, Zwischenprodukte Barren/Brett/Faser/Leder/Schliffstein). Namen aus den Crafting-Listen der Themen-Dateien; in `materials.json` eingetragen (T-0013 Teil c):

| Thema | Erz | Holz | Kräuter | Häute | Kristalle |
|---|---|---|---|---|---|
| 1 | Raseneisen | Birkenholz | Heilkraut | Keilerhaut | Bernstein |
| 2 | Flusserz | Schilf | Teichlotos | Fischschuppe | Salzkristall |
| 3 | Tempelgold | Bambus | Blütenessenz | Raubtierhaut | Jadesplitter |
| 4 | Sumpferz | Moorholz | Hexenkraut | Krötenhaut | Sumpfgas-Kristall |
| 5 | Eisenerz | Bergkiefer | Gebirgskraut | Bärenfell | Bergkristall |
| 6 | Frosterz | Frostkiefer | Wintermoos | Frostwolle | Eiskristall |
| 7 | Messingerz | Akazienholz | Wüstenkraut | Schakalhaut | Sonnenstein |
| 8 | Tiefenerz | Pilzstamm | Höhlenpilz | Flughaut | Leuchtkristall |
| 9 | Sonnenerz | Windholz | Himmelskraut | Windfeder | Ätherstein |
| 10 | Verdammniserz | Aschenholz | Schwefelblüte | Teufelshaut | Obsidian |

## Gesamtzahlen
- 100 Ebenen: 10 Hauptstädte (x1, je ein Portal), 10 Boss-Ebenen (x0), 80 Erkundungs-/Hort-Ebenen, davon 25 mit Dorf.
- Bestiarium: 110 Einträge (10 Kreaturen inkl. je einer Elite + 1 Boss je Thema) plus 25 Hort-Anführer der Dörfer, siehe `bestiary.md`.
- Themen-Tor: global (alle Server), solange der Boss besiegt ist (D-0008).

## Offene Punkte (nicht von D-0008 beantwortet)
1. Portal-Funktion: D-0008 legt nur die Lage fest (nur Hauptstadt x1). Portal verbindet die Hauptstädte freigeschalteter Themen und den Hub (vom Teamlead bestätigt).
2. „Dörfer der Ebene“ (D-0008 Nr. 12) = „Dörfer desselben Themas“ (bestätigt). Bei Bedarf Gegenentscheid.
4. Hauptstadt-Angriffsevents: Belagerung ohne dauerhaften Fall, Folgen für Dienste (z. B. Kontor kurz gesperrt) beim game-designer.
5. Respawn-Zeit der Bosse und der Hort-Anführer sowie Zahlen zur Fraktionsentwicklung: game-designer (`design/systems/stats.md`).
6. Ebenen-Ausgang (Übergang n -> n-1 und n -> n+1, Fallback bei besetztem Dorfrand) hat noch kein Legendenzeichen. Vorschlag: eigenes Zeichen, Entscheidung beim systems-programmer (Parser) und level-designer; bis dahin ohne Festlegung.
7. Sichtradius des Erkundens (Basiswert, `feasibility.md` 2.1 nennt nur `fogRadiusBonus`) fehlt. Für den Aufdeckwert der Schreiber nötig: game-designer, `data/balance/`.

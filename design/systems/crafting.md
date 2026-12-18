# System: Crafting mit Qualitäts-Minispielen

> Ticket T-0005, angepasst in T-0008 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001 (Minispiel beeinflusst die Qualität), D-0008 Punkt 14 (Monsterkerne), `stats.md` (Qualitätsfaktor im Schaden, Bossbelohnungen), `classes.md` (Buchqualität)
> Werte: `data/balance/crafting.json` (T-0009); Rezepte, Zutaten und Gegenstandsdaten: `design/systems/items.md`, `data/items/recipes.json` (T-0011)

## Ziel / Spielgefühl
- Herstellen ist **Können + Vorbereitung**: Ein gutes Minispiel-Ergebnis zählt am meisten, Berufsstufe und Katalysatoren heben die Obergrenze.
- Ein Durchgang dauert 10–15 Sekunden, ist auf jedem Gerät gleich fair und mit einem Finger spielbar.
- Hergestellte Spitzenware ist die wichtigste Handelsware des Marktes (`market.md`).
- Wer kein Minispiel möchte (Barrierefreiheit, jüngere Spieler), kann im **Ruhigen Modus** sicher „gewöhnlich“ herstellen.

## Berufe

| Beruf | Stellt her | Minispiel | Station |
|---|---|---|---|
| Schmied | Metallwaffen, schwere Rüstung, Werkzeuge | Taktschmieden | Esse + Amboss |
| Lederer | Leichte/mittlere Rüstung, Taschen (Traglast) | Taktschmieden | Gerbtisch |
| Bogner | Bögen, Armbrüste, Stäbe, Bolzen/Pfeile | Taktschmieden | Werkbank |
| Alchemist | Tränke, Waffenöle, Katalysatoren | Temperatur halten | Destille |
| Juwelier | Ringe, Amulette, Fassungen | Runenfolge | Schleifstein |
| Schreiber | Klassen-/Skillbücher, Karten (Kartografie), Schriftrollen (Zutaten und Preise: `scribe.md`) | Runenfolge | Schreibpult |

- **Sammeln** (Erz, Kräuter, Holz, Häute, Kristalle) kann jeder; die Werkzeugstufe bestimmt, welche Rohstoffe abbaubar sind.
- Berufsstufe 1–50. Jeder darf alle Berufe lernen, aber nur **2 Hauptberufe** bis Stufe 50; alle weiteren enden bei Stufe 25. Wechsel eines Hauptberufs: Fortschritt über 25 verfällt. Grund: Spieler brauchen einander → Handel.
- Berufs-XP je Herstellung: `10 × Rezeptstufe`, halbiert ab 10 Stufen über dem Rezept, 0 ab 20 Stufen darüber. Berufsstufe s→s+1: `100 × s` XP.

## Rezeptaufbau

| Feld | Beispiel „Eisenklinge“ |
|---|---|
| Ergebnis | Eisenklinge (Schwert, Gegenstandsstufe 14) |
| Beruf / Mindeststufe | Schmied / 7 |
| Rezeptstufe | 7 (bestimmt Minispiel-Schwierigkeit); Gegenstandsstufe = 2 × Rezeptstufe |
| Hauptzutat | 3 × Flusserz-Barren (Zwischenprodukt, Rohstoffstufe 2, `items.md`) |
| Nebenzutat | 1 × Leder (Griff) |
| Katalysator (optional) | Schmiedeöl I/II/III |
| Minispiel | Taktschmieden |
| Herstellungsort | Station in einer Stadt oder Lager |

Rezepte erhält man vom Berufslehrer (Gold), als Beute oder als Schriftrolle vom Schreiber (handelbar).

## Qualitätsstufen

Ergebniswert `E = 0,8 × M + B + K`
- `M` = Minispiel-Ergebnis 0–100 (Ruhiger Modus: fest 40)
- `B` = Berufsbonus = `min(10, Berufsstufe − Rezeptstufe)`
- `K` = Katalysator: ohne 0, Stufe I +5, II +10, III +15 (wird verbraucht)

| Qualität | E | Qualitätsfaktor (Werte, Wirkung) | Buch-Lernanteil |
|---|---|---|---|
| Mangelhaft | < 20 | 0,85 | – (kein Buch) |
| Gewöhnlich | 20–49 | 1,00 | 20 % |
| Ungewöhnlich | 50–69 | 1,10 | 35 % |
| Selten | 70–84 | 1,22 | 50 % |
| Episch | 85–97 | 1,36 | 65 % |
| Legendär | ≥ 98 **und** M ≥ 95 **und** Hauptberuf Stufe 50 **und** Katalysator ≥ II **und** Kernrezept (siehe „Monsterkerne“) | 1,50 | 80 % |

Ohne Kernrezept wird ein Ergebnis, das alle anderen Legendär-Bedingungen erfüllt, „Episch“. Die Tabelle unten gilt für Kernrezepte; bei normalen Rezepten zählt die Spalte „Legendär“ zu „Episch“.

Simulation (200 000 Durchgänge je Zeile, Normalverteilung des Minispiel-Ergebnisses angenommen; Skript im Scratchpad, Übernahme nach `tools/balance/` als Folge-Ticket):

| Spielertyp (Annahme M) | B | K | Mangelh. | Gew. | Ungew. | Selten | Episch | Legendär |
|---|---|---|---|---|---|---|---|---|
| Ruhiger Modus (M = 40) | 0–10 | 0 | 0 % | 100 % | 0 % | 0 % | 0 % | 0 % |
| Anfänger (55 ± 18) | 0 | 0 | 4,8 % | 61,3 % | 30,4 % | 3,5 % | 0 % | 0 % |
| Gelegenheit (65 ± 15) | 5 | 0 | 0,1 % | 28,0 % | 57,9 % | 13,0 % | 1,0 % | 0 % |
| Geübt (80 ± 10) | 10 | 0 | 0 % | 0,1 % | 30,8 % | 60,7 % | 8,4 % | 0 % |
| Geübt (80 ± 10) | 10 | +10 | 0 % | 0 % | 4,1 % | 50,9 % | 41,0 % | 4,0 % |
| Profi (90 ± 6) | 10 | +15 | 0 % | 0 % | 0 % | 0,6 % | 79,1 % | 20,3 % |

Ergebnis: Episch braucht Übung **und** Katalysatoren (Goldsenke, Handel mit Alchemisten); Legendär bleibt selbst für Profis selten. Die angenommenen M-Verteilungen sind im Playtest zu messen (Analytics: M je Minispiel und Rezeptstufe).

## Monsterkerne (D-0008 Punkt 14)

Monsterkerne sind das Material für hochwertige Ausrüstung. Sie kommen aus Bosskämpfen und verbinden Kampf, Herstellung und Handel: Kämpfer bringen Kerne, Handwerker machen daraus die besten Stücke.

### Gegenstände
| Gegenstand | Stufe | Art | Grundwert (`market.md`) |
|---|---|---|---|
| Kernsplitter | Themenstufe t = 1–10 der Quelle | Stapelware, handelbar | `1,5 × Rohstoff-Grundwert(t)` |
| Monsterkern | Themenstufe t = 1–10 der Quelle | Stapelware, handelbar | `15 × Rohstoff-Grundwert(t)` (≈ 50 Spielminuten Einnahmen auf passender Stufe) |

Kerne sind **keine** Einzelstücke (keine eigene ID, keine Besitzkette), damit der Handel einfach bleibt.

### Quellen
| Quelle | Menge | Werte-Referenz |
|---|---|---|
| Themen-Boss (Sieg) | `max(2, ceil(6 / n_max))` Monsterkerne je Teilnehmer; erster Sieg je Spieler und Boss +1 | `stats.md`, Abschnitt „Belohnung bei jedem Sieg“ |
| Hort-Boss (Brutstätte, eroberte Siedlung) | 3 Kernsplitter je Teilnehmer + 25 % Chance auf 1 Monsterkern | `stats.md` |
| Elite-Gegner | 2 % Chance auf 1 Kernsplitter | |
| Erfolgreiche Stadt- oder Dorfverteidigung | 1 Kernsplitter je Teilnehmer mit Beitrag, Top 3 je +2 | |

Hauptquelle im Alltag sind Hort-Bosse und Elite-Gegner; Themen-Bosse liefern viel auf einmal, sind aber durch den globalen Respawn selten (`stats.md`).

### Umwandlung
- **10 Kernsplitter → 1 Monsterkern** derselben Stufe an jeder Destille. Jeder Spieler darf das, kein Minispiel, Gebühr `5 × Rohstoff-Grundwert(t)` Gold (Goldsenke).
- Ein Kern höherer Stufe ersetzt einen Kern niedrigerer Stufe 1 : 1. Umgekehrt nicht, kein Zerlegen von Kernen in Splitter.

### Kernrezepte
- Jeder herstellende Beruf hat je Thema Kernrezepte (Waffen, Rüstung, Schmuck; Schreiber: keine). Mindestberufsstufe 20.
- Kernzutat: Monsterkerne der Stufe `t ≥ ceil(Rezeptstufe / 5)` (T-0011: vorher `/ 10`; Rezeptstufe 1–50 entspricht Gegenstandsstufe 2–100, sodass die Kernstufe dem Thema des Gegenstands entspricht und alle 10 Kernstufen gebraucht werden); Menge 1 (Schmuck, Handschuhe, Stiefel), 2 (Einhandwaffe, Helm, Hose, Schild), 3 (Zweihandwaffe, Stab, Bogen, Brustrüstung).
- Wirkung des Kerns im Gegenstand:
  1. **Kernresonanz:** Gegenstandsstufe = Rezeptstufe + 3 (≈ +5 % Grundwerte).
  2. **Kernprägung:** +10 % Schaden und +10 % Schutz gegen Gegner aus dem Herkunftsthema des Kerns (z. B. Höhlenkern → stärker in den Höhlen). Bei mehreren Kernen zählt der Kern mit der höchsten Stufe; die Prägung wählt der Spieler beim Herstellen, wenn Kerne verschiedener Themen eingesetzt werden.
  3. Nur Kernrezepte können die Qualität **Legendär** erreichen.
- Kerne werden beim Abschluss verbraucht, nicht beim Start (Reservierung wie alle Zutaten, siehe Ablauf unten).
- Katalysator III (Alchemist) braucht 2 Kernsplitter beliebiger Stufe als Zutat (zusätzliche Kernsenke).

### Wirtschaftsprüfung (Analytics)
Ziel: Ein Monsterkern kostet im Kontor das 1- bis 3-Fache seines Grundwerts. Liegt der Median vier Wochen lang darüber, Splitter-Chancen erhöhen; darunter, senken (nur Werte in `crafting.json`).

## Minispiele

Schwierigkeit steigt mit der Rezeptstufe (1–50) linear zwischen den angegebenen Werten.

### A) Taktschmieden (Schmied, Lederer, Bogner)
- Ablauf: 5 Schläge. Ein Zeiger pendelt über einen Balken; darauf eine Zielzone mit hellem Kern. Im richtigen Moment auslösen. Nach jedem Schlag springt die Zone an eine neue Stelle.
- Werte: Pendeldauer 1,6 s → 1,0 s; Zielzone 22 % → 12 % der Balkenbreite; Kern 6 % → 3 %.
- Punkte je Schlag: Kern 20 · Zone 12 · knapp daneben (bis 5 % neben der Zone) 5 · sonst 0. `M` = Summe (max. 100).
- Eingabe: Touch – irgendwo auf das Minispielfeld tippen · PC – Linksklick oder Leertaste · Gamepad – A.

### B) Temperatur halten (Alchemist)
- Ablauf: 12 s lang einen Temperaturwert (0–100) im Zielband halten. Halten heizt (+30/s), Loslassen kühlt (−25/s). Zufällige Stöße (±10) zu vom Server festgelegten Zeitpunkten.
- Werte: Zielbandbreite 20 → 10; Stöße 2 → 5 je Durchgang.
- `M` = Anteil der Zeit im Band × 100.
- Eingabe: Touch – Knopf gedrückt halten · PC – Leertaste oder Linksklick halten · Gamepad – RT halten (analog: Heizrate proportional zum Druck).

### C) Runenfolge (Juwelier, Schreiber)
- Ablauf: 4 Runden. Eine Folge von Runen (vier Richtungen, je eigenes Symbol **und** Farbe) wird gezeigt, dann nachgegeben. Folgenlänge Runde 1–4: 4, 5, 6, 7 (bei Rezeptstufe ≥ 30: 5, 6, 7, 8).
- Werte: Anzeige je Rune 0,6 s → 0,4 s; Eingabezeit je Rune 1,2 s → 0,8 s.
- `M` = 100 × (richtige Runen / alle Runen) × (0,8 + 0,2 × Tempofaktor); Tempofaktor = 1 − (genutzte Zeit / erlaubte Zeit).
- Eingabe: Touch – 4 Knöpfe als Raute · PC – WASD oder Pfeiltasten · Gamepad – Steuerkreuz oder linker Stick.

### Ruhiger Modus
- Schalter im Herstellungsfenster. Kein Minispiel, `M` = 40 → ohne Katalysator immer „gewöhnlich“; mit Berufsbonus und Katalysator höchstens „ungewöhnlich“ (max. E = 32 + 10 + 15 = 57). Gleiche Dauer (3 s Fortschrittsbalken), gleiche Berufs-XP.

## Ablauf und Prüfung gegen Schummeln (Server ist Autorität)
1. `CraftStart(recipeId, catalystId?, calmMode)` – Server prüft: Rezept bekannt, Berufsstufe, Zutaten vorhanden, Station in Reichweite (≤ 12 Studs), keine andere offene Sitzung, Rate (1 Start je 2 s). Server **reserviert** die Zutaten und erzeugt eine Sitzung `{id, seed, Parameter, Startzeit}`.
2. Server schickt nur die Parameter (Zonenlagen, Stoßzeiten, Runenfolge je Runde – **rundenweise**, damit die Folge nicht vorab bekannt ist).
3. Client sendet je Runde `CraftRound(sessionId, round, inputs)`; `inputs` = Zeitstempel in ms relativ zum Rundenstart (max. 64 Einträge).
4. Server rechnet `M` selbst aus Seed + Eingaben nach. Der Client meldet **nie** ein Ergebnis oder eine Qualität.
5. Plausibilität: Zeitstempel aufsteigend und innerhalb der Rundendauer; Reaktion auf eine neue Rune/einen Stoß unter 100 ms zählt als Fehler; vom Client gemeldete Rundendauer muss zur Serverzeit zwischen den Nachrichten passen (Toleranz 1 s + 2 × Ping), sonst Runde = 0 Punkte (verhindert „Zeitlupe“). Sitzung verfällt nach 60 s.
6. Abschluss: Server verbraucht die Zutaten, erzeugt den Gegenstand mit Qualität, vergibt Berufs-XP, speichert.
7. Auffälligkeiten (z. B. 20 Schläge in Folge im Kern) werden protokolliert und dem Menschen gemeldet – keine automatische Strafe.

Bewertung nach Eingabe-Zeitstempeln des Clients relativ zum Rundenstart: Ping verschiebt die Wertung nicht, Spieler mit schlechter Verbindung werden nicht benachteiligt.

## Zustände
Sitzung: `bereit` → `läuft (Runde n)` → `abgeschlossen` | `abgebrochen` | `verfallen`. Zutaten: `frei` → `reserviert` → `verbraucht`.

## Randfälle
- Abbruch durch den Spieler oder Verbindungsverlust: Wertung mit den bis dahin empfangenen Runden (fehlende Runden = 0), Gegenstand wird trotzdem erzeugt. So bringt Abbrechen bei schlechtem Lauf keinen Vorteil.
- Server fährt während einer Sitzung herunter: Zutaten waren nur reserviert, nicht verbraucht → bleiben erhalten (beim Laden wird die Reservierung aufgehoben).
- Inventar voll: Ergebnis landet im Postfach (`market.md`).
- Selbst hergestellte Gegenstände (auch legendäre Einzelstücke) bleiben bei langer Inaktivität immer beim Spieler (D-0008 Punkt 9b, `market.md`).
- Minispiel bei Bildschirmdrehung/Fenster minimiert: Runde läuft serverseitig weiter; keine Pausenfunktion (sonst Ausnutzung).

## Feedback
- Taktschmieden: Funken und Klang je Treffer (Kern = heller Klang, Zone = dumpf, daneben = Zischen).
- Temperatur: Farbe der Flüssigkeit + Blubbern stärker bei Abweichung.
- Runenfolge: jede Rune hat Ton **und** Symbol (spielbar ohne Ton und ohne Farben).
- Ergebnis: Gegenstand dreht sich mit Rahmen in Qualitätsfarbe + Name der Qualität als Text; ab „Episch“ Meldung im Server-Chat (abschaltbar).

## Akzeptanzkriterien
- [ ] 6 Berufe, 3 Minispiele, Ruhiger Modus; alle Werte in `data/balance/crafting.json`
- [ ] Jedes Minispiel mit einem Finger, mit Maus/Tastatur und mit Gamepad vollständig spielbar
- [ ] Manipulierte Anfragen (erfundenes Ergebnis, zu schnelle Reaktionen, „Zeitlupe“, fremde Sitzungs-ID) erzeugen keine bessere Qualität (Test)
- [ ] Simulation in `tools/balance/` reproduziert die Qualitätstabelle (±1 Prozentpunkt)
- [ ] Abbruch und Verbindungsverlust erzeugen kein Duplikat und keinen Zutatenverlust ohne Ergebnis
- [ ] Legendäre Qualität entsteht nur bei Kernrezepten (Test: gleiche Eingaben, normales Rezept → Episch)
- [ ] Kernmengen, Splitter-Chancen, Umwandlung und Kernwirkungen stehen in `data/balance/crafting.json`

## Offene Fragen an den Menschen
1. Sind 2 Hauptberufe pro Charakter in Ordnung (fördert Handel) oder sollen alle Berufe voll erlernbar sein?
2. Soll der Ruhige Modus für alle verfügbar sein (Vorschlag) oder erst nach einer Anzahl gespielter Minispiele?
3. Soll es weitere Berufe geben (z. B. Koch für Nahrungs-Buffs)?

# System: Gegenstände, Material, Rezepte und Verbrauchsgüter

> Ticket T-0011 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: `stats.md` (Waffenschaden, Schutz, Tragkraft), `crafting.md` (Berufe, Qualität, Kerne), `market.md` (Grundwerte, Händler, Unikate, Inaktivität), `classes.md` (Rüstungsarten)
> Werte: `data/items/equipment.json`, `materials.json`, `consumables.json`, `recipes.json`, `uniques.json`; Händlerwerte in `data/balance/market.json` (`merchants.production`)

## Ziel / Spielgefühl
- Ausrüstung ist leicht lesbar: ein Platz, eine Rüstungsart, eine Stufe, eine Qualität. Mehr Zahlen braucht ein Kind nicht, um zu verstehen, was besser ist.
- Material ist der Anfang jeder Kette: sammeln, veredeln, herstellen, handeln (`crafting.md`, `market.md`).
- Verbrauchsgüter (Tränke, Munition) sind die wichtigste regelmäßige Goldsenke (rund 25 % der Einnahmen), aber nie ein Zwang: Nichts davon ist für Bosse zwingend, nur hilfreich.

## Gegenstandsarten und Plätze

| Platz (`slot`) | Ausrüstungsplatz | Hände | Wertfaktor | Waffenfaktor / Rüstungsanteil | Gewicht | Beruf | Kontor |
|---|---|---|---|---|---|---|---|
| `oneHandedWeapon` | Haupthand | 1 | 1,0 | Waffe ×1,0 | 6 | Schmied | Waffen |
| `twoHandedWeapon` | Haupthand | 2 | 1,3 | Waffe ×1,35 | 10 | Schmied | Waffen |
| `staff` | Haupthand (Magiefokus) | 2 | 1,2 | Waffe ×1,25 | 8 | Bogner | Waffen |
| `bow` | Haupthand | 2 | 1,2 | Waffe ×1,25 | 6 | Bogner | Waffen |
| `crossbow` | Haupthand | 2 | 1,2 | Waffe ×1,25 | 8 | Bogner | Waffen |
| `shield` | Nebenhand | 1 | 0,9 | zusätzlich 15 % der schweren Rüstungsformel | 8 | Schmied | Rüstung |
| `helmet` | Kopf | – | 0,8 | 15 % | 4 | Schmied/Lederer | Rüstung |
| `chest` | Brust | – | 1,3 | 35 % | 12 | Schmied/Lederer | Rüstung |
| `legs` | Beine | – | 1,0 | 25 % | 8 | Schmied/Lederer | Rüstung |
| `gloves` | Hände | – | 0,7 | 12,5 % | 2 | Schmied/Lederer | Rüstung |
| `boots` | Füße | – | 0,7 | 12,5 % | 3 | Schmied/Lederer | Rüstung |
| `ring` (2 tragbar) | Finger | – | 0,8 | Attribut | 0,2 | Juwelier | Schmuck |
| `amulet` (1) | Hals | – | 1,0 | Attribut | 0,3 | Juwelier | Schmuck |

- **Wertfaktor** geht in den Grundwert ein (`market.md`); der Mittelwert über alle Plätze ist 1,0 (geprüft).
- **Waffenschaden** `W = 6 + 1,6 × Gegenstandsstufe` mal Waffenfaktor (Basis aus `stats.md`). Faustkämpfer nutzen ihre **Handschuhe** als Waffe (Faktor 1,0, keine Haupthandwaffe nötig). Stäbe sind Magiefokus für Heilung (`stats.md`, `W_Fokus`).
- **Rüstungsarten** (Rüstungswert eines kompletten Satzes aus Helm, Brust, Hose, Handschuhen, Stiefeln = 100 %):

| Art | Rüstungswert | Gewichtsfaktor | Ausweichen | Magierüstung (Anteil) | Beruf |
|---|---|---|---|---|---|
| Stoff | `2 + 2 × Stufe` | 0,5 | ±0 | 100 % | Lederer |
| Leicht | `4 + 4 × Stufe` | 0,8 | ±0 | 70 % | Lederer |
| Mittel | `5 + 5 × Stufe` | 1,0 | −4 % | 50 % | Lederer |
| Schwer | `6 + 6 × Stufe` | 1,5 | −12 % | 30 % | Schmied |

  „Ausweichen −x %“ mindert den Wert `E` (`stats.md`) um den Anteil. Ein Schild fügt 15 % der schweren Formel hinzu, ein Zweihandwaffenträger verzichtet darauf. Leichtere Rüstung als die Klasse darf jeder tragen, schwerere nicht (`class-skills.md`).
- **Schmuck:** Ring `0,08 × Gegenstandsstufe`, Amulett `0,12 × Gegenstandsstufe` Attributpunkte auf **ein** gewähltes Attribut (der Hersteller wählt beim Herstellen), mal Qualitätsfaktor. Stufe 100: höchstens 12 + 2 × 8 = 28 Punkte aus Schmuck (rund 12 % der 228 Statpunkte).
- **Haltbarkeit:** 100 Punkte. Tod: −10 an jedem angelegten Teil. Bei 0 wirkt das Teil nur zu 50 % (nie zerstört). Reparatur beim Händler oder bei Schmied/Lederer, Kosten `0,2 × Grundwert × fehlender Anteil` (`market.json` → `sinkRules.repair`).
- **Qualität:** wie `crafting.md` (Faktor 0,85 bis 1,5), wirkt auf Waffenschaden, Rüstung und Schmuck; Grundwert mit Quadrat des Faktors.
- **Gewicht** (Tragkraft `100 + 2 × STÄ`): Platzgewicht × Gewichtsfaktor der Rüstungsart. Ein kompletter schwerer Satz mit Schild und Einhandwaffe wiegt rund 62, also auch mit wenig Stärke tragbar. Rohstoffe 0,4, Zwischenprodukte 0,5, Tränke 0,3, Munition 0,01 je Stück. Inventar: 40 Plätze; Stapel: Material 99, Verbrauchsgut 20, Munition 200, Kerne 99, sonst 1.
- **Taschen** (Lederer, höchstens eine angelegt): Traglast `+10 + 0,4 × Gegenstandsstufe`.
- **Einzelstücke** (Unikate, Welt-Quest-Items) haben eine ID und Besitzkette (`market.md`); alles andere ist Stapelware ohne ID. Das Kennzeichen `worldQuest` setzt der Content-Autor; solche Gegenstände sind immer Einzelstücke.

## Material

| Linie | Zwischenprodukt | Werkzeug |
|---|---|---|
| Erz | Barren | Spitzhacke |
| Holz | Brett | Axt |
| Kräuter | Faser | Sichel |
| Häute | Leder | Häutemesser |
| Kristalle | Schliffstein | Kristallpicke |

- **Namen je Thema** (`materials.json`, Quelle `design/world/world-plan.md`; Zwischenprodukt heißt „<Rohstoff>-<Zwischenprodukt>“, z. B. „Flusserz-Barren“, ID bleibt `bar`):

| Thema | Erz → Barren (`bar`) | Holz → Brett (`plank`) | Kräuter → Faser (`fiber`) | Häute → Leder (`leather`) | Kristalle → Schliffstein (`gem`) |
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

- **Stufen 1 bis 10** je Linie (eine je Thema). Grundwert `3 × 1,05^(10 × t − 5)` (`market.md`). Ein **Zwischenprodukt** ist 1 : 1 aus dem Rohstoff derselben Stufe, mit **1,25-fachem Wert** (veredelt beim Materialhändler oder an einer Berufsstation).
- **Sammeln:** Werkzeugstufe ≥ Materialstufe. Eine Sammelstelle gibt 2–4 Stück (Mittel 3), braucht 2 s und erneuert sich nach 180 s. Werkzeug verliert alle 4 Sammelvorgänge 1 Haltbarkeitspunkt. Werkzeugrezept: 3 Barren + 1 Brett, Wertfaktor 0,8.
- **Einkommen aus Sammeln (Prüfung):** 15 Sammelstellen/h × 3 Stück × 0,25 (Ankauf) × 0,85 (Sättigung) × Rohstoffwert = rund 72 % des Grundeinkommens der passenden Stufe. Sammeln ist also etwas schlechter bezahlt als Kämpfen, aber ohne Risiko; der Spieler gewinnt durch Verkauf an Spieler (Kontor).

## Rezepte (Familien, `recipes.json`)

- 28 **Familien**: 8 Waffen/Schild/Schmuck-Familien und 20 Rüstungsfamilien (4 Arten × 5 Plätze). Jede Familie wird in **10 Stufen** (je Thema eine) mit je **2 Rezepten** (Versatz 2 und 4) angelegt: 560 Rezepte.
- **Rezeptstufe** `5 × (Thema − 1) + Versatz` (2 bis 49), **Gegenstandsstufe** `2 × Rezeptstufe` (4 bis 98). Die Berufsstufe (1–50) reicht bis Gegenstandsstufe 100; die Stufen 99 und 100 gibt es nur als Beute/Unikat. Mindest-Berufsstufe = Rezeptstufe.
- **Zutaten** je Familie (Zwischenprodukte der Stufe des Rezepts): Beispiele: Einhandwaffe 3 Barren + 1 Leder, Zweihandwaffe 5 Barren + 1 Leder, Brust schwer 5 Barren + 1 Leder, Brust Stoff 5 Fasern + 1 Leder, Helm 3 Hauptzutat. **Prüfregel:** Zutatenwert (Anzahl × 1,25 × Rohstoffwert) liegt zwischen 70 % und 125 % des Grundwerts des gewöhnlichen Gegenstands; tatsächlich 81 % bis 121 %.

| Beispiel | Thema | Rezeptstufe | Gegenstandsstufe | Grundwert (Gold) | Zutaten | Zutatenwert / Grundwert |
|---|---|---|---|---|---|---|
| Einhandwaffe | 1 | 2 / 4 | 4 / 8 | 18 / 22 | 3 Barren, 1 Leder | 105 % / 86 % |
| Einhandwaffe | 5 | 22 / 24 | 44 / 48 | 128 / 156 | 3 Barren, 1 Leder | 105 % / 86 % |
| Einhandwaffe | 10 | 47 / 49 | 94 / 98 | 1 472 / 1 789 | 3 Barren, 1 Leder | 105 % / 86 % |
| Brust schwer | 1 | 2 / 4 | 4 / 8 | 24 / 29 | 5 Barren, 1 Leder | 121 % / 100 % |
| Brust schwer | 10 | 47 / 49 | 94 / 98 | 1 914 / 2 326 | 5 Barren, 1 Leder | 121 % / 100 % |
| Helm Stoff | 5 | 22 / 24 | 44 / 48 | 103 / 125 | 3 Fasern | 98 % / 81 % |

- **Lernen:** Rezepte der Rezeptstufe 1 bis 4 sind von Anfang an bekannt; weitere beim Berufslehrer (Preis 2 × Grundwert des Gegenstands, Senke „Rezepte, Berufslehrer“), als Beute oder als handelbare Schriftrolle (`crafting.md`).
- **Händlerversion** (`merchantInputs`): Händler nutzen nur die Hauptzutat, z. B. 4 Barren → 1 Einhandwaffe (gewöhnlich).
- **Kernrezepte** (`crafting.md`): gelten zusätzlich je Thema; Kernstufe `ceil(Rezeptstufe / 5)`, damit Rezeptstufe 1–50 alle 10 Kernstufen erreicht.
- **Bücher und Karten** (Schreiber): Zutaten, Rezeptstufen und Preise in `scribe.md` und `data/items/books.json` (Papier = Faser, Tinte = Schliffstein, Einband = Leder).

## Verbrauchsgüter (`consumables.json`)

| Art | Wirkung | Abklingzeit (Gruppe) | Wertfaktor | Zutaten |
|---|---|---|---|---|
| Heiltrank klein / **normal** / groß | 20 % / **35 %** / 50 % der max. LP | 30 s / **30 s** / 45 s (gemeinsam „heal“) | 0,05 / 0,10 / 0,20 | 1 Kraut / 2 Kräuter / 3 Kräuter + 1 Kristall |
| Manatrank klein / normal / groß | 25 % / 40 % / 60 % des max. Manas | 45 s (gemeinsam „mana“) | 0,05 / 0,10 / 0,20 | 1 / 2 / 3 Kristalle (+ 1 Kraut) |
| Ausdauertrank | 50 % der max. Ausdauer | 45 s | 0,08 | 1 Kraut + 1 Kristall |
| Gegengift | beendet Gift und Schaden über Zeit | 20 s | 0,05 | 1 Kraut |
| Waffenöl I / II / III | +5 % / +8 % / +12 % Schaden, 10 min | – | 0,10 / 0,20 / 0,35 | Kräuter und Kristalle |
| Katalysator I / II / III | Qualität +5 / +10 / +15 (`crafting.md`) | – | 0,20 / 0,50 / 1,00 | III zusätzlich 2 Kernsplitter |
| Pfeile, Bolzen (25er-Bündel) | Munition der Fernkampfwaffe | – | 0,01 je Stück | 1 Brett |

- **Grundwert** = `15 × 1,05^Stufe × Wertfaktor`; Verbrauchsgüter haben die Stufe `10 × Thema − 5`.
- **Veralten:** Ein Verbrauchsgut mit Stufe unter (Spielerstufe − 10) wirkt nur zu 50 %. Verhindert, dass ein Spieler auf Stufe 100 billige Stufe-1-Tränke benutzt und die Goldsenke umgeht.
- **Munition:** Nur Fernkampf-Skills der Zweige „Fernkampf“ verbrauchen je Einsatz 1 Stück; Basisangriffe sind kostenlos. Ohne Munition ist der Skill gesperrt, der Basisangriff geht weiter (kein Totalausfall).
- **Trank-Werte der Boss-Simulation** (35 %, 30 s) sind jetzt Daten (`consumables.json`); `boss_scaling.py` liest sie dort.
- **Prüfung der Goldsenke:** angenommen je Stunde im Mittel 3 Heiltränke, 10 Munitionsstücke, 1 Katalysator I, 0,5 Waffenöl I → `0,65 × 15 / 40` = **24 %** der Einnahmen (Ziel 25 %, `market.md`), unabhängig von der Stufe (beide Seiten wachsen mit `1,05^L`).

## Unikate der Themen-Bosse (`uniques.json`)

- 10 Bosse × **6 Vorlagen** = 60: Einhandwaffe, Zweihandwaffe, Bogen, Stab, Brust, Ring. Je Sieg wird genau eines verlost (`stats.md`).
- **Stufe** `min(100, Boss-Ebene + 5)`, Qualität „episch“ (Faktor 1,36 → Grundwert × 1,85), Mindest-Charakterstufe = Boss-Ebene.
- **Eine Sonderwirkung** je Vorlage, aus 12 Wirkungen; Wert `Basis + Zuwachs × Thema`; Wirkungen sind je Platz auf vier passende beschränkt und wechseln von Boss zu Boss:

| Wirkung | Basis | Zuwachs je Thema | Wert bei Thema 10 | Ausrüstungsobergrenze |
|---|---|---|---|---|
| `critChance` | 3 % | 0,3 % | 6 % | 35 % gesamt (`stats.md`) |
| `damageDealt` | 4 % | 0,4 % | 8 % | – |
| `lifesteal` | 1,5 % | 0,15 % | 3 % | – |
| `maxHpBonus` | 4 % | 0,4 % | 8 % | – |
| `cooldownRecovery` | 4 % | 0,4 % | 8 % | 20 % |
| `manaRegenBonus` | 15 % | 1,5 % | 30 % | – |
| `staminaRegenBonus` | 10 % | 1,0 % | 20 % | – |
| `damageTakenReduction` | 2 % | 0,2 % | 4 % | 25 % |
| `moveSpeed` | 3 % | 0,3 % | 6 % | 15 % |
| `healingDone` | 5 % | 0,5 % | 10 % | – |
| `thornsFactor` | 8 % | 0,8 % | 16 % | – |
| `startShield` | 4 % | 0,4 % | 8 % der max. LP, einmal je Kampf | – |

  Eine Vorlage zeigt immer genau ihre Wirkung; die Zahlen sind klein, weil ein Unikat vor allem **Besonderheit und Handelswert** liefert (Ankauf 40 %, Verkauf 300 % des Grundwerts beim Händler, `market.md`).
- Namen und Beschreibungen: Lokalisierung (`item.unique.<boss>.<n>.name`), narrative-designer.

## Händler (Kapazität, Rezepte, Zielbestand)
Siehe `market.md`, Abschnitt „Dynamische Ware“, Regel 6, und `market.json` → `merchants.production`. Simulation `tools/balance/merchant_sim.py` (Gleichgewicht nach 240 h):

| Ort | Zufluss/h je Linie und Stufe | Nachfrage/h | Verkaufsfaktor für Spieler | Preisfaktor Kauf | unerfüllte Nachfrage |
|---|---|---|---|---|---|
| Hauptstadt | 30 | 20 | 1,00 | 1,48 | 0 % |
| Hauptstadt | 90 | 30 | 1,00 | 0,79 | 0 % |
| Hauptstadt | 90 | 90 | 1,00 | 1,60 | 0 % |
| Hauptstadt | 270 | 90 | 0,42 | 1,60 | 0 % |
| Dorf | 30 | 20 | 1,00 | 1,16 | 0 % |
| Dorf | 90 | 30 | 0,58 | 0,95 | 0 % |

Lesart: Bei normaler Last zahlt der Händler den vollen Ankaufpreis; bei Dauer-Farmen weit über der Nachfrage (270/h) fällt der Preis auf 40 % (Farm-Bremse, `market.md`). Ein Dorf mit 90/h Zufluss ist eine Ausnahmelast und zeigt die Kapazitätsgrenze (47 % unerfüllte Nachfrage bei gleichzeitig 90/h Nachfrage).

## Eingaben, Server und Client
- Inventar, Ausrüsten und Herstellen: Antippen/Klicken/Gamepad A; Vergleichsanzeige beim Ausrüsten (besser/schlechter als aktuell, nicht nur Farbe). Details: ui-ux-designer.
- Server allein: Ausrüsten (Platz, Hände, Rüstungsart, Stufe), Haltbarkeit, Verbrauch von Tränken und Munition, Herstellen, Unikat-Vergabe. Der Client zeigt nur an.

## Randfälle
- Zweihandwaffe angelegt, Schild im Inventar: Schild wird automatisch abgelegt (ins Inventar; bei vollem Inventar ins Postfach).
- Verbrauchsgut mit zu niedriger Stufe: kann benutzt werden (wirkt 50 %), Anzeige „veraltet“.
- Ammo leer während Skill: Skill wird nicht ausgelöst, keine Abklingzeit, Meldung „Keine Munition“.
- Unikat und Haltbarkeit 0: wirkt zu 50 %, Sonderwirkung ebenfalls halbiert; Reparatur wie normale Ausrüstung.
- Rezept mit Zwischenprodukt, das der Spieler nicht hat: Herstellen gesperrt, Anzeige zeigt fehlende Zutat und den Materialhändler.

## Akzeptanzkriterien
- [ ] Alle Plätze, Rüstungsarten, Gewichte und Haltbarkeit in `data/items/equipment.json`; Mittel der Wertfaktoren 1,0 (Prüfskript)
- [ ] 28 Rezeptfamilien × 20 Rezepte; Zutatenwert 70–125 % des Grundwerts (Prüfskript)
- [ ] Verbrauchsgüter ergeben 20–30 % der Einnahmen (Prüfskript)
- [ ] 60 Unikat-Vorlagen mit Stufe, Qualität und Sonderwirkung (Prüfskript)
- [ ] Heiltrank 35 % / 30 s steht in `consumables.json`; `boss_scaling.py` reproduziert die Tabelle in `stats.md` (±2 %)
- [ ] Zweihandwaffe lässt Schild nicht zu (Server-Test)

## Offene Fragen an den Menschen
Keine. Buch-Zutaten und -Preise: `scribe.md` (T-0013). Rohstoffnamen: Tabelle oben (T-0013).

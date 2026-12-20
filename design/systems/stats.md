# System: Attribute, abgeleitete Werte und Stufen

> Ticket T-0005, angepasst in T-0008 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001 (Vorlage: klassische sechs Attribute), D-0007 (eigene Formeln, keine Würfelregeln), D-0008 (Stufe 100, ≈150 h, nur PvE, Themen-Bosse), D-0009 (Respawn-Dauern, Raid 20)
> Werte: `data/balance/stats.json`, `progression.json`, `bosses.json` (T-0009)
> Simulation Boss-Skalierung: `tools/balance/boss_scaling.py` (liest seit T-0011 `bosses.json`, `stats.json`, `consumables.json`)
> Hort-Anführer eroberter Dörfer: `conquest.md`; Heiltrank-Werte jetzt in `data/items/consumables.json` (35 %, 30 s bestätigt)

## Ziel / Spielgefühl
- Sechs vertraute Attribute, deren Wirkung man ohne Rechnen versteht: „Mehr Stärke = mehr Nahkampfschaden“.
- Jede Stufe fühlt sich wie ein Schritt an (2 Punkte verteilen), jede 10. Stufe wie ein Meilenstein (+3 extra).
- Eine Formelwelt für Spieler **und** Monster (Monster entwickeln sich mit Stufen und Statpunkten, R-0001).
- Kein Zufallswurf entscheidet über Treffer oder Fehlschlag allein: Wer trifft, macht immer Schaden (Streiftreffer statt „verfehlt“).

## Attribute

| Kürzel | Attribut | Wirkt auf |
|---|---|---|
| STÄ | Stärke | Nahkampfschaden, Traglast |
| GES | Geschick | Fernkampfschaden, Präzision, Ausweichen, Kritische Treffer |
| KON | Konstitution | Lebenspunkte, Energie (Höchstwert) |
| INT | Intelligenz | Magieschaden (Elemente, Arkan), Mana |
| WEI | Weisheit | Heilung, Naturmagie, Mana-Regeneration, Magieschutz |
| CHA | Charisma | Barden-/Unterstützungseffekte, Händlerpreise, Gruppenaura-Reichweite |

## Regeln
1. Grundwert jedes Attributs: **10**. Dazu Rassenbonus (`races.md`) und +2 auf das Hauptattribut der Startklasse (`classes.md`).
2. Statpunkte: **2 je Stufenaufstieg**, zusätzlich **+3 bei jeder 10. Stufe** (10, 20 … 100). Summe bis Stufe 100: 2 × 99 + 3 × 10 = **228**.
3. Obergrenze je Attribut ohne Ausrüstung: **150**. Ausrüstung und Effekte dürfen darüber hinausgehen.
4. Umverteilen: kostenlos bis Stufe 10; danach `50 × Stufe` Gold (Goldsenke, siehe `market.md`), höchstens einmal pro 24 h.
5. **Stufenobergrenze: 100** (D-0008). Empfohlene Stufe einer Ebene = Nummer der Ebene (Ebene 37 → Stufe 37), wie im Weltplan.
6. Stufenunterschied zum Gegner: Erfahrung × 1,0 bei ±5 Stufen; −10 % je weitere Stufe darunter (min. 10 %); keine Zusatz-XP für deutlich stärkere Gegner (verhindert „Mitziehen“ durch Freunde).
7. Nur PvE (D-0008): Alle Formeln gelten für Spieler gegen Monster und Monster gegen Spieler. Spieler können einander keinen Schaden zufügen.

## Abgeleitete Werte (eigene Formeln)

`L` = Charakterstufe, `A` = für die Aktion maßgebliches Attribut (STÄ Nahkampf, GES Fernkampf, INT Magie, WEI Heilung/Natur, CHA Barde).

| Wert | Formel | Hinweis |
|---|---|---|
| Lebenspunkte (LP) | `50 + 10 × KON + Klassen-LP-Faktor × L` | Faktor 6 (Magier) bis 12 (Krieger), siehe `classes.md` |
| Mana | `30 + 5 × INT + 3 × WEI + 2 × L` | |
| Mana-Regeneration / s | `1 % von Mana + 0,1 × WEI` | im Kampf halbiert |
| Energie (früher Ausdauer) | `100 + KON + 0,5 × GES` | Fernkampf-Ressource (D-0026); wächst bewusst wenig; Kosten sind feste Werte. Wut (Nahkampf) ist fest 100, siehe `skills.md` |
| Energie-Regeneration / s | `20` nach 0,5 s ohne Verbrauch (D-0026, vorher 15 nach 1 s) | auch im Kampf |
| Waffengrundschaden `W` | `6 + 1,6 × Gegenstandsstufe` | Gegenstandsstufe ≈ Stufe der Ebene, aus der das Item stammt |
| Schaden je Treffer | `W × (1 + A / 40) × Skillfaktor × Qualitätsfaktor × Krit × (1 − Schutz)` | Qualitätsfaktor aus `crafting.md` |
| Heilung | `W_Fokus × (1 + WEI / 40) × Skillfaktor × Qualitätsfaktor` | |
| Schutz (Rüstung) | `Rüstung / (Rüstung + 40 + 12 × L_Angreifer)`, max. 75 % | gegen körperlichen Schaden |
| Magieschutz | wie Schutz, mit `Magierüstung = 0,5 × WEI + Ausrüstung` | gegen Magieschaden |
| Präzision `P` | `2 × L + GES + 0,5 × A` | |
| Ausweichen `E` | `2 × L + GES + Ausrüstungsbonus` | schwere Rüstung: Ausrüstungsbonus negativ |
| Trefferchance | `0,85 + 0,30 × (P − E) / (P + E)`, begrenzt auf 60–98 % | gilt nur, wenn die Trefferfläche getroffen wurde; Fehlschlag = **Streiftreffer 30 %** |
| Kritische Trefferchance | `5 % + 0,15 % × (GES − 10)`, max. 35 % | |
| Kritischer Schaden | 150 % (+ Ausrüstung) | |
| Händlerpreis-Rabatt | `0,1 % × (CHA − 10)`, max. 10 % | Ankauf durch Händler im gleichen Maß besser |
| Traglast | `100 + 2 × STÄ` Gewichtseinheiten | |

### Gegner-Referenz (gleiche Formelwelt)
Monster einer Stufe `L` (normal, ohne Entwicklung):

| Wert | Formel |
|---|---|
| LP | `30 + 9 × L + 0,2 × L²` |
| Rohschaden je Treffer | `8 + 2,4 × L` |
| Elite | LP × 3, Schaden × 1,5 |
| Hort-Boss (Brutstätte, eroberte Siedlung) | skaliert mit der Gruppengröße, siehe Abschnitt „Bosse“ |
| Themen-Boss (Ebene x0) | skaliert mit der Gruppengröße, siehe Abschnitt „Bosse“ |

Erfahrung je Kill (T-0023): `XP(Kill) = baseXp × Gegnerstufe^1,1 × xpFactor des Gegners` mit `baseXp = 3,5` (`combat.json`), Elite × 3, danach Stufenunterschied (Regel 6) und Starterbonus (+50 % auf Ebene 1, linear auslaufend bis 0 bei Ebene 10, D-0021). Herleitung und Tabelle für Stufe 1 bis 12 sowie Todesregeln: `combat.md`. Gegnerwerte der Wälder: `data/balance/forestMonsters.json`, `bestiary.md`.

Monster-Entwicklung (Roaming, T-0007): Monster erhalten bei Entwicklung Stufen und je Stufe 2 Statpunkte nach einem Familienprofil – gleiche Regeln wie Spieler.

## Level-Kurve

- Erfahrung bis zur nächsten Stufe: `XP(L) = 50 × L^2,1`, auf 10 gerundet.
- Annahme für die Spielzeit: Erfahrung pro Minute bei gleichstufigen Gegnern ≈ `28 × L^1,1` (Kämpfe + Aufgaben). Ergebnis: Zeit je Stufe ≈ 1,8 × L Minuten.
- Einstieg: Aufgaben in Ebene 1–5 geben +50 % Erfahrung, damit Stufe 5 in rund 15 Minuten erreicht ist.

Berechnet (Skript im Scratchpad, Übernahme nach `tools/balance/` als Folge-Ticket):

| Stufe | XP bis nächste | XP gesamt | ≈ Minuten je Stufe | ≈ Stunden gesamt |
|---|---|---|---|---|
| 1 | 50 | 50 | 1,8 | 0,0 |
| 5 | 1 470 | 3 150 | 8,9 | 0,4 |
| 10 | 6 290 | 23 560 | 17,8 | 1,6 |
| 20 | 26 990 | 187 830 | 35,7 | 6,2 |
| 30 | 63 230 | 643 900 | 53,6 | 13,8 |
| 50 | 184 840 | 3 074 450 | 89,3 | 37,9 |
| 70 | 374 690 | 8 649 090 | 125,0 | 74,0 |
| 90 | 635 150 | 18 758 750 | 160,7 | 121,9 |
| 99 | 775 900 | 25 167 940 | 176,8 | 147,3 |

Ziel: Stufe 100 nach rund **150 Spielstunden**; die ersten 10 Stufen in unter 2 Stunden.

## Prüfung der Formeln (Simulation)

Beispiel-Builds: Krieger (55 % STÄ, 35 % KON, 10 % GES; schwere Rüstung `6 + 6 × L`), Magier (55 % INT, 25 % WEI, 20 % KON; Stoff `2 + 2 × L`). Waffe gleicher Stufe, Qualität „gewöhnlich“.

| Stufe | Krieger LP | Krieger Schaden | Treffer bis Monster fällt | Monster-Treffer bis Krieger fällt | Magier LP | Magier Mana | Monster-Treffer bis Magier fällt |
|---|---|---|---|---|---|---|---|
| 1 | 172 | 10 | 3,8 | 20 | 156 | 135 | 16 |
| 10 | 350 | 36 | 3,9 | 15 | 250 | 228 | 9 |
| 25 | 650 | 97 | 3,9 | 14 | 410 | 375 | 7 |
| 50 | 1 160 | 249 | 3,9 | 13 | 680 | 627 | 6 |
| 75 | 1 650 | 463 | 4,0 | 13 | 940 | 874 | 6 |
| 100 | 2 160 | 743 | 3,9 | 13 | 1 210 | 1 129 | 6 |

Ergebnis: Ein gleichstufiges Normal-Monster fällt auf allen Stufen nach rund 4 Treffern; der Krieger hält gut doppelt so viel aus wie der Magier, der dafür auf Distanz kämpft. Die Kurve bleibt über 100 Stufen stabil (keine Explosion durch quadratische Effekte).

## Bosse: Skalierung nach Gruppengröße (D-0008 Punkt 14)

Spielgefühl: Ein Themen-Boss ist ein Gatekeeper. Allein ist er extrem schwer, aber mit sehr gutem Ausweichen und Tränken schaffbar. Mit 3–5 Spielern ist er die vorgesehene Herausforderung, ein Raid (bis 20) ist schneller, aber nicht trivial. Für Hort-Bosse (Brutstätten, eroberte Dörfer) gilt dieselbe Formel mit kleineren Grundwerten.

### Teilnehmer
- **Teilnehmer** = Spieler, der vor dem **Kampfsiegel** die Arena betreten hat. Das Siegel schließt die Arena für neue Spieler **60 s nach Kampfbeginn** (Kampfbeginn = erster Schaden am Boss).
- **Raid-Obergrenze: 20 Teilnehmer** (D-0009). Weitere Spieler kommen nicht hinein (Anzeige „Arena voll 20/20“).
- Gefallene Teilnehmer erscheinen an einem Rückkehrpunkt direkt vor der Arena (Lage: level-designer) und dürfen jederzeit wieder hinein; das Siegel sperrt nur neue Spieler.
- `n` = Teilnehmer, die gerade in der Arena sind (lebend oder gefallen und im Rückkehrfenster von 30 s). Steigt `n`, wird sofort neu skaliert; sinkt `n` (Verlassen, Verbindungsabbruch), erst nach 30 s.
- Beim Neu-Skalieren bleibt der **LP-Anteil** des Bosses gleich (Boss bei 60 % bleibt bei 60 %).
- `n_max` = höchstes `n` während des Kampfes. Belohnungen richten sich nach `n_max` (verhindert: zu viert anfangen, kurz vor Schluss drei Spieler verlassen, Solo-Belohnung kassieren).

### Formeln
`ML(L)` = LP eines Normal-Monsters der Stufe `L` (Tabelle oben), `MS(L)` = dessen Rohschaden.

| Wert | Themen-Boss | Hort-Boss |
|---|---|---|
| LP | `210 × (n / 4)^0,66 × ML(L)` | `60 × (n / 4)^0,66 × ML(L)` |
| Schaden je Treffer | `MS(L) × (2,0 + 0,05 × max(0, n − 4))` | `MS(L) × (1,6 + 0,05 × max(0, n − 4))` |
| Angriffstakt | Einzelangriff auf das Ziel mit Aggro alle 2,5 s; jeder 3. Takt zusätzlich ein Flächenangriff | wie Themen-Boss |
| Mechaniken | Anzahl Beschwörungen je Welle `1 + floor(n / 3)`; gleichzeitige Bodenmarkierungen `1 + floor(n / 2)` | wie Themen-Boss |
| Wut (Enrage) | ab 15 min Kampfdauer +10 % Schaden je weitere Minute | ab 8 min, sonst gleich |
| Kontrolle | immun gegen Festhalten/Betäuben, Verlangsamung halbiert (`skills.md`) | wie Themen-Boss |

Fairness-Regeln für Solo: Mindestens 70 % des Boss-Schadens kommen aus angekündigten Angriffen (Bodenmarkierung oder Ausholbewegung mit mindestens 1,0 s Vorwarnung), denen man vollständig ausweichen kann. Kein Angriff tötet einen Spieler mit vollen LP und ausgewogenem Build mit einem Treffer.

Grundannahmen der Simulation: Ein Spieler mit ausgewogenem Build trifft etwa 1-mal pro Sekunde und besiegt ein Normal-Monster mit 4 Treffern; gegen Bosse macht er wegen Ausweichen und Mechaniken in 70 % der Zeit Schaden. Heiltrank: 35 % der max. LP, Abklingzeit 30 s (bestätigt in `data/items/consumables.json`, T-0011). Krieger und Magier wie in der Tabelle oben.

### Ergebnis (Simulation `tools/balance/boss_scaling.py`, Stufe 50)

Themen-Boss:

| n | LP in Monster-LP | Boss-LP (Stufe 50) | Schadensfaktor | Zielzeit | Treffer bis Krieger fällt | Treffer bis Magier fällt |
|---|---|---|---|---|---|---|
| 1 (solo) | 84 | 82 430 | 2,00 | 8,0 min | 6,7 | 3,1 |
| 2 | 133 | 130 246 | 2,00 | 6,3 min | 6,7 | 3,1 |
| 3 | 174 | 170 210 | 2,00 | 5,5 min | 6,7 | 3,1 |
| 4 (Referenz) | 210 | 205 800 | 2,00 | 5,0 min | 6,7 | 3,1 |
| 5 | 243 | 238 455 | 2,05 | 4,6 min | 6,6 | 3,0 |
| 8 | 332 | 325 181 | 2,20 | 4,0 min | 6,1 | 2,8 |
| 10 | 384 | 376 778 | 2,30 | 3,7 min | 5,9 | 2,7 |
| 15 | 502 | 492 386 | 2,55 | 3,2 min | 5,3 | 2,4 |
| 20 (Raid) | 607 | 595 341 | 2,80 | 2,9 min | 4,8 | 2,2 |

Hort-Boss: solo 24 Monster-LP / 2,3 min; zu viert 60 / 1,4 min; Raid 20: 174 / 0,8 min; Schadensfaktor 1,6 bis 2,4.

**Hinweis T-0023:** Die Annahme „1 Treffer je Sekunde“ gilt nur für den Basisangriff allein; mit Skills erbringt ein Stufe-10-Charakter rund das 2,4-Fache (`boss-knorrmahd.md`). Für den ersten Boss (Knorrmahd) gleicht `hpFactor` 2,0 den Unterschied aus; die Tabelle oben bleibt die Grundformel für alle anderen Bosse, bis der Playtest eine globale Anhebung begründet.

**Warum „solo extrem schwer, aber möglich“:** Solo dauert der Kampf 8 Minuten. In dieser Zeit greift der Boss den Spieler rund 256-mal an (Einzel- und Flächenangriffe). Ein Krieger muss **83 %** davon ausweichen und alle 30 s einen Trank nehmen (ohne Tränke 97 %); ein Magier braucht auf Distanz noch mehr. Zu viert verteilt sich der Druck: Der Krieger hält die Aggro, ein Heiler stützt ihn, die anderen weichen nur den Flächenangriffen aus. Zielzeiten sind auf Stufe 10, 50 und 100 gleich (Kontrollläufe im Skript), die Solo-Quote liegt zwischen 79 % (Stufe 10) und 83 % (Stufe 50/100). Hort-Boss solo: 72 % – schwer, aber für geübte Spieler gut machbar.

### Belohnung bei jedem Sieg
Jeder Sieg wird belohnt, auch wiederholte (D-0008: Belohnungen erneut erhältlich). Belohnt wird jeder Teilnehmer, der beim Sieg in der Arena ist (auch gefallen im Rückkehrfenster) **und** in den letzten 60 s Schaden, Heilung, Schild oder Spott beigetragen hat **oder** mindestens 50 % der Kampfzeit in der Arena war. Keine Teilung: Jeder bekommt seinen vollen Anteil.

| Belohnung | Themen-Boss | Hort-Boss |
|---|---|---|
| Erfahrung | Gegenwert von 20 Spielminuten: `20 × 28 × L^1,1` | `6 × 28 × L^1,1` |
| Gold | Gegenwert von 20 Spielminuten: `(20 / 60) × 40 × 1,05^L` | `(6 / 60) × 40 × 1,05^L` |
| Klassenpunkte | 25 (`classes.md`) | 25 |
| Monsterkerne (`crafting.md`) | `max(2, ceil(6 / n_max))` Monsterkerne der Themenstufe je Teilnehmer (solo 6, zu zweit 3, ab 3 Spielern 2) | 3 Kernsplitter je Teilnehmer + 25 % Chance auf 1 Monsterkern |
| Boss-Unikat | genau **1** je Sieg aus der Beutetabelle des Bosses (6 Vorlagen je Boss); geht per sichtbarer Verlosung an einen Teilnehmer, alle mit gleicher Chance; solo sicher. Jedes Stück ist ein Einzelstück mit eigener ID, Seriennummer und Besitzkette (`market.md`) | – |
| Einklangsstein | 15 % je Teilnehmer bei Themen-Bossen ab Ebene 71 (`classes.md`) | – |
| Erster Sieg (je Spieler und Boss) | Titel „Bezwinger von <Boss>“ + 1 zusätzlicher Monsterkern | – |

Werte: `data/balance/bosses.json` (`scaling`, `rewards`); Monsterkerne/Kernsplitter stehen in `crafting.json` (`cores.sources`), der Einklangsstein in `classes.json` (`attunementStone`). Unikat-Vorlagen: `data/items/` (Folge-Ticket).

## Themen-Tor und Boss-Respawn (D-0008 Punkt 14, global)

Ein Sieg über einen Themen-Boss öffnet das **Themen-Tor** (Ebene x0 → Hauptstadt x1 des nächsten Themas) **für alle Spieler auf allen Servern und Places**, bis der Boss zurückkehrt. Der Torzustand liegt im Weltzustand (DataStore, gemeinsam für alle Places), Benachrichtigung per MessagingService (`design/tech/feasibility.md`).

### Respawn-Dauer (D-0009)

Gezählt ab dem **ersten** Sieg eines Zyklus. Spätere Siege im selben Zyklus verlängern nichts.

| Thema | Boss-Ebene | Respawn nach | Begründung |
|---|---|---|---|
| 1 Wälder | 10 | 8 h | viele neue Spieler; sie sollen den Gatekeeper regelmäßig erleben, Kerne niedriger Stufe fließen |
| 2 Seen | 20 | 8 h | wie oben |
| 3 Jungle | 30 | 12 h | |
| 4 Sumpf | 40 | 12 h | |
| 5 Berge | 50 | 16 h | |
| 6 Schnee | 60 | 16 h | |
| 7 Wüste & Ruinen | 70 | 24 h | weniger, stärkere Spieler; ein Sieg wirkt länger für die Gemeinschaft |
| 8 Höhlen | 80 | 24 h | |
| 9 Himmel | 90 | 48 h | |
| 10 Hölle | 100 | 48 h | Endboss: kein Tor dahinter, Respawn steuert nur die Belohnungen |

Ziel-Kennzahlen (Analytics, Anpassung nur über `data/balance/bosses.json`): Anteil der Zeit mit offenem Tor je Thema 70–95 %; mindestens 3 Siege (Server) je Zyklus in den Themen 1–6.

### Zustände des Tors (je Thema, global)
`geschlossen` (Boss lebt) → erster Sieg → `offen` (`besiegtAm`, `respawnAm = besiegtAm + Respawn`) → 10 min vor `respawnAm`: `erwacht bald` (Ankündigung auf allen Servern, Countdown am Tor) → `geschlossen` (Boss erscheint auf allen Servern neu).

### Regeln
1. **Erster Sieg zählt:** Der Server schreibt den Sieg atomar in den Weltzustand (nur wenn der Zustand noch `geschlossen` ist). Auf diesem Server öffnet das Tor sofort, auf allen anderen innerhalb von höchstens 60 s.
2. **Nachzügler-Fenster 15 min:** Nach dem ersten Sieg bleibt der Boss auf allen anderen Servern noch 15 min bekämpfbar („Der Wächter wankt“). Kämpfe, die in diesem Fenster beginnen, laufen bis zum Ende und werden voll belohnt. Danach verschwindet der Boss auf Servern ohne laufenden Kampf mit einer Meldung (Sinn: „Helden haben <Boss> besiegt – das Tor ist offen!“). Grund: Bei vielen Servern fiele ein beliebter Boss sonst Minuten nach dem Respawn, und fast niemand bekäme Beute.
3. **Laufende Kämpfe** enden nie durch den Weltzustand: Ein Kampf, der vor dem Ende des Nachzügler-Fensters begann, läuft weiter, auch wenn das Tor schon offen ist. Scheitert die Gruppe, verschwindet der Boss ohne Nachteil.
4. **Erworbener Zugang bleibt:** Wer die Hauptstadt des nächsten Themas einmal betreten hat, hat dort Portal und Wegstein freigeschaltet und behält sie, auch wenn das Tor wieder schließt. Das geschlossene Tor sperrt nur den **ersten** Weg ins nächste Thema. Kein Spieler verliert durch den Respawn Fortschritt.
5. **Respawn:** Der Boss erscheint auf allen Servern zum Zeitpunkt `respawnAm` (Serverzeit UTC). Sind in diesem Moment Spieler in der Arena, erscheint er am Arenarand und greift erst an, wenn jemand angreift oder 10 s vergangen sind.
6. Das Tor zeigt seinen Zustand immer sichtbar: offen (Licht, Weg frei), geschlossen (Siegel, Name des Bosses), erwacht bald (Countdown).

Datenbedarf für die Umsetzung (Weltzustand): je Thema `{v, zustand, besiegtAm, respawnAm, zyklus, siegeImZyklus}`.

### Randfälle Tor und Boss
- Zwei Server siegen fast gleichzeitig: Nur der erste Schreibvorgang setzt `besiegtAm`; beide Gruppen werden voll belohnt.
- Weltzustand nicht lesbar (Dienst gestört): Server nutzt den zuletzt bekannten Zustand; ist keiner bekannt, gilt `geschlossen`. Zugang aus Regel 4 bleibt davon unberührt.
- Serverneustart oder Wechsel des Place: Zustand kommt aus dem Weltzustand, Zeiten sind absolut gespeichert.
- Spieler steht beim Schließen gerade im Tor-Übergang: Der Übergang wird abgeschlossen.
- Spieler verlässt das Spiel im Bosskampf: zählt 30 s weiter für `n`, erhält ohne Anwesenheit beim Sieg keine Belohnung.
- Alle Teilnehmer fallen: Kampf endet nach 30 s ohne Lebende in der Arena, Boss heilt auf 100 %, Siegel öffnet sich.
- Server mit mehr als 20 Spielern an der Arena: Wer keinen Platz hat, wartet; die Arena öffnet nach dem Kampf wieder (falls der Boss noch lebt).

## Zustände
- Charakter: `Stufe L`, `freie Statpunkte`, `verteilte Punkte je Attribut`, `letztes Umverteilen (Zeitstempel)`.
- Aufstieg: `XP ≥ XP(L)` → Stufe +1, Punkte gutschreiben, LP/Mana voll; Überschuss-XP bleibt erhalten.
- Bosskampf (je Server): `bereit` → `Kampf (offen für Beitritt, 60 s)` → `Kampf (versiegelt)` → `Sieg` | `gescheitert` (Boss heilt, Arena öffnet). Je Spieler: `besiegteBosse[]` (Erster Sieg, Titel, Meilensteine).
- Themen-Tor: siehe Abschnitt „Themen-Tor und Boss-Respawn“.

## Eingaben
- Charakterfenster: `+`-Knöpfe je Attribut (Antippen/Klicken/Gamepad A), „Bestätigen“ sendet alle Änderungen gesammelt. PC: Taste C, Gamepad: Menü → Charakter.

## Server / Client
- Server allein: XP-Vergabe, Aufstieg, Punktevergabe, alle Formeln, Schadensberechnung.
- Client: zeigt Vorschau der Werte (gleiche Formeln aus `ReplicatedStorage.Shared`), sendet `AllocateStats({STÄ=n,…})`. Server prüft: Ganzzahlen ≥ 0, Summe ≤ freie Punkte, Obergrenze 150, Rate (max. 2 Anfragen/s).
- Bosse: Server allein zählt Teilnehmer (`n`, `n_max`) nach Position und Beitrag, skaliert LP und Schaden, entscheidet über Sieg, Belohnung, Verlosung des Unikats und schreibt den Torzustand in den Weltzustand. Der Client sendet keine Boss-spezifischen Anfragen; er zeigt nur an (Bosslebensbalken mit `n`, Tor-Countdown).

## Randfälle
- Spieler verlässt das Spiel mit unverteilten Punkten: bleiben gespeichert.
- XP-Gewinn über mehrere Stufen auf einmal (Bossbelohnung): alle Aufstiege nacheinander, Punkte summiert.
- Stufe 100 erreicht: XP-Überschuss wird in Klassenpunkte umgewandelt (1 je 5 000 XP), damit Spielen weiter Fortschritt bringt.
- Serverneustart während Aufstieg: Aufstieg gilt erst mit gespeichertem Datensatz; bei Fehler wird beim nächsten Laden aus XP neu berechnet (Stufe ist aus XP ableitbar).

## Feedback
- Aufstieg: Lichtsäule + Ton + Hinweis „2 Punkte verfügbar“ (pulsierender Punkt am Charakter-Knopf). 10. Stufe: größerer Effekt, „+5 Punkte“.
- Streiftreffer: graue Schadenszahl; Krit: große gelbe Zahl.
- Bosskampf: Bosslebensbalken oben mit Symbol „Gruppengröße n“ (Zahl + Personen-Symbol); beim Neu-Skalieren kurzer Hinweis „Der Wächter wird stärker“. Angekündigte Angriffe immer mit Bodenmarkierung **und** Ton.
- Tor geöffnet: Meldung auf allen Servern des Themas und im Hub; Tor leuchtet.

## Akzeptanzkriterien
- [ ] Alle Formeln stehen in `data/balance/stats.json` bzw. in einem geteilten Formel-Modul, keine Zahlen im Code
- [ ] Simulation in `tools/balance/` reproduziert die Tabelle oben (±2 %)
- [ ] Gleichstufiges Normal-Monster fällt bei ausgewogenem Build nach 3–5 Treffern auf Stufe 1, 50 und 100
- [ ] Stufe 10 im Playtest in unter 2 Stunden erreichbar
- [ ] Boss-Skalierung und Respawn-Dauern stehen in `data/balance/bosses.json`; `tools/balance/boss_scaling.py` reproduziert die Boss-Tabelle (±2 %)
- [ ] Boss-LP für n = 1, 4 und 20 entspricht der Formel; beim Wechsel von n bleibt der LP-Anteil gleich (Test)
- [ ] Belohnungen richten sich nach `n_max`, nicht nach dem `n` beim Sieg (Test)
- [ ] Ein Sieg auf Server A öffnet das Tor auf Server B innerhalb von 60 s (Mehrserver-Test in der privaten Test-Experience, D-0008 Punkt 16)
- [ ] Spieler mit freigeschaltetem Hauptstadt-Portal erreichen das nächste Thema auch bei geschlossenem Tor
- [ ] Solo-Sieg über einen Themen-Boss der eigenen Stufe ist im Playtest möglich (mindestens ein geübter Tester), eine Gruppe von 4 schafft ihn im ersten oder zweiten Versuch

## Offene Fragen an den Menschen
Keine offen. Respawn-Dauern und Raid-Obergrenze 20 entschieden in D-0009.

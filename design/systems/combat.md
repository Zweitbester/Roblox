# System: Kampf-Kern und Gegner-Verhalten (Wälder)

> Ticket T-0023, T-0035 · Stand 2026-12-19 · Status: Entwurf (Startwerte, im Playtest prüfen) · Entscheidungen: D-0021 (Tod, Starterbonus, Boss-Kalibrierung)
> Grundlage: `stats.md` (Formeln, Gegner-Referenz, Level-Kurve), `skills.md` (Skills, Server prüft), D-0017, Übergaben T-0018 und T-0019
> Werte: `data/balance/combat.json` (auch `death`), `progression.json` (`starterBonus`), `skillCast.json`, `forestMonsters.json`, `bosses.json` (Boss: `boss-knorrmahd.md`)
> Simulation: `tools/balance/forest_balance.py` (Erfahrung, Gegner, Boss), `tools/balance/check_balance_data.py` (Konsistenz, ruft die Simulationen auf)

## Ziel / Spielgefühl
- Der Basisangriff fühlt sich sofort und knackig an (Zahl in unter 0,2 s), Skills sind deutlich stärker, aber Ressource und Abklingzeit zwingen zu Entscheidungen.
- Ein gleichstufiges Normal-Monster fällt nach 3 bis 5 Treffern (`stats.md`). Der Wald ist der Einstieg: ein einzelner Gegner oder ein kleines Rudel kostet einen Anfänger ohne Rüstung höchstens rund 40 % der Lebenspunkte, nie mehr als die Hälfte (Elite).
- Gegner sind lesbar: jede Besonderheit (Sprung, Ansturm, Wurzeln, Sturzflug) hat eine Vorwarnung von mindestens 0,6 s, Boss-Angriffe von mindestens 1,0 s.
- Stufe 5 nach rund 15 bis 18 Minuten, Stufe 10 nach unter 2 Stunden (`stats.md`); die Zeit je Stufe wächst gleichmäßig, ohne Sprung (Starterbonus läuft aus, D-0021).
- Sterben ist in den Wäldern folgenlos und später nur ein kleiner Rückschlag: nie Stufenverlust, nie Verlust von Gold oder Gegenständen.

## Regeln

### Basisangriff (bestätigt, Startwerte T-0018)
| Wert | Festlegung | Begründung |
|---|---|---|
| Reichweite je Hauptattribut | STÄ 8, GES 36, INT 36, WEI 28, CHA 16 Studs (+ 4 Studs Toleranz) | immer unter den Skill-Reichweiten (Funkenlanze 50, Gezielter Schuss 60); Fernkämpfer überbieten den Aggro-Radius 20 (Vorteil), Nahkämpfer (8 Studs = ein Feld) brauchen die Zielhilfe auf Touch und Gamepad |
| Abklingzeit | 0,6 s (Toleranz 0,1 s) | knackiger Takt; Skill-Faktoren sind darauf abgestimmt (Wuchtschlag 1,8 gegen 1,0) |
| Waffe/Rüstung | Platzhalter: Gegenstandsstufe = Charakterstufe, Spielerrüstung 0, bis das Ausrüstungssystem steht | alle Simulationen rechnen mit demselben Platzhalter und mit Rüstung 0 als ungünstigem Fall |
| Streiftreffer, Krit, Rundung | `stats.md`, Schaden auf ganze Zahlen (mindestens 1) | unverändert |

### Gegner-Verhalten
- **Zustände:** `idle → chase → attack`, `return → idle` (`MonsterAI`). Fähigkeiten laufen als Unterzustand von `attack` (Vorwarnung, Ausführung, Abklingzeit).
- **Standardwerte (bestätigt):** Aggro-Radius 20, Angriffsreichweite 6 (Nahkampf), Leine 90 (T-0062, vorher 45; verlässt der Gegner 90 Studs vom Heimatpunkt, kehrt er um, heilt voll und setzt die Aggro-Tabelle zurück), Schlagabstand 1,5 s, Tempo 12 (Spieler 16: man kann vor Normalgegnern weglaufen; Grauwolf 16 und Nachtkauz 18 nicht). Abweichungen je Gegner in `forestMonsters.json`.
- **Gruppen:** Gegner einer Gruppe erscheinen zusammen am selben Spawn (`group`) und teilen die Aggro im `socialAggroRadius`. Die Gruppe erscheint erst wieder, wenn alle Mitglieder tot sind, nach `respawnSeconds`.
- **Aggro-Tabelle (neu, `combat.json` → `threat`):** Bedrohung = verursachter Schaden + 0,5 × geheilter Schaden an Verbündeten; Spott setzt den Spotter auf die höchste Bedrohung; ein anderer Spieler wird erst Ziel, wenn er 130 % der Bedrohung des aktuellen Ziels hat; Zurücksetzen bei Leine und Tod. Ersetzt die Annahme „Ziel = zuletzt Treffender oder nächster“ aus T-0018.
- **Unterbrechen:** Fähigkeiten mit `castSeconds` (Sporling Heilen, Baumhexe Heilfluch, Rindenwächter Rindenschild) sind unterbrechbar, zum Beispiel mit Fußtritt. Unterbrochen: Wirkung entfällt, die Fähigkeit ist `interruptLockSeconds` (3 s) gesperrt, danach läuft die Abklingzeit normal. Elite und Bosse sind nicht unterbrechbar.
- **Vorwarnung:** Jede Fähigkeit mit `telegraphSeconds` zeigt sichtbar (Bodenmarkierung, Ausholbewegung oder Leuchten) und hörbar (kurzer Ton) 0,6 s oder länger vor der Wirkung an; der Server prüft den Treffer nach Ablauf der Vorwarnung.
- **Elite** (`stats.md`): LP × 3, Schaden × 1,5, halbe Dauer bei Kontrolleffekten, 3 × XP, Respawn 120 s.
- **Heimkehr:** Ein Gegner auf dem Rückweg (`return`) greift nicht an und heilt voll, sobald er zuhause ankommt. Wird er unterwegs angegriffen, gilt das als Provokation (`MonsterAI`) und die Aggro beginnt neu. Fernkämpfer können ihn also nicht gefahrlos „leeren“.

### Bewegung und Anzeige (T-0062)
Werte: `encounters.json` → `movement`, `combat.json` → `healthBar`, Leine je Art in `forestMonsters.json`.

- **Leine je Art:** Dornenhase 80, Wurzelkriecher 55, Waldräuber 80, Grauwolf 110, Sporling 70, Hornkeiler 100, Baumhexe 80, Nachtkauz 100, Rindenwächter 60, Glühwisp 80, Standard 90.
- **Umherstreifen:** Ruhende Gegner gehen nach 2–6 s Pause langsam (45 % Tempo) bis 10 Studs um den Heimatpunkt. Hinterhalt (noch versteckt), Übungspuppen und Bosse nicht.
- **Wege:** geradeaus, solange frei; sonst Wegsuche (höchstens 4 gleichzeitig, je Gegner frühestens alle 1,5 s). Gegner springen bis 7,2 Studs (zwei Blockstufen).
- **Aufgeben:** ohne Weg oder Fortschritt nach 5 s (dasselbe Ziel innerhalb 15 s: nach 1,5 s). Der Gegner läuft heim, ist dabei nicht treffbar und heilt zu Hause voll. Klemmt er auf dem Heimweg 6 s, wird er versetzt.
- **Schutzzonen:** 24 Studs um Start, Rückkehrpunkt und die Ankunft an den Eingängen. Wer dort steht, wird nicht angegriffen; eine laufende Verfolgung bricht ab (wie Aufgeben).
- **Lebensleisten:** 40 Studs um die eigene Figur; selbst getroffene Gegner 6 s lang bis 90 Studs; Boss 160. Beschriftung: Name in der Spielersprache und Stufe.

### Fähigkeitsarten der Wald-Gegner (Schlüssel `abilities[*].kind` in `forestMonsters.json`)
| Art | Wirkung | Wichtige Parameter |
|---|---|---|
| `leap` | Sprung auf das Ziel, Schaden am Landepunkt | `rangeStuds`, `telegraphSeconds`, `damageFactor`, `cooldownSeconds` |
| `flee` | läuft bei wenig LP weg, kehrt zurück | `belowLpFraction`, `fleeSeconds`, `healFractionOnReturn`, `once` |
| `ambush` | unsichtbar und ohne Aggro, bis ein Spieler näher als `hiddenUntilRadius` ist; erster Schlag verstärkt | `firstHitDamageFactor`, `telegraphSeconds` |
| `reposition` | wechselt periodisch die Position | `everySeconds`, `distanceStuds`, `seekCover` |
| `surround` | Gruppenmitglieder verteilen sich um das Ziel | `minSpacingDegrees` |
| `dotZone` | Bodenzone mit Schaden über Zeit | `rangeStuds`, `radiusStuds`, `zoneSeconds`, `tickSeconds`, `tickDamageFactor` |
| `healAllies` | Zauber: heilt Verbündete bestimmter Familien | `castSeconds`, `radiusStuds`, `healFractionOfMaxHp`, `targetFamilies` |
| `charge` | Ansturm in gerader Linie, bricht Hindernisse | `lengthStuds`, `widthStuds`, `speed`, `damageFactor`, `selfStunSecondsOnObstacle` |
| `groundMarker` | Bodenmarkierung mit Schaden und Verlangsamung des Spielers | `radiusStuds`, `damageFactor`, `slowFactor`, `slowSeconds` |
| `healCurse` | Zauber: senkt die Heilung des Ziels | `castSeconds`, `healingFactor`, `seconds` |
| `dive` | Sturzflug auf eine markierte Stelle | `radiusStuds`, `damageFactor`, `retreatHeightStuds` |
| `nightActivity` | schnellerer Takt nachts | `attackIntervalFactor`, `requiresDayNightCycle` |
| `shieldAllies` | Zauber: Schild auf Verbündete | `castSeconds`, `radiusStuds`, `shieldFractionOfTargetMaxHp`, `seconds` |
| `projectile`, `keepDistance` | Geschoss mit fester Fluggeschwindigkeit (ausweichbar); hält Abstand | `projectileSpeed`; `distanceStuds` |
| `lureToHazards` | lockt in Fallen des Levels (optional, im ersten Wurf weglassen) | – |

Schaden einer Fähigkeit = `damageFactor × MS(L)` (Elite × 1,5), wie der Basisschlag gegen die Rüstung des Spielers gerechnet. Der Spieler-Status „verlangsamt“ und „Heilung gesenkt“ (Baumhexe) braucht Code; im ersten Wurf darf die Fähigkeit ohne den Status nur den Schaden ausführen.

### Tod (D-0021)
Entscheidung des Menschen, Werte in `combat.json` → `death`.

| Ebene | Folge des Todes |
|---|---|
| 1 bis 10 (`freeUntilLayer`) | keine Strafe; die Figur erscheint am Rückkehrpunkt (`R`) der Ebene mit vollen LP und Mana |
| ab 11 | wie oben, dazu eine **Erfahrungsschuld** (`xpDebt`) |

Regeln der Schuld:
1. Jeder Tod erhöht die Schuld um 5 % der Erfahrung der aktuellen Stufe (`debtFractionOfLevelXp` × `Progression.xpToNext`, aufgerundet, mindestens 1). Auf der Höchststufe zählt die Erfahrung der Stufe 99.
2. Die Gesamtschuld ist auf 15 % derselben Erfahrung gedeckelt (`maxDebtFractionOfLevelXp`); weitere Tode erhöhen sie nicht (keine Abwärtsspirale).
3. Getilgt wird durch Spielen: 50 % (`repayShare`) jeder verdienten Erfahrung (Kills, Aufgaben, Boss) fließen in die Schuld statt in die Stufe, bis sie 0 ist. Auf der Höchststufe gilt das auch für den Überlauf (Klassenpunkte).
4. Die Schuld ist eine feste Zahl: Sie bleibt beim Stufenaufstieg gleich und überlebt Ausloggen und Serverwechsel (Profilfeld, Profilversion erhöhen). Sie ist nie negativ, es gibt nie Stufenverlust, nie Verlust von Gold oder Gegenständen.
5. Der Tod in der Boss-Arena zählt wie jeder andere Tod der Ebene; die Figur erscheint am Rückkehrpunkt vor der Arena und darf wieder hinein (`stats.md`).
6. Zeigen: Die Oberfläche nennt die Schuld (zum Beispiel „Schuld 385 EP“) neben der Erfahrungsleiste, solange sie größer als 0 ist, und meldet beim Tod die Höhe. Texte kommen aus der Lokalisierungstabelle.

Wirkung (Simulation `forest_balance.py`, Soll-Erfahrung je Minute `28 × L^1,1`; der Spieler verliert Erfahrung in Höhe der Schuld, also diese Spielzeit):

| Stufe | XP bis nächste | Schuld je Tod | Obergrenze | Verlust je Tod (min) | Verlust bei Obergrenze (min) |
|---|---|---|---|---|---|
| 11 | 7 690 | 385 | 1 154 | 1,0 | 2,9 |
| 15 | 14 750 | 738 | 2 213 | 1,3 | 4,0 |
| 20 | 26 990 | 1 350 | 4 049 | 1,8 | 5,4 |
| 30 | 63 230 | 3 162 | 9 485 | 2,7 | 8,0 |
| 50 | 184 840 | 9 242 | 27 726 | 4,5 | 13,4 |
| 70 | 374 690 | 18 735 | 56 204 | 6,3 | 18,8 |
| 99 | 775 900 | 38 795 | 116 385 | 8,8 | 26,5 |

Ein Tod kostet also etwa 0,09 Minuten je Stufe (1 Minute auf Stufe 11, knapp 9 Minuten auf Stufe 99); das Prüfskript verlangt höchstens 10 Minuten je Tod und 30 Minuten an der Obergrenze. Die Tilgung dauert doppelt so lang wie der Verlust, weil nur die Hälfte der Erfahrung einfließt; der Spieler verliert dabei nichts darüber hinaus.

### Regeneration des Spielers (neu, korrigiert)
- Die Standard-Heilung von Roblox (1 % der max. LP je Sekunde, immer) wird **abgeschaltet**. Sie würde im Bosskampf rund das Fünffache der LP heilen (8 Minuten × 1 %/s) und jeden Gegner zahm machen.
- Ersatz (`combat.json` → `regen`): Im Kampf keine Regeneration; nach 5 s ohne Kampf 2 % der max. LP je Sekunde (volle Erholung in rund 50 s). „Im Kampf“ ist, wer in den letzten 5 s Schaden verursacht, Schaden erlitten oder einen Skill eingesetzt hat (gilt auch für die Mana-Regeneration, `skillCast.json` → `combatTriggers`).
- Heilung im Kampf kommt aus Heiltrank (35 % der max. LP, 30 s Abklingzeit, `consumables.json`) und Heilskills.

### Ressourcen im Kampf (T-0040, D-0026)
- Nahkampf-Skills verbrauchen **Wut**, Fernkampf-Skills **Energie**, Magie **Mana**. Ausdauer entfällt. Werte, Formeln und Simulation: `skills.md` (Abschnitt Ressourcen), `skillCast.json` → `resources`.
- Wut wächst durch **Treffen** (Basisangriff +4, Skill +2 je Einsatz) und **Getroffenwerden** (`3 + 40 × Schaden/max. LP`, höchstens +12), nur durch direkte Treffer, und verfällt außerhalb des Kampfes (−6 je Sekunde nach 5 s ohne `combatTriggers`). Start 0. Der Kampfdienst meldet dem Skill-Dienst jeden direkten Treffer (Täter, Opfer, Schaden) – Gegner-Schaden gegen Spieler und Spieler-Schaden gegen Gegner.
- Energie regeneriert 20 je Sekunde nach 0,5 s ohne Verbrauch, auch im Kampf.
- Rang-XP der Skills (Gegnerfaktor, Gegner-Budget, Gegenwehr) berechnet derselbe Dienst; ein Gegner im KI-Zustand `idle` oder `return` gibt keine Rang-XP (`skills.md`, Abschnitt Rang durch Nutzung).

### Erfahrung (korrigiert)
- Der flache Wert 10 XP je Kill aus T-0018 passt nicht zur Level-Kurve (Stufe 10 nach 17 min, Stufe 99 nie sinnvoll). Neu: `XP(Kill) = baseXp × Stufe_Gegner^1,1 × xpFactor des Gegners`, Elite × 3, danach × Stufenunterschied-Faktor (`stats.md` Regel 6) und × Starterfaktor (`progression.json` → `starterBonus`, läuft aus: 1,5 auf Ebene 1, linear sinkend auf 1,0 ab Ebene 10; Annahme: gilt für Kills, bis es Aufgaben gibt), gerundet auf ganze Zahlen (mindestens 1).
- Herleitung: Soll-Erfahrung je Minute `28 × L^1,1` (`progression.json`). Davon kommen 75 % aus Kills (Rest Aufgaben, Boss, Entdeckung) bei 6 Kills je Minute: `baseXp = 0,75 × 28 / 6 = 3,5`. Der Exponent 1,1 ist derselbe wie in der Soll-Kurve, deshalb bleibt die Zeit je Stufe über alle Stufen proportional zu `1,8 × L` Minuten.

**Starterbonus (D-0021, T-0035):** `starterBonus` in `progression.json` hat drei Werte: `untilLayer` 1 (volle Wirkung bis einschließlich dieser Ebene), `xpBonus` 0,5 und `fadeEndLayer` 10. Formel für die Ebene `n`:

- `n <= untilLayer`: Starterfaktor = 1 + `xpBonus` = 1,5
- `untilLayer < n < fadeEndLayer`: Starterfaktor = 1 + `xpBonus` × (`fadeEndLayer` − n) / (`fadeEndLayer` − `untilLayer`), also +5,6 Prozentpunkte weniger je Ebene
- `n >= fadeEndLayer`: Starterfaktor = 1,0

Alt war ein Sprung (1,5 bis Ebene 5, ab Ebene 6 sofort 1,0). Die Simulation (`forest_balance.py`, gleichstufige Gegner, Ebene = Stufe, 6 Kills je Minute) ergibt:

| Stufe | Starterfaktor | XP bis nächste | XP je Kill (normal) | Kills | Minuten je Stufe (vorher) | Minuten je Stufe (neu) | Minuten gesamt (neu) |
|---|---|---|---|---|---|---|---|
| 1 | 1,50 | 50 | 5 | 10 | 1,7 | 1,7 | 1,7 |
| 2 | 1,44 | 210 | 11 | 19 | 3,2 | 3,2 | 4,8 |
| 3 | 1,39 | 500 | 16 | 31 | 4,6 | 5,2 | 10,1 |
| 4 | 1,33 | 920 | 21 | 44 | 6,4 | 7,3 | 17,4 |
| 5 | 1,28 | 1 470 | 26 | 57 | 7,9 | 9,4 | 26,8 |
| 6 | 1,22 | 2 150 | 31 | 69 | 14,3 | 11,6 | 38,3 |
| 7 | 1,17 | 2 980 | 35 | 85 | 16,6 | 14,2 | 52,5 |
| 8 | 1,11 | 3 940 | 38 | 104 | 19,3 | 17,3 | 69,8 |
| 9 | 1,06 | 5 050 | 41 | 123 | 21,6 | 20,5 | 90,3 |
| 10 | 1,00 | 6 290 | 44 | 143 | 23,8 | 23,8 | 114,2 |
| 11 | 1,00 | 7 690 | 49 | 157 | 26,2 | 26,2 | 140,3 |
| 12 | 1,00 | 9 230 | 54 | 171 | 28,5 | 28,5 | 168,8 |

„Minuten gesamt“ ist die Zeit bis zum Ende der Stufe in der Zeile. Stufe 5 wird nach 17 Minuten erreicht (vorher 16, Ziel rund 15 bis 18), Stufe 10 nach 1,5 Stunden (vorher 1,6, Ziel unter 2). Der größte Schritt der Zeit je Stufe ist +3,3 Minuten (Stufe 8 auf 9); vorher gab es +6,4 Minuten bei Stufe 5 auf 6. Das Prüfskript verlangt, dass die Zeit je Stufe von Stufe zu Stufe wächst und jeder Schritt höchstens 4 Minuten beträgt (`MAX_STEP_MINUTES`). Der Bonus hängt an der **Ebene** (nicht an der Stufe der Figur): Wer als Stufe-1-Figur in einer höheren Ebene kämpft, bekommt den Faktor dieser Ebene; die Simulation nimmt Ebene = Stufe an.

## Wald-Gegner (Zusammenfassung)
Die vollständigen Werte stehen in `forestMonsters.json` (Tabelle mit berechneten Zahlen: `design/world/bestiary.md`, Abschnitt „Werte der Wald-Gegner“). Die Stufe eines Gegners ist die Nummer der Ebene, begrenzt auf `levelMin`..`levelMax`. Ergebnis der Simulation (Krieger und Magier mit den Builds aus `stats.md`, Basisangriff, **Spielerrüstung 0**, Gruppe mittlerer Größe, kein Heiltrank):
- Treffer bis ein Gegner fällt (Krieger): 3 bis 5 für Normalgegner, 7 bis 8 für den Rindenwächter (Tank), 13 für den Hornkeiler (Elite).
- LP-Verlust je Gruppe: Krieger 11 bis 40 %, Magier 5 bis 39 % (ungünstigster Wert über den Stufenbereich); Elite 46 %.
- Rudel Grauwolf (2 bis 3) und Rudel Dornenhase sind die gefährlichsten Normalgruppen (rund 40 % beziehungsweise 32 % für den Krieger); mit Rüstung (Krieger 6 + 6 × Stufe, rund 22 bis 28 % Schutz) sinkt der Verlust um rund ein Viertel.

## Eingaben
Unverändert aus T-0018/T-0019: Linksklick, RT, Touch-Knopf rechts unten; Skills Tasten 1 bis 6, Gamepad X, Y, RB (LB halten für 4 bis 6), Touch über die Leiste der UI. Neu für die Wald-Gegner: Bodenmarkierungen (Kreis, Linie) und Ausholbewegungen müssen auf allen drei Geräten gleich gut lesbar sein; keine Fähigkeit verlangt Reaktionszeit unter der Vorwarnung.

## Server / Client
- **Server entscheidet:** Aggro-Tabelle, Gruppen, Fähigkeiten und deren Treffer nach der Vorwarnung, Schaden, Regeneration, Erfahrung, Respawn, Stufe der Gegner aus der Ebene.
- **Client zeigt:** Bodenmarkierungen und Vorwarnung (Server sendet Art, Ort, Radius, Dauer über `CombatFeedback`), Schadenszahlen, Lebensbalken. Der Client sendet weiterhin nur Absichten.

## Bestätigung der Platzhalter aus T-0018
| Annahme | Ergebnis | Begründung / Änderung |
|---|---|---|
| Reichweite je Hauptattribut (8 / 36 / 36 / 28 / 16) | **bestätigt** | siehe Tabelle Basisangriff |
| Abklingzeit 0,6 s, Toleranz 0,1 s, Reichweitentoleranz 4 Studs | **bestätigt** | Taktgefühl; DPS-Folgen sind in der Boss-Kalibrierung berücksichtigt (`boss-knorrmahd.md`) |
| Waffe = Stufe der Figur, Spielerrüstung 0 | **bestätigt** (Platzhalter) | gilt bis zum Ausrüstungssystem; ungünstigster Fall für die Simulation |
| Streiftreffer 30 %, nie Krit; Rundung auf ganze Zahlen | **bestätigt** | `stats.md` |
| Monster: Präzision/Ausweichen mit GES 10, keine Krits, Rüstung 0 | **bestätigt** als Standard | Rüstung je Gegner über `armor` (Rindenwächter 6 + 6 × Stufe) |
| Aggro 20, Angriffsreichweite 6, Leine 90 (T-0062), Schlagabstand 1,5 s, Tempo 12 | **bestätigt** als Standard | Abweichungen je Gegner; Leine ≥ Aggro und Angriffsreichweite geprüft |
| Respawn 6 s | **geändert für den Wald** | 6 s nur für die vier Test-Gegner; Wald 25 bis 60 s, Elite 120 s, Gruppen erst wenn alle tot |
| Grund-XP 10 flach, Elite × 3 | **korrigiert** | `baseXp` 3,5 mit Stufenexponent 1,1 (siehe Abschnitt Erfahrung), Elite × 3 bleibt |
| Lebenspunkte = `Humanoid.MaxHealth`, Roblox-Standardheilung läuft weiter | **korrigiert** | Standardheilung aus, eigene Regeneration (Abschnitt oben) |
| Tod: Standard-Respawn ohne Abzug, Hook `PlayerDied` | **bestätigt für die Ebenen 1 bis 10, ab Ebene 11 ersetzt** | Todesregeln siehe Abschnitt „Tod“ (D-0021) |
| Gegnerfeuer: zuletzt Treffender oder nächster Spieler | **ersetzt** | Aggro-Tabelle (Abschnitt oben) |
| Touch-Knopf ohne Symbol, feste Tasten | offen | UI-Aufgabe; Einstellungen später |

Bestätigung der Annahmen aus D-0017 (Skills): `skills.md`, Abschnitt „Bestätigte Annahmen (T-0023)“.

## Zustände
Siehe `MonsterAI` (Gegner) und `skills.md` (Skills). Neu: Spieler `imKampf` (5 s nach Schaden verursacht, erlitten oder Skill) steuert Regeneration von LP und Mana.

## Randfälle
- Spieler stirbt im Kampf: Gegner setzen Aggro-Tabelle für diesen Spieler zurück, kehren bei leerer Tabelle nach `leashDistance` heim. Regeneration beginnt nach dem Respawn mit vollen LP; Strafe nur nach „Tod“ (ab Ebene 11).
- Spieler stirbt mehrfach kurz hintereinander (zum Beispiel Rudel plus Wiedereintritt): jeder Tod zählt, die Obergrenze der Schuld verhindert eine Spirale.
- Spieler stirbt, während der Server schließt oder der Spieler geht: Die Schuld wird mit dem Profil gespeichert; geht das Speichern schief, gilt der letzte gespeicherte Stand (kein Doppelabzug, kein Verlust).
- Ebenenwechsel mit Schuld: Wer in Ebene 1 bis 10 zurückkehrt, behält die Schuld, sammelt aber weiter mit `repayShare`.
- Spieler verlässt den Server: Eintrag in der Aggro-Tabelle wird gelöscht.
- Gruppe wird gezogen und der Spieler flieht: Leine gilt für jedes Mitglied einzeln; wer heimkehrt, heilt voll und löst keine Gruppenaggro aus.
- Spott auf einen Gegner ohne Tabelle (noch keine Aggro): Spotter wird sofort Ziel.
- Mehrere Spieler wirken Heilung: nur Heilung auf Verbündete erzeugt Bedrohung (0,5), Selbstheilung keine.
- Tag und Nacht: Nachtkauz „nachts doppelt aktiv“ (`nightActivity`) wirkt erst, wenn es einen Tag-Nacht-Wechsel gibt; bis dahin gilt der Tageswert.
- Gegner ohne Weg zum Ziel (Wand, Wasser, zu hoch): kehrt nach 5 s heim (T-0062, Abschnitt „Bewegung und Anzeige“).

## Feedback
Schadenszahlen wie T-0018 (weiß, grau klein bei Streiftreffer, gelb mit „!“ bei Krit, rot bei erlittenem Schaden). Vorwarnungen: roter Kreis oder Linie am Boden mit sich füllendem Rand plus kurzer Ton; Unterbrechen: „Unterbrochen!“ über dem Gegner; Regeneration: leises Leuchten an der Figur. Gruppenmitglieder: gleiches Namensschild mit kleiner Gruppen-Markierung.

## Entschiedene Fragen (D-0021)
1. **Todesregeln: entschieden.** Ebenen 1 bis 10 ohne Strafe, Wiedererscheinen am Rückkehrpunkt; ab Ebene 11 Erfahrungsschuld von 5 % der Stufen-Erfahrung je Tod, die durch Spielen abgearbeitet wird, nie Stufenverlust (Abschnitt „Tod“). Umsetzung: gameplay-programmer (T-0027).
2. **Starterbonus: entschieden.** Weiches Auslaufen von 1,5 auf Ebene 1 bis 1,0 ab Ebene 10 statt Sprung bei Stufe 5 auf 6 (Abschnitt „Erfahrung“, `progression.json`).
3. **Globale Boss-Kalibrierung: entschieden, vertagt.** Die Grundformel der Themen-Bosse 2 bis 10 wird erst nach dem ersten Wald-Playtest angepasst; bis dahin gleicht nur Knorrmahds `hpFactor` die rund 2,4-fache Spielerleistung aus (`boss-knorrmahd.md`). Offen bleibt nur die Anpassung nach dem Playtest (Aufgabe des game-designers, Eingang: Playtest-Zeiten).

## Offene Fragen an den Menschen
Keine zu Kampf-Kern, Erfahrung und Tod.

## Akzeptanzkriterien
- [ ] `combat.json`, `forestMonsters.json`, `bosses.json` (profiles), `cartography.json` sind gültig und bestehen `tools/balance/check_balance_data.py`
- [ ] Alle 10 Wald-Gegner stimmen in Rolle, Stufenbereich und Elite-Kennzeichen mit `bestiary.md` überein (Prüfskript)
- [ ] Gleichstufiges Normal-Monster fällt nach 3 bis 5 Treffern des Krieger-Builds (Ausnahme Tank und Elite, Simulation)
- [ ] Erfahrung je Kill folgt `baseXp × Stufe^1,1 × Starterfaktor`; Stufe 5 nach 10 bis 20 Minuten, Stufe 10 unter 2 Stunden (Simulation)
- [ ] Starterfaktor: 1,5 auf Ebene 1, linear fallend, 1,0 ab Ebene 10; Zeit je Stufe wächst von Stufe zu Stufe um höchstens 4 Minuten, kein Sprung (Simulation, Studio-Test `Progression.starterFactor`)
- [ ] Tod in Ebene 1 bis 10: keine Änderung an Stufe, Erfahrung, Gold, Gegenständen; Tod ab Ebene 11: Schuld +5 % (gedeckelt 15 %), 50 % der verdienten Erfahrung tilgen sie, nie Stufenverlust, Schuld bleibt nach Neuanmeldung (Studio-Test mit Fake-Profil)
- [ ] Keine Fähigkeit hat weniger als 0,6 s Vorwarnung; Bosse nicht unter 1,0 s (Prüfskript)
- [ ] Standard-Heilung von Roblox ist aus; im Kampf keine LP-Regeneration, nach 5 s ohne Kampf 2 % je Sekunde (Studio-Test mit Fake-Zeit)
- [ ] Studio-Playtest: Rudel Grauwolf und Dornenhase auf Stufe 2 mit einer Figur ohne Rüstung nicht tödlich; Elite Hornkeiler zu zweit gut machbar

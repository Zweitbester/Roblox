# System: Kampf-Kern und Gegner-Verhalten (Wälder)

> Ticket T-0023 · Stand 2026-12-19 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: `stats.md` (Formeln, Gegner-Referenz, Level-Kurve), `skills.md` (Skills, Server prüft), D-0017, Übergaben T-0018 und T-0019
> Werte: `data/balance/combat.json`, `skillCast.json`, `forestMonsters.json`, `bosses.json` (Boss: `boss-knorrmahd.md`)
> Simulation: `tools/balance/forest_balance.py` (Erfahrung, Gegner, Boss), `tools/balance/check_balance_data.py` (Konsistenz, ruft die Simulationen auf)

## Ziel / Spielgefühl
- Der Basisangriff fühlt sich sofort und knackig an (Zahl in unter 0,2 s), Skills sind deutlich stärker, aber Ressource und Abklingzeit zwingen zu Entscheidungen.
- Ein gleichstufiges Normal-Monster fällt nach 3 bis 5 Treffern (`stats.md`). Der Wald ist der Einstieg: ein einzelner Gegner oder ein kleines Rudel kostet einen Anfänger ohne Rüstung höchstens rund 40 % der Lebenspunkte, nie mehr als die Hälfte (Elite).
- Gegner sind lesbar: jede Besonderheit (Sprung, Ansturm, Wurzeln, Sturzflug) hat eine Vorwarnung von mindestens 0,6 s, Boss-Angriffe von mindestens 1,0 s.
- Stufe 5 nach rund 15 Minuten, Stufe 10 nach unter 2 Stunden (`stats.md`).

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
- **Standardwerte (bestätigt):** Aggro-Radius 20, Angriffsreichweite 6 (Nahkampf), Leine 45 (verlässt der Gegner 45 Studs vom Heimatpunkt, kehrt er um, heilt voll und setzt die Aggro-Tabelle zurück), Schlagabstand 1,5 s, Tempo 12 (Spieler 16: man kann vor Normalgegnern weglaufen; Grauwolf 16 und Nachtkauz 18 nicht). Abweichungen je Gegner in `forestMonsters.json`.
- **Gruppen:** Gegner einer Gruppe erscheinen zusammen am selben Spawn (`group`) und teilen die Aggro im `socialAggroRadius`. Die Gruppe erscheint erst wieder, wenn alle Mitglieder tot sind, nach `respawnSeconds`.
- **Aggro-Tabelle (neu, `combat.json` → `threat`):** Bedrohung = verursachter Schaden + 0,5 × geheilter Schaden an Verbündeten; Spott setzt den Spotter auf die höchste Bedrohung; ein anderer Spieler wird erst Ziel, wenn er 130 % der Bedrohung des aktuellen Ziels hat; Zurücksetzen bei Leine und Tod. Ersetzt die Annahme „Ziel = zuletzt Treffender oder nächster“ aus T-0018.
- **Unterbrechen:** Fähigkeiten mit `castSeconds` (Sporling Heilen, Baumhexe Heilfluch, Rindenwächter Rindenschild) sind unterbrechbar, zum Beispiel mit Fußtritt. Unterbrochen: Wirkung entfällt, die Fähigkeit ist `interruptLockSeconds` (3 s) gesperrt, danach läuft die Abklingzeit normal. Elite und Bosse sind nicht unterbrechbar.
- **Vorwarnung:** Jede Fähigkeit mit `telegraphSeconds` zeigt sichtbar (Bodenmarkierung, Ausholbewegung oder Leuchten) und hörbar (kurzer Ton) 0,6 s oder länger vor der Wirkung an; der Server prüft den Treffer nach Ablauf der Vorwarnung.
- **Elite** (`stats.md`): LP × 3, Schaden × 1,5, halbe Dauer bei Kontrolleffekten, 3 × XP, Respawn 120 s.
- **Heimkehr:** Ein Gegner auf dem Rückweg (`return`) greift nicht an und heilt voll, sobald er zuhause ankommt. Wird er unterwegs angegriffen, gilt das als Provokation (`MonsterAI`) und die Aggro beginnt neu. Fernkämpfer können ihn also nicht gefahrlos „leeren“.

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

### Regeneration des Spielers (neu, korrigiert)
- Die Standard-Heilung von Roblox (1 % der max. LP je Sekunde, immer) wird **abgeschaltet**. Sie würde im Bosskampf rund das Fünffache der LP heilen (8 Minuten × 1 %/s) und jeden Gegner zahm machen.
- Ersatz (`combat.json` → `regen`): Im Kampf keine Regeneration; nach 5 s ohne Kampf 2 % der max. LP je Sekunde (volle Erholung in rund 50 s). „Im Kampf“ ist, wer in den letzten 5 s Schaden verursacht, Schaden erlitten oder einen Skill eingesetzt hat (gilt auch für die Mana-Regeneration, `skillCast.json` → `combatTriggers`).
- Heilung im Kampf kommt aus Heiltrank (35 % der max. LP, 30 s Abklingzeit, `consumables.json`) und Heilskills.

### Erfahrung (korrigiert)
- Der flache Wert 10 XP je Kill aus T-0018 passt nicht zur Level-Kurve (Stufe 10 nach 17 min, Stufe 99 nie sinnvoll). Neu: `XP(Kill) = baseXp × Stufe_Gegner^1,1 × xpFactor des Gegners`, Elite × 3, danach × Stufenunterschied-Faktor (`stats.md` Regel 6) und × Starterbonus 1,5 bis Ebene 5 (`progression.json` → `starterBonus`; Annahme: gilt für Kills, bis es Aufgaben gibt), gerundet auf ganze Zahlen (mindestens 1).
- Herleitung: Soll-Erfahrung je Minute `28 × L^1,1` (`progression.json`). Davon kommen 75 % aus Kills (Rest Aufgaben, Boss, Entdeckung) bei 6 Kills je Minute: `baseXp = 0,75 × 28 / 6 = 3,5`. Der Exponent 1,1 ist derselbe wie in der Soll-Kurve, deshalb bleibt die Zeit je Stufe über alle Stufen proportional zu `1,8 × L` Minuten.

| Stufe | XP bis nächste | XP je Kill (normal) | Kills | Minuten je Stufe | Minuten gesamt |
|---|---|---|---|---|---|
| 1 | 50 | 5 | 10 | 1,7 | 1,7 |
| 2 | 210 | 11 | 19 | 3,2 | 4,8 |
| 3 | 500 | 18 | 28 | 4,6 | 9,5 |
| 4 | 920 | 24 | 38 | 6,4 | 15,9 |
| 5 | 1 470 | 31 | 47 | 7,9 | 23,8 |
| 6 | 2 150 | 25 | 86 | 14,3 | 38,1 |
| 7 | 2 980 | 30 | 99 | 16,6 | 54,7 |
| 8 | 3 940 | 34 | 116 | 19,3 | 74,0 |
| 9 | 5 050 | 39 | 129 | 21,6 | 95,6 |

Stufe 5 nach 16 Minuten (Ziel rund 15), Stufe 10 nach 1,6 Stunden (Ziel unter 2). Auffällig: Mit dem Ende des Starterbonus (Stufe 6) fällt die XP je Kill von 31 auf 25 und die Zeit je Stufe springt von 7,9 auf 14,3 Minuten. Das ist die Folge der Spec („+50 % bis Ebene 5“); ein sanftes Auslaufen (zum Beispiel 1,5 → 1,25 → 1,0 über die Stufen 4 bis 6) wäre angenehmer und ist ein Vorschlag an den Menschen (offene Frage 2).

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
| Aggro 20, Angriffsreichweite 6, Leine 45, Schlagabstand 1,5 s, Tempo 12 | **bestätigt** als Standard | Abweichungen je Gegner; Leine ≥ Aggro und Angriffsreichweite geprüft |
| Respawn 6 s | **geändert für den Wald** | 6 s nur für die vier Test-Gegner; Wald 25 bis 60 s, Elite 120 s, Gruppen erst wenn alle tot |
| Grund-XP 10 flach, Elite × 3 | **korrigiert** | `baseXp` 3,5 mit Stufenexponent 1,1 (siehe Abschnitt Erfahrung), Elite × 3 bleibt |
| Lebenspunkte = `Humanoid.MaxHealth`, Roblox-Standardheilung läuft weiter | **korrigiert** | Standardheilung aus, eigene Regeneration (Abschnitt oben) |
| Tod: Standard-Respawn ohne Abzug, Hook `PlayerDied` | **bestätigt für die Wälder** | Todesregeln insgesamt offen (offene Frage 1) |
| Gegnerfeuer: zuletzt Treffender oder nächster Spieler | **ersetzt** | Aggro-Tabelle (Abschnitt oben) |
| Touch-Knopf ohne Symbol, feste Tasten | offen | UI-Aufgabe; Einstellungen später |

Bestätigung der Annahmen aus D-0017 (Skills): `skills.md`, Abschnitt „Bestätigte Annahmen (T-0023)“.

## Zustände
Siehe `MonsterAI` (Gegner) und `skills.md` (Skills). Neu: Spieler `imKampf` (5 s nach Schaden verursacht, erlitten oder Skill) steuert Regeneration von LP und Mana.

## Randfälle
- Spieler stirbt im Kampf: Gegner setzen Aggro-Tabelle für diesen Spieler zurück, kehren bei leerer Tabelle nach `leashDistance` heim. Regeneration beginnt nach dem Respawn mit vollen LP (Standard-Respawn).
- Spieler verlässt den Server: Eintrag in der Aggro-Tabelle wird gelöscht.
- Gruppe wird gezogen und der Spieler flieht: Leine gilt für jedes Mitglied einzeln; wer heimkehrt, heilt voll und löst keine Gruppenaggro aus.
- Spott auf einen Gegner ohne Tabelle (noch keine Aggro): Spotter wird sofort Ziel.
- Mehrere Spieler wirken Heilung: nur Heilung auf Verbündete erzeugt Bedrohung (0,5), Selbstheilung keine.
- Tag und Nacht: Nachtkauz „nachts doppelt aktiv“ (`nightActivity`) wirkt erst, wenn es einen Tag-Nacht-Wechsel gibt; bis dahin gilt der Tageswert.
- Gegner ohne Weg zum Ziel (Wand, Wasser): kehrt nach 5 s heim wie bei der Leine (Annahme, Details Level-Pipeline).

## Feedback
Schadenszahlen wie T-0018 (weiß, grau klein bei Streiftreffer, gelb mit „!“ bei Krit, rot bei erlittenem Schaden). Vorwarnungen: roter Kreis oder Linie am Boden mit sich füllendem Rand plus kurzer Ton; Unterbrechen: „Unterbrochen!“ über dem Gegner; Regeneration: leises Leuchten an der Figur. Gruppenmitglieder: gleiches Namensschild mit kleiner Gruppen-Markierung.

## Offene Fragen an den Menschen
1. **Todesregeln:** Es gibt keine Spec für Strafen beim Tod (Gold, Erfahrung, Haltbarkeit). Vorschlag für die Wälder: keine Strafe, Wiedererscheinen am Rückkehrpunkt der Ebene. Für höhere Ebenen eine milde Strafe (zum Beispiel 5 % der Stufen-Erfahrung als Schuld, die man abarbeitet). Entscheidung vor Phase 3.
2. **Starterbonus:** weiches Auslaufen statt Sprung bei Stufe 5 auf 6 (siehe Erfahrung)? Betrifft nur `progression.json`.
3. **Globale Boss-Kalibrierung:** Die Simulation zeigt, dass ein Charakter mit Skills rund das 2,4-Fache der in `stats.md` angenommenen Leistung (1 Treffer/s) erbringt (`boss-knorrmahd.md`). Für Knorrmahd gleicht `hpFactor` das aus; ob die Grundformel für alle Themen-Bosse angehoben wird, sollte nach dem ersten Playtest entschieden werden.

## Akzeptanzkriterien
- [ ] `combat.json`, `forestMonsters.json`, `bosses.json` (profiles), `cartography.json` sind gültig und bestehen `tools/balance/check_balance_data.py`
- [ ] Alle 10 Wald-Gegner stimmen in Rolle, Stufenbereich und Elite-Kennzeichen mit `bestiary.md` überein (Prüfskript)
- [ ] Gleichstufiges Normal-Monster fällt nach 3 bis 5 Treffern des Krieger-Builds (Ausnahme Tank und Elite, Simulation)
- [ ] Erfahrung je Kill folgt `baseXp × Stufe^1,1`; Stufe 5 nach 10 bis 20 Minuten, Stufe 10 unter 2 Stunden (Simulation)
- [ ] Keine Fähigkeit hat weniger als 0,6 s Vorwarnung; Bosse nicht unter 1,0 s (Prüfskript)
- [ ] Standard-Heilung von Roblox ist aus; im Kampf keine LP-Regeneration, nach 5 s ohne Kampf 2 % je Sekunde (Studio-Test mit Fake-Zeit)
- [ ] Studio-Playtest: Rudel Grauwolf und Dornenhase auf Stufe 2 mit einer Figur ohne Rüstung nicht tödlich; Elite Hornkeiler zu zweit gut machbar

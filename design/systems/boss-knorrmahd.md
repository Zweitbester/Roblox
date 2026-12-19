# System: Themen-Boss Urahn Knorrmahd (Ebene 10, Wälder)

> Ticket T-0023 · Stand 2026-12-19 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: `stats.md` (Abschnitt Bosse, Themen-Tor), `bestiary.md` (Eintrag „Boss Urahn Knorrmahd“), D-0008, D-0009, `combat.md`
> Werte: `data/balance/bosses.json` → `scaling` (gilt für alle Bosse) und `profiles.knorrmahd` (nur dieser Boss); Adds: `forestMonsters.json` (Wurzelkriecher)
> Simulation: `tools/balance/forest_balance.py` (Abschnitt Boss), `tools/balance/boss_scaling.py` (Grundformeln)

## Ziel / Spielgefühl
- Erster Gatekeeper des Spiels: Wer Stufe 10 erreicht hat, soll zum ersten Mal erleben, dass man **einem Angriff ausweichen muss**. Alles Gefährliche kündigt sich an (Bodenmarkierung, Ausholen), nichts tötet aus dem Nichts.
- Allein ist er hart, aber schaffbar (Ziel: 8 Minuten, geübter Spieler); zu viert 5 Minuten, ein Raid (20) knapp 3 Minuten, wie die Tabelle in `stats.md`.
- Drei Phasen mit einer klaren Geschichte: **Erwachen** (der Alte schlägt und ruft Wurzeln), **Brut** (er gebärt Sprösslinge, die man erst entfernen muss), **Zorn** (schneller, mehr Wurzeln). Pillar „Zusammen spielen“: Mit mehr Spielern gibt es mehr Wurzeln und Adds, aber auch Platz für Aufgabenteilung (Tank, Add-Jäger, Ausweicher).

## Regeln

### Werte und Skalierung (gilt wie in `stats.md`, D-0008/D-0009)
| Wert | Formel / Festlegung |
|---|---|
| Stufe | 10 (Ebene 10) |
| LP | `210 × (n / 4)^0,66 × ML(10) × hpFactor`, `ML(10) = 140`, **hpFactor 2,0** |
| Schaden je Treffer | `MS(10) × (2,0 + 0,05 × max(0, n − 4)) × Phasenfaktor × Faktor der Fähigkeit`, `MS(10) = 32` |
| Angriffstakt | Einzelhieb alle 2,5 s auf das Ziel mit Aggro; jeder 3. Takt ein Flächenangriff (Phase 3: jeder 2.) |
| Beschwörungen je Welle | `1 + floor(n / 3)`, höchstens 10 gleichzeitig |
| Bodenmarkierungen je Wurzelruf | `1 + floor(n / 2)`, in Phase 3 eine mehr |
| Kontrolle | immun gegen Festhalten und Betäuben, Verlangsamung halbiert; nicht unterbrechbar |
| Wut | ab 15 min +10 % Schaden je weitere Minute (`bosses.json` → `scaling`) |
| Teilnahme, Siegel, Raid 20, Neuskalierung, Belohnungen, Tor, Respawn 8 h | unverändert nach `stats.md` und `bosses.json`; Belohnung nach `n_max` |

**Warum `hpFactor` 2,0:** Die Grundformel geht von 1 Treffer je Sekunde aus (`stats.md`). Die Simulation (`forest_balance.py`) rechnet einen Stufe-10-Charakter mit Basisangriff (0,6 s) plus drei bis vier Skills nach Ressourcengrenzen: Krieger 79 Schaden/s, Magier 68 Schaden/s, gegen 34 Schaden/s in der Annahme, also das 2,4-Fache. Ohne Korrektur fiele Knorrmahd solo nach rund 3,8 statt nach 8 Minuten. `hpFactor` bringt die Zielzeiten zurück (Tabelle unten). Er gilt nur für diesen Boss; ob die Grundformel für alle Bosse angehoben wird, entscheidet der Mensch nach dem Playtest (`combat.md`, offene Frage 3).

### Phasen
Die Phase wechselt bei den LP-Anteilen 66 % und 33 % (Anteil bleibt bei Neuskalierung gleich). Beim Wechsel ist der Boss **3 s unverwundbar** (er brüllt), laufende Bodenmarkierungen verschwinden, danach beginnt die neue Phase. So lässt sich eine Phase nicht per Burst überspringen.

| Phase | LP-Bereich | Schaden-Faktor | Fähigkeiten |
|---|---|---|---|
| 1 Erwachen | 100 bis 66 % | 0,9 | **Wurzelhieb** (Einzelhieb, 1,0 s Vorwarnung, Faktor 1,0, Reichweite 10); **Stampfer** (jeder 3. Takt, Kreis Radius 14 um den Boss, 1,5 s, Faktor 1,0); **Wurzelruf** (alle 12 s, Markierungen auf zufälligen Spielern, Radius 5, 1,5 s, Faktor 0,7, danach 3 s um 40 % verlangsamt) |
| 2 Brut | 66 bis 33 % | 1,0 | wie Phase 1 mit Wurzelruf alle 14 s; dazu **Brutwelle** alle 25 s (erste 3 s nach Phasenbeginn, 1,5 s Vorwarnung durch aufbrechenden Boden): Wurzelkriecher Stufe 9 ohne Tarnung; solange mindestens einer lebt, erleidet der Boss nur 70 % Schaden |
| 3 Zorn | 33 bis 0 % | 1,1 | Wurzelhieb; Stampfer **jeder 2. Takt**; Wurzelruf alle 9 s mit **einer Markierung mehr**; Brutwelle alle 20 s (wie Phase 2) |

- **Fairness** (`bosses.json` → `scaling.fairness`): Mindestens 70 % des Boss-Schadens kommen aus angekündigten Angriffen mit mindestens 1,0 s Vorwarnung; Simulation: 96 bis 99 % (nur die Treffer der Sprösslinge sind nicht angekündigt). Der größte Einzeltreffer (solo 70, Raid 99) liegt unter 50 % der LP eines Magiers der Stufe 10 (250): kein Ein-Treffer-Tod.
- **Aggro:** Der Wurzelhieb gilt dem Spieler mit der höchsten Bedrohung (Aggro-Tabelle, `combat.md`); Spott funktioniert. Stampfer und Wurzelruf sind ortsbezogen und ignorieren die Aggro.
- **Arena:** Mindestradius 40 Studs (`arena.minRadiusStuds`), ein Rückkehrpunkt direkt vor der Arena (`R`), Siegel 60 s nach Kampfbeginn, höchstens 20 Teilnehmer (`stats.md`).

### Werte der Simulation (Stufe 10, Uptime 70 %, Spieler-Rüstung wie `stats.md`)
| n | LP | Zielzeit Krieger | Zielzeit Magier | Mittel | Schaden Einzelhieb | Treffer bis Krieger fällt (mit Rüstung) | Treffer bis Magier fällt | Anteil angekündigter Schaden |
|---|---|---|---|---|---|---|---|---|
| 1 | 23 551 | 7,5 min | 8,8 min | 8,1 min | 64 | 8,0 | 4,5 | 96 % |
| 2 | 37 213 | 6,0 min | 7,0 min | 6,4 min | 64 | – | – | – |
| 4 | 58 800 | 4,7 min | 5,5 min | 5,1 min | 64 | 8,0 | 4,5 | 98 % |
| 8 | 92 909 | 3,8 min | 4,4 min | 4,1 min | 70 | – | – | – |
| 20 | 170 097 | 2,8 min | 3,2 min | 3,0 min | 90 | 5,7 | 3,2 | 99 % |

Solo muss ein Krieger mit schwerer Rüstung und einem Heiltrank alle 30 s rund **84 %** der möglichen Boss-Schäden vermeiden (`stats.md` nennt 79 bis 83 % bei Stufe 10 bis 50). Das ist „extrem schwer, aber möglich“ und liegt am oberen Rand der Vorgabe; fällt der Playtest härter aus, zuerst `profiles.knorrmahd.phases[*].abilities[wurzelruf].damageFactor` senken (nicht `hpFactor`).

## Zustände
Kampf (je Server): `bereit` → `Phase 1` → `Wechsel 1→2 (3 s)` → `Phase 2` → `Wechsel 2→3 (3 s)` → `Phase 3` → `Sieg` | `gescheitert` (alle gefallen, 30 s ohne Lebende, Boss heilt voll, Siegel öffnet). Boss-Zeitgeber je Fähigkeit (Abklingzeit, Takt) laufen nur im Zustand `Phase n`; beim Wechsel werden Abklingzeiten der neuen Phase neu gestartet (Brutwelle `firstAfterSeconds` 3 s).

## Eingaben
Keine eigenen. Ausweichen mit den normalen Bewegungstasten (Joystick, WASD, Stick). Die Bodenmarkierungen müssen auf dem Handy gut sichtbar sein (Kontrast, Rand, Füllung als Zeitanzeige) und der Ton muss die Warnung auch ohne Blick auf den Boden tragen.

## Server / Client
- **Server:** Phasen, Fähigkeiten, Takt, Zielwahl, Trefferprüfung nach Ablauf der Vorwarnung (Position des Spielers zu diesem Zeitpunkt), Skalierung nach `n`, Add-Beschwörung, Siegel, Sieg, Belohnung, Torzustand (Weltzustand, T-0027).
- **Client:** zeigt Bodenmarkierungen, Boss-Lebensbalken mit `n`, Phasenname, Hinweis „Der Wächter wird stärker“ bei Neuskalierung, Schadenszahlen. Sendet nichts Boss-Spezifisches.

## Randfälle
- Neuskalierung während einer Vorwarnung: laufende Angriffe behalten ihre Werte, die nächste Fähigkeit nutzt das neue `n`.
- Boss fällt durch einen Burst unter eine Phasengrenze: es gilt immer nur ein Wechsel auf einmal (66 % → Phase 2, danach 3 s unverwundbar; liegt er danach unter 33 %, folgt sofort der nächste Wechsel).
- Alle Adds sterben vor dem Ende der Vorwarnung der Brutwelle: die Welle erscheint trotzdem. Adds bleiben nach Phase 3 und nach Boss-Tod nicht bestehen (verschwinden beim Sieg).
- Alle Spieler sterben: Boss heilt auf 100 % und beginnt mit Phase 1; Adds verschwinden.
- Verbindung bricht ab: Spieler zählt 30 s weiter für `n` (`stats.md`).
- Spieler außerhalb der Arena: Wurzelruf und Stampfer treffen nur Spieler in der Arena; der Wurzelhieb kann Spieler im Rückkehrbereich nicht erreichen (Reichweite 10).
- Kontrolleffekte: Festhalten und Betäuben wirken nicht, Verlangsamung halbiert; zeigt „Immun“ über dem Boss.

## Feedback
- Phasenwechsel: Brüllen, Kamerawackeln kurz, Meldung mit Phasenname (`boss.knorrmahd.phase1` bis `phase3`), Boden verfärbt sich bei Phase 3.
- Wurzelruf: Kreis am Boden, der sich in 1,5 s füllt, Wurzeln brechen auf; Treffer: grüne Verlangsamung am Spieler, nicht nur Farbe (Wurzelsymbol).
- Brutwelle: Boden bricht an Rändern der Arena auf, Sprösslinge klettern heraus; solange sie leben, grauer Rindenschimmer am Boss und Hinweis „Rindenhaut“.
- Anspruch an Audio/Art: Jede angekündigte Fähigkeit hat einen eigenen, unterscheidbaren Ton.

## Offene Fragen an den Menschen
Keine zusätzlich zu `combat.md` (globale Boss-Kalibrierung, Todesregeln). Annahmen (Playtest): Spielerleistung der Simulation (Basisangriff plus drei bis vier Skills, 70 % Schadensanteil), Phasenschwellen 66/33 %, Rindenhaut 70 %, 3 s Unverwundbarkeit beim Wechsel.

## Akzeptanzkriterien
- [ ] LP für n = 1, 4 und 20 entsprechen der Formel mit `hpFactor` (Test); der LP-Anteil bleibt beim Wechsel von `n` gleich
- [ ] Phasenwechsel bei 66 % und 33 % mit 3 s Unverwundbarkeit; ein Wechsel je Zeitpunkt (Test mit Fake-Zeit)
- [ ] Jede Fähigkeit zeigt vor der Wirkung die Vorwarnung aus `bosses.json` (mindestens 1,0 s); Treffer zählt die Position nach Ablauf
- [ ] Brutwelle beschwört `1 + floor(n / 3)` Wurzelkriecher, Rindenhaut (70 %) gilt nur, solange mindestens einer lebt (Test)
- [ ] Wurzelruf erzeugt `1 + floor(n / 2)` Markierungen (Phase 3: eine mehr) (Test)
- [ ] Belohnung nach `n_max`, Sieg öffnet das Themen-Tor (`stats.md`); Respawn 8 h
- [ ] Playtest: Solo-Sieg eines geübten Testers der Stufe 10 in rund 8 Minuten möglich, Gruppe von 4 gewinnt im ersten oder zweiten Versuch; Zeiten und Ausweichquote notieren

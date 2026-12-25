# Ergebnis Playtest Wälder (Mensch, 2026-12-20)

Rückmeldung des Menschen, unverändert übernommen und zugeordnet:

| # | Rückmeldung | Art | Ticket |
|---|---|---|---|
| 1 | ESC sollte offene Fenster schließen | UI | T-0038 |
| 2 | Sammeln sollte erst prüfen, ob das Werkzeug da ist, nicht erst nach dem Abbauversuch | Gameplay | T-0039 |
| 3 | Gegner finden keinen Pfad, wenn man auf der Mauer steht (ausnutzbar); kann später angepasst werden | Bug, später | T-0042 |
| 4 | Inventar und Chat überlappen | UI | T-0038 |
| 5 | Skills leveln durch Verwendung, Skillpunkte schalten Skills frei (Gedächtnispunkte) | Design | D-0026, T-0040, T-0041 |
| 6 | Besondere Skill-Effekte abhängig von Statpunkten und Stufe; später | Design, später | T-0043 |
| 7 | Es soll eine EXP-Leiste geben | UI | T-0038 |
| 8 | Nahkampf nutzt Wut, Fernkampf nutzt Energie | Design | D-0026, T-0040, T-0041 |

Offen: Bestätigung, dass B-0001 bis B-0003 im Spiel behoben sind.

## Playtest vom 2026-12-23 (Stand 169d574)

| Befund des Menschen | Ursache | Ticket |
|---|---|---|
| Unterster Fächer der Tannen teilweise durchsichtig | offen, vermutlich Flächenausrichtung im Modell | T-0061 |
| Lebensleisten nur in kleinem Radius anzeigen | `BillboardGui` ohne `MaxDistance` | T-0062 |
| Hitbox der Bäume zu groß, Büsche ohne Hitbox | Baumfeld ist eine unsichtbare Wand über das ganze Feld (D-0035); Deko-Büsche haben nie Kollision | T-0060 |
| Wasser nicht klar erkennbar, Wände im Wasser durchsichtig | Glas-Material; Boden 1 Stud dick, Becken 3 Studs tief, dazwischen vermutlich offen | T-0060 |
| Gegner zu nah an den Spawnpunkt gebunden | `leashDistance` 45 | T-0062 |
| Gegner erklimmen keine Vorsprünge | `MoveTo` in gerader Linie, keine Wegsuche, kein Sprung | T-0062 |
| Über Büsche mit Hitbox auf Wände und über das Level | Block mit 2 Stufen (6 Studs) plus Sprung (7,2) übersteigt die Wand (12) | T-0060 |

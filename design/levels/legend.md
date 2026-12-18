# Legende der ASCII-Level

Gilt für alle Dateien in `data/levels/`. Eine Zeile = eine Rasterreihe, ein Zeichen = ein Feld (Größe `cellSize` aus `data/balance/world.json`). Zeilen dürfen unterschiedlich lang sein; fehlende Felder gelten als leer. Nur diese Zeichen sind erlaubt.

| Zeichen | Bedeutung |
|---|---|
| ` ` (Leerzeichen) | nichts |
| `.` | Boden |
| `#` | Boden mit Wand in voller Höhe (`wallHeight`) |
| `P` | Boden mit Spielerstart (`SpawnLocation`), genau einmal pro Level |
| `R` | Boden mit Rückkehrpunkt (Versetzungsziel und Wiedereinstieg nach dem Tod). Kein Spawn, kein Wegstein, kein Portal. Regeln unten. |
| `1`, `2`, `3` | Block, so viele Stufen (`stepHeight`) hoch wie die Ziffer |

## Regeln für `R` (Rückkehrpunkt)
- **Dorf-Ebene** (Ebenen x2 bis x9 mit Dorf, 25 Stück, `design/world/world-plan.md`): genau **ein** `R` am Eingang zur niedrigeren Ebene (n-1). Nicht im Dorf selbst (Dienste, Händler, Kontor), nicht im Hort-Bereich.
- **Boss-Ebene** (x0): genau **ein** `R` direkt vor der Boss-Arena, außerhalb der Arena.
- **Alle anderen Ebenen:** kein `R`.
- Hauptstadt-Ebenen (x1) haben kein `R`; sie haben Portal und Wegstein.
- Der Parser (`src/shared/LevelParser.luau`) kennt `R` noch nicht. Die Platzierungsregeln oben sind Designvorgabe; ihre Prüfung (Anzahl, Lage) ist derzeit Handarbeit beim Bau und im Test (Folge-Ticket für den systems-programmer).
- Eine Dorf-Ebene, deren `R` durch den Hort besetzt ist, nutzt laut `world-plan.md` den Ebenen-Ausgang nach n-1. Für den Ausgang gibt es noch kein Legendenzeichen (offener Punkt im Weltplan).

Startwerte: `cellSize` 8, `floorThickness` 1, `wallHeight` 12, `stepHeight` 3 Studs. Mit der Standard-Sprunghöhe von Roblox (etwa 7,2 Studs) ist jede Stufe erreichbar, drei Stufen (9 Studs) auf einmal nicht.

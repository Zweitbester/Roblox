# Legende der ASCII-Level

Gilt für alle Dateien in `data/levels/`. Eine Zeile = eine Rasterreihe, ein Zeichen = ein Feld (Größe `cellSize` aus `data/balance/world.json`). Zeilen dürfen unterschiedlich lang sein; fehlende Felder gelten als leer. Nur diese Zeichen sind erlaubt.

| Zeichen | Bedeutung |
|---|---|
| ` ` (Leerzeichen) | nichts |
| `.` | Boden |
| `#` | Boden mit Wand in voller Höhe (`wallHeight`) |
| `P` | Boden mit Spielerstart (`SpawnLocation`), genau einmal pro Level |
| `1`, `2`, `3` | Block, so viele Stufen (`stepHeight`) hoch wie die Ziffer |

Startwerte: `cellSize` 8, `floorThickness` 1, `wallHeight` 12, `stepHeight` 3 Studs. Mit der Standard-Sprunghöhe von Roblox (etwa 7,2 Studs) ist jede Stufe erreichbar, drei Stufen (9 Studs) auf einmal nicht.

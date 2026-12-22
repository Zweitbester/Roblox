# Übergabe – Testimport Dornenhase (D-0030)
- Agent: teamlead (Hauptsession)
- Datum: 2026-12-22
- Ergebnis: Modell hochgeladen und in Studio eingefügt; Animationen nicht importiert

## Asset-IDs
| Quelle | Typ | Asset-ID |
|---|---|---|
| `assets/models/enemies/dornenhase/Dornenhase.fbx` | Model | 90065611777360 |
| Palettentextur (vom Importer automatisch angelegt) | Image | 90099643736463 |

## Geprüft
- Größe 1,40 x 2,64 x 3,04 Studs, entspricht `manifest.json`; keine Skalierung nötig
- Skinned Mesh, alle 8 Knochen vorhanden; Textur und Farben sichtbar richtig
- Position in Studio: `Workspace.Dornenhase` bei (12, 0, 128), Unterkante bei Y = 0, nicht verankert (Vorgabe für Gegner in `forest-kit.md`)

## Offene Punkte
1. Blickrichtung: Kopf zeigt nach +Z, also entgegen `LookVector`. `design/art/forest-kit.md` Abschnitt 2 sagt -Z. Knorrmahd (vom Menschen importiert) zeigt dasselbe. Bleibt so (D-0031): Spielcode dreht um 180°.
2. Animations-FBX (`_idle`, `_laufen`, `_angreifen`, `_sterben`) auf diesem Weg ungetestet.
3. Das Modell ist ein Package: Änderungen in Studio ändern das hochgeladene Asset nicht.

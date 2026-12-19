# Übergabe T-0037 (gameplay-programmer): Händler und Werkbänke aus layerNpcs.json, Zonen-Gleichstand

## Geliefert
- `src/shared/NpcPlacement.luau` (rein): `resolve(raw, layer, levelName, knownVendors, knownStations)` wählt den Eintrag (`layers["<n>"]` bzw. `dev[levelName]`), liest tolerant (fehlende Datei/Ebene = leer, ungültige oder doppelte Einträge = Warnung); `worldPosition(column, row, width, height, cellSize)` = Feldmitte wie KitImporter.
- `src/server/NpcWorld.luau`: lädt Level (LevelLoader), `world.json` und `layerNpcs.json`, liefert Vector3-Positionen je Id.
- `InventoryService`: Händler-NPC und Nähe-Prüfung nur an den Positionen aus NpcWorld; ohne Platz `noVendor`.
- `CraftService`: Werkbänke (inkl. Veredeln-Prompt, den der GatherService über den Ordner `CraftStations` anhängt) nur an den Positionen aus NpcWorld; ohne Platz `noStation`. Nähe-Prüfung gegen die tatsächliche Position.
- `MerchantRules`/`CraftRules`: Feld `position` entfernt; `vendors.json` und `craftingMvp.json` ohne `position`.
- `tools/balance/check_balance_data.py`: prüft "keine feste Position" und, falls `layerNpcs.json` existiert, bekannte Händler-/Stations-Ids.
- B-0002: `src/shared/ZonePick.luau` (rein), `SpawnService` warnt je M-Feld bei gleich großen Zonen (Auswahl unverändert: erste Zone).
- Tests: `tests/NpcPlacement.spec.luau` (8), `tests/ZonePick.spec.luau` (5).

## Annahmen
- Felder außerhalb des Levels (Spalte/Reihe > Breite/Höhe) werden mit Warnung verworfen. Die Prüfung "Boden/erreichbar" bleibt beim level-designer (`check_levels.py`).
- Dasselbe Händler-/Stations-Id nur einmal je Ebene (erster Eintrag gilt).
- Die Warnung des SpawnService erscheint je betroffenem M-Feld (kann bei vielen M wiederholt kommen; nach Datenkorrektur verschwindet sie).

## Prüfschritte für den Menschen
1. Studio Run: Output zeigt 672 Tests grün (659 + 13).
2. `buildLayer` 1: Händlerin und Werkbänke stehen auf den Feldern aus `layerNpcs.json`, "Veredeln" und "Herstellen" erscheinen. Ebene 10: keine Händlerin, keine Werkbank. Ebene ohne Eintrag: keine Warnung. Ohne `layerNpcs.json`: Warnung `[NpcWorld]`, keine NPC.
3. Ebene 6/7/8 vor Datenkorrektur: Warnung `[SpawnService] ... gleich großen Zonen`.

## Prüfergebnis
stylua sauber, `rojo build` fehlerfrei, `check_balance_data.py` grün, selene 0/0/0. Studio-Tests laufen nicht in meiner Umgebung (D-0006).

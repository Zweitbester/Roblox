# UI: Crafting (T-0029, schlichte Fassung)

> Spec: `design/systems/crafting.md`. Texte: `data/localization/crafting.json`. Code: `src/client/ui/CraftWindowView`, `CraftMinigameView`, `CraftText`, `src/client/Crafting.client.luau`, `CraftClient`.

## Aufruf
- Platzhalter-Werkbänke in der Testwelt (`Workspace.CraftStations`): „Esse und Amboss“ (Schmied) und „Gerbtisch“ (Lederer), Position in `data/balance/craftingMvp.json`.
- ProximityPrompt „Herstellen“: E, Antippen, Gamepad X. Reichweite 12 Studs (der Server prüft sie bei `CraftStart` erneut).

## Werkbank-Fenster (ListWindow)
```
+--------------------------------------------------+
| Esse und Amboss                                  |
| Schmied Stufe 3   XP 120/300                     |
| [ Mit Minispiel ] [ Ruhiger Modus ]   <- Reiter  |
|--------------------------------------------------|
| Einstellungen                                    |
|  Minispiel: Taktschmieden  (Erklärung)           |
|  Katalysator: keiner               [Wechseln]    |
| Rezepte                                          |
|  Brustrüstung (schwer)  Barren 5/5, Leder 1/1    |
|                          Stufe 2   [Herstellen]  |
|  ...                                             |
|                                      [Schließen] |
+--------------------------------------------------+
```
- **Ruhiger Modus** ist ein Reiter ganz oben (Touch-Ziel 56, mit Gamepad direkt anwählbar); der letzte Stand wird im Profil gemerkt (`crafting.calm`).
- Rezepte: nur bekannte (Rezeptstufe <= 4 oder gelernt); „Herstellen“ ist grau, wenn Zutaten oder Berufsstufe fehlen (der Server prüft trotzdem).
- Katalysator: „Wechseln“ geht reihum durch die Katalysatoren im Inventar, am Ende „keiner“.

## Minispiel Taktschmieden
```
 Brustrüstung (schwer)
 Schlag 2/5   Punkte 32
 +------------------------------------------+
 |        [=====[##]=====]     |            |   Balken, Zone, heller Kern, Zeiger
 +------------------------------------------+
 ✦ Kern! +20
 +------------------------------------------+
 |  Tippen, Klicken, Leertaste oder A ...   |   Feld (ganze Fläche)
 +------------------------------------------+
 Abbrechen (B): ...                [Abbrechen]
```
- **Eingabe:** Touch und Maus: irgendwo auf das Feld tippen/klicken; Tastatur: Leertaste; Gamepad: A. Ein Finger genügt. Abbrechen: Knopf oder B.
- **Rückmeldung nie nur Farbe:** Text mit Symbol (✦ Kern, ◆ Zone, ◇ knapp daneben, ✕ daneben). Zone und Kern unterscheiden sich durch Breite, Rahmen und Helligkeit. Kein Screenshake.
- Der Zeiger friert beim Druck ein, bis der Server den Schlag bewertet hat; dann springt die Zone und der nächste Schlag beginnt sofort (Zeitmessung läuft ab Antwort des Servers).
- Läuft ein Schlag ohne Eingabe aus (4 Pendelwege), zählt er 0.

## Ruhiger Modus
- Statt des Minispiels ein Fortschrittsbalken (3 s), danach Ergebnis. Nichts zu bedienen. Abbrechen verbraucht nichts.
- Ergebnis immer „gewöhnlich“ ohne Bonus (feste Wertung 40), höchstens „ungewöhnlich“ mit Berufsbonus und Katalysator III.

## Ergebnis
- Name des Gegenstands, „Qualität: <Name>“ (Rahmenfarbe aus `UiTheme.rarity`, nie allein), „Minispiel: x von 100“ bzw. „Ruhiger Modus: feste Wertung“, „+XP“, bei Stufenaufstieg „<Beruf> ist jetzt Stufe n!“. „Weiter“ (Knopf, A oder B) kehrt zur Werkbank zurück.

## Offen
- Funken, Klänge und Gegenstandsvorschau (technical-artist, sound-designer): Haken sind `CraftClient.onEvent` (`StrikeResolved`, `Crafted`) und `CraftService.onEvent`.
- Reduzierte Bewegung (Zeiger-Tempo) als Option, Handy-Hochformat prüfen (ui-ux-designer).
- Symbole für Berufe und Rezepte (pixel-artist).

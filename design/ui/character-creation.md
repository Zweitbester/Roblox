# UI: Charaktererstellung

> T-0017 (UI-Teil) · Stand 2026-12-19 · Umsetzung: `src/client/CharacterCreation.client.luau`, `src/client/ui/`
> Texte: `data/localization/client.json` (Schlüssel `ui.char.*`, `race.<id>.*`, `class.<id>.*`, `attr.*`, `derived.*`)
> Stil: `design/art-style.md` Abschnitt "UI-Kontrast" (Fläche #1B1B26, Text #F5F2E8, Gold #E8C25A), Konstanten in `UiTheme.luau`.

## Ablauf
```
Beitritt -> GetCharacter (bis 3 Versuche, 1,5 s Pause) / CharacterChanged
   Charakter vorhanden -> nichts anzeigen
   kein Charakter      -> Schritt 1 Rasse -> Schritt 2 Startklasse -> Schritt 3 Bestätigen
                          Bestätigen = CreateCharacter(raceId, classId)
                          ok / alreadyCreated -> Bildschirm schließt (CharacterChanged folgt vom Server)
                          Fehlercode -> Meldung im Fußbereich, Schaltfläche "Erneut versuchen"
```
Vorauswahl: erste Rasse (Mensch) und erste Startklasse (alphabetisch nach Anzeigename), damit "Weiter" nie leer ist.

## Wireframe (Querformat / PC)
```
+--------------------------------------------------------------+
| Charakter erschaffen                         [A wählen B zurück] |
| 1 Rasse        2 Klasse        3 Bestätigen                   |
| +---------------------+ +----------------------------------+ |
| | Wähle deine Rasse   | | Ork                              | |
| | [  Mensch         ] | | Kräftiges Kriegervolk ...        | |
| | [  Elf            ] | | Attributboni                     | |
| | [✓ Ork            ] | |   Stärke +3 · Konstitution +2    | |
| | [  ...            ] | | Merkmale                         | |
| |        (scrollt)    | |   Unbeugsam: ...                 | |
| +---------------------+ |   Kampfrausch: ...               | |
|                         +----------------------------------+ |
| (Fehlertext, rot-hell, 2 Zeilen)                             |
| [ Zurück ]                          [ Weiter / Bestätigen ]  |
+--------------------------------------------------------------+
```
Hochformat (Handy): Liste oben (42 %), Details darunter, gleiche Fußzeile. Schritt 3: Liste entfällt, Zusammenfassung (Rasse · Klasse, Attribute mit "+n Rasse, +n Klasse", abgeleitete Werte) über die ganze Breite.

## Größen und Skalierung
- Panel 96 % x 94 % des sicheren Bereichs (`ScreenInsets = CoreUISafeInsets`: frei von Topbar), maximal 1100 x 720 Entwurfspixel.
- `UIScale` = Bildschirmhöhe / 800, begrenzt auf 0,7 bis 1,75; Innenmaße relativ (Scale) oder in Entwurfspixeln.
- Touch-Ziele 56 Entwurfspixel hoch (Vorgabe mindestens 48), Textgröße mindestens 16.
- Kontraste: Text auf Fläche über 4,5 : 1; gewählter Eintrag zusätzlich mit Haken und dickem Rahmen (nicht nur Farbe).

## Bedienung
| Eingabe | Aktion |
|---|---|
| Touch / Maus | Eintrag antippen = wählen, Weiter / Zurück / Bestätigen; Detailbereich per Wischen / Mausrad scrollen |
| Gamepad | D-Pad/Stick bewegt die Auswahl (GuiService), A = aktivieren, B = Schritt zurück; beim Öffnen und Schrittwechsel liegt der Fokus auf dem gewählten Eintrag (Schritt 3: Bestätigen); Listen und Fußzeile sind `SelectionGroup`s, Rechts springt von der Liste zu "Weiter" |
| Tastatur | wie Maus (Tab/Pfeile über GuiService-Auswahl) |

## Zustände
- Laden: kein Bildschirm, bis GetCharacter geantwortet hat (höchstens ca. 3 s), danach Erstellung.
- Busy: "Wird erstellt ...", Schaltflächen gesperrt (Doppelklick unmöglich).
- Fehler: `ui.char.error.<code>` (notLoaded, alreadyCreated, corrupt, unknownRace, unknownClass, invalidRequest, noResponse, unknown).
- Leer: nicht möglich (Vorauswahl). Kein Bildschirmwackeln, keine Blitze, keine Animation.

## Ereignisse / Schnittstellen
- Nutzt vorhandene Remotes `GetCharacter`, `CreateCharacter`, `CharacterChanged`; Vorschau über `CharacterPreview` (shared) und die Balancing-Daten. Keine neuen Remotes.
- UI-Sounds (Vorschlag an sound-designer): Auswahl-Klick, Weiter, Zurück, Bestätigen, Fehler.
- Icons (Vorschlag an pixel-artist): je Rasse ein Wappen-Symbol, je Klasse ein Symbol; bis dahin reiner Text.

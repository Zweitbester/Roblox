# UI: Fensterstapel, Chat-Abstand, EXP-Leiste (T-0038)

## Fenster schließen (Esc / B / Rücktaste)
- Alle Fenster (Inventar, Händler, Werkbank, Skillbaum, Klassen) melden sich beim `WindowManager` (`src/client/ui/WindowManager.luau`) an. Reihenfolge: `Shared/WindowStack`. Die Aktion „Zurück“ ist nur gebunden, solange ein Fenster offen ist; Bindungen anderer Aktionen (z. B. Inventar auf I) berührt der Manager nicht.
- **Gamepad B und Rücktaste (Tastatur):** ContextActionService (Priorität High), schließt das oberste Fenster.
- **Esc:** Roblox reserviert Esc für das eigene Menü; ContextActionService erreicht die Taste nicht (das war der Fehler der ersten Fassung). Lösung: `GuiService.MenuOpened`. Öffnet sich das Menü, während Esc gedrückt ist (oder vor höchstens 0,5 s gedrückt wurde) und ein eigenes Fenster offen ist, schließt der Manager das oberste Fenster und macht das Roblox-Menü per `GuiService:SetMenuIsOpen(false)` sofort wieder zu. Ohne offenes Fenster öffnet Esc das Roblox-Menü wie gewohnt.
- Grenzen: Das Menü kann einen Frame lang aufblitzen. Klick auf das Menü-Symbol oben links öffnet das Menü immer (nur Esc schließt Fenster). Funktioniert `SetMenuIsOpen` nicht, bleibt „Fenster zu, Menü auf“; dann hilft Rücktaste oder der Schließen-Knopf.
- Skillbaum und Klassen: Rückfrage offen -> erster Druck bricht sie ab.
- Das Minispiel der Werkbank bleibt bei B wie bisher (eigene Bindung).

## Chat-Abstand
Chat sitzt oben links (Roblox). Fenster liegen nicht mehr mittig über dem ganzen Bildschirm, sondern in einer Fläche (`WindowArea`, Rechnung `Shared/WindowLayout`):

```
PC / Tablet quer                 Handy hochkant
+--------+---------------+       +-----------+
| Chat   |  Fenster      |       | Chat      |
|        |               |       +-----------+
+--------+               |       |  Fenster  |
         |               |       |           |
         +---------------+       +-----------+
```
- Rechts neben dem Chat, wenn dort mindestens 480 px frei sind; sonst unter dem Chat (mindestens 300 px Höhe); sonst ganze Fläche (nicht vermeidbar, z. B. Handy quer).
- Chat-Maße: `TextChatService.ChatWindowConfiguration` plus `ChatInputBarConfiguration`; ohne Angabe Ersatzwert `UiTheme.chatFallback` (40 % Breite, 30 % Höhe).
- Behoben nebenbei: `ListWindow` (Inventar, Händler, Werkbank) glich die UIScale-Vergrößerung nicht aus und ragte bei hohen Auflösungen über den Rand.

## EXP-Leiste
```
        +------------------------------------------+
        |#######-------  Stufe 5 · 120 / 300 EP · Schuld 40 |
        |▂▂▂ (roter Streifen = Schuld)             |
        +------------------------------------------+   unten Mitte, 50 % Breite, max. 560 px, 22 px hoch
```
- Inhalt: Stufe, EP in der Stufe / Bedarf, Erfahrungsschuld (nur wenn > 0; Text plus roter Streifen unten in der Leiste, Anteil der Schuld an der Stufe). Höchststufe: „Höchststufe“, Leiste voll.
- Daten vom Server: `CharacterChanged` (level, xp, xpToNext) und Spielerattribut `XpDebt`. Keine Eingabe, nicht auswählbar. Schrift 16 (Mindestgröße), Text mit Kontur.
- Die Skill-Leiste (unten Mitte, PC) sitzt 22 px höher, damit beide frei bleiben.
- Texte: `data/localization/hud.json` (`hud.exp.*`).
- Offen: Stufenaufstieg-Effekt/Ton (sound-designer, pixel-artist), Anzeige der Schuld als eigene Marke im Balken.

## Tastenpriorität (Kollision mit der Roblox-Kamera)
- Die Standardkamera bindet Pfeiltasten, I und O mit Priorität 2000 (`ContextActionPriority.Default`); bei Gleichstand gewinnt die später gebundene Aktion (Kamera beim Spawn). Darum zoomte I statt das Inventar zu öffnen (im Studio-Test per `GetAllBoundActionInfo` gefunden).
- Eigene Tasten binden einheitlich mit `InputPriority.value` (`src/client/ui/InputPriority.luau`, High + 1): Inventar (I, Steuerkreuz links), Klassen (C), Skillbaum (K), Skill-Slots (1 bis 6, Gamepad X/Y/RB) und die Fensterstapel-Rückaktion (Rücktaste, B). Pfeiltasten und O bleiben der Kamera, nie belegen.
- Werkbank (E) und Sammeln laufen über ProximityPrompts, nicht über ContextActionService; keine Kollision. Basisangriff (Maus links, R2) und das Minispiel (Leertaste, A, B mit eigener Priorität) kollidieren nicht mit Kamerabelegungen.

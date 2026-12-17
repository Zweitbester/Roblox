# Entscheidungslog

> Jede Entscheidung mit Tragweite (Architektur, Stil, Scope, Tooling). Neueste oben. Nie löschen – überholte Entscheidungen als „ersetzt durch D-xxxx" markieren.

```
### D-0000 – <Titel>
- Datum:
- Entschieden von: <Agent oder Mensch>
- Kontext:
- Entscheidung:
- Verworfene Alternativen:
- Folgen:
```

### D-0004 – Nur Modelle aus dem Claude-Pro-Abo
- Datum: 2026-12-17
- Entschieden von: Mensch
- Kontext: Fable, 1-Mio.-Kontext-Varianten und Fast Mode können im Pro-Plan Nutzungsguthaben kosten.
- Entscheidung: Agenten und Hauptsession nutzen nur `opus`, `sonnet`, `haiku`. Teamlead (Hauptsession, `.claude/settings.json`) läuft auf `opus`.
- Verworfene Alternativen: Teamlead auf `fable` (stärker, braucht aber Guthaben).
- Folgen: Nutzungsguthaben im Konto ausgeschaltet lassen, damit nach Erreichen der Limits nichts kostet.

### D-0003 – QA: Tests auf das Nötigste beschränken
- Datum: 2026-12-17 (übernommen aus dem Vorgängerprojekt)
- Entschieden von: Mensch
- Kontext: Viele Tests für Randfälle und Datenwerte sowie volle Testläufe pro Ticket kosten Token und Pflege.
- Entscheidung: Höchstens ein Test je automatisch prüfbarem Akzeptanzkriterium, keine doppelten Tests, Regressionstest nur für Bugs mit Schweregrad hoch/mittel, keine Tests für Getter, Konstanten, Datenwerte, Engine-Verhalten und Texte. Pro Ticket nur die betroffenen Tests; alles nur bei Meilenstein und Update. Ausgaben gefiltert lesen, Bericht als knappe Tabelle (`qa-tester.md`).
- Verworfene Alternativen: QA nur auf Anforderung (Akzeptanzkriterien blieben ungeprüft).
- Folgen: Seltene Randfälle fallen später auf, spätestens bei der Regression vor einem Update.

### D-0002 – Modellwahl je Agent nach Kosten
- Datum: 2026-12-17 (übernommen aus dem Vorgängerprojekt)
- Entschieden von: Mensch
- Kontext: Token-Verbrauch senken, ohne Nacharbeit zu erzeugen. Im Pro-Abo verbrauchen teurere Modelle das 5-Stunden- und Wochenlimit schneller. Verhältnis laut API-Preisen (je 1 Mio. Token Eingabe/Ausgabe): Opus 4/20 $, Sonnet 2/10 $, Haiku 0,10/0,50 $.
- Entscheidung:
  - `opus`, effort `high`: teamlead, game-designer, systems-programmer (Fehler ziehen sich durch alle Folge-Tickets)
  - `sonnet`, effort `medium`: gameplay-programmer, technical-artist, 3d-artist, ui-ux-designer, level-designer, qa-tester, composer, narrative-designer
  - `haiku`, effort `high`: pixel-artist, sound-designer, release-engineer; `haiku`, effort `medium`: marketing-manager
  - Teamlead stuft pro Auftrag über den `model`-Parameter hoch, wenn ein Ticket gescheitert oder ungewöhnlich schwer ist. Aufträge verweisen auf das Ticket in `BACKLOG.md` statt es abzuschreiben.
- Verworfene Alternativen: alle auf `haiku` (Nacharbeit über den Teamlead frisst die Ersparnis bei Code-Tickets auf); alle auf `sonnet` (verschenkt bei einfachen Skript-Tickets viel).
- Folgen: Haiku-Agenten bei den ersten Tickets beobachten; scheitert einer wiederholt, dauerhaft auf `sonnet` stellen.

### D-0001 – Neustart als Roblox-Projekt, nur Agent-Team übernommen
- Datum: 2026-12-17
- Entschieden von: Mensch
- Kontext: Das Agent-Team soll für eine Roblox-Experience arbeiten. Das bisherige Godot-Spiel bleibt im eigenen Repo (`Zweitbester/Game`) und lokal in `C:\Users\TestUser\Game`.
- Entscheidung: Repo `Zweitbester/Roblox` mit frischer Historie. Übernommen: 14 Fach-Agenten und Teamlead (auf Roblox umgeschrieben), Projektregeln, Vorlagen, Audio-SoundFont mit Lizenz. Neu: Luau mit `--!strict`, Rojo-Projekt (`default.project.json`), StyLua, Selene, Lune-Tests, Rokit für Werkzeugversionen, StyLua-Format-Hook. 3D weiter per Blender-Skript, Export FBX/glTF für den 3D-Importer.
- Verworfene Alternativen: Godot-Inhalte im Repo behalten (passen nicht zu Roblox); Arbeit nur in Studio ohne Dateien (nicht versionierbar, Agenten können Studio nicht bedienen).
- Folgen: Alles, was Roblox-Dienste zur Laufzeit braucht, prüft der Mensch per Playtest in Studio. Upload von Assets, Veröffentlichen und Monetarisierung macht nur der Mensch.

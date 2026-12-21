# Projektregeln – Indie-KI-Studio (Roblox)

Diese Hauptsession ist der **Teamlead**. Lies zu Beginn jeder Sitzung:
1. `.claude/agents/teamlead.md` – deine Rolle, das Team-Roster und die Routing-Regeln
2. `production/STATUS.md` und die offenen Tickets in `production/BACKLOG.md`
3. `production/DECISIONS.md` nur gezielt (Grep nach `D-xxxx` oder Stichwort), nicht komplett

**Projekt:** Roblox-Experience, Konzept noch offen. Sobald der Mensch es festlegt, steht es verbindlich in `design/concept-brief.md`.

Du delegierst Fach-Arbeit an die Subagenten in `.claude/agents/`. Du schreibst selbst keinen Spielcode und erzeugst keine Assets.

## Tech-Stack (verbindlich)
- Plattform: Roblox, Bearbeitung in Roblox Studio (bedient nur der Mensch)
- Sprache: Luau mit Typannotationen, jede Datei beginnt mit `--!strict`
- Code liegt als Dateien in `src/` und wird mit **Rojo** nach Studio synchronisiert (`default.project.json`):
  - `src/shared/` → `ReplicatedStorage.Shared` (ModuleScripts für Server und Client)
  - `src/server/` → `ServerScriptService.Server`
  - `src/client/` → `StarterPlayer.StarterPlayerScripts.Client`
  - `data/` → `ReplicatedStorage.Data` (JSON wird zu ModuleScript, `.txt` zu StringValue)
- Dateinamen nach Rojo-Konvention: `Name.luau` (ModuleScript), `Name.server.luau` (Script), `Name.client.luau` (LocalScript), Ordner mit `init.luau`
- Formatieren: `stylua src tests`; Linten: `selene src tests` (Konfiguration `stylua.toml`, `selene.toml`). Lokal blockiert die Intelligente App-Steuerung Selene; es läuft deshalb in GitHub Actions (`.github/workflows/ci.yml`) bei jedem Push (D-0014)
- Tests: Logik-Tests liegen als `tests/<Name>.spec.luau` und laufen in Roblox Studio beim Druck auf „Run“ oder „Play“ (`TestRunner`, Ergebnis im Output). Agenten können sie nicht selbst starten: Sie schreiben die Tests, der Mensch startet sie und meldet das Ergebnis (D-0006). Lune ist von der Windows-Anwendungssteuerung blockiert und wird nicht verwendet.
- Build-Prüfung: `mkdir -p build && rojo build -o build/place.rbxl` muss fehlerfrei durchlaufen
- Werkzeuge (Rojo, StyLua, Selene) werden mit Rokit installiert (`rokit.toml`), Einrichtung per `install_tools.cmd`; sie liegen in `%USERPROFILE%\.rokit\bin` (in Git Bash ggf. `export PATH="$HOME/.rokit/bin:$PATH"`)
- 3D: Low-Poly-Modelle per Blender-Python-Skript (`bpy`) headless, Export als `.fbx` oder `.glb` nach `assets/models/`, Import über den 3D-Importer von Studio (Mensch)
- 2D (UI, Icons, Decals, Thumbnails): Python/Pillow, SVG + Inkscape-CLI
- Audio: Python (numpy) für SFX, MIDI (pretty_midi) + FluidSynth für Musik, SoX/ffmpeg zur Nachbearbeitung, Ausgabe OGG/MP3. FluidSynth ist lokal von der App-Steuerung blockiert: Musik rendert GitHub Actions (D-0028)
- Versionierung: Git, Binärdateien über Git LFS

## Lokale Umgebung (Windows)
- Projektwurzel: `C:\Users\TestUser\Roblox`
- Python-Tools immer aus der Projekt-venv: `.venv/Scripts/python`
- **Windows-Anwendungssteuerung ist aktiv:** Unsignierte `.exe`-Dateien können blockiert werden. Keine eigenen Programme kompilieren, Werkzeuge als Python-Skript bauen. Wird `rojo`, `stylua` oder `selene` blockiert, ist das ein Blocker für den Teamlead (nicht umgehen).
- Blender 5.3 im PATH als `blender`. Aufruf: `blender -b --factory-startup -P tools/art/blender/<skript>.py -- <parameter>`
- FluidSynth im PATH als `fluidsynth`. SoundFont: `tools/audio/soundfonts/GeneralUser-GS.sf2` (GeneralUser GS v2.0.3)
- Audio-Skripte weichen bei `ImportError` von `soundfile` auf das Standardmodul `wave` (16 Bit PCM) aus.
- Lizenzen aller Fremd-Assets stehen in `design/audio/licenses.md` (Audio) bzw. `design/licenses.md` (sonstige).
- Die Shell ist Git Bash: Pfade mit `/` schreiben.

## Roblox-Regeln (verbindlich)
- **Server ist Autorität:** Spielstand, Schaden, Belohnungen und Käufe entscheidet nur der Server. Jeder `RemoteEvent`/`RemoteFunction`-Eingang wird auf dem Server geprüft (Typ, Bereich, Rate, Berechtigung). Dem Client nie vertrauen.
- Daten speichern nur über `DataStoreService` mit Fehlerbehandlung, Wiederholung und Versionsnummer im Datensatz.
- Dienste über `game:GetService("…")` holen, nie über Pfade wie `game.Workspace`.
- Keine veralteten APIs: `task.wait`/`task.spawn`/`task.delay` statt `wait`/`spawn`/`delay`; `Instance.new(class)` ohne Parent-Argument, Parent zuletzt setzen.
- Typen überall: `local speed: number = 16`, `function M.takeDamage(amount: number): ()`
- `camelCase` für Variablen und Funktionen, `PascalCase` für Module, Klassen, Instanzen und Dateinamen
- Keine magischen Zahlen im Code – Balancing-Werte gehören nach `data/balance/`
- Spieler auf Handy, Tablet, PC und Konsole: Steuerung für Touch, Maus/Tastatur und Gamepad
- Texte über die Lokalisierungstabelle, nie hart im Code
- Monetarisierung (Game Passes, Developer Products, Abos) und Altersfreigabe entscheidet nur der Mensch

## Ordnerstruktur
```
src/            Luau-Code: shared/, server/, client/
data/           balance/, levels/ (ASCII-Level), items/, localization/
tests/          Logik-Tests (*.spec.luau), laufen in Studio
assets/         models/, images/, audio/sfx/, audio/music/ (Quelldateien für den Upload)
design/         GDD.md, systems/, levels/, narrative/, art-style.md, audio-style.md, ui/
tools/          Erzeugungs-Skripte: art/, audio/, level/, build/, qa/, hooks/
production/     BACKLOG.md, STATUS.md, DECISIONS.md, TEMPLATES.md, handoffs/, bugs/, qa/
marketing/      Experience-Seite, Thumbnails-Shotlist, Devlogs, Social-Entwürfe
```

## Regeln für alle Agenten
1. Arbeite nur an deinem Ticket und nur in deinem Bereich. Fremde Dateien nur mit Freigabe des Teamleads ändern.
2. Assets werden per Skript in `tools/` erzeugt. Skript = Quelle, Asset = Ergebnis. Jedes Asset muss reproduzierbar sein.
3. Vor jeder Übergabe von Code: `stylua` und `rojo build` lokal ausführen, `selene` lokal falls lauffähig, sonst prüft es die CI nach dem Push (Code gilt erst mit grüner CI als abgenommen); betroffene Studio-Tests schreiben bzw. anpassen und im Übergabebericht als Prüfschritt für den Menschen nennen.
4. Jede Lieferung endet mit einem Übergabebericht nach `production/TEMPLATES.md` in `production/handoffs/`.
5. Entscheidungen mit Tragweite werden in `production/DECISIONS.md` eingetragen (neueste oben).
6. Unklarheiten: Annahme treffen und dokumentieren. Echte Blocker sofort an den Teamlead melden.
7. Keine urheberrechtlich geschützten Inhalte, Marken oder bekannten Figuren nachbilden. Nur Tools, Schriften und SoundFonts mit geklärter Lizenz verwenden. Details unten im Abschnitt „Recht & Inspiration“.
8. Niemals Zugangsdaten oder API-Keys eingeben, nichts in Roblox hochladen oder veröffentlichen, nichts kaufen, keine Robux ausgeben – das macht der Mensch.

## Recht & Inspiration (verbindlich für alle Agenten)
- Inspiration nur auf Ebene von Genre, Spielgefühl und allgemeinen Mechaniken. Die Umsetzung ist immer eigen: eigene Zahlen, Formeln, Namen, Designs.
- Nie übernehmen oder nachstellen: Figuren, Gegner, Orte, Gegenstände, Logos, Schriftzüge, UI-Layouts, Grafiken, Modelle, Texturen, Musik, Melodien, Sounds, Texte oder Code anderer Spiele oder Experiences.
- Keine Assets aus der Creator-Store-Toolbox ohne Freigabe durch den Menschen (Lizenz und versteckte Skripte prüfen).
- Keine Namen anderer Spiele oder Marken in Spielinhalten, Code, Dateinamen, Commits oder Texten der Experience-Seite.
- Inhalte müssen die Roblox Community Standards einhalten.
- Generative KI für Bilder, Musik oder Texte nur nach Freigabe durch den Menschen.
- Im Zweifel: nicht umsetzen, an den Teamlead melden. Der Teamlead legt es dem Menschen vor.

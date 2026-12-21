# Übergabe D-0028 – Musik-Render in GitHub Actions
- Agent: build-release-engineer
- Ergebnis: erledigt, nicht committet, nicht gepusht, der Workflow ist noch nie gelaufen (siehe Risiken)
- Neue Dateien:
  - `.github/workflows/music.yml` – Workflow „Music“
  - `tools/build/music_ci.py` – Hilfsskript (nur Standardbibliothek): `render` führt alle `tools/audio/music/mus_*.py` nacheinander aus, `summary` schreibt die Messwerte
  - `production/handoffs/D-0028-music-ci.md` – dieser Bericht
- Geändert: `tools/audio/music/music_common.py` (nur der WAV-Export, siehe Abschnitt „Nachtrag WAV“; Klang und OGG-Pfad unverändert).

## Was der Workflow tut
- Auslöser: Push auf `main` mit Änderungen unter `tools/audio/music/**` oder `tools/audio/soundfonts/**`, dazu `workflow_dispatch` (Knopf „Run workflow“). Zusätzlich löst er bei Änderungen an `tools/build/music_ci.py`, `tools/requirements.txt` und `music.yml` selbst aus (kleine Erweiterung, damit Änderungen an der Render-Kette geprüft werden).
- `ubuntu-latest`, `permissions: contents: read`, keine Secrets, nur `actions/checkout@v7` (mit `lfs: true`) und `actions/upload-artifact@v7` (gleiche Versionen wie `ci.yml`).
- Schritte: SoundFont-Prüfung (RIFF-Kennung, über 1 MB, sonst Fehler-Annotation „LFS-Objekt nicht geladen“) → `apt-get install fluidsynth ffmpeg python3-venv` (zeigt Versionen und prüft `libvorbis`) → venv + `pip install -r tools/requirements.txt` → `rm -rf assets/audio/music` (nur frische Dateien im Artefakt) → alle `mus_*.py` rendern → Zusammenfassung → Artefakt.
- Die Skriptliste ist ein Glob: Das Boss-Skript `mus_01_boss_knorrmahd.py` des composers wird automatisch mitgerendert, sobald es existiert.
- Fehler: Scheitert ein Skript, folgt eine `::error`-Annotation mit Dateiname und dem Ende der Ausgabe. Die übrigen Stücke werden trotzdem gerendert; der Job endet am Schluss rot.
- Job-Zusammenfassung (`$GITHUB_STEP_SUMMARY`): Tabelle je Datei mit Länge, BPM, Takten, LUFS, True Peak, Sample-Peak, Periodizität, Nahtsprung, Samples (Loop/dekodiert) und Größe.
- Annotationen aus `loops.json`:
  - Fehler (Job rot): Lautheit außerhalb −16 LUFS ±2 dB, True Peak über −1 dBTP (Grenzen aus `design/audio-style.md`, Klasse G).
  - Warnung: Periodizität über −40 dBFS, Nahtsprung über dem 3-fachen des 99,9-%-Werts.
  - Hinweis: dekodierte Länge weicht von der Loop-Länge ab.
- Artefakt `music` (vorher `music-ogg`, umbenannt, weil jetzt auch WAV enthalten ist): `*.ogg`, `wav/*.wav` und `loops.json`, Aufbewahrung 30 Tage. Im ZIP liegen die Dateien direkt auf oberster Ebene, die WAVs im Unterordner `wav/`.

## Anleitung für den Menschen: Artefakt holen
Voraussetzung: Die Änderungen sind committet und auf `main` gepusht (oder der Workflow wird manuell gestartet).
1. Auf GitHub: Repository → Reiter „Actions“ → Workflow „Music“ → neuester Lauf (grüner Haken bzw. rotes Kreuz).
   Manuell starten: „Music“ → „Run workflow“ → Branch `main` → „Run workflow“.
2. Im Lauf die Seite „Summary“ lesen: oben die Annotationen (Fehler/Warnungen), darunter die Messwert-Tabelle. Bei Status „ACHTUNG“ nicht übernehmen, sondern an den composer zurück.
3. Ganz unten bei „Artifacts“ auf `music` klicken (Download als ZIP; Anmeldung bei GitHub nötig).
4. ZIP entpacken und den Inhalt (`*.ogg`, `loops.json` und den Ordner `wav\`) nach `C:\Users\TestUser\Roblox\assets\audio\music\` kopieren. Für den Roblox-Upload die Dateien aus `assets\audio\music\wav\` nehmen (OGG wird von Roblox abgelehnt).
5. Dem Teamlead melden, dass die Dateien da sind. Committen und der Upload in Studio laufen wie üblich (OGG laufen über Git LFS, `.gitattributes`).
Kommandozeile (falls `gh` angemeldet ist): `gh run download --name music --dir assets/audio/music` (nach `gh run list --workflow=music.yml`). Hinweis: Das Hochladen nach Roblox bleibt beim Menschen.

## Nachtrag WAV (Auftrag Teamlead, Roblox lehnt OGG ab)
- Zu jedem `assets/audio/music/<name>.ogg` entsteht `assets/audio/music/wav/<name>.wav`: PCM 16 Bit, 48 kHz, Stereo, gleiche Sample-Länge wie der Loop (`loop_samples`).
- Quelle der WAV ist das normalisierte Signal `y` (derselbe Puffer, aus dem auch das OGG kodiert wird), nicht das dekodierte OGG. Es wird mit `soundfile` direkt als `PCM_16` geschrieben, ohne Dither und ohne Begrenzer (True Peak liegt bei höchstens −1 dBTP, es gibt also kein Clipping).
- Begründung für den Eingriff in `music_common.py`: Das normalisierte Signal und die Zwischen-WAV leben nur innerhalb von `Piece.render()` und werden am Ende gelöscht (`tempfile`). Ein Nachschritt in `music_ci.py` hätte nur das OGG oder ein erneutes Rendern zur Verfügung gehabt. Der Eingriff umfasst rund 8 Zeilen (WAV schreiben und zurücklesen) und 7 neue Felder in `loops.json`; Rendering, Normalisierung, OGG-Kodierung und alle bisherigen Felder sind unverändert, die Musik klingt also gleich.
- Neue Felder in `loops.json`: `wav_file`, `wav_samples`, `wav_samplerate`, `wav_channels`, `wav_subtype`, `wav_lufs_integrated`, `wav_true_peak_dbtp`, `wav_size_kb` (Letztere aus der zurückgelesenen 16-Bit-Datei gemessen).
- `music_ci.py summary` prüft jede WAV unabhängig von `loops.json` mit dem Standardmodul `wave` von der Platte: Datei vorhanden, 48 kHz, 2 Kanäle, 16 Bit, unkomprimiert, Länge in Samples gleich `loop_samples`. Dazu LUFS (−16 ±2) und True Peak (höchstens −1 dBTP) der 16-Bit-Datei. Abweichungen sind Fehler-Annotationen und färben den Job rot. Die Tabelle hat die Spalten „WAV Samples“, „WAV LUFS“, „WAV KB“.
- Das OGG-Längenhinweis-Notice (dekodiert gegen Loop) bleibt; es betrifft nur das OGG. Die WAV ist die maßgebliche Loop-Länge für den Roblox-Upload: Loop-Ende = Dateiende.
- Lokal geprüft: `ruff check` und `ruff format` für `music_ci.py` ohne Befund, Syntax von `music_common.py` ok, `summary` mit selbst erzeugten WAV-Testdateien (korrekt, falsches Format/Länge, fehlend) im Scratchpad. Der WAV-Schreibcode in `music_common.py` selbst lief lokal nicht (braucht FluidSynth); erster echter Test ist der CI-Lauf. `music_common.py` ist nicht mit `ruff format` formatiert (war es vorher auch nicht), daher habe ich dort nicht neu formatiert.

## Geprüft
- `ruff check` und `ruff format --check` für `tools/build/music_ci.py`: ohne Befund.
- `summary`-Modus mit Testdaten (gut/schlecht) lokal ausgeführt: Annotationen, Tabelle und Exitcode wie vorgesehen.
- `render`-Modus und FluidSynth/ffmpeg lokal nicht ausgeführt (D-0028: lokal nicht erlaubt).
- YAML: Kein `yaml`-Modul in `.venv`, nichts installiert. Datei sorgfältig gelesen (Einrückung zwei Leerzeichen, keine Tabs, Block-Skalare `|`, Ausdrücke in `${{ }}` wie in `ci.yml`). Der echte Syntaxtest ist der erste Lauf.

## Annahmen (nicht abgestimmt, dokumentiert)
- `music_common.py` ist ohne Änderung unter Linux lauffähig: `pathlib`-Pfade mit `/`, `fluidsynth` und `ffmpeg` werden über den PATH gefunden (apt installiert beide dorthin), keine Windows-Pfade oder `.exe`. Der Aufruf `fluidsynth -ni -g 0.7 -r 48000 -F out.wav <sf2> <mid>` ist unter FluidSynth 2.x gültig (Dateityp ergibt sich aus der Endung). Klang unverändert, da nichts angefasst wurde.
- Der Windows-Build des Menschen war FluidSynth 2.6.2, Ubuntu liefert eine ältere 2.x-Version (24.04: 2.3.x). Kleine Klangunterschiede (Hall/Chorus-Voreinstellungen, Interpolation) sind möglich; die Messwerte entscheiden die Abnahme, nicht ein Klangvergleich mit früheren Lokal-Rendern. Es gab keine lokalen Renderings, die zu vergleichen wären (`assets/audio/music` existiert noch nicht).
- `ubuntu-latest` hat Python 3.12; ein Wechsel der Version erzeugt nur eine Warnung. Wegen PEP 668 wird eine venv statt `actions/setup-python` genutzt (eine Action weniger).
- `soundfile` bringt `libsndfile` im Wheel mit; `ffmpeg` aus Ubuntu enthält `libvorbis` (der Workflow bricht sonst mit klarer Meldung ab, da `grep` leer bleibt).
- Die Hinweisgrenzen für Periodizität (−40 dBFS) und Naht (Faktor 3) sind meine Schätzwerte, keine Vorgaben aus `audio-style.md`; sie erzeugen nur Warnungen. Der Teamlead/composer kann sie in `tools/build/music_ci.py` (Konstanten oben) ändern.
- `tools/requirements.txt` ist ungepinnt; ein Lauf kann sich mit neuen Paketversionen ändern. Vorschlag: nach dem ersten grünen Lauf Versionen pinnen (Folge-Ticket, Teamlead entscheidet).

## Offene Punkte / Risiken
- Ungetestet in der echten CI. Mögliche Stolperstellen: `actions/*@v7` (aus `ci.yml` übernommen, dort laufen sie), das Laden des 32-MB-SoundFonts über LFS (Kontingent bei GitHub-LFS-Bandbreite beachten; `lfs: true` lädt alle LFS-Dateien des Repos, also später auch die gerenderten OGGs und Bilder). Falls das Kontingent knapp wird, auf `git lfs pull --include=tools/audio/soundfonts` umstellen.
- Der SoundFont wird bei jedem Lauf neu per LFS geladen (kein Cache).
- Die `.ogg`-Dateien liegen nach dem Download nur lokal; wer sie versioniert, löst bei Änderungen an `tools/audio/music/**` keinen Workflow durch `assets/` aus (Pfadfilter betrifft nur die Quellen), also keine Endlosschleife.
- Nicht committet. Das Pushen (und damit der erste Lauf) steht beim Teamlead/Menschen aus.

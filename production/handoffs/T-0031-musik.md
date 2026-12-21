# Übergabe T-0031 – Musik Wälder (Lindenrast, Wald, Boss Knorrmahd)
- Agent: composer
- Ergebnis: teilweise (Skripte und Musikplan fertig; wartet auf CI-Render nach D-0028)
- Blocker gelöst per D-0028: FluidSynth läuft lokal nicht (Anwendungssteuerung), Rendering in GitHub Actions (`.github/workflows/music.yml`, release-engineer). `music_common.py` wird dort ggf. angepasst und von mir nicht mehr geändert.
- Geänderte/neue Dateien:
  - `tools/audio/music/music_common.py` – Render-Pipeline: MIDI (3 identische Durchläufe), FluidSynth, mittleren Durchlauf ausschneiden (Hall des Vorgängers ist enthalten, daher nahtloser Loop), Lautheit auf -16 LUFS, True Peak max. -1 dBTP, OGG 128 kbps, Messwerte nach `assets/audio/music/loops.json`
  - `tools/audio/music/mus_01_lindenrast.py` – Lindenrast, D-Dur-Pentatonik, 96 BPM, 32 Takte (80 s), ohne Schlagzeug (Flöte, Harfe, Gitarre, Pizzicato, Pad)
  - `tools/audio/music/mus_01_wald.py` – Wald-Erkundung, D-Dur-Pentatonik, 96 BPM, 32 Takte (80 s), leichter Puls, Celesta-Glitzer
  - `tools/audio/music/mus_01_boss_knorrmahd.py` – Boss Knorrmahd, d-Moll, 100 BPM, 32 Takte (76,8 s), drei synchrone Fassungen p1/p2/p3 (Seeds 1201-1203)
  - `tools/audio/music/check_midi.py` – Prüfung ohne Renderer (Takte, Länge, Umfang, Einsätze innerhalb des Loops)
  - `design/audio/music-plan.md` – Stückliste mit Einbauhinweisen
- Akzeptanzkriterien: Skripte reproduzierbar (feste Seeds): ja, MIDI-Prüfung lokal mit `.venv/Scripts/python tools/audio/music/check_midi.py` bestanden (5 Stücke, Umfang MIDI 31-90, alle Einsätze innerhalb der Loop-Länge). Lizenz: GeneralUser GS steht in `design/audio/licenses.md`. Lautheit (-16 LUFS, max. -1 dBTP): noch nicht gemessen, `loops.json` entsteht beim CI-Render. Musikplan: ja.
- Getroffene Annahmen: Loop = ganze Datei (Start 0, Ende Dateiende); Dateinamen `mus_01_<name>.ogg` nach audio-style.md.
- Offene Punkte / Risiken: Der erste CI-Lauf kann Fehler aufdecken (Skript nie mit Renderer gelaufen). Klang und Melodien sind nicht gehört worden. Hinweis für den Menschen: nach dem CI-Render die OGG-Dateien aus dem Artefakt nach `assets/audio/music/` legen, anhören, in Roblox hochladen (Upload-Grenzen prüfen, audio-style.md 11.1), Asset-IDs in `design/audio/music-plan.md` eintragen.
- Vorschlag für Folge-Tickets: composer – nach CI-Render Messwerte und Naht prüfen, ggf. Mix nachziehen; Dorf-Zustandsmusik.

## Nachbesserung Boss-Loop (nach CI-Run 50829214306)
- Ursache: Tempo 108 BPM. Die Loop-Länge (32 Takte) war 3 413 333,33 Samples, also keine ganze Zahl und kein Vielfaches des internen FluidSynth-Blocks (64 Samples); zudem wird 108 BPM im MIDI auf ganze Mikrosekunden gerundet (555 556 statt 555 555,56 µs). Folge: Jeder Durchlauf startet auf anderem Block-Raster und leicht versetzter Zeit, der 2. und 3. Durchlauf unterscheiden sich im Wellenform-Vergleich, besonders bei schnellen Figuren (Tremolo, Hi-Hat, Toms: p3 am stärksten). Zufall, Pitch-Bends und überstehende Noten waren nicht die Ursache (MIDI-Durchläufe sind identisch).
- Lösung: Boss-Tempo auf 100 BPM (32 Takte = 76,8 s = 3 686 400 Samples = 57 600 × 64; 600 000 µs je Viertel). Nur `mus_01_boss_knorrmahd.py` geändert (BPM), `music_common.py` unverändert, Lindenrast und Wald unverändert (96 BPM erfüllt die Bedingung schon).
- `check_midi.py` prüft jetzt zusätzlich: ganzzahlige Loop-Länge als Vielfaches von 64 Samples, ganze Mikrosekunden je Viertel, identische Ereignisse der drei Durchläufe. Ergebnis: alle 5 Stücke OK.
- Offen: Erneuter CI-Render der Boss-Fassungen; Periodizität soll unter -40 dBFS liegen.

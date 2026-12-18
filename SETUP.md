# Einrichtung (Windows)

## 1. Roblox Studio
Roblox Studio installieren und mit dem eigenen Konto anmelden (macht der Mensch).

## 2. Werkzeuge mit Rokit
Einfacher Weg: Im Projektordner `install_tools.cmd` doppelklicken. Das Skript (`tools/setup/install_tools.ps1`) richtet alles unten Beschriebene ein, ohne Administratorrechte, und gibt am Ende eine Zusammenfassung mit Versionen aus. Mit `install_tools.cmd -WithPython` zusätzlich die Python-Umgebung für die Asset-Skripte (Schritt 4). Ein zweiter Lauf lädt nichts neu herunter, wenn Rokit schon da ist.

Manuell:
1. Rokit installieren (github.com/rojo-rbx/rokit).
2. Im Projektordner: `rokit install` – installiert Rojo, StyLua und Selene in den Versionen aus `rokit.toml`. Die Vertrauensabfrage von Rokit bestätigt man selbst.
3. Prüfen: `rojo --version`, `stylua --version`, `selene --version`.
4. Rojo-Plugin in Studio installieren: `rojo plugin install`.
5. Selene-Standardbibliothek: `selene generate-roblox-std` (erzeugt `roblox.yml`, ist nicht versioniert).

Hinweis: Die Windows-Anwendungssteuerung kann diese `.exe`-Dateien blockieren. Dann die Programme freigeben lassen oder dem Teamlead als Blocker melden. Das Skript umgeht keine Blockade.

## 3. Arbeiten mit Rojo
- `rojo serve` starten und in Studio im Rojo-Plugin „Connect“ klicken – Änderungen in `src/` erscheinen sofort in Studio.
- `rojo build -o build/place.rbxl` baut eine Place-Datei ohne Studio.
- Selene braucht die Roblox-Standardbibliothek: `selene generate-roblox-std` einmal ausführen, falls Selene sie anmahnt.

## 4. Python-Umgebung (Asset-Skripte)
```
py -3.11 -m venv .venv
.venv/Scripts/python -m pip install -r tools/requirements.txt
.venv/Scripts/python -m pip install -r tools/requirements-3d.txt
```

## 5. Asset-Werkzeuge
- Blender 5.3 (im PATH als `blender`)
- FluidSynth 2.6.x (im PATH als `fluidsynth`), SoundFont liegt in `tools/audio/soundfonts/` (Git LFS)
- ffmpeg und SoX im PATH
- Inkscape (optional, für SVG-UI)

## 6. Git LFS
`git lfs install` einmal ausführen, dann `git lfs pull`.

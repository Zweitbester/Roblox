# Musikplan

> Gepflegt vom composer. Grundlage: `design/audio-style.md` (Abschnitte 3, 4, 5 Klasse G). Rendering in GitHub Actions (D-0028), Skripte in `tools/audio/music/`, Ergebnis in `assets/audio/music/`, Messwerte in `assets/audio/music/loops.json`. Asset-IDs trägt der Mensch nach dem Upload ein (Spalte leer).

Ziel je Stück: -16 LUFS integriert, True Peak höchstens -1 dBTP, OGG 128 kbps, 48 kHz. Loop = ganze Datei (Start 0, Ende Dateiende); Roblox `Sound.Looped = true`.

## Thema 1 – Wälder

| Datei | Ort / Situation | Stimmung | Tonart, Tempo | Länge | Instrumente | Skript (Seed) | Asset-ID |
|---|---|---|---|---|---|---|---|
| `mus_01_lindenrast.ogg` | Hauptstadt Lindenrast (Ebene 1) | warm, sicher, kein Schlagzeug | D-Dur-Pentatonik, 96 BPM | 32 Takte, 80 s | Flöte, Harfe, Nylon-Gitarre, Pizzicato, Pad, Celesta | `mus_01_lindenrast.py` (1101) | |
| `mus_01_wald.ogg` | Wald-Erkundung (Ebenen 2-9) | freundlich, später verwunschen (Phrase 3 Celesta-geführt) | D-Dur-Pentatonik, 96 BPM | 32 Takte, 80 s | Flöte, Gitarre, Harfe, Pizzicato, Celesta, Shaker, Holzblock | `mus_01_wald.py` (1102) | |
| `mus_01_boss_knorrmahd_p1.ogg` | Boss Knorrmahd, Phase 1 Erwachen | bedrohlich, schwer | d-Moll, Eb gegen A, 100 BPM | 32 Takte, 76,8 s | Cello-Ostinato, Pauke, Fagott, Pad | `mus_01_boss_knorrmahd.py` (1201) | |
| `mus_01_boss_knorrmahd_p2.ogg` | Phase 2 Brut | drängend | wie p1 | wie p1 | p1 + Tremolo-Streicher, Toms, Horn | gleiches Skript (1202) | |
| `mus_01_boss_knorrmahd_p3.ogg` | Phase 3 Zorn | wütend, voll | wie p1 | wie p1 | p2 + Horn-Melodie mit Streichern, Becken, Hi-Hat | gleiches Skript (1203) | |

## Hinweise für den Einbau (gameplay-programmer)
- Die drei Boss-Fassungen haben identische Länge und Taktgitter. Beim Phasenwechsel parallel starten (gleiche `TimePosition`) und per Lautstärke überblenden; Boss-Stinger (sound-designer) dabei, Musik um etwa 3 dB abgesenkt (audio-style.md Abschnitt 4).
- Wechsel Lindenrast/Wald an der Taktgrenze (96 BPM: Takt = 2,5 s) mit 2-4 s Überblendung.
- Nur ein Musik-Stream gleichzeitig aktiv (Ausnahme: kurze Überblendung).
- Hauptstadt ohne Schlagzeug, entsprechend audio-style.md Abschnitt 3.

## Offen
- Hörprüfung durch den Menschen nach dem CI-Render (Melodien und Mix sind ungehört).
- Dorf-Zustandsmusik (frei, bedroht, erobert, befreit) und Stücke weiterer Themen: später.

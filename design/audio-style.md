# Audio-Stil: Klangbild, Lautheit, Mix

> Stand 2026-12-21 · Tickets T-0021 (Teil Audio), T-0031 (Wald-SFX: Abschnitte 5a und 7a) · Quellen: `design/concept-brief.md`, `design/world/world-plan.md`, `design/world/themes/01-waelder.md` bis `10-hoelle.md`, `CLAUDE.md`
> Gepflegt von sound-designer (SFX, Mix) und composer (Musik-Umsetzung). Lizenzen: `design/audio/licenses.md`. Ereignis-Liste: Abschnitt 10, Übergabe an gameplay-programmer.

## 1. Grundsätze

1. **Verständlich vor schön.** Jede Spielinformation (Treffer erhalten/gegeben, Gefahr, Belohnung, Zustandswechsel) hat einen eigenen, unterscheidbaren Klang. Der Spieler hört, was passiert, auch ohne hinzusehen.
2. **Handy-Lautsprecher zuerst.** Kleine Lautsprecher geben unter ca. 250 Hz kaum etwas wieder. Erkennungsklänge liegen im Bereich 300 Hz bis 4 kHz. Tiefe Klänge (Boss, Gewitter, Erdbeben) brauchen Obertöne, damit sie auch ohne Basswiedergabe erkennbar bleiben.
3. **Ohrermüdung vermeiden.** Häufige Sounds sind kurz und leise. Seltene Sounds (Level-Up, Boss-Phase, Themen-Tor) sind markant und dürfen lauter sein.
4. **Eigene Gestaltung.** Klang entsteht per Synthese (Python, numpy) und Nachbearbeitung (SoX/ffmpeg). Keine fremden Samples ohne Lizenzeintrag. Keine generative KI für Audio ohne Freigabe des Menschen. Keine bekannten Melodien, Klänge oder Spielgeräusche anderer Spiele als Vorbild. Tonarten und Modi dienen nur als Tonmaterial. Rhythmen und Melodik sind eigen. Keine Nachbildung realer Volksmusik-Idiome oder Klischees ganzer Kulturen.
5. **Reproduzierbar.** Jeder Sound ist ein Rezept in `tools/audio/sfx/` mit festem Zufalls-Seed. Die OGG-Datei in `assets/audio/sfx/` ist das Ergebnis.
6. **Keine Gewalt-Überzeichnung.** Keine Schreie realer Menschen, keine Gore-Geräusche. Dämonik und Verfall entstehen über tiefe Flächen, Dissonanz und Metall. Die Altersfreigabe entscheidet der Mensch.

## 2. Gemeinsame Klangsignaturen (über alle 10 Themen gleich)

Themen färben nur **Ambience und Musik** sowie das Material der Schritte und Treffer. Diese Signaturen bleiben überall gleich, damit der Spieler sie wiedererkennt:

| Signatur | Bedeutung | Klangidee |
|---|---|---|
| Portal | Portal benutzt, Ziel wird geladen | Aufsteigender Sweep mit kurzem Schimmer, max. 2 s |
| Wegstein | Schnellreise frei oder genutzt | Heller, kurzer Glockenton mit Nachhall |
| Dorf-Warnung | Dorf wird erobert (10 s Vorwarnung, T-0013) | Zweitonige Sirene, eindringlich, 10 s Schleife, dann Ende-Ton |
| Themen-Tor | Tor zum nächsten Thema öffnet sich | Tiefer Mahlton, der in einen Akkord mündet |
| Boss-Stinger | Boss-Intro und Phasenwechsel | Tiefer Schlag mit Obertonschicht, max. 3 s |
| Level-Up / Stufenaufstieg | seltene Belohnung | Drei aufsteigende Töne mit Glitzer-Schwanz |

## 3. Klangbild je Thema

Die Musik-Angaben sind **Leitlinie für den composer**, keine Vorgabe für konkrete Melodien. Zeitangaben: Tag/Nacht gilt für die Themen-Ambience; Schwerpunkte sind Umgebungsklänge.

| Nr. | Thema | Ambience (Tag / Nacht) | Musik: Tonart, Tempo, Instrumente | Material der Schritte und Treffer |
|---|---|---|---|---|
| 1 | Wälder | Vogelrufe aus Sinusketten, leichter Wind, Blätterrauschen. Nacht: Grillen, fernes Käuzchen | D-Dur-Pentatonik, 96 BPM. Flöte, Nylon-Gitarre, Harfe, Pizzicato-Streicher, sparsam Pad | Holz, Laub, weich, warm |
| 2 | Seen | Wellenschlag mit langsamer Lautstärke-Schwebung, Nebelflächen. Nacht: tiefe Stille, Wasserplätschern | A-Dorisch, 84 BPM. Vibraphon, Celesta, Kalimba, Glasklang-Pads | Wasser-Plopp, Schilf-Rascheln, Fluss-Gluckern |
| 3 | Jungle | Insektenschwirren (Hochpass-Rauschen mit Schwebung), Tropfregen, ferne Trommeln als Zufallsfigur. Nacht: dichtes Zirpen | E-Phrygisch-Pentatonik, 110 BPM. Marimba, Holzperkussion, tiefe Trommeln, Stimmen-Pad (Ooh-Vokal synthetisch) | Holz knackt, Blätter, dumpf-feucht |
| 4 | Sumpf | Blubbern (Tief-Sweeps mit Zufallsstreuung), Froschrufe als AM-Synthese, Summen (Mücken) hoch. Nacht: Nebelwind | D-Moll mit Tritonus-Reibung, 66 BPM. Cello, Kontrabass, Tremolo-Streicher, Reed-Orgel, leise Glocke aus der Ferne | Schmatzen, tiefpass-gefiltert, nass |
| 5 | Berge | Böen (Rauschen mit 3–8 s Hüllkurve), ferner Steinschlag, Greifvogel-Ruf als Sweep. Nacht: Frostknacken | G-Mixolydisch, quartenbetont, 100 BPM. Horn, Pauke, Pizzicato, Glockenspiel-Akzente | Stein, Metall, trocken |
| 6 | Schnee | Blizzard (gefiltertes Rauschen, lange Böen), knirschende Schritte, hohe Glitzer-Sinus bei Eiskristallen. Stille-Zonen als bewusste Lücken | F-Lydisch, 72 BPM. Celesta, Spieluhr, Glockenspiel, Chor-Pad, Streicher-Tremolo, viel Raum | Schnee-Knirschen, Eis-Klirren, hell und hart |
| 7 | Wüste & Ruinen | Wüstenwind (hochpass-zischend, Sandkörner-Ticks), Hitze als tiefer Drone, Hall in Ruinen. Nacht: kalter, leerer Hall | C-Dorisch, 88 BPM. Kalimba, Marimba, Woodblock, Metallglocken, Pizzicato, Taiko-artige Schläge | Sand, Stein, trocken-körnig |
| 8 | Höhlen | Tropfen mit langem, synthetischem Hall, Echos, Fledermaus-Flattern (kurze Hochton-Sweeps), knackende Steine. Dunkelheit: nur Hall und Tropfen | B-Moll, wenige Töne, 70 BPM, viel Hall. Glasharmonika-Klang, Celesta-Akzente, tiefe Bass-Drone | Stein, Hall, hohl |
| 9 | Himmel | Wind in hohen Lagen, Chimes und Glöckchen als Zufallsfolge, Pfeifen von Vögeln, ferner Donner (Tiefpass, 1–3 s). Nacht: Sternen-Pings | C-Lydisch, hell, 104 BPM. Flöte, Harfe, Streicher-Flächen, heller Synth-Pad, selten Orchester-Akzent | Feder, Wind, leicht und hoch |
| 10 | Hölle | Glut-Knistern, tiefes Feuer-Dröhnen, Ketten-Klirren (Metall-Transienten), fernes Stampfen. Keine menschlichen Schreie | E-Phrygisch mit Tritonus-Schichtung, 120 BPM bei Boss. Taiko, Blechbläser-Cluster, Cello-Ostinato, Reed-Orgel verzerrt | Metall, Feuer, Schwefel-Knistern, schwer |

**Dörfer** tragen die Ambience ihres Themas und einen eigenen Layer (Feuer, Marktgeräusche, Werkstatt). Dieser Layer wird bei Zustand `erobert` ausgeblendet.

**Hauptstädte** sind ruhiger und wärmer als ihr Thema (Stadtgeräusche gedämpft, Musik-Schicht ohne Schlagzeug). Portal und Wegstein folgen den Signaturen aus Abschnitt 2.

## 4. Zustands- und Boss-Musik (Übergänge)

- **Zustand Dorf:** `frei` (neutral) → `bedroht` (tiefer Puls-Layer, Vorboten-Klang) → `erobert` (Dorf-Warnung einmalig, dann Hort-Drone der erobernden Familie als Layer) → `befreit` (Drone löst sich auf, Glocken, Akkord ruht). Überblendung 2–4 s, nie hart schneiden.
- **Boss-Ebene (x0):** eigene Musik-Schicht, Boss-Stinger zu Beginn und bei jedem Phasenwechsel (max. 3 s). Die Musik wird während des Stingers um ca. 3 dB abgesenkt (Ducking durch das Skript, gameplay-programmer).
- **Ruhe-Regel:** Ein Musikstück läuft nie über den Wechsel zu einer anderen Hauptstadt weiter, sondern wird an der Taktgrenze übergeblendet.

## 5. SFX-Klassen und Lautheitsziele

Messung: Peak am Sample-Maximum, RMS über die aktive Länge, Lautheit (LUFS) nach EBU R128 (ffmpeg `ebur128`). Die Ziele gelten für die Datei vor dem Roblox-Mix.

| Klasse | Beispiele | Länge (max.) | Varianten | Peak | Ziel | Zufällige Tonhöhe (PlaybackSpeed) |
|---|---|---|---|---|---|---|
| A Häufig | Schritte, Sammeln, Treffer erhalten | 0,5 s | 4 | −6 dBFS | RMS −20 dBFS | 0,95 bis 1,05 |
| B UI | Klick, Tab, Bestätigung, Fehler | 0,3 s | 1 bis 2 | −6 dBFS | RMS −22 dBFS | 0,98 bis 1,02 |
| C Kampf-Aktion | Schlag, Schuss, Zauber, Block | 1,2 s | 3 | −3 dBFS | RMS −18 dBFS | 0,92 bis 1,08 |
| D Gefahr | Gegner-Telegraph, Fallen-Warnung, Steinschlag-Warnung | 1,5 s | 1 bis 2 | −2 dBFS | RMS −16 dBFS | 1,00 (keine Streuung) |
| E Markant | Level-Up, Boss-Stinger, Themen-Tor, Eroberung/Befreiung, Portal | 3 s (Portal 2 s) | 1 | −1 dBFS | RMS −14 dBFS | 1,00 |
| F Umwelt-Loop | Ambience, Wind, Regen, Ruinenhall | 30 bis 60 s | – | −3 dBFS | −26 LUFS integriert | – |
| G Musik | Themen-Loop, Hauptstadt, Boss | 60 bis 120 s | – | −1 dBTP | −16 LUFS integriert | – |

**5a Untergruppe B-leise (Bq, seit T-0031):** Sehr häufige oder nebensächliche UI-Klänge (Fenster auf/zu, „Ressource fehlt“, Takt-Tick im Minispiel) sind um 4 dB leiser als Klasse B: Peak −10 dBFS, RMS −26 dBFS, Länge max. 0,3 s, 1 Variante, PlaybackSpeed 0,98 bis 1,02. Sie gehören in dieselbe SoundGroup `UI`. Begründung: Sie laufen bei jedem Fensterwechsel bzw. mehrmals pro Sekunde und dürfen nie die Kampf-Rückmeldung verdecken (Grundsatz 3).

**Regeln**
- Gefahr-Sounds (D) sind klanglich eindeutig: gleicher Klang nur für eine Gefahrenart. Die Varianz wird zugunsten der Erkennbarkeit gestrichen.
- Häufige Sounds (A, B) liegen immer unter den markanten (E). Die Klassen werden in der Lautheit gestaffelt, nicht nur über die Lautsprecherlautstärke.
- Gleichzeitig spielende Sounds im Kampf: höchstens 8 pro Klasse A und C (Skript-Limit, gameplay-programmer).

## 6. Automatische Prüfung je Datei

- Peak < 0 dBFS (Pflicht), Ziel laut Klasse (Toleranz ±1 dB).
- RMS bzw. LUFS im Zielbereich (Toleranz ±2 dB).
- Länge im Rahmen der Klasse.
- Anfang und Ende ohne Klick: Fade-in/-out 5 ms, Nulldurchgang.
- Loops (F, G): Naht ohne Klick, Crossfade 20 bis 50 ms oder Nulldurchgang an beiden Enden, geprüft durch Hören und Analyse der Nahtstelle.
- Handy-Vorhörtest: Datei mono, Hochpass 250 Hz und Tiefpass 6 kHz, dann Erkennbarkeit der Signatur prüfen. Das ist der Standard-Check für Klassen A bis D.
- Ergebnis je Datei in den Build-Log des Rezept-Skripts schreiben (Peak, RMS, LUFS, Länge).

## 7. Mix in Roblox

**SoundGroups (Struktur, verbindlich nach CLAUDE.md):**
- `Master` (Gesamtlautstärke, Ziel für Einstellungen)
  - `Musik` (Themen-Loops, Hauptstadt, Boss)
  - `Ambience` (Umwelt-Loops, Dorf-Layer)
  - `SFX` (Klassen A, C, D, E; Unterteilung nur wenn nötig)
  - `UI` (Klasse B)

**Effekte (Vorgabe, Feinwerte im Playtest):**
- `SFX`: CompressorSoundEffect leicht (Verhältnis etwa 3:1, Schwelle so, dass Kampf-Spitzen 3 bis 6 dB absenken). EqualizerSoundEffect: Mitten 2 bis 4 kHz etwas anheben (Präsenz auf dem Handy), Bass unter 80 Hz absenken, da er dort kaum hörbar ist.
- `Musik`: EqualizerSoundEffect ähnlich, Bass bleibt, aber nicht über 200 Hz pumpen.
- `Ambience` in Seen, Sumpf und Höhlen: ReverbSoundEffect (Höhlen, Ruinen, Hallräume) bzw. TremoloSoundEffect (Wasser, sanfte Schwebung). Ein Effekt je Ambience-Quelle, nicht stapeln.
- Höhlen und Ruinen: EchoSoundEffect nur für Tropfen und Schritte, nicht für Musik.
- Boss-Zone: Musik und Ambience über `Master` um 2 dB leiser, damit der Stinger trägt.

**Räumlich (3D):**
- Gegner-, Umwelt- und Treffer-Sounds als `Sound` an Part oder Attachment. `RollOffMode` Inverse (Standard), `RollOffMinDistance` 8 Studs (1 Feld bei `cellSize` 8, `world-plan.md`), `RollOffMaxDistance` 80 Studs (Planwert, im Playtest prüfen).
- Räumlich gespielte SFX als Mono-Dateien (Annahme: Roblox ortet Stereo nicht sauber, zu prüfen im Studio-Test).
- Ambience und Musik sind 2D (in der SoundGroup ohne Positions-Bezug). Sie stehen als Stereo bereit.

## 7a. Mix mit der neuen Audio-API (AudioPlayer, AudioEmitter, AudioListener, Wire)

Roblox empfiehlt für neue Projekte die Audio-API statt `Sound`/`SoundGroup`. Die Mix-Gruppen aus Abschnitt 7 bleiben fachlich gleich (Master, Musik, Ambience, SFX, UI); nur die Umsetzung ändert sich. Dies ist reine Vorgabe für den gameplay-programmer, kein Code. Eigenschaftsnamen und das Verhalten der Effekte sind vor der Umsetzung im Studio gegen die aktuelle Roblox-Dokumentation zu prüfen (offener Punkt 8).

**Bausteine und Entsprechung**

| Bisher | Neu | Aufgabe |
|---|---|---|
| `Sound` (Wiedergabe) | `AudioPlayer` (`AssetId`, `Looping`, `PlaybackSpeed`, `Volume`, `Play()`/`Stop()`) | spielt die Datei ab, hat nur einen Ausgang |
| `Sound` an Part/Attachment (3D) | `AudioPlayer` → `AudioEmitter` (als Kind des Parts/Attachments) | bringt das Signal an einen Ort in der Welt |
| Zuhörer (Kamera, implizit) | `AudioListener` (an der Kamera oder dem Charakterkopf) | nimmt alle Emitter in Reichweite auf, räumlich gemischt |
| Lautsprecher (implizit) | `AudioDeviceOutput` | gibt das Ergebnis aus |
| `SoundGroup` | `AudioFader` (Lautstärke der Gruppe) plus Effekt-Instanzen | eine Gruppe = ein Fader |
| `SoundEffect`s | `AudioCompressor`, `AudioEqualizer`, `AudioReverb`, `AudioEcho`, `AudioLimiter` u. a. | Effektkette zwischen Fadern |
| `SoundId`/`Parent`-Zuweisung | `Wire` (`SourceInstance` → `TargetInstance`) | verbindet jeden Ausgang mit einem Eingang |

**Gruppenbaum als Wire-Netz (Vorschlag)**

```
AudioFader "Master"  -> AudioDeviceOutput
  AudioFader "Musik"      -> Master     (Effekt: AudioEqualizer)
  AudioFader "Ambience"   -> Master     (je Ambience-Quelle höchstens ein Effekt, z. B. AudioReverb)
  AudioFader "SFX"        -> Master     (Effekte: AudioCompressor, AudioEqualizer)
  AudioFader "UI"         -> Master
```

Die Gruppen-Fader und Effekte entstehen einmal beim Start des Clients (z. B. im Ordner `SoundService.AudioMix`) und bleiben bestehen. Jeder Fader ist Ziel mehrerer Wires. Die Regler der Einstellungen (Abschnitt 9) setzen nur `Volume` der Fader.

**Wiedergabe 2D (Musik, Ambience, UI, Signaturen ohne Ortsbezug):** `AudioPlayer` → `Wire` → Gruppen-Fader. Kein Emitter, kein Listener. Beispiele: Level-Up, Fenster, Kauf, Wald-Ambience, Musik.

**Wiedergabe 3D (Gegner- und Treffer-Sounds, Sammeln, Werkbank):** `AudioPlayer` → `Wire` → `AudioEmitter` am Part/Attachment des Ereignisses. Ein einziger `AudioListener` an der Kamera → `Wire` → Fader `SFX`. So laufen alle räumlichen SFX durch dieselbe Kompressor-/EQ-Kette wie im bisherigen Entwurf. Der Emitter ersetzt `RollOffMode`/`RollOffMin/MaxDistance`: Entfernungsdämpfung des Emitters so einstellen, dass sie 8 Studs (voller Pegel) bis 80 Studs (unhörbar) entspricht (Werte aus Abschnitt 7, im Playtest prüfen). Räumliche Dateien bleiben Mono (Abschnitt 7).

**Einmal-Sounds:** Je Ereignis einen `AudioPlayer` (mit Emitter) erzeugen, `Play()`, am Ende der Datei (`Ended`) samt Wires zerstören, oder einen kleinen Pool je Klasse wiederverwenden. Das Limit „höchstens 8 gleichzeitig je Klasse A und C“ (Abschnitt 5) gilt unverändert, der Pool setzt es um.

**Zufall:** `PlaybackSpeed` des `AudioPlayer` wird je Klasse gestreut (Tabelle Abschnitt 5), Variante per Zufall aus der Liste in `design/audio/sound-list.md`.

**Ducking (Boss-Stinger):** `Volume` der Fader `Musik` und `Ambience` für die Dauer des Stingers um ca. 3 dB absenken (Abschnitt 4), danach über 0,5 s zurück.

**Zusammenspiel mit altem Stand:** Bis zur Umstellung bleiben Abschnitt 7 und die Zuordnung `SoundGroup` in `sound-list.md` gültig; die Spalte „Gruppe“ nennt in beiden Fällen dieselbe Gruppe.

## 8. Formate, Längen, Dateinamen

- **Format Upload:** WAV (PCM 16 Bit, 48 kHz, gleiche Kanalzahl wie die Vorschau-OGG). Roblox hat beim Upload OGG abgelehnt (Mensch, 2026-12-21). SFX-WAV liegen in `assets/audio/sfx/wav/`; die OGG-Dateien daneben bleiben Vorschau und Reserve. Größe: WAV ist rund zehnmal so groß wie OGG (alle anderen SFX zusammen etwa 3,2 MB, die 40-s-Ambience 7,3 MB), Upload-Grenzen beachten.
- **Bitrate Vorbis (nur OGG-Vorschau):** SFX (A bis E) etwa 96 kbps, Ambience und Musik etwa 128 kbps mono/stereo laut Klasse. Qualität vor Dateigröße, aber keine unnötig großen Dateien.
- **Längen:** siehe Tabelle Abschnitt 5. Gesamtlänge der Musik je Thema im Rahmen der Upload-Grenzen (offen, siehe Abschnitt 11).
- **Dateinamen:** ASCII, klein, ohne Umlaute und Leerzeichen, nach Muster
  - `sfx_<klasse>_<name>_<nn>.ogg` (z. B. `sfx_a_schritt_holz_01.ogg`)
  - `amb_<thema>_<tag|nacht>.ogg` (z. B. `amb_03_jungle_tag.ogg`)
  - `mus_<thema>_<name>.ogg` (z. B. `mus_05_berge_haupt.ogg`)
  - `sig_<signatur>.ogg` für die gemeinsamen Signaturen aus Abschnitt 2 (mit Varianten je Zustand: `sig_<signatur>_<nn>.ogg`)
  - Das Klassenkürzel im Namen ist der Buchstabe der Klasse in Kleinbuchstaben; B-leise trägt `b` (`sfx_b_fenster_auf_01.ogg`).
- **Ablage:** Rezepte in `tools/audio/sfx/`, Ergebnisse in `assets/audio/sfx/wav/` (Upload) und `assets/audio/sfx/` (OGG-Vorschau). Musik ist Sache des composer (`assets/audio/music/`).

## 9. Grenzen für Handy, Tablet und Konsole

- Keine Information allein über Klang: Jede Gefahr zusätzlich sichtbar (Symbol, Anzeige, Animation). Das ist Vorgabe für ui-ux-designer und gameplay-programmer.
- Einstellungen: Regler für Master, Musik, SFX, Ambience (ui-ux-designer). Standard für Ambience auf Handy leiser als auf PC.
- Keine Pegelspitzen über 0 dBFS. Übersteuerung ist auf kleinen Lautsprechern sofort hörbar.
- Ressourcen: höchstens zwei Ambience-Layer gleichzeitig am Ort, nur ein Musik-Stream aktiv. Häufige Sounds bleiben Klassen A und B.
- Touch: kein Klang, der nur nach Tastendruck erkennbar ist. Bestätigungen (UI) und Fehler (UI) haben jeweils eigene Klänge.

## 10. Ereignisse für die Bindungsliste (Vorschlag an gameplay-programmer)

| Ereignis | Klasse | Varianten | Hinweis |
|---|---|---|---|
| Spieler erhält Treffer | A | 4 | Schmerz-Ton tonal, nicht schreiend |
| Spieler teilt Treffer aus | C | 3 | Tonhöhe leicht nach Waffen-Typ |
| Gegner-Telegraph (Angriffswarnung) | D | 1 bis 2 | Eigener Klang je Gefahrenart |
| Gegner-Tod | C | 2 | Kurz, kein Nachhall |
| Blocken, Ausweichen | C | 2 | |
| Sammeln (Ressource) | A | 4 | Klang je Material-Familie (Holz, Erz, Kraut, Haut, Kristall) |
| Item aufnehmen (Seltenheit ab Rare) | E | 1 | Stufen nach Seltenheit, nicht nach Thema |
| Crafting-Schlag (Minispiel-Treffer) | C | 3 | Präzisions-Treffer heller als Fehlschlag |
| Crafting-Fehlschlag | B | 1 | Dumpf, nicht schrill |
| Handel: Kauf/Verkauf | B | 2 | Münzklang |
| UI-Klick, Tab, Bestätigung, Fehler | B | 1 bis 2 | Getrennt je Funktion |
| Level-Up | E | 1 | Signatur aus Abschnitt 2 |
| Wegstein frei geschaltet | E | 1 | Signatur Wegstein |
| Portal genutzt | E | 1 | Signatur Portal |
| Themen-Tor offen | E | 1 | Signatur Themen-Tor |
| Dorf-Warnung (Eroberung droht, 10 s) | D | 1 | Signatur Dorf-Warnung |
| Dorf erobert / befreit | E | 1 je Zustand | Zustandsübergang aus Abschnitt 4 |
| Boss-Intro und Phasenwechsel | E | 1 je Phase | Boss-Stinger |
| Sturz in Himmel-Ebenen (Absturz) | D | 2 | Pfeifen und Aufprall getrennt |
| Fall-Aufprall (Boden) | C | 2 | Material nach Untergrund |
| Eintritt ins Wasser / Eis / Sand | A | 4 je Material | Gilt für Schritte und Eintritt |

## 11. Offene Punkte

1. **Upload-Grenzen** (Größe, Länge, Anzahl Audio-Dateien, eventuelle Kosten) sind nicht verifiziert. Der Mensch prüft sie im Creator Hub vor dem ersten Upload. Danach werden die Längen aus Abschnitt 5 angepasst.
2. **Mono/Stereo bei 3D-Sounds** in Roblox: Annahme Mono für räumliche SFX. Im Studio-Test bestätigen.
3. **Upload-Format:** WAV wird angenommen, OGG wurde abgelehnt (erledigt, 2026-12-21). Offen: Ob WAV größere Ambience-Dateien (Musik, 60 bis 120 s) noch zulässt; im Zweifel kürzere Loops oder Mono.
4. **Lautheitsziele** nach Playtest auf echtem Handy (Mensch) nachziehen.
5. **Tonarten und Instrumente** der Themen: composer bestätigt oder ändert. Es gibt keine Melodien in diesem Dokument.
6. **Gewalt-Darstellung** und Altersfreigabe: Mensch entscheidet (Gore und Schrei-Ersatz sind ausgeschlossen, bis entschieden ist).
7. **Ereignisliste** (Abschnitt 10) mit gameplay-programmer abgleichen. `design/audio/sound-list.md` ist seit T-0031 angelegt (Asset-IDs trägt der Mensch nach dem Upload ein); Abgleich der Hooks mit dem gameplay-programmer steht aus.
8. **Audio-API:** Eigenschaftsnamen und Verhalten von `AudioPlayer`, `AudioEmitter` (Entfernungsdämpfung), `AudioListener`, `Wire` und der Effekt-Instanzen im Studio gegen die aktuelle Dokumentation prüfen, bevor Abschnitt 7a umgesetzt wird.
9. **Entscheidungen** mit Tragweite (Klassen-Lautheit, gemeinsame Signaturen) per Teamlead in `production/DECISIONS.md` eintragen.

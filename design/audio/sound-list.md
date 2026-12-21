# Sound-Liste

> Stand 2026-12-21 · Ticket T-0031 (Wald-SFX) und T-0046 (Teilmenge) · Pflege: sound-designer. Asset-IDs traegt der Mensch nach dem Upload ein.
> **Upload als WAV** aus `assets/audio/sfx/wav/<Dateiname>.wav` (PCM 16 Bit, 48 kHz, gleicher Pegel wie die OGG; Roblox hat OGG abgelehnt). Die Spalte „Datei“ nennt den Namen der OGG-Vorschau; hochgeladen wird die gleichnamige `.wav`.
> Quelle der Dateien: Rezepte in `tools/audio/sfx/`, Ergebnisse in `assets/audio/sfx/` (OGG) und `assets/audio/sfx/wav/` (WAV). Mess-Log: `tools/audio/sfx/build-log.md`. Klassen, Lautheit, Gruppen: `design/audio-style.md`.
> Alle Klaenge sind eigene Synthese (numpy/scipy), keine Fremd-Samples, keine KI.

**Spalten.** Gruppe = Mix-Gruppe (Abschnitt 7/7a). PlaybackSpeed = zufaellige Streuung im Code je Wiedergabe. Raum = 3D (an Part/Attachment, Mono) oder 2D (nur Spieler, ueber Gruppe). Asset-ID: leer lassen, bis der Mensch hochgeladen hat (`rbxassetid://...`).

| Ereignis | Datei | Kl. | Gruppe | Raum | PlaybackSpeed | Laenge s | Bindung (Hook im Code) | Asset-ID |
|---|---|---|---|---|---|---|---|---|
| Ambience Waelder Tag (Loop, 2D, Gruppe Ambience) | `amb_01_waelder_tag.ogg` | F | Ambience | 2D (Stereo) | - | 40.00 | Ebenen 1-10 des Themas Waelder bei Tag; Ebenenwechsel per Ueberblendung 2-4 s (Abschnitt 4). Nacht-Fassung folgt (T-0046/Folgeticket). | |
| Spieler trifft im Nahkampf (HitLanded) | `sfx_c_treffer_nah_01.ogg` | C | SFX | 3D (Mono) | 0,92-1,08 | 0.42 | CombatService `HitLanded` (Spieler ist Angreifer), Nahkampf-Waffe oder Basisangriff ohne Fernwaffe. Position: Ziel. | |
| 〃 | `sfx_c_treffer_nah_02.ogg` | C | SFX | 3D (Mono) | 0,92-1,08 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_c_treffer_nah_03.ogg` | C | SFX | 3D (Mono) | 0,92-1,08 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| Spieler trifft mit Bogen/Armbrust (HitLanded) | `sfx_c_treffer_fern_01.ogg` | C | SFX | 3D | 0,92-1,08 | 0.47 | `HitLanded`, Waffe Bogen/Armbrust (Item `ammo` gesetzt) oder Fernkampf-Skill. Position: Ziel. | |
| 〃 | `sfx_c_treffer_fern_02.ogg` | C | SFX | 3D | 0,92-1,08 | 0.47 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_c_treffer_fern_03.ogg` | C | SFX | 3D | 0,92-1,08 | 0.47 | wie Variante 01 (zufaellig waehlen) | |
| Zauber/Stab trifft (HitLanded, Magiefokus) | `sfx_c_magie_01.ogg` | C | SFX | 3D | 0,92-1,08 | 0.97 | `HitLanded`, Waffe mit `magicFocus` (Stab) oder Magie-Skill; ebenso Zauber-Cast (`SkillUsed`) ohne Trefferziel. Position: Ziel bzw. Spieler. | |
| 〃 | `sfx_c_magie_02.ogg` | C | SFX | 3D | 0,92-1,08 | 0.97 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_c_magie_03.ogg` | C | SFX | 3D | 0,92-1,08 | 0.97 | wie Variante 01 (zufaellig waehlen) | |
| Spieler erhaelt Treffer (PlayerHurt) | `sfx_a_treffer_erhalten_01.ogg` | A | SFX | 2D | 0,95-1,05 | 0.37 | CombatService `PlayerHurt` (nur der betroffene Client, 2D). Nicht bei jedem Tick eines Dauerschadens. | |
| 〃 | `sfx_a_treffer_erhalten_02.ogg` | A | SFX | 2D | 0,95-1,05 | 0.37 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_treffer_erhalten_03.ogg` | A | SFX | 2D | 0,95-1,05 | 0.37 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_treffer_erhalten_04.ogg` | A | SFX | 2D | 0,95-1,05 | 0.37 | wie Variante 01 (zufaellig waehlen) | |
| Vorwarnung Kreis/Flaeche (Telegraph) | `sfx_d_telegraph_flaeche_01.ogg` | D | SFX | 3D | 1,00 | 0.97 | CombatService `Telegraph` mit Kreis oder Zone (`Telegraph.circle`, `Telegraph.zone`): Stampfer, Sporenwolke, Wurzelruf, Brutwelle. Beim Start der Vorwarnung einmal abspielen, Position: Mittelpunkt. | |
| Vorwarnung Linie/Ansturm (Telegraph) | `sfx_d_telegraph_linie_01.ogg` | D | SFX | 3D | 1,00 | 1.02 | `Telegraph` mit Linie (`Telegraph.line`): Keilerstoss/Ansturm. Position: Gegner. | |
| Vorwarnung Einzelziel/Sprung (Telegraph) | `sfx_d_telegraph_einzel_01.ogg` | D | SFX | 3D | 1,00 | 0.77 | `Telegraph` fuer Einzelziel ohne Flaeche: Sprung (`leap`), Sturzflug (`dive`), Hinterhalt (`ambush`), Wurzelhieb. Position: Gegner. | |
| Gegner stirbt (TargetDied) | `sfx_c_gegner_tod_01.ogg` | C | SFX | 3D | 0,92-1,08 | 0.52 | CombatService `TargetDied` (Gegner). Variante 02 bevorzugt fuer Pilz-/Geisterfamilien (Sporling, Glühwisp). | |
| 〃 | `sfx_c_gegner_tod_02.ogg` | C | SFX | 3D | 0,92-1,08 | 0.52 | wie Variante 01 (zufaellig waehlen) | |
| Boss-Intro (01), Phase 2 (02), Phase 3 (03) | `sig_boss_stinger_01.ogg` | E | SFX | 2D | 1,00 | 2.87 | Intro (Kampfbeginn) (BossService) | |
| 〃 | `sig_boss_stinger_02.ogg` | E | SFX | 2D | 1,00 | 2.87 | Wechsel Phase 1 zu 2 (BossService) | |
| 〃 | `sig_boss_stinger_03.ogg` | E | SFX | 2D | 1,00 | 2.87 | Wechsel Phase 2 zu 3 (BossService) | |
| Sammeln Holz (Gather erfolgreich) | `sfx_a_sammeln_holz_01.ogg` | A | SFX | 3D | 0,95-1,05 | 0.42 | GatherService, erfolgreiches Sammeln, Linie `wood`. Position: Sammelstelle. | |
| 〃 | `sfx_a_sammeln_holz_02.ogg` | A | SFX | 3D | 0,95-1,05 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_holz_03.ogg` | A | SFX | 3D | 0,95-1,05 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_holz_04.ogg` | A | SFX | 3D | 0,95-1,05 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| Sammeln Erz | `sfx_a_sammeln_erz_01.ogg` | A | SFX | 3D | 0,95-1,05 | 0.47 | Sammeln, Linie `ore`. | |
| 〃 | `sfx_a_sammeln_erz_02.ogg` | A | SFX | 3D | 0,95-1,05 | 0.47 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_erz_03.ogg` | A | SFX | 3D | 0,95-1,05 | 0.47 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_erz_04.ogg` | A | SFX | 3D | 0,95-1,05 | 0.47 | wie Variante 01 (zufaellig waehlen) | |
| Sammeln Kraut | `sfx_a_sammeln_kraut_01.ogg` | A | SFX | 3D | 0,95-1,05 | 0.44 | Sammeln, Linie `herb`. | |
| 〃 | `sfx_a_sammeln_kraut_02.ogg` | A | SFX | 3D | 0,95-1,05 | 0.44 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_kraut_03.ogg` | A | SFX | 3D | 0,95-1,05 | 0.44 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_kraut_04.ogg` | A | SFX | 3D | 0,95-1,05 | 0.44 | wie Variante 01 (zufaellig waehlen) | |
| Sammeln Kristall | `sfx_a_sammeln_kristall_01.ogg` | A | SFX | 3D | 0,95-1,05 | 0.52 | Sammeln, Linie `crystal`. | |
| 〃 | `sfx_a_sammeln_kristall_02.ogg` | A | SFX | 3D | 0,95-1,05 | 0.52 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_kristall_03.ogg` | A | SFX | 3D | 0,95-1,05 | 0.52 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_a_sammeln_kristall_04.ogg` | A | SFX | 3D | 0,95-1,05 | 0.52 | wie Variante 01 (zufaellig waehlen) | |
| Minispiel: Treffer im Kern (craft.mg.hit.core) | `sfx_c_werkbank_kern_01.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.62 | CraftMinigameView, Schlag mit `detail.hit == "core"`. | |
| 〃 | `sfx_c_werkbank_kern_02.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.62 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_c_werkbank_kern_03.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.62 | wie Variante 01 (zufaellig waehlen) | |
| Minispiel: Treffer in der Zone (hit.zone) | `sfx_c_werkbank_zone_01.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.42 | Schlag mit `detail.hit == "zone"`. | |
| 〃 | `sfx_c_werkbank_zone_02.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| 〃 | `sfx_c_werkbank_zone_03.ogg` | C | SFX | 3D (Station) oder 2D | 0,92-1,08 | 0.42 | wie Variante 01 (zufaellig waehlen) | |
| Minispiel: daneben/knapp (hit.near, hit.miss) | `sfx_b_werkbank_fehl_01.ogg` | B | UI | 2D | 0,98-1,02 | 0.30 | Schlag mit `detail.hit == "near"` oder `"miss"`. | |
| Minispiel: Pendel-Takt (leise, B-leise) | `sfx_b_werkbank_takt_01.ogg` | B-leise | UI | 2D | 0,98-1,02 | 0.14 | Pendel-Takt: bei jedem Umkehrpunkt des Zeigers; Einstellung zum Abschalten empfohlen. | |
| Kauf beim Haendler (Handel) | `sfx_b_kauf_01.ogg` | B | UI | 2D | 0,98-1,02 | 0.30 | VendorWindowView: Kauf vom Server bestaetigt. | |
| Verkauf an Haendler (Handel) | `sfx_b_verkauf_01.ogg` | B | UI | 2D | 0,98-1,02 | 0.30 | VendorWindowView: Verkauf vom Server bestaetigt. | |
| Fenster oeffnet (WindowManager opened) | `sfx_b_fenster_auf_01.ogg` | B-leise | UI | 2D | 0,98-1,02 | 0.22 | WindowManager: Fenster geoeffnet (`opened`). | |
| Fenster schliesst (WindowManager closed) | `sfx_b_fenster_zu_01.ogg` | B-leise | UI | 2D | 0,98-1,02 | 0.20 | WindowManager: Fenster geschlossen (`closed`), auch durch Esc/Zurueck. | |
| SkillRejected noResource u. a. (leise) | `sfx_b_ressource_fehlt_01.ogg` | B-leise | UI | 2D | 0,98-1,02 | 0.28 | SkillService `SkillRejected` mit `code == "noResource"` (Wut/Energie/Mana fehlt); spaeter auch Material fehlt beim Herstellen. Hoechstens einmal je 0,5 s. | |
| Stufenaufstieg (LevelUp) | `sig_levelup.ogg` | E | SFX | 2D | 1,00 | 2.62 | CombatService `LevelUp` (2D, nur der Spieler). Gruppe SFX. | |
| Skill-Rangaufstieg (RankUp, SkillService) | `sfx_c_skill_rang_01.ogg` | C | SFX | 2D | 0,92-1,08 | 0.82 | SkillService `SkillRankUp` bzw. `SkillClient.onRankUp` (2D, nur der Spieler). | |

## Hinweise fuer die Bindung

- Varianten (`_01` bis `_nn`) per Zufall waehlen, die gleiche Variante nicht zweimal hintereinander.
- Boss-Stinger: je Phase genau eine Datei (keine Zufallswahl).
- Gefahr-Sounds (Klasse D): keine PlaybackSpeed-Streuung. Die Dateien sind 0,75 bis 1,0 s lang; bei laengeren Vorwarnungen (Boss, 1,2 bis 1,5 s) einmal zu Beginn spielen, nicht wiederholen.
- Gleichzeitig hoechstens 8 Sounds der Klassen A und C (Skript-Limit).
- Zusaetzlich gilt weiterhin: keine Information nur ueber Klang (Abschnitt 9).

## Noch nicht vertont (bewusst ausserhalb T-0031)

Portal, Wegstein, Dorf-Warnung, Themen-Tor, Dorf erobert/befreit, Item-Fund ab Rare, Block/Ausweichen, Haut-Sammeln, Sturz/Fall-Aufprall, Schritte, Wald-Ambience Nacht, UI-Klick/Tab/Bestaetigung/Fehler, Alchemie- und Runen-Minispiel, Erfolgs-/Qualitaetsklang beim Herstellen, Legendaer-Klasse.

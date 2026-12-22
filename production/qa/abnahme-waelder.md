# Abnahmebericht Wälder (Phase 2, erster spielbarer Abschnitt)

Ticket: T-0032. Stand der Vorlage: 2026-12-22 (Commit 231daf3). Leitfaden: `production/qa/playtest-waelder.md`.
Spalte Status: **S** = statisch geprüft (Skript/Abgleich, ohne Studio), **T** = Studio-Test (zuletzt 848 bestanden laut Backlog, vom Menschen bzw. in Studio gemeldet), **P** = Playtest offen (Schritt im Leitfaden: K = Kurzfassung, A bis G = voller Durchlauf), **–** = nicht Teil / später. Die Spalte „Ergebnis Playtest“ füllt der Mensch nach dem Durchlauf aus (bestanden / nicht bestanden / nicht geprüft).

## 1. Gesamtergebnis (vorläufig)
| Bereich | Stand |
|---|---|
| Studio-Tests | 848 bestanden (Backlog T-0051), CI grün für 231daf3; für diesen Bericht nicht neu ausgeführt |
| Statische Prüfungen (2026-12-22 neu ausgeführt) | `check_levels.py`: 10 Ebenen und Testwelt OK; `check_balance_data.py`: bestanden; `tools/qa/check_waldwelt.py`: in Ordnung (1293 Lokalisierungsschlüssel) |
| Gefundene Fehler | B-0001 bis B-0003 (je Mittel) in T-0037 behoben, Playtest-Bestätigung offen. Erster Playtest (2026-12-20, `playtest-waelder-ergebnis.md`): Punkte in T-0038 bis T-0041 umgesetzt, T-0042 und T-0043 zurückgestellt; die Umsetzung ist im Spiel noch nicht bestätigt |
| Freigabe Phase 2 | **offen**: Abnahme-Playtest steht aus; Audio nicht eingebaut (T-0047); Befunde in Abschnitt 4 |

## 2. Akzeptanzkriterien je Ticket

### T-0017 Charakter (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Formeln (Attribute, Stufen, XP, abgeleitete Werte) gegen Spec-Tabellen | T | Tests Character*, Progression | – |
| Prüfungen fehlerfrei | S, T | `check_balance_data.py` bestanden | – |
| Charaktererstellung auf Touch, Maus, Gamepad | P | Leitfaden K1, A1, Teil G | |

### T-0018 Kampf-Kern (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Schadensformeln (Treffer, Streif, Krit, Schutz) | T | CombatRules.spec | – |
| Server prüft Reichweite, Sichtlinie, Abklingzeit, Rate | T, P | CombatRules/CombatTargeting.spec; Sichtlinie nur in Welt: Leitfaden B1 | |
| Playtest-Schritt | P | Leitfaden K1, B1 | |

### T-0019 Skills (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Punkte- und Rangregeln (seit T-0041: Gedächtnis, Rang durch Einsatz) | T | Skill*.spec | – |
| Bedienung auf allen Geräten (Leiste, Bogen, Gamepad-Slots) | P | Leitfaden B2, Teil G | |

### T-0025 Zehn Wald-Ebenen und Lindenrast
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Alle Ebenen bestehen `checkRules` | S, T | `check_levels.py` alle 10 OK; Studio-Tests | – |
| Bauen unter Budget (Instanzen) | S, P | ohne Deko zusammengefasst 142 bis 658; mit Deko rund 11 700 Instanzen in der Welt (Teamlead, Handoff T-0051b); Handy-Leistung Ebene 2 und 6 offen | K3 |
| Jede Ebene unterscheidet sich in mindestens 3 Aspekten | S | `design/levels/wald-ebenen.md` (Unterschiede je Ebene) | Teil C: Eindruck |
| Playtest-Weg je Ebene beschrieben | S | `wald-ebenen.md`, Handoff T-0025 | Teil C |
| Alle Ebenen erreichbar (Start nach `>`) | S | `check_levels.py` „erreichbar“ | Teil C |

### T-0026 Wald-Kit, Gegner, Boss als Modelle
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Skripte reproduzierbar, Budget, eigene Gestaltung | S, P | Kit-, Deko-, Gegner- und Bossmodelle im Spiel (T-0048 bis T-0052); Optik: Leitfaden K1, K5, Teil C | |

### T-0027 Wald-Gegner und Boss
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Phasenwechsel und Skalierung (Studio-Tests) | T | BossRules.spec (17), ForestRules.spec, ThreatTable, RegenRules, DeathRules, AbilityRules | – |
| 10 Gegnertypen mit Verhalten, Spawns über `M`/Horte | S, P | Arten und Zonen bekannt; B-0002 behoben (T-0037), Bestätigung in Teil C | |
| Aggro, Gruppen-Aggro, Unterbrechen, Vorwarnung | P | Leitfaden K1, K4, B1 | |
| Regeneration erst 5 s nach Kampf, keine Roblox-Heilung | P | Leitfaden B1 | |
| Boss: 3 Phasen, 3 s Unverwundbarkeit, Brutwelle, Rindenhaut | P | Leitfaden K5 (Rindenhaut ohne Anzeige) | |
| Skalierung nach Gruppengröße (D-0009) | T, P | BossRules.spec; Gruppe: Leitfaden Teil D (optional) | |
| Themen-Tor öffnet nach Sieg, Respawn | P | Leitfaden K5 | |
| Todesregeln D-0021 (Ebenen 1-10 ohne Strafe, Wiedererscheinen) | T, P | DeathRules.spec; Leitfaden Teil E | |
| `monsterXp` nach `baseXp × Stufe^xpLevelExponent` | T | CombatRules.spec | – |

### T-0028 Klassen-System (Logik) und T-0034 UI
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Regeln (Rang, Seltenheit, Kombination, Weitergabe) | T | Class*.spec (382 bei Abnahme T-0028, 500 bei T-0034) | – |
| Legendäre Klassen nur als Datenhaken | S | `grantLegendary` vorhanden, kein Weltzustand | – |
| Profil-Migration | T | ProfileMigrations.spec (v5, v6) | – |
| Klassenfenster (Wahl, Ränge, Kombination mit Bestätigung, Buch, Training) | P | Leitfaden B3 | |
| Bedienung Touch, Maus, Gamepad, Emulator | P | Leitfaden Teil G | |
| Testbefehle in den Handoffs (`require` in der Befehlsleiste) | – | Funktionen existieren, aber die Befehlsleiste lädt Module vermutlich getrennt vom Spiel (nicht nachgeprüft); Leitfaden nutzt ein Testhelfer-Script | – |

### T-0033 Klasse im Kampf
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Bonus-Einrechnung (Attribute, LP, Rüstung, Passive) | T | CharacterRules/CombatRules.spec, Klassen-Tests | – |
| Neue Skill-Wirkungen (Raserei, Verschwinden, Dornenfalle, …) | T, P | Spec; Wirkung in der Welt: Leitfaden B3 (Stichprobe) | |

### T-0029 Crafting
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Qualitätsformel `E = 0,8 × M + B + K`, Katalysator, Ruhiger Modus | T | CraftRules.spec (33) | – |
| Rezeptprüfung und Tausch ohne Duplikate | T | CraftRules/CraftSession.spec | – |
| Plausibilität der Eingaben | T | CraftSession.spec | – |
| Migration v5 auf v6 | T | ProfileMigrations.spec | – |
| Minispiel im Playtest (ein Finger genügt, faire Zone) | P | Leitfaden A3 | |
| Werkbänke erreichbar | S, P | B-0001 behoben (T-0037), Bestätigung A3 | |
| Bedienung Handy/Gamepad | P | Leitfaden Teil G | |

### T-0030 Inventar, Gold, Händler
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Kauf/Verkauf und Gold, keine Duplikate | T | InventoryRules, MerchantRules, VendorTrade.spec | – |
| Kontor-Kategorien 10 | S | `check_balance_data.py` bestanden | – |
| Händler in Lindenrast mit festem Bestand | S, P | Händlerin Feld 44/14 frei; B-0003 behoben (nur Ebene 1) | |
| Inventar-UI, Ausrüsten, Vergleich | P | Leitfaden A1 (Ausrüstung ohne Kampfwirkung, Abschnitt 4) | |
| Speichern von Inventar, Gold, Ausrüstung | P | Leitfaden Teil F | |

### T-0031 Texte, Tutorial, Musik, Sounds
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Texte de/en vollständig | S | `check_waldwelt.py`: 1293 Schlüssel, in Ordnung; Gegner-Beschriftung im Spiel nutzt die Id statt der Texte (Abschnitt 4) | – |
| Tutorial-Ablauf im Spiel | – | nur Texte (`tutorial.json`), kein Code; nicht prüfbar | nicht bewertet |
| Musik, Wald-SFX, Lautheit, Lizenzen | – | Audio erzeugt (T-0031), nicht eingebaut (T-0047) | nicht bewertet |

### T-0035 Starterbonus
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Bonus fällt bis Ebene 10 auf 0, Prüfskript grün | S, T | `check_balance_data.py`; Progression.spec | – |
| Zeit je Stufe ohne Sprung (Simulation) | S | `tools/balance/` Simulation laut Ticket (Prüfskript grün) | Gefühl: Leitfaden B1.4 |

### T-0036 Materialquellen: Sammeln und Veredeln
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Legendenzeichen `G`, Zonen, Testwelt | T, S | LevelParser/GatherRules.spec; `check_levels.py` (jedes `G` in einer Zone) | – |
| Sammeln mit Startwerkzeug (2 s, 2-4 Stück, 180 s Erneuerung, Haltbarkeit) | T, P | GatherActionRules.spec; Leitfaden A2 | |
| Sammelstellen in allen 10 Ebenen, nicht im Gang | S, P | `check_levels.py`; Gang-Prüfung: Leitfaden Teil C | |
| Veredeln Rohstoff zu Zwischenprodukt 1 : 1 | T, P | GatherActionRules.spec; Leitfaden A3 | |
| Neuer Charakter: Sammeln, Veredeln, Herstellen (Gesamtkette) | P | Leitfaden A2, A3 | |
| Ohne Leder: nur Schild/Kopfbedeckung (Häute fehlen) | – | Häute kommen von Gegnern, noch nicht umgesetzt | nicht bewertet |

### T-0038 bis T-0045 (aus dem ersten Playtest, Klassen-Skills)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Esc/B schließt oberstes Fenster, Chat frei, EXP-Leiste | T, P | WindowStack/WindowLayout/ExpBarRules.spec; Leitfaden K1, A1 | |
| Werkzeugprüfung vor dem Sammeln | T, P | GatherActionRules.spec; Leitfaden A2 | |
| Wut/Energie/Mana, Rang durch Einsatz, Gedächtnispunkte | T, P | SkillProgress/SkillRules/SkillCast/SkillView.spec; Leitfaden K1, B2 | |
| Profil-Migration v6 auf v7 | T | ProfileMigrations.spec | – |
| Klassen-Skills: Namen, „ab Rang n“, Belegen im Klassenfenster | T, P | ClassSkillView/ClassSkillStatus.spec; Leitfaden B3 | |

### T-0048 bis T-0053 (Modelle, Tor, Ebenenwechsel)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Ein Portal, ein Themen-Tor | T, P | KitImporter.spec; Leitfaden A1, K5 | |
| Kein Weg am geschlossenen Tor vorbei | S, P | `check_levels.py` (check_gate); Leitfaden K5 | |
| Offen und zu unterscheidbar | T, P | GateView.spec; Leitfaden K5 | |
| 10 Gegner und Boss mit Modell und Animation | T, P | MonsterVisualRules/MonsterView.spec; alle IDs in `monsterVisuals.json`; Leitfaden K5, Teil C | |
| Dekoration je Ebene | T, P | DecorRules/ForestDecorator.spec; Leitfaden K3, Teil C | |
| Wechsel n nach n+1 und zurück | T, P | LayerExits/LayerArrival.spec; Leitfaden K2, Teil C | |
| Kein Herausfallen, Kämpfen und Sammeln am Rand | T, P | EdgeWalls.spec; Leitfaden K4 | |
| Zwei Spieler in verschiedenen Ebenen | P | Leitfaden K6 | |
| Sichere Ankunft an den Ausgängen | S, P | `check_levels.py` (check_arrivals); Leitfaden K2 | |

## 3. Abweichungen Handoff gegen Code (statisch)
| Prüfpunkt | Ergebnis |
|---|---|
| Befehle `grantXp`, `grantQuestPoints`, `grantGold`, `grantStack`, `grantKp`, `learnRecipe`, `allocate`, `PlayerData.get` | Funktionen vorhanden, Signaturen passen (für den Testhelfer abgeglichen, nicht in Studio ausgeführt) |
| Stapel-Ids `raw.ore.1`, `mid.bar.1`, `catalyst.II.1`, `book.class.magier#rare` | gemäß `ItemCatalog` (Schema), Katalysatoren I, II, III in `consumables.json` |
| Rezept-Id `heavy.chest.t2.1` | Schema `<Familie>.t<Stufe>.<Index>` passt (`recipes.json`) |
| Gold in Handoffs T-0028/T-0034 (`d.gold = 500`) | gleiches Feld wie `InventoryService.grantGold` (`data.gold`) |
| Handoff T-0030: „Händlerin 4 Felder östlich vom Start“ | überholt: seit T-0037 steht sie in Lindenrast auf Feld 44/14 (Nordost) |
| Handoffs mit `buildLayer` n (T-0050, T-0052) | überholt: `buildTheme` 1 baut alle 10 Ebenen; Wechsel zum Testen über `DevTravelLayer` |
| Gegnerzonen `layerMonsters.json` | seit T-0037 neu erzeugt (Hüllrechtecke), jedes `M` in Zone oder Hort, Mischung je Ebene wie im Design |
| Position von Händlerin/Werkbänken | `layerNpcs.json` (Felder), `position` in `vendors.json`/`craftingMvp.json` entfällt |
| Ebene 1: 7 `M`, Zonen 3 + 2 + 2 | stimmt |

## 4. Offene Punkte für den Teamlead
1. Abnahme-Playtest durch den Menschen ausstehend (Kurzfassung 25 bis 30 Minuten, voller Durchlauf 75 bis 90); danach Spalte „Ergebnis Playtest“ füllen.
2. B-0001 bis B-0003: Playtest-Bestätigung offen.
3. Audio (T-0047) fehlt, im Playtest nicht bewertet.
4. Befunde aus dem Code-Lesen (statisch, ohne Bugreport; bitte entscheiden, ob Ticket oder bekannte Grenze):
   - Ausrüstung ohne Kampfwirkung: `src/shared/CombatRules.luau` Zeile 326 (Waffenschaden aus Charakterstufe) und 347 (`armor = 0`); `InventoryService.getEquipment` (Zeile 188) hat keinen Aufrufer. Betrifft auch die Boss-Kalibrierung, die Rüstung annimmt.
   - Heiltränke nicht benutzbar: kein Remote zum Verbrauchen in `src/shared/RemoteDefinitions.luau`; die Boss-Kalibrierung nimmt Tränke an.
   - Statpunkte nicht verteilbar: Remote `AllocateStats` vorhanden, kein Aufrufer in `src/client`.
   - Gegner-Beschriftung zeigt die Id statt Lokalisierung: `src/server/CombatService.luau` Zeile 424.
   - Hornkeiler-Ansturm (Vermutung): `src/server/MonsterAbilities.luau` ab Zeile 261 (`runCharge`) stoppt nur an Wänden, nicht vor Spielern, und läuft die volle Länge.
5. Ungeprüft: Hochformat Crafting, Skript-Warnungen (`--!strict`) in Studio, Training mit zwei Spielern, Boss-Gruppenskalierung, Leistung auf echtem Handy.

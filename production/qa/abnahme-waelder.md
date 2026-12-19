# Abnahmebericht Wälder (Phase 2, erster spielbarer Abschnitt)

Ticket: T-0032. Stand der Vorlage: 2026-12-19. Leitfaden: `production/qa/playtest-waelder.md`.
Spalte Status: **S** = statisch geprüft (Skript/Abgleich, ohne Studio), **T** = Studio-Test (659 bestanden, vom Menschen gemeldet), **P** = Playtest offen (Schritt im Leitfaden), **–** = nicht Teil / später. Die Spalte „Ergebnis Playtest“ füllt der Mensch nach dem Durchlauf aus (bestanden / nicht bestanden / nicht geprüft).

## 1. Gesamtergebnis (vorläufig)
| Bereich | Stand |
|---|---|
| Studio-Tests | 659 bestanden, 0 fehlgeschlagen (Mensch); CI grün |
| Statische Prüfungen | `check_levels.py`: 10 Ebenen OK; `check_balance_data.py`: bestanden; `tools/qa/check_waldwelt.py`: grün (947 Lokalisierungsschlüssel de/en vollständig, Platzhalter gleich, Gegnerarten bekannt, jedes `M` in einer Zone oder einem Hort, `layerNpcs.json`: Ids bekannt, Felder frei, nur Ebene 1) |
| Gefundene Fehler | B-0001, B-0002, B-0003 (je Mittel): alle in T-0037 behoben, Status „behoben, Playtest-Bestätigung offen“ |
| Freigabe Phase 2 | **offen**: Playtest steht aus; T-0026 (Modelle) und T-0031 (Audio) fehlen; Playtest-Bestätigung für B-0001 bis B-0003 |

## 2. Akzeptanzkriterien je Ticket

### T-0017 Charakter (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Formeln (Attribute, Stufen, XP, abgeleitete Werte) gegen Spec-Tabellen | T | Tests Character*, Progression | – |
| Prüfungen fehlerfrei | S, T | `check_balance_data.py` bestanden | – |
| Charaktererstellung auf Touch, Maus, Gamepad | P | Leitfaden A1, Teil G | |

### T-0018 Kampf-Kern (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Schadensformeln (Treffer, Streif, Krit, Schutz) | T | CombatRules.spec | – |
| Server prüft Reichweite, Sichtlinie, Abklingzeit, Rate | T, P | CombatRules/CombatTargeting.spec; Sichtlinie nur in Welt: Leitfaden B1 | |
| Playtest-Schritt | P | Leitfaden B1 | |

### T-0019 Skills (Phase 1)
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Punkte- und Rangregeln | T | Skill*.spec | – |
| Bedienung auf allen Geräten (Leiste, Bogen, Gamepad-Slots) | P | Leitfaden B2, Teil G | |

### T-0025 Zehn Wald-Ebenen und Lindenrast
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Alle Ebenen bestehen `checkRules` | S, T | `check_levels.py` alle 10 OK; Studio-Tests | – |
| Bauen unter Budget (Instanzen) | S | zusammengefasst 142 bis 658, einzeln 4888 bis 7441 (Budget 5000 zusammengefasst) | Teil C: Output-Zeile |
| Jede Ebene unterscheidet sich in mindestens 3 Aspekten | S | `design/levels/wald-ebenen.md` (Unterschiede je Ebene) | Teil C: Eindruck |
| Playtest-Weg je Ebene beschrieben | S | `wald-ebenen.md`, Handoff T-0025 | Teil C |
| Alle Ebenen erreichbar (Start nach `>`) | S | `check_levels.py` „erreichbar“ | Teil C |

### T-0026 Wald-Kit, Gegner, Boss als Modelle
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Skripte reproduzierbar, Budget, eigene Gestaltung | – | 3D fertig, freigegeben (D-0023); Import in Studio steht aus, Platzhalter im Playtest | nicht bewertet |

### T-0027 Wald-Gegner und Boss
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Phasenwechsel und Skalierung (Studio-Tests) | T | BossRules.spec (17), ForestRules.spec, ThreatTable, RegenRules, DeathRules, AbilityRules | – |
| 10 Gegnertypen mit Verhalten, Spawns über `M`/Horte | S, P | Arten und Zonen bekannt; B-0002 behoben (T-0037), Bestätigung in Teil C | Teil B1, C |
| Aggro, Gruppen-Aggro, Unterbrechen, Vorwarnung | P | Leitfaden B1, B2 | |
| Regeneration erst 5 s nach Kampf, keine Roblox-Heilung | P | Leitfaden B1 | |
| Boss: 3 Phasen, 3 s Unverwundbarkeit, Brutwelle, Rindenhaut | P | Leitfaden D3, D4 | |
| Skalierung nach Gruppengröße (D-0009) | T, P | BossRules.spec; Gruppe: Leitfaden D5 | |
| Themen-Tor öffnet nach Sieg, Respawn | P | Leitfaden D6 | |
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
| Testbefehle in den Handoffs (`d.gold`, `grantKp`, `learnRecipe`) | S | gegen Code geprüft: `profile.gold` ist dasselbe Feld wie `InventoryService`; `ClassService.grantKp/learnRecipe` existieren | – |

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
| Minispiel im Playtest (ein Finger genügt, faire Zone) | P | Leitfaden A4.5 | |
| Werkbänke erreichbar | S | B-0001 behoben (T-0037: Felder 21/30, 23/30), Bestätigung A4.1 | A4.1 |
| Bedienung Handy/Gamepad | P | Leitfaden Teil G | |

### T-0030 Inventar, Gold, Händler
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Kauf/Verkauf und Gold, keine Duplikate | T | InventoryRules, MerchantRules, VendorTrade.spec | – |
| Kontor-Kategorien 10 | S | `check_balance_data.py` bestanden | – |
| Händler in Lindenrast mit festem Bestand | S, P | Händlerin Feld 44/14 frei; B-0003 behoben (nur Ebene 1, `layerNpcs.json`) | A2 |
| Inventar-UI, Ausrüsten, Vergleich | P | Leitfaden A2 | |
| Speichern von Inventar, Gold, Ausrüstung | P | Leitfaden Teil F | |

### T-0031 Texte, Tutorial, Musik, Sounds
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Texte de/en vollständig | S | `check_waldwelt.py`: 947 Schlüssel, keine leere Sprache, gleiche Platzhalter; alle im Code genannten Schlüssel vorhanden | – |
| Tutorial-Ablauf im Spiel | – | nur Texte (`tutorial.json`), kein Code; nicht prüfbar | nicht bewertet |
| Musik, Wald-SFX, Lautheit, Lizenzen | – | stehen aus (Audio wartet auf .venv) | nicht bewertet |

### T-0035 Starterbonus
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Bonus fällt bis Ebene 10 auf 0, Prüfskript grün | S, T | `check_balance_data.py`; Progression.spec | – |
| Zeit je Stufe ohne Sprung (Simulation) | S | `tools/balance/` Simulation laut Ticket (Prüfskript grün) | Gefühl: Leitfaden B1.4 |

### T-0036 Materialquellen: Sammeln und Veredeln
| Kriterium | Status | Nachweis / Schritt | Ergebnis Playtest |
|---|---|---|---|
| Legendenzeichen `G`, Zonen, Testwelt | T, S | LevelParser/GatherRules.spec; `check_levels.py` (jedes `G` in einer Zone) | – |
| Sammeln mit Startwerkzeug (2 s, 2-4 Stück, 180 s Erneuerung, Haltbarkeit) | T, P | GatherActionRules.spec; Leitfaden A3 | |
| Sammelstellen in allen 10 Ebenen, nicht im Gang | S, P | `check_levels.py`; Gang-Prüfung Ebene 5, 9, 10: Leitfaden Teil C | |
| Veredeln Rohstoff zu Zwischenprodukt 1 : 1 | T, P | GatherActionRules.spec; Leitfaden A4.2; B-0001 behoben, Erreichbarkeit im Playtest bestätigen | |
| Neuer Charakter: Sammeln, Veredeln, Herstellen (Gesamtkette) | P | Leitfaden A3 bis A4.3 | |
| Ohne Leder: nur Schild/Kopfbedeckung (Häute fehlen) | – | Häute kommen von Gegnern, noch nicht umgesetzt | nicht bewertet |

## 3. Abweichungen Handoff gegen Code (statisch)
| Prüfpunkt | Ergebnis |
|---|---|
| Befehle `grantXp`, `grantQuestPoints`, `grantGold`, `grantStack`, `grantKp`, `learnRecipe`, `getState`, `PlayerData.get` | Funktionen vorhanden, Signaturen passen |
| Stapel-Ids `raw.ore.1`, `mid.bar.1`, `catalyst.II.1`, `book.class.magier#rare` | gemäß `ItemCatalog` (Schema), Katalysatoren I, II, III in `consumables.json` |
| Rezept-Id `heavy.chest.t2.1` | Schema `<Familie>.t<Stufe>.<Index>` passt (`recipes.json`) |
| Gold in Handoffs T-0028/T-0034 (`d.gold = 500`) | gleiches Feld wie `InventoryService.grantGold` (`data.gold`) |
| Handoff T-0030: „Händlerin 4 Felder östlich vom Start“ | überholt: seit T-0037 steht sie in Lindenrast auf Feld 44/14 (Nordost) |
| `buildLayer` 11 (Handoff T-0027 Schritt 5) | `layers.json` kennt nur 1 bis 10: `buildLayer` 11 bricht beim Start ab (`LayerPlan`); Leitfaden nutzt `devLayer` stattdessen |
| Gegnerzonen `layerMonsters.json` | seit T-0037 neu erzeugt (Hüllrechtecke), jedes `M` in Zone oder Hort, Mischung je Ebene wie im Design |
| Position von Händlerin/Werkbänken | `layerNpcs.json` (Felder), `position` in `vendors.json`/`craftingMvp.json` entfällt |
| Ebene 1: 7 `M`, Zonen 3 + 2 + 2 | stimmt |

## 4. Offene Punkte für den Teamlead
1. Playtest durch den Menschen (Leitfaden, 75 bis 90 Minuten) ausstehend; danach Spalte „Ergebnis Playtest“ füllen und Abnahme erteilen.
2. B-0001 bis B-0003: behoben (T-0037), Playtest-Bestätigung offen.
3. T-0026 (Modell-Import) und T-0031 (Audio) fehlen; im Playtest nicht bewertet.
4. Ungeprüft in der Vorlage: Hochformat Crafting, Skriptanalyse (`--!strict`) für neue Dateien (nur Studio), Training mit zwei Spielern, Boss-Gruppenskalierung.
5. B-0002: Regressionstest für die Zonenauswahl nur nötig, falls der gameplay-programmer ihn in T-0037 nicht schon geschrieben hat (Handoff prüfen).

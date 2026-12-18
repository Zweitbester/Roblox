# Gesamtplan – Fantasy-Welt mit 100 Ebenen (Entwurf)

> Stand 2026-12-18 · Teamlead · Grundlage: R-0001 (`production/requests/R-0001-fantasywelt.md`), D-0007
> Status: **Entscheidungen getroffen (D-0008)**, verbindliche Kurzfassung in `design/concept-brief.md`. Specs werden in T-0008 angepasst.

## 1. Überblick

Eine Fantasy-RPG-Experience für Roblox. Die Spieler steigen durch 100 Ebenen in 10 Themen auf, von Wäldern bis zur Hölle. Sie wählen eine von 12 Rassen und eine Grundklasse und entwickeln ihre Klassen durch Kombination bis zur Seltenheit Episch weiter. Legendäre Klassen gibt es nur für Meilensteine. Crafting mit Minispiel, ein lebendiger Markt, Kartografie mit Fog of War und Monster, die sich ausbreiten und Städte angreifen, sorgen dafür, dass sich die Welt bewegt.

| Baustein | Detail-Spezifikation | Verantwortlich |
|---|---|---|
| Welt: 100 Ebenen, 10 Themen, 10 Städte, 10 Bosse | `design/world/world-plan.md`, `design/world/themes/*.md` | level-designer |
| Monster: 110 Gegner mit Brut- und Entwicklungsdaten | `design/world/bestiary.md` | level-designer |
| 12 Rassen | `design/systems/races.md` | game-designer |
| Stats (6 Attribute, Stufe 1–100) | `design/systems/stats.md` | game-designer |
| Klassen mit Seltenheit, Kombination und Weitergabe | `design/systems/classes.md` | game-designer |
| Skills (Nahkampf, Fernkampf, Magie) | `design/systems/skills.md` | game-designer |
| Crafting mit Minispiel | `design/systems/crafting.md` | game-designer |
| Markt | `design/systems/market.md` | game-designer |
| Technische Machbarkeit in Roblox | `design/tech/feasibility.md` | systems-programmer |

## 2. Welt

Ebene *n* entspricht der empfohlenen Stufe *n*. Jede x1-Ebene ist eine Stadt mit Gilde, Händlern und Wegstein, jede x0-Ebene eine Boss-Ebene. Weitere Wegsteine stehen auf den x5-Ebenen. Jedes Thema hat 3 bis 4 Monsterhorte oder Brutstätten. Jede Ebene unterscheidet sich von den anderen ihres Themas in mindestens 3 von 6 Aspekten: Layout, Umwelt/Gefahr, Wetter/Tageszeit, Ressourcen, Gegnermix, Ziel/Event.

| # | Thema | Ebenen | Stadt | Boss | Neue Mechanik |
|---|---|---|---|---|---|
| 1 | Wälder | 1–10 | Lindenrast | Urahn Knorrmahd | Tutorial, Sammeln, Nacht |
| 2 | Seen | 11–20 | Nebelsteg | Tiefenkönigin Orvela | Wasser, Distanz |
| 3 | Jungle | 21–30 | Schlingenwacht | Smaragdtyrann Zukhar | Vertikalität, Schwärme |
| 4 | Sumpf | 31–40 | Pfahlmoor | Morastmutter Brogga | Dauerschaden, Sicht |
| 5 | Berge | 41–50 | Hochgrat | Gipfelwyrm Vhaldrak | Höhe, Absturz, Wind |
| 6 | Schnee | 51–60 | Rauhfrost | Frostmatriarchin Hrelda | Kälte, Blizzard |
| 7 | Wüste & Ruinen | 61–70 | Sandspund | Khem-Sarat | Hitze, Fallen, Rätsel |
| 8 | Höhlen | 71–80 | Tiefenlicht | Dunkelmutter Zhul | Dunkelheit, Enge |
| 9 | Himmel | 81–90 | Wolkenzinne | Windfürst Thalassar | Sprünge, Wind, Schwerkraft |
| 10 | Hölle | 91–100 | Letzter Funke | Aschefürst Vorthrax | Alle Gefahren kombiniert |

Alle 100 Ebenen mit Gegnern, Horten und Ressourcen stehen in den Themen-Dateien.

## 3. Charakter

- **Rassen (12):** Mensch, Elf, Zwerg, Halbling, Gnom, Ork, Halbelf sowie fünf eigene: Sarn, Aschgeborene, Lumari, Steinhünen, Felari. Jede Rasse hat Attributboni (zusammen +5, Mensch +6) und zwei Merkmale. Kein Merkmal verändert Sprunghöhe, Tempo oder Hitbox, damit das Level-Design für alle gleich funktioniert.
- **Stats:** sechs Attribute (STÄ, GES, KON, INT, WEI, CHA) mit eigenen Formeln, Stufenobergrenze 100, etwa 150 Spielstunden bis zur Höchststufe. Ein verfehlter Angriff wird zum Streiftreffer mit 30 % Schaden. Ein gleichstufiges Monster fällt auf jeder Stufe nach etwa 4 Treffern.
- **Grundklassen (10, gewöhnlich):** Krieger, Berserker, Faustkämpfer, Schurke, Jäger, Bolzenschütze, Magier, Kleriker, Druide, Barde.
- **Seltenheit:** gewöhnlich → ungewöhnlich → selten (je 10 Klassen, erreichbar durch Spielen, Training und NPCs) → episch (nur durch Kombination, frühestens nach etwa 125 Stunden) → legendär (5 Klassen, nur durch Meilensteine, nicht übertragbar).
- **Kombination:** Zwei Klassen gleicher Seltenheit ergeben eine Klasse eine Stufe höher. Beispiel: Ritter + Priester = **Templer** (episch). Zum Start gibt es 16 Rezepte, erweiterbar über Daten.
- **Weitergabe:** Klassen und Skills lassen sich per Buch oder Training weitergeben. Der Lernanteil hängt von der Buchqualität und der Seltenheit ab, liegt aber höchstens bei 60 %. Den Rest muss man selbst trainieren.
- **Skills:** drei Zweige (Nahkampf, Fernkampf, Magie) mit je 8 Skills in 4 Rängen. Es gibt 6 aktive Slots, bedienbar mit Touch, Maus/Tastatur und Gamepad.

## 4. Wirtschaft

- **Crafting:** 6 Berufe, davon 2 als Hauptberufe. Drei Minispiele bestimmen die Qualität: Taktschmieden (Schmied, Lederer, Bogner), Temperatur halten (Alchemist), Runenfolge (Juwelier, Schreiber). Für Barrierefreiheit gibt es einen „Ruhigen Modus“ ohne Minispiel, der aber eine niedrigere Höchstqualität erreicht. Die Qualität berechnet der Server aus den Eingaben, nie aus einem Ergebnis, das der Client meldet.
- **Markt:** NPC-Händler mit dynamischem Bestand, dazu Direkthandel und ein Handelskontor. Gebühren dienen als Goldsenke: Etwa 85 % des neu entstehenden Golds sollen so wieder verschwinden.
- **Besondere Items:** Sie haben eine eindeutige ID und eine Besitzkette. Verkauft man eines an einen Händler, bleibt es dort, bis jemand es kauft.

## 5. Machbarkeit in Roblox

Grundproblem: Roblox hat keine durchgehende gemeinsame Welt. Jeder Server ist eine eigene Kopie. Was weltweit gelten soll, liegt in Cloud-Diensten (DataStore als Wahrheit, MemoryStore als schneller Zwischenspeicher, MessagingService als Benachrichtigung) und gleicht sich mit Sekunden bis etwa einer Minute Verzögerung ab.

| System | Bewertung | Wichtigste Einschränkung | MVP | Vollversion | Playtest Mensch |
|---|---|---|---|---|---|
| Gemeinsame Bausteine | umsetzbar | – | M (2–3 PW) | – | ca. 3 h |
| Händler-Bestand nach verkauften Materialien + Tracking besonderer Items | **umsetzbar mit Einschränkungen** | Bestand bis ca. 60 s verzögert; Besitzwechsel nur atomar je Item | L (3–4 PW) | L (5–6 PW) | ca. 8–10 h |
| Kartografie: Fog of War, Karten erstellen, verkaufen, fälschen | **umsetzbar mit Einschränkungen** | Raster statt pixelgenau; gefälscht werden Markierungen, Autor und aufgedeckte Felder, nicht das Geländebild | M (2–3 PW) | L (4–5 PW) | ca. 5–6 h |
| Klassen-Seltenheit, Kombination, Weitergabe | **umsetzbar** | gering, betrifft nur das Spielerprofil | M (2 PW) | M (3 PW) | ca. 5 h |
| Monster-Roaming: Brut, Entwicklung, Gebiete, Stadtangriffe, Gilden-Aufträge | **umsetzbar mit Einschränkungen** | Simulation pro Region, nicht pro Monster; Stadtangriffe laufen je Server | L (5–6 PW) | XL (10–12 PW) | ca. 12–15 h |

PW = Personenwochen des KI-Teams, nur Programmierung. Inhalte wie Modelle, Animationen, Sounds und Level kommen dazu (Abschnitt 6). Die Roblox-Grenzwerte in `feasibility.md` stammen aus dem Wissen des systems-programmers und müssen vor Phase 1 gegen die aktuelle Doku geprüft werden.

**Gesamturteil:** Alle gewünschten Systeme sind in Roblox machbar. Am meisten Aufwand und Risiko stecken in Roaming und Markt, weil sie einen serverübergreifenden Zustand brauchen. Beide lassen sich vollständig nur mit mehreren Live-Servern testen, also in einer privaten Test-Experience, die der Mensch veröffentlicht. Der Umfang (100 Ebenen, 110 Gegner, 5 Großsysteme) entspricht einem großen Projekt. Ein spielbarer erster Abschnitt ist realistisch, die volle Welt nur schrittweise.

## 6. Arbeitspakete

Reihenfolge nach Abhängigkeit und Risiko. Jedes Paket wird bei Start zu einem oder mehreren Tickets in `BACKLOG.md`. Aufwand: S ≤ 1 PW, M 1–3 PW, L 3–6 PW, XL > 6 PW.

### Phase 0 – Klärung (vor jedem Code)
| AP | Inhalt | Agent | Aufwand | Abhängig |
|---|---|---|---|---|
| AP-00 | Entscheidungen des Menschen (Abschnitt 7) einholen, `design/concept-brief.md` und `design/GDD.md` schreiben | teamlead, game-designer | S | – |
| AP-01 | Roblox-Grenzwerte in `feasibility.md` gegen die aktuelle Doku prüfen | systems-programmer | S | – |
| AP-02 | Balancing-Werte aus den Specs nach `data/balance/*.json`, Rechen- und Simulationsskripte nach `tools/balance/` | game-designer | M | AP-00 |
| AP-03 | Art-Style und Audio-Style für die 10 Themen | technical-artist, sound-designer | M | AP-00 |

### Phase 1 – Fundament
| AP | Inhalt | Agent | Aufwand | Abhängig |
|---|---|---|---|---|
| AP-10 | Gemeinsame Bausteine: Spielerdaten mit Session-Sperre, Remote-Gateway (zentrale Prüfung), Item-Registry, Regionen-Raster, Place-Aufteilung | systems-programmer | M | AP-01 |
| AP-11 | Charakter: Rassen, Attribute, Stufen, abgeleitete Werte, Charaktererstellung (UI) | systems-programmer, gameplay-programmer, ui-ux-designer | M | AP-02, AP-10 |
| AP-12 | Kampf-Kern: Treffer, Schaden und Streiftreffer, Gegner-KI-Grundgerüst, Steuerung für alle Geräte | gameplay-programmer | L | AP-11 |
| AP-13 | Skills: drei Zweige, 6 Slots, Ränge, Skillpunkte | gameplay-programmer, ui-ux-designer | M | AP-12 |
| AP-14 | Level-Pipeline: ASCII-Format für Themen erweitern (Höhen, Wasser, Spawns, Horte, Wegsteine), Modular-Kit-Importer | systems-programmer, level-designer | M | AP-10 |

### Phase 2 – Erster spielbarer Abschnitt (Vertical Slice: Thema 1 „Wälder“, Ebenen 1–10)
| AP | Inhalt | Agent | Aufwand | Abhängig |
|---|---|---|---|---|
| AP-20 | 10 Wald-Ebenen als ASCII-Level, Stadt Lindenrast | level-designer | M | AP-14 |
| AP-21 | Wald-Modular-Kit, 10 Gegner und Boss als Low-Poly-Modelle mit Animationen | 3d-artist, technical-artist | L | AP-03 |
| AP-22 | Gegner und Boss Knorrmahd umsetzen (3 Phasen) | gameplay-programmer | M | AP-12, AP-21 |
| AP-23 | Klassen-System: 10 Grundklassen, Seltenheit, Kombination, Weitergabe per Buch/Training (MVP) | systems-programmer, gameplay-programmer | M | AP-13 |
| AP-24 | Crafting: 2 Berufe, 1 Minispiel, Ruhiger Modus | gameplay-programmer, ui-ux-designer | M | AP-10 |
| AP-25 | NPC-Händler mit festem Bestand, Gold, Inventar-UI | gameplay-programmer, ui-ux-designer | M | AP-10 |
| AP-26 | Texte und Tutorial in der Lokalisierungstabelle, Musik und Sounds für Wälder | narrative-designer, composer, sound-designer | M | AP-03 |
| AP-27 | Playtest-Leitfaden und Abnahme des Abschnitts | qa-tester | S | AP-20 bis AP-26 |

### Phase 3 – Lebendige Welt (Großsysteme, Reihenfolge laut Machbarkeitsstudie)
| AP | Inhalt | Agent | Aufwand | Abhängig |
|---|---|---|---|---|
| AP-30 | Kartografie MVP: Fog of War pro Spieler, Karten als Items, Verkauf; danach Fälschen und Erkennen | systems-programmer, ui-ux-designer | M → L | AP-10, AP-20 |
| AP-31 | Markt MVP: dynamischer Händler-Bestand nach verkauften Materialien, besondere Items bleiben beim Händler, Tracking mit Besitzkette | systems-programmer | L | AP-25 |
| AP-32 | Spielerhandel: Direkthandel, Handelskontor, Gebühren als Goldsenke | systems-programmer, ui-ux-designer | M | AP-31 |
| AP-33 | Private Test-Experience mit mehreren Servern (veröffentlicht der Mensch), Mehrserver-Tests für Markt und Roaming | release-engineer, qa-tester | S | AP-31 |
| AP-34 | Monster-Roaming MVP: Brutstätten, Entwicklung mit Stufen und Statpunkten, Gebietsansprüche je Region | systems-programmer, gameplay-programmer | L | AP-12, AP-33 |
| AP-35 | Abenteurer-Gilde: Aufträge aus Horten und Brutstätten | gameplay-programmer, narrative-designer | M | AP-34 |
| AP-36 | Stadtangriffe als Events mit Verteidigung durch Spieler | gameplay-programmer, ui-ux-designer | M | AP-34 |
| AP-37 | Vollversionen von Kartografie, Markt, Klassen und Roaming | systems-programmer, gameplay-programmer | XL | AP-30 bis AP-36 |

### Phase 4 – Ausbau der Welt (je Thema wiederholt, Themen 2 bis 10)
| AP | Inhalt | Agent | Aufwand je Thema |
|---|---|---|---|
| AP-4x | 10 Ebenen, Stadt, Modular-Kit, 10 Gegner und Boss, neue Umweltmechanik (z. B. Kälte, Durst, Schwerkraftzonen), Texte, Musik, Abnahme | alle Content-Agenten | L |
| AP-40 | Legendäre Klassen und ihre Meilenstein-Prüfung (braucht Daten aus Kartografie, Crafting, Roaming und Endboss) | systems-programmer, game-designer | M |

### Phase 5 – Veröffentlichung
| AP | Inhalt | Agent | Aufwand |
|---|---|---|---|
| AP-50 | Experience-Seite, Icon, Thumbnails, Devlog | marketing-manager, pixel-artist | S |
| AP-51 | Release-Ablauf, Versionierung, Datenschutz-Löschablauf (Nutzer-IDs auch in der Item-Registry) | release-engineer, systems-programmer | S |
| AP-52 | Veröffentlichen, Altersfreigabe, Monetarisierung | **nur Mensch** | – |

## 7. Entscheidungen des Menschen (D-0008)

| # | Frage | Entscheidung |
|---|---|---|
| 1 | 10. Thema, Regelvorlage | Wüste & Ruinen; D-0007 bestätigt |
| 2 | Stufenobergrenze | 100, ca. 150 h |
| 3 | Rassen-Darstellung | Zubehör am eigenen Avatar |
| 4 | Kombination / Legendär | Eingangsklassen werden verbraucht; jede legendäre Klasse nur für den ersten Spieler aller Server |
| 5 | PvP | nein, nur PvE |
| 6 | Handelskontor | je Stadt, nur Sofortkauf; bei Eroberung gesperrt, Ware bleibt |
| 7 | Direkthandel | für alle, beidseitig bestätigt |
| 8 | Tracking | nur Gerüchte für Spieler |
| 9 | Inaktive Konten | gekaufte Einzelstücke → Händler; Hergestelltes bleibt; Welt-Quest-Items → wieder in Umlauf, kindgerechte Meldung |
| 10 | Kartenfälschung | gewollt, erkennbar, kostet nie Items |
| 11 | Stadtangriffe | auf jedem Server |
| 12 | Städte | Hauptstadt x1 (nicht dauerhaft eroberbar) + 2–3 Dörfer je Thema; eroberte Siedlung wird Boss-Hort, Monster entwickeln sich und erobern weiter |
| 13 | Portale | nicht in Siedlungen, außer Hauptstadt x1 |
| 14 | Themen-Bosse | Gatekeeper, skalieren mit Gruppengröße, solo extrem schwer; Sieg öffnet das Tor für alle Server bis zum Respawn; einzigartige Drops und Monsterkerne |
| 15 | Places | ein Place je Thema + Hub |
| 16 | Test-Experience | ja, ab Phase 3, veröffentlicht der Mensch |
| 17 | Profil-Modul | Open-Source-Modul, Lizenz gibt der Mensch frei |

**Auswirkungen auf die Arbeitspakete:** AP-00 enthält jetzt T-0008 (Specs anpassen). AP-10 nutzt das Profil-Modul. AP-34 bis AP-36 umfassen Dörfer, Eroberung zum Boss-Hort und Weiterentwicklung der Fraktion. Neues Element in AP-22 und AP-4x: Boss-Skalierung nach Gruppengröße, Respawn und globales Themen-Tor (Weltzustand). AP-40: legendäre Klassen weltweit einmalig.

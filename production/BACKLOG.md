# Backlog

> Tickets nach `TEMPLATES.md`. Neueste Tickets unten. Status: offen | in Arbeit | erledigt | verworfen.

## Gemeinsamer Vertrag für T-0001 und T-0002 (Testwelt)

Beide Tickets laufen parallel und halten sich an diese Festlegungen:

- Level-Datei: `data/levels/testwelt.txt` (Rojo macht daraus `ReplicatedStorage.Data.levels.testwelt`, ein StringValue). Eine Zeile = eine Rasterreihe, ein Zeichen = ein Feld. Zeilen dürfen unterschiedlich lang sein; fehlende Felder gelten als leer.
- Legende (verbindlich, nur diese Zeichen):
  - ` ` (Leerzeichen) – nichts
  - `.` – Boden
  - `#` – Boden mit Wand in voller Höhe
  - `P` – Boden mit Spielerstart (`SpawnLocation`), genau einmal pro Level
  - `1`, `2`, `3` – Block, so viele Stufen hoch wie die Ziffer
- Weltwerte: `data/balance/world.json` mit den Schlüsseln `cellSize` (Studs je Feld), `floorThickness`, `wallHeight`, `stepHeight` (Studs je Stufe). Startwerte: 8, 1, 12, 3. `stepHeight` vom Teamlead von 2 auf 3 erhöht: Jede Stufe (3 Studs) ist mit der Standard-Sprunghöhe von etwa 7,2 Studs erreichbar, das Podest (9 Studs) nicht direkt vom Boden – im Playtest prüfen.
- Die Figur steuert Roblox selbst (WASD/Pfeile, Touch-Joystick, Gamepad). Es wird keine eigene Steuerung gebaut.

### T-0001 – Testwelt: ASCII-Level und Legende
- Agent: level-designer
- Meilenstein: Konzept (technischer Test, kein Spielkonzept)
- Priorität: Muss
- Status: erledigt (Übergabe `production/handoffs/T-0001.md`)
- Abhängig von: –
- Ziel: Eine kleine Testwelt, in der man laufen, springen und Stufen erklimmen kann.
- Kontext lesen: `CLAUDE.md`, gemeinsamer Vertrag oben
- Ausgaben: `data/levels/testwelt.txt`, `design/levels/legend.md`, `design/levels/testwelt.md`
- Akzeptanzkriterien:
  - [ ] Höchstens 24 × 24 Felder, rundum von Wand `#` umschlossen, genau ein `P`
  - [ ] Eine Treppe 1 → 2 → 3 und ein Podest aus `3`, das nur über die Treppe erreichbar ist
  - [ ] Ein freier Platz zum Laufen (mindestens 6 × 6 Felder Boden) und ein kurzer Gang zwischen Wänden
  - [ ] Nur Zeichen aus der Legende; `legend.md` beschreibt sie so wie der Vertrag
- Nicht Teil dieses Tickets: Code, Weltwerte, Modelle

### T-0002 – Testwelt: Level-Parser und Welt-Aufbau
- Agent: systems-programmer
- Meilenstein: Konzept (technischer Test, kein Spielkonzept)
- Priorität: Muss
- Status: erledigt, Prüfungen offen (Werkzeuge fehlen); Übergabe `production/handoffs/T-0002.md`
- Abhängig von: – (läuft parallel zu T-0001; zum Testen eigenes Mini-Level im Test verwenden)
- Ziel: Beim Serverstart entsteht aus einer ASCII-Level-Datei eine begehbare Welt aus Parts.
- Kontext lesen: `CLAUDE.md`, gemeinsamer Vertrag oben, `default.project.json`
- Ausgaben:
  - `src/shared/LevelParser.luau` – reine Funktion ohne Roblox-Dienste: Text → Liste von Feldern (Spalte, Reihe, Typ, Stufen); Fehler bei unbekanntem Zeichen oder nicht genau einem `P`
  - `src/server/LevelBuilder.server.luau` – liest Level und `world.json`, baut verankerte Parts in einem Ordner `Workspace.Level`, setzt die `SpawnLocation`, gibt die Weltmitte als Ursprung
  - `data/balance/world.json` – Startwerte aus dem Vertrag
  - `tests/LevelParser.spec.luau` – Lune-Test für den Parser (nur das Nötige laut D-0003)
  - `design/tech/architecture.md` – kurzer Abschnitt zu Level-Format und Aufbau
- Akzeptanzkriterien:
  - [ ] Parser ist rein (kein `game`, kein `GetService`) und mit `--!strict` typisiert
  - [ ] Builder nutzt nur `game:GetService`, keine veralteten APIs, keine magischen Zahlen (alles aus `world.json`)
  - [ ] Unbekanntes Zeichen oder fehlendes/doppeltes `P` ergibt eine klare Fehlermeldung im Output statt einer halben Welt
  - [ ] Prüfungen `stylua`, `selene`, `lune run tests/LevelParser.spec.luau`, `rojo build -o build/place.rbxl` ausgeführt – oder, falls die Werkzeuge fehlen, im Übergabebericht als „nicht ausgeführt“ vermerkt
- Nicht Teil dieses Tickets: eigene Steuerung, Grafik, Speichern

### T-0003 – Installationsskript für die Roblox-Werkzeuge
- Agent: release-engineer
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt, nicht ausgeführt (macht der Mensch); Übergabe `production/handoffs/T-0003.md`
- Abhängig von: –
- Ziel: Der Mensch richtet Rokit, Rojo, StyLua, Selene und Lune mit einem Doppelklick ein und sieht am Ende, was funktioniert.
- Kontext lesen: `CLAUDE.md`, `SETUP.md`, `rokit.toml`, `selene.toml`, `.gitignore`
- Ausgaben: `tools/setup/install_tools.ps1`, `install_tools.cmd` (Projektwurzel, ruft das PS-Skript mit `-ExecutionPolicy Bypass` für genau diesen Aufruf auf und hält das Fenster offen), `SETUP.md` (Schritt 2 verweist auf das Skript), ggf. `.gitignore`
- Anforderungen an das Skript:
  - Windows PowerShell 5.1 und PowerShell 7, ohne Admin-Rechte, nur im Benutzerprofil. Pfade relativ zum Skript (`$PSScriptRoot`), läuft aus jedem Arbeitsordner.
  - Schritte, jeder mit klarer Meldung „OK / übersprungen / Fehler“ und am Ende eine Zusammenfassung:
    1. Rokit: Ist `rokit` schon da (auch in `%USERPROFILE%\.rokit\bin`), überspringen. Sonst neueste Version über die GitHub-API `rojo-rbx/rokit` ermitteln, das Windows-x86_64-ZIP nach `%TEMP%` laden, entpacken, `rokit self-install` ausführen, Download aufräumen. Download-URL und Version ausgeben.
    2. `%USERPROFILE%\.rokit\bin` für die laufende Sitzung in den PATH nehmen (dauerhaft erledigt `self-install`).
    3. `rokit install` in der Projektwurzel. Die Vertrauensabfrage von Rokit nicht umgehen (kein `--no-trust-check`); der Mensch bestätigt selbst.
    4. `rojo plugin install` (Rojo-Plugin für Studio).
    5. `selene generate-roblox-std` in der Projektwurzel; die erzeugte `roblox.yml` in `.gitignore`.
    6. Versionen prüfen: `rojo`, `stylua`, `selene`, `lune` je mit `--version`.
  - Optionaler Schalter `-WithPython`: `.venv` mit `py -3.11` anlegen (falls fehlt) und `tools/requirements.txt` installieren.
  - Fehler eines Schritts abfangen und weitermachen, wo es sinnvoll ist. Wird ein Programm von der Windows-Anwendungssteuerung blockiert (Start schlägt fehl), das ausdrücklich so melden mit Hinweis, es freigeben zu lassen – nicht umgehen.
  - Keine Zugangsdaten, keine Änderungen an Systemeinstellungen, kein Admin, Downloads nur das Rokit-Release von github.com (die Werkzeuge lädt Rokit selbst; `selene generate-roblox-std` lädt die Roblox-API-Beschreibung – vom Teamlead akzeptiert).
- Akzeptanzkriterien:
  - [ ] Skript ist syntaktisch gültig (`[System.Management.Automation.Language.Parser]::ParseFile` ohne Fehler) – nur parsen, NICHT ausführen
  - [ ] Ein zweiter Lauf auf einem eingerichteten Rechner lädt nichts neu herunter
  - [ ] Zusammenfassung zeigt je Werkzeug Version oder Fehlergrund
- Nicht Teil dieses Tickets: Ausführen des Skripts (macht der Mensch), CI

### T-0004 – Test-Runner in Roblox Studio statt Lune
- Agent: systems-programmer
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt, Studio-Lauf durch den Menschen offen; Übergabe `production/handoffs/T-0004.md`
- Abhängig von: T-0002
- Ziel: Logik-Tests laufen beim Druck auf „Run“ oder „Play“ in Studio und schreiben ein klares Ergebnis in den Output. Lune wird nicht mehr gebraucht (von der Windows-Anwendungssteuerung blockiert, D-0006).
- Kontext lesen: `CLAUDE.md`, `default.project.json`, `tests/LevelParser.spec.luau`, `src/shared/LevelParser.luau`, `design/tech/architecture.md`
- Ausgaben:
  - `tests/` als ModuleScripts für Roblox: je Datei `<Name>.spec.luau`, gibt eine Tabelle `{ [Testname]: () -> () }` zurück; Module werden über `ReplicatedStorage.Shared` geladen (keine Lune-Pfade mehr). `LevelParser.spec.luau` umstellen, gleiche drei Fälle.
  - Kleines Prüf-Modul für Tests (z. B. `tests/Expect.luau` oder `src/shared/TestKit.luau`) mit den nötigen Vergleichen – nur das Nötige.
  - `src/server/TestRunner.server.luau`: läuft nur in Studio (`RunService:IsStudio()`), führt alle `*.spec`-Module aus, fängt Fehler je Test ab (`pcall`), gibt pro fehlgeschlagenem Test eine Zeile und am Ende eine Zusammenfassung „X bestanden, Y fehlgeschlagen“ aus (fehlgeschlagen als `warn`). Beeinflusst das Spiel nicht und blockiert den Welt-Aufbau nicht.
  - `default.project.json`: `tests/` als Ordner `Tests` in `ServerScriptService` einhängen (nicht für Clients sichtbar).
  - `design/tech/architecture.md`: Abschnitt Tests anpassen.
- Akzeptanzkriterien:
  - [ ] `stylua --check src tests` und `selene src tests` ohne Fehler (Werkzeuge liegen in `%USERPROFILE%\.rokit\bin`, ggf. in den PATH nehmen)
  - [ ] `mkdir -p build && rojo build -o build/place.rbxl` ohne Fehler
  - [ ] Kein Lune mehr im Code oder in den Tests; im veröffentlichten Spiel läuft der Runner nicht
  - [ ] Übergabebericht beschreibt, was der Mensch im Output sehen soll
- Nicht Teil dieses Tickets: `CLAUDE.md`, Agent-Dateien, `rokit.toml`, Installationsskript (macht der Teamlead)

### T-0005 – Grundsysteme: Rassen, Basisklassen, Stats, Skills, Crafting, Markt, Klassen-Seltenheit
- Agent: game-designer
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt (Entwurf); Übergabe `production/handoffs/T-0005.md`
- Abhängig von: –
- Ziel: Konkrete, eigene Spezifikationen der Grundsysteme aus R-0001, als Grundlage für den Gesamtplan.
- Kontext lesen: `production/requests/R-0001-fantasywelt.md`, D-0007 in `production/DECISIONS.md`, `CLAUDE.md` (Abschnitt Recht & Inspiration)
- Ausgaben (je Datei knapp, Tabellen statt Fließtext):
  - `design/systems/races.md` – 12 Rassen: Name, Kurzbeschreibung, Attributboni, 1–2 Rassenmerkmale, empfohlene Klassen
  - `design/systems/stats.md` – 6 Attribute, abgeleitete Werte (LP, Mana, Ausdauer, Trefferchance, Schaden, Rüstung), eigene Formeln, Level-Kurve (Stufenobergrenze vorschlagen), Statpunkte pro Level
  - `design/systems/classes.md` – Basisklassen (8–12) mit Rolle und Skill-Zweig; Seltenheitssystem gewöhnlich→legendär: Erwerbswege je Stufe, Kombinationsregeln (Beispiel aus R-0001: Ritter + Priester = Templer, episch), Tabelle mit mindestens 12 Kombinationen, 5 legendäre Klassen mit ihrem Meilenstein; Weitergabe per Buch/Training mit Lernanteil je Qualität und Trainingsaufwand
  - `design/systems/skills.md` – drei Zweige Nahkampf, Fernkampf, Magie: Aufbau (Skillpunkte, Ränge, Voraussetzungen), je Zweig 8 Beispiel-Skills, Steuerung auf Touch/Maus/Gamepad (max. Anzahl aktiver Slots)
  - `design/systems/crafting.md` – Berufe, Rezeptaufbau, Qualitätsstufen, 2–3 Minispiel-Varianten (Ablauf, Eingabe auf allen Geräten, wie das Ergebnis die Qualität bestimmt, serverseitige Prüfung gegen Schummeln)
  - `design/systems/market.md` – Händler-NPCs, Spielerhandel (Auktionshaus und/oder Direkthandel), Gebühren als Goldsenke, Preisbildung; Schnittstelle zur dynamischen Händler-Ware (Machbarkeit prüft T-0007)
- Akzeptanzkriterien:
  - [ ] Alle Zahlen eigen; keine regelwerkstypischen Namen oder Texte (D-0007)
  - [ ] Jede Datei endet mit „Offene Fragen an den Menschen“
  - [ ] Keine Monetarisierung festlegen (nur Mensch)
- Nicht Teil dieses Tickets: Ebenen und Monster (T-0006), technische Machbarkeit (T-0007), Code

### T-0006 – Weltplan: 100 Ebenen in 10 Themen mit Monstern
- Agent: level-designer
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt; Übergabe `production/handoffs/T-0006.md`
- Abhängig von: –
- Ziel: Alle 100 Ebenen gelistet und konkretisiert; jede Ebene unterscheidet sich von den anderen ihres Themas in mindestens zwei Aspekten.
- Kontext lesen: `production/requests/R-0001-fantasywelt.md`, D-0007 in `production/DECISIONS.md`
- Ausgaben:
  - `design/world/world-plan.md` – Überblick: 10 Themen in Reihenfolge (Wälder, Seen, Jungle, Sumpf, Berge, Schnee, Wüste & Ruinen, Höhlen, Himmel, Hölle – Reihenfolge darf begründet geändert werden), Stufenbereich je Thema (Ebene 1 → Stufe 1, Ebene 100 → Endgame), Lage von Städten (mind. eine pro Thema) und Übergängen
  - `design/world/themes/<nr>-<thema>.md` (10 Dateien) – je Thema: Stimmung, Leitmonster-Familien; Tabelle der 10 Ebenen mit Spalten: Nr., Name, Unterscheidungsmerkmale (mind. 2 aus: Layout, Gefahr/Umweltmechanik, Tageszeit/Wetter, Ressourcen, Gegnermix, Ziel/Event), Gegner (3–5, davon ggf. Elite), Boss oder Hort/Brutstätte, Ressourcen fürs Crafting
  - Jedes 10. Ebene eines Themas ist eine Boss-Ebene
  - Monsterverzeichnis `design/world/bestiary.md`: alle Gegner mit Familie, Rolle (Nahkampf/Fernkampf/Magie/Unterstützer), Stufenbereich, Verhalten in einem Satz, ob er brütet/sich entwickelt (für Roaming, T-0007)
- Akzeptanzkriterien:
  - [ ] Genau 100 Ebenen, je 10 pro Thema
  - [ ] Pro Thema keine zwei Ebenen, die sich nur in einem Aspekt unterscheiden
  - [ ] Eigene Monsternamen; keine regelwerkstypischen Kreaturen unter ihrem Markennamen (D-0007)
- Nicht Teil dieses Tickets: ASCII-Level-Dateien, Balancing-Zahlen

### T-0007 – Machbarkeitsstudie: dynamischer Markt, Kartografie, Klassen-Seltenheit, Monster-Roaming
- Agent: systems-programmer
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt (Grenzwerte noch live prüfen); Übergabe `production/handoffs/T-0007.md`
- Abhängig von: –
- Ziel: Für jedes der vier Systeme aus R-0001 eine begründete Bewertung der Umsetzbarkeit in Roblox.
- Kontext lesen: `production/requests/R-0001-fantasywelt.md`, `CLAUDE.md`, `design/tech/architecture.md`
- Ausgaben: `design/tech/feasibility.md` mit je System:
  - Bewertung (umsetzbar / umsetzbar mit Einschränkungen / nicht sinnvoll) und Aufwand (S/M/L/XL in Personenwochen für das KI-Team plus Playtest-Zeit des Menschen)
  - Technischer Ansatz in Roblox: Datenhaltung (DataStoreService, MemoryStoreService, MessagingService für serverübergreifenden Zustand), Grenzen und Kontingente (Request-Limits, Datensatzgröße, Server-Spielerzahl, Streaming), Server-Autorität, Anti-Exploit
  - Risiken und wie man sie mindert; was bewusst vereinfacht werden sollte (MVP-Version vs. Vollversion)
  - Speziell: (1) Händler-Bestand abhängig von verkauften Materialien + Tracking besonderer Items (eindeutige IDs, Eigentumskette, serverübergreifend, Duplikat-Schutz); (2) Fog of War, Karten als Items erstellen, verkaufen, fälschen (Datenformat einer Karte, Größe, wie Fälschungen erkennbar sind); (3) Klassen-Seltenheit, Kombination, Weitergabe per Buch/Training (Datenmodell, Lernfortschritt); (4) Monster-Roaming: Brutstätten, Entwicklung mit Stufen/Statpunkten, Gebietsansprüche, Stadtangriffe als Events, Gilden-Aufträge (Simulation wenn kein Spieler in der Nähe, Persistenz, Performance)
  - Abschluss: übergreifende Architektur-Empfehlung (gemeinsame Bausteine wie Item-Registry, Welt-Zustand, Event-System) und empfohlene Umsetzungsreihenfolge
- Akzeptanzkriterien:
  - [ ] Jede Roblox-Grenze, auf die sich die Bewertung stützt, ist mit Wert und Quelle (Roblox Creator Docs) oder als „Annahme, prüfen“ gekennzeichnet
  - [ ] Keine Code-Dateien
- Nicht Teil dieses Tickets: Spieldesign-Zahlen (T-0005), Code

### T-0008 – Specs und Weltplan an D-0008 anpassen
- Agent: game-designer (Specs), danach level-designer (Weltplan)
- Meilenstein: Konzept
- Priorität: Muss
- Status: erledigt
- Abhängig von: T-0005, T-0006
- Ziel: `design/systems/*.md` und `design/world/*` widersprechen D-0008 nicht mehr.
- Kontext lesen: D-0008 in `production/DECISIONS.md`, `design/concept-brief.md`
- Änderungen: Dörfer (2–3 je Thema) in Weltplan und Themen-Dateien; Portale nicht in Siedlungen außer Hauptstadt x1; globales Themen-Tor mit Boss-Respawn (Dauer vorschlagen), Boss-Skalierung nach Gruppengröße, Monsterkerne als Crafting-Material; Eroberung von Dörfern zum Boss-Hort und Fraktions-Entwicklung (bestiary, Roaming-Daten); legendäre Klassen weltweit einmalig (classes.md, Meilensteine anpassen); Regeln und Frist für inaktive Konten (market.md); Kontor je Stadt, Sperre bei Eroberung (market.md)
- Akzeptanzkriterien:
  - [x] Keine Datei widerspricht D-0008
  - [x] Offene Fragen, die D-0008 beantwortet, sind entfernt

### T-0009 – Balancing-Daten nach data/balance/
- Agent: game-designer
- Meilenstein: Konzept
- Priorität: Soll
- Status: erledigt
- Abhängig von: T-0008
- Ziel: Zahlen aus `design/systems/*.md` als `data/balance/bosses.json`, `classes.json`, `market.json`, `crafting.json` (AP-02)
- Nicht Teil: Code

### T-0010 – Machbarkeitsstudie an D-0008/D-0009 angleichen und Grenzwerte prüfen
- Agent: systems-programmer
- Meilenstein: Konzept
- Priorität: Soll
- Status: erledigt
- Ziel: `design/tech/feasibility.md` widerspricht D-0008/D-0009 nicht mehr (offene Frage 4 beantwortet; Weltzustand für Themen-Tor, legendäre Klassen, Dörfer, Kontor je Siedlung); Roblox-Grenzwerte L1–L29 gegen die aktuelle Doku geprüft (AP-01)

### T-0011 – Offene Klassen-, Skill- und Händlerdaten ergänzen
- Agent: game-designer
- Meilenstein: Konzept
- Priorität: Soll
- Status: erledigt
- Abhängig von: T-0009
- Ziel: Attribute und Affinität der 16 Kombinationsklassen (Vorschlag: Haupt von A, Zweit von B, Affinität beider), Zahlen der fehlenden Klassen-Skills, Händlerkapazität/-rezepte/Zielbestand und Gegenstandsdaten (`data/items/`); `boss_scaling.py` liest `bosses.json`. Details: offene Punkte in `production/handoffs/T-0009.md`. Zusätzlich die vier Annahmen aus `production/handoffs/T-0010.md` bestätigen oder ändern (Anwärterliste max. 100, Hort-Anführer wie Themen-Tor inkl. 15-min-Fenster, Inaktivitäts-Rückgabe nur Registry-Unikate, Kontor-Kategorien und Mindestabstand zwischen Dorf-Eroberungen)

### T-0012 – Siedlungsdaten nach data/world/
- Agent: level-designer
- Meilenstein: Konzept
- Priorität: Soll
- Status: erledigt
- Ziel: `data/world/settlements.json` aus `design/world/world-plan.md` (10 Hauptstädte, 25 Dörfer: ID, Name, Thema, Ebene, Dienste, eroberbar ja/nein)

### T-0013 – Restabgleich nach T-0011
- Agent: level-designer (Welt), systems-programmer (Technik), game-designer (Schreiber)
- Meilenstein: Konzept
- Priorität: Kann
- Status: erledigt
- Ziel: (a) `bestiary.md`: Hort-Anführer ohne Unikate (wie `stats.md`), Rohstoff-Namen je Thema, Versetzung von Spielern beim Fall eines Dorfs; (b) `feasibility.md` 5.3: Anwärterliste mit Verfall nach 60 Tagen und Wiedereintrag; (c) Zutaten und Preise für Schreiber-Bücher und Karten. Details: `production/handoffs/T-0011.md`

### T-0014 – Kleinkram aus T-0013
- Agent: systems-programmer (a), level-designer (b)
- Meilenstein: Fundament (vor den betroffenen Baustein-Tickets)
- Priorität: Kann
- Status: erledigt
- Ziel: (a) Kartenwerte aus `data/items/books.json` (Qualität, Markierungsgrenze, Lageabweichung, Abklingzeiten Fälschen) in `design/tech/feasibility.md` Abschnitt 2 übernehmen; Profilfeld `anwaerter` als Migration im PlayerData-Baustein vormerken. (b) Zeichen `R` (Dorfrand-Rückkehrpunkt) in `design/levels/legend.md`; Annahme „0,5 h Aufdecken je Ebene“ mit der Ebenengröße abgleichen. Details: `production/handoffs/T-0013.md`

### T-0015 – Design-Lücken für Kartografie und Level-Format (vor AP-14/AP-30)
- Agent: game-designer (a), systems-programmer (b)
- Meilenstein: Fundament
- Priorität: Kann (spätestens vor AP-14 bzw. AP-30)
- Status: erledigt (a: T-0023/D-0019, b: T-0020)
- Ziel: (a) Karten als Einzelstücke bestätigen; Kartenausschnitt und Markierungsauswahl bei kleinen/mittleren Karten; Obergrenze Sichtungen je Ebene; Fälschen-Fertigkeit (`forged.level`); Sichtradius-Basiswert; Kontor-Kategorie „Bücher“ teilen (10 statt 8 Kategorien). (b) Zeichen `R` und ein Zeichen für Ebenen-Ausgänge im LevelParser (mit level-designer). Details: offene Punkte in `production/handoffs/T-0014.md`

## Phase 1 – Fundament (vorbereitet 2026-12-18)

### T-0016 – AP-10 Gemeinsame Bausteine
- Agent: systems-programmer
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 51 bestanden)
- Abhängig von: D-0012 (ProfileStore freigegeben, Download durch Agent erlaubt)
- Kontext lesen: `design/tech/architecture.md`, `design/tech/feasibility.md` Abschnitt 6, D-0010
- Ziel: PlayerData über ProfileStore (Session-Sperre, Version, Migration v1→v2 laut architecture.md), Remote-Gateway mit zentraler Prüfung (Typ, Bereich, Rate), Item-Registry (Unikate, `UpdateAsync`), Regionen-Raster, Place-Struktur (Hub + Themen-Places in `default.project.json`)
- Akzeptanzkriterien:
  - [ ] Reine Regelmodule mit Studio-Tests (u. a. `ProfileMigrations.spec`, Gateway-Prüfung, Registry-Besitzwechsel)
  - [ ] stylua, selene, rojo build fehlerfrei
  - [ ] Lizenz von ProfileStore in `design/licenses.md`, Copyright-Hinweis im Modul unverändert
- Nicht Teil: Charakter, Kampf, UI

### T-0017 – AP-11 Charakter
- Agent: systems-programmer (Logik), danach gameplay-programmer und ui-ux-designer (Charaktererstellung)
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (Logik und UI; CI grün, Studio: 190 bestanden)
- Abhängig von: T-0016
- Kontext lesen: `design/systems/races.md`, `stats.md`, `data/balance/races.json`, `stats.json`, `progression.json`
- Ziel: Rassen (Zubehör am Avatar), Attribute, Stufen und XP, abgeleitete Werte, Charaktererstellung (UI für Touch, Maus/Tastatur, Gamepad); alle Zahlen aus `data/balance/`
- Akzeptanzkriterien: Formeln mit Studio-Tests gegen die Spec-Tabellen; Prüfungen fehlerfrei

### T-0018 – AP-12 Kampf-Kern
- Agent: gameplay-programmer
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 190 bestanden)
- Abhängig von: T-0017
- Kontext lesen: `design/systems/stats.md` (Kampf, Gegner-Referenz, Bosse), `skills.md` (Steuerung)
- Ziel: Treffer, Schaden, Streiftreffer, Krit, Schutz; Gegner-KI-Grundgerüst (Zustandsmaschine, Server-Physik); Steuerung für alle Geräte; Server prüft jeden Treffer (Reichweite, Sichtlinie, Abklingzeit)
- Akzeptanzkriterien: Schadensformeln mit Studio-Tests; Playtest-Schritt für den Menschen im Bericht

### T-0019 – AP-13 Skills
- Agent: gameplay-programmer, ui-ux-designer
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 253 bestanden)
- Abhängig von: T-0018
- Kontext lesen: `design/systems/skills.md`, `class-skills.md`, `data/balance/skills.json`, `classSkills.json`
- Ziel: drei Zweige, 6 Slots, Ränge, Skillpunkte, Abklingzeiten, Bedienung auf allen Geräten
- Akzeptanzkriterien: Punkte- und Rangregeln mit Studio-Tests

### T-0020 – AP-14 Level-Pipeline
- Agent: systems-programmer, level-designer
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 155 bestanden)
- Abhängig von: T-0016 (Regionen-Raster), T-0015 Teil b
- Kontext lesen: `design/levels/legend.md`, `design/world/world-plan.md`, `src/shared/LevelParser.luau`
- Ziel: ASCII-Format erweitern (Höhen, Wasser, Spawns, Horte, Wegsteine, `R`, Ebenen-Ausgänge), Modular-Kit-Importer statt grauer Blöcke
- Akzeptanzkriterien: Parser-Tests für alle neuen Zeichen; Testwelt baut weiter

### T-0021 – AP-03 Art- und Audio-Stil
- Agent: technical-artist (Art), sound-designer (Audio)
- Meilenstein: Fundament (Voraussetzung für Phase 2)
- Priorität: Soll
- Status: erledigt
- Kontext lesen: `design/concept-brief.md`, `design/world/world-plan.md`
- Ziel: `design/art-style.md` (Low-Poly, Paletten je Thema, Licht) und `design/audio-style.md` (Klangbild je Thema); eigene Gestaltung, keine Vorbilder nachbilden

### T-0022 – CI mit GitHub Actions (D-0014)
- Agent: release-engineer
- Meilenstein: Fundament
- Priorität: Muss
- Status: erledigt (erster Lauf grün, Run 50361314147)
- Ziel: `.github/workflows/ci.yml` auf `ubuntu-latest`, bei Push und Pull Request auf `main`: Rokit-Werkzeuge aus `rokit.toml` installieren, `stylua --check src tests`, `selene generate-roblox-std` + `selene src tests`, `mkdir -p build && rojo build -o build/place.rbxl`, Place-Datei als Artefakt
- Akzeptanzkriterien:
  - [x] Nur offizielle GitHub-Actions (`actions/*`) oder Installation über die offiziellen Releases; Fremd-Actions nur mit fester Commit-SHA und Begründung
  - [x] Keine Secrets nötig, minimale Rechte (`permissions: contents: read`)
  - [x] Ergebnis per `gh run list` lesbar

## Phase 2 – Erster spielbarer Abschnitt: Wälder, Ebenen 1–10 (vorbereitet 2026-12-19)

> Profil-Migrationen (T-0028 Klassen, T-0030 Inventar) laufen nacheinander, nie parallel. Modelle baut der Mensch über den 3D-Importer ein und speichert sie als `.rbxm` unter `assets/kit/` (Rojo-Pfad aus T-0024).

### T-0023 – Platzhalterwerte bestätigen, Wald-Gegnerwerte
- Agent: game-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (Prüfskript grün, D-0019)
- Abhängig von: –
- Kontext lesen: `production/handoffs/T-0018.md`, `T-0019.md`, D-0017, `data/balance/combat.json`, `skillCast.json`, `design/world/bestiary.md`
- Ziel: Platzhalter aus Kampf (Reichweiten je Hauptattribut, Abklingzeit, Gegner-XP, Aggro, Leine) und Skills (Annahmen D-0017) bestätigen oder korrigieren; Werte der 10 Wald-Gegner und des Bosses Urahn Knorrmahd (3 Phasen) als Daten; dazu T-0015 Teil a
- Akzeptanzkriterien: Werte in `data/balance/`, `check_balance_data.py` grün, Annahmen in den Specs als bestätigt markiert

### T-0024 – Level-Pipeline für echte Ebenen
- Agent: systems-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 382 bestanden)
- Abhängig von: –
- Kontext lesen: `production/handoffs/T-0020.md` (offene Punkte), `design/art-style.md` Abschnitt 8, `design/levels/legend.md`
- Ziel: Böden und Wände zu größeren Teilen zusammenfassen (Instanzbudget 5000 bei 64×64); Ebenenliste (Ebene → Typ → Level-Datei) und `checkRules` im LevelBuilder; Zeichen für Portal, Themen-Tor und Boss-Arena; Rojo-Pfad `assets/kit/` → `ReplicatedStorage.Kit`
- Akzeptanzkriterien: volle 64×64-Probeebene unter Budget, Tests grün, Testwelt baut weiter

### T-0025 – AP-20 Zehn Wald-Ebenen und Lindenrast
- Agent: level-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 500 bestanden); Playtest je Ebene durch Mensch offen
- Abhängig von: T-0024
- Kontext lesen: `design/world/themes/` (Wälder), `world-plan.md`, `design/levels/legend.md`, `data/world/settlements.json`
- Ziel: Ebenen 1–10 als ASCII-Level inkl. Hauptstadt Lindenrast (1), Dörfer Moosbruck (3) und Eulenhalt (8), Boss-Arena (10); jede Ebene unterscheidet sich in mindestens 3 Aspekten
- Akzeptanzkriterien: alle Ebenen bestehen `checkRules`, bauen unter Budget, Playtest-Weg je Ebene beschrieben

### T-0026 – AP-21 Wald-Kit, Gegner und Boss als Modelle
- Agent: 3d-artist, technical-artist
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: alle 9 Kit-Modelle in assets/kit und per Rojo im Spiel (2026-12-22); offen: Requisiten, Gegner und Boss (T-0051), Art-Style-Nachtrag
- Abhängig von: T-0024 (Bauteil-Namen), T-0023 (Gegnerliste)
- Kontext lesen: `design/art-style.md`, `design/tech/architecture.md` Abschnitt „Modular-Kit“, `src/shared/KitMapping.luau`, `design/world/bestiary.md`
- Ziel: Wald-Modular-Kit (alle Bauteil-Namen aus KitMapping), 10 Gegner und Boss als Low-Poly-Modelle mit Rig und Grundanimationen; Export FBX/glTF nach `assets/models/`; Import-Anleitung für den Menschen
- Akzeptanzkriterien: Skripte reproduzierbar, Polygon- und Instanzbudget eingehalten, eigene Gestaltung

### T-0027 – AP-22 Wald-Gegner und Boss Urahn Knorrmahd
- Agent: gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 500 bestanden)
- Abhängig von: T-0023, T-0026 (Platzhalter erlaubt, bis Modelle da sind)
- Kontext lesen: `production/handoffs/T-0018.md`, `T-0019.md`, `design/world/bestiary.md`, `data/balance/bosses.json`
- Ziel: 10 Gegnertypen mit Verhalten, Spawns über `M`/Horte; Boss mit 3 Phasen, Skalierung nach Gruppengröße (D-0009), Respawn und Themen-Tor
- Akzeptanzkriterien: Studio-Tests für Phasenwechsel und Skalierung, Playtest-Schritte
- Zusatz aus T-0023 (Punkte 1–4 in `production/handoffs/T-0023.md`): `CombatRules.monsterXp` auf `baseXp × Stufe^xpLevelExponent` umstellen; Roblox-Standardheilung abschalten, `regen`-Block und `combatTriggers` umsetzen; Aggro-Tabelle (`threat`), Unterbrechen, Vorwarnung; Gegnerwerte aus `forestMonsters.json`; Boss-Phasenwechsel mit Unverwundbarkeit und Brutwelle
- Zusatz D-0021: Todesregeln (Wälder ohne Strafe, Wiedererscheinen am Rückkehrpunkt; ab Ebene 11 Erfahrungsschuld 5 %)

### T-0028 – AP-23 Klassen-System (MVP)
- Agent: systems-programmer, gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: Logik erledigt (CI grün, Studio: 382 bestanden); UI in T-0034
- Abhängig von: –
- Kontext lesen: `design/systems/classes.md`, `class-skills.md`, `data/balance/classes.json`, `classSkills.json`, D-0008, D-0009, D-0017
- Ziel: 10 Grundklassen mit Rängen und Seltenheit, Kombination nach Rezept, Weitergabe per Buch/Training (Teil-Erlernen), Klassen-Skills an die Skill-Logik anbinden; Profil-Migration
- Akzeptanzkriterien: Regeln mit Studio-Tests; legendäre Klassen nur als Datenhaken (Weltzustand folgt in Phase 3)

### T-0029 – AP-24 Crafting (MVP)
- Agent: gameplay-programmer, ui-ux-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 615 bestanden)
- Abhängig von: T-0030 (Inventar)
- Kontext lesen: `design/systems/crafting.md`, `items.md`, `data/balance/crafting.json`, `data/items/`
- Ziel: 2 Berufe, 1 Minispiel mit Qualitätsformel, Ruhiger Modus ohne Minispiel; Bedienung auf allen Geräten
- Akzeptanzkriterien: Qualitätsformel mit Studio-Tests, Minispiel im Playtest

### T-0030 – AP-25 Inventar, Gold und NPC-Händler
- Agent: gameplay-programmer, ui-ux-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 500 bestanden)
- Abhängig von: T-0028 (wegen Profil-Migration nacheinander)
- Kontext lesen: `design/systems/market.md`, `items.md`, `data/balance/market.json`, `data/items/`, `production/handoffs/T-0016.md` (Item-Registry)
- Ziel: Inventar und Ausrüstung im Profil, Gold, Händler in Lindenrast mit festem Bestand (Kaufen/Verkaufen serverseitig geprüft), Inventar-UI
- Akzeptanzkriterien: Kauf/Verkauf und Gold mit Studio-Tests, keine Duplikate
- Zusatz aus T-0023: Kontor-Kategorien von 8 auf 10 (`market.json`, `data/items/equipment.json`, Prüfung in `check_balance_data.py`)

### T-0031 – AP-26 Texte, Tutorial, Musik und Sounds Wälder
- Agent: narrative-designer, composer, sound-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (Musik vom Menschen abgehört: sauber); Upload und Asset-IDs durch Mensch offen
- Abhängig von: –
- Kontext lesen: `design/world/themes/` (Wälder), `design/audio-style.md`, `data/localization/`
- Ziel: Tutorial- und Ortstexte, Gegner- und Item-Namen (de/en) in der Lokalisierung, englische Texte aus T-0017/T-0019 prüfen; Musik (Lindenrast, Wald, Boss) und Wald-SFX nach `assets/audio/`
- Akzeptanzkriterien: Skripte reproduzierbar, Lizenzen dokumentiert, Lautheitsziele eingehalten

### T-0032 – AP-27 Playtest-Leitfaden und Abnahme Wälder
- Agent: qa-tester
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: Leitfaden aktuell (2026-12-22), Testhelfer-Weg und Ebenenwechsel in Studio geprüft; Playtest durch den Menschen offen
- Abhängig von: T-0025 bis T-0031
- Ziel: Playtest-Leitfaden für den Menschen, Prüfung aller Akzeptanzkriterien, Bugreports
- Akzeptanzkriterien: Leitfaden in `production/qa/`, Abnahmebericht

### T-0033 – Klasse im Kampf einrechnen, restliche Klassen-Skills
- Agent: gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 615 bestanden)
- Abhängig von: T-0027 (gleiche Dateien CombatRules/CombatService – danach)
- Kontext lesen: `production/handoffs/T-0028.md` (offene Punkte), D-0020
- Ziel: Attributbonus, LP-Faktor, Rüstungsart und Passive der Hauptklasse in `CharacterRules.summary`/`CombatRules` einrechnen (statt `startClass`); die 41 als `unsupported` abgelehnten Klassen-Skills schrittweise umsetzen (zuerst die der 10 Grundklassen bis Rang 3)
- Akzeptanzkriterien: Studio-Tests für Bonus-Einrechnung und neue Wirkungen

### T-0034 – UI für Klassen
- Agent: ui-ux-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün, Studio: 500 bestanden)
- Abhängig von: T-0028
- Kontext lesen: `production/handoffs/T-0028.md` (Client-Schlüssel), `src/client/SkillClient.luau`, `design/ui/skills.md`
- Ziel: Klassenfenster (Haupt-/Nebenklasse wählen, Ränge, Kombination mit Vorschau und Bestätigung, Buch lesen, Training anbieten/annehmen), Bedienung auf allen Geräten, Texte in `client.json`
- Akzeptanzkriterien: Playtest-Schritte inkl. Geräte-Emulator

### T-0035 – Starterbonus weich auslaufen lassen
- Agent: game-designer
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: erledigt (Prüfskript grün)
- Abhängig von: –
- Kontext lesen: D-0021, `design/systems/combat.md`, `data/balance/progression.json`, `production/handoffs/T-0023.md`
- Ziel: Starterbonus schrittweise bis etwa Stufe 10 auf 0; Todesregeln (D-0021) in `combat.md` festhalten
- Akzeptanzkriterien: Prüfskript grün, Zeit je Stufe ohne Sprung (Simulation)

### T-0036 – Materialquellen: Sammeln und Veredeln (Wälder)
- Agent: systems-programmer (Teil a), gameplay-programmer (Teil b), level-designer (Teil c)
- Meilenstein: Erster spielbarer Abschnitt (Phase 2)
- Priorität: hoch
- Abhängig von: T-0029, T-0030; Teil c nach Teil a
- Status: erledigt (CI grün, Studio: 659 bestanden)
- Grundlage: `design/systems/items.md` (Sammeln, Veredeln, Werkzeug), `data/items/materials.json` (`gathering`, `processing`), `design/systems/crafting.md`
- Vertrag zwischen den Teilen: Sammelstellen sind Parts im Ordner `Workspace.GatherNodes` mit den Attributen `Line` (string, Rohstofflinie aus `materials.json`) und `Tier` (number, Themenstufe). Der LevelBuilder erzeugt sie, GatherService liest nur diese Attribute.
- Teil a (systems-programmer): Legendenzeichen für Sammelstellen im Level-Format (`design/levels/legend.md`, LevelParser, KitMapping, KitImporter); Linienzuordnung je Ebene über Zonen in `data/world/layerGather.json` (Aufbau wie `layerMonsters.json`); Testwelt bekommt einige Sammelstellen; Tests.
- Teil b (gameplay-programmer): GatherService (Sammeln 2 s, 2–4 Stück, Erneuerung 180 s pro Server, Werkzeugstufe ≥ Materialstufe, Haltbarkeit, Rate und Nähe serverseitig geprüft), Veredeln Rohstoff → Zwischenprodukt 1 : 1 an der Werkbank oder beim Materialhändler laut Spec; Starterwerkzeuge beim Händler (`vendors.json`, additiv); Anzeige mit ProximityPrompt (Touch, Maus/Tastatur, Gamepad); Texte in `data/localization/`; Tests.
- Teil c (level-designer): Sammelstellen in alle 10 Wald-Ebenen setzen (Dichte laut Einkommensprüfung in `items.md`), `layerGather.json` füllen, `check_levels.py` erweitern.
- Akzeptanzkriterien: Ein neuer Charakter kann mit dem Startwerkzeug Rohstoffe sammeln, veredeln und daraus beim Schmied oder Lederer etwas herstellen; Studio-Tests grün, CI grün.

### T-0037 – Bugfixes aus der Wald-Abnahme (B-0001 bis B-0003)
- Agent: level-designer (Daten), gameplay-programmer (Code)
- Meilenstein: Erster spielbarer Abschnitt (Phase 2)
- Priorität: hoch (blockiert den Playtest T-0032)
- Status: erledigt (CI grün, Studio: 672 bestanden); Playtest-Bestätigung offen
- Grundlage: `production/bugs/B-0001.md`, `B-0002.md`, `B-0003.md`, `production/qa/abnahme-waelder.md`
- Vertrag: Händler und Stationen werden je Ebene aus neuer Datei `data/world/layerNpcs.json` platziert: `{ "version": 1, "layers": { "<n>": { "vendors": [{ "id", "column", "row" }], "stations": [{ "id", "column", "row" }] } }, "dev": { "<levelName>": { ... } } }`. Spalten und Reihen 1-basiert wie im Parser, Weltposition = Feldmitte über die vorhandene Umrechnung aus KitMapping/`world.json`. Ebene ohne Eintrag = keine Händler und keine Stationen. `id` der Händler = Schlüssel in `vendors.json`, `id` der Stationen = Stations-Id aus `craftingMvp.json`.
- level-designer: `layerNpcs.json` (über `tools/level/make_waldebenen.py`) für Lindenrast und die Wald-Dörfer sowie `dev.testwelt` (gleiche Stellen wie heute); `layerMonsters.json` so korrigieren, dass jedes `M` eindeutig der gewollten Zone zugeordnet ist (B-0002); `check_levels.py` prüft NPC-Felder (Boden, erreichbar, nicht in Arena/Wand) und gleich große Zonen-Überlappungen.
- gameplay-programmer: feste Positionen aus `vendors.json`/`craftingMvp.json` durch `layerNpcs.json` ersetzen (Händlerin, Werkbänke, Veredeln-Prompt); SpawnService warnt bei gleich großen überlappenden Zonen; Regressionstests.
- Akzeptanzkriterien: B-0001 bis B-0003 im Code und in den Daten behoben, Studio-Tests und CI grün, Prüfskripte grün.

### T-0038 – UI aus dem Wald-Playtest: ESC, Chat-Überlappung, EXP-Leiste
- Agent: ui-ux-designer
- Status: erledigt (CI grün, Studio: 697 bestanden)
- Quelle: `production/qa/playtest-waelder-ergebnis.md` (1, 4, 7)
- Aufgabe:
  - ESC (Tastatur) bzw. B (Gamepad) schließt das oberste offene Fenster (Inventar, Händler, Klassen, Skillbaum, Werkbank). Roblox-Menü auf ESC nicht blockieren, wenn kein eigenes Fenster offen ist.
  - Inventar (und andere Fenster) dürfen den Roblox-Chat nicht überdecken: sichere Bereiche prüfen, auf Handy, Tablet, PC.
  - EXP-Leiste im HUD: aktuelle Stufe, XP in der Stufe, Erfahrungsschuld (D-0021) sichtbar. Texte über die Lokalisierung.
- Akzeptanzkriterien: Studio-Tests für reine Logik (z. B. Fensterstapel), CI grün, Prüfschritte im Übergabebericht.

### T-0039 – Sammeln prüft das Werkzeug vor dem Abbauen
- Agent: gameplay-programmer
- Status: erledigt (CI grün, Studio: 697 bestanden)
- Quelle: `production/qa/playtest-waelder-ergebnis.md` (2)
- Aufgabe: Fehlt das passende Werkzeug (Stufe), zeigt die Sammelstelle das sofort (Hinweis am Prompt, Halten startet nicht). Der Server prüft weiterhin beim Abschluss.
- Akzeptanzkriterien: Studio-Test für die Prüfung, CI grün.

### T-0040 – Spec: Skill-Ränge durch Nutzung, Gedächtnispunkte, Wut und Energie (D-0026)
- Agent: game-designer
- Status: Nachtrag nach D-0027 in Arbeit
- Aufgabe:
  - `design/systems/skills.md` umschreiben: Rang-XP je Einsatz (nur bei Treffer/Wirkung, gegen gleichstufige Gegner voll), Ranggrenzen, Schutz gegen Ausnutzen (z. B. kein Rang-XP an Trainingszielen ohne Gegenwehr, Abklingzeit zählt).
  - Gedächtnispunkte: Herkunft (bisherige Skillpunkte), Kosten je Freischaltung, Vergessen/Zurücksetzen.
  - Wut: Aufbau durch Treffen und Getroffenwerden, Abbau außerhalb des Kampfes, Höchstwert. Energie: Höchstwert, schnelle Regeneration. Mana unverändert.
  - Werte in `data/balance/` (skills.json, classSkills.json, skillCast.json), Migration bisher vergebener Punkte beschreiben.
- Akzeptanzkriterien: Spec und Daten konsistent, `tools/balance/check_balance_data.py` grün; Vertrag für T-0041 im Übergabebericht.

### T-0041 – Umsetzung: Skill-Ränge durch Nutzung, Wut und Energie
- Nebenbei: `NpcWorld.positions` warnt fälschlich „unbekannt“, weil CraftService und InventoryService jeweils nur ihre Hälfte übergeben (harmlos, Warnung bereinigen).
- Hinweis: Vertrag nach D-0027 aktualisiert (T-0040 Nachtrag erledigt, siehe production/handoffs/T-0040.md); kann starten.
- Agent: gameplay-programmer (Logik), ui-ux-designer (Ressourcenbalken, Skillbaum)
- Status: erledigt (CI grün, Studio: 745 bestanden)
- Aufgabe: Skill-Code, Ressourcen Wut/Energie, Profil-Migration (neue Version), Skillbaum auf Gedächtnispunkte, Balken in der Skill-Leiste.
- Akzeptanzkriterien: Studio-Tests, CI grün, Migration aus Profil v6 getestet.

### T-0042 – Gegner finden Wege zu erhöhten Spielern (später)
- Agent: gameplay-programmer
- Status: später (Mensch: „kann später angepasst werden")
- Quelle: `production/qa/playtest-waelder-ergebnis.md` (3)
- Aufgabe: Steht ein Spieler auf einer Mauer, die Gegner nicht erreichen, darf er nicht gefahrlos angreifen können (z. B. Fernangriff des Gegners, Rückzug mit Heilung, Mauerkanten unbegehbar machen).

### T-0043 – Besondere Skill-Effekte nach Statpunkten und Stufe (später)
- Agent: game-designer, danach gameplay-programmer
- Status: später (D-0026)

### T-0044 – Namen und Beschreibungen der Klassen-Skills
- Agent: narrative-designer
- Status: erledigt (CI grün, Studio: 759 bestanden)
- Aufgabe: `skill.<id>.name` und `.desc` für alle Klassen-Skills (`data/balance/classSkills.json`) in `data/localization/` (de/en). Die UI zeigt bisher Ersatznamen aus der Id (T-0041-ui).

### T-0045 – Klassen-Skill-Ränge und Freischaltung im Client
- Agent: gameplay-programmer, danach ui-ux-designer
- Status: erledigt (CI grün, Studio: 759 bestanden)
- Aufgabe: Freischalt-Ränge (`unlockRanks`) und Rang je Klassen-Skill im `ClassView` liefern; Klassenfenster zeigt „ab Rang n“ statt „noch gesperrt“. Klären und umsetzen, wie Klassen-Skills auf Slots kommen (Skillbaum oder Klassenfenster).
- Daneben (klein, game-designer): `rankUse.support.threatRadiusStuds` = 40 bestätigen; `stats.json derived.stamina/staminaRegen` entfernen, nachdem `forest_balance.py` und `skill_progress_sim.py` umgestellt sind.

### T-0046 – Sound und Symbole für Ränge und Ressourcen (später)
- Agent: sound-designer, pixel-artist
- Status: Audio erledigt in T-0031 (SFX); Symbole (pixel-artist) später
- Aufgabe: kurzer Klang bei Rangaufstieg, leiser Ton „Ressource fehlt“, Klänge Fenster auf/zu und Stufenaufstieg; Symbole für Wut, Energie, Mana, EP, Schuld.

### T-0047 – Audio in das Spiel einbauen (Wälder)
- Agent: sound-designer (Zuordnung, Mix), gameplay-programmer (Einbau), ui-ux-designer (UI-Klänge)
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: zurückgestellt (D-0029): Audio-Kontingent am 2026-12-22 aufgebraucht; Upload von 58 WAV-Dateien durch den Menschen, sobald wieder frei
- Abhängig von: T-0031, Upload der OGG-Dateien durch den Menschen
- Kontext lesen: `design/audio/sound-list.md`, `design/audio/music-plan.md`, `design/audio-style.md` (Abschnitt 7a)
- Ziel: Asset-IDs in `data/audio/` (Datei je Gruppe), Wiedergabe über die neue Audio-API (AudioPlayer, AudioEmitter, AudioListener, Wire) mit Mix-Gruppen; Musikwechsel Siedlung/Wald/Boss inklusive Phasenüberblendung; SFX an den Hooks aus `sound-list.md`; Lautstärke-Regler in den Einstellungen
- Akzeptanzkriterien: alle Ereignisse aus `sound-list.md` hörbar, keine fest im Code stehenden Asset-IDs, Studio-Tests und CI grün

### T-0048 – FBX-Export: Palettentextur zuverlässig mitliefern
- Agent: 3d-artist
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: erledigt (Maßstab und Farben vom Menschen in Studio bestätigt, 2026-12-22)
- Abhängig von: T-0026
- Kontext lesen: `tools/art/blender/common.py` (FBX-Export, `path_mode="STRIP"`), `design/art/forest-kit.md`
- Ziel: Studio fand die Farbtextur nicht, weil die FBX `forest_palette.png` im eigenen Ordner erwarten, sie aber nur in `assets/models/` lag. Sofortlösung (Teamlead, 2026-12-22): Kopie in jeden FBX-Ordner. Dauerhaft: Export-Skript bettet die Textur ein oder legt die Kopie selbst ab; keine absoluten Pfade in den FBX
- Akzeptanzkriterien: neu erzeugte FBX lassen sich in Studio ohne Texturfehler importieren (Mensch bestätigt), Anleitung angepasst

### T-0049 – Rojo aktualisieren, damit Kit-Modelle synchronisiert werden
- Agent: release-engineer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 170ac24, Studio: 759 bestanden)
- Abhängig von: T-0048
- Kontext lesen: `rokit.toml`, `.github/workflows/ci.yml`, `tools/setup/install_tools.ps1`
- Ziel: Rojo 7.4.4 kann aktuelle `.rbxm` aus Studio nicht lesen (MeshContent, Typ 0x22) und keine MeshParts live synchronisieren. Laut Release Notes: `Content` ab 7.5.0, MeshPart-Sync ab 7.6.0. Auf 7.8.1 heben, Studio-Plugin mitziehen, danach `assets/models/kit/rbxm/*.rbxm` nach `assets/kit/` verschieben und die Übergangskopien direkt unter ReplicatedStorage im Place entfernen. Rückfall: Blockiert die App-Steuerung das neue `rojo.exe`, zurück auf 7.4.4 (nicht umgehen)
- Akzeptanzkriterien: `rojo build` mit Kit-Modellen fehlerfrei, CI grün, Bauteile kommen in Studio über Rojo an

### T-0050 – Mehrfeldrige Kit-Bauteile nur einmal setzen (Portal, Themen-Tor)
- Agent: systems-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 4fdc60e, Studio: 771 bestanden); Toröffnung nach Bosssieg im Abnahme-Playtest prüfen
- Abhängig von: –
- Kontext lesen: `src/server/KitImporter.luau`, `src/shared/KitMapping.luau`, `design/levels/legend.md`
- Ziel: Der Importer setzt je Feld ein Modell: In Lindenrast stehen deshalb 4 Portale (2 x 2 Felder), am Eichenthron 8 Themen-Tore (4 x 2 Felder). Zusammenhängende Felder `O` bzw. `T` sollen ein Modell in der Mitte ergeben (Größe und Ausrichtung mit dem 3d-artist klären). Prüfen, ob mehrere `ExitUp`/`ExitDown`/`Hort` nebeneinander gewollt sind
- Akzeptanzkriterien: ein Portal in Lindenrast, ein Tor am Eichenthron, Tags und Spiellogik unverändert, Studio-Tests und CI grün

### T-0051 – Requisiten, Gegner- und Boss-Modelle ins Spiel einbauen
- Agent: level-designer (Dekorationsregel), gameplay-programmer (Gegner, Boss, Animationen), technical-artist (Import-Einstellungen)
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 231daf3, Studio: 848 bestanden, 54 Uploads); Handy-Leistung Ebene 2 und 6 im Playtest T-0032
- Abhängig von: T-0049, Import der Gegner-Modelle und Animationen in Studio (D-0030)
- Kontext lesen: `design/art/forest-kit.md`, D-0030, D-0031, `production/handoffs/import-dornenhase.md`
- Ziel: Bäume, Büsche, Steine und Pilze in den Wald-Ebenen; Gegner und Knorrmahd mit Modell statt Platzhalter, Animationen für Stehen, Laufen, Angreifen, Sterben
- Akzeptanzkriterien: alle 10 Gegner und der Boss sichtbar mit Modell und Animation, Bauteil-Budget je Ebene eingehalten, Studio-Tests und CI grün

### T-0052 – Themen-Tor am Eichenthron einfassen, offenes Tor sichtbar machen
- Agent: level-designer (Einfassung), 3d-artist und gameplay-programmer (Torflügel)
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für d56f35d, Studio: 781 bestanden); Toröffnung nach echtem Bosssieg im Abnahme-Playtest prüfen
- Abhängig von: T-0050
- Kontext lesen: `production/handoffs/T-0050.md`, `design/levels/legend.md`, `tools/level/make_waldebenen.py`
- Ziel: a) Das Tor in `wald10_eichenthron` steht frei, man kann seitlich daran vorbeilaufen: mit Wand `#` einfassen, sodass nur das Tor hindurchführt. b) Beim offenen Tor läuft man durch sichtbar geschlossene Torflügel: Flügel als eigenes Teil, das bei offenem Tor aufschwingt oder verschwindet
- Akzeptanzkriterien: kein Weg am geschlossenen Tor vorbei (Prüfskript), offen und zu sind klar unterscheidbar, Studio-Tests und CI grün

### T-0053 – Ebenenwechsel: Ausgänge, Portal und Themen-Tor benutzbar machen
- Agent: systems-programmer (Architektur, Server), gameplay-programmer (Auslöser), level-designer (Rand)
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 27554b5, Studio: 814 bestanden). Im Abnahme-Playtest: Handy-Leistung, 2 Spieler in verschiedenen Ebenen, Kampf nahe am Kartenrand
- Abhängig von: T-0052
- Kontext lesen: `design/world/world-plan.md`, `design/tech/architecture.md`, `data/world/places.json`, `src/server/LevelBuilder.server.luau`
- Ziel: Kein Code liest heute `ExitUp`/`ExitDown`, und der Server baut immer nur eine Ebene (`buildLayer`). An den Ausgängen ist der Rand offen, man fällt aus der Welt. Festlegen und umsetzen, wie Spieler zwischen den 10 Wald-Ebenen wechseln (Server prüft Freischaltung), Rand gegen Herunterfallen sichern
- Akzeptanzkriterien: Wechsel n nach n+1 und zurück, kein Herausfallen, Studio-Tests und CI grün

### T-0054 – Ausrüstung wirkt im Kampf
- Agent: gameplay-programmer (Werte: game-designer)
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 169d574, Studio: 887 bestanden); Handy- und Gamepad-Lage im Playtest T-0032
- Abhängig von: –
- Ziel: Angelegte Waffe und Rüstung bestimmen Schaden und Schutz. Heute kommt der Waffenschaden aus der Charakterstufe und die Rüstung ist 0 (`CombatRules.playerAttacker`, `playerDefender`); `InventoryService.getEquipment` wird nicht benutzt
- Akzeptanzkriterien: Schaden und Schutz ändern sich beim An- und Ablegen, Verhalten ohne Ausrüstung festgelegt, Boss-Kalibrierung geprüft, Tests, CI grün

### T-0055 – Heiltränke benutzen
- Agent: gameplay-programmer, ui-ux-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 169d574, Studio: 887 bestanden); Handy- und Gamepad-Lage im Playtest T-0032
- Abhängig von: –
- Ziel: Verbrauchsgegenstände lassen sich im Spiel benutzen (Remote mit Server-Prüfung, Abklingzeit, Bedienung für Touch, Tastatur und Gamepad). Die Boss-Kalibrierung setzt einen Trank alle 30 s voraus
- Akzeptanzkriterien: Trank heilt, wird verbraucht, Abklingzeit nur vom Server entschieden, Tests, CI grün

### T-0056 – Statpunkte verteilen (UI)
- Agent: ui-ux-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: erledigt (CI grün für 169d574, Studio: 887 bestanden); Handy- und Gamepad-Lage im Playtest T-0032
- Abhängig von: –
- Ziel: Fenster zum Verteilen freier Statpunkte. Der Server kann es schon (Remote `AllocateStats`), der Client ruft es nie auf
- Akzeptanzkriterien: Punkte verteilbar mit Vorschau und Bestätigung, Hinweis auf freie Punkte beim Aufstieg, Texte lokalisiert, Touch, Tastatur und Gamepad, CI grün

### T-0057 – Kleinere Kampf-Befunde
- Agent: gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: offen (gefunden bei T-0032)
- Abhängig von: –
- Ziel: (a) Gegner-Beschriftung zeigt lokalisierte Namen statt der Id (`CombatService`); (b) Hornkeiler-Ansturm endet vor dem Spieler, statt auf ihm zu stehen (`MonsterAbilities.runCharge`, Ursache noch zu bestätigen)
- Akzeptanzkriterien: beides in Studio geprüft, Tests, CI grün

### T-0058 – Tränke und Ausrüstung: Nacharbeiten
- Agent: game-designer (a, d), gameplay-programmer (b, c)
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: offen
- Abhängig von: T-0054, T-0055
- Ziel: (a) Normaler Heiltrank (35 %) in den Wäldern erhältlich, die Boss-Kalibrierung setzt ihn voraus; (b) Rüstungsart auch bei Unikaten und nach Klassenwechsel prüfen; (c) Schmuck wirkt; (d) Zweihandwaffen lassen Knorrmahd 25 bis 35 % schneller fallen als simuliert, `combat.md` nennt noch „Rüstung 0“
- Akzeptanzkriterien: Werte entschieden, Tests, CI grün

### T-0059 – Gamepad: X und Y doppelt belegt
- Agent: ui-ux-designer, gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: offen (statisch gefunden, in Studio noch zu bestätigen)
- Abhängig von: –
- Ziel: X und Y lösen Skill 1 und 2 aus und sind zugleich Tasten für Händler, Werkbank, Sammeln (X) und Veredeln (Y). Vermutlich reagieren die Aufforderungen am Gamepad deshalb nicht
- Akzeptanzkriterien: Alle Aufforderungen am Gamepad bedienbar, kein Skill löst dabei aus, CI grün

### T-0060 – Welt: Baum-Hitboxen, Mauerkronen gesperrt, Wasser erkennbar
- Agent: systems-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: Studio: 924 bestanden; Wasser und Mauersperre stichprobenweise geprüft, Stamm- und Busch-Hitbox im Playtest; CI offen (Push)
- Abhängig von: –
- Ziel: (a) Bäume blockieren nur am Stamm statt mit dem ganzen Feld (8 x 8 Studs), Waldränder bleiben dicht; (b) bepflanzte Blöcke und Deko-Büsche verhalten sich einheitlich und erkennbar; (c) niemand kommt auf Mauern, Bäume oder über das Level; (d) Wasser klar als Wasser erkennbar, Beckenwände geschlossen
- Akzeptanzkriterien: Alle Pflichtziele jeder Ebene bleiben erreichbar, Tests, in Studio angesehen, CI grün

### T-0061 – Tanne: unterster Fächer teilweise durchsichtig
- Agent: 3d-artist, Import durch die Hauptsession
- Meilenstein: Erster Abschnitt
- Priorität: Soll
- Status: Studio: importiert (Asset 130369610163530), angesehen; CI offen (Push)
- Abhängig von: –
- Ziel: Ursache finden (Flächenausrichtung, fehlende Unterseite), Modell korrigieren, andere Modelle auf denselben Fehler prüfen
- Akzeptanzkriterien: Tanne aus jedem Winkel geschlossen, in Studio angesehen

### T-0062 – Gegner: Verfolgung, Vorsprünge, Lebensleisten
- Agent: gameplay-programmer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: Studio: 924 bestanden, Sprung auf 6er-Block geprüft, Leisten per Werte geprüft; Ansicht im Playtest; CI offen (Push)
- Abhängig von: –
- Ziel: (a) Gegner verfolgen deutlich weiter als bisher (45 Studs vom Spawnpunkt); (b) Gegner finden Wege um Hindernisse und erklimmen Vorsprünge, die ein Spieler springen kann; (c) Lebensleisten nur in kleinem Umkreis sichtbar, Boss ausgenommen; (d) T-0057 a: Name statt Id in derselben Beschriftung
- Akzeptanzkriterien: Tests, in Studio geprüft, CI grün

### T-0063 – Wald-Ebenen öffnen, Spawns nach Lebensraum
- Agent: level-designer
- Meilenstein: Erster Abschnitt
- Priorität: Muss
- Status: Studio: 924 bestanden, alle Gegner vom Start per Pfad erreichbar (10 Ebenen); CI offen (Push); Playtest offen
- Abhängig von: T-0060, T-0062
- Ziel (Mensch nach Playtest): alles begehbar (innere Waldwände öffnen), Spawns über die ganze Karte und stimmig nach Lebensraum, Siedlungsgegner nicht im tiefsten Wald, niedrigere Arten auch auf höheren Ebenen
- Akzeptanzkriterien: `check_levels`, `check_habitats`, `check_colliders`, `check_waldwelt`, `check_balance_data` grün; Welt unter 20 000 Instanzen; Studio-Tests grün; Playtest

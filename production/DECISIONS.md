# Entscheidungslog

> Jede Entscheidung mit Tragweite (Architektur, Stil, Scope, Tooling). Neueste oben. Nie löschen – überholte Entscheidungen als „ersetzt durch D-xxxx" markieren.

```
### D-0000 – <Titel>
- Datum:
- Entschieden von: <Agent oder Mensch>
- Kontext:
- Entscheidung:
- Verworfene Alternativen:
- Folgen:
```

### D-0017 – Skills: Profil-Version 3, Annahmen aus T-0019
- Datum: 2026-12-19
- Entschieden von: Teamlead
- Kontext: T-0019 (Skill-Logik) braucht den Skill-Stand im Profil und Werte, die die Specs offen lassen.
- Entscheidung: Profil-Version 3 mit Migration v2→v3 (`skills = {ranks, slots, questPoints, resetUsed}`); Server mit älterem Stand lehnen v3-Profile ab (`tooNew`), deshalb immer alle Places gemeinsam aktualisieren (ein Build, D-0013). Zusätzliche Remote `ResetSkills` (Reset nur mit Bestätigung in der UI). Annahmen in `data/balance/skillCast.json` gelten vorläufig, bis der game-designer sie bestätigt (Affinität der Startklasse, Reichweiten ohne Vorgabe, Mana aufgerundet, Heilende Hand nur auf sich selbst, Konterhaltung kontert jeden Treffer, Mana-Regeneration im Kampf erst 5 s nach dem letzten Einsatz).
- Folgen: Klassen-Skills (`classSkills.json`) folgen mit dem Klassenrang-System; `SkillRules.assign` und `SkillCast.plan` werden dann erweitert.
- Betroffen: `src/shared/ProfileMigrations.luau`, `SkillRules`, `SkillCast`, `SkillGeometry`, `src/server/SkillService.luau`, `data/balance/skillCast.json`

### D-0016 – Charakter-Regeln als reine Module, Charakter optional im Profil (T-0017, Logik)
- Datum: 2026-12-18
- Entschieden von: systems-programmer (Vorschlag an den Teamlead)
- Kontext: T-0017. Rassen, Attribute, Stufen, XP und abgeleitete Werte brauchen einen testbaren Kern; Spielregeln laut `stats.md`/`races.md`.
- Entscheidung:
  1. Alle Regeln stehen in reinen Modulen unter `src/shared/` (`StatRules`, `Progression`, `RaceRules`, `ClassRules`, `DerivedStats`, `CharacterRules`) und lesen ausschließlich `data/balance/`. Jedes Modul prüft seine Daten beim Laden; ein Fehler bricht den Serverstart ab.
  2. Der Charakter liegt als optionales Feld `character` im Profil (fehlt = Erstellung offen). Kein Profil-Versionssprung, weil ein fehlendes Feld als leer gilt und noch kein Live-Start war; Invariante (verteilte + freie Punkte = Punkte der Stufe) wird von `CharacterRules.validate` vor jeder Nutzung geprüft, beschädigte Datensätze werden nie verändert.
  3. Erstellung = Rasse + Startklasse (nur Grundklassen). Stufe 1 hat 0 Statpunkte; verteilt wird erst nach Aufstiegen. `AllocateStats` sendet sechs Ganzzahlen (keine Tabelle, wegen Gateway-Regel D-0013 Punkt 3).
  4. `races.json` bekommt `order` (Auswahlreihenfolge, JSON-Objekte haben keine feste Reihenfolge); Rassen-Zubehör als Datenhaken in `data/balance/raceAccessories.json` (Id, Art, Roblox-Attachment, Modell-Verweis leer), Zuordnung ist ein Platzhalter-Vorschlag.
  5. Annahmen: Umverteil-Sperre (24 h) gilt nur für kostenpflichtiges Umverteilen (ab Stufe 11); XP-Überlauf auf Stufe 100 wird als `classPointsPending` vorgemerkt; Kampf-XP wird auf ganze Zahlen gerundet.
- Verworfene Alternativen: Profilversion 3 mit leerer Migration (ohne Nutzen vor dem Live-Start); Tabelle als Client-Argument (verstößt gegen Gateway-Regel); Zahlen als Konstanten im Code (verstößt gegen CLAUDE.md).
- Folgen: `design/tech/architecture.md` (Abschnitt „Charakter“, Remote-Liste), `production/handoffs/T-0017.md`. Nummer D-0016 ggf. umnummerieren, falls parallel doppelt vergeben.

### D-0015 – Level-Pipeline: Legende erweitert, zwei Ausgangszeichen, Modular-Kit mit Platzhaltern (T-0020, T-0015 Teil b)
- Datum: 2026-12-18
- Entschieden von: systems-programmer (Vorschlag an den Teamlead; Legende mit Freigabe des Teamleads erweitert)
- Kontext: AP-14. `R` und Ebenen-Ausgänge fehlten im Parser (T-0015 b, Weltplan Offener Punkt 6); der LevelBuilder baute nur graue Blöcke.
- Entscheidung:
  1. Neue Zeichen: `1` bis `9` (Blöcke), `~` Wasser, `R` Rückkehrpunkt, `W` Wegstein, `M` Monster-Spawnpunkt, `H` Hort-Bereich, `<` Ausgang nach n-1, `>` Ausgang nach n+1. Statt eines Ausgangszeichens zwei, weil die Richtung sonst unbekannt wäre.
  2. Der Parser erzwingt: ein `P`, höchstens ein `R` und ein `W`, `H`, `<` und `>` je als eine zusammenhängende Gruppe (Kantenberührung). Die Pflicht-/Verbotstabelle je Ebenentyp (`normal`, `waystone`, `village`, `capital`, `boss`) liegt in `LevelParser.checkRules`; der Ebenentyp kommt später aus der Ebenenliste.
  3. Modular-Kit: `KitMapping` (rein) ordnet Felder Bauteil-Namen zu, `KitImporter` klont Modelle aus `ReplicatedStorage.Kit` bzw. `ReplicatedStorage` oder baut Platzhalter in Sollgröße. Marker (`R`, `W`, `M`, `H`, `<`, `>`) tragen CollectionService-Tags; der Spielerstart bleibt immer eine `SpawnLocation`.
  4. Wasser ist vorerst ein durchlässiger Platzhalter-Part über einem Bett (kein Terrain-Wasser); Schwimmen ist offen.
- Verworfene Alternativen: ein Ausgangszeichen plus Richtungsdatei (zweite Datei je Level, leicht inkonsistent); Marker nur über Namen finden (brüchig); Wasser als Terrain (Entscheidung Terrain/Parts steht aus, `art-style.md` Abschnitt 9).
- Folgen: `design/levels/legend.md`, `design/tech/architecture.md`, `data/balance/world.json` (6 neue Schlüssel), `data/levels/probewelt.txt`. Falls die Nummer D-0015 parallel doppelt vergeben wurde, bitte umnummerieren.

### D-0014 – Selene läuft in GitHub Actions
- Datum: 2026-12-18
- Entschieden von: Mensch (Weg B)
- Kontext: Die Intelligente App-Steuerung blockiert `selene.exe` (Code-Integrity-Ereignis 3077, Policy {0283ac0f-fff1-49ae-ada1-8a933130cad6}); sie kennt keine Ausnahmen. Ausschalten wäre dauerhaft.
- Entscheidung: Selene bleibt Pflicht. Es läuft in einer GitHub-Action (StyLua-Check, Selene, `rojo build`) bei jedem Push und Pull Request. Ein Code-Ticket gilt erst mit grüner CI als abgenommen. Lokal laufen weiter StyLua und `rojo build`.
- Folgen: `CLAUDE.md` Regel 3, T-0022

### D-0013 – Gemeinsame Bausteine: ein Build für alle Places, zentrales Remote-Gateway, Registry mit Idempotenz (T-0016)
- Datum: 2026-12-18
- Entschieden von: systems-programmer (Vorschlag an den Teamlead)
- Kontext: T-0016 (AP-10). Place-Aufteilung Hub + 10 Themen (D-0008 Punkt 15); Rojo baut je Projektdatei genau eine Place-Datei.
- Entscheidung:
  1. Alle 11 Places bekommen denselben Build aus `default.project.json`. Die Rolle eines Servers (hub, theme01–theme10, sonst dev) folgt aus `game.PlaceId` über `data/world/places.json` (`PlaceRules`). Eigene Projektdateien je Place erst, wenn ein Place eigenen Studio-Inhalt braucht.
  2. `Workspace.StreamingEnabled = true` im Projekt (feasibility Abschnitt 0).
  3. Alle Remotes stehen in `src/shared/RemoteDefinitions.luau`; `RemoteGateway` prüft Rate, Anzahl, Typ und Bereich zentral, bevor ein Handler läuft. Tabellen und Instanzen als Client-Argumente sind nicht vorgesehen. Bei Verstößen nur Log (gedrosselt), kein automatischer Kick.
  4. Registry besonderer Items: Besitzwechsel an einen Spieler nur mit Erwerbsweg (`via`); ein wiederholter, schon angekommener Wechsel (gleiche Besitzer, gleicher `reason`) gilt als Erfolg ohne Schreiben.
  5. Profilmigration läuft auf einer Kopie; abgelehnte Profile (zu neu, ungültig) bleiben unverändert, die Sitzung wird freigegeben, der Spieler gekickt. Nach der Migration füllt ProfileStore `Reconcile` fehlende Felder aus dem Template.
  6. ProfileStore liegt unverändert unter `src/server/Packages/`, ausgenommen von StyLua, Selene und Editor-Bereinigung; `.gitignore` ignoriert `Packages/` nur noch im Wurzelordner.
- Verworfene Alternativen: 11 Projektdateien mit Mehr-Place-Build (heute ohne Nutzen, 11-fache Pflege); Remote-Prüfung je Feature (uneinheitlich, leicht vergessen); Kick bei Remote-Verstößen (Fehlalarme bei Lag, Entscheidung für den Teamlead).
- Folgen: `design/tech/architecture.md` (Abschnitte Spielerprofil, Remotes, Item-Registry, Regionen-Raster, Places, Fremdcode); der Mensch trägt nach dem Veröffentlichen die PlaceIds in `data/world/places.json` ein.

### D-0012 – ProfileStore für Spielerprofile freigegeben
- Datum: 2026-12-18
- Entschieden von: Mensch
- Entscheidung: ProfileStore (github.com/MadStudioRoblox/ProfileStore, Apache-2.0) wird für PlayerData verwendet. Der systems-programmer darf `ProfileStore.luau` aus dem offiziellen Repo herunterladen; vor dem Einbau liest er die Datei vollständig (keine versteckten Aufrufe, kein `require` per Asset-ID, kein HTTP). Copyright- und Lizenzhinweis bleiben unverändert; Lizenz und Commit-Stand werden in `design/licenses.md` eingetragen. Ablage unter `src/server/Packages/`.
- Folgen: T-0016

### D-0011 – Eroberte Dörfer werden nur durch Spieler befreit (T-0011)
- Datum: 2026-12-18
- Entschieden von: Mensch
- Entscheidung: Ein erobertes Dorf wird nie von selbst frei, nur durch Besiegen des Hort-Anführers. Schutz bleibt: mindestens ein freies Dorf je Thema, 14-Tage-Rückgabe der Kontor-Ware.
- Folgen: `design/systems/conquest.md` (bereits so), keine Änderung nötig

### D-0010 – Grundregeln Weltzustand und Datenhaltung (T-0010)
- Datum: 2026-12-18
- Entschieden von: Teamlead (Vorschlag systems-programmer)
- Entscheidung:
  1. Der DataStore ist die Wahrheit; MemoryStore nur für heiße, kurzlebige Daten mit Ablaufzeit (aktive Siedlungen, Sperren, Warteschlangen), MessagingService nur für Benachrichtigungen
  2. Zustandswechsel (Besitz, Tor, Siedlung, legendäre Klassen) nur per Vergleichen-und-Tauschen (`UpdateAsync`)
  3. Der Weltzustand für alle Server ist maßgeblich; Server zeigen ihn mit bis zu ca. 60 s Verzögerung
  4. Alle 5 legendären Klassen liegen in einem Schlüssel `legendary`, damit „höchstens eine je Spieler“ atomar bleibt
  5. Das Themen-Tor ist eine reine Zeitfunktion (Sieg-Zeitpunkt + Respawn), ohne Leader-Server
- Folgen: `design/tech/feasibility.md` Abschnitt 5 und 1.7; Grenzwerte L9 und L19 vor den Baustein-Tickets gezielt prüfen

### D-0009 – Boss-Respawn, Raid-Größe, Legendär, Inaktivität (T-0008)
- Datum: 2026-12-18
- Entschieden von: Mensch (Punkte 1–4), Teamlead (Punkte 5–7)
- Kontext: Offene Fragen aus T-0008
- Entscheidung:
  1. Respawn der Themen-Bosse: 8 h (Themen 1–2), 12 h (3–4), 16 h (5–6), 24 h (7–8), 48 h (9–10)
  2. Höchstens 20 Spieler je Bosskampf
  3. Höchstens eine legendäre Klasse je Spieler
  4. Inaktivitätsfrist 30 Tage; per Spielerhandel erworbene Einzelstücke bleiben beim Spieler
  5. Das Themen-Tor sperrt nur Spieler, die die nächste Hauptstadt nie betreten haben; wer sie betreten hat, behält Portal und Wegstein
  6. Handelskontor in jeder Hauptstadt und jedem Dorf; bei Eroberung des Dorfs gesperrt
  7. Rückkehrpunkt vor jeder Boss-Arena; Hauptstadt-Portal verbindet freigeschaltete Hauptstädte und den Hub
- Folgen: `design/systems/*`, `design/world/*`

### D-0008 – Grundentscheidungen zur Fantasy-Welt (R-0001)
- Datum: 2026-12-18
- Entschieden von: Mensch
- Kontext: Offene Fragen aus `design/plan-fantasywelt.md` (Abschnitt 7) und den Specs T-0005 bis T-0007.
- Entscheidung:
  1. D-0007 bestätigt: 10. Thema Wüste & Ruinen; „nach DnD“ = klassische Archetypen, eigene Zahlen, Texte und Namen.
  2. Stufenobergrenze 100, etwa 150 Spielstunden; Ebene n = Stufe n.
  3. Rassen als Zubehör am eigenen Avatar, keine eigenen Rassenmodelle.
  4. Klassen-Kombination verbraucht beide Eingangsklassen. Jede legendäre Klasse erhält **nur der erste Spieler über alle Server** (weltweit einmalig).
  5. Kein PvP, nur PvE.
  6. Handelskontor **je Stadt** (getrennte Märkte), nur Sofortkauf. Fällt eine Stadt an Monster, ist ihr Kontor gesperrt; eingestellte Ware bleibt erhalten.
  7. Direkthandel für alle Spieler, mit beidseitiger Bestätigung.
  8. Tracking besonderer Items: Server verfolgt genau, Spieler erfahren nur Gerüchte.
  9. Inaktive Konten: (a) von Händlern gekaufte Einzelstücke gehen an Händler zurück; (b) von Spielern hergestellte Gegenstände bleiben beim Spieler; (c) Welt-Quest-Items, die für den Weltfortschritt nötig sind, kommen nach längerer Inaktivität wieder in Umlauf. Der Spieler erhält beim Zurückkehren eine kindgerechte Meldung (z. B. „Dein Held hat sein Erbstück weitergegeben, damit die Welt weiterkommt“). Frist legt der game-designer vor.
  10. Kartenfälschung ist gewollt, aber für erfahrene Kartografen erkennbar; eine falsche Karte kann in die Irre führen, kostet aber nie Items.
  11. Stadtangriffe laufen auf jedem Server (Weltzustand bestimmt das Ziel).
  12. Städte: pro Thema eine **Hauptstadt** auf Ebene x1 (mit Portal, nie dauerhaft eroberbar) plus **2–3 Dörfer/Außenposten** auf anderen Ebenen. Monster können Dörfer erobern; eine eroberte Siedlung wird zum **Boss-Hort**, die Monsterfraktion entwickelt sich durch die Eroberung weiter und kann weitere Siedlungen derselben Ebene erobern. Spieler holen sie durch Besiegen des Hort-Bosses zurück.
  13. Portale zwischen den Ebenen liegen **nicht in Siedlungen**, außer dem Portal der Hauptstadt auf Ebene x1.
  14. Themen-Bosse (x0) sind Gatekeeper: schwer, solo möglich aber extrem schwer, Gruppe empfohlen, Raids möglich; Werte skalieren mit der Gruppengröße. Nach dem Sieg ist der Weg ins nächste Thema **für alle Spieler auf allen Servern** offen, bis der Boss nach längerer Zeit respawnt. Belohnungen erneut erhältlich. Bosse lassen einzigartige Gegenstände und **Monsterkerne** fallen (Material für hochwertige Ausrüstung).
  15. Ein Place je Thema plus Hub (11 Places).
  16. Private Test-Experience für Mehrserver-Tests ab Phase 3 – veröffentlicht der Mensch.
  17. Spielerprofile: bewährtes Open-Source-Modul mit Session-Sperre vorschlagen; Lizenz prüft und gibt der Mensch frei.
- Verworfene Alternativen: siehe Abschnitt 7 in `design/plan-fantasywelt.md` (Stand vor der Entscheidung).
- Folgen: Specs und Weltplan anpassen (T-0008): Dörfer je Thema, Portallage, globales Themen-Tor mit Boss-Respawn, Boss-Skalierung, Monsterkerne, legendär weltweit einmalig, Regeln für inaktive Konten, Kontor je Stadt. Machbarkeit: globales Tor und weltweit einmalige Legendäre nutzen den Weltzustand (DataStore) wie Markt und Roaming.

### D-0007 – Auslegung von R-0001 (Fantasy-Welt): Themen, Rassen und Regelvorlage
- Datum: 2026-12-18
- Entschieden von: Teamlead, vom Menschen bestätigt (D-0008)
- Kontext: R-0001 nennt 9 Themen für 100 Ebenen zu je 10 und verlangt Rassen, Klassen und Stats „nach DnD“. CLAUDE.md verbietet Namen und Inhalte anderer Spiele und Marken.
- Entscheidung:
  1. 10. Thema: **Wüste & Ruinen**. Reihenfolge der Themen = Schwierigkeitskurve (Wälder zuerst, Hölle zuletzt).
  2. „Nach DnD“ heißt: klassische Fantasy-Archetypen und allgemeine Mechaniken (sechs Attribute, Rassenboni, Klassenrollen). Allgemein gebräuchliche Begriffe (Mensch, Elf, Zwerg, Ork, Gnom, Halbling …; Krieger, Magier, Kleriker …) sind erlaubt. Begriffe, die typisch für ein bestimmtes Regelwerk sind, bekommen eigene Namen. Zahlen, Formeln, Würfelregeln, Texte und Tabellen sind eigen. Der Markenname erscheint nirgends im Spiel, in Code oder Commits.
- Verworfene Alternativen: 1:1-Übernahme von Rassen-, Klassen- und Regeltexten (Rechtsrisiko).
- Folgen: Agenten in T-0005 bis T-0007 halten sich daran; Abweichungen an den Teamlead.

### D-0006 – Logik-Tests laufen in Roblox Studio statt mit Lune
- Datum: 2026-12-18
- Entschieden von: Mensch (auf Vorschlag des Teamleads)
- Kontext: Die Windows-Anwendungssteuerung blockiert `lune.exe` (os error 4551). Rojo, StyLua und Selene laufen.
- Entscheidung: Tests als `tests/<Name>.spec.luau`, ausgeführt von `TestRunner.server.luau` nur in Studio (T-0004). Agenten schreiben Tests, der Mensch startet sie und meldet das Ergebnis. Lune aus `rokit.toml` entfernt.
- Verworfene Alternativen: Freigabe für Lune (bei Intelligenter App-Steuerung nur durch komplettes Abschalten möglich); ganz ohne Logik-Tests.
- Folgen: Agenten können Tests nicht selbst ausführen; Prüfschritte stehen im Übergabebericht. Ersetzt den Lune-Teil von D-0003.

### D-0005 – Level-Aufbau: reiner Parser, ein Part pro Feld, Ursprung in der Levelmitte
- Datum: 2026-12-17
- Entschieden von: systems-programmer (T-0002)
- Kontext: Aus ASCII-Leveln (`data/levels/*.txt`) soll beim Serverstart eine Welt entstehen; die Logik soll headless testbar sein.
- Entscheidung: `LevelParser.parse(text)` ist rein und gibt `(Level?, Fehlermeldung?)` zurück statt zu werfen. Der Server-Builder baut den kompletten Ordner zuerst ohne Parent und hängt ihn erst am Ende als `Workspace.Level` ein; bei Fehlern gibt es nur eine Meldung und keine Welt. Ein verankerter Part pro Boden-Feld plus einer je Wand/Block. Levelmitte = Weltursprung, Bodenoberkante Y = 0, Reihe nach unten = +Z.
- Verworfene Alternativen: Parser wirft Fehler (umständlicher zu testen und zu melden); Felder zu großen Parts zusammenfassen (mehr Code, für Testwelt unnötig).
- Folgen: Für große prozedurale Welten muss der Builder später Parts zusammenfassen oder Kit-Modelle setzen. Details in `design/tech/architecture.md`.

### D-0004 – Nur Modelle aus dem Claude-Pro-Abo
- Datum: 2026-12-17
- Entschieden von: Mensch
- Kontext: Fable, 1-Mio.-Kontext-Varianten und Fast Mode können im Pro-Plan Nutzungsguthaben kosten.
- Entscheidung: Agenten und Hauptsession nutzen nur `opus`, `sonnet`, `haiku`. Teamlead (Hauptsession, `.claude/settings.json`) läuft auf `opus`.
- Verworfene Alternativen: Teamlead auf `fable` (stärker, braucht aber Guthaben).
- Folgen: Nutzungsguthaben im Konto ausgeschaltet lassen, damit nach Erreichen der Limits nichts kostet.

### D-0003 – QA: Tests auf das Nötigste beschränken
- Datum: 2026-12-17 (übernommen aus dem Vorgängerprojekt)
- Entschieden von: Mensch
- Kontext: Viele Tests für Randfälle und Datenwerte sowie volle Testläufe pro Ticket kosten Token und Pflege.
- Entscheidung: Höchstens ein Test je automatisch prüfbarem Akzeptanzkriterium, keine doppelten Tests, Regressionstest nur für Bugs mit Schweregrad hoch/mittel, keine Tests für Getter, Konstanten, Datenwerte, Engine-Verhalten und Texte. Pro Ticket nur die betroffenen Tests; alles nur bei Meilenstein und Update. Ausgaben gefiltert lesen, Bericht als knappe Tabelle (`qa-tester.md`).
- Verworfene Alternativen: QA nur auf Anforderung (Akzeptanzkriterien blieben ungeprüft).
- Folgen: Seltene Randfälle fallen später auf, spätestens bei der Regression vor einem Update.

### D-0002 – Modellwahl je Agent nach Kosten
- Datum: 2026-12-17 (übernommen aus dem Vorgängerprojekt)
- Entschieden von: Mensch
- Kontext: Token-Verbrauch senken, ohne Nacharbeit zu erzeugen. Im Pro-Abo verbrauchen teurere Modelle das 5-Stunden- und Wochenlimit schneller. Verhältnis laut API-Preisen (je 1 Mio. Token Eingabe/Ausgabe): Opus 4/20 $, Sonnet 2/10 $, Haiku 0,10/0,50 $.
- Entscheidung:
  - `opus`, effort `high`: teamlead, game-designer, systems-programmer (Fehler ziehen sich durch alle Folge-Tickets)
  - `sonnet`, effort `medium`: gameplay-programmer, technical-artist, 3d-artist, ui-ux-designer, level-designer, qa-tester, composer, narrative-designer
  - `haiku`, effort `high`: pixel-artist, sound-designer, release-engineer; `haiku`, effort `medium`: marketing-manager
  - Teamlead stuft pro Auftrag über den `model`-Parameter hoch, wenn ein Ticket gescheitert oder ungewöhnlich schwer ist. Aufträge verweisen auf das Ticket in `BACKLOG.md` statt es abzuschreiben.
- Verworfene Alternativen: alle auf `haiku` (Nacharbeit über den Teamlead frisst die Ersparnis bei Code-Tickets auf); alle auf `sonnet` (verschenkt bei einfachen Skript-Tickets viel).
- Folgen: Haiku-Agenten bei den ersten Tickets beobachten; scheitert einer wiederholt, dauerhaft auf `sonnet` stellen.

### D-0001 – Neustart als Roblox-Projekt, nur Agent-Team übernommen
- Datum: 2026-12-17
- Entschieden von: Mensch
- Kontext: Das Agent-Team soll für eine Roblox-Experience arbeiten. Das bisherige Godot-Spiel bleibt im eigenen Repo (`Zweitbester/Game`) und lokal in `C:\Users\TestUser\Game`.
- Entscheidung: Repo `Zweitbester/Roblox` mit frischer Historie. Übernommen: 14 Fach-Agenten und Teamlead (auf Roblox umgeschrieben), Projektregeln, Vorlagen, Audio-SoundFont mit Lizenz. Neu: Luau mit `--!strict`, Rojo-Projekt (`default.project.json`), StyLua, Selene, Lune-Tests, Rokit für Werkzeugversionen, StyLua-Format-Hook. 3D weiter per Blender-Skript, Export FBX/glTF für den 3D-Importer.
- Verworfene Alternativen: Godot-Inhalte im Repo behalten (passen nicht zu Roblox); Arbeit nur in Studio ohne Dateien (nicht versionierbar, Agenten können Studio nicht bedienen).
- Folgen: Alles, was Roblox-Dienste zur Laufzeit braucht, prüft der Mensch per Playtest in Studio. Upload von Assets, Veröffentlichen und Monetarisierung macht nur der Mensch.

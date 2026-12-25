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

### D-0038 – Offene Wald-Ebenen, Spawns nach Lebensraum, niedrige Arten wachsen mit
- Datum: 2026-12-25
- Entschieden von: Mensch („alles begehbar“, „Wände öffnen“); Ausgestaltung level-designer (T-0063), Bestätigung im Playtest offen
- Kontext: Gegliedert waren die Ebenen durch Waldwände (Ebene 4 und 9 zu 77 %); Spawns lagen in Rechtecken ohne Bezug zum Gelände.
- Entscheidung:
  1. `#` bleibt nur für Kartenrand, Gebäude (Häuser, Zelte, Stadtpalisade Lindenrast), Boss-Arena mit Tor-Gang und einzelne Bäume. Gliederung durch Stufen (höchstens eine je Schritt), Bäume und Wasser.
  2. Jede Art hat einen Lebensraum (`tools/level/habitats.py`, Tabelle in `design/levels/wald-ebenen.md`); kein Spawn in oder direkt an Siedlungen; Waldräuber nur in Lagern und an Wegen.
  3. Arten dürfen auf höheren Ebenen stehen und bekommen dort die Stufe der Ebene (`ForestRules.levelFor`: nur noch nach unten begrenzt; ersetzt für die Obergrenze stats.md Regel 5 bei Gegnern). Nie höhere Arten auf niedrigeren: Die zwei Grauwölfe vor Lindenrast sind jetzt Dornenhasen.
- Folgen: Wipfelweg ist eben mit begehbaren Kronenhügeln statt Stegen zwischen Blattwänden (Spawns gibt es nur auf ebenem Boden). Welt höchstens 19 554 Instanzen (vorher 18 921). game-designer bitte stats.md Regel 5 angleichen.

### D-0037 – Bäume sperren am Stamm, Wandkronen sind für Figuren gesperrt, Wasser bleibt aus Parts
- Datum: 2026-12-23
- Entschieden von: systems-programmer (T-0060, nach Playtest des Menschen); Werte sind Startwerte, Bestätigung durch Teamlead und Playtest offen
- Kontext: Baumfelder waren unsichtbare Wände über 8 × 8 Studs (D-0035), Büsche ohne Kollision; von Blöcken kam man auf die Mauern; das Wasser in Ebene 7 war braun auf braun und seine Becken seitlich offen.
- Entscheidung:
  1. Eine Baumgruppe sperrt nur an den Stämmen, wenn die Felder direkt um sie herum zusammenhängen. Trennt sie zwei Seiten, wird sie zur sichtbaren Wand. Ersetzt in D-0035 den Punkt „Wand unter dem Baum bleibt unverändert“.
  2. Große Büsche am Boden bekommen einen festen Kern nur für Figuren, nie neben Blöcken und nie in ein Feld breiten Gängen. Begehbare Blöcke tragen einen hellen Tritt.
  3. Über jeder Wand steht ab 12 Studs ein unsichtbarer Quader (48 hoch) in der Kollisionsgruppe der Randwände.
  4. Böden reichen bis zur Unterkante des Wasserbetts und schließen so die Becken. Wasser: dünne, klar gefärbte Fläche mit hellem Uferstreifen.
- Verworfene Alternativen: unsichtbare Stege zwischen Bäumen (wieder nicht sichtbare Sperren); höhere Wände (verdecken die Kamera); Kollision am Baum-Mesh (Krone sperrt mit, Genauigkeit je Import verschieden); Terrain-Wasser (Figuren könnten schwimmen statt waten, eine Farbe für alle Ebenen und damit kein Schlammsumpf, 4-Stud-Raster passt nicht zu 2,5 Studs Wassertiefe, teurer auf dem Handy).
- Folgen: Durch Baumlücken kann man gehen, sehen und schießen, Gegner ebenso. Deckung bieten nur noch Stämme. Mehr unsichtbare Körper (Welt höchstens rund 18 900 Instanzen). Details: `design/tech/architecture.md`, „Kollision und Sperren“.

### D-0036 – Gegner-Modelle und Animationen baut jeder Client selbst
- Datum: 2026-12-22
- Entscheider: gameplay-programmer (Teilauftrag T-0051d, Bestätigung durch Teamlead offen)
- Entscheidung:
  - Der Server behält nur das unsichtbare Wurzelteil und meldet über Attribute, was zu sehen ist (Trefferzeitpunkt, Ziel, Tod). Modell, Drehung und Animation entstehen auf dem Client.
  - Grund: keine Bones und Spuren im Netz, Animation nur in Sichtweite, Trefferzeit über die gemeinsame Serverzeit statt über die Netzverzögerung, Spiellogik und Trefferkörper unverändert.
  - Folge: Was Modelle betrifft (Effekte, Sound am Körper), hängt am Client unter `Workspace.MonsterVisuals`, nicht am Server-Modell.
- Betrifft: `design/tech/architecture.md` „Gegner-Modelle und Animationen“, T-0051

### D-0035 – Wald-Dekoration: Wände bleiben als unsichtbare Blöcke, Requisiten ohne jede Spielwirkung
- Datum: 2026-12-22
- Entschieden von: systems-programmer (T-0051b); Werte sind Startwerte, der Mensch prüft sie im Playtest
- Kontext: Kleine `#`-Gruppen sind laut Design Bäume; Kampf, Sichtlinie und Gegnerbewegung hängen an den Wand-Parts.
- Entscheidung: Unter einem Baum bleibt die Wand in Größe, Kollision und Abfragen unverändert und wird nur unsichtbar. Alle Requisiten sind ohne Kollision, Abfragen und Touch. Regel rein und deterministisch in `DecorRules`, Werte in `data/world/layerDecor.json`, Budget 1400 je Ebene.
- Verworfene Alternativen: Kollision am Baum-Mesh statt am Block (ändert Sichtlinien und Wege); Kit-Modell `Wall` (kein Zusammenfassen, eine Instanz je Feld); Dekoration auf dem Client (jeder Client müsste die unsichtbaren Wände selbst absichern).
- Folgen: Zwischen Bäumen sieht man hindurch, kann aber nicht durchschießen; die Kamera wird dort nicht mehr vorgeschoben.

### D-0034 – Ebenenwechsel zu Fuß ist innerhalb eines Themas immer frei
- Datum: 2026-12-22
- Entschieden von: Teamlead (T-0053)
- Kontext: Laut Weltplan gelten Freischaltungen nur für die Wegstein-Schnellreise und den Themenwechsel.
- Entscheidung: Die Ausgänge `<` und `>` sind ohne Freischaltung, Stufen- oder Kampfsperre benutzbar; Betreten genügt. Portal und Themen-Tor zeigen nur einen Hinweis, bis die Ziel-Places veröffentlicht sind.
- Verworfene Alternativen: Ebene n+1 erst nach Ziel in Ebene n freischalten (steht nicht im Weltplan).
- Folgen: Keine gespeicherte Freischaltung, Profilformat unverändert. Wegstein-Schnellreise und Themenwechsel brauchen später eine eigene Freischaltprüfung auf dem Server.

### D-0033 – Alle Ebenen eines Themas in einem Server: Raster um den Ursprung, Ebene je Spieler als Serverwahrheit
- Datum: 2026-12-22
- Entschieden von: systems-programmer (T-0053a); Werte sind Startwerte, der Mensch prüft sie im Playtest
- Kontext: D-0008 Punkt 15 (ein Place je Thema), bisher baute der Server genau eine Ebene um den Ursprung, und alle Dienste lasen „die“ Ebene.
- Entscheidung:
  1. Ein Themen-Place baut sein Thema; Entwicklung und Hub wählen in `layers.json` (`buildTheme` vor `buildLayer` vor `devLevel`). Stand: `buildTheme` 1.
  2. Ebenen liegen in X/Z versetzt in einem Raster um den Ursprung (4 Spalten, Abstand 1536 Studs), Höhe überall gleich.
  3. Die Ebene eines Spielers ändert nur der Server über `LayerWorld.travel`; die Position ist kein Beweis, eine Figur außerhalb ihrer Ebene wird zurückversetzt.
  4. Nur die SpawnLocation der untersten Ebene ist aktiv.
  5. Gegner und KI nur in Ebenen mit Spielern (30 s Nachlauf); Bosse rechnen immer.
  6. Streaming: Zielradius 768, `Opportunistic`, `MinimumRadiusPause`.
  7. Kein Profilfeld für die aktuelle Ebene: Nach einem Neubeitritt Start in Ebene 1 (Wegsteine bringen später die Schnellreise).
- Verworfene Alternativen: Ebenen übereinander (Sicht durch Lücken, Raycasts von oben träfen die Ebene darüber); ein Server je Ebene mit Teleport (widerspricht D-0008, lange Wechsel); Ebene aus der Position ableiten (ein manipulierter Client könnte Freischaltungen umgehen); Ebenen erst beim Betreten bauen (bei wenigen Tausend Instanzen unnötig).
- Folgen: `design/tech/architecture.md`, Abschnitt „Ebenen im selben Server“; `WorldLayer` entfällt. Teil b) baut Auslöser, Freischaltung und Rand auf `LayerWorld.travel`.

### D-0032 – Portal und Themen-Tor: ein Modell je Feldgruppe, unsichtbare Sperre am Tor
- Datum: 2026-12-22
- Entscheider: systems-programmer (T-0050); Maße sind Startwerte, der Mensch prüft sie im Playtest
- Entscheidung:
  - Je zusammenhängender Gruppe `O`/`T` ein Kit-Modell, gleichmäßig skaliert nach Gruppenbreite (`data/balance/world.json`, `groupModels`), Vorderseite zum Spielerstart.
  - Am Themen-Tor sperrt allein ein unsichtbarer Part über die Gruppe (`gateBarrierHeight`); das Modell hat keine Kollision. So schaltet `BossService` das Tor auch mit Kit-Modell.
  - `<`, `>`, `H` bleiben je Feld.
- Betrifft: `design/levels/legend.md`, `design/tech/architecture.md`, `production/handoffs/T-0050.md`

### D-0031 – Blickrichtung der Gegner-Modelle bleibt +Z
- Datum: 2026-12-22
- Entscheider: Mensch
- Entscheidung:
  - Der FBX-Export wird nicht geändert. Dornenhase und Knorrmahd blicken in Studio nach +Z, also entgegen `LookVector`; für die übrigen Gegner ist das wegen des gemeinsamen Exports anzunehmen, aber nicht geprüft.
  - Folge: Spielcode, der Gegner-Modelle ausrichtet, muss sie um 180° um die Y-Achse drehen. Die Angabe „Blickrichtung = -Z“ in `design/art/forest-kit.md` Abschnitt 2 gilt für importierte Gegner nicht.
- Betrifft: `production/handoffs/import-dornenhase.md`, T-0027 (Gegner-Rigs)

### D-0030 – Claude darf Assets in Roblox Studio importieren
- Datum: 2026-12-22
- Entscheider: Mensch (Freigabe), Teamlead (Ablauf und Grenzen)
- Entscheidung:
  - Die Hauptsession darf eigene Assets aus `assets/` über den MCP-Server `Roblox_Studio` hochladen und in Studio einfügen. Bisher machte das nur der Mensch.
  - Rückfrage beim Menschen vor Audio- und Video-Uploads, bei mehr als 10 Uploads auf einmal und vor dem Überschreiben oder Löschen vorhandener Instanzen.
  - Veröffentlichen, Käufe und Robux bleiben beim Menschen. Fach-Agenten laden weiterhin nichts hoch.
- Betrifft: `CLAUDE.md` (Abschnitt „Asset-Import in Roblox Studio“)

### D-0029 – Upload-Limits von Roblox einplanen, Audio-Upload verschoben
- Datum: 2026-12-22
- Entscheider: Mensch
- Entscheidung:
  - Limits laut Mensch: 100 Audiodateien pro Monat, 20 Videodateien pro Tag. Roblox nahm OGG nicht an, WAV schon.
  - Der Audio-Upload der Wälder (53 SFX, 5 Musikstücke) ist verschoben; Phase 2 läuft ohne Ton weiter.
  - Neue Audio-Aufträge planen das Monatsbudget ein: wenige Varianten je Ereignis, Tonhöhen-Variation über PlaybackSpeed statt zusätzlicher Dateien, Klänge themenübergreifend wiederverwenden. Jede Lieferung nennt die Zahl der Uploads und eine Reihenfolge nach Priorität.
  - Erst hochladen, wenn die Dateien abgehört und endgültig sind: Jeder erneute Upload zählt.
- Betrifft: `CLAUDE.md`, T-0047, `design/audio/sound-list.md`, `design/audio/music-plan.md`

### D-0028 – Musik wird in GitHub Actions gerendert; SFX-Konventionen
- Datum: 2026-12-21
- Entscheider: Mensch (Rendern in CI), Teamlead (SFX-Konventionen aus T-0031)
- Entscheidung:
  - Die Intelligente App-Steuerung blockiert `libfluidsynth-3.dll` (Code Integrity 3077). Musik wird deshalb wie Selene (D-0014) in GitHub Actions unter Linux mit FluidSynth gerendert; die OGG-Dateien kommen als Artefakt zurück. Lokal wird FluidSynth nicht verwendet und nicht umgangen.
  - SFX: neue Lautheits-Untergruppe „B-leise“ (Peak −10 dBFS, RMS −26 dBFS) für Fenster, „Ressource fehlt“, Takt; Dateinamen-Schema `sfx_<klasse>_<ereignis>_NN`, `sig_*` für Signaturen, `amb_*` für Ambience (siehe `design/audio-style.md`).
- Betrifft: `.github/workflows/`, `tools/audio/music/`, `design/audio-style.md`, `CLAUDE.md` (Audio-Zeile)

### D-0027 – Auch Klassen-Skills steigen im Rang, Rang-Boni, steile Rangkurve
- Datum: 2026-12-20
- Entscheider: Mensch (Antwort auf offene Fragen aus T-0040)
- Entscheidung:
  - Klassen-Skills steigen ebenfalls durch Einsatz im Rang (ersetzt die Annahme „Klassen-Skills ohne Ränge“).
  - Höhere Ränge schalten besondere Boni des Skills frei (nicht nur mehr Zahlenwert).
  - Rangkurve: die ersten Ränge brauchen wenig Rang-XP, hohe Ränge sehr viel. Leitprinzip: „Mittelmaß erfordert wenig Aufwand, echte Meisterschaft verlangt anhaltende, bewusste Übung.“
  - Der Klassen-Skill „Wutstau“ behält seinen Namen.
- Betrifft: `design/systems/skills.md`, `design/systems/class-skills.md`, `data/balance/skills.json`, `classSkills.json`, Vertrag für T-0041

### D-0026 – Skill-Fortschritt durch Nutzung, Wut und Energie (Playtest Wälder)
- Datum: 2026-12-20
- Entscheider: Mensch (Rückmeldung zum Wald-Playtest)
- Entscheidung:
  - Skills steigen durch häufige Verwendung im Rang, nicht mehr durch Skillpunkte.
  - Skillpunkte heißen künftig Gedächtnispunkte und schalten Skills nur frei (Anzahl gleichzeitig beherrschter Skills begrenzt).
  - Nahkampf-Skills verbrauchen **Wut**, Fernkampf-Skills **Energie**, Magie weiter **Mana**. Ausdauer als Skill-Ressource entfällt.
  - Später (eigenes Ticket): Besondere Skill-Effekte abhängig von Statpunkten und Stufe.
- Details (Aufbau und Abbau von Wut, Regeneration von Energie, Rang-XP je Einsatz, Migration der bisher vergebenen Punkte) legt der game-designer fest und dokumentiert sie als Annahmen.
- Betrifft: `design/systems/skills.md`, `data/balance/skills.json`, `classSkills.json`, `skillCast.json`, Skill-Code, Profil-Migration, Skill-UI

### D-0025 – Crafting-MVP: Berufe, Sitzung und Profil-Version 6 (T-0029)
- Datum: 2026-12-19
- Entschieden von: gameplay-programmer (Annahmen, vom Teamlead und game-designer zu bestätigen)
- Kontext: T-0029 verlangt 2 Berufe, 1 Minispiel mit Qualitätsformel und Ruhigen Modus; die Spec lässt Einzelheiten offen.
- Entscheidung:
  1. Berufe: Schmied und Lederer (beide Taktschmieden, das einzige im MVP gebaute Minispiel; ergänzen sich über Zutaten: Schmied braucht Leder, Lederer Barren, fördert Handel). Alchemist (Temperatur) und Juwelier/Schreiber (Runenfolge) folgen.
  2. Profil v6: `crafting = { professions = { [beruf] = { level, xp, main } }, recipes = { [rezeptId] = true }, calm }`. Die ersten zwei gelernten Berufe sind Hauptberufe (Stufe 50), weitere enden bei 25.
  3. Rezepte werden aus `recipes.json` erzeugt (Id `<familie>.t<thema>.<versatz>`); Startrezepte sind Rezeptstufe <= 4 (Mindestberufsstufe 1, sonst käme ein Anfänger nie an), höhere nur über `CraftService.learnRecipe` (Berufslehrer folgt). Berufsbonus B wird nach unten bei 0 begrenzt.
  4. Sitzung: Der Client meldet nur den Zeitpunkt der Eingabe je Schlag (`CraftRound`), der Server bewertet aus Seed und Zeigerlage, prüft Reaktion >= 100 ms, Rundenzeit gegen Serveruhr (1 s + 2 × Ping), Reihenfolge und Rate. Ein Schlag unter Verdacht zählt 0. Zutaten werden nur beim Abschluss in einem einzigen Inventar-Commit getauscht (`InventoryService.transact`).
  5. Abbruch, Verfall: Wertung mit den bisherigen Schlägen (fehlende = 0), ohne gewerteten Schlag verfällt alles ohne Verbrauch. Verbindungsverlust: Profil ist beim Verlassen schon freigegeben, deshalb nichts verbraucht und nichts erzeugt (offen: Hook `PlayerData` vor der Freigabe, systems-programmer).
  6. Zusatzwerte stehen in `data/balance/craftingMvp.json` (Schlaglänge 4 Pendelwege, Stationen, Mindestabstand der Zone).
- Verworfene Alternativen: Alle sechs Berufe (zu viel für das MVP); Ergebnis vom Client melden (widerspricht Server-Autorität).
- Folgen: game-designer bestätigt Annahmen (Mindeststufe der Startrezepte, Bonus-Untergrenze, Schlaglänge); Zutatenquellen (Rohstoffe verarbeiten) fehlen noch.
- Betroffen: `src/shared/CraftRules`, `CraftSession`, `src/server/CraftService`, `ProfileMigrations`, `RemoteDefinitions`, `data/balance/craftingMvp.json`

### D-0024 – Hauptklasse im Kampf, Statuswirkungen, Klassen-Skills (T-0033)
- Datum: 2026-12-19
- Entschieden von: gameplay-programmer
- Kontext: T-0028 hatte Attributbonus, LP-Faktor, Rüstungsart und Passive nicht eingerechnet; 41 Klassen-Skills waren `unsupported`.
- Entscheidung: `ClassBonus.Profile` der Hauptklasse (Rückfall Startklasse) fließt in `CharacterRules.summary`, `CombatRules` und `DerivedStats` ein; Gesamtattribut höchstens 150 (Annahme); Nebenklassen-Passive × 0,5. Neue Statuswirkungen in `StatusRules` (Spieler: Lebensraub, Kritchance, Lauftempo, Schwäche, Verwundbarkeit, Verborgen, Schutz; Gegner: Schwäche, Angriffsverlangsamung, Blind), nutzbar auch für Gegnerfähigkeiten. Bosse nehmen Schwächungen zu `bossDebuffFactor` (0,5) und Spott mit halber Dauer. Diener und Fallen sind Platzhalter-Parts (`ClassEffects`), ihre Treffer sind `indirect` (kein Lebensraub, kein Aufdecken des Verborgenen, keine Passive). 27 von 41 Skills ausführbar, 14 bleiben `unsupported`.
- Verworfene Alternativen: Ausrüstung in den Bonus einrechnen (bleibt außen vor); eigene Diener-KI mit Pathfinding (zu groß).
- Folgen: neue Schlüssel in `classSkills.json` `cast` (game-designer bestätigen); Client-Attributanzeige enthält den Klassenbonus noch nicht.

### D-0023 – Wald-Modelle als Stilvorlage, gemeinsame Palettentextur freigegeben
- Datum: 2026-12-19
- Entschieden von: Mensch
- Kontext: T-0026 lieferte Wald-Kit, 10 Gegner und Boss Knorrmahd mit einer gemeinsamen Palettentextur (`assets/models/forest_palette.png`); `design/art-style.md` sah für das MVP keine Texturen vor.
- Entscheidung: Die gemeinsame Palettentextur ist erlaubt (eine Textur je Thema, von allen Modellen geteilt). Die Wald-Modelle gelten als Stilvorlage für die übrigen Themen.
- Folgen: technical-artist nimmt die Regel in `design/art-style.md` auf; weitere Themen folgen demselben Aufbau (Skripte in `tools/art/blender/`).
- Betroffen: `design/art-style.md`, `assets/models/`, `tools/art/blender/`

### D-0022 – Inventar, Händler und Profil-Version 5 (T-0030)
- Datum: 2026-12-19
- Entschieden von: gameplay-programmer (Annahmen, vom Teamlead zu bestätigen)
- Entscheidung:
  1. Profil v5: `equipment` (angelegt: [Platzschlüssel] = Einzelstück), `inventory.nextId` (Zähler der Instanz-Ids „i<n>“), `xpDebt` (Erfahrungsschuld, D-0021, Profil-Wurzel). Stapelware in `stacks` (Stapel-Id → Anzahl), Einzelstücke in `items`, Unikat-Verweise in `uniques`.
  2. Stapel-Ids: `raw.<linie>.<stufe>`, `mid.<teil>.<stufe>`, `potion|oil|catalyst|ammo.<id>.<stufe>`, `book.class|skill.<id>#<qualität>`, `core.<id>`.
  3. Unikat-Handel nur über die Registry (UpdateAsync, D-0010) mit Treuhand-Reihenfolge; Händlerregal `VendorShelf` als Verzeichnis (Wahrheit bleibt die Registry). Bei Besitz-Widerspruch (Phantom-Stück) wird das Stück im Profil nicht zurückgelegt.
  4. Annahmen: Starterausrüstung im Festbestand von Lindenrast (Stufe 4), Bücher ohne Grundwert (nicht ankaufbar bis `scribe_prices`-Formel portiert), Ausrüstung verlangt Stufe ≥ Gegenstandsstufe, Buchstapel 99.
  5. Kontor-Kategorien 8 → 10 (`market.json`, `equipment.json`, Prüfskript).
- Folgen: `design/tech/architecture.md` Abschnitt „Inventar und Händler“, `production/handoffs/T-0030.md`

### D-0021 – Todesregeln, Starterbonus, Boss-Kalibrierung
- Datum: 2026-12-19
- Entschieden von: Mensch
- Kontext: Offene Fragen aus T-0023 (`design/systems/combat.md`, offene Fragen 1–3)
- Entscheidung:
  1. Tod: Ebenen 1–10 ohne Strafe, Wiedererscheinen am Rückkehrpunkt. Ab Ebene 11: 5 % der Stufen-Erfahrung als Schuld, die durch Spielen abgearbeitet wird; nie Stufenverlust.
  2. Starterbonus läuft weich aus (schrittweise bis etwa Stufe 10 auf 0) statt abrupt bei Stufe 5.
  3. Grundformel der Themen-Bosse 2–10 wird erst nach dem ersten Wald-Playtest angepasst; bis dahin gleicht nur Knorrmahds `hpFactor` aus.
- Folgen: game-designer passt `progression.json` und `combat.md` an; Todesregeln setzt der gameplay-programmer um (T-0027).
- Betroffen: `data/balance/progression.json`, `design/systems/combat.md`, T-0027

### D-0020 – Klassen-System: Profil-Version 4, Klassen-Skills als zweite Skill-Quelle, Hooks für Inventar und Weltzustand (T-0028, Logik)
- Datum: 2026-12-19
- Entschieden von: systems-programmer (Vorschlag an den Teamlead)
- Kontext: T-0028 braucht Klassenränge, Seltenheit, Kombination (D-0008: Eingänge werden verbraucht), Weitergabe und die Anbindung der 132 Klassen-Skills an die Skill-Logik (D-0017). Inventar (T-0030), Städte/Orte und der Weltzustand für legendäre Klassen (Phase 3) gibt es noch nicht.
- Entscheidung:
  1. **Profil-Version 4:** `classes = { owned, main?, sub?, recipes, lastEpicCombineAt?, training }`, Migration `v3 → v4` ergänzt nur Fehlendes und beginnt eine leere Sammlung mit der Startklasse des Charakters (Hauptklasse, Rang 1). Die Migration für T-0030 wird Version 5.
  2. **Regeln als reine Module** (`ClassCatalog`, `ClassState`, `ClassCombine`, `ClassTransfer`, `ClassSkillCast`), dünner Dienst `ClassService`. Alle Zahlen aus `classes.json`/`classSkills.json`; vier Schlüssel neu in `classes.json` (`training.proximityStuds` 30, `training.offerSeconds` 60, `acquisition.pathBaseRank` 5, `acquisition.pathPreviousRank` 10) und `classSkills.json` (`cast.zoneRangeStuds` 30).
  3. **Klassen-Skills laufen als zweite Quelle durch `SkillRules`/`SkillCast`/`SkillService`:** keine Ränge (nutzbar = Rang 1, wenn der Klassenrang ihn freischaltet), nur ausführbare Wirkungsarten (`strike`, `area`, `zone`, `heal`, `shield`, `buff` mit Schadensbonus/Tempo/Schadensminderung); der Rest bekommt `unsupported` (lernbar, Einsatz wird ohne Kosten abgelehnt), Passive haben keinen Slot. Datenfelder ohne Wirkung stehen in `SkillInfo.ignored`, damit nichts stillschweigend verfälscht wird.
  4. **Hooks statt Vorgriff:** Anforderungen der Kombination (`setRequirementProvider`), Klassenbücher (`setBookProvider`), weltweiter Anspruch auf legendäre Klassen (`setWorldClaimProvider`) und Ortsprüfung (`setLocationCheck`, Standard: überall erlaubt). Ohne Provider sind die Funktionen gesperrt bzw. die Anforderung gilt als nicht erfüllt.
  5. **Annahmen:** Affinität der Skills nur von der Hauptklasse; Nebenklasse liefert höchstens 2 Skills in Slots; Buch + Training zusammen höchstens bis zur Obergrenze der Seltenheit (die Tabelle in classes.md nennt für „legendäres Buch auf gewöhnliche Klasse“ 80 %, die Obergrenze 60 % gewinnt); mehrere epische Klassen sind erlaubt (Begrenzung durch die 14-Tage-Abklingzeit); Training zählt nur Nähe + Leben als Tätigkeit; der Attributbonus der Hauptklasse ist berechnet (`ClassState.attributeBonus`), aber noch nicht in `CharacterRules.summary`/Kampfwerte eingerechnet (Kampf läuft mit `character.startClass`, `combat.json` liegt beim game-designer).
- Verworfene Alternativen: Skill-Ränge für Klassen-Skills (widerspricht `class-skills.md`); alle 17 Wirkungsarten sofort ausführen (Spott, Beschwörung, Fallen, Duell brauchen Gegner-KI-Haken, eigene Tickets); Weltzustand-Stub für legendäre Klassen (würde Phase 3 vorwegnehmen).
- Folgen: Spieler mit Profil v3 werden beim Laden auf v4 gehoben; ältere Server lehnen v4 ab (`tooNew`). T-0030 baut auf Version 5 auf und setzt die Hooks `setBookProvider`/`setRequirementProvider`. Ein Folgeticket muss den Attributbonus und die Passiven in Kampfwerte einrechnen und die `unsupported`-Wirkungsarten umsetzen (Liste im Übergabebericht).

### D-0019 – Kampfwerte bestätigt, Wald-Gegner, Boss Knorrmahd, Kartografie-Festlegungen (T-0023, T-0015 a)
- Datum: 2026-12-19
- Entschieden von: game-designer (Vorschlag an den Teamlead)
- Kontext: Die Platzhalter aus T-0018 (Kampf) und D-0017 (Skills) mussten geprüft werden, die 10 Wald-Gegner und der Boss Urahn Knorrmahd brauchten Daten, und die offenen Kartografie-Punkte aus T-0014 a wurden geschlossen.
- Entscheidung:
  1. **Kampf:** Reichweiten (8/36/36/28/16), Abklingzeit 0,6 s, Aggro 20, Leine 45, Schlagabstand 1,5 s, Tempo 12 bestätigt. **Korrigiert:** (a) Erfahrung je Kill = `3,5 × Gegnerstufe^1,1` (statt flach 10), Elite × 3, Starterbonus bis Ebene 5; (b) Standard-Heilung von Roblox aus, eigene Regeneration (im Kampf keine, danach 2 %/s nach 5 s); (c) „im Kampf“ = Schaden verursacht, erlitten oder Skill in den letzten 5 s (gilt auch für Mana); (d) Aggro-Tabelle statt „zuletzt Treffender“ (`combat.json` → `threat`); (e) Respawn je Gegner im Wald 25 bis 120 s.
  2. **D-0017 (Skills):** alle Annahmen bestätigt, eine korrigiert (Kampfdefinition, siehe 1c); Tabelle in `design/systems/skills.md`.
  3. **Wald-Gegner:** Werte in `data/balance/forestMonsters.json` (neue Datei); Faktoren auf der Gegner-Referenz aus `stats.md`; jede Fähigkeit mit mindestens 0,6 s Vorwarnung.
  4. **Boss Knorrmahd:** 3 Phasen (66 %/33 %), Werte in `data/balance/bosses.json` → `profiles.knorrmahd`. **`hpFactor` 2,0**, weil die Annahme „1 Treffer/s“ in `stats.md` für einen Stufe-10-Charakter mit Skills um das 2,4-Fache zu niedrig ist (Simulation). Gilt nur für diesen Boss; globale Anhebung der Boss-Formel bleibt dem Menschen nach dem Playtest.
  5. **Kartografie (T-0015 a):** Karten sind Einzelstücke; Sichtradius 3 Felder; Ausschnitt per Ecke `x0, y0` (Vielfaches von 4, mindestens 25 % bekannt); Auswahl der Markierungen nach Art und Aktualität; Sichtungen 48 je Ebene und 2 000 insgesamt; `forged.level` = Berufsstufe Schreiber, Prüfchance `0,5 + 0,02 × Stufendifferenz`; Kontor-Kategorie „Bücher“ in drei geteilt (10 Kategorien). Werte: `data/balance/cartography.json`.
- Verworfene Alternativen: flache Boss-Formel für alle Themen sofort anheben (ohne Playtest-Daten zu riskant); Basisangriff auf 1,0 s verlangsamen (nimmt dem Kampf das Tempo); Sichtradius 4 (Aufdeckzeit 26 statt 30 min, passt schlechter zur Annahme 0,5 h).
- Folgen: Code: `CombatRules.monsterXp` braucht die Gegnerstufe und `xpLevelExponent`, Roblox-Standardheilung abschalten, Aggro-Tabelle und Fähigkeiten in T-0027, Kontor-Kategorien in `market.json`/`equipment.json`/`check_balance_data.py` auf 10 (bei der Kontor-Umsetzung). Das T-0018-Playtest-Kriterium „Stufe 2 nach 5 Siegen“ gilt nicht mehr (jetzt 10 Siege), solange der Code `baseXp` flach liest, gibt jeder Kill 4 XP. Übergabe: `production/handoffs/T-0023.md`.
- Betroffen: `data/balance/combat.json`, `skillCast.json`, `forestMonsters.json`, `bosses.json`, `cartography.json`, `design/systems/combat.md`, `boss-knorrmahd.md`, `skills.md`, `stats.md`, `scribe.md`, `market.md`, `design/world/bestiary.md`, `tools/balance/forest_balance.py`, `explore_time.py`, `check_balance_data.py`

### D-0018 – Level-Pipeline für echte Ebenen: Zusammenfassen, Ebenenliste, Zeichen O, T, B (T-0024)
- Datum: 2026-12-19
- Entschieden von: systems-programmer (Vorschlag an den Teamlead)
- Kontext: Eine volle 64 × 64-Ebene käme einzeln gebaut auf rund 5000 Instanzen; es gab keine Ebenenliste, keinen Ebenentyp im Aufbau und keine Zeichen für Portal, Themen-Tor und Boss-Arena. Das Kit hatte keinen Rojo-Pfad.
- Entscheidung: (1) Der `KitImporter` fasst Platzhalter gleicher Art (Boden, Wand, Block, Wasser, Boss-Arena) mit einem Greedy-Verfahren (`CellMerge`) zu Rechtecken zusammen, höchstens `mergeMaxCells` = 16 Felder je Kante; Markierungen, Spielerstart und Kit-Modelle bleiben einzeln. (2) Ebenenliste `data/world/layers.json` (Ebene -> Typ -> Level) mit Prüfung des Typs gegen den Weltplan; `buildLayer` 0 baut das `devLevel` ohne Regeln, sonst prüft der `LevelLoader` mit `checkRules`. (3) Neue Zeichen `O` Portal (nur Hauptstadt, Pflicht), `T` Themen-Tor und `B` Boss-Arena (nur Boss-Ebene, Pflicht); jeweils eine zusammenhängende Gruppe. (4) Rojo: `assets/kit/` -> `ReplicatedStorage.Kit`.
- Verworfene Alternativen: Mehrfeld-Kit-Module sofort (kein Modell vorhanden, später möglich); Typ im Level-Text statt in der Ebenenliste (der Typ ist Weltplan-Wissen, nicht Level-Wissen); Terrain statt Parts (Entscheidung offen, `art-style.md` Abschnitt 9).
- Folgen: `LevelParser.Level` hat drei neue Felder (`portals`, `themeGates`, `bossArenaCells`), `world.json` den Schlüssel `mergeMaxCells`, `KitMapping.kitNames()` 23 statt 20 Namen. Kit-Modelle zählen weiter je Feld (offener Punkt für den 3d-artist). Falls die Nummer D-0018 parallel doppelt vergeben wurde, bitte umnummerieren.
- Betroffen: `src/shared/CellMerge.luau`, `LayerPlan.luau`, `LevelParser.luau`, `KitMapping.luau`, `src/server/KitImporter.luau`, `LevelLoader.luau`, `LevelBuilder.server.luau`, `default.project.json`, `data/world/layers.json`, `design/levels/legend.md`, `design/tech/architecture.md`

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

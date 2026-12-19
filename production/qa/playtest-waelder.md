# Playtest-Leitfaden Wälder (Ebenen 1 bis 10)

Dauer: etwa 75 bis 90 Minuten in Roblox Studio, ein durchgehender Weg. Stand: alle Code-Tickets der Phase 2 abgenommen (Studio 659 bestanden, CI grün). Pro Schritt: tun, erwarten, ein Kästchen ankreuzen. Bei „Fehler“ die Output-Zeile (rot oder gelb) im Rückmeldeformular am Ende notieren.

## Was hier noch nicht bewertet wird
- **Optik:** Alles sind Platzhalter (graue/grüne Quader, Gegner und Boss als beschriftete Blöcke, keine Wald-Modelle aus T-0026). Bewertet wird nur Lage, Größe, Wegführung, Erreichbarkeit.
- **Ton:** Keine Musik, keine Soundeffekte (T-0031 Audio fehlt). Treffer-Rückmeldung nur über Zahlen und Animation.
- **Häute:** Gegner lassen keine Häute fallen, es gibt kein Leder aus Spielen. Leder nur per Befehl (Abschnitt Befehle).
- **Tutorial:** Die Texte sind angelegt, es gibt aber noch keinen Tutorial-Ablauf im Spiel. Keine Hinweisfenster erwarten.
- **Nicht angezeigt:** „Unterbrochen!“, „Immun“, „Rindenhaut“, Erfahrungsschuld (Server sendet, Client zeigt noch nichts). Stattdessen im Explorer die Attribute am Spieler bzw. Boss ansehen.
- **Behobene Fehler (T-0037), Bestätigung gewünscht:** B-0001 (Werkbänke in der Hauswand), B-0002 (nur eine Gegnerart in Ebenen 6, 7, 8, 10), B-0003 (Händlerin und Werkbänke in jeder Ebene). Im Playtest nur ankreuzen, ob es jetzt stimmt (Formular am Ende).
- **Nicht umgesetzt (kein Fehler):** Umwelt (Dornen, Nacht, Nebel, Rutschen, Fluchzonen), Lampen, Bannsteine, Hort-Eroberung, Gewicht, Reparatur, Boss-Belohnung als Gegenstand.
- **Spielgefühl** (zu leicht/schwer, Tempo) ist ausdrücklich gewünscht: im Formular am Ende.

## Vorbereitung (5 Minuten)
1. Rojo-Sync verbinden, Studio-Einstellungen: Spiel veröffentlicht und „Zugriff auf API-Dienste in Studio“ an, sonst ist das Profil nur ein Mock und Schritt 12 (Rejoin) lässt sich nicht prüfen. Ohne API-Zugriff geht bei jedem Stop alles verloren: dann nach jedem Neustart den Setup-Befehl wiederholen.
2. Repository: `data/world/layers.json`, `"buildLayer": 1` setzen (Rojo synchronisiert). Am Ende wieder `0`.
3. **Run** (nicht Play): Output zeigt `[Tests] 659 bestanden, 0 fehlgeschlagen` und `Level "wald01_lindenrast" gebaut: 64 x 64 Felder … Ebene 1, Typ capital` ohne Regelmeldung. Gewollte gelbe Warnungen aus `UniqueItems.spec` und `VendorTrade.spec` sind in Ordnung.
   - [ ] OK   - [ ] Fehler: ______
4. Stop, dann **Play** (Fenstergröße normal, Maus/Tastatur).

Tasten: Bewegung WASD, Angriff Linksklick, Skills 1 bis 6, Interagieren E (Prompt: Halten bei Sammeln), Veredeln R, Inventar I, Skills K, Klassen C. Gamepad: Angriff RT, Skills X/Y/RB, LB+X/Y/RB, Steuerkreuz links Inventar, oben Skills, unten Klassen, Interagieren X.

## Befehle (Befehlsleiste, oben auf „Server“ umschalten; jede Zeile einzeln ausführen)
Alle Zeilen beginnen mit demselben Kopf. Geprüft gegen den Code (T-0032, Namen und Signaturen).

```lua
-- K = Kopf (steht vor jedem Befehl)
local S = game.ServerScriptService.Server; local p = game.Players:GetPlayers()[1]; local I = require(S.InventoryService)

-- Stufe: 800 XP = Stufe 4 (Startausrüstung), 25000 XP = Stufe 11 (Boss). Kampf-XP kommen zusätzlich.
K; print(require(S.CharacterService).grantXp(p, 25000))
-- Skillpunkte und Gold
K; print(require(S.SkillService).grantQuestPoints(p, 10)); print(I.grantGold(p, 500))
-- Rohstoffe (Sammeln überspringen): 6 Erz, 3 Holz
K; I.grantStack(p, "raw.ore.1", 6); I.grantStack(p, "raw.wood.1", 3)
-- Barren, Leder, Katalysator zum Herstellen (Leder gibt es noch nicht im Spiel)
K; I.grantStack(p, "mid.bar.1", 30); I.grantStack(p, "mid.leather.1", 10); I.grantStack(p, "catalyst.II.1", 2)
-- Heilen / Tod auslösen
K; p.Character.Humanoid.Health = 0
-- Teleport (y = 8, fällt auf den Boden), Beispiel Ausgang Ebene 1
K; p.Character:PivotTo(CFrame.new(252, 8, -92))
```
Ersetze `K;` durch den Kopf. Nach einem Aufstieg Skillpunkte im Skillbaum (K) ausgeben.

**Positionen (x, z) je Ebene** für Teleport (Ausgang `>`, Start `P`): 1: P (-4,-20), `>` (252,-92) | 2: P (-228,-4), `>` (252,4) | 3: `>` (252,4), Rückkehrpunkt R (-204,20) | 4: `>` (252,172) | 5: Wegstein W (-4,-4), `>` (252,244) | 6: P (-228,76), `>` (252,4) | 7: `>` (252,4) | 8: R (-204,12), `>` (252,4) | 9: `>` (252,140) | 10: P (-228,172), Arena-Mitte (4,-76), Tor T (-12,-236), R (4,44). Ebene 9 lieber gehen (Brücken zwischen Kronen). Teleport nur für den Schnelldurchlauf.

---

## Teil A: Neuer Charakter und Lindenrast (Ebene 1) – ca. 30 Min

### A1 Charaktererstellung (3 Min)
Beim ersten Play ohne Charakter erscheint nach etwa 3 s „Charakter erschaffen“.
- Rasse wählen (Haken, Boni rechts), Weiter, Klasse **Krieger**, Weiter, Bestätigen. Rückwärts mit Zurück prüfen.
  - [ ] OK   - [ ] Fehler: Bildschirm schließt, Figur erscheint mit Lebenspunkten, unten Mitte Skill-Leiste (6 leere Slots), unten rechts „Skills (K)“.
- Erwartet im Output: `Profil … geladen (v = 6)` oder höher, keine rote Zeile.
  - [ ] OK   - [ ] Fehler

### A2 Stadt und Händlerin (6 Min)
Du startest am Südtor. Die Palisade hat drei Tore, auf dem Markt (Norden) steht das Portal, ein Wegstein daneben.
- Zur Händlerin (brauner Quader vor ihrem Haus im Nordosten der Stadt, Feld 44/14, Weltposition etwa (92, -148), Ordner `Workspace.Vendors`; vom Start (-4,-20) etwa 16 Felder), E. Dialog „Tilda Weidenkorb“ mit Begrüßung.
  - [ ] OK   - [ ] Fehler: Händlerin erreichbar, Prompt sichtbar
- Mit 500 Gold (Befehl): Kleiner Heiltrank (1 Gold) kaufen; Schwert (18 Gold). Kauf über 10 % des Golds: 1 s halten. Zu wenig Gold: Meldung „Dafür fehlt dir noch etwas Gold“.
  - [ ] OK   - [ ] Fehler
- Reiter Verkaufen: Schwert bringt 5 Gold; einzelne Pfeile nicht verkäuflich.
  - [ ] OK   - [ ] Fehler
- Ausrüsten (I): Schwert braucht Stufe 4. Ohne Stufe: Meldung. Mit Befehl `grantXp 800`: ausrüsten geht, Vergleichstext ▲/▼. Zweihandwaffe legt Schild ab; schwere Rüstung als Krieger ok.
  - [ ] OK   - [ ] Fehler
- **Werkzeug kaufen:** Spitzhacke (Erz) und Axt (Holz) bei Tilda.
  - [ ] OK   - [ ] Fehler
- Frage: Passt der Weg Start zur Händlerin (kurz, klar)? ___

### A3 Sammeln (6 Min)
Holz im Westwald (Sackgasse im Westen), Erz auf der Übungswiese im Süden, grüne Brocken (4 x 4 x 3). Im Output beim Start: 16 Sammelstellen.
1. Ohne Werkzeug (vorher ablegen oder vor dem Kauf probieren): an eine Stelle gehen, Prompt („Fällen“/„Abbauen“ mit Rohstoffname). Halten: Hinweis „Dir fehlt das passende Werkzeug“, nichts im Inventar.
   - [ ] OK   - [ ] Fehler
2. Mit Werkzeug: 2 s Haltebalken, „+n Rohstoff“ (n = 2 bis 4), Stelle verschwindet, nach 180 s zurück. Zu früh loslassen: nichts.
   - [ ] OK   - [ ] Fehler
3. Haltbarkeit im Inventar (I): nach 4 Sammelvorgängen 100 auf 99. Dichte: Reichen die Stellen in Ebene 1 für 3 Erz und 1 Holz in kurzer Zeit?
   - [ ] OK   - [ ] Fehler
4. Optional: Stelle mit Tier 2: `workspace.GatherNodes:GetChildren()[1]:SetAttribute("Tier", 2)`: „Dein Werkzeug ist zu schwach“.
   - [ ] OK   - [ ] Fehler

### A4 Veredeln und Herstellen (10 Min)
Werkbänke („Esse und Amboss“ Feld 21/30, „Gerbtisch“ Feld 23/30, Weltposition etwa (-92,-20) und (-76,-20)): Handwerksplatz im Südwesten der Stadt, frei begehbar, Ordner `Workspace.CraftStations`. Vom Start (-4,-20) etwa 11 Felder nach Westen.
1. Prompt „Herstellen“ (E) und Prompt „Veredeln“ (R) erscheinen beide an jeder Werkbank, ohne Umwege erreichbar (Prüfung B-0001).
   - [ ] Herstellen sichtbar   - [ ] Veredeln sichtbar   - [ ] Nur mit Verschieben   - [ ] Nie
2. Veredeln mit gesammelten Rohstoffen: Hinweis „n Rohstoffe veredelt“, im Inventar Barren/Bretter statt Rohstoffe. Ohne Rohstoffe: „Du hast keine Rohstoffe zum Veredeln.“
   - [ ] OK   - [ ] Fehler
3. Kette: mit Barren und Brettern ein Schild oder Schwere Kopfbedeckung (3 Barren) beim Schmied herstellen (nur Sammeln, ohne Leder-Befehl).
   - [ ] OK   - [ ] Fehler
4. Befehl „Barren, Leder, Katalysator“. Fenster „Schmied Stufe 1“, Reiter „Mit Minispiel“ und „Ruhiger Modus“, Rezepte mit Zutaten 5/5.
   - [ ] OK   - [ ] Fehler
5. **Minispiel:** Fünf Schläge, Zeiger pendelt. Treffer erscheinen als Text mit Symbol; Ende: Qualität, Punkte, +XP. Gefühl: ein Finger genügt, faire Zone, kein Zucken? Zähle die Treffer Kern/Zone/knapp/daneben: ___
   - [ ] OK   - [ ] Fehler
6. Ruhiger Modus: Balken 3 s, Ergebnis immer „Gewöhnlich“.
   - [ ] OK   - [ ] Fehler
7. Abbruch vor dem ersten Schlag verbraucht nichts; nach 2 Schlägen liefert einen Gegenstand mit 0 für die übrigen. Nach dem Ergebnis fehlen 5 Barren, 1 Leder.
   - [ ] OK   - [ ] Fehler
8. Berufsstufe: nach 100 XP (10 Herstellungen) Meldung „Schmied ist jetzt Stufe 2“ (optional per Befehl überspringen).
   - [ ] OK   - [ ] Fehler

### A5 Portal und Wegstein (2 Min)
- Marktplatz: Portal ansehen (Platzhalter), Wegstein berühren: Meldung/Reaktion?
  - [ ] OK   - [ ] Fehler   - [ ] Nichts passiert (noch nicht umgesetzt, nur notieren)

---

## Teil B: Kampf, Skills, Klassen – ca. 20 Min

### B1 Erste Kämpfe (Übungswiese, 6 Min)
Tutorial-Gegner direkt hinter dem Südtor: 3 Dornenhasen (Spalte 29/38 bis 35/43), Wurzelkriecher am Wiesenrand (Südwest), 2 Grauwölfe am Weg zum Ausgang (Ost).
1. Dornenhase: Linksklick im Abstand (8 Studs). Weiße Zahlen, Gegner fällt nach wenigen Treffern, XP-Gewinn sichtbar.
   - [ ] OK   - [ ] Fehler
2. **Regeneration:** LP regenerieren erst etwa 5 s nach dem Kampf, nicht davor. Keine Roblox-Standardheilung.
   - [ ] OK   - [ ] Fehler
3. Vorwarnung der Gegner (Telegraph) mindestens 0,6 s sichtbar? Grauwölfe ziehen als Rudel gemeinsam.
   - [ ] OK   - [ ] Fehler
4. Starterbonus (Stufe 1 in Ebene 1: +50 % XP): kurz notieren, wie schnell Stufe 2 kommt: ___ (Erwartung: wenige Minuten)
   - [ ] OK   - [ ] Fehler

### B2 Skills (6 Min)
Befehl: Stufe (25000 XP) und 10 Skillpunkte. K drücken: Skillbaum mit drei Zweigen.
1. Wuchtschlag lernen, Slot 1 belegen. Reihe-2-Skill ohne Punkte: Grund „Gib zuerst mehr Punkte …“ in Hellrot.
   - [ ] OK   - [ ] Fehler
2. Taste 1 auf einen Gegner: Zahl etwa doppelt so hoch wie der Basisangriff, Abklingzeit läuft (4 s), Ausdauer sinkt um 15 und füllt sich ab 1 s. Zu weit weg: „Ziel zu weit weg.“
   - [ ] OK   - [ ] Fehler
3. Fußtritt (Unterbrechen) bei Sporling (ab Ebene 3) oder Dummys: Gegner bricht seine Aktion ab (nur Wirkung, keine Anzeige).
   - [ ] OK   - [ ] Fehler
4. Zurücksetzen: Dialog mit Kosten (erstes Mal kostenlos).
   - [ ] OK   - [ ] Fehler

### B3 Klassenfenster (C) (8 Min)
Server-Befehl für Testdaten: `K; local d = require(S.PlayerData).get(p); d.classes.owned.magier = {kp = 0}; require(S.ClassService).grantKp(p, "task")`
1. C öffnet das Fenster (Knopf „Klassen“ neben „Skills“). Krieger ist Hauptklasse („Gewöhnlich (I)“). Magier erscheint; „Als Nebenklasse wählen“ geht; Krieger zeigt „Das ist schon deine Hauptklasse.“
   - [ ] OK   - [ ] Fehler
2. **Kombination:** `K; local d = require(S.PlayerData).get(p); d.classes.owned.krieger.kp = 2250; d.classes.owned.kleriker = {kp = 2250}; d.gold = 500; print(require(S.ClassService).learnRecipe(p, "feldkaplan"))`. Reiter Kombinieren: Rezept „bereit“, Vorschau mit Kosten (500 Gold) und roter Verlustwarnung, „Kombinieren …“, Knopf 1 s halten. Ergebnis: Feldkaplan in der Sammlung, Krieger und Kleriker weg, „Neue Klasse: Feldkaplan!“. Früher loslassen bricht ab.
   - [ ] OK   - [ ] Fehler
3. Klasse im Kampf: Testdaten `K; require(S.PlayerData).get(p).classes.owned.ritter = {kp = 9000}`, im Fenster Ritter als Hauptklasse wählen: Figur hat mehr LP (Ritter-Mensch-Krieger-Beispiel 192 statt 172 laut T-0033) und andere Rüstungsgrenze.
   - [ ] OK   - [ ] Fehler
4. Reiter Weitergabe, „Buch lesen“ ohne Buch: Meldung „Du hast kein passendes Klassenbuch.“ Mit Buch (`K; I.grantStack(p, "book.class.magier#rare", 1)`): „Buch gelesen: Magier zu 50 %.“
   - [ ] OK   - [ ] Fehler
5. Training mit zweitem Spieler (nur bei Interesse; Studio „Clients and Servers“, 2 Spieler): Angebot, Annehmen, Sitzungskarte, Weggehen über 30 Studs beendet.
   - [ ] OK   - [ ] Fehler   - [ ] Übersprungen

---

## Teil C: Ebenen 2 bis 9 durchlaufen – ca. 20 bis 25 Min
Es wird immer nur eine Ebene gebaut. Für jede Ebene: `buildLayer` auf n setzen, **Stop**, **Play**, Setup-Befehl (Stufe, Gold), von `P` bzw. `<` zum `>` gehen, notieren. Danach nächste Ebene. Wenn das Profil nicht gespeichert wird, Charakter neu erstellen (ca. 1 Minute).
Erwartete Output-Zeile je Ebene: `Level "wald0n_…" gebaut: 64 x 64 Felder, … (… Ebene n, Typ …)`, danach `[SpawnService] Ebene n: … Spawn-Plätze`. Keine Regelmeldung.

Je Ebene: Bauen ok (Output) [ ], Start sicher (kein Gegner im Startbereich) [ ], `>` erreichbar [ ], Gegnermischung passt (Tabelle unten), Sammelstellen blockieren keinen Gang [ ].

| Ebene | Was ansehen | Gehzeit grob | OK | Fehler |
|---|---|---|---|---|
| 2 Birkenallee | Allee gerade, vier Abzweige, Grauwolf-Rudel in den Lichtungen, Hort Wolfsbau am Südabzweig (zwei Zugänge) | 3 Min | [ ] | [ ] |
| 3 Pilzgrund (Dorf Moosbruck) | Randwall aus Blöcken (begehbar), Dorf im Becken, `R` bei (-204,20), östlicher Dorfplatz (Hort-Zone) | 4 Min | [ ] | [ ] |
| 4 Räuberschlucht | Enge Schlucht, Waldräuber und Wölfe gemischt, erster Hornkeiler (Elite) | 3 Min | [ ] | [ ] |
| 5 Dornenhecken | Labyrinth: Wegstein in der Mitte, Gänge 2 Felder breit mit Sammelstellen (Platzhalter 4 x 4 blockiert den Gang?), Rindenwächter | 5 Min | [ ] | [ ] |
| 6 Nachtforst | Dichter Wald, Lampenlichtungen ohne Gegner (Rastzonen), Mischung 5 Grauwölfe, 4 Glühwisps, 3 Nachtkäuze (Hort Kauzhorst: Käuze), Sicht. Nacht/Nebel noch nicht umgesetzt | 4 Min | [ ] | [ ] |
| 7 Keilersuhle | Schlammarena offen, Tümpel `~` (Verlangsamung noch nicht umgesetzt), Hort Keilerrotte; Mischung 3 Hornkeiler (Elite), 5 Grauwölfe, 4 Dornenhasen: zu schwer? | 4 Min | [ ] | [ ] |
| 8 Hexenhain (Dorf Eulenhalt) | Weiler West, `R` bei (-204,12), Steinringe Ost mit Lücken; Mischung 4 Baumhexen, 4 Glühwisps, 3 Sporlinge, 4 Grauwölfe (Weiler: keine Händlerin, keine Werkbank, so gewollt) | 4 Min | [ ] | [ ] |
| 9 Wipfelweg | Plattformen und Brücken (Boden, keine Lücken), Höhe 1-2-3, Kronenstufen auch mit Handy-Sprung machbar? | 4 Min | [ ] | [ ] |

Gesamtfragen Teil C:
- Unterscheiden sich die Ebenen deutlich (Form, Gegner, Stimmung)? ___
- Zu lang oder zu leer (Laufweg ohne Ereignis)? ___
- Ab welcher Ebene wurde es (zu) schwer, mit Stufe 11? ___

---

## Teil D: Boss Urahn Knorrmahd (Ebene 10) – ca. 15 Min
`buildLayer` 10, Stop, Play. Setup: 25000 XP (Stufe 11), 10 Skillpunkte, Gold, Heiltränke vorher in Ebene 1 bei der Händlerin kaufen (Befehl `I.grantStack(p, "potion.healSmall.1", 10)` als Ersatz); in Ebene 10 gibt es keine Händlerin und keine Werkbank (Prüfung B-0003).
1. Start bei `<` (West). Zur Arena (runde Fläche, Mitte etwa (4,-76)), Rückkehrpunkt `R` vor der Arena (4,44). Tor `T` im Norden (-12,-236) ist geschlossen: Prüfen im Explorer: `ThemeGate` Attribut `GateState` = `closed`.
   - [ ] OK   - [ ] Fehler
2. Boss betreten (Modell in `Workspace.Monsters`, Attribut `Phase` = 1). Rindenwächter (3), Wurzelkriecher (3) und Glühwisps (2) vor der Arena erst besiegen oder umgehen.
   - [ ] OK   - [ ] Fehler
3. **Phase 1:** Vorwarnungen vor Flächenangriffen (Bodenmarkierungen, mindestens 1 s). Schaden am Boss steigt langsam? Dauer bis Phase 2: ___
   - [ ] OK   - [ ] Fehler
4. **Phasenwechsel:** Boss wird 3 s unverwundbar, Brutwelle (Adds) erscheint, Boss hat „Rindenhaut“ (kaum Schaden), solange Adds leben. `Phase` = 2, später 3. Beobachte: Ist klar, dass man die Adds töten muss?
   - [ ] OK   - [ ] Fehler
5. **Skalierung:** Allein: Dauer des Kampfes? ___ (Ziel laut Design: schaffbar, nicht trivial). Optional mit 2 bis 4 Spielern (Studio „Clients and Servers“): Boss-LP und Schaden steigen, mehr Adds.
   - [ ] Allein bezwungen   - [ ] Allein verloren   - [ ] Gruppe getestet
6. **Sieg:** Erfahrung und Klassenpunkte (Hinweis „Klassenpunkte“ im Klassenfenster), Tor `GateState` = `open`, Tor `T` passierbar (Nordende der Ebene). Boss erscheint nach etwa 90 s (Studio) neu: Tor wieder `closed`.
   - [ ] OK   - [ ] Fehler
7. Zu leicht oder zu schwer (auf Stufe 11 mit Startausrüstung und 1 Skill-Rang 3)? Freitext im Formular.

---

## Teil E: Tod und Wiedererscheinen (Ebenen 1 bis 10, 4 Min)
1. In Ebene 10 (oder 2): Befehl `K; p.Character.Humanoid.Health = 0` oder vom Gegner töten lassen. Wiedererscheinen am nächsten Rückkehrpunkt `R` (nicht am Start). Keine Strafe: kein Stufen- oder Goldverlust. Attribut `XpDebt` am Spieler (Explorer) bleibt 0.
   - [ ] OK   - [ ] Fehler: Wo bist du erschienen? ___
2. Ebene 11 testen: `buildLayer` 11 hat keinen Eintrag in `layers.json` (Fehler beim Start). Stattdessen `buildLayer` 0 (Testwelt) und lokal in `data/balance/encounters.json` `devLayer` auf 11 setzen (nicht committen, danach zurück auf 1); die Testwelt hat evtl. keinen `ReturnPoint`: 5 % Erfahrungsschuld im Attribut `XpDebt`, Hälfte der Erfahrung tilgt, nie Stufenverlust.
   - [ ] OK   - [ ] Fehler   - [ ] Übersprungen (keine Ebene 11)
3. Im Boss-Kampf sterben: Boss setzt sich zurück, Siegel öffnet, Wiedereintritt möglich.
   - [ ] OK   - [ ] Fehler

## Teil F: Rejoin und Speichern (5 Min, nur mit API-Zugriff)
1. Zwischen Aktionen in Ebene 1: Inventar, Gold, Ausrüstung, Werkzeug-Haltbarkeit, Berufsstufe, Klassen und Skills merken. Stop, Play.
2. Erwartet: Kein „Charakter erschaffen“-Bildschirm, alles wie vorher (Gold, Gegenstände, Rohstoffe, Rezepte, Skills, Slots, Klassen).
   - [ ] OK   - [ ] Fehler   - [ ] Nicht prüfbar (kein API-Zugriff)
3. Im Output nach dem Beenden: keine `[DataStore]`- oder `[PlayerData]`-Fehler.
   - [ ] OK   - [ ] Fehler

---

## Teil G: Geräte (10 Min)
**Handy-Emulator** (Studio: Test, Geräte-Emulator; iPhone SE und Pixel, quer und hoch; zusätzlich Tablet):
- [ ] Charaktererstellung passt, nichts abgeschnitten, Knöpfe tippbar
- [ ] Leiste wechselt beim ersten Fingertipp in den Bogen: Slots 1 bis 3 innen, 4 bis 6 außen; nichts verdeckt Joystick und Sprungknopf, kein Knopf unter der Topbar
- [ ] Angriffsknopf gedrückt halten und gleichzeitig Skill tippen
- [ ] Skills- und Klassen-Knopf oben rechts, Fenster scrollen mit dem Finger
- [ ] Inventar-Knopf links Mitte; Händlerfenster, Werkbankfenster, Minispiel (Tippen) bedienbar
- [ ] Zwei Prompts an einer Werkbank (Herstellen und Veredeln) überlappen nicht und sind antippbar
- [ ] Ebene 9: Kronenstufen und Brücken mit Touch-Sprung schaffbar
- [ ] Hochformat: nur Eindruck (Crafting-Hochformat ist ungeprüft/offen)
Fehler: ______

**Gamepad** (Emulator „Xbox-Controller“ oder echtes Pad):
- [ ] Charaktererstellung: Steuerkreuz bewegt, A aktiviert, B zurück
- [ ] Kampf: RT Angriff, X/Y/RB Skills, LB gehalten + X/Y/RB Slots 4 bis 6, Zielhilfe trifft die Gegner vor dir
- [ ] Skillbaum (Steuerkreuz oben), Klassen (unten), Inventar (links): Stick wählt, A bestätigt, B schließt, LB/RB wechseln Reiter; bei offenem Fenster löst kein Skill aus
- [ ] Händler und Werkbank mit X, Minispiel mit A (B bricht ab)
- [ ] Sammeln halten (X halten), Veredeln (Y)
Fehler: ______

---

## Rückmeldeformular (am Ende ausfüllen)
**Gerät/Aufbau:** PC [ ] Handy-Emulator [ ] Gamepad [ ]   Studio-Version: ____   API-Zugriff an [ ] aus [ ]   Gesamtdauer: ___ Min

**Testergebnis Run:** `[Tests] ___ bestanden, ___ fehlgeschlagen`

**Was hat Spaß gemacht?** (z. B. Kampf, Sammeln, Boss, Wege, Klassen)
______

**Was war langweilig oder unklar?** (zu leer, nicht verstanden, was zu tun ist)
______

**Schwierigkeit:** Ebene 1 zu leicht [ ] passend [ ] zu schwer [ ]   Ebenen 2 bis 5 ___   Ebenen 6 bis 9 ___   Boss ___
Stufe bei Ebene 5 (ohne Befehl): ___  Zeit für Stufe 5 ohne Abkürzung: ___ Min

**Wirtschaft:** Reichen Sammelstellen und Gold? Preise (Tilda) zu hoch/niedrig? ______

**Crafting-Minispiel:** Treffer Kern/Zone/knapp/daneben (je Lauf): ______   Schwierigkeit: [ ] zu leicht [ ] passend [ ] zu schwer

**Fehler** (je Fehler eine Zeile: Schritt-Nummer, was passierte, Output-Zeile wörtlich kopieren, ggf. Screenshot-Pfad):
1. ______
2. ______
3. ______

**Bestätigung der Fehlerbehebungen (T-0037):** B-0001 (Werkbänke erreichbar, beide Prompts) [ ] behoben [ ] weiter fehlerhaft; B-0002 (gemischte Gegner in 6/7/8/10) [ ] behoben [ ] weiter fehlerhaft; B-0003 (Händlerin/Werkbänke nur in Ebene 1, nicht in der Arena) [ ] behoben [ ] weiter fehlerhaft

**Fehlende Modelle/Audio, die am meisten stören** (für die Reihenfolge): ______

**Wünsche an die nächste Phase:** ______

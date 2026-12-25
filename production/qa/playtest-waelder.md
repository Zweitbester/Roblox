# Playtest-Leitfaden Wälder (Ebenen 1 bis 10)

Stand: 2026-12-22, nach T-0060 bis T-0062 (Studio zuletzt 924 bestanden).

- **Kurzfassung** (ca. 25 bis 30 Minuten): nur das, was noch niemand prüfen konnte. Bitte zuerst.
- **Voller Durchlauf** (ca. 75 bis 90 Minuten): alles Übrige, danach.
- Bei „Fehler“: rote oder gelbe Zeile aus dem Output ins Formular am Ende kopieren.

## Bekannte Grenzen (bitte nicht als Fehler melden)
- **Kein Ton** (Musik und Effekte sind erzeugt, aber noch nicht eingebaut).
- Nach Neubeitritt beginnst du immer in **Ebene 1**.
- **Wegsteine** haben keine Reisefunktion.
- **Portal** (Lindenrast) und **offenes Themen-Tor** zeigen nur „Dieser Weg ist noch nicht offen.“
- **Gegner erreichen Spieler auf Mauern nicht** (wird später behoben).
- Schmuck (Ring, Amulett) hat noch keine Wirkung. Die Händlerin verkauft nur **kleine** Heiltränke (20 %).
- Verteilte Statpunkte lassen sich nicht zurückholen.
- Über Gegnern steht eine Entwickler-Beschriftung (z. B. `dornenhase  1`, `knorrmahd  10`).
- „Immun“, „Unterbrochen!“, „Rindenhaut“ und ein Boss-Balken mit Phasenname werden noch nicht angezeigt.
- Gegner lassen keine Häute fallen (Leder nur über den Testhelfer). Kein Tutorial-Ablauf. Nacht, Nebel, Schlamm-Verlangsamung, Fluchzonen fehlen.

---

## Vorbereitung (4 Minuten, gilt für beide Teile)
1. Rojo verbinden. In `data/world/layers.json` muss stehen: `"buildTheme": 1` (Stand im Repository, nichts ändern).
2. API-Zugriff: Für die Kurzfassung am besten **aus** (Game Settings, Security). Dann hast du bei jedem Play einen frischen Charakter. **Achtung:** Ist der Zugriff an, speichern die Helfer (z. B. `boss` mit Stufe 31) dauerhaft in deinen vorhandenen Charakter. Für „Speichern“ (Teil F) wieder an.
3. **Testhelfer anlegen** (im Edit-Modus, nicht während Play): im Explorer Rechtsklick auf `ServerScriptService` (nicht auf den Ordner `Server`), Insert Object, **Script**, Name `Testhelfer`, Inhalt ersetzen durch:

```lua
-- Nur für den Playtest. Danach wieder löschen.
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
if not RunService:IsStudio() then
	return
end

local S = ServerScriptService:WaitForChild("Server")
local CharacterService = require(S.CharacterService)
local ClassService = require(S.ClassService)
local InventoryService = require(S.InventoryService)
local PlayerData = require(S.PlayerData)
local SkillService = require(S.SkillService)

local actions = {}

-- 10 Gedächtnispunkte und 500 Gold, Stufe bleibt
function actions.start(p)
	print("Punkte", SkillService.grantQuestPoints(p, 10))
	print("Gold", InventoryService.grantGold(p, 500))
end

local function levelUp(p, xp)
	local result, err = CharacterService.grantXp(p, xp)
	print("Stufe", result and result.character.level, err)
	local c = CharacterService.get(p)
	if c and c.freePoints > 0 then
		local half = math.floor(c.freePoints / 2)
		local request = { strength = half, constitution = c.freePoints - half }
		print("Statpunkte", CharacterService.allocate(p, request))
	end
	actions.start(p)
end

function actions.stufe11(p)
	levelUp(p, 25000)
end

function actions.boss(p) -- ungefähr Stufe 31
	levelUp(p, 650000)
end

function actions.material(p)
	for id, n in { ["raw.ore.1"] = 6, ["raw.wood.1"] = 3, ["mid.bar.1"] = 30, ["mid.leather.1"] = 10, ["catalyst.II.1"] = 2 } do
		print(id, InventoryService.grantStack(p, id, n))
	end
end

-- Klassen: vorher einmal das Fenster mit C öffnen
function actions.magier(p)
	PlayerData.get(p).classes.owned.magier = { kp = 0 }
	print(ClassService.grantKp(p, "task"))
end

function actions.kombi(p)
	local d = PlayerData.get(p)
	d.classes.owned.krieger.kp = 2250
	d.classes.owned.kleriker = { kp = 2250 }
	d.gold = 500
	print(ClassService.learnRecipe(p, "feldkaplan"))
end

function actions.ritter(p)
	PlayerData.get(p).classes.owned.ritter = { kp = 9000 }
	print(ClassService.grantKp(p, "task"))
end

function actions.buch(p)
	print(InventoryService.grantStack(p, "book.class.magier#rare", 1))
end

local function watch(p)
	p:GetAttributeChangedSignal("TestAktion"):Connect(function()
		local name = p:GetAttribute("TestAktion")
		if type(name) ~= "string" then
			return
		end
		p:SetAttribute("TestAktion", nil)
		local action = actions[name]
		if action then
			print("[Testhelfer]", name)
			action(p)
		else
			warn("[Testhelfer] unbekannt: " .. name)
		end
	end)
end

Players.PlayerAdded:Connect(watch)
for _, p in Players:GetPlayers() do
	watch(p)
end
print("[Testhelfer] bereit")
```

4. **Play** drücken. Erwartet im Output: `[Tests] 924 bestanden, 0 fehlgeschlagen`, `[Testhelfer] bereit`, zehnmal `[LevelBuilder] Level "wald…" (Ebene n, …) gebaut`, einmal `[LevelBuilder] Welt steht (Thema 1): 10 Ebenen, …`, `[SpawnService] Ebene 1 wacht auf`. Bauzeit aus „Welt steht“ notieren: ___ s
   - [ ] OK   - [ ] Fehler

### So gibst du Befehle
Während Play oben auf die **Server**-Ansicht umschalten, dann in die Befehlsleiste. Jede Zeile ist ein vollständiger Befehl.

- **Helfer:** `game.Players:GetPlayers()[1]:SetAttribute("TestAktion", "boss")` (statt `boss` auch `start`, `stufe11`, `material`, `magier`, `kombi`, `ritter`, `buch`). Erwartet: `[Testhelfer] …` im Output. Erst geben, wenn dein Charakter erschaffen ist.
- **Ebene wechseln:** `local p = game.Players:GetPlayers()[1]; p:SetAttribute("DevTravelTarget", "start"); p:SetAttribute("DevTravelLayer", 2)`
  - Ziele: `start`, `returnPoint`, `exitUp` (neben dem Ausgang nach oben), `exitDown` (neben dem Ausgang zurück).
  - Erwartet: `[LayerWorld] Studio-Test: Ebene 2, start: ok`, Einblendung „Ebene 2 / Birkenallee“. Das Attribut wird danach wieder leer, derselbe Befehl wirkt also erneut. Kommt `busy` oder ein anderer Code statt `ok`, erst `…SetAttribute("DevTravelLayer", nil)`, dann wiederholen.

Hinweis: Frühere Befehle mit `require(...)` direkt in der Befehlsleiste nicht mehr verwenden. Die Befehlsleiste lädt Module getrennt vom laufenden Spiel und sieht deinen Charakter nicht (am 2026-12-22 in Studio geprüft); der Testhelfer umgeht das.

Tasten: Bewegung WASD, Angriff Linksklick, Skills 1 bis 6, Sammeln/Herstellen E, Veredeln R, Inventar I, Werte P, Skills K, Klassen C, Heiltrank Q, Manatrank F, Fenster schließen Esc oder Rücktaste. Gamepad: Angriff RT, Skills X/Y/RB, LB+X/Y/RB, Steuerkreuz links Inventar, rechts Werte, oben Skills, unten Klassen, Heiltrank LT, Manatrank LB+LT, Fenster schließen B.

---

# Kurzfassung (25 bis 30 Minuten)

## K1 Neuer Charakter und erster Kampf (5 Min)
1. Nach wenigen Sekunden „Charakter erschaffen“: Mensch, **Krieger**, bestätigen. Erwartet: Figur mit Lebenspunkten, Skill-Leiste, EXP-Leiste unten.
   - [ ] OK   - [ ] Fehler
2. Helfer `start`. Dann bei Tilda (Händlerin, Nordosten der Stadt) **Spitzhacke** und **Axt** kaufen (E). Mit **Esc** schließen: Fenster zu, kein Roblox-Menü (kurzes Aufblitzen möglich).
   - [ ] OK   - [ ] Fehler
3. K: **Wuchtschlag** lernen (1 Gedächtnispunkt), Slot 1.
4. Südtor hinaus, Dornenhasen angreifen. Erwartet: Modelle statt Quader, Schadenszahlen (weiß; grau Streiftreffer; groß gelb mit „!“ kritisch; rot über dir), Wut-Balken steigt je Treffer, Taste 1 ab 15 Wut. Toter Gegner kippt, bleibt kurz liegen, verschwindet.
   - [ ] OK   - [ ] Fehler
5. **Lesbarkeit:** Sind Lebensleisten und Schadenszahlen gut lesbar, auch bei 2 bis 3 Gegnern dicht beisammen? Antwort: ______
6. **Erster Schlag:** Der erste Treffer eines Gegners kommt ohne sichtbares Ausholen (so gebaut). Stört das?  [ ] nein  [ ] ja: ______

7. **Heiltrank:** bei Tilda einen Heiltrank kaufen. Q bei vollem Leben: Hinweis, Trank bleibt. Nach Schaden Q: Leben steigt, Anzahl sinkt, 30 s Abklingzeit läuft im Knopf.
   - [ ] OK   - [ ] Fehler
8. **Werte (P)** ab Stufe 2: Zahl am Knopf, mit + planen, Vorschau rechnet mit, „Bestätigen“ zweimal drücken.
   - [ ] OK   - [ ] Fehler
9. **Ausrüstung** (ab Stufe 4, Gold mit Helfer `start`): Zweihandwaffe kaufen und anlegen, Schadenszahl steigt spürbar, beim Ablegen sinkt sie.
   - [ ] OK   - [ ] Fehler   - [ ] Übersprungen

## K2 Zu Fuß in Ebene 2 (3 Min)
1. In Lindenrast nach Osten: Ausgang am rechten Kartenrand, im nördlichen Drittel (an den Grauwölfen vorbei). Hindurchlaufen.
   - Erwartet: Ankunft in der Birkenallee neben dem Eingang, Einblendung „Ebene 2 / Birkenallee“, kein sofortiger Rücksprung, kein Gegner greift in den ersten 5 s an.
   - [ ] OK   - [ ] Fehler
2. Zurück durch den linken Ausgang und wieder vor.
   - [ ] OK   - [ ] Fehler   - Wirkt das harte Versetzen (ohne Abblenden) störend? ______

## K3 Handy-Leistung in Ebene 2 und 6 (3 Min)
1. Test, Device, ein Handy wählen (quer). Bildrate einblenden (Studio-Statistiken oder MicroProfiler).
2. In Ebene 2 durch die Allee laufen und die Kamera einmal ganz drehen. Dann per Befehl Ebene **6** und dasselbe.
   - Erwartet: flüssig, Bäume sind da, keine unsichtbaren Wände ohne Baum.
   - Ebene 2: ___ FPS, Ruckler [ ] nein [ ] ja    Ebene 6: ___ FPS, Ruckler [ ] nein [ ] ja
   - Stört es, wenn die Kamera in Baumkronen gerät? ______
   - **Wichtig:** Der Emulator rechnet mit deinem PC. Er zeigt nur das Layout sicher, nicht die Leistung eines echten Handys. Gib an, ob du auf einem echten Gerät geprüft hast: [ ] ja [ ] nein

## K4 Kartenrand und Hornkeiler (4 Min)
Erst Helfer `boss` (Stufe ungefähr 31, Statpunkte verteilt), damit nichts tödlich wird.
1. **Rand:** Ebene **3**, Ziel `start`. Am Westrand nach Süden laufen, dann am Südrand etwas nach Osten: dort stehen Gegner und eine Sammelstelle direkt am Rand. Mit dem Rücken zur Mitte an den Rand stellen, kämpfen (auch Wuchtschlag) und sammeln, Kamera von außerhalb der Karte.
   - Erwartet: unsichtbare Wand, kein Herausfallen, Anklicken der Gegner und „Abbauen/Fällen“ funktionieren normal.
   - [ ] OK   - [ ] Fehler
2. **Hornkeiler:** Ebene **7**. Einem Hornkeiler (groß, lila Umriss) auf mittlere Entfernung (etwa 2 bis 3 Feldlängen) gegenüberstehen und den Ansturm abwarten (rote Linie am Boden). Zweimal: einmal stehen bleiben, einmal seitlich ausweichen.
   - Erwartet: Ansturm entlang der Linie, Ausweichen verhindert den Schaden, danach steht der Keiler neben dir am Boden.
   - [ ] OK   - [ ] Er stand auf mir / in mir (früher beobachtet)   - [ ] Anderer Fehler: ______

## K5 Boss Urahn Knorrmahd (7 Min)
Charakter aus K4 (Helfer `boss` schon gegeben). Befehl:
`local p = game.Players:GetPlayers()[1]; p:SetAttribute("DevTravelTarget", "returnPoint"); p:SetAttribute("DevTravelLayer", 10)`

1. Erwartet: Ankunft südlich vor der Arena. Im Norden das Tor: Flügel und Siegel zu. Links und rechts entlang der Wand laufen und springen: **kein Weg dahinter**.
   - [ ] OK   - [ ] Fehler
2. In die Arena gehen. **Phase 1:** rote Vorwarnungen (Linie = Wurzelhieb, Kreis um den Boss = Stampfer, Kreis unter dir = Wurzelruf, danach 3 s langsamer). Animation passt zum Treffer.
   - [ ] OK   - [ ] Fehler   - Linie und Kreise neben dem großen Modell gut sichtbar? ______
3. **Phasenwechsel** (bei etwa zwei Drittel und einem Drittel Leben, also zweimal): Boss zeigt eine eigene Animation, ist 3 s unverwundbar, danach kommt ein Wurzelkriecher (Brutwelle). Solange er lebt, macht der Boss-Balken nur etwas langsamer Fortschritt (70 % Schaden), ohne Anzeige.
   - [ ] beide Wechsel gesehen   - [ ] Fehler: ______   - War klar, dass man den Wurzelkriecher töten soll? ______
4. **Sieg** (Schätzung auf Stufe 31: wenige Minuten): Sterbeanimation abspielen lassen und sofort ansehen, die Leiche verschwindet nach etwa 4 s. EXP-Leiste steigt, Klassenpunkte im Klassenfenster.
   - [ ] OK   - [ ] Fehler
   - **Haltung der toten Knorrmahd:** Arme ragen nach oben. Stört das?  [ ] nein [ ] ja (Screenshot: Win+Umschalt+S)
5. **Themen-Tor:** Flügel und Siegel verschwinden beim Sieg, der Rahmen bleibt. Sofort nach Norden gehen und hindurch: Hinweis „Dieser Weg ist noch nicht offen.“, dahinter Boden, kein Sturz.
   - [ ] OK   - [ ] Fehler
6. Etwa 90 s nach dem Sieg (nur im Studio so kurz): Tor wieder zu und gesperrt, Boss steht wieder.
   - [ ] OK   - [ ] Fehler

Falls du unterwegs stirbst: du erscheinst vor der Arena. Innerhalb von 30 s wieder hineingehen, sonst heilt der Boss voll.

## K6 Zwei Spieler in verschiedenen Ebenen (4 Min)
1. Stop. Test-Reiter, **Clients and Servers**, 2 Players, Start. Beide Charaktere erschaffen.
2. Im Server-Fenster: `local p = game.Players:GetPlayers()[2]; p:SetAttribute("DevTravelTarget", "start"); p:SetAttribute("DevTravelLayer", 2)`
   - Erwartet: nur dieses Fenster wechselt; der andere Spieler bleibt in Ebene 1. Jeder sieht nur seine Ebene, seine Gegner und nicht den anderen.
   - [ ] OK   - [ ] Fehler
3. Beide gleichzeitig kämpfen. Erwartet: Zahlen, Schaden und XP wirken nur in der eigenen Ebene, kein Ruckeln.
   - [ ] OK   - [ ] Fehler
4. Spieler 2 zurück auf Ebene 1 (Befehl mit `1`): beide sehen sich wieder. Nach etwa 30 s: `[SpawnService] Ebene 2 ruht.`
   - [ ] OK   - [ ] Fehler

## K7 Handy-Layout kurz (2 Min)
Wieder ein Spieler, Device-Emulator Handy quer: Leisten, Einblendung beim Ebenenwechsel und Lebensleisten lesbar, nichts verdeckt Joystick oder Sprungknopf.
- [ ] OK   - [ ] Fehler: ______

---

# Voller Durchlauf

## Teil A: Lindenrast (ca. 25 Min)

### A1 Charakter und Stadt
- Charaktererstellung mit **Zurück** vor und zurück prüfen. Erwartet: keine rote Zeile im Output, `Profil … geladen`.
  - [ ] OK   - [ ] Fehler
- Du startest nahe dem Südtor. Palisade mit Toren, Häuser mit Dach, Bäume, Markt mit genau **einem** Portal und Wegstein.
  - [ ] OK   - [ ] Fehler
- Tilda Weidenkorb (E): Heiltrank und Schwert kaufen; Reiter Verkaufen: Schwert zurückverkaufen (weniger Gold als der Kauf). Ohne Geld: „Dafür fehlt dir …“. Schwert anlegen braucht Stufe 4.
  - [ ] OK   - [ ] Fehler
- Inventar (I) bei offenem Chat: Fenster liegt nicht über dem Chat, Knöpfe und Leisten bleiben frei (bei etwa 800 x 600 und in Vollbild).
  - [ ] OK   - [ ] Fehler

### A2 Sammeln
1. Ohne Werkzeug an einer Stelle: Prompt zeigt sofort „Braucht: …“, Halten bricht ab, nichts im Inventar.
   - [ ] OK   - [ ] Fehler
2. Mit Werkzeug: 2 s halten, „+n“ (2 bis 4), Stelle verschwindet und kommt nach 180 s wieder. Zu früh loslassen: nichts.
   - [ ] OK   - [ ] Fehler
3. Haltbarkeit im Inventar sinkt nach einigen Vorgängen. Reichen die Stellen in Ebene 1 für 3 Erz und 1 Holz in kurzer Zeit?
   - [ ] OK   - [ ] Fehler

### A3 Veredeln und Herstellen
Werkbänke „Esse und Amboss“ und „Gerbtisch“ auf dem Handwerksplatz im Westen der Stadt.
1. Beide Prompts „Herstellen“ (E) und „Veredeln“ (R) erreichbar.
   - [ ] OK   - [ ] Fehler
2. Veredeln: Rohstoffe werden 1 zu 1 zu Barren/Brettern. Ohne Rohstoffe: „Du hast keine Rohstoffe zum Veredeln.“
   - [ ] OK   - [ ] Fehler
3. Helfer `material`, Fenster mit Reitern „Mit Minispiel“ und „Ruhiger Modus“. Minispiel: fünf Schläge. Treffer Kern/Zone/knapp/daneben: ___ . Ein Finger genügt, faire Zone?
   - [ ] OK   - [ ] Fehler
4. Ruhiger Modus: läuft ohne Eingaben. Abbruch vor dem ersten Schlag verbraucht nichts.
   - [ ] OK   - [ ] Fehler

## Teil B: Kampf, Skills, Klassen (ca. 20 Min)
**Frischen Charakter verwenden** (Stop, Play, API aus): Rang-XP gibt es nicht gegen Gegner, die 8 oder mehr Stufen unter dir sind.

### B1 Kampf
1. Nach dem Kampf heilst du erst nach etwa 5 s, nicht währenddessen.
   - [ ] OK   - [ ] Fehler
2. Vorwarnungen vor Fähigkeiten sichtbar; Grauwölfe greifen als Rudel an. Wurzelkriecher sind versteckt, bis man nah ist.
   - [ ] OK   - [ ] Fehler
3. Starterbonus: Wie schnell kommt Stufe 2? ___ Min
4. Wut sinkt erst außerhalb des Kampfes. EXP-Leiste füllt sich, beim Aufstieg springt sie zurück.
   - [ ] OK   - [ ] Fehler

### B2 Skills
1. Helfer `start`. K: Kopf „Gedächtnis: … · Frei: …“. Wuchtschlag lernen, Slot 1. Gesperrte Reihen nennen den Grund.
   - [ ] OK   - [ ] Fehler
2. Wuchtschlag gegen Gegner auf deiner Stufe einsetzen (ab etwa 13 Treffern): goldene Meldung zum Rangaufstieg, Slot zeigt „R2“, Skillbaum zeigt Rang-XP.
   - [ ] OK   - [ ] Fehler
3. Ohne genug Wut: Balken mit rotem Rahmen und „!“, „Nicht genug Wut.“ Zu weit weg: „Ziel zu weit weg.“
   - [ ] OK   - [ ] Fehler
4. Fernkampf-Skill lernen und belegen: Energie-Balken erscheint, füllt sich schnell. Magie-Skill: Mana.
   - [ ] OK   - [ ] Fehler
5. „Vergessen“ mit Rückfrage (Esc schließt nur die Rückfrage): Slot leer, Rang bleibt erhalten.
   - [ ] OK   - [ ] Fehler

### B3 Klassenfenster (C)
1. C öffnen, dann Helfer `magier`: Magier erscheint, als Nebenklasse wählbar.
   - [ ] OK   - [ ] Fehler
2. Klassen-Skills haben Namen und Beschreibung; gesperrte zeigen „ab Rang n“. Bei einem belegbaren Skill erscheint das Slot-Raster 1 bis 6, der Skill landet in der Leiste und lässt sich einsetzen.
   - [ ] OK   - [ ] Fehler
3. Helfer `kombi`, Reiter Kombinieren: Vorschau mit Kosten und roter Warnung, Knopf halten. Ergebnis „Neue Klasse: Feldkaplan!“, Krieger und Kleriker weg.
   - [ ] OK   - [ ] Fehler
4. Helfer `ritter`, Ritter als Hauptklasse: Lebenspunkte ändern sich.
   - [ ] OK   - [ ] Fehler
5. Helfer `buch`, Reiter Weitergabe, Buch lesen: „Buch gelesen: …“.
   - [ ] OK   - [ ] Fehler
6. Optional, 2 Spieler: Training anbieten und annehmen, über 30 Studs weggehen beendet es.
   - [ ] OK   - [ ] Fehler   - [ ] Übersprungen

## Teil C: Alle Ebenen zu Fuß (ca. 25 Min)
Frischen Charakter auf Helfer `stufe11`. Von Ebene 1 durch den jeweils rechten Ausgang bis Ebene 10. Je Ebene: Ankunft sicher, Einblendung, Ausgang gefunden, Gänge nicht durch Sammelstellen oder Deko blockiert.

| Ebene | Ausgang (rechter Rand) | Was ansehen | OK | Fehler |
|---|---|---|---|---|
| 1 Lindenrast | nördliches Drittel | Stadt, Bäume, ein Portal | [ ] | [ ] |
| 2 Birkenallee | Mitte | Allee, Grauwolf-Rudel, Hort am Südabzweig | [ ] | [ ] |
| 3 Pilzgrund | Mitte | Dorf Moosbruck, Pilze | [ ] | [ ] |
| 4 Räuberschlucht | südliches Drittel | Enge Schlucht, Waldräuber (Fernkampf), Hornkeiler | [ ] | [ ] |
| 5 Dornenhecken | ganz im Süden | Labyrinth, Wegstein in der Mitte, Rindenwächter | [ ] | [ ] |
| 6 Nachtforst | Mitte (Eingang etwas südlicher) | Dichter dunkler Wald, Nachtkäuze, Glühwisps | [ ] | [ ] |
| 7 Keilersuhle | Mitte | Schlamm, Hornkeiler: zu schwer? | [ ] | [ ] |
| 8 Hexenhain | Mitte | Dorf Eulenhalt, Steinringe, Baumhexen | [ ] | [ ] |
| 9 Wipfelweg | südliches Drittel | Holzstege, Höhenstufen mit Sprung schaffbar | [ ] | [ ] |
| 10 Eichenthron | keiner (Eingang links unten) | Arena, ein Tor | [ ] | [ ] |

- Gegner-Modelle: richtige Blickrichtung, Füße am Boden, Nachtkauz und Glühwisp schweben, keine grauen Quader: ______
- Unterscheiden sich die Ebenen deutlich? Zu lang oder zu leer? ______
- Keine Händlerin und keine Werkbank außerhalb von Ebene 1 (so gewollt).

## Teil D: Boss fair (ca. 10 Min, optional)
Frischer Charakter, Helfer `stufe11` (Boss ist Stufe 10), Befehl aus K5. Die Rechnung im Design erwartet solo etwa 8 Minuten und setzt Rüstung und Heiltränke voraus: vorher ausrüsten und Tränke kaufen. Mit kleinen Heiltränken ist es schwerer als berechnet, eine Niederlage ist kein Fehler.
- Wie weit gekommen (Phase 1/2/3)? ___  Wie lange? ___ Min  Fairness der Vorwarnungen: ______
- Nach Niederlage (30 s niemand in der Arena): Boss wieder voll, Phase 1.
  - [ ] OK   - [ ] Fehler
- Optional mit 2 Spielern gegen den Boss: beide in Ebene 10, Boss hat spürbar mehr Leben.
  - [ ] OK   - [ ] Fehler   - [ ] Übersprungen

## Teil E: Tod (ca. 4 Min)
Befehl: `game.Players:GetPlayers()[1].Character.Humanoid.Health = 0`
1. In Ebene 3 oder 8: Wiedereinstieg am Rückkehrpunkt derselben Ebene. In Ebene 7 oder 2: am Eingang derselben Ebene. Kein Verlust von Stufe oder Gold.
   - [ ] OK   - [ ] Fehler
2. Ist kurz die Lindenrast zu sehen, bevor du in deine Ebene versetzt wirst? Stört das? ______
3. Erfahrungsschuld ab Ebene 11 ist im Spiel noch nicht erreichbar (keine Ebene 11). Nicht prüfen.

## Teil F: Speichern (ca. 5 Min, nur mit API-Zugriff)
1. API-Zugriff an, in einer Ebene ab 2 Inventar, Gold, Ausrüstung, Stufe, Klassen, Skills, Slots und Ränge merken. Stop, Play.
   - Erwartet: keine Charaktererstellung, alles wie vorher, **Start in Ebene 1**, keine `[DataStore]`- oder `[PlayerData]`-Fehler.
   - [ ] OK   - [ ] Fehler   - [ ] Nicht prüfbar

## Teil G: Geräte (ca. 10 Min)
**Handy-Emulator** (kleines und großes Handy, quer und hoch, zusätzlich Tablet):
- [ ] Charaktererstellung passt, Knöpfe tippbar
- [ ] Skill-Bogen nach erster Berührung; Angriff halten und Skill tippen gleichzeitig
- [ ] Inventar, Händler, Werkbank, Minispiel, Skills, Klassen bedienbar und scrollbar
- [ ] Zwei Prompts an der Werkbank überlappen nicht
- [ ] EXP-Leiste liegt nicht auf Joystick oder Sprungknopf
- [ ] Ausgangs-Pfeile aus üblicher Kameradistanz erkennbar
Fehler: ______

**Gamepad** (Emulator oder echtes Pad):
- [ ] Charaktererstellung: Steuerkreuz, A, B
- [ ] RT Angriff, X/Y/RB und LB+X/Y/RB Skills
- [ ] Fenster: A bestätigt, B schließt, LB/RB wechseln Reiter, kein Skill löst bei offenem Fenster aus
- [ ] Händler und Werkbank mit X, Minispiel mit A, Sammeln halten X, Veredeln Y
Fehler: ______

---

## Aufräumen
Script `ServerScriptService.Testhelfer` löschen, bevor du den Place speicherst oder veröffentlichst.

## Rückmeldeformular
**Geprüft:** Kurzfassung [ ] voller Durchlauf [ ]   PC [ ] Handy-Emulator [ ] echtes Handy [ ] Gamepad [ ]   API an [ ] aus [ ]   Dauer: ___ Min
**Tests:** ___ bestanden, ___ fehlgeschlagen   **Bauzeit der Welt:** ___ s

**Die offenen Punkte auf einen Blick**
| Punkt | Ergebnis |
|---|---|
| Sieg über Knorrmahd, beide Phasenwechsel | |
| Sterbeanimation; Haltung der Leiche stört? | |
| Themen-Tor öffnet und schließt wieder | |
| Handy-Leistung Ebene 2 / Ebene 6 (Emulator oder echt?) | |
| Zwei Spieler in verschiedenen Ebenen | |
| Lebensleisten und Schadenszahlen lesbar? | |
| Kämpfen und Sammeln am Kartenrand | |
| Hornkeiler-Ansturm: stand er auf dir? | |
| Erster Schlag ohne Ausholen: stört das? | |

**Was hat Spaß gemacht?** ______
**Was war langweilig oder unklar?** ______
**Schwierigkeit:** Ebene 1 ___   Ebenen 2 bis 5 ___   Ebenen 6 bis 9 ___   Boss ___
**Wirtschaft und Minispiel:** ______
**Fehler** (je Zeile: Schritt, was passierte, Output-Zeile wörtlich, ggf. Screenshot-Pfad):
1. ______
2. ______
3. ______

**Frühere Fehler** (falls im Vorbeigehen gesehen): Werkbänke erreichbar, beide Prompts (B-0001) [ ] ja [ ] nein; gemischte Gegner in Ebene 6/7/8/10 (B-0002) [ ] ja [ ] nein; Händlerin und Werkbänke nur in Ebene 1 (B-0003) [ ] ja [ ] nein

**Wünsche an die nächste Phase:** ______

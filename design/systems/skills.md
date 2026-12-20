# System: Skills (Nahkampf, Fernkampf, Magie)

> Ticket T-0005, umgeschrieben in T-0040 (D-0026) · Stand 2026-12-20 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001, `stats.md` (Schadensformel), `classes.md` (Affinität, Klassen-Skills), D-0026 (Rückmeldung Wald-Playtest)
> Werte: `data/balance/skills.json` (T-0009; neu: `memory`, `rankUse`), `skillBonuses.json` (Rang-Boni, D-0027, erzeugt), `skillCast.json` (Einsatz T-0019; neu: `resources`), Klassen-Skills: `class-skills.md`, `classSkills.json` (T-0011)
> Simulation: `tools/balance/skill_progress_sim.py`, Boni-Erzeuger: `tools/balance/gen_skill_bonuses.py`, Konsistenz: `tools/balance/check_balance_data.py`
> Entscheidungen: D-0026, D-0027 (Klassen-Skills mit Rängen, Rang-Boni, steile Rangkurve, Wutstau behält den Namen)
> Übergabe mit Vertrag für die Umsetzung: `production/handoffs/T-0040.md` (T-0041)

## Ziel / Spielgefühl
- Drei klar getrennte Zweige: **Nahkampf** (nah dran, **Wut**), **Fernkampf** (Abstand halten, **Energie**), **Magie** (Wirkung auf Fläche/Verbündete, **Mana**).
- Wer einen Skill oft benutzt, wird mit ihm besser: Der Rang eines Skills steigt **durch Einsatz**, nicht durch Punkteverteilen, und das gilt auch für Klassen-Skills. Die ersten Ränge kommen in Minuten, Meisterschaft braucht anhaltende Übung (D-0027). Höhere Ränge schalten **besondere Boni** frei. Das belohnt Spielen statt Rechnen und ist für junge und neue Spieler leichter zu verstehen.
- Skillpunkte heißen **Gedächtnispunkte** und bestimmen nur, **welche** Skills man gleichzeitig beherrscht (Gedächtnis als Platz). Ein Skill, der vergessen wird, behält seinen Rang.
- Wenige Tasten, viel Wirkung: höchstens 6 aktive Skills, auf Handy, PC und Gamepad gleich spielbar.
- Wut belohnt Mittendrin-Sein (treffen und getroffen werden), Energie belohnt kurze Erholungspausen, Mana bleibt wie bisher. Keine Ressource blockiert lange.

Pillar-Bezug (vorläufig): Eigener Weg (Builds aus Gedächtnis und Rängen), Mittendrin (Wut aus dem Nahkampf).

## Aufbau

| Element | Regel |
|---|---|
| Gedächtnispunkte (GP) | Herkunft = bisherige Skillpunkte: 1 je Stufenaufstieg (99) + 1 extra je 10. Stufe (10) + 10 aus besonderen Aufgaben = **119** bei Stufe 100 (Mensch +5). Berechnet, nicht gespeichert (Ausnahme `memoryBonus`, siehe Migration) |
| Freischalten | Ein Skill kostet GP nach seinem Tier: **T1 = 1, T2 = 4, T3 = 9, T4 = 14**. Ein voller Zweig (8 Skills) = **56 GP** |
| Tier-Voraussetzung | Mindeststufe T1 1 · T2 10 · T3 25 · T4 40 **und** GP im Zweig: T2 ≥ 1, T3 ≥ 5, T4 ≥ 14 (also mindestens ein Skill aus jedem niedrigeren Tier) |
| Ränge | 1–10 je aktivem Skill (Zweig und Klasse). Rang 1 beim Freischalten. Aufstieg nur durch Rang-XP (Abschnitt „Rang durch Nutzung“); Boni bei Rang 5, 8 und 10 (Abschnitt „Rang-Boni“) |
| Rang-Obergrenze | Zweig-Skill: 10 im Zweig mit Affinität (Haupt- oder Nebenklasse), sonst 5. Klassen-Skill: 10 (Hauptklasse), 5 (nur Nebenklasse oder Fremd-Skill) |
| Skills gleichzeitig | Begrenzt durch GP: mit 119 GP zwei Zweige voll (112 GP) oder alle 24 Skills nie; drei Zweige voll (168 GP) sind nicht möglich |
| Slots | höchstens 6 aktive Skills in Slots, passive Klassen-Skills brauchen keinen Slot |
| Ressource | Nahkampf: **Wut**. Fernkampf: **Energie**. Magie: **Mana**, Kosten = Grundkosten × (1 + L/10) (unverändert). Ausdauer entfällt als Skill-Ressource |
| Globale Abklingzeit | 0,5 s nach jedem aktiven Skill |
| Kontrolleffekte | Elite: halbe Dauer; Boss: immun gegen Festhalten/Betäuben, Verlangsamung halbiert; gleicher Effekt auf gleiches Ziel binnen 10 s: halbe Dauer |
| Vergessen | Einzelner Skill: `2 × L` Gold, bis Stufe 10 kostenlos. Gibt die GP zurück, Rang und Rang-XP bleiben erhalten |
| Zurücksetzen (alle vergessen) | erstes Mal kostenlos, danach `50 × L` Gold (Goldsenke, unverändert). Rang und Rang-XP bleiben erhalten |
| Fremd-Skills | max. 2 Klassen-Skills fremder Klassen, nur per Buch/Training (siehe unten); kosten keine GP |
| Klassen-Skills | kosten keine GP (der Klassenrang schaltet sie frei), steigen aber **wie Zweig-Skills im Rang durch Einsatz** (D-0027); sie nutzen Wut, Energie oder Mana nach ihrem Zweig. Passive Klassen-Skills haben keine Ränge |

Skillfaktor bei Rang r: `Faktor(r) = Grundfaktor + (n(r) − 1) × Zuwachs` mit Zahlenrang `n(r)` (bis Rang 5 gleich r, danach halbes Wachstum, siehe „Rang durch Nutzung“). Basisangriff = Faktor 1,0. Alle weiteren „je Rang“-Zuwächse (Dauer, Bonus, Abklingzeit) gelten genauso ab Rang 2: Rang 1 = Grundwert. Die Tabellen unten zeigen die Werte von Rang 1 bis 5. Kettenblitz: Ziele nach Rang 1–5 = 3, 3, 4, 4, 5 (ab Rang 5 bleibt es bei 5; mehr Ziele über den Rang-8-Bonus).

## Gedächtnispunkte (Freischalten und Vergessen)

### Herkunft und Freischalten
- Die Menge der GP ist gleich der bisherigen Skillpunkte (gleiche Formel, `skills.json` → `points`). Sie werden nicht mehr in Ränge investiert, sondern belegen Gedächtnis, solange ein Skill **gelernt** ist.
- `belegt = Σ unlockCostByTier[Tier]` über alle gelernten Skills; `frei = GP gesamt + memoryBonus − belegt` (nie negativ angezeigt).
- Lernen verlangt: Tier erreicht (Stufe und GP im Zweig), `frei ≥ Kosten`, Skill noch nicht gelernt. Ein Skill ohne Affinität im Zweig kann gelernt werden (Rang-Obergrenze 3).

| Stufe | GP gesamt (ohne Aufgaben bis Stufe 50) | Skills eines Zweigs in günstigster Reihenfolge | GP übrig |
|---|---|---|---|
| 2 | 1 | 1 von 8 | 0 |
| 5 | 4 | 2 von 8 | 2 |
| 10 | 10 | 4 von 8 | 0 |
| 25 | 26 | 5 von 8 | 7 |
| 40 | 43 | 7 von 8 | 1 |
| 50 | 64 | 8 von 8 | 8 |
| 100 | 119 | 8 von 8 | 63 |

Begründung der Kosten: Ein Zweig bleibt 56 GP wie vorher (zwei volle Zweige = 112 ≤ 119, drei = 168 > 124). Der erste Skill ist ab Stufe 2 für 1 GP frei wie bisher; spätere Tiers sind teurer, weil sie stärker sind (Quelle: Simulation).

### Vergessen und Zurücksetzen
- **Vergessen** (ein Skill): Der Skill ist nicht mehr gelernt, verlässt den Slot, die GP sind sofort wieder frei. `ranks[skill]` und `rankXp[skill]` bleiben erhalten (`keepRankOnForget`). Wer ihn später neu lernt (GP erneut bezahlen), hat seinen alten Rang sofort wieder.
- Kosten: `2 × L` Gold (Stufe 50: 100 Gold, Einnahmen dort rund 460 Gold je Stunde), bis Stufe 10 kostenlos (Einsteiger sollen ausprobieren). Server prüft Gold; die UI verlangt Bestätigung.
- **Zurücksetzen** (alle Skills vergessen): wie bisher, erstes Mal frei, danach `50 × L` Gold. Löscht keine Ränge.
- Beim Vergessen gibt es keinen Verlust von Rang-XP. Der Zweck ist Experimentieren, nicht Strafe.
- Ein Klassenwechsel, der die Rang-Obergrenze senkt, ändert nichts an GP und Rang-XP; der Skill wirkt mit gedecktem Rang und inaktiven Boni oberhalb davon (wie vorher). Klassen-Skills verlassen die Slots, wenn die Klasse sie nicht mehr freischaltet (bestehende Regel).

## Rang durch Nutzung

Leitprinzip (D-0027): **Mittelmaß erfordert wenig Aufwand, echte Meisterschaft verlangt anhaltende, bewusste Übung.** Die ersten Ränge kommen in Minuten, die letzten brauchen rund hundert Stunden Dauereinsatz. Das gilt für **alle aktiven Skills**: Zweig-Skills und aktive Klassen-Skills.

### Ränge und Kurve
- **10 Ränge** (`rankUse.maxRank`). Begründung unten („Wie viele Ränge?“).
- Rang r ist erreicht, sobald `Rang-XP ≥ xpToRank[r]`; kumuliert **Rang 2: 12 · 3: 40 · 4: 110 · 5: 300 · 6: 750 · 7: 1800 · 8: 4200 · 9: 9500 · 10: 21000**. Die Abstände wachsen je Rang um das 2,2- bis 2,7-fache (Prüfskript).
- Rang-Obergrenze: Zweig-Skill mit Affinität **10**, ohne Affinität **5**. Klassen-Skill der Hauptklasse **10**, nur der Nebenklasse **5**, Fremd-Skill (nach abgeschlossener Aneignung) **5** (`rankUse.classSkills.maxRankByAccess`). Rang-XP wachsen höchstens bis `xpToRank[Obergrenze]`; steigt die Obergrenze später, läuft es weiter. Passive Klassen-Skills haben keine Ränge (kein Einsatz, Annahme 13).
- **Zahlen:** Zahlenrang `n(r) = r` bis Rang 5, danach `5 + 0,5 × (r − 5)` (Rang 10: 7,5). Zweig-Skills: `Faktor(r) = Grundfaktor + (n(r) − 1) × Zuwachs`, alle „je Rang“-Werte (Dauer, Bonus, Abklingzeit) genauso; `targetsByRank` wird mit `min(r, 5)` gelesen; die Abklingzeit sinkt nie unter 50 % des Grundwerts (Phasenschritt). Rang 1 bis 5 ergeben genau die bisherigen Zahlen (Rang 5 = bisheriges Maximum), Rang 10 liegt rund 20 % darüber (Tabelle unten).
- **Klassen-Skills:** Hauptwert (`factor`, `healFractionOfMaxHp`, `absorbFraction…`, `value`) × `1 + 0,04 × (n(r) − 1)`: Rang 5 +16 %, Rang 10 +26 %. Alles andere (Dauer, Radius, Abklingzeit) bleibt, dafür sorgen die Rang-Boni.

### Rang-XP je Einsatz
- Jeder **gültige Einsatz** eines Skills gibt `Rang-XP = Gewicht(Abklingzeit) × Gegnerfaktor`.
- `Gewicht = clamp((Abklingzeit + 1,5 s) / 6 s, 0,5, 20)`. Skills mit langer Abklingzeit geben mehr je Einsatz, damit jeder Skill bei Dauereinsatz **gleich schnell** steigt (rund 215 Rang-XP je Spielstunde, bis zu einer Abklingzeit von 120 s). Beispiele: Funkenlanze (1,5 s) 0,5; Wuchtschlag (4 s) 0,92; Erdspalter (15 s) 2,75; Klingenfuror (45 s) 7,75; ein Klassen-Skill mit 90 s 15,25. Klassen-Skills mit 180 s Abklingzeit (Obergrenze des Gewichts) steigen mit rund zwei Dritteln dieser Rate.
- `Gegnerfaktor` je Gegnerstufe minus Spielerstufe (Δ): Δ ≥ −2 → 1,0; Δ ≤ −8 → 0; dazwischen linear. Elite × 1,5, Boss × 2,0. Stärkere Gegner geben nicht mehr (kein Anreiz, sich in zu starke Gegner zu stürzen).
- Auf- und Abrunden: Rang-XP sind Kommazahlen; der Server rechnet mit Zahl und speichert auf 0,01 gerundet.

### Gültiger Einsatz (nur dann gibt es Rang-XP)
1. Der Server hat den Einsatz ausgeführt: Skill gelernt (Zweig) bzw. freigeschaltet (Klasse) und im Slot, Kosten bezahlt, Abklingzeit gestartet. Abgebrochene Einsätze (Ziel stirbt beim Aufladen, Unterbrechung, Ressource fehlt) geben nichts.
2. **Wirkung** je Art des Skills:

| Art (`kind`, Zweig-Skills in `skillBonuses.json` → `branchKinds`) | Gültig, wenn |
|---|---|
| `strike`, `area`, `zone`, `trap`, `summon`, `debuff`, `taunt`, `duel` | mindestens ein gültiger Gegner wurde getroffen oder betroffen (Schaden > 0 oder Wirkung gewirkt; „Immun“ zählt nicht). Fläche = ein Einsatz, höchster Gegnerfaktor der Betroffenen. Bei `zone`, `trap`, `summon` zählt der Einsatz beim ersten Treffer innerhalb der Lebensdauer |
| `heal`, `cleanse` | mindestens 1 LP wirksam geheilt (oder etwas entfernt) **und** dem Ziel fehlten vor der Heilung ≥ 10 % der max. LP (`support.minMissingHpFraction`). Volles Leben geheilt: nichts |
| `shield`, `buff`, `ward`, `mobility`, `reveal`, `utility` | Support: Rang-XP erst, wenn der Spieler **binnen 6 s** (`support.windowSeconds`) im Kampf ist (`combatTriggers`) und ein gültiger Gegner existiert. Sonst verfällt der Einsatz. Gegnerfaktor = höchster unter den gültigen Gegnern, die den Spieler oder einen Gruppenspieler im Umkreis 40 Studs bedrohen |

3. **Gegner gültig (Schutz gegen Trainingsziele und Ausnutzen):**
   - Das Ziel ist ein Gegner mit Gegenwehr: kann angreifen (`attackIntervalSeconds > 0` und Schadensfaktor > 0). Übungsziele ohne Angriff, Verbündete und Objekte geben **nichts**.
   - KI-Zustand `chase` oder `attack` und der Spieler steht in der Bedrohungstabelle des Gegners. Gegner im Zustand `idle` oder `return` (Rückzug, Leash) geben nichts. So zählt kein Beschuss eines Gegners, der den Spieler nicht erreichen kann und aufgibt.
   - Ziel lebt (Einsatz auf ein Ziel, das im selben Moment stirbt, zählt, wenn der Schaden > 0 war).
4. **Abklingzeit zählt:** höchstens ein Zuschlag je Skill alle `minSecondsBetweenAwards` = 1,0 s zusätzlich zur Abklingzeit. Das Gewicht wächst mit der Abklingzeit, kurze Abklingzeiten geben also nie mehr Rang-XP je Sekunde als lange.
5. **Gegner-Budget:** Je Gegner (Instanz) und Spieler sind insgesamt höchstens `enemyBudgetXp` Rang-XP aus allen Skills zusammen möglich: normal 24, Elite 60, Boss 180. Danach gibt dieser Gegner nichts mehr (zähe oder unerreichbare Ziele sind nicht zu melken). Das Budget gilt für Schadens-/Kontroll-Einsätze mit dem Gegner als Ziel; Support-Einsätze haben kein Budget, sind aber durch Abklingzeit und Kampfpflicht begrenzt.
6. **Server entscheidet:** Der Client schickt nur den Einsatz; Rang-XP berechnet der Server. Rang-Aufstieg erzeugt ein Ereignis für den Client („Wuchtschlag Rang 3“, bei einem Bonus-Rang mit Hinweis auf den neuen Bonus).
7. Tod: Rang-XP bleiben. Spieler verlässt den Server: gutgeschriebene Rang-XP stehen im Profil (Autosave), nicht gutgeschriebene Support-Einsätze verfallen.
8. Kein Rang-XP für den Basisangriff, für passive Skills und für Skills in Aneignung (Fremd-Skills, bis die Aneignung 100 % erreicht).

### Erwartete Zeiten (Simulation, `skill_progress_sim.py`)
Annahmen: 40 % der Spielzeit im Kampf, mittlerer Gegnerfaktor 0,9, der Skill wird nach Ablauf der Abklingzeit im Mittel 1,5 s später eingesetzt. Alle Zweig-Skills und Klassen-Skills bis 120 s Abklingzeit steigen bei Dauereinsatz gleich schnell:

| Rang erreicht | Rang-XP kumuliert | Spielzeit mit Dauereinsatz des Skills |
|---|---|---|
| Rang 2 | 12 | 3 Minuten |
| Rang 3 | 40 | 11 Minuten |
| Rang 4 | 110 | 31 Minuten |
| Rang 5 | 300 | 1,4 Stunden (Obergrenze ohne Affinität; 1. Bonus) |
| Rang 6 | 750 | 3,5 Stunden |
| Rang 7 | 1800 | 8,3 Stunden |
| Rang 8 | 4200 | 19,4 Stunden (2. Bonus) |
| Rang 9 | 9500 | 44 Stunden |
| Rang 10 | 21000 | 97 Stunden (3. Bonus, Meisterschaft) |

Wer sechs Skills im Slot hat, lässt alle gleichzeitig steigen. Rang 10 nach rund hundert Stunden passt zum Langzeitziel (150 Stunden bis Stufe 100): Wer ein Spiel lang dieselben Skills übt, meistert sie am Ende. Klassen-Skills mit 180 s Abklingzeit brauchen rund 147 Stunden. Kein Tageslimit und kein Zwang (Roblox-Zielgruppe).

### Wie viele Ränge? (Simulation)
Gleiche Zeit bis zum Höchstrang (97 h) und Rang 2 nach 3 Minuten, geometrische Kurve:

| Ränge | Faktor je Rang | Aufstiege in den ersten 10 h | in den ersten 50 h | längste Wartezeit auf den nächsten Rang |
|---|---|---|---|---|
| 5 | 12,05 | 3 | 3 | 89 h |
| 6 | 6,47 | 3 | 4 | 82 h |
| 8 | 3,47 | 5 | 6 | 69 h |
| **10** | **2,54** | **6** | **8** | **59 h** |
| 12 | 2,11 | 7 | 10 | 51 h |
| 15 | 1,78 | 10 | 12 | 43 h |

Mit 5 Rängen müsste die Kurve je Rang mehr als das Zwölffache fordern: nach den ersten Stunden gibt es 90 Stunden lang keinen Aufstieg mehr, das widerspricht dem Leitprinzip (sichtbarer Fortschritt) und der steilen Kurve. Ab 12 Rängen ist der Gewinn klein (Faktor 2,1 statt 2,5), dafür mehr Anzeige und Prüfaufwand. **10 Ränge** sind der Kompromiss: dezimal und lesbar, 6 Aufstiege in den ersten 10 Stunden (Kinder bekommen früh Rückmeldung), Faktor 2,5 je Rang. Die Fortschrittsleiste im Skillbaum füllt die langen Wartezeiten.

### Zahlenwachstum
Skillfaktor Rang 1 / 5 / 10, Beispiele (alle Zweig-Skills: `tools/balance/skill_progress_sim.py`):

| Skill | Rang 1 | Rang 5 | Rang 10 | Rang 10 gegen Rang 5 |
|---|---|---|---|---|
| Wuchtschlag | 1,80 | 2,60 | 3,10 | +19 % |
| Gezielter Schuss | 2,20 | 3,20 | 3,83 | +20 % |
| Funkenlanze | 1,60 | 2,40 | 2,90 | +21 % |
| Erdspalter | 2,50 | 3,70 | 4,45 | +20 % |

## Rang-Boni (D-0027)
Höhere Ränge schalten **besondere Boni** frei, nicht nur größere Zahlen. Jeder aktive Skill (147: 24 Zweig-Skills, 123 aktive Klassen-Skills) hat **drei Boni**: bei **Rang 5** (klein, Nützliches), **Rang 8** (besonderer Effekt) und **Rang 10** (Meisterschaft). Sinkt die Rang-Obergrenze (Klassenwechsel), gilt der gedeckelte Rang; Boni oberhalb dieses Rangs sind inaktiv, bis die Obergrenze wieder reicht. Ohne Affinität (Obergrenze 5) gibt es nur den ersten Bonus.

- **Format:** `data/balance/skillBonuses.json` (erzeugt von `tools/balance/gen_skill_bonuses.py`, nicht von Hand ändern). `bonusRanks = [5, 8, 10]`; `skills[skillId]` ist eine Liste mit drei Wirkungs-Ids (Eintrag i gilt bei Rang `bonusRanks[i]`); `effects[id].values[Rang]` enthält die Zahlen; `effects[id]` nennt außerdem Bedingungen (Art, Felder, Zweig), die der Erzeuger prüft. Jede Wirkung kommt je Skill höchstens einmal vor.
- **Zahlen stehen in den Daten, nicht im Code.** Der Server wertet nur die Wirkungs-Ids aus (Tabelle unten), Texte kommen über Lokalisierung (`skill.bonus.<effect>` mit den Parametern).
- Jede Wirkung darf nur wirken, wenn der Skill sie unterstützt (Art/Felder): `skill_progress_sim.py`/`check_balance_data.py` prüfen das, der Erzeuger lässt sonst keine Datei entstehen.
- **Balancing:** Rang-5-Boni entsprechen rund +5 % Nutzen, Rang-8-Boni rund +10 %, Rang-10-Boni rund +15 % (Größenordnung; Schätzung, im Playtest prüfen). Kontrolle bleibt durch Boss-/Elite-Regeln (`control`) begrenzt: Betäubung nie gegen Bosse, Elite halbe Dauer, höchstens alle 10 s je Ziel.
- **Zweig-Skills von Hand gewählt**, Klassen-Skills regelbasiert (Art und Felder des Skills, deterministisch). Der Spieler-Wunsch „besondere Boni“ wird so für alle Skills erfüllt; einzelne Klassen-Boni können später von Hand nachgeschärft werden (Ausnahmeliste im Erzeuger, Folgeticket).

### Wirkungen
| Wirkung (`effect`) | Bedeutung | Werte Rang 5 / 8 / 10 | Gilt für Art / Felder |
|---|---|---|---|
| `costFactor` | Kosten sinken | -10 % / -15 % / -20 % | all |
| `cooldownFactor` | Abklingzeit sinkt | -5 % / -10 % / -15 % | all |
| `distanceAdd` | Reichweite oder Strecke waechst (Studs) | 2 / 4 / 6 | all; Felder: rangeStuds, dashRangeStuds, teleportStuds, hopDistanceStuds, distanceStuds, dashStuds, maxRangeStuds, lineLengthStuds, lengthStuds |
| `radiusAdd` | Wirkradius waechst (Studs; bei Durchmesser doppelt) | 1.5 / 3 / 4.5 | all; Felder: radiusStuds, areaDiameterStuds |
| `durationFactor` | Dauer waechst | 10 % / 20 % / 30 % | all; Felder: durationSeconds, holdSeconds, stanceSeconds, lifetimeSeconds, slowSeconds, rootSeconds, poisonSeconds |
| `extraTargets` | Zusaetzliche Ziele, Geschosse, Wellen oder Begleiter | – / 1 / 2 | all; Felder: targetsByRank, projectiles, waves, maxActive |
| `slowOnHit` | Treffer verlangsamt | 15 %, 1.5 / 25 %, 2 / 35 %, 2.5 | strike, area, zone, trap, summon; nicht bei: slow, rootSeconds, slowSeconds |
| `stunOnHit` | Treffer betaeubt kurz (nicht Boss, Elite halbe Dauer, hoechstens alle 10 s je Ziel) | – / – / 0.8, 10 | strike, area; nicht bei: stunSeconds, rootSeconds |
| `armorBreak` | Treffer reisst Ruestung auf | – / 8 %, 4 / 12 %, 5 | strike, area, summon; nicht bei: armorBreak |
| `critAdd` | Kritische Trefferchance dieses Skills | 5 % / 10 % / 15 % | strike, area |
| `bonusVsLowHp` | Mehr Schaden gegen Ziele mit wenig LP | – / 30 %, 15 % / 30 %, 30 % | strike, area; nicht bei: bonusVsLowHp |
| `dotAdd` | Treffer laesst Ziel nachbluten oder brennen | – / 3, 10 %, 3 / 4, 15 %, 4 | strike; nicht bei: dotTicks, poisonTicks |
| `resourceRefund` | Erstattet Anteil der Kosten bei Wirkung | 10 % / 20 % / 30 % | all |
| `lifeSteal` | Heilt Anteil des verursachten Schadens | – / 4 % / 8 % | strike, area |
| `selfShield` | Schild fuer den Anwender (Anteil der max. LP) | 3 %, 4 / 5 %, 4 / 8 %, 5 | all |
| `moveSpeedOnUse` | Anwender wird kurz schneller | 10 %, 2 / 15 %, 3 / 20 %, 3 | all |
| `damageReductionOnUse` | Anwender erleidet kurz weniger Schaden | – / 10 %, 3 / 15 %, 4 | all |
| `alliesShare` | Wirkt zu einem Anteil auch auf Verbuendete im Umkreis 10 Studs | 25 %, 10 / 50 %, 10 / 75 %, 10 | heal, shield, buff, cleanse |
| `knockbackAdd` | Stoesst zurueck (Studs; Elite halb, Boss nie) | 1.5 / 3 / 4 | strike, area; nicht bei: knockbackStuds |
| `chargeFactor` | Aufladezeit sinkt | -10 % / -20 % / -30 % | all; Felder: chargeSeconds, castSeconds |
| `selfCleanse` | Befreit den Anwender bei Einsatz von Verlangsamung (Rang 10: auch Festhalten) | – / slow / slow/root | all |
| `echo` | Nachhall: zweiter Treffer nach kurzer Zeit | – / – / 35 %, 1 | strike, area; Felder: factor, baseFactor |
| `cooldownResetChance` | Chance, dass die Abklingzeit sofort endet | – / 10 % / 20 % | all |
| `rageOnHit` | Zusaetzliche Wut bei Treffer | 2 / 3 / 5 | strike, area |

### Boni der Zweig-Skills
| Skill | Rang 5 | Rang 8 | Rang 10 |
|---|---|---|---|
| Wuchtschlag | Krit-Chance (5 %) | Rüstung aufreißen (8 %, 4) | Nachhall (35 %, 1) |
| Fußtritt | Kosten (-10 %) | Verlangsamung (25 %, 2) | Betäubung (s) (0.8, 10) |
| Wirbelhieb | Radius (Studs) (1.5) | Rückstoß (Studs) (3) | Kosten-Erstattung (30 %) |
| Sturmlauf | Reichweite/Strecke (Studs) (2) | weniger Schaden (10 %, 3) | Abklingzeit-Reset (20 %) |
| Kampfschrei | Dauer (10 %) | Radius (Studs) (3) | Eigenschild (max. LP) (8 %, 5) |
| Konterhaltung | Dauer (10 %) | Befreiung (slow) | Abklingzeit (-15 %) |
| Erdspalter | Reichweite/Strecke (Studs) (2) | Rüstung aufreißen (8 %, 4) | Betäubung (s) (0.8, 10) |
| Klingenfuror | Dauer (10 %) | weniger Schaden (10 %, 3) | Abklingzeit (-15 %) |
| Gezielter Schuss | Aufladezeit (-10 %) | Krit-Chance (10 %) | Bonus gegen LP unter 30 % (30 %, 30 %) |
| Rückzugsschuss | Reichweite/Strecke (Studs) (2) | Verlangsamung (25 %, 2) | Abklingzeit-Reset (20 %) |
| Fächerschuss | Kosten (-10 %) | Zusatzziele/-geschosse (1) | Rüstung aufreißen (12 %, 5) |
| Fangnetz | Dauer (10 %) | Reichweite/Strecke (Studs) (4) | Abklingzeit (-15 %) |
| Giftpfeil | Reichweite/Strecke (Studs) (2) | Dauer (20 %) | Bonus gegen LP unter 30 % (30 %, 30 %) |
| Markieren | Dauer (10 %) | Reichweite/Strecke (Studs) (4) | Kosten-Erstattung (30 %) |
| Pfeilhagel | Radius (Studs) (1.5) | Verlangsamung (25 %, 2) | Zusatzziele/-geschosse (2) |
| Durchschlagsschuss | Reichweite/Strecke (Studs) (2) | Rüstung aufreißen (8 %, 4) | Nachhall (35 %, 1) |
| Funkenlanze | Reichweite/Strecke (Studs) (2) | Krit-Chance (10 %) | Nachhall (35 %, 1) |
| Heilende Hand | Kosten (-10 %) | Eigenschild (max. LP) (5 %, 4) | Anteil für Verbündete (75 %, 10) |
| Frostfessel | Dauer (10 %) | Rüstung aufreißen (8 %, 4) | Betäubung (s) (0.8, 10) |
| Arkaner Schild | Dauer (10 %) | Anteil für Verbündete (50 %, 10) | Abklingzeit (-15 %) |
| Kettenblitz | Reichweite/Strecke (Studs) (2) | Zusatzziele/-geschosse (1) | Abklingzeit-Reset (20 %) |
| Phasenschritt | Reichweite/Strecke (Studs) (2) | Eigenschild (max. LP) (5 %, 4) | Abklingzeit-Reset (20 %) |
| Flammensäule | Radius (Studs) (1.5) | Verlangsamung (25 %, 2) | Dauer (30 %) |
| Segenskreis | Radius (Studs) (1.5) | Dauer (20 %) | Kosten-Erstattung (30 %) |

Beispiele für Klassen-Skills (erzeugt): Herausfordern: Eigenschild · Befreiung · Kosten-Erstattung; Schildwall: Tempo · Dauer · Eigenschild; Henkersschlag: Wut bei Treffer · Rüstung aufreißen · Lebensraub; Lichtsegen: Reichweite · Anteil für Verbündete · Abklingzeit-Reset.

## Ressourcen

### Wut (Nahkampf)
Wut ist eine Kampfressource: sie entsteht nur durch Treffen und Getroffenwerden und verfällt außerhalb des Kampfes.

| Eigenschaft | Wert (`skillCast.json` → `resources.rage`) |
|---|---|
| Höchstwert | 100 (fest, kein Attribut) |
| Start (Login, Wiedereinstieg, Respawn) | 0 |
| Aufbau: Basisangriff trifft | +4 |
| Aufbau: Skill trifft | +2 je Einsatz (nicht je Ziel) |
| Aufbau: Spieler wird getroffen | `3 + 40 × (Schaden / max. LP)`, höchstens +12 je Treffer. Zählt vor Abzug eines Schildes |
| Zählt nur | direkte Treffer (`directHitsOnly`): kein Gift, keine Diener, keine Fallen, keine Zonen-Ticks (weder beim Treffen noch beim Getroffenwerden) |
| Abbau im Kampf | keiner |
| Abbau außerhalb des Kampfes | −6 je Sekunde (100 → 0 in rund 17 s). „Außerhalb“ = kein `combatTriggers`-Ereignis in den letzten `combatSeconds` (5 s) |
| Verbrauch | Kosten der Nahkampf-Skills (`cost`, unverändert: 10 bis 50, Klassen-Skills bis 70) |
| Gewinn bei Treffern von Klassen-Skills (indirekt) | keiner |

Prüfung (Simulation, Stufe 10, Rang 3, 120 s Dauerkampf gegen einen Gegner):

| Modell | Schaden je Sekunde | Skills je Minute | Zeit, in der ein bereiter Skill an Wut scheiterte | Wut-Zuwachs je Sekunde |
|---|---|---|---|---|
| alt: Ausdauer 115, 15/s | 1,66 | 33 | 0 % | – |
| neu: Wut | 1,60 (−4 %) | 27 | 13 % | 7,2 |

Kaltstart (Wut 0): Fußtritt nach 3 Basisangriff-Treffern (2,1 s), Wuchtschlag nach 4 (2,8 s), Wirbelhieb nach 7 (4,9 s), Erdspalter nach 10 (7,1 s), Klingenfuror nach 13 (9,2 s). Getroffenwerden verkürzt das. Ziel: Wut zwingt zur Wahl (Wuchtschlag zuerst, Wirbelhieb wenn es sich lohnt), blockiert aber nie länger als wenige Sekunden. Basisangriffe und Skills ergänzen sich: Wut lädt die Skills, die Skills sind stärker als der Basisangriff.

Vorteil gegenüber Ausdauer: Nahkämpfer, die nicht mitten im Gegner stehen, kommen nicht an ihre Skills (gewollt, „Mittendrin“); Wut verfällt nach dem Kampf, es lohnt sich also nicht zu horten.

### Energie (Fernkampf)
| Eigenschaft | Wert (`skillCast.json` → `resources.energy`) |
|---|---|
| Höchstwert | `100 + 1 × KON + 0,5 × GES` (die bisherige Ausdauerformel, `stats.json` → `derived.stamina`) |
| Start (Login, Respawn) | voll |
| Regeneration | **20 je Sekunde** (bisher Ausdauer 15) nach **0,5 s** ohne Verbrauch (bisher 1 s), im Kampf wie außerhalb gleich schnell |
| Verbrauch | Kosten der Fernkampf-Skills (`cost`, unverändert: 15 bis 45, Klassen-Skills bis 80) |
| Aufbau durch Treffen | keiner |

Prüfung (Simulation, Stufe 10, Rang 3): Der Fernkämpfer mit Gezieltem Schuss, Fächerschuss, Rückzugsschuss, Giftpfeil verbraucht im Dauerbetrieb rund 10 Energie je Sekunde bei einer Regeneration von 20: nie blockiert (0 %), Schaden je Sekunde 1,52 wie vorher. Energie begrenzt damit **Salven** (alle Skills hintereinander ≈ 80 Energie), nicht den Dauerbetrieb: Fernkampf bleibt flüssig, der Spieler muss eher Abstand und Abklingzeit lesen.

### Mana (Magie)
Unverändert: `30 + 5 × INT + 3 × WEI + 2 × L`, Regeneration 1 % + 0,1 × WEI je Sekunde, im Kampf halbiert (`stats.md`). Kosten = Grundkosten × (1 + L/10), aufgerundet.

### Gemeinsames
- Wer Skills aus mehreren Zweigen im Slot hat, nutzt mehrere Ressourcen. Die Skill-Leiste zeigt nur Balken für Ressourcen, die ein Skill im Slot braucht (Wut, Energie, Mana); mindestens ein Balken ist immer sichtbar.
- Ressourcen stehen nicht im Profil. Wut 0, Energie und Mana voll beim Einstieg und nach Respawn.
- „Im Kampf“ gilt für alle Ressourcen gleich: `combatTriggers` (`damageDealt`, `damageTaken`, `skillUsed`), `combatSeconds` = 5.
- Zusatzfelder in `classSkills.json` (`extra.staminaRegenBonus`, `extra.staminaRestoreFraction`, Gegenstandsbonus `staminaRegenBonus`, Ausdauertrank): siehe Annahme 9 unten.
- Der Klassen-Skill „Wutstau“ (Berserker, Passiv, zählt erlittene Treffer) hat mit der Ressource Wut nichts zu tun. Der Name bleibt (D-0027).

## Nahkampf (Wut, Attribut STÄ; Faustkämpfer GES)

Kosten = Wut. Die Werte sind unverändert (Zeile „Kosten“).

| Tier | Skill | Wirkung | Grundfaktor / Zuwachs | Kosten (Wut) | Abklingzeit |
|---|---|---|---|---|---|
| 1 | Wuchtschlag | Starker Einzelhieb | 1,8 / +0,2 | 15 | 4 s |
| 1 | Fußtritt | Stößt 4 Studs zurück, unterbricht Zauber | 0,6 / +0,1 | 10 | 8 s |
| 2 | Wirbelhieb | Kreis 8 Studs um sich | 1,2 / +0,15 je Ziel | 25 | 8 s |
| 2 | Sturmlauf | Sprint bis 16 Studs zum Ziel, Treffer am Ende | 1,0 / +0,15 | 20 | 12 s |
| 3 | Kampfschrei | Gruppe im Umkreis 20 Studs: +10 % Schaden (+2,5 % je Rang), 10 s | – | 30 | 30 s |
| 3 | Konterhaltung | 1,5 s Haltung; Treffer in dieser Zeit: 0 Schaden und Konter | 2,0 / +0,25 | 15 | 10 s |
| 4 | Erdspalter | Linie 16 Studs, verlangsamt 40 % für 2 s | 2,5 / +0,3 | 40 | 15 s |
| 4 | Klingenfuror | 4 s Angriffstempo +40 % (+5 % je Rang) | – | 50 | 45 s |

## Fernkampf (Energie, Attribut GES)

| Tier | Skill | Wirkung | Grundfaktor / Zuwachs | Kosten (Energie) | Abklingzeit |
|---|---|---|---|---|---|
| 1 | Gezielter Schuss | 0,8 s aufladen, Reichweite 60 Studs | 2,2 / +0,25 | 15 | 5 s |
| 1 | Rückzugsschuss | Satz 10 Studs zurück + Schuss | 1,0 / +0,1 | 20 | 10 s |
| 2 | Fächerschuss | 5 Geschosse im 40°-Kegel | 0,6 / +0,08 je Geschoss | 25 | 8 s |
| 2 | Fangnetz | Hält Ziel 2 s fest (+0,25 s je Rang) | – | 20 | 14 s |
| 3 | Giftpfeil | Treffer + Gift 5 × je 0,3 (+0,05 je Rang) über 5 s | 0,8 / +0,1 | 20 | 9 s |
| 3 | Markieren | Ziel erleidet 10 s lang +8 % Schaden von allen (+2 % je Rang) | – | 15 | 20 s |
| 4 | Pfeilhagel | Fläche Ø 12 Studs, bis 50 Studs entfernt, 6 Wellen in 3 s | 0,5 / +0,07 je Welle | 45 | 20 s |
| 4 | Durchschlagsschuss | Linie 80 Studs, durchdringt alle Ziele | 3,0 / +0,35 | 40 | 18 s |

## Magie (Mana, Attribut INT; Heilung WEI)

| Tier | Skill | Wirkung | Grundfaktor / Zuwachs | Grundkosten | Abklingzeit |
|---|---|---|---|---|---|
| 1 | Funkenlanze | Geschoss 50 Studs | 1,6 / +0,2 | 6 | 1,5 s |
| 1 | Heilende Hand | Heilt Verbündeten oder sich selbst | 2,0 / +0,3 (Heilung) | 10 | 6 s |
| 2 | Frostfessel | Treffer + 50 % Verlangsamung für 3 s | 0,8 / +0,1 | 8 | 10 s |
| 2 | Arkaner Schild | Schild für 6 s, fängt 15 % der max. LP ab (+3 % je Rang) | – | 12 | 20 s |
| 3 | Kettenblitz | Springt auf 3 Ziele (Rang 3: 4, Rang 5: 5), −20 % je Sprung | 1,2 / +0,15 | 14 | 9 s |
| 3 | Phasenschritt | Versetzt 15 Studs in Blickrichtung (Server prüft Zielpunkt) | – | 10 | 12 s (−1 s je Rang) |
| 4 | Flammensäule | Fläche Ø 8 Studs, 4 s, Treffer alle 0,5 s | 0,6 / +0,08 je Treffer | 20 | 18 s |
| 4 | Segenskreis | Gruppenheilung über 6 s im Umkreis 15 Studs | 3,0 / +0,4 gesamt | 25 | 30 s |

Prüfung Mana: Magier Stufe 50 (627 Mana, `stats.md`) – Funkenlanze kostet 6 × 6 = 36 Mana → 17 Würfe aus vollem Mana; Regeneration ≈ 10/s (außerhalb des Kampfes) → im Kampf (halbiert) alle 7 s eine Funkenlanze aus Regeneration. Ziel: Ressource zwingt zu Entscheidungen, aber nie zu langem Warten.

## Fremd-Skills (Weitergabe)
- Ein Klassen-Skill (`class-skills.md`) einer Klasse, die man nicht besitzt, kann per **Skillbuch** (Schreiber, verfasst von jemandem, der die Besitzerklasse des Skills auf Rang 10 hat; Zutaten und Preise: `scribe.md`) oder **Training** gelernt werden. Höchstens 2 Fremd-Skills gleichzeitig.
- Start-Aneignung = Buchqualität (20/35/50/65/80 %) × Seltenheitsfaktor der Herkunftsklasse (1,0 / 0,85 / 0,7; episch nur Training mit 5 % je Sitzung), wie in `classes.md`.
- Rest durch Anwenden: Bedarf 200 Anwendungspunkte, **1 je gültigem Einsatz** (Definition wie „Gültiger Einsatz“ oben, mit Gegenwehr-Gegner und Kampfpflicht; ohne Gewicht und ohne Gegner-Budget).
- Wirkung während der Aneignung: `50 % + 50 % × Aneignung`. Skills legendärer Klassen sind nicht übertragbar.
- Fremd-Skills kosten keine GP; nach abgeschlossener Aneignung steigen sie im Rang wie Klassen-Skills (Obergrenze 5). Während der Aneignung gibt es keine Rang-XP.

## Steuerung (max. 6 aktive Slots)

| Aktion | Touch | Maus/Tastatur | Gamepad |
|---|---|---|---|
| Laufen / Kamera | Roblox-Joystick / Wischen | WASD / Maus | linker / rechter Stick |
| Basisangriff | großer Knopf rechts unten | Linksklick | RT |
| Skill 1–3 | Knöpfe im Bogen um den Angriffsknopf (innen) | 1, 2, 3 | X, Y, RB |
| Skill 4–6 | Knöpfe im Bogen (außen) | 4, 5, 6 | LB halten + X, Y, RB |
| Ausweichen | Knopf neben Springen | Q | B |
| Ziel fixieren | Gegner antippen | Rechtsklick halten | LT halten |
| Schnellgegenstand (Trank) | kleiner Knopf oben | F | Steuerkreuz unten |
| Interagieren | ProximityPrompt antippen | E | Steuerkreuz oben (ProximityPrompt auf DPadUp gelegt, da X belegt) |

- Zielen: PC zielt mit Maus; Touch und Gamepad nutzen eine Zielhilfe (nächster Gegner im 60°-Kegel vor der Figur, Reichweite des Skills).
- Flächen-Skills: Touch – Knopf ziehen zum Platzieren, loslassen zum Auslösen; Gamepad – Taste halten, mit linkem Stick zielen, loslassen; PC – Mauszeiger.
- Alle Tasten in den Einstellungen änderbar. Abklingzeit als Kreis auf dem Knopf + Sekundenzahl.
- Skillbaum/Gedächtnis: Fenster mit Gamepad (Steuerkreuz + A/B) und Touch bedienbar; ESC/B schließt (T-0038).

## Zustände (je Skill und Spieler)
`gesperrt` (Tier nicht erreicht) → `verfügbar` (nicht gelernt, GP reichen oder nicht) → `gelernt (Rang 1–10, gedeckelt durch Affinität; Rang-XP-Fortschritt; Boni ab Rang 5, 8, 10)` → im Kampf: `bereit` / `abklingend` / `nicht genug Ressource`. `vergessen` = wie `verfügbar`, mit gespeichertem Rang. Fremd-Skill zusätzlich `in Aneignung (x %)`.

## Server / Client
- Client: sagt nur „Skill in Slot n auf Ziel/Position“ (`UseSkill(slot, targetId?, position?)`), spielt Animation sofort (gefühlte Reaktion), zeigt Treffer erst nach Server-Bestätigung als Zahl. Zeigt Wut/Energie/Mana aus Attributen des Spielers (Server schreibt sie), Rang-Fortschritt aus der Ansicht des Servers.
- Server prüft: Skill gelernt und im Slot, Abklingzeit und globale Abklingzeit nach Serverzeit, Ressource, Reichweite (Toleranz +4 Studs für Latenz), Sichtlinie (Raycast), Rate (max. 10 Anfragen/s), lebendig und nicht betäubt. Server berechnet Schaden, Heilung und Effekte, **Wut-Zuwachs und -Abbau, Rang-XP, Rang-Aufstieg, GP-Abbuchung, Vergessen und Zurücksetzen**. Anfragen „Skill lernen“, „vergessen“, „zurücksetzen“ prüft er auf Tier, GP, Gold, Rate.
- Phasenschritt / Sturmlauf: Server bestimmt den Zielpunkt (keine Wände durchqueren), Client übernimmt die Position.

## Randfälle
- Klassenwechsel senkt die Rang-Obergrenze: Skill wirkt mit gedeckeltem Rang, GP und Rang-XP bleiben erhalten.
- Spieler verlässt das Spiel während Flächen-Skill: Effekt endet sofort.
- Ziel stirbt während Aufladen (Gezielter Schuss): Skill bricht ab, keine Kosten, Abklingzeit nicht gestartet, kein Rang-XP.
- Hohe Latenz: Abklingzeit zählt der Server; Client zeigt Vorhersage und korrigiert.
- Wut-Anzeige: Wut sinkt außerhalb des Kampfes sichtbar; Spieler, die zwischen zwei Kämpfen kurz laufen (< 5 s), verlieren keine Wut.
- Wut 100 voll: Überlauf geht verloren.
- Wut und Spieler wird nur durch DoT/Gift getroffen: kein Zuwachs.
- Skill vergessen, während er im Slot liegt: Slot wird leer, Rang-XP bleiben.
- Rang-Aufstieg mitten im Kampf: ab dem nächsten Einsatz gilt der neue Rang (kein Rückwirken auf laufende Effekte).
- Zwei Skills im selben Moment gewinnen den Rang: beide Aufstiege werden gemeldet, Reihenfolge Serverzeit.
- Spieler stirbt vor der Gutschrift eines Support-Einsatzes: verfällt.
- Profil-Daten mit Rang höher als Rang-XP (z. B. nach Migration): `Rang-XP` wird auf `xpToRank[Rang]` angehoben, nie umgekehrt gesenkt.
- Gold reicht für Vergessen nicht: Aktion lehnt der Server mit eigenem Code ab, nichts ändert sich.

## Feedback
- Je Zweig eine Farbe **und** Form (Nahkampf eckig, Fernkampf Pfeilspitze, Magie rund) für Knöpfe, Schadenszahlen und **Ressourcenbalken**: Wut eckig und warm (rot-orange), Energie Pfeilspitze (gelb-grün), Mana rund (blau). Nicht nur Farbe (Farbsehschwäche).
- Nicht genug Ressource: Knopf grau + kurzer Ton; Meldung nennt die Ressource („Nicht genug Wut“); Kontrolle verhindert: „Immun“-Text über dem Ziel.
- Rang-Aufstieg: kurzer Hinweis über der Skill-Leiste + Ton („Rang 3“); bei Rang 5, 8, 10 zusätzlich der neue Bonus als Text und ein besonderer Ton. Im Skillbaum Fortschrittsbalken je Skill (XP bis zum nächsten Rang) und die drei Boni mit Sperre/Freigabe sichtbar. Die langen Wartezeiten zwischen hohen Rängen (bis rund 60 Stunden) brauchen einen sichtbaren Fortschritt.
- Skillbaum zeigt: belegte/freie GP, Kosten des Freischaltens, Vergessen-Knopf mit Goldpreis, Rang (Sterne) und Fortschritt; gesperrte Tiers mit Grund (Stufe/GP).

## Migration (Profil v6 → v7)
Details und Pseudocode: `production/handoffs/T-0040.md`. Kurz:
- Alle bisher gelernten Zweig-Skills (`ranks[id] ≥ 1`) bleiben gelernt (`known[id] = true`) **mit ihrem Rang** (1 bis 5, Zahlenwerte unverändert); `rankXp[id] = xpToRank[Rang]`. Wer bisher Rang 5 hatte, steht jetzt bei Rang 5 von 10 und hat den ersten Bonus.
- Klassen-Skills hatten bisher keinen gespeicherten Rang: Ohne Eintrag gilt Rang 1 und Rang-XP 0, es ist keine Migration nötig.
- Wer mit den alten Regeln mehr Skills hat, als die neuen GP-Kosten erlauben (T2 kostet 4 statt 1), bekommt den Fehlbetrag als `memoryBonus`; niemand verliert Skills oder Ränge.
- Ungenutzte Skillpunkte bleiben als freie GP.

## Später (nicht Teil dieses Tickets)
- **T-0043:** Besondere Skill-Effekte abhängig von Statpunkten und Stufe. Platz dafür: `skillBonuses.json` bekommt später Bedingungen (`requires`: Statpunkte im Zweig-Attribut, Stufe) je Wirkung; die Rang-Boni (D-0027) sind davon unabhängig und bleiben.
- Handnachschärfung einzelner Klassen-Boni (Folgeticket).

## Annahmen (T-0040, vom Menschen zu bestätigen oder im Playtest zu prüfen)
| # | Annahme | Warum |
|---|---|---|
| 1 | GP-Kosten T1/T2/T3/T4 = 1/4/9/14, ein Zweig = 56 GP | wie bisher zwei Zweige voll bei 119, drei nicht; Anfänger kaufen den ersten Skill ab Stufe 2 |
| 2 | Tier-Voraussetzung per GP im Zweig 0/1/5/14 (ein Skill je niedrigerem Tier) | ersetzt die alten Punkte 0/5/12/20, die Rangpunkte meinten |
| 3 | Rang bleibt beim Vergessen erhalten; Vergessen kostet 2 × Stufe Gold, bis Stufe 10 frei | Experimentieren erlaubt, kleine Goldsenke |
| 4 | Rang-XP je Einsatz hängt von der Abklingzeit ab; alle Skills steigen gleich schnell (rund 215 XP/h) | kurze Abklingzeiten sollen nicht bevorzugt werden |
| 5 | 10 Ränge; Rang-XP kumuliert 12/40/110/300/750/1800/4200/9500/21000 (Rang 2 nach 3 min, Rang 5 nach 1,4 h, Rang 10 nach 97 h Dauereinsatz); Faktor je Rang rund 2,5 | D-0027: erste Ränge in Minuten, Meisterschaft nach anhaltender Übung; Begründung der Rangzahl: Tabelle „Wie viele Ränge?“ |
| 6 | Gegnerfaktor voll ab Δ ≥ −2, null bei Δ ≤ −8; Elite 1,5, Boss 2,0; Gegner-Budget 24/60/180 (Gewicht bis 20 je Einsatz, daher größer als zuvor) | verhindert Farmen schwacher Gegner und unerreichbarer Ziele |
| 7 | Wut: Max 100, +4 Basisangriff, +2 Skill, 3 + 40 × Schadensanteil (max 12) bei Treffer, −6/s außerhalb des Kampfes, Start 0 | Simulation: −4 % Schaden zu alter Ausdauer, 13 % Wartezeit auf Wut |
| 8 | Energie: Max und Formel wie Ausdauer, Regeneration 20/s nach 0,5 s, auch im Kampf | „schnelle Regeneration“, Simulation: nie blockiert |
| 9 | `staminaRegenBonus` (Gegenstände, Klassen-Skills) wirkt auf Energie-Regeneration, bei Nahkampf auf Wut-Zuwachs; `staminaRestoreFraction` füllt Energie (und Wut um Anteil × 100); Ausdauertrank füllt Energie, nie Wut | Felder werden heute vom Code ignoriert; keine Umbenennung nötig |
| 10 | Aktive Klassen-Skills steigen wie Zweig-Skills im Rang (Obergrenze 10 Hauptklasse, 5 Nebenklasse und Fremd-Skill), kosten aber keine GP; Hauptwert × (1 + 0,04 × (n − 1)) | D-0027 ersetzt „keine Ränge“; Zuwachs klein, den Rest tragen die Rang-Boni |
| 11 | Kampfdefinition für alle Ressourcen gleich (`combatTriggers`, 5 s) | eine Regel |
| 12 | Migration: bisherige Ränge bleiben, Fehlbetrag als `memoryBonus` | niemand verliert etwas |
| 13 | Passive Klassen-Skills haben keine Ränge (kein Einsatz) | D-0027 nennt Einsatz als Rangquelle; Passive lösen aus, werden aber nicht „eingesetzt“ (Frage 4) |
| 14 | 3 Boni je aktivem Skill bei Rang 5/8/10 aus 24 Wirkungen; Zweig-Skills von Hand, Klassen-Skills regelbasiert erzeugt; Größenordnung +5 %/+10 %/+15 % Nutzen | eigene Ideen, datengetrieben; Handnachschärfung später |
| 15 | Zahlenwachstum ab Rang 5 mit halber Schrittweite (Rang 10 ≈ +20 % gegen Rang 5); Abklingzeit nie unter 50 % | Rang 1 bis 5 bleiben die bisherigen Zahlen; Meisterschaft kommt vor allem über Boni |
| 16 | Zweig-Skill ohne Affinität: Rang-Obergrenze 5 (bisher 3 von 5), nur erster Bonus | gleiche Hälfte des Höchstrangs; Nebenzweige bleiben brauchbar |

## Akzeptanzkriterien
- [ ] 3 Zweige mit je 8 Skills in 4 Tiers, alle Werte in `data/balance/skills.json`; Nahkampf kostet Wut, Fernkampf Energie, Magie Mana (Server lehnt Einsatz bei fehlender Ressource ab, Meldung nennt die Ressource)
- [ ] Alle Skills mit Touch, Maus/Tastatur und Gamepad auslösbar; nie mehr als 6 aktive Slots
- [ ] Server lehnt Skill-Anfragen bei Abklingzeit, fehlender Ressource, zu großer Reichweite oder fehlender Sichtlinie ab (Test mit manipulierter Anfrage)
- [ ] Mit 124 GP (Mensch, Stufe 100) sind höchstens zwei Zweige voll lernbar; Freischalten bucht die Kosten nach Tier, Vergessen gibt sie zurück
- [ ] Rang steigt nur durch gültige Einsätze: Einsatz auf Gegner im Zustand `return`, auf Übungsziel ohne Angriff und auf Gegner mit Stufe ≤ Spielerstufe − 8 gibt 0 Rang-XP; Einsatz gegen gleichstufigen Gegner gibt `Gewicht × 1,0`
- [ ] Gegner-Budget: Nach 24 Rang-XP gegen einen normalen Gegner gibt dieser nichts mehr
- [ ] Rang durch Nutzung gilt für Zweig- und aktive Klassen-Skills; Rang 2 bei 12, Rang 5 bei 300, Rang 10 bei 21000 Rang-XP; Rang-Obergrenzen 10/5 (Zweig mit/ohne Affinität; Klassen-Skill Hauptklasse/Nebenklasse und Fremd-Skill)
- [ ] Rang-Boni: Bonus 1/2/3 wird bei Rang 5/8/10 wirksam und bei sinkender Obergrenze inaktiv; jede Wirkung aus `skillBonuses.json` ist für den Skill zulässig (Prüfskript)
- [ ] Zahlen: Rang 1 bis 5 liefern die bisherigen Werte, Rang 10 rund 20 % mehr als Rang 5 (Studio-Test der reinen Funktion)
- [ ] Wut: Basisangriff-Treffer +4, Getroffenwerden nach Formel, −6 je Sekunde nach 5 s ohne Kampf, 100 Obergrenze (Studio-Test der reinen Funktion)
- [ ] Migration Profil v6 → v7: kein Skill, kein Rang geht verloren; getestet mit einem Profil mit T4-Skill auf Rang 1 und 20 Punkten; Klassen-Skills ohne Eintrag gelten als Rang 1
- [ ] `tools/balance/check_balance_data.py` und `skill_progress_sim.py` grün

## Bestätigte Annahmen (T-0023, zu D-0017 und T-0019)
Geprüft gegen Formeln und Simulation (`tools/balance/forest_balance.py`, Stufe-10-Charaktere mit 3 bis 4 Skills: Krieger rund 2,4 Faktoren je Sekunde im Dauerbetrieb, Magier rund 2,6 in den ersten 40 s und danach rund 2,1, weil das Mana (im Kampf halbe Regeneration) für Dauerfeuer nicht reicht und er teilweise auf den Basisangriff zurückfällt). Die Aussagen zur Ausdauer galten vor D-0026 (Nahkampf und Fernkampf nutzen jetzt Wut und Energie, siehe oben). Werte: `data/balance/skillCast.json`.

| Annahme | Ergebnis | Anmerkung |
|---|---|---|
| Affinität der Startklasse (Rang-Obergrenze 5 sonst 3), bis das Klassen-System sie liefert | **bestätigt, vorläufig** | T-0028 ersetzt sie durch Haupt- und Nebenklasse |
| Skillpunkte aus Stufe, Aufgabenpunkten (höchstens 10) und Rassenbonus, nicht gespeichert | **bestätigt** | gilt jetzt für Gedächtnispunkte |
| Reichweiten ohne Vorgabe: 8 (Nahkampf-Einzelziel), 40 (Rückzugsschuss, Fächerschuss, Fangnetz, Frostfessel, Kettenblitz, Flammensäule), 50 (Giftpfeil, Markieren) | **bestätigt** | Reihenfolge bleibt stimmig: Basisangriff 36 < Skills 40 bis 50 < Gezielter Schuss 60 < Durchschlagsschuss 80 |
| Linienbreite 4 Studs, Kettensprung höchstens 20 Studs, Gift trifft immer und kritisch nie, Fächerschuss trifft das nächste Ziel je Bahn | **bestätigt** | Kettensprung 20 deckt ein Rudel im Radius der Gruppenaggro (12 bis 20) |
| Mana-Kosten aufgerundet | **bestätigt** | Stufe 1: Funkenlanze 7 statt 6,6 |
| Abklingzeit-Toleranz 0,1 s; globale Abklingzeit 0,5 s gilt nur für Skills, nicht für den Basisangriff | **bestätigt** | |
| Heilende Hand nur auf die eigene Figur | **bestätigt für den Prototyp** | Verbündeten-Zielwahl mit dem Gruppen-System nachrüsten |
| Kampfschrei und Segenskreis wirken auf alle Spieler im Umkreis | **bestätigt für den Prototyp** | Gruppen-System schränkt später auf die Gruppe ein |
| Konterhaltung kontert jeden Treffer in 1,5 s | **bestätigt** | Wortlaut der Tabelle; gegen Bosse erlaubt, weil der Zeitpunkt vorhersehbar ist (Vorwarnung 1,0 s) |
| Fußtritt „unterbricht Zauber“ | **ergänzt** | Wald-Gegner mit `castSeconds` sind unterbrechbar (`combat.md`); Elite und Bosse nicht |
| Mana-Regeneration „im Kampf“ erst 5 s nach dem letzten Skill-Einsatz | **korrigiert** | „Im Kampf“ ist, wer in den letzten 5 s Schaden verursacht, erlitten oder einen Skill eingesetzt hat (`combatTriggers`). Sonst hätte ein Magier mit dem Basisangriff volle Regeneration mitten im Kampf |
| Ressourcen nach Respawn voll, Abklingzeiten nicht im Profil | **geändert (D-0026)** | Mana und Energie voll, Wut 0 |
| Zurücksetzen: erstes Mal frei, danach 50 × Stufe Gold, nur mit Bestätigung | **bestätigt** | gilt für „alle vergessen“ |

## Offene Fragen an den Menschen
1. Reichen 6 aktive Slots, oder soll es (ab höherer Stufe) eine zweite, umschaltbare Leiste geben?
2. Zielhilfe auf Handy und Gamepad: sanft (Vorschlag) oder fest auf ein Ziel einrastend?
3. Soll Ausweichen kurz unverwundbar machen (actionlastiger) oder nur Abstand schaffen?
4. Sollen passive Klassen-Skills (9, z. B. Wutstau, Schlagserie) Ränge bekommen, etwa durch Auslösungen? Vorschlag: nein, solange sie keinen Einsatz haben (Annahme 13).
5. Sollen Rang-Boni einzelner Klassen-Skills später von Hand statt regelbasiert festgelegt werden (Spielgefühl, Folgeticket)?

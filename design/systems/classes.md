# System: Klassen, Seltenheit, Kombination und Weitergabe

> Ticket T-0005, angepasst in T-0008 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001, D-0007 (klassische Archetypen, eigene Namen und Zahlen), D-0008 (Kombination verbraucht Eingänge, Legendär weltweit einmalig), D-0009 (eine legendäre Klasse je Spieler, Frist 30 Tage)
> Werte: `data/balance/classes.json` (T-0009, T-0011), Skill-Zahlen in `data/balance/classSkills.json` (Spec `class-skills.md`), Formeln für LP-Faktor in `stats.json`. Machbarkeit Datenmodell: T-0007 (`design/tech/feasibility.md`)

## Ziel / Spielgefühl
- Start einfach: eine von 10 bekannten Grundklassen wählen und losspielen.
- Langfristig: eine **Klassensammlung** aufbauen, Klassen meistern und zu neuen, selteneren Klassen verschmelzen. „Was entsteht, wenn ich X und Y kombiniere?“ ist die Neugier-Schleife.
- Seltenheit bedeutet etwas: Episch ist ein großes Ziel (über 100 Spielstunden), Legendär ist ein Denkmal: jede legendäre Klasse gibt es weltweit nur einmal.
- Spielen mit anderen lohnt sich: Meister können Klassen per Buch oder Training weitergeben.

Pillar-Bezug (vorläufig, GDD fehlt noch): Eigener Weg (Build-Vielfalt), Gemeinsam (Weitergabe, Gruppenprüfungen).

## Grundbegriffe

| Begriff | Bedeutung |
|---|---|
| Klassensammlung | Alle gelernten Klassen eines Charakters (unbegrenzt) |
| Hauptklasse | Aktive Klasse: alle Klassen-Skills, Attributbonus, LP-Faktor |
| Nebenklasse | Zweite aktive Klasse: Passivwirkungen zu 50 % (Halbelf 60 %), bis zu 2 ihrer Klassen-Skills in Slots |
| Klassenrang | 1–10 je Klasse; Rang 10 = **Meisterschaft** |
| Klassenpunkte (KP) | Fortschritt einer Klasse: 1 je besiegtem Gegner (±5 Stufen), 10 je Aufgabe, 25 je Boss; Nebenklasse erhält 50 % |
| Aneignung | 0–100 % bei Klassen, die per Buch/Training übernommen wurden; erst bei 100 % voll nutzbar (Rang 1) |
| Affinität | Skill-Zweig der Klasse; dort Skill-Rang bis 5, in anderen Zweigen bis 3 (`skills.md`) |

## Regeln
1. Wechsel von Haupt-/Nebenklasse nur in Städten oder an Rastpunkten, kostenlos, nicht im Kampf.
2. KP je Rang: `Basis × Rang` mit Basis gewöhnlich 50, ungewöhnlich 100, selten 200, episch 400, legendär 400. Summe bis Meisterschaft = 45 × Basis.
3. Attributbonus als Hauptklasse: gewöhnlich +0, ungewöhnlich +3, selten +6, episch +10, legendär +15 (auf Haupt-/Zweitattribut der Klasse, 2:1).
4. Klassen-Skills: je Klasse 4, freigeschaltet bei Rang 1/3/6/10; Zahlen und Zuordnung in `class-skills.md`. Pfadklassen erben Rang 1 und 3 ihrer Grundklasse und haben 2 eigene (Rang 6, 10). Kombinationsklassen: alle Klassen-Skills beider Eingangsklassen (ab Rang 1) + 2 eigene (Rang 1 und 10), Affinität zu beiden Zweigen.
5. LP-Faktor (`stats.md`): Grundklassen laut Tabelle; Kombinationsklasse = Mittelwert der Eingänge, aufgerundet, +1.
6. Ungewöhnliche und seltene Klassen eines Pfades (Tabelle „Klassenpfade“) übernehmen Haupt-/Zweitattribut, Affinität, LP-Faktor und Rüstungsart ihrer Grundklasse (`statsFrom` in `classes.json`); sie unterscheiden sich durch Seltenheit (Attributbonus, KP-Basis) und ihre Klassen-Skills. Kombinationsklassen: Hauptattribut von Eingang A (erster Eintrag im Rezept), Zweitattribut = Hauptattribut von Eingang B (bei Gleichheit das Zweitattribut von B), Affinität beider Eingänge, Rüstungsart von A; die Werte je Klasse stehen in `class-skills.md` und `classes.json`.

## Grundklassen (gewöhnlich, Startwahl)

| Klasse | Rolle | Haupt-/Zweitattribut | Affinität | LP-Faktor | Rüstung | Kennzeichen-Skill (Rang 1) |
|---|---|---|---|---|---|---|
| Krieger | Frontkämpfer, hält Gegner | STÄ / KON | Nahkampf | 12 | schwer | Herausfordern: zieht Gegner im Umkreis auf sich |
| Berserker | Nahkampf-Schaden | STÄ / KON | Nahkampf | 11 | mittel | Wutstau: jeder erlittene Treffer +2 % Schaden (max. 20 %) |
| Faustkämpfer | Wendiger Nahkampf ohne Waffe | GES / WEI | Nahkampf | 9 | leicht | Schlagserie: jeder 4. Basisangriff trifft doppelt |
| Schurke | Überraschungsschaden, Fallen | GES / CHA | Nahkampf | 8 | leicht | Hinterhalt: erster Treffer aus dem Verborgenen +50 % |
| Jäger | Fernkampf mit Bogen | GES / WEI | Fernkampf | 8 | mittel | Spurenblick: zeigt Gegner und Fährten im Umkreis |
| Bolzenschütze | Fernkampf mit Armbrust, Kontrolle | GES / INT | Fernkampf | 9 | mittel | Schwerer Bolzen: Treffer stößt zurück |
| Magier | Elementarschaden auf Distanz | INT / WEI | Magie | 6 | Stoff | Elementwahl: Feuer, Frost oder Blitz für Basisangriff |
| Kleriker | Heilen, Schützen | WEI / KON | Magie | 9 | mittel | Lichtsegen: Heilung über Zeit auf Ziel |
| Druide | Natur, Kontrolle, Heilen | WEI / INT | Magie | 7 | leicht | Rankenbett: Fläche, die Gegner verlangsamt |
| Barde | Gruppen-Verstärkung, Schwächung | CHA / GES | Magie | 7 | leicht | Kampflied: Gruppe im Umkreis +5 % Schaden |

## Seltenheitsstufen und Erwerb

| Stufe | Anzahl (Start) | Erwerb | Voraussetzung | Ziel-Zeit (Annahme ≈150 KP/h) |
|---|---|---|---|---|
| Gewöhnlich | 10 | Startwahl; weitere bei Klassenlehrern (NPC) in jeder Stadt | Stufe 5, 200 Gold, kurze Aufgabe | sofort / 15 min |
| Ungewöhnlich | 10 | Spielen + Training: Grundklasse Rang 5, dann Trainingsaufgabe beim Lehrer (z. B. 150 Treffer blocken) | Stufe 15 | ≈ 4 h ab Start der Grundklasse |
| Selten | 10 + Kombinationen | NPC-Meister in einer bestimmten Stadt + Prüfung (solo) | ungewöhnliche Vorstufe Rang 10, Stufe 30 | ≈ 34 h ab Start der Grundklasse |
| Episch | nur Kombination | Kombination zweier seltener Klassen mit Rezept + Gruppenprüfung + Einklangsstein | beide Eingänge Rang 10, Stufe 60 | ≈ 125–150 h |
| Legendär | 5, je **eine** weltweit | ausschließlich Meilensteine (Tabelle unten), erster Spieler aller Server | Meilenstein erfüllt, Klasse frei | nicht planbar |

Klassenpfade (Grund → ungewöhnlich → selten):

| Grundklasse | Ungewöhnlich | Selten (NPC-Meister) |
|---|---|---|
| Krieger | Wächter | Ritter |
| Berserker | Sturmbrecher | Schlachtenwüter |
| Faustkämpfer | Windfaust | Klingenasket |
| Schurke | Schattenklinge | Assassine |
| Jäger | Fährtenleser | Grenzjäger |
| Bolzenschütze | Fallensteller | Belagerungsschütze |
| Magier | Elementarist | Erzmagier |
| Kleriker | Heiler | Priester |
| Druide | Rankenhüter | Gestaltwandler |
| Barde | Spielmann | Skalde |

Einklangsstein (für epische Kombination): Drop 15 % je Teilnehmer bei Siegen über Themen-Bosse ab Ebene 71 (höher als zuvor, weil Themen-Bosse durch den globalen Respawn selten sind, `stats.md`), 0,2 % von Elite-Gegnern ab Ebene 71, 5 % für die Top-3 einer Stadtverteidigung ab Ebene 71. Handelbar (Markt).

Ziel-Kennzahl (Analytics): Nach 3 Monaten besitzen höchstens **5 %** der Charaktere ab Stufe 60 eine epische Klasse.

## Kombinationsregeln
1. Nur in der Ordenshalle einer Stadt; beide Eingangsklassen auf **Rang 10** (Meisterschaft) und das **Rezept bekannt**.
2. Rezepte entdeckt man über Hinweise von NPCs, Bücher (Schreiber) oder in der Ordenshalle: Hat man eine Eingangsklasse gemeistert, erscheinen passende Ergebnisse als Silhouette mit „?“.
3. Seltenheit des Ergebnisses:
   - gleiche Seltenheit + Rezept → **eine Stufe höher** (gewöhnlich + gewöhnlich → ungewöhnlich, … selten + selten → episch)
   - unterschiedliche Seltenheit + Rezept → Seltenheit der **höheren** Eingangsklasse
   - **Episch ist die Obergrenze** der Kombination; epische Klassen sind nicht weiter kombinierbar
   - Legendär entsteht **nie** durch Kombination
4. Die Eingangsklassen **gehen in der neuen Klasse auf** (verlassen die Sammlung, D-0008 Punkt 4); ihre Klassen-Skills stecken in der neuen Klasse. Grundklassen kann man später neu lernen. Der Bestätigungsdialog nennt beide Klassen, die verbraucht werden.
5. Kosten: → ungewöhnlich 500 Gold; → selten 3 000 Gold + Themenmaterial + Soloprüfung; → episch 20 000 Gold + Einklangsstein + Gruppenprüfung (3–5 Spieler). Höchstens eine epische Kombination je Charakter und 14 Tage.
6. Ohne passendes Rezept ist keine Kombination möglich (kein Zufallsergebnis).

### Kombinationstabelle (Startumfang, 16 Rezepte)

| # | Eingang A | Eingang B | Ergebnis | Seltenheit | Regel |
|---|---|---|---|---|---|
| 1 | Ritter (selten) | Priester (selten) | **Templer** | episch | Beispiel aus R-0001 |
| 2 | Assassine (selten) | Erzmagier (selten) | Schattenweber | episch | gleich + 1 |
| 3 | Grenzjäger (selten) | Gestaltwandler (selten) | Bestienherr | episch | gleich + 1 |
| 4 | Schlachtenwüter (selten) | Skalde (selten) | Kriegssänger | episch | gleich + 1 |
| 5 | Erzmagier (selten) | Priester (selten) | Lichtmagus | episch | gleich + 1 |
| 6 | Ritter (selten) | Schlachtenwüter (selten) | Klingenfürst | episch | gleich + 1 |
| 7 | Klingenasket (selten) | Gestaltwandler (selten) | Wildfaust | episch | gleich + 1 |
| 8 | Belagerungsschütze (selten) | Erzmagier (selten) | Runenkanonier | episch | gleich + 1 |
| 9 | Wächter (ungew.) | Elementarist (ungew.) | Zauberklinge | selten | gleich + 1 |
| 10 | Fährtenleser (ungew.) | Rankenhüter (ungew.) | Wildhüter | selten | gleich + 1 |
| 11 | Schattenklinge (ungew.) | Spielmann (ungew.) | Gaukler | selten | gleich + 1 |
| 12 | Windfaust (ungew.) | Heiler (ungew.) | Atemmeister | selten | gleich + 1 |
| 13 | Krieger (gew.) | Kleriker (gew.) | Feldkaplan | ungewöhnlich | gleich + 1 |
| 14 | Jäger (gew.) | Magier (gew.) | Zauberschütze | ungewöhnlich | gleich + 1 |
| 15 | Schurke (gew.) | Barde (gew.) | Schwindler | ungewöhnlich | gleich + 1 |
| 16 | Ritter (selten) | Elementarist (ungew.) | Runenritter | selten | höhere Eingangsstufe |

Erweiterbar über `data/balance/classes.json` (Rezeptliste), ohne Code-Änderung.

## Legendäre Klassen (weltweit einmalig, D-0008 Punkt 4)

Jede legendäre Klasse gibt es **auf der ganzen Welt nur einmal**. Sie erhält der **erste Spieler über alle Server und Places**, der ihren Meilenstein erfüllt. Spielgefühl: ein Denkmal, das alle sehen („Halle der Legenden“ in jeder Hauptstadt), und ein Wettlauf, an dem jeder teilnehmen kann.

### Meilensteine
Alle Meilensteine sind **Einzelleistungen**, damit nie mehrere Spieler einer Gruppe gleichzeitig Anspruch haben. Gezählt wird ab Veröffentlichung, nichts rückwirkend. Zähler liegen im Spielerprofil.

| Klasse | Meilenstein (Erster weltweit) | Prüfbar über |
|---|---|---|
| Weltenwanderer | Alle 100 Ebenen zu 100 % erkundet (Fog of War) **und** jeden der 10 Themen-Bosse mindestens einmal als Teilnehmer besiegt | Kartografie-Daten + `besiegteBosse[]` |
| Flammenbrecher | Den Themen-Boss von Ebene 100 **allein** besiegt (`n_max = 1`, Skalierung `stats.md`) | Kampfprotokoll des Servers |
| Bollwerk | 25 erfolgreiche Verteidigungen (Hauptstadt oder Dorf), in jedem der 10 Themen mindestens eine, jeweils unter den Top 3 des Beitrags | Event-Protokoll |
| Weltenschmied | Zwei Hauptberufe auf Stufe 50 und 10 legendäre Gegenstände selbst hergestellt (nur über Kernrezepte möglich, `crafting.md`) | Crafting-Protokoll |
| Hortbrecher | 50 Horte/Brutstätten zerstört, davon 5 auf höchster Entwicklungsstufe, **und** 3 **verschiedene** eroberte Dörfer durch Sieg über den Hort-Boss befreit (D-0008 Punkt 12; dasselbe Dorf zählt nur einmal, T-0011) | Roaming-/Event-Protokoll |

Legendäre Klassen: nicht kombinierbar, nicht übertragbar (kein Buch, kein Training), Attributbonus +15, je 4 Klassen-Skills + 1 sichtbarer Effekt (Aura). KP-Basis 400 wie bisher.

### Vergabe (Server ist Autorität)
1. Erfüllt ein Spieler einen Meilenstein, beansprucht der Server die Klasse atomar im Weltzustand (`legendary/<klassenId>`, nur wenn frei; `design/tech/feasibility.md`). Wer zuerst schreibt, erhält sie.
2. Erfüllen zwei Spieler auf **demselben** Server im selben Ereignis den Meilenstein (z. B. 50. Hort im selben Kampf), entscheidet der höhere Beitrag in diesem Kampf, bei Gleichstand der frühere Beitritt.
3. Wer den Meilenstein erfüllt, während die Klasse vergeben ist, wird **Anwärter** (Liste nach Erfüllungszeitpunkt, im Weltzustand). Anwärter sehen ihren Platz in der Halle der Legenden.
4. Die Klasse landet direkt in der Klassensammlung mit Rang 1. Meldung an alle Server: „<Name> ist die erste Legende: <Klasse>!“ (Text über Lokalisierung).
5. Jeder Träger, auch ein früherer, bleibt mit Datum in der Halle der Legenden verzeichnet.
6. **Höchstens eine legendäre Klasse je Spieler** (D-0009). Erfüllt ein Träger als Erster einen weiteren Meilenstein, erhält er diese Klasse nicht; sie geht an den nächsten Anwärter (erster Anwärter, der in den letzten 14 Tagen gespielt hat). Gibt es keinen, bleibt sie frei für den nächsten, der den Meilenstein erfüllt. Der Träger bekommt für den weiteren Meilenstein nur den Titel (z. B. „Bezwinger des Aschefürsten“) und einen Eintrag in der Halle der Legenden. Träger werden für andere legendäre Klassen nicht Anwärter.
7. Verliert ein Spieler seine legendäre Klasse (Inaktivität), darf er danach wieder Anwärter für jede legendäre Klasse werden.
8. **Anwärterliste (bestätigt in T-0011):** höchstens **100 Einträge je Klasse**, geordnet nach Erfüllungszeitpunkt. Wer erst danach den Meilenstein erfüllt, kommt nicht in die Liste, behält aber Titel und Eintrag in der Halle der Legenden. Damit verlassene Konten die Liste nicht blockieren, wird ein Eintrag entfernt, wenn der Spieler **60 Tage** nicht gespielt hat. Kehrt er zurück, wird er beim Einloggen mit seinem **ursprünglichen Erfüllungszeitpunkt** wieder eingetragen (falls die Liste nicht voll ist; sonst gilt der Platz nach dem Zeitpunkt, der Letzte fällt heraus). Werte: `classes.json` → `legendary.candidates`.
9. **Träger und Anwärterlisten (bestätigt in T-0013):** (a) Solange ein Spieler Träger einer legendären Klasse ist, steht er in **keiner** Anwärterliste (die Einträge der anderen Klassen werden entfernt und beim Wiedereintritt übersprungen). Sein Erfüllungszeitpunkt je Klasse bleibt im Profil; verliert er die Klasse (Inaktivität), wird er beim nächsten Einloggen mit dem **ursprünglichen Zeitpunkt** wieder in alle Listen eingetragen, deren Meilenstein er erfüllt (Regel 7). (b) Ist die Klasse beim Wiedereintritt oder beim Einloggen eines Anwärters **frei**, erhält der erste Anwärter, der sich einloggt, sie **sofort** (atomarer Schreibvorgang; gilt nur, wenn er nicht schon Träger einer anderen legendären Klasse ist). Gesammelte Wiedereintritte schreibt der Server höchstens alle 60 s (`legendary.candidates.flushIntervalSec`); der Spieler sieht bis dahin „Anwärter“, bekommt die Klasse mit der Bestätigung.

### Inaktiver Träger (sinngemäß D-0008 Punkt 9)
Eine legendäre Klasse gehört zum Weltfortschritt wie ein Welt-Quest-Item. Spielt ihr Träger lange nicht, wird sie weitergegeben.
- **Frist: 30 Tage** (D-0009) ohne Spielsitzung (eine Sitzung von mindestens 1 Minute auf einem beliebigen Place genügt; gleiche Frist wie in `market.md`).
- Nach Ablauf geht die Klasse an den **ersten Anwärter, der in den letzten 14 Tagen gespielt hat**. Gibt es keinen, ist sie frei: Der nächste, der den Meilenstein erfüllt, oder der erste Anwärter, der sich einloggt, erhält sie.
- Der frühere Träger behält: den Titel „Erste Legende: <Klasse>“, ein Ehrenwappen (nur Aussehen, keine Kampfwerte) und seinen Eintrag in der Halle der Legenden. Die Klasse verlässt seine Sammlung; war sie Haupt- oder Nebenklasse, wird die Klasse mit dem höchsten Rang aktiv.
- Beim nächsten Einloggen erhält er eine kindgerechte Meldung im Sinne von D-0008: „Dein Held hat die Kraft des <Klasse> weitergegeben, damit eine neue Legende entstehen kann. Dein Titel bleibt für immer.“ (Endtext: narrative-designer, Lokalisierungstabelle). Er kann wieder Anwärter werden, wenn er den Meilenstein erneut erfüllt.
- Löschung eines Kontos (Datenlöschanfrage) oder dauerhafte Sperre: Klasse wird sofort wie oben weitergegeben.

## Weitergabe per Buch oder Training

| Weg | Wer gibt weiter | Wie | Grenzen |
|---|---|---|---|
| Klassenbuch | Meister (Rang 10) der Klasse | Schreibt am Schreibpult (Zutaten, Rezeptstufen und Preise: `scribe.md`); Qualität aus Schreiber-Minispiel (`crafting.md`). Buch ist ein handelbarer Gegenstand, wird beim Lesen verbraucht | nur gewöhnlich bis selten; Leser braucht Stufe der Seltenheit (5/15/30) |
| Persönliches Training | Meister (Rang 10), gleicher Server, Trainingsplatz einer Stadt | 10 Minuten gemeinsame Übung (Lehrer und Schüler aktiv in der Nähe) | eine Sitzung je Schüler und Klasse pro Tag; Lehrer max. 3 Schüler/Tag |
| Episches Training | Meister einer epischen Klasse | wie Training, nur dieser Weg ist für Episch erlaubt | Schüler braucht eine Eingangsklasse auf Rang 10; Lehrer max. 1 epischer Schüler je 7 Tage |
| Legendär | – | nicht übertragbar | – |

Aneignungsbedarf (KP-Äquivalent bis 100 %): gewöhnlich 600, ungewöhnlich 1 500, selten 4 000, episch 9 000.

**Start-Lernanteil per Buch** = Buchqualität (`crafting.md`: gewöhnlich 20 %, ungewöhnlich 35 %, selten 50 %, episch 65 %, legendär 80 %) × Seltenheitsfaktor der Klasse (gewöhnlich 1,0 · ungewöhnlich 0,85 · selten 0,7), gerundet auf ganze Prozent (ab 0,5 auf). Je rarer die Klasse, desto weniger bringt dasselbe Buch; es wirken nur die Zeilen gewöhnlich bis selten (Bücher gibt es nur dafür). Schreiber stellen höchstens Qualität „episch“ her (Legendär nur mit Kernrezept).

| Klasse ↓ / Buchqualität → | Gewöhnlich (20 %) | Ungewöhnlich (35 %) | Selten (50 %) | Episch (65 %) | Legendär (80 %) |
|---|---|---|---|---|---|
| Gewöhnlich (× 1,0) | 20 % | 35 % | 50 % | 65 % | 80 % |
| Ungewöhnlich (× 0,85) | 17 % | 30 % | 43 % | 55 % | 68 % |
| Selten (× 0,7) | 14 % | 25 % | 35 % | 46 % | 56 % |

(Zahlen unverändert; nur die Beschriftung der Achsen war vertauscht und widersprach `crafting.md` und `skills.md`. Obergrenze Buch + Training: siehe unten.)

**Training:** je Sitzung + (10 % × Seltenheitsfaktor); episch 5 % je Sitzung. Buch + Training zusammen höchstens **60 %** (episch 50 %); der Rest wird immer selbst erspielt: KP fließen in die Aneignung, solange die Klasse als Haupt- oder Nebenklasse aktiv ist.

Beispiel: Seltene Klasse per Buch „selten“ → 35 % Start; 4 000 × 65 % = 2 600 KP ≈ 17 h Eigenspiel (statt ≈ 34 h über den Pfad). Weitergabe spart Zeit, ersetzt aber das Spielen nicht.

Skills (Fremd-Skills) werden nach denselben Regeln weitergegeben, siehe `skills.md`.

## Zustände einer Klasse im Datensatz
`unbekannt` → (Rezept bekannt) → `in Aneignung (x %)` → `gelernt (Rang 1–9, KP)` → `gemeistert (Rang 10)` → optional `aufgegangen` (in Kombination verbraucht). Dazu je Charakter: `Hauptklasse`, `Nebenklasse`, `Zeitpunkt letzte epische Kombination`, `Meilensteine` (Zähler), `Titel`, `Ehrenwappen`.

Legendäre Klasse im Weltzustand (`legendary/<klassenId>`): `frei` → `vergeben {träger, seit}` → (Träger 30 Tage inaktiv) → `vergeben` an Anwärter | `frei`. Dazu `anwärter[] = {userId, erfülltAm}` und `historie[] = {userId, von, bis}`. Das Profil des Trägers verweist nur darauf; maßgeblich ist der Weltzustand.

## Eingaben
- Ordenshalle/Klassenbuch-Fenster: Liste mit Seltenheitsfarbe + Symbol (nicht nur Farbe), Antippen/Klicken/Gamepad A; Kombinieren als zweistufiger Dialog (Auswahl → Bestätigen gedrückt halten 1 s gegen Fehlbedienung).

## Server / Client
- Server allein: KP, Ränge, Aneignung, Kombination (Prüfung: Rang 10, Rezept, Gold, Stein, Abklingzeit, Ort), Buchverbrauch, Trainings-Sitzungen (Nähe und Aktivität beider Spieler serverseitig gemessen), Meilensteine.
- Client: Anzeige, Anfragen `SetClasses(main, sub)`, `CombineClasses(a, b, recipeId)`, `ReadBook(itemId)`, `StartTraining(teacherId, classId)`.

## Randfälle
- Spieler verlässt während der Kombination: Kombination ist ein einziger serverseitiger Schritt; ohne gespeicherten Datensatz gilt sie als nicht erfolgt (Gold, Stein und Klassen bleiben).
- Lehrer oder Schüler verlässt das Training: Sitzung wird nach anteiliger Zeit gewertet (ab 5 Minuten halbe Wirkung), sonst keine Wirkung, kein Tageskontingent verbraucht.
- Buch einer Klasse, die der Leser schon kennt: Lesen gesperrt (kein Verbrauch).
- Rezept-Änderung durch ein Update: bereits erstellte Klassen bleiben gültig (Versionsnummer im Datensatz).
- Meilenstein-Zähler liegen im Spielerprofil und reisen beim Wechsel von Server oder Place mit; nur der Anspruch auf die Klasse ist ein globaler Schreibvorgang.
- Zwei Server beanspruchen dieselbe legendäre Klasse fast gleichzeitig: Der atomare Schreibvorgang lässt nur einen zu; der andere Spieler wird Anwärter und erhält die Meldung „Jemand war schneller – du bist Anwärter Nr. x“.
- Weltzustand beim Erfüllen nicht erreichbar: Der Server merkt sich den Anspruch mit Zeitpunkt im Profil und wiederholt ihn; maßgeblich ist der Erfüllungszeitpunkt, nicht der Zeitpunkt des Schreibens.
- Träger ist beim Ablauf der Frist gerade online (Grenzfall): Eine laufende Sitzung zählt als Aktivität, die Prüfung liest vor dem Weitergeben erneut den letzten Aktivitätszeitpunkt.
- Träger kehrt am 29. Tag zurück: Frist beginnt neu, nichts passiert.
- Spieler erfüllt im selben Ereignis zwei Meilensteine als Erster: Er erhält die Klasse, deren Meilenstein in der Tabelle weiter oben steht; die andere geht nach Regel 6 an den nächsten Anwärter.
- Profil des früheren Trägers enthält die Klasse noch (offline weitergegeben): Beim Laden gleicht der Server mit dem Weltzustand ab, entfernt die Klasse und zeigt die Meldung.

## Feedback
- Rangaufstieg: Klassenwappen leuchtet auf; Meisterschaft: Wappen wird golden umrandet.
- Kombination: eigene kurze Sequenz (Lichtkreis, beide Wappen verschmelzen), Ergebnis-Wappen mit Seltenheitsfarbe; bei episch Meldung an alle Spieler im Server.
- Legendär erhalten: Meldung an alle Server, neuer Eintrag mit Statue/Wappen in der Halle der Legenden jeder Hauptstadt.
- Aneignung: Fortschrittsring am Wappen mit Prozentzahl.

## Akzeptanzkriterien
- [ ] 10 Grundklassen, 10 ungewöhnliche, 10 seltene, mindestens 12 Kombinationsrezepte (hier 16), 5 legendäre Klassen mit prüfbarem Meilenstein
- [ ] Kombination ohne Rezept oder ohne Meisterschaft ist serverseitig unmöglich
- [ ] Episch nur über Kombination, Legendär nur über Meilenstein, Episch nicht per Buch
- [ ] Lernanteil-Tabelle und Aneignungsbedarf stehen in `data/balance/classes.json`
- [ ] Simulation in `tools/balance/` bestätigt: erste epische Klasse frühestens nach ≈ 120 h aktiver Spielzeit
- [ ] Jede legendäre Klasse hat zu jedem Zeitpunkt höchstens einen Träger über alle Server (Mehrserver-Test: zwei Server beanspruchen gleichzeitig)
- [ ] Nach 30 Tagen Inaktivität des Trägers geht die Klasse an den ersten aktiven Anwärter oder wird frei; der frühere Träger behält Titel und Ehrenwappen und sieht beim Einloggen die Meldung (Test mit Fake-Zeit)
- [ ] Ein Spieler trägt nie mehr als eine legendäre Klasse; erfüllt ein Träger einen weiteren Meilenstein, geht diese Klasse an den nächsten Anwärter (Test)
- [ ] Frist und Anwärter-Aktivitätsfenster (14 Tage) stehen in `data/balance/classes.json`
- [ ] Ein Träger steht in keiner Anwärterliste; nach Verlust der Klasse wird er mit ursprünglichem Zeitpunkt wieder eingetragen; ist die Klasse beim Wiedereintritt frei, erhält sie der erste einloggende Anwärter sofort (Test mit Fake-Zeit)
- [ ] Anwärterliste: höchstens 100 Einträge; Eintrag nach 60 Tagen ohne Sitzung entfernt; Rückkehrer wird mit ursprünglichem Zeitpunkt wieder eingetragen (Test mit Fake-Zeit)
- [ ] Haupt-/Zweitattribut, Affinität, LP-Faktor und Rüstung der 16 Kombinationsklassen entsprechen den Regeln (Prüfskript)

## Offene Fragen an den Menschen
1. Darf ein Spieler mehrere epische Klassen sammeln, oder höchstens eine?
2. Sind die eigenen Klassennamen in Ordnung? „Templer“ stammt aus R-0001 und ist ein allgemeiner Begriff.

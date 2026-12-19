# System: Skills (Nahkampf, Fernkampf, Magie)

> Ticket T-0005 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001, `stats.md` (Schadensformel), `classes.md` (Affinität, Klassen-Skills)
> Werte: `data/balance/skills.json` (T-0009), `skillCast.json` (Einsatz, T-0019, bestätigt in T-0023); Klassen-Skills (Zahlen, Budget): `class-skills.md`, `data/balance/classSkills.json` (T-0011)

## Ziel / Spielgefühl
- Drei klar getrennte Zweige: **Nahkampf** (nah dran, Ausdauer), **Fernkampf** (Abstand halten, Ausdauer), **Magie** (Wirkung auf Fläche/Verbündete, Mana).
- Wenige Tasten, viel Wirkung: höchstens 6 aktive Skills, auf Handy, PC und Gamepad gleich spielbar.
- Builds entstehen aus Klasse (Affinität) + verteilten Skillpunkten; zwei Zweige voll ausbauen ist möglich, alle drei nicht.

## Aufbau

| Element | Regel |
|---|---|
| Skillpunkte | 1 je Stufenaufstieg (99) + 1 extra je 10. Stufe (10) + 10 aus besonderen Aufgaben = **119** bei Stufe 100 (Mensch +5) |
| Ränge | 1–5 je Skill. Kosten: Rang 1–3 je 1 Punkt, Rang 4–5 je 2 Punkte → voller Skill = 7 Punkte |
| Rang-Obergrenze | 5 im Zweig mit Affinität (Haupt- oder Nebenklasse), sonst 3 |
| Stufen (Tiers) | 4 Tiers mit je 2 Skills. Voraussetzung: Punkte im Zweig und Charakterstufe |
| Tier-Voraussetzung | T1: 0 Punkte, Stufe 1 · T2: 5 Punkte, Stufe 10 · T3: 12 Punkte, Stufe 25 · T4: 20 Punkte, Stufe 40 |
| Zweig voll | 8 × 7 = 56 Punkte (nur mit Affinität); ohne Affinität max. 8 × 3 = 24 |
| Ressource | Nahkampf/Fernkampf: Ausdauer (feste Kosten). Magie: Mana, Kosten = Grundkosten × (1 + L/10) |
| Globale Abklingzeit | 0,5 s nach jedem aktiven Skill |
| Kontrolleffekte | Elite: halbe Dauer; Boss: immun gegen Festhalten/Betäuben, Verlangsamung halbiert; gleicher Effekt auf gleiches Ziel binnen 10 s: halbe Dauer |
| Zurücksetzen | erstes Mal kostenlos, danach `50 × L` Gold (Goldsenke) |
| Fremd-Skills | max. 2 Klassen-Skills fremder Klassen, nur per Buch/Training (siehe unten) |

Skillfaktor bei Rang r: `Faktor(r) = Grundfaktor + (r − 1) × Zuwachs` (Werte in den Tabellen). Basisangriff = Faktor 1,0. Alle weiteren „je Rang“-Zuwächse (Dauer, Bonus, Abklingzeit) gelten genauso ab Rang 2: Rang 1 = Grundwert. Kettenblitz: Ziele nach Rang 1–5 = 3, 3, 4, 4, 5.

## Nahkampf (Ausdauer, Attribut STÄ; Faustkämpfer GES)

| Tier | Skill | Wirkung | Grundfaktor / Zuwachs | Kosten | Abklingzeit |
|---|---|---|---|---|---|
| 1 | Wuchtschlag | Starker Einzelhieb | 1,8 / +0,2 | 15 | 4 s |
| 1 | Fußtritt | Stößt 4 Studs zurück, unterbricht Zauber | 0,6 / +0,1 | 10 | 8 s |
| 2 | Wirbelhieb | Kreis 8 Studs um sich | 1,2 / +0,15 je Ziel | 25 | 8 s |
| 2 | Sturmlauf | Sprint bis 16 Studs zum Ziel, Treffer am Ende | 1,0 / +0,15 | 20 | 12 s |
| 3 | Kampfschrei | Gruppe im Umkreis 20 Studs: +10 % Schaden (+2,5 % je Rang), 10 s | – | 30 | 30 s |
| 3 | Konterhaltung | 1,5 s Haltung; Treffer in dieser Zeit: 0 Schaden und Konter | 2,0 / +0,25 | 15 | 10 s |
| 4 | Erdspalter | Linie 16 Studs, verlangsamt 40 % für 2 s | 2,5 / +0,3 | 40 | 15 s |
| 4 | Klingenfuror | 4 s Angriffstempo +40 % (+5 % je Rang) | – | 50 | 45 s |

## Fernkampf (Ausdauer, Attribut GES)

| Tier | Skill | Wirkung | Grundfaktor / Zuwachs | Kosten | Abklingzeit |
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

Prüfung Mana: Magier Stufe 50 (627 Mana, `stats.md`) – Funkenlanze kostet 6 × 6 = 36 Mana → 17 Würfe aus vollem Mana; Regeneration ≈ 10/s (außerhalb des Kampfes) → im Kampf (halbiert) alle 7 s eine Funkenlanze aus Regeneration. Ausdauer: Krieger Stufe 50 (161) → Sturmlauf + Wirbelhieb + Erdspalter + Wuchtschlag (100) aus vollem Vorrat, danach füllt die Regeneration (15/s) in rund 4 s wieder auf. Ziel: Ressource zwingt zu Entscheidungen, aber nie zu langem Warten.

## Fremd-Skills (Weitergabe)
- Ein Klassen-Skill (`class-skills.md`) einer Klasse, die man nicht besitzt, kann per **Skillbuch** (Schreiber, verfasst von jemandem, der die Besitzerklasse des Skills auf Rang 10 hat; Zutaten und Preise: `scribe.md`) oder **Training** gelernt werden. Höchstens 2 Fremd-Skills gleichzeitig.
- Start-Aneignung = Buchqualität (20/35/50/65/80 %) × Seltenheitsfaktor der Herkunftsklasse (1,0 / 0,85 / 0,7; episch nur Training mit 5 % je Sitzung), wie in `classes.md`.
- Rest durch Anwenden: Bedarf 200 Anwendungspunkte (1 je Einsatz mit Treffer/Wirkung im Kampf).
- Wirkung während der Aneignung: `50 % + 50 % × Aneignung`. Skills legendärer Klassen sind nicht übertragbar.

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

## Zustände (je Skill und Spieler)
`gesperrt` (Tier nicht erreicht) → `verfügbar` (Rang 0) → `gelernt (Rang 1–5, gedeckelt durch Affinität)` → im Kampf: `bereit` / `abklingend` / `nicht genug Ressource`. Fremd-Skill zusätzlich `in Aneignung (x %)`.

## Server / Client
- Client: sagt nur „Skill in Slot n auf Ziel/Position“ (`UseSkill(slot, targetId?, position?)`), spielt Animation sofort (gefühlte Reaktion), zeigt Treffer erst nach Server-Bestätigung als Zahl.
- Server prüft: Skill gelernt und im Slot, Abklingzeit und globale Abklingzeit nach Serverzeit, Ressource, Reichweite (Toleranz +4 Studs für Latenz), Sichtlinie (Raycast), Rate (max. 10 Anfragen/s), lebendig und nicht betäubt. Server berechnet Schaden, Heilung und Effekte.
- Phasenschritt / Sturmlauf: Server bestimmt den Zielpunkt (keine Wände durchqueren), Client übernimmt die Position.

## Randfälle
- Klassenwechsel senkt die Rang-Obergrenze: Skill wirkt mit gedeckeltem Rang, verteilte Punkte bleiben erhalten.
- Spieler verlässt das Spiel während Flächen-Skill: Effekt endet sofort.
- Ziel stirbt während Aufladen (Gezielter Schuss): Skill bricht ab, keine Kosten, Abklingzeit nicht gestartet.
- Hohe Latenz: Abklingzeit zählt der Server; Client zeigt Vorhersage und korrigiert.

## Feedback
- Je Zweig eine Farbe **und** Form (Nahkampf eckig, Fernkampf Pfeilspitze, Magie rund) für Knöpfe und Schadenszahlen – nicht nur Farbe (Farbsehschwäche).
- Nicht genug Ressource: Knopf grau + kurzer Ton; Kontrolle verhindert: „Immun“-Text über dem Ziel.

## Akzeptanzkriterien
- [ ] 3 Zweige mit je 8 Skills in 4 Tiers, alle Werte in `data/balance/skills.json`
- [ ] Alle Skills mit Touch, Maus/Tastatur und Gamepad auslösbar; nie mehr als 6 aktive Slots
- [ ] Server lehnt Skill-Anfragen bei Abklingzeit, fehlender Ressource, zu großer Reichweite oder fehlender Sichtlinie ab (Test mit manipulierter Anfrage)
- [ ] Mit 119 Punkten sind höchstens zwei Zweige voll ausbaubar

## Bestätigte Annahmen (T-0023, zu D-0017 und T-0019)
Geprüft gegen Formeln und Simulation (`tools/balance/forest_balance.py`, Stufe-10-Charaktere mit 3 bis 4 Skills: Krieger rund 2,4 Faktoren je Sekunde im Dauerbetrieb, Magier rund 2,6 in den ersten 40 s und danach rund 2,1, weil das Mana (im Kampf halbe Regeneration) für Dauerfeuer nicht reicht und er teilweise auf den Basisangriff zurückfällt; die Ausdauer des Kriegers ist nie lange blockiert, volle Leiste in rund 7 s). Werte: `data/balance/skillCast.json`.

| Annahme | Ergebnis | Anmerkung |
|---|---|---|
| Affinität der Startklasse (Rang-Obergrenze 5 sonst 3), bis das Klassen-System sie liefert | **bestätigt, vorläufig** | T-0028 ersetzt sie durch Haupt- und Nebenklasse |
| Skillpunkte aus Stufe, Aufgabenpunkten (höchstens 10) und Rassenbonus, nicht gespeichert | **bestätigt** | entspricht der Tabelle „Aufbau“ |
| Reichweiten ohne Vorgabe: 8 (Nahkampf-Einzelziel), 40 (Rückzugsschuss, Fächerschuss, Fangnetz, Frostfessel, Kettenblitz, Flammensäule), 50 (Giftpfeil, Markieren) | **bestätigt** | Reihenfolge bleibt stimmig: Basisangriff 36 < Skills 40 bis 50 < Gezielter Schuss 60 < Durchschlagsschuss 80 |
| Linienbreite 4 Studs, Kettensprung höchstens 20 Studs, Gift trifft immer und kritisch nie, Fächerschuss trifft das nächste Ziel je Bahn | **bestätigt** | Kettensprung 20 deckt ein Rudel im Radius der Gruppenaggro (12 bis 20) |
| Mana-Kosten aufgerundet | **bestätigt** | Stufe 1: Funkenlanze 7 statt 6,6 |
| Abklingzeit-Toleranz 0,1 s; globale Abklingzeit 0,5 s gilt nur für Skills, nicht für den Basisangriff | **bestätigt** | |
| Heilende Hand nur auf die eigene Figur | **bestätigt für den Prototyp** | Verbündeten-Zielwahl mit dem Gruppen-System nachrüsten |
| Kampfschrei und Segenskreis wirken auf alle Spieler im Umkreis | **bestätigt für den Prototyp** | Gruppen-System schränkt später auf die Gruppe ein |
| Konterhaltung kontert jeden Treffer in 1,5 s | **bestätigt** | Wortlaut der Tabelle; gegen Bosse erlaubt, weil der Zeitpunkt vorhersehbar ist (Vorwarnung 1,0 s) |
| Fußtritt „unterbricht Zauber“ | **ergänzt** | Wald-Gegner mit `castSeconds` sind unterbrechbar (`combat.md`); Elite und Bosse nicht |
| Mana-Regeneration „im Kampf“ erst 5 s nach dem letzten Skill-Einsatz | **korrigiert** | „Im Kampf“ ist, wer in den letzten 5 s Schaden verursacht, erlitten oder einen Skill eingesetzt hat (`combatTriggers`). Sonst hätte ein Magier mit dem Basisangriff volle Regeneration mitten im Kampf |
| Ressourcen nach Respawn voll, Abklingzeiten nicht im Profil | **bestätigt** | |
| Zurücksetzen: erstes Mal frei, danach 50 × Stufe Gold, nur mit Bestätigung | **bestätigt** | `skills.md` Tabelle |

## Offene Fragen an den Menschen
1. Reichen 6 aktive Slots, oder soll es (ab höherer Stufe) eine zweite, umschaltbare Leiste geben?
2. Zielhilfe auf Handy und Gamepad: sanft (Vorschlag) oder fest auf ein Ziel einrastend?
3. Soll Ausweichen kurz unverwundbar machen (actionlastiger) oder nur Abstand schaffen?

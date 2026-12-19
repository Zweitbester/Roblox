# System: Markt (Händler, Spielerhandel, Gold)

> Ticket T-0005, angepasst in T-0008 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: R-0001 (Markt für Items und Ausrüstung; dynamische Händlerware; besondere Items bleiben beim Händler), D-0008 Punkte 6–9 (Kontor je Stadt, Direkthandel, Tracking, inaktive Konten), D-0009 (Frist 30 Tage, Handels-Unikate bleiben)
> Machbarkeit (serverübergreifend, Duplikat-Schutz): T-0007 `design/tech/feasibility.md`
> Werte: `data/balance/market.json` (T-0009, T-0011), Gegenstands- und Rezeptdaten: `data/items/*` (Spec `items.md`)

## Ziel / Spielgefühl
- Gold hat Wert: Was man erbeutet oder herstellt, kann man sinnvoll verkaufen; was man braucht, kann man kaufen.
- Händler wirken lebendig: Ihr Angebot hängt davon ab, was Spieler ihnen verkaufen. Besondere Stücke wandern von Hand zu Hand und erzählen Geschichten („Das Schwert lag drei Tage beim Händler in der Wüstenstadt“).
- Spielerhandel ist sicher, auch für junge Spieler: klare Bestätigung, keine Tricks im Handelsfenster.
- Faire Wirtschaft ohne Kauf: Alles Handelbare ist erspielbar. **Keine Monetarisierung in diesem Dokument** (entscheidet der Mensch).

## Währung und Grundwerte
- Eine Währung: **Gold** (ganzzahlig).
- Grundwert eines Gegenstands: `15 × 1,05^Gegenstandsstufe × Slot-Wertfaktor × Qualitätsfaktor²` (Qualitätsfaktor aus `crafting.md`; Slot-Wertfaktor 0,7 bis 1,3 je Ausrüstungsplatz aus `data/items/equipment.json`, Mittel über alle Plätze 1,0; die Tabelle unten gilt für den Mittelwert).
- Grundwert eines Rohstoffs der Themenstufe t (1–10): `3 × 1,05^(10 × t − 5)`.
- Richtwert Gold-Einnahmen je Spielstunde auf Stufe L: `40 × 1,05^L` (Beute, Aufgaben, Ankauf durch Händler).

| Stufe | Einnahmen/h | Grundwert Gegenstand (gewöhnlich) | in Spielminuten | Rohstoff (passendes Thema) |
|---|---|---|---|---|
| 10 | 65 | 24 | 22 | 4 (t = 1) |
| 30 | 173 | 65 | 22 | 10 (t = 3) |
| 50 | 459 | 172 | 22 | 27 (t = 5) |
| 70 | 1 217 | 456 | 22 | 72 (t = 7) |
| 100 | 5 260 | 1 973 | 22 | 309 (t = 10) |

Ergebnis: Ein gewöhnliches Ausrüstungsteil der eigenen Stufe kostet beim Händler auf jeder Stufe rund 22 Spielminuten Einnahmen; episch (× 1,85) rund 40 Minuten Grundwert – Spielerpreise liegen darüber, weil Händler nie über „gewöhnlich“ herstellen.

## Händler-NPCs

| Händler | Kauft an | Verkauft | Besonderheit |
|---|---|---|---|
| Krämer | alles (zu 25 %) | Grundbedarf, einfache Tränke, Werkzeuge | unbegrenzter Grundbestand |
| Waffen- & Rüstungshändler | Ausrüstung, Metall, Leder | Ausrüstung (nur gewöhnlich) aus eigenem Lager | dynamische Ware |
| Materialhändler | Rohstoffe | Rohstoffe, Zwischenprodukte (Barren, Leder) | dynamische Ware |
| Alchemiehändler | Kräuter, Kristalle | Tränke, Katalysatoren I | dynamische Ware |
| Buch- & Kartenhändler | Bücher, Karten (25 % des Grundwerts) | leere Bücher, leere Karten, Stadtplan der Siedlung (kein Weiterverkauf angekaufter Ware); Rezepte beim Berufslehrer | Preise und Formeln: `scribe.md` (T-0013); Schnittstelle Kartografie (T-0007) |

Jede Stadt hat mindestens Krämer und Materialhändler; die übrigen je nach Stadtgröße (Weltplan T-0006).

### Preise bei Händlern
- Kaufpreis für Spieler: `Grundwert × Bestandsfaktor × (1 − CHA-Rabatt)` (CHA-Rabatt max. 10 %, `stats.md`).
- Ankaufpreis vom Spieler: `0,25 × Grundwert × Sättigung × (1 + CHA-Rabatt)`.
- Bestandsfaktor (dynamische Ware): `clamp((Zielbestand / max(Bestand, 1))^0,35; 0,75; 1,6)` – knapp = teurer, voll = billiger.
- Sättigung beim Ankauf: `clamp(2 × Zielbestand / (Bestand + Zielbestand); 0,4; 1,0)` – liegt viel auf Lager, zahlt der Händler weniger (bremst Massen-Farmen).

### Dynamische Ware (Schnittstelle zu T-0007)
1. Verkauft ein Spieler Rohstoffe an einen Händler, landen sie in dessen **Lager**.
2. Alle 10 Minuten (Takt) verarbeitet der Händler Lagerware nach festen Händlerrezepten in Produkte (z. B. 4 Eisenbarren → 1 Eisenklinge, gewöhnlich) bis zu seiner Kapazität je Takt. Diese Produkte sind sein **verfügbarer Bestand**.
3. Gibt es keine verkauften Materialien, gibt es keine dynamische Ware (nur der Grundbestand des Krämers).
4. Lager und Bestand verlieren 5 % pro Stunde (Händler „verkauft an NPC-Kunden“), damit sich nichts endlos staut.
5. Händler stellen **nie** über „gewöhnlich“ her – bessere Ware gibt es nur von Spielern.
6. **Kapazität, Rezepte, Zielbestand (T-0011, `market.json` → `merchants.production`):**

| Händler | Kapazität je Takt (Hauptstadt / Dorf) | Rezepte | Zielbestand je Ware (Hauptstadt / Dorf) |
|---|---|---|---|
| Materialhändler | 15 / 8 Rohstoffe je Linie und Stufe | Rohstoff → Zwischenprodukt 1 : 1 (Erz → Barren, Holz → Brett, Kräuter → Faser, Häute → Leder, Kristall → Schliffstein); Wert des Zwischenprodukts 1,25 × Rohstoff | 600 / 300 Stück je Linie und Stufe |
| Waffen- & Rüstungshändler | 24 / 12 Zutateneinheiten (= 6 / 3 Gegenstände) | Familien aus `recipes.json` mit `merchantInputs` (z. B. 4 Barren → Einhandwaffe); ohne Schmuck | 3 / 1 Stück je Gegenstand |
| Alchemiehändler | 30 / 15 Zutateneinheiten | Tränke, Gegengift, Katalysator I aus `consumables.json` | 8 / 4 Stück je Ware |
| Krämer | unbegrenzt | Heiltrank klein, Manatrank klein, Werkzeug und Munition der Stufen 1–2 | – |

   Angeboten werden die Stufe der Stadt und die darunter. Der Händler produziert zuerst, was am weitesten unter dem Zielbestand liegt (`productionOrder`). Simulation: `tools/balance/merchant_sim.py` (bei normaler Last bekommen Spieler mindestens 60 % des Ankaufpreises, unerfüllte Nachfrage unter 10 %).

### Besondere Gegenstände (Unikate)
- Unikate (Bossbeute, legendäre Herstellung, besondere Karten) haben eine **eindeutige ID** und eine Besitzkette (wer, wo, wann).
- Verkauft ein Spieler ein Unikat an einen Händler, **bleibt es in dessen Besitz**, bis ein Spieler es kauft. Kein Verfall, kein Verschwinden.
- Ankauf: 40 % des Grundwerts; Verkauf: 300 % des Grundwerts (fest).
- Händler zeigen Unikate in einem eigenen Bereich „Besondere Ware“. Höchstens 20 Unikate je Händler; ist er voll, kauft er keine weiteren an (klare Meldung). Rückgaben aus inaktiven Konten zählen nicht gegen diese Grenze.
- Tracking (D-0008 Punkt 8): Der Server kennt Ort und Besitzer jedes Unikats genau (Registry). Spieler erfahren **nur Gerüchte**: Das Gildenbrett jeder Stadt nennt das Thema („Ein besonderes Stück wurde bei einem Waffenhändler in den Sümpfen gesehen“); nach einer kleinen Aufgabe nennt das Gerücht die Stadt. Namen von Spielern, die ein Unikat besitzen, erscheinen nie.

Datenbedarf für T-0007: je Stadt und Händler `Lager[materialId] = Menge`, `Bestand[produktId] = Menge`, `Unikate[] = {itemId, eingestellt am, Vorbesitzer}`, `letzter Takt`; Ereignisse `SoldToMerchant(itemId, menge, qualität)`, `BoughtFromMerchant(itemId, menge)`. Ob Händlerzustand pro Server oder für alle Server gilt, bewertet T-0007 (Designziel: für alle Server gleich).

## Spielerhandel

| | Direkthandel | Handelskontor (Sofortkauf-Markt) |
|---|---|---|
| Wo | zwei beliebige Spieler (D-0008 Punkt 7), max. 30 Studs Abstand | Handelskontor der jeweiligen Siedlung (eigener Markt je Siedlung, siehe unten) |
| Umfang | je Seite bis 8 Gegenstände + Gold | bis 8 aktive Angebote je Spieler (über alle Kontore zusammen) |
| Ablauf | Anfrage → Fenster → beide bestätigen → beide bestätigen erneut (zweiter Schritt zeigt Zusammenfassung) | Gegenstand + Preis + Dauer einstellen; Käufer kauft sofort |
| Gebühr | keine | Einstellgebühr 1 % (24 h) / 1,5 % (48 h) / 2 % (72 h), min. 1 Gold, nicht erstattbar; **Verkaufssteuer 6 %** |
| Preisgrenzen | keine, aber Warnung | 0,2× bis 20× Referenzpreis |
| Voraussetzung | beide Stufe ≥ 5 | Stufe ≥ 5 |

- **Referenzpreis**: Median der letzten 30 Verkäufe dieses Gegenstands (gleiche Qualität) **in diesem Kontor**; mit weniger als 5 Verkäufen dort der Median über alle Kontore; ohne Verkäufe Grundwert. Wird beim Einstellen und im Handelsfenster angezeigt (im Direkthandel: Kontor der nächsten Siedlung).
- **Schutz im Direkthandel**: Beide Spieler müssen zweimal bestätigen (D-0008 Punkt 7). Jede Änderung setzt beide Bestätigungen zurück und sperrt den Bestätigen-Knopf 3 s. Warnung, wenn der Wert beider Seiten (nach Referenzpreis) sich um mehr als das 5-Fache unterscheidet. Einstellung „Handelsanfragen nur von Freunden“ (Standard: aus). Jeder Handel wird protokolliert (für Support).
- **Postfach** in jeder Siedlung, Inhalt für alle Postfächer gleich: Erlöse, abgelaufene oder zurückgegebene Angebote, Herstellung bei vollem Inventar, Erstattungen. Gold aus Verkäufen kommt auch an, wenn der Verkäufer offline ist.

### Handelskontor je Stadt (D-0008 Punkt 6)
- **Kategorien (T-0011, geändert in T-0015 a / D-0019):** Jedes Kontor ist in **10** Kategorien geteilt: Waffen, Rüstung, Schmuck, Tränke, Material, Klassenbücher, Skillbücher (mit Schriftrollen, Rezepten, leeren Büchern), Karten, Kerne, Sonstiges (Teilung der früheren Kategorie „Bücher“, `data/balance/cartography.json` → `kontor`; die Daten in `market.json` und `equipment.json` stehen noch auf 8 und werden bei der Kontor-Umsetzung nachgezogen) (Zuordnung: `market.json` → `kontor.categoryRules`; Unikate stehen in der Kategorie ihres Ausrüstungsplatzes). Technisch ein Datenbereich je Siedlung und Kategorie; bei mehr als 80 aktiven Angeboten wird er in 4 Teile nach `templateId` geteilt (`kontor.buckets`).
1. **Jede Siedlung mit Kontor hat einen eigenen Markt:** Angebote, Referenzpreise und Verkaufshistorie gelten nur dort. Kontor in jeder Hauptstadt und in jedem Dorf (Annahme; Außenposten ohne Kontor sind möglich, Lage laut Weltplan).
2. Ein Kontor ist auf **allen Servern gleich** (Weltzustand): Wer in Hochgrat einstellt, wird von Käufern in Hochgrat auf jedem Server gesehen. Getrennt sind nur die Siedlungen untereinander. So lohnt sich Reisen: Waren sind dort teurer, wo sie selten sind.
3. **Nur Sofortkauf**, keine Versteigerungen. Gekaufte Ware kommt direkt ins Inventar des Käufers (bei vollem Inventar ins Postfach).
4. Einstellen und Kaufen nur vor Ort am Kontor. Zurückziehen eigener Angebote auch von einem anderen Kontor aus (Ware geht ins Postfach), außer das Kontor ist gesperrt.
5. **Sperre bei Eroberung:** Fällt ein Dorf an Monster (Boss-Hort, D-0008 Punkt 12), ist sein Kontor auf allen Servern gesperrt: kein Kaufen, kein Einstellen, kein Zurückziehen. Eingestellte Ware **bleibt erhalten**, die Laufzeit der Angebote ist angehalten. Nach der Befreiung (Sieg über den Hort-Boss) öffnet das Kontor mit der Restlaufzeit.
6. **Lange Sperre:** Ist ein Kontor 14 Tage am Stück gesperrt, gehen alle Angebote ins Postfach ihrer Verkäufer, die Einstellgebühr wird erstattet. So bleibt keine Ware dauerhaft unerreichbar.
7. **Stadtangriff:** Während ein Angriff auf eine Siedlung läuft (auf jedem Server, D-0008 Punkt 11), ist ihr Kontor auf diesem Server geschlossen („Die Händler sind in Deckung“), Laufzeiten laufen weiter. Hauptstädte sind nie dauerhaft eroberbar; ihr Kontor wird nie dauerhaft gesperrt.
8. NPC-Händler einer eroberten Siedlung behalten Lager, Bestand und Unikate; erreichbar sind sie erst nach der Befreiung.

## Inaktive Konten (D-0008 Punkt 9)

Ziel: Besondere Stücke und Welt-Fortschritt sollen nicht in verlassenen Konten verschwinden. Gleichzeitig verliert niemand, was er selbst geschaffen hat, und Rückkehrer werden freundlich empfangen.

- **Frist: 30 Tage** ohne Spielsitzung (D-0009). Als Aktivität zählt jede Sitzung von mindestens 1 Minute auf einem beliebigen Place. Einloggen genügt, es gibt keine Pflicht zu spielen oder zu kaufen. Welt-Fortschritt bleibt so höchstens einen Monat blockiert; wer länger pausiert (z. B. Sommerferien), wird bei der Rückkehr freundlich informiert und verliert nichts Selbstgeschaffenes. Gleiche Frist für legendäre Klassen (`classes.md`). Wert: `data/balance/market.json` (`inactivity.days`).

| Fall | Was passiert nach der Frist | Ausgleich |
|---|---|---|
| (a) **Einzelstück mit ID (Registry-Unikat)**, dessen **letzter Erwerb ein Kauf bei einem Händler-NPC** war (nur Unikate: normale Ausrüstung hat keine eigene ID und ist nie betroffen) | geht zurück zu diesem Händler in den Bereich „Besondere Ware“ (auch wenn er voll ist oder seine Siedlung erobert wurde) | Händler-Ankaufpreis (40 % des Grundwerts) als Gold ins Postfach |
| (b) **Selbst hergestellte** Gegenstände (Besitzkette: Hersteller = Spieler, seitdem nicht weitergegeben) | bleiben immer beim Spieler | – |
| (c) **Welt-Quest-Items** (Kennzeichen `worldQuest` in den Gegenstandsdaten; jedes Welt-Quest-Item ist ein Registry-Unikat; für den Weltfortschritt nötig) | kommen wieder in Umlauf: zurück an ihre Ursprungsquelle (Aufgabe, Hort, Fundort laut Welt-Quest-Daten); das Gildenbrett verbreitet ein Gerücht, dass das Stück wieder aufgetaucht ist | Andenken: Abzeichen „Wegbereiter“ (nur Aussehen) |
| Alle anderen Gegenstände, auch per Spielerhandel oder Kontor erworbene Einzelstücke (z. B. Boss-Unikate), Gold, Stufen, Klassen (außer legendär) | bleiben beim Spieler (D-0009) | – |

- **Rückkehr-Meldung:** Beim ersten Einloggen nach der Frist zeigt ein Fenster freundlich, was passiert ist, z. B. „Willkommen zurück! Während du weg warst, hat dein Held sein Erbstück weitergegeben, damit die Welt weiterkommt.“ und „Der Händler in <Stadt> hat dein Schwert zurückgenommen und dir <x> Gold dagelassen.“ Kein Vorwurf, kein Countdown, keine Aufforderung zu Käufen. Endtexte: narrative-designer, Lokalisierungstabelle (`inactive.return.*`).
- **Ablauf (Server ist Autorität):** Ein Leader-Server prüft einmal täglich die Konten, die betroffene Gegenstände oder eine legendäre Klasse halten (Index nach letzter Aktivität). Vor jeder Rückgabe liest er die letzte Aktivität erneut. Die Rückgabe ändert den Besitzer in der Registry (`design/tech/feasibility.md`); das Profil des Spielers wird beim nächsten Laden damit abgeglichen und erhält Gold, Andenken und die Meldung.
- Warnungen vor Ablauf der Frist kann das Spiel nicht zuverlässig zustellen (Spieler ist offline). Ob Roblox-Erlebnis-Benachrichtigungen dafür genutzt werden, entscheidet der Mensch.
- Preisbildung: Spieler setzen Preise frei innerhalb der Grenzen; Händler setzen den Boden (Ankaufpreis) und für gewöhnliche Ware die Decke (Händler-Kaufpreis).

## Goldquellen und -senken

Ziel: Senken ≈ 85 % der Quellen (gemessen pro Woche auf Stufe 50), damit Preise stabil bleiben.

| Quellen (100 %) | Anteil | Senken | Anteil |
|---|---|---|---|
| Monsterbeute (Gold) | 45 % | Verbrauchsgüter bei Händlern (Tränke, Pfeile, Katalysatoren I) | 25 % |
| Aufgaben/Gildenaufträge | 30 % | Klassen: Lehrer, Kombination, Training | 20 % |
| Ankauf durch Händler | 25 % | Reparatur (Tod: −10 % Haltbarkeit der angelegten Ausrüstung; Kosten `0,2 × Grundwert × fehlender Anteil`) | 12 % |
| | | Gebühren + Verkaufssteuer im Kontor | 10 % |
| | | Reisen zwischen entdeckten Städten (`2 × 1,05^L` je Reise) | 8 % |
| | | Rezepte, Berufslehrer | 7 % |
| | | Umverteilen von Attributen/Skills (`50 × L`) | 3 % |
| | | **Summe Senken** | **85 %** |

Prüfung im Betrieb (Analytics): Goldmenge aller Spieler je Stufenband pro Woche; steigt sie dauerhaft um mehr als 10 %/Woche, Senken anpassen (nur Werte in `market.json`).

## Zustände
- Angebot im Kontor: `aktiv` ↔ `gesperrt (Laufzeit angehalten)` → `verkauft` (Gold ins Postfach) | `abgelaufen` (Gegenstand ins Postfach) | `zurückgezogen` | `zurückgegeben (Sperre > 14 Tage, Gebühr erstattet)`.
- Kontor je Siedlung: `offen` ↔ `geschlossen (Angriff läuft, nur dieser Server)`; `offen` ↔ `gesperrt (Siedlung erobert, alle Server)`.
- Konto: `aktiv` → (30 Tage ohne Sitzung) `inaktiv` → Rückgaben (a)/(c) und legendäre Klasse erledigt → beim Einloggen `aktiv` + Rückkehr-Meldung.
- Direkthandel: `angefragt` → `offen` → `A bestätigt`/`B bestätigt` → `beide bestätigt (Zusammenfassung)` → `abgeschlossen` | `abgebrochen`.
- Unikat: `bei Spieler` ↔ `beim Händler <Stadt>` ↔ `im Kontor` ↔ `im Postfach`.

## Eingaben
- Händler/Kontor: ProximityPrompt (Touch antippen, E, Gamepad Steuerkreuz oben). Listen mit großen Zeilen, Filter, Kaufen-Knopf; Kauf größerer Beträge (> 10 % des eigenen Golds) mit 1 s Halten bestätigen.
- Direkthandel: Spieler antippen/anklicken → „Handeln“; Gamepad: Spieler fixieren (LT) → Menü.

## Server / Client
- Server allein: alle Preise, Bestände, Gold, Gegenstandsbewegungen; Handel ist ein **atomarer** Schritt (beide Seiten oder keine).
- Client: Anzeige und Anfragen (`BuyFromMerchant`, `SellToMerchant`, `ListItem`, `BuyListing`, `TradeOffer`, `TradeConfirm`). Server prüft Besitz, Menge, Preisgrenzen, Abstand, Stufe, Rate (max. 5 Marktaktionen/s), Gold ≥ Preis.

## Randfälle
- Spieler verlässt während des Direkthandels: Handel abgebrochen, nichts bewegt.
- Zwei Käufer kaufen gleichzeitig dasselbe Angebot oder Unikat (auch auf verschiedenen Servern): genau einer erhält es, der andere bekommt eine Meldung und behält sein Gold (Umsetzung T-0007).
- Server stürzt während eines Handels ab: Kein Gegenstand darf doppelt existieren oder verschwinden (Treuhand-Ablauf, T-0007).
- Unikat beim Händler, Stadt wird angegriffen (Roaming-Event): Unikat bleibt beim Händler (kein Verlust durch Events).
- Käufer steht am Kontor, während das Dorf erobert wird: Laufende Kaufanfrage wird abgelehnt (Gold bleibt), Fenster schließt mit Meldung.
- Verkäufer zieht ein Angebot zurück, während das Kontor gesperrt wird: Wer zuerst beim Server ankommt, gilt; danach ist das Angebot gesperrt.
- Inaktives Konto hat ein Unikat (a) im Kontor eingestellt: Angebote laufen höchstens 72 h, also liegt es nach 30 Tagen im Postfach; Postfach zählt als Besitz, Rückgabe wie oben.
- Unikat (a) wurde nach dem Händlerkauf weitergegeben: Letzter Erwerb ist dann der Handel, nicht der Händlerkauf; es bleibt beim neuen Besitzer.
- Spieler loggt sich ein, während der tägliche Prüflauf sein Konto bearbeitet: Der Prüflauf liest die Aktivität vor jeder Rückgabe neu; Session-Sperre des Profils verhindert gleichzeitiges Schreiben.
- Preisgrenzen verhindern Gold-Verschieben über absurde Preise im Kontor; im Direkthandel bleibt es möglich, ist aber protokolliert.

## Feedback
- Kauf/Verkauf: Münzklang, Goldzahl zählt sichtbar hoch/runter.
- Bestandsfaktor sichtbar: Pfeil neben dem Preis (knapp ↑ / reichlich ↓).
- Unikat beim Händler: Rahmen mit Glanz, Hinweis „Einzelstück“.

## Akzeptanzkriterien
- [ ] Alle Preisformeln und Gebühren in `data/balance/market.json`
- [ ] Händler ohne verkaufte Materialien haben keine dynamische Ware; nach Verkauf von Materialien entsteht Ware im nächsten Takt
- [ ] An Händler verkaufte Unikate bleiben dort, bis ein Spieler sie kauft (auch nach Serverneustart)
- [ ] Direkthandel ist atomar: Test mit Verbindungsabbruch in jeder Phase erzeugt weder Duplikat noch Verlust
- [ ] Wirtschafts-Simulation in `tools/balance/` zeigt Senken zwischen 80 und 90 % der Quellen auf Stufe 50
- [ ] Ein Angebot im Kontor von Siedlung A ist im Kontor von Siedlung B nicht sichtbar, im Kontor von A aber auf allen Servern (Mehrserver-Test)
- [ ] Gesperrtes Kontor: Kaufen, Einstellen und Zurückziehen werden serverseitig abgelehnt; nach der Befreiung sind alle Angebote mit Restlaufzeit wieder da (Test)
- [ ] Nach 30 Tagen Inaktivität (Fake-Zeit): Händler-Unikat (a) liegt wieder beim Händler und der Spieler hat 40 % Grundwert im Postfach; selbst hergestelltes Unikat (b) ist unverändert; Welt-Quest-Item (c) ist an der Ursprungsquelle verfügbar; Rückkehr-Meldung erscheint einmal
- [ ] Frist, Ausgleich und 14-Tage-Grenze für gesperrte Kontore stehen in `data/balance/market.json`
- [ ] Rückgabe nach Inaktivität betrifft nur Registry-Unikate; normale Ausrüstung und Stapelware bleiben unverändert (Test mit Fake-Zeit)
- [ ] Kontor hat 10 Kategorien (Stand `market.json`/`equipment.json` noch 8, siehe Abschnitt Kategorien); jede Ausrüstungsart ist genau einer zugeordnet (Prüfskript)

## Offene Fragen an den Menschen
1. Wie streng: Soll Gold-Verschenken (Handel ohne Gegenwert) erlaubt sein?

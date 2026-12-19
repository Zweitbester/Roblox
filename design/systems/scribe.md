# System: Schreiber – Bücher und Karten (Zutaten und Preise)

> Ticket T-0013 Teil c · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: `crafting.md` (Beruf Schreiber, Runenfolge, Qualität), `classes.md` (Klassenbuch, Lernanteil, Obergrenze 60 %), `skills.md` (Fremd-Skills, Skillbuch), `items.md` (Material, Zwischenprodukte), `market.md` (Grundwerte, Händler, Kontor), `design/tech/feasibility.md` Abschnitt 2 (Karteninhalt)
> Werte: `data/items/books.json`; Preise werden aus Formeln berechnet (`tools/balance/scribe_prices.py`), nicht einzeln gespeichert. Kartografie-Festlegungen (Sichtradius, Ausschnitt, Sichtungen, Fälschen, Kontor-Kategorien; T-0023 / T-0015 a): `data/balance/cartography.json`, Simulation `tools/balance/explore_time.py`.

## Ziel / Spielgefühl
- Wissen weitergeben lohnt sich: Ein Meister verdient mit seinem Können Gold, ein Lernender spart Stunden und zahlt weniger, als die Zeit wert wäre.
- Schreiber sind auf Material angewiesen (Faser, Leder, Schliffstein der passenden Stufe) und auf Meister, die ihre Klassen beherrschen: Spieler brauchen einander (Pillar Handel).
- Karten machen Erkunden handelbar. Eine Karte ersetzt das Erkunden nicht, sie spart es: Ein Spieler zahlt rund die Hälfte der gesparten Zeit.
- Nichts ist ein Zwang: Alle Klassen und Skills bleiben auch ohne Buch erspielbar.

## Material: Papier und Tinte
Keine neuen Materiallinien. **Papier = Faser** (Linie Kräuter), **Tinte = Schliffstein** (Linie Kristalle), Einband = Leder. Alle Zutaten sind Zwischenprodukte aus `items.md`; die Materialstufe steht je Rezept. Zutatenwert = Anzahl × 1,25 × Rohstoffwert der Stufe (`market.md`).

## Rohlinge
| Rohling | Zutaten | Herstellkosten | Händlerpreis | Rezeptstufe |
|---|---|---|---|---|
| Leeres Buch | 1 Faser + 1 Leder (Stufe 1) | 9,6 Gold | **12 Gold** (Herstellkosten × 1,3, unbegrenzt) | 1 (von Anfang an bekannt) |
| Leere Karte | 2 Fasern (Stufe 1) | 9,6 Gold | **12 Gold** (unbegrenzt) | 1 (von Anfang an bekannt) |

- Rohlinge werden **ohne Minispiel** hergestellt (feste 3 s, immer gewöhnlich, Berufs-XP wie Rezeptstufe 1). Rohlinge sind Stapelware (Stapel 99, Kontor-Kategorie „Bücher“).
- Der Buch- und Kartenhändler jeder Siedlung verkauft Rohlinge und den **Stadtplan** seiner Siedlung (siehe unten).

## Klassenbücher
- **Wer schreibt:** ein Schreiber mit der Klasse auf **Rang 10 (Meister)**; die Klasse bestimmt das Buch (`book.class.<klassenId>`). Es gibt 38 Klassenbücher: alle gewöhnlichen, ungewöhnlichen und seltenen Klassen inklusive der Kombinationsklassen dieser Seltenheiten (Annahme). Episch und legendär: kein Buch (`classes.md`).
- **Wer liest:** Mindeststufe 5 / 15 / 30 (gewöhnlich / ungewöhnlich / selten), Lernanteil nach `classes.md` (Buchqualität × Seltenheitsfaktor, höchstens 60 % zusammen mit Training). Das Buch wird beim Lesen verbraucht.
- **Rezept:** je Klassenseltenheit eines (3 Rezepte), Rezeptstufe = Mindeststufe der Klasse. Minispiel Runenfolge, Qualität wie `crafting.md`. **Höchstens Qualität episch**, weil der Schreiber keine Kernrezepte hat. Mangelhaft: kein Buch; Tinte (Schliffstein, Faser) ist verloren, das leere Buch kommt zurück.

| Klassenseltenheit | Rezeptstufe | Materialstufe | Zutaten | Zutatenwert |
|---|---|---|---|---|
| Gewöhnlich | 5 | 1 | 1 leeres Buch, 1 Schliffstein | 14,4 |
| Ungewöhnlich | 15 | 2 | 1 leeres Buch, 2 Schliffsteine, 1 Faser | 33,0 |
| Selten | 30 | 3 | 1 leeres Buch, 4 Schliffsteine, 2 Fasern | 85,8 |

**Grundwert** (gerundet, Gold) `= 1,3 × Zutatenwert + 0,5 × Einnahmen/h(Mindeststufe) × min(60 %, Lernanteil) × Aneignungsbedarf / 150 KP/h`
Gemeint: Materialwert mit Aufschlag plus die Hälfte der Spielzeit, die das Buch dem Leser spart (150 KP/h aus `classes.md`; Einnahmen/h aus `market.md`).

| Klasse ↓ / Buchqualität → | Gewöhnlich | Ungewöhnlich | Selten | Episch | Zutatenanteil (gewöhnlich) |
|---|---|---|---|---|---|
| Gewöhnlich (Lernanteil 20 / 35 / 50 / 60 %*) | 39 | 54 | 70 | 80 | 37 % |
| Ungewöhnlich (17 / 30 / 43 / 55 %) | 114 | 168 | 222 | 272 | 29 % |
| Selten (14 / 25 / 35 / 46 %) | 434 | 688 | 918 | 1 172 | 20 % |

\* Episch auf gewöhnliche Klasse wäre 65 %, die Obergrenze 60 % (`classes.json`) greift. Beobachtung für `classes.md`: Die Spalte 65 % der Lernanteil-Tabelle ist für gewöhnliche Klassen nicht erreichbar.

## Skillbücher
- **Wer schreibt:** ein Schreiber mit der **Klasse, die den Skill als eigenen Skill führt, auf Rang 10**. Hinweis zu `skills.md`: Dort stand „Skill auf Höchstrang“; Klassen-Skills haben keine eigenen Ränge (`class-skills.md`), also gilt Rang 10 der Klasse. Skills einer Pfad- oder Kombinationsklasse, die sie von den Eingängen erbt, schreibt man über die Ursprungsklasse.
- **Lernbar:** Skills, deren Besitzerklasse gewöhnlich, ungewöhnlich oder selten ist: **96 Skills** (40 + 26 + 30). Skills epischer und legendärer Klassen nur per Training bzw. gar nicht (`skills.md`).
- **Wer liest:** wie Klassenbuch (Stufe 5 / 15 / 30 nach Seltenheit der Besitzerklasse), höchstens 2 Fremd-Skills, 200 Anwendungspunkte (`skills.md`).
- Rezept je Besitzerseltenheit (3 Rezepte), gleiche Rezeptstufen wie beim Klassenbuch. Zutaten:

| Seltenheit der Besitzerklasse | Rezeptstufe | Materialstufe | Zutaten | Zutatenwert |
|---|---|---|---|---|
| Gewöhnlich | 5 | 1 | 1 leeres Buch, 1 Schliffstein | 14,4 |
| Ungewöhnlich | 15 | 2 | 1 leeres Buch, 2 Schliffsteine | 25,2 |
| Selten | 30 | 3 | 1 leeres Buch, 3 Schliffsteine | 47,7 |

**Grundwert** `= 1,3 × Zutatenwert + 0,25 × (Wissensanteil des Klassenbuchs gleicher Seltenheit und Qualität)` (ein Skill ist ein Viertel einer Klasse).

| Besitzerklasse ↓ / Buchqualität → | Gewöhnlich | Ungewöhnlich | Selten | Episch | Zutatenanteil (gewöhnlich) |
|---|---|---|---|---|---|
| Gewöhnlich | 24 | 28 | 31 | 34 | 60 % |
| Ungewöhnlich | 50 | 64 | 77 | 90 | 50 % |
| Selten | 143 | 206 | 264 | 327 | 33 % |

## Karten
Eine Karte ist ein Ausschnitt einer Ebene (Raster aus `feasibility.md` 2.1) mit Markierungen (Nest, Hort, Rohstoff, Weg, Gefahr). Der Server erstellt sie aus dem **eigenen Nebelzustand** des Schreibers; er übernimmt nur Markierungen, die der Spieler gesehen hat. Ein Schreiber kann also nur Karten von Ebenen anfertigen, die er selbst erkundet hat.

- **Rezept:** je Thema ein Rezept (10), Rezeptstufe `5 × (Thema − 1) + 3` (3 bis 48). Thema 1 ist von Anfang an bekannt (Stufe 3 ≤ 4), die übrigen lehrt der Berufslehrer: Preis 2 × Grundwert (Format Mittel, gewöhnlich, Ebene `10 × Thema − 5`): 97 / 142 / 216 / 337 / 533 / 852 / 1 372 / 2 219 / 3 599 / 5 846 Gold. Minispiel Runenfolge.
- **Materialstufe** = Thema der Ebene = `ceil(Ebene / 10)` (eine Karte der Ebene 85 braucht also Stufe-9-Tinte; das bindet Karten an den Materialhandel).
- **Formate** (Auswahl beim Herstellen):

| Format | Ausschnitt (Seitenlänge / Fläche der Ebene) | Markierungen höchstens | Zutaten |
|---|---|---|---|
| Klein | 1/4 / 6,25 % | 8 | 1 leere Karte, 1 Schliffstein |
| Mittel | 1/2 / 25 % | 16 | 1 leere Karte, 2 Schliffsteine |
| Groß | 1 / 100 % (ganze Ebene) | 32 (Obergrenze aus `feasibility.md`) | 1 leere Karte, 4 Schliffsteine |

- **Qualität** (Minispiel wie `crafting.md`) bestimmt Genauigkeit und Zahl der Markierungen. Kartenqualität 1–5 entspricht mangelhaft bis episch (keine Karte ist „kein Ergebnis“; die Skala 1–5 in `feasibility.md` bleibt gültig):

| Qualität | Kartenqualität | Anteil der Markierungsgrenze | Lageabweichung (Felder) |
|---|---|---|---|
| Mangelhaft | 1 | 25 % | 2 |
| Gewöhnlich | 2 | 50 % | 1 |
| Ungewöhnlich | 3 | 70 % | 1 |
| Selten | 4 | 85 % | 0 |
| Episch | 5 | 100 % | 0 |

  Markierungen = `aufrunden(Formatgrenze × Anteil)`, z. B. große Karte gewöhnlich 16, episch 32.
- **Grundwert** `= 1,3 × Zutatenwert + 0,5 × Einnahmen/h(Ebene) × (0,5 h × Flächenanteil + 0,1 h × Markierungsgrenze)`. Gemeint: Das Aufdecken einer ganzen Ebene dauert (Annahme) 0,5 h, das Finden einer Markierung 0,1 h (6 min); der Käufer zahlt die Hälfte der gesparten Zeit. Der Wert hängt an der **Grenze**, nicht an der Zahl der echten Markierungen: Der Referenzpreis im Kontor (Median je Vorlage und Qualität) gleicht das aus.

| Ebene | Klein (gew. / episch) | Mittel | Groß | Zutatenanteil Groß | Stadtplan |
|---|---|---|---|---|---|
| 5 | 30 / 40 | 48 / 69 | 91 / 132 | 32 % | 13 |
| 25 | 58 / 85 | 108 / 162 | 221 / 329 | 27 % | 34 |
| 45 | 134 / 206 | 266 / 410 | 565 / 853 | 26 % | 90 |
| 65 | 334 / 525 | 686 / 1 067 | 1 479 / 2 241 | 25 % | 238 |
| 85 | 866 / 1 372 | 1 799 / 2 811 | 3 903 / 5 927 | 25 % | 633 |
| 95 | 1 403 / 2 228 | 2 923 / 4 572 | 6 349 / 9 646 | 24 % | 1 030 |

- **Stadtplan:** Der Buch- und Kartenhändler jeder Siedlung verkauft eine große gewöhnliche Karte seiner Siedlungsebene **ohne Markierungen** (unbegrenzt, Preis = Erkundungswert, Tabelle rechts). Das ist der Boden für Neulinge und ersetzt keine Spielerkarte.
- **Abklingzeit** je Schreiber: 20 s zwischen zwei Karten (gegen Massenherstellung, `feasibility.md` 2.5).

### Kartografie: Festlegungen (T-0015 a, bestätigt in T-0023)
Werte: `data/balance/cartography.json`. Diese Punkte schließen die offenen Fragen aus `feasibility.md` 2.7 und `production/handoffs/T-0014.md`.

| Frage | Festlegung | Begründung |
|---|---|---|
| Einzelstück oder Stapelware | **Karten sind Einzelstücke** im Profil (templateId, Qualität, `contentId`, `copyNo`); „Stapelware“ gilt nur für die Preisgruppe im Kontor. Bücher und Rohlinge bleiben Zähler je Vorlage und Qualität. | Der Inhalt jeder Karte ist eigen; ein Zähler ginge nicht |
| Sichtradius (Basiswert) | **3 Felder** im Kreis um die Figur, ohne Sichtlinie (Wände verdecken nicht), nur bei plausibler Bewegung | `explore_time.py`: Idealweg zum Aufdecken von 95 % einer 64 × 64-Ebene 7 bis 8 Minuten; ein echter Spieler (Wirkungsgrad 30 %) plus 6 Minuten Kämpfe braucht 29 bis 32 Minuten: passt zu den Annahmen 0,5 h je Ebene (`books.json`) |
| Ausschnitt kleiner und mittlerer Karten | Der Client sendet die Ecke `x0, y0` in Feldern. Server prüft: Ganzzahlen, im Raster, **Vielfaches von 4** (`snapCells`), und mindestens **25 %** der Felder des Ausschnitts sind dem Spieler bekannt (sonst „zu wenig erkundet“). Große Karte: keine Ecke | 13 Positionen je Achse bei klein (16 × 16 Felder), 9 bei mittel (32 × 32); ein Raster 32 × 32 funktioniert ebenso |
| Auswahl der Markierungen über der Grenze | Der Server nimmt alle gesehenen Markierungen im Ausschnitt, sortiert nach **Art** (Hort, Nest, Gefahr, Rohstoff, Weg) und dann nach **Aktualität** (`seenAt`, neueste zuerst) und schneidet bei der Markierungsgrenze ab. Der Client darf einzelne Arten ausschließen, nie einzelne Markierungen wählen | wertvollste Auskunft zuerst; Client bleibt unvertrauenswürdig |
| Obergrenze der Sichtungen | **48 je Ebene, 2 000 insgesamt** (höchstens rund 80 KB im Profil); bei Überlauf fällt die älteste Sichtung (`seenAt`) heraus; gleiche Art auf demselben Feld erneuert nur `seenAt` | 48 liegt über der größten Markierungsgrenze (32), die Auswahl hat Spielraum |
| Fertigkeit beim Fälschen (`forged.level`) | = **Berufsstufe Schreiber** (1 bis 50) des Fälschers beim Fälschen. Prüfen („Echtheit prüfen“): Erfolgschance `0,5 + 0,02 × (Stufe des Prüfers − forged.level)`, begrenzt auf 10 bis 95 %, vom Server gewürfelt. Ergebnis wird je Prüfer und Karte gemerkt; neue Prüfung erst nach 5 weiteren Berufsstufen. Kartograf-NPC: Stufe 25, Gebühr 10 % des Grundwerts der Karte (Goldsenke) | keine neue Fertigkeit nötig; Dauerwürfeln ausgeschlossen |
| Kontor-Kategorien | **10 statt 8**: „Bücher“ wird geteilt in `klassenbuecher` (Klassenbücher), `skillbuecher` (Skillbücher, Schriftrollen, Rezepte, leere Bücher) und `karten` (Karten, leere Karten) | Last verteilt (kein heißer Schlüssel in einer Hauptstadt); 350 Schlüssel je Experience (`feasibility.md`) |
- **Kopieren** (Vollversion): Zutaten 50 % (aufgerundet), Minispiel, Qualität höchstens die des Originals; Kopien teilen den Inhalt.
- **Fälschen** (Zutaten, Abklingzeit; Mechanik: `feasibility.md` 2.4): Zutaten ×1,5 (aufgerundet), Abklingzeit 600 s je Fälschung. Händler prüfen die Echtheit nicht und zahlen den normalen Ankaufpreis (25 %); weil die Zutaten (×1,5) höchstens rund 72 % des Grundwerts kosten, der Händler aber nur 25 % zahlt, lohnt sich Fälschen nur im Spielerhandel. Eine gelesene Fälschung kostet nie Gegenstände (D-0008 Punkt 10); Zuwachs an „aus Karten bekannt“ wird bei Entlarvung nicht zurückgenommen.

## Händler und Kontor
- **Buch- & Kartenhändler:** verkauft nur Rohlinge, Stadtplan und Rezepte (über den Berufslehrer-Preis, nicht über den Händler). Kauft Bücher und Karten für **25 % des Grundwerts**, Sättigung wie `market.md` mit Zielbestand 5 je Vorlage; er verkauft sie **nicht** weiter (keine NPC-Konkurrenz zu Schreibern; angekaufte Ware verfällt mit 5 %/h). Er ist der Bodenpreis für Schreiber.
- **Kontor:** Kategorien `klassenbuecher`, `skillbuecher`, `karten` (Teilung der früheren Kategorie „Bücher“, T-0015 a). Bücher sind Stapelware (Vorlage `book.class.<id>`, `book.skill.<id>` plus Qualität), Karten sind Einzelstücke mit `contentId` (Vorlage `map.<Ebene>.<Format>` plus Qualität bildet nur die Preisgruppe). Referenzpreis: Median je Vorlage und Qualität (`market.md`), ohne Verkäufe Grundwert. Preisgrenzen 0,2× bis 20×.
- Spielerpreise werden frei gesetzt; der Grundwert ist Orientierung und Quelle der Händler-Ankaufspreise.

## Wirtschaftsprüfung
- Zutatenanteil am Grundwert (gewöhnliche Qualität): Bücher 20–60 %, Karten 24–48 %; Regel im Prüfskript: 15–77 % (Obergrenze folgt aus dem Aufschlag 1,3: Herstellung ist nie Verlustgeschäft, wenn man zum Grundwert verkauft).
- Beim Händler verkauft ein Schreiber zu 25 % des Grundwerts: bei Mindestqualität also immer unter Herstellkosten. Wer Gewinn will, verkauft an Spieler. Das gewünschte Verhalten.
- Goldsenken: Verkaufssteuer und Einstellgebühr im Kontor (`market.md`), Materialverbrauch, Lehrer für Rezepte (`recipesTeachers`). Neue Senke durch Bücher ist klein (rund 1 % der Senken, Schätzung); keine Änderung an `market.json` → `economy` nötig.
- Analytics (Playtest): tatsächliche Kontor-Medianpreise je Buchart im Verhältnis zum Grundwert (Ziel 0,7–2×); Zeit zum Aufdecken einer Ebene (Annahme 0,5 h, Simulation mit Sichtradius 3: 29 bis 32 min; im Playtest mit dem Basisradius messen und bei Abweichung über 20 % den Radius anpassen); Markierungen je gefertigter Karte.

## Zustände
Buch/Karte: `Rohling` → (Schreiben) → `fertig (Qualität)` → `gelesen (verbraucht)` | `verkauft`. Karteninhalt: unveränderlich nach Erstellung (`feasibility.md`). Schreibsitzung: wie `crafting.md` (bereit → läuft → abgeschlossen | abgebrochen | verfallen).

## Eingaben
Schreibpult: Rezept wählen (Klasse oder Skill aus der Liste der eigenen Meisterklassen; bei Karten Ebene und Format), Zutatenanzeige mit „fehlt“-Markierung, Minispiel Runenfolge (Touch / Maus / Gamepad wie `crafting.md`), Ruhiger Modus möglich (immer gewöhnlich). Lesen: Buch antippen/klicken, Bestätigung mit Haltedauer.

## Server und Client
- Server allein: Prüfung Klasse Rang 10 und Skill-Besitz, Zutaten, Station, Qualität (Runenfolge wie `crafting.md`), Kartenerstellung aus dem Nebelzustand, Preise, Lesen und Verbrauch, Lernanteil.
- Client: Anzeige und Anfragen (`CraftStart` mit `bookKind`/`classId` bzw. `skillId` oder `layer`+`format`; `ReadBook(itemId)`). Der Client sendet nie Qualität, Preis oder Markierungen.

## Randfälle
- Schreiber verliert die Klasse (Kombination verbraucht sie): Rezept bleibt bekannt, Herstellen dieses Buchs gesperrt; fertige Bücher bleiben gültig.
- Karte einer Ebene, die der Schreiber nicht (ausreichend) erkundet hat: Format Mittel/Groß nur, soweit Felder bekannt sind; unbekannte Felder bleiben in der Karte unaufgedeckt, Preis nach Formel unverändert (Referenzpreis gleicht aus).
- Leeres Buch/Leere Karte fehlt: Herstellen gesperrt, Anzeige nennt den Buch- und Kartenhändler.
- Lernender besitzt das Buch einer Klasse, die er kennt: Lesen gesperrt (`classes.md`). Lernender hat schon 2 Fremd-Skills: Lesen eines Skillbuchs gesperrt.
- Mangelhaftes Ergebnis: kein Buch, leeres Buch zurück; die Karte wird dagegen mit Qualität 1 erstellt.
- Inaktivität: Bücher und Karten sind Stapelware, nie betroffen (`market.md`).
- Server fährt während der Sitzung herunter: wie `crafting.md` (Zutaten reserviert, nicht verbraucht).

## Akzeptanzkriterien
- [ ] 38 Klassenbuch- und 96 Skillbuch-Vorlagen, nur für gewöhnliche bis seltene Besitzerklassen (Prüfskript)
- [ ] Rezeptstufe, Materialstufe und Zutaten je Seltenheit und je Kartenformat in `data/items/books.json`; Preise aus Formeln (`scribe_prices.py`)
- [ ] Zutatenanteil 15–77 % des Grundwerts bei Büchern und bei Karten aller 100 Ebenen, Preis steigt mit Qualität (Prüfskript)
- [ ] Schreiber kann nur Bücher von Klassen schreiben, die er auf Rang 10 hat (Server-Test)
- [ ] Buchqualität höchstens episch; mangelhaft ergibt kein Buch, aber das leere Buch zurück (Test)
- [ ] Händler verkauft keine fertigen Bücher/Karten, kauft sie zu 25 % (Test)
- [ ] Karte enthält nie mehr als 32 Markierungen und nie mehr, als der Spieler gesehen hat (Test)

## Offene Fragen an den Menschen
Keine. Annahmen (Playtest prüfen): 150 KP/h, 0,5 h zum Aufdecken einer Ebene, 0,1 h je Markierung, Aufschlag 1,3, Wertanteil 50 %; Besitzerklasse Rang 10 für Skillbücher.
Nicht Teil dieser Spec: **Rezept-Schriftrollen** (Schreiber kopiert bekannte Rezepte, `crafting.md`): Preis wäre 2 × Grundwert des Gegenstands; Folge-Ticket, falls gewünscht.

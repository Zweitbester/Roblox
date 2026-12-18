# Machbarkeitsstudie: dynamischer Markt, Kartografie, Klassen-Seltenheit, Monster-Roaming

> Tickets T-0007 (Erstfassung), T-0010 (Angleichung an D-0008/D-0009, Grenzwerte geprüft), T-0013 b (Anwärterliste mit Verfall, 5.3) und T-0014 a (Kartenwerte, 2.7; Profilmigration, Abschnitt 6) · Verantwortlich: systems-programmer · Stand 2026-12-18
> Grundlage: R-0001 (`production/requests/R-0001-fantasywelt.md`), D-0007, D-0008, D-0009, `design/tech/architecture.md`, `design/tech/roblox-limits-docs.md` (Doku-Auszug vom 2026-12-18), `CLAUDE.md`.
> Spieldesign-Zahlen (Preise, Lernanteile, Wachstumsraten, Respawn-Zeiten) stehen in `design/systems/*.md`. Hier stehen nur Technik, Grenzen, Aufwand und Risiken.

## Kurzfassung

| # | System | Bewertung | Aufwand MVP | Aufwand Vollversion | Playtest Mensch (gesamt) |
|---|---|---|---|---|---|
| – | Gemeinsame Bausteine (Abschnitt 6: Spielerdaten, Item-Registry, Remote-Gateway, Regionen) | umsetzbar | M (2–3 PW) | – | ca. 3 h |
| 1 | Dynamischer Händler-Bestand, Handelskontor je Siedlung (35) + Tracking besonderer Items | umsetzbar mit Einschränkungen | L (4–5 PW) *(vorher 3–4)* | XL (6–7 PW) *(vorher L, 5–6)* | ca. 10–13 h, davon ca. 4 h mit mehreren Live-Servern *(vorher 8–10 / 3)* |
| 2 | Kartografie: Fog of War, Karten erstellen, verkaufen, fälschen | umsetzbar mit Einschränkungen | M (2–3 PW) | L (4–5 PW) | ca. 5–6 h |
| 3 | Klassen-Seltenheit, Kombination, Weitergabe per Buch/Training (ohne Legendäre, siehe 5) | umsetzbar | M (2 PW) | M (3 PW) | ca. 5 h (ohne Balancing) |
| 4 | Monster-Roaming: Brutstätten, Entwicklung, Gebiete, Stadtangriffe, Dörfer erobern/befreien, Gilden-Aufträge | umsetzbar mit Einschränkungen | XL (6–7 PW) *(vorher L, 5–6)* | XL (12–14 PW) *(vorher 10–12)* | ca. 14–18 h, davon ca. 5 h mit mehreren Live-Servern *(vorher 12–15 / 4)* |
| 5 | **Neu:** Weltzustand für alle Server: Themen-Tor mit Boss-Respawn, weltweit einmalige legendäre Klassen mit Anwärterliste, Inaktivitätsablauf (30 Tage) | umsetzbar mit Einschränkungen | M (2–3 PW) | L (3–4 PW) | ca. 6–8 h, davon ca. 3 h mit mehreren Live-Servern |

**Gesamt (Mittelwerte):** MVP ca. 16 PW → ca. 20 PW, Vollversion ca. 24 PW → ca. 31 PW (jeweils inklusive Bausteine). Ursache der Mehrkosten: Kontor je Siedlung statt Auktionshaus, Dörfer als Weltzustand, Legendäre mit Anwärterliste und Inaktivitäts-Sweeper. Das Themen-Tor selbst ist billig (Abschnitt 5.2). Nicht enthalten: Boss-Kampf, Raid-Skalierung und NPC-Steuerung (gameplay-programmer).

**Aufwandsskala:** S ≤ 1 Personenwoche (PW), M 1–3 PW, L 3–6 PW, XL > 6 PW. Eine PW meint die Arbeit des KI-Teams für Code, Tests, Doku und Review (Programmierung ohne Inhalte wie Modelle, Animationen oder Balancing-Tabellen). Die Durchlaufzeit hängt vor allem an den Playtest-Runden des Menschen. Die Playtest-Stunden sind Schätzungen für alle Runden bis zur Abnahme.

**Haupteinschränkung bei 1, 2, 4 und 5:** Roblox hat keine durchgehende, gemeinsame Welt. Jeder Server hat seine eigene Kopie. Alles, was „weltweit“ gelten soll (Händler-Bestand, Kontor-Angebote, Gebietsbesitz der Monster, Besitz einzigartiger Items, Themen-Tor, legendäre Klassen, Dorf-Zustand), liegt in den Cloud-Diensten (DataStore, MemoryStore). Die Server gleichen sich mit Verzögerung ab (Sekunden bis etwa eine Minute). Es gibt keine Transaktionen über mehrere Datensätze hinweg. Das ist lösbar, verlangt aber sauberes Datendesign. Die Lösungen dafür stehen unten.

## Roblox-Grenzen, auf die sich die Bewertung stützt

**Geprüft am 2026-12-18** gegen die offiziellen Creator Docs. Der Abruf steht in `design/tech/roblox-limits-docs.md` (DataStore-Limits, DataStore-Versionierung, MemoryStore, Streaming; die Seiten zu MessagingService und Teleport nennen keine Zahlen). Status je Zeile: „geprüft 2026-12-18“ = Wert in der Doku bestätigt; „korrigiert“ = Wert wich ab und wurde geändert; „Annahme, prüfen“ = nicht in der Doku gefunden, bleibt unbestätigt. Hängt eine tragende Entscheidung an einer Annahme, steht das in der letzten Spalte.

Doku-Seiten (Zuordnung: L1–L5, L26, L30–L32 [DS]; L6, L7, L27 [DSV]; L10–L13 [MS]; L14–L18 [MSG]; L21 [TP]; L22 [STR]; L23 [NO]; L29 [SEC]):
- [DS] Data stores – Error codes and limits: `https://create.roblox.com/docs/cloud-services/data-stores/error-codes-and-limits`
- [DSV] Data stores – Versioning, listing and caching: `https://create.roblox.com/docs/cloud-services/data-stores/versioning-listing-and-caching`
- [MS] Memory stores (Abschnitt Limits): `https://create.roblox.com/docs/cloud-services/memory-stores`
- [MSG] Cross-server messaging: `https://create.roblox.com/docs/cloud-services/cross-server-messaging`
- [TP] Teleport between places: `https://create.roblox.com/docs/projects/teleport`
- [STR] Instance streaming: `https://create.roblox.com/docs/workspace/streaming`
- [NO] Network ownership: `https://create.roblox.com/docs/physics/network-ownership`
- [SEC] Security tactics and cheat mitigation: `https://create.roblox.com/docs/scripting/security/security-tactics`

| ID | Grenze | Wert | Status / Wirkung |
|---|---|---|---|
| L1 | Größe eines DataStore-Werts je Schlüssel | 4 MB (4.194.304 Bytes, serialisiert), Fehler 105 | geprüft 2026-12-18 |
| L2 | Länge von Schlüssel- und DataStore-Namen (und Scope) | je 50 Zeichen | geprüft 2026-12-18 |
| L3 | DataStore-Anfragen je Server und Minute | Standard: Lesen, Schreiben, Entfernen je **60 + 40 × Spieler**; Auflisten (`ListKeysAsync`) **5 + 2 × Spieler**. Ordered DataStore: Lesen 60 + 40 × Spieler, Schreiben/Entfernen 30 + 5 × Spieler, Auflisten 5 + 2 × Spieler. Ob `GetSortedAsync` unter „Lesen“ oder „Auflisten“ zählt, ist im Auszug nicht klar: im Zweifel mit 5 + 2 × Spieler rechnen. | **korrigiert** (vorher Schreiben 60 + 10 × Spieler, `GetSortedAsync` 5 + 2). Schreiben ist 4-mal so großzügig wie gerechnet. Keine Bewertung ändert sich. |
| L4 | Schreibabstand auf denselben Schlüssel | 6 s (konservativ weiterverwendet) | Annahme, prüfen: im Doku-Auszug nicht mehr genannt, dort zählt nur der Durchsatz (L5). Wirkung: Kontor-Buckets (Abschnitt 1.7) und `legendary` (5.3) sind so entworfen, dass sie auch bei 6 s tragen. Im Mehrserver-Test messen. |
| L5 | Durchsatz je Schlüssel (experienceweit, gleitend 60 s) | Lesen 25 MB/min, Schreiben 4 MB/min. Jede Anfrage wird auf volle KB aufgerundet (ein 100-Byte-Schreiben zählt 1 KB). | geprüft 2026-12-18; Zusatz „aufrunden“ neu. Rechnungen in 4.2, 1.7 und 5.1 unverändert tragfähig. |
| L6 | Cache von `GetAsync` | 4 s; `UseCache = false` umgeht ihn; Lesen aus dem Cache zählt nicht gegen die Limits | geprüft 2026-12-18 (Zusatz neu) |
| L7 | Versionen | Backup-Version beim ersten Schreiben je Schlüssel und UTC-Stunde; alte Versionen verfallen 30 Tage nach dem Überschreiben, die neueste nie | geprüft 2026-12-18 (präzisiert) |
| L8 | Gesamtspeicher je Experience | **500 MB + 1 MB je Lifetime-User** (komprimiert, nur neueste Version) | **korrigiert** (vorher Annahme 100 MB + 1 MB). Speicherrisiko in 1.5 und 2.5 sinkt. |
| L9 | Atomarität | `UpdateAsync` ist atomar je Schlüssel. Der Callback kann mehrfach laufen und darf nicht yielden. Keine Transaktion über mehrere Schlüssel. | **geprüft 2026-12-18** (T-0016) gegen die Referenz `GlobalDataStore:UpdateAsync` (creator-docs): Schreibt ein anderer Server dazwischen, läuft der Callback erneut, bis gespeichert ist oder er `nil` liefert; `nil` bricht ab; der Callback darf nicht yielden; zurückgegebene UserIds und Metadaten ersetzen die alten. „Keine Transaktion über mehrere Schlüssel“: es gibt keine solche API (Folgerung, keine Doku-Aussage). |
| L10 | MemoryStore-Speicher (experienceweit) | **64 KB + 1,2 KB × gleichzeitige Nutzer**; sinkt erst 8 Tage nach Verlassen der Nutzer | **korrigiert** (vorher 1 KB). Geringfügig besser; 10 Spieler = 76 KB. |
| L11 | MemoryStore-Anfragen (experienceweit) | **1000 + 120 × gleichzeitige Nutzer** Request-Einheiten (RU) pro Minute; Struktur (SortedMap/Queue): max. 1.000.000 Einträge, 100 MB, 100.000 RU/min; Partition ca. 30.000 RU/min (Schätzung der Doku); HashMap-Schlüssel ca. 5.000 Schreib-RU und 15.000 Lese-RU je Minute (Schätzung der Doku) | **korrigiert** (vorher 100 je Nutzer). Wie viele RU ein Aufruf kostet, steht nicht im Auszug: Annahme 1 RU je angefangenes KB. Rechnung 1.2 neu. |
| L12 | MemoryStore-Einträge | Wert max. 32 KB; Ablaufzeit Standard und Maximum 45 Tage (3.888.000 s); Schlüssellänge max. 128 Zeichen | Wert und Ablaufzeit geprüft 2026-12-18; Schlüssellänge Annahme, prüfen (bei uns unkritisch) |
| L13 | MemoryStore ist für kurzlebige, schnelle Daten gedacht | kein Ersatz für dauerhafte Speicherung | Grundsatz, keine Zahl; gilt weiter |
| L14 | MessagingService-Nachricht | max. 1 KB | Annahme, prüfen (Doku-Seite nennt keine Zahlen) |
| L15 | Senden je Server | 600 + 240 × Spieler pro Minute | Annahme, prüfen |
| L16 | Empfang | je Thema 40 + 80 × Server pro Minute; für die ganze Experience 400 + 200 × Server pro Minute | Annahme, prüfen |
| L17 | Abos je Server | 20 + 8 × Spieler | Annahme, prüfen |
| L18 | Zustellung | „best effort“: nicht garantiert, Reihenfolge nicht garantiert | Annahme, prüfen. Wirkung: Der Entwurf nutzt MessagingService nur als Hinweis, mit Polling-Fallback (alle Systeme). |
| L19 | Reichweite | DataStore, MemoryStore und MessagingService gelten für alle Places einer Experience | Annahme, prüfen. **Tragende Annahme** für die Aufteilung in 11 Places (D-0008 Punkt 15) und für das Themen-Tor. |
| L20 | Spieler je Server | bis 100 einstellbar; höhere Obergrenzen nur in Sonderfällen | Annahme, prüfen. Raid-Größe 20 (D-0009) liegt weit darunter. |
| L21 | Daten beim Teleport | Teleport-Daten laufen über den Client und sind nicht vertrauenswürdig | Annahme, prüfen (Teleport-Seite nennt keine Zahlen) |
| L22 | Streaming | Mit `StreamingEnabled` bekommt der Client nur Teile in der Nähe des Spielers, der Server hat immer alles. `StreamingTargetRadius` Standard 1024 Studs, `StreamingMinRadius` Standard 64 Studs. | Radien geprüft 2026-12-18; Verhalten (Server hat alles) Annahme, prüfen |
| L23 | Physik-Besitz | Der Server kann den Besitz mit `SetNetworkOwner(nil)` erzwingen. Sonst geht die Physik nahe eines Spielers an dessen Client. | Annahme, prüfen (Seite nicht abgerufen) |
| L24 | Aktive NPCs je Server | etwa 100–300 einfache NPCs (eigene Steuerung, Logik mit 5–10 Hz) | Annahme, prüfen (mit MicroProfiler messen) |
| L25 | Wegfindung | `PathfindingService:ComputeAsync` ist teuer. Pfade cachen oder Wegpunkt-Netze nutzen. | Annahme, prüfen |
| L26 | DataStore in Studio | nur bei veröffentlichtem Place mit „Enable Studio Access to API Services“. Im Run-Modus von Studio gelten niedrigere statische Limits; beim Serverstart gibt es einen einmaligen Burst. Mehrere Server lassen sich nur live sinnvoll testen. | Run-Modus-Limits und Burst geprüft 2026-12-18; Studio-Zugriff und Mehrserver-Test Annahme, prüfen |
| L27 | Binärdaten | Der DataStore unterstützt den Luau-Typ `buffer`. `inf`, `-inf` und `nan` dürfen nicht gespeichert werden. | **korrigiert/geklärt:** `buffer` direkt speichern, kein Base64-Umweg nötig (Speicherbedarf der Fog-Bitfelder sinkt um ein Viertel). Zählweise gegen L1 nicht angegeben: Annahme, prüfen. |
| L28 | Löschanfragen (Recht auf Vergessenwerden) | Roblox leitet Löschanfragen an die Ersteller weiter. Gespeicherte Nutzer-IDs müssen auffindbar und löschbar sein. | Annahme, prüfen. Neu betroffen: Presence-Speicher und `legendary` (5.3, 5.6). |
| L29 | Remotes | Clients können jede Remote mit beliebigen Werten aufrufen. Prüfungen gehören auf den Server. | Annahme, prüfen (Sicherheitsseite nicht abgerufen; fachlich unstrittig) |
| L30 | Warteschlange je DataStore-Anfragetyp | max. 30 wartende Anfragen, sonst Fehler 301–306 | geprüft 2026-12-18 (neu). Wirkung: Massen-Sweeps (5.6) und Kontor-Rückgabe (1.7) müssen drosseln statt zu stapeln. |
| L31 | Experience-weite DataStore-Limits je Minute (inklusive Open Cloud) | Lesen 300 + 40 × CU, Schreiben 300 + 20 × CU, Auflisten 300 + 2 × CU, Entfernen 300 + 40 × CU; Ordered DataStore identisch. CU = gleichzeitige Nutzer (Annahme zur Abkürzung im Auszug). | geprüft 2026-12-18 (neu). In T-0007 fehlte diese Grenze. Rechnung 5.1 neu. |
| L32 | Form der Daten | JSON-Tiefe max. 400; Metadaten: Schlüssel 50, Wert 250, gesamt 300 Zeichen; Ordered-Seitengröße 1–100 | geprüft 2026-12-18 (neu) |

---

## 0. Gemeinsame Voraussetzung: Aufteilung der 100 Ebenen auf Places

Diese Entscheidung betrifft alle Systeme. Sie ist getroffen (D-0008 Punkt 15: ein Place je Thema plus Hub, 11 Places).

| Variante | Vorteil | Nachteil |
|---|---|---|
| A: ein Place mit allen 100 Ebenen | ein Server = ganze Welt, einfache Logik | Speicher und Part-Zahl sehr hoch; Spieler verteilen sich dünn; Streaming ist Pflicht |
| **B: ein Place je Thema (10 Places, je 10 Ebenen) plus Hub** (entschieden, D-0008) | handliche Server, Spieler ähnlicher Stufe treffen sich, Ladezeiten klein | Wechsel per `TeleportService`; Spielerdaten müssen sauber übergeben werden (L21) |
| C: ein Place je Ebene | kleinste Server | 100 Places zu pflegen, leere Server, viele Teleports |

Entscheidung **B**. DataStore, MemoryStore und MessagingService gelten für alle Places (L19). Der gemeinsame Weltzustand funktioniert also auch über Places hinweg. Beim Teleport wird der Spielstand vorher gespeichert und die Session-Sperre freigegeben. Der Ziel-Server lädt ihn neu. Der Weg ins nächste Thema (Themen-Tor, Hauptstadt-Portal) ist ein solcher Teleport; die Freigabe prüft der Quell-Server gegen Weltzustand und Profil (Abschnitt 5.2). Teleport-Daten sind nur ein Hinweis und keine Quelle für Spielstand (L21). StreamingEnabled ist in allen Places an (L22).

---

## 1. Dynamischer Händler-Bestand und Tracking besonderer Items

**Bewertung: umsetzbar mit Einschränkungen.**
**Aufwand:** MVP L (4–5 PW), Vollversion XL (6–7 PW), Playtest Mensch ca. 10–13 h, davon ca. 4 h mit mehreren Live-Servern einer privaten Test-Experience. Neu gegenüber T-0007: Handelskontor je Siedlung (35 getrennte Märkte, Sperre bei Eroberung), Direkthandel, Inaktivitätsablauf (Abschnitt 5.6). Das Auktionshaus mit Escrow entfällt (nur Sofortkauf, D-0008 Punkt 6).
**Einschränkungen:** Der Bestand ist experienceweit, aber nur *nach und nach* gleich (Anzeige bis ca. 60 s alt). Einzigartige Items können nie doppelt existieren. Ein Besitzwechsel braucht aber pro Vorgang eine Cloud-Anfrage und kann bei Ausfällen ein paar Sekunden dauern.

### 1.1 Item-Klassen (Voraussetzung)
Ohne diese Trennung wird das Tracking zu teuer:

| Klasse | Beispiel | Speicherung | Eindeutige ID |
|---|---|---|---|
| Stapelbar | Erze, Kräuter, Tränke | Zähler im Spielerprofil: `{ [itemId] = anzahl }` | nein |
| Einzelstück | hergestellte Ausrüstung mit Qualität | Eintrag im Spielerprofil `{ templateId, quality, affixes }` | nur lokal im Profil |
| **Besonders** | benannte/legendäre Items, Boss-Beute, Karten-Originale (System 2) | **zentrale Registry** + Verweis im Profil | ja, GUID von `HttpService:GenerateGUID(false)` |

Nur die Klasse „Besonders“ wird experienceweit verfolgt. Wie viele besondere Items es gibt, muss das Design begrenzen (Annahme: höchstens einige Tausend).

### 1.2 Händler-Bestand abhängig von verkauften Materialien
**Modell (je Siedlung, nicht pro Server; 35 Siedlungen = 10 Hauptstädte + 25 Dörfer):**
- `materialPool[materialId]`: Spieler verkaufen Materialien → Zähler steigt.
- Wirtschaftstakt (z. B. alle 5 min, Wert in `data/balance/`): Der Händler „stellt her“. Er wandelt Pool-Material nach denselben Rezepten wie im Crafting (T-0005) in Waren um. Daraus entsteht `stock[productId]` mit Obergrenze. Ein Teil des Pools verfällt (Abfluss), damit nichts unbegrenzt wächst.
- Der Preis hängt vom Bestand ab (Formel in T-0005).
- Diese Umrechnung ist eine **reine Funktion** `EconomyRules.tick(state, dt, recipes, balance) -> state`. Sie lässt sich im Studio-TestRunner testen.

**Datenhaltung:**

| Daten | Speicher | Begründung |
|---|---|---|
| Siedlungs-Bestand (Pool + Waren), aktuell | MemoryStore HashMap, ein Schlüssel je **aktive** Siedlung (mit Ablaufzeit 10 min, erneuert solange ein Server dort Spieler hat) | schnell, atomare `UpdateAsync`. Wert höchstens 2 KB (Wert-Grenze 32 KB, L12; Gesamtspeicher bei wenig Spielern nur 64 KB + 1,2 KB je Spieler, L10). Nicht alle 35 Siedlungen dauerhaft: 35 × 3 KB = 105 KB überstiege die Quote bei bis zu ca. 34 Spielern. |
| Siedlungs-Bestand, dauerhaft | DataStore `Economy`, Schlüssel `settlement/<id>` (35) | Sicherung alle 5 min durch *einen* gewählten Server (Leader-Sperre, Abschnitt 6), nur geänderte Siedlungen. Ein inaktiver Bestand wird aus dem DataStore geladen und rechnet die verpassten Takte mit `EconomyRules.tick` nach. MemoryStore ist nicht dauerhaft (L13). |
| Verkäufe/Käufe eines Servers | lokal im Server gesammelt | alle 30–60 s als Delta in einer einzigen `UpdateAsync` je Siedlung eintragen |

**Überverkauf verhindern:** Für knappe Waren holt sich ein Server ein Kontingent („Lease“). Er zieht zum Beispiel 5 Einheiten atomar ab und verkauft sie lokal. Unverkauftes gibt er beim nächsten Abgleich oder bei `BindToClose` zurück. Stürzt ein Server ab, gehen höchstens die geliehenen Einheiten verloren. Das ist für Ware ohne ID vertretbar.

**Rechnung zu den Kontingenten (neu gerechnet mit den geprüften Werten L3, L10, L11, L31):**
- 1000 gleichzeitige Spieler, 50 Server: Ein Server (ein Place) hat höchstens 4 Siedlungen (Hauptstadt + 3 Dörfer). Rechnung: 50 Server × 4 Siedlungen × 2 Abgleiche/min = 400 Updates/min im ungünstigsten Fall. Erlaubt sind 1000 + 120 × 1000 = **121.000** RU/min (L11, vorher 101.000) → 0,3 %. Alle 50 Server auf derselben Siedlung: 100 Updates/min auf einem HashMap-Schlüssel, bei 1–3 RU je Update 100–300 RU/min gegen ca. 5.000 (L11, Schätzung der Doku) → unkritisch.
- 10 Spieler auf 1 Server: höchstens 4 × 2 = 8 Updates/min. Erlaubt sind 1000 + 1200 = 2200 RU/min → unkritisch. Knapp bleibt der **Speicher**: 64 + 12 = **76 KB** (L10, vorher 74 KB). Mit höchstens 2 KB je aktive Siedlung und höchstens einer aktiven Siedlung je Spieler gilt 2 × n + 5 ≤ 64 + 1,2 × n für alle n ≤ 73, also auch bei allen 35 Siedlungen aktiv. Bei einem Quotenfehler beim Schreiben fällt der Server auf den DataStore zurück (Abschnitt 1.5).
- DataStore-Sicherung: höchstens 35 Schreibvorgänge alle 5 min durch den Leader (nur geänderte Siedlungen), also unter 7 je Minute. Erlaubt sind je Server 60 + 40 × Spieler (L3) und experienceweit 300 + 20 × CU (L31) → unkritisch.

### 1.3 Besondere Items: Tracking, Besitzkette, Duplikat-Schutz
**Registry** (DataStore `UniqueItems`, Schlüssel = GUID, unter 50 Zeichen, L2):
```
{ v = 1, uid, templateId, createdAt, origin = "boss:<id>" | "craft:<userId>",
  owner = { kind = "player" | "vendor" | "kontor" | "mailbox" | "destroyed", id = "<userId|vendorId|kontorId>" },
  acquired = { via = "vendor" | "trade" | "kontor" | "craft" | "drop", from = "<vendorId|userId>"? },  -- letzter Erwerb (Inaktivität, 5.6)
  worldQuest = false | { source = "<Ursprungsquelle>" },                                               -- Welt-Quest-Item (5.6)
  location = { place = "<theme>", city = "<id>"? },
  rev = <Zähler>, history = { letzte 20 Besitzwechsel: { t, from, to, reason } } }
```
- **Die Registry ist die Wahrheit über den Besitz.** Das Spielerprofil enthält nur einen Verweis (Cache).
- **Besitzwechsel = Vergleichen und Tauschen in einem Schritt:** `UpdateAsync` auf den Item-Schlüssel, Abbruch wenn `owner` nicht dem erwarteten Besitzer entspricht (L9). So kann ein Item nie zwei Besitzer haben, auch wenn zwei Server gleichzeitig verkaufen oder kaufen.
- **Reihenfolge beim Verkauf an einen Händler:** (1) Registry von Spieler auf Händler umstellen. (2) Den Verweis aus dem Profil im Server-Speicher entfernen. (3) Das Profil wird beim nächsten Autosave gespeichert. Stürzt der Server zwischen (1) und (3) ab, steht im Profil noch der Verweis. Beim nächsten Laden gleicht der Server alle Verweise mit der Registry ab und entfernt den fremden Verweis. Ergebnis: höchstens kurz eine falsche Anzeige, nie ein Duplikat.
- **Händler behält das Item, bis ein Spieler es kauft:** Der Index je Händler (höchstens 20 Unikate, `market.md`) liegt im DataStore (`vendorIndex/<id>`, ca. 1 KB) und ist die Wahrheit. Ein MemoryStore-Abbild gibt es nur für Händler aktiver Siedlungen (Speicherquote, L10). Der Index lässt sich jederzeit aus der Registry neu aufbauen (`ListKeysAsync`, langsam, L3). Kauf: Registry von Händler auf Spieler umstellen (Vergleichen und Tauschen). Wer zweiter ist, bekommt „bereits verkauft“.
- **„Ob und wo“:** Jedes besondere Item hat jederzeit `owner` und `location`. Abfragen wie „Wo ist das Schwert X?“ beantwortet der Server mit einem Registry-Lesezugriff. Eine Gesamtliste aller Items liefert `ListKeysAsync` im Hintergrund oder ein Index-Schlüssel. Sie ist für Admin-Werkzeuge oder ein Gerüchte-Brett gedacht.
- **Begrenzung:** Höchstens 20 besondere Items je Händler (`market.md`); ist er voll, kauft er keine weiteren an (klare Meldung). Rückgaben aus inaktiven Konten zählen nicht gegen die Grenze (5.6), darum bleibt der Bestand durch die Zahl inaktiver Spieler begrenzt.
- **Direkthandel** (`market.md`, D-0008 Punkt 7): beide Spieler stehen auf **demselben Server**, beide Profile sind dort gesperrt. Beide bestätigen; der Server tauscht im Speicher und schreibt für Unikate je einen Vergleichen-und-Tauschen-Schritt auf der Registry (Reihenfolge wie beim Händlerverkauf, mit Handels-Journal). Kein Mehrserver-Fall.
- **Postfach** (`mailbox/<userId>`, DataStore): Gold, Waren und Meldungen für abwesende Spieler. Der Server schreibt nie direkt in das gesperrte Profil eines anderen Spielers, sondern legt einen Eintrag mit `tradeId` an, den dessen eigene Sitzung mit `UpdateAsync` abholt (idempotent über `tradeId`). Unikate im Postfach haben `owner.kind = "mailbox"` und gelten als Besitz des Empfängers.

### 1.4 Server-Autorität und Anti-Exploit
- Der Client sendet nur Absichten: `Vendor.Sell(vendorId, slotIndex, amount)`, `Vendor.Buy(vendorId, offerId, amount)`. Der Server prüft:
  - Typen
  - ganze Zahl im erlaubten Bereich
  - der Slot gehört dem Spieler
  - Abstand zum Händler ≤ Interaktionsradius (aus `data/balance/`)
  - Rate-Limit pro Spieler
  - genug Gold
- Preise berechnet nur der Server. Was der Client anzeigt, ist nur ein Hinweis, und der Kauf läuft zum Serverpreis.
- Klassische Duplikate (Absturz während Handel oder Speichern, gleichzeitig auf zwei Servern eingeloggt) verhindern: Session-Sperre im Spielerprofil, Registry mit Vergleichen und Tauschen, Handels-Journal mit `tradeId` (beim Laden anwenden oder zurückrollen).

### 1.5 Risiken
| Risiko | Minderung |
|---|---|
| Ausfall, Drosselung oder Quotenfehler von MemoryStore | Fallback: Server liest und schreibt den Siedlungsbestand direkt im DataStore (seltener, alle 30–60 s) oder verkauft aus einem lokalen Kontingent und gleicht später ab; Anzeige „Bestand wird aktualisiert“ |
| Gleichzeitige Schreibzugriffe auf beliebte Händler-Schlüssel (L4, 6 s, Annahme) | Deltas gesammelt schreiben; Händlerindex klein halten; Kontor in Buckets teilen (1.7) |
| Inflation/Deflation durch Spieler-Absprachen | Pool-Abfluss, Bestandsobergrenze, Preisformel (T-0005); Kennzahlen protokollieren |
| Besondere Items verschwinden in inaktiven Konten | entschieden (D-0008 Punkt 9, D-0009 Punkt 4): Ablauf nach 30 Tagen in Abschnitt 5.6 |
| Löschanfragen (L28) | Nutzer-IDs stehen nur in `owner` und `history`. Ein Lösch-Skript ersetzt sie durch „gelöscht“. Den Ablauf führt der Mensch aus. |
| Speicherlimit (L8: 500 MB + 1 MB je Nutzer) | `history` auf 20 Einträge begrenzen; zerstörte Items nach 30 Tagen löschen. Kein Engpass erwartet. |

### 1.6 MVP und Vollversion
- **MVP:** Stapelware-Bestand je Siedlung experienceweit (MemoryStore für aktive Siedlungen + DataStore-Sicherung), Wirtschaftstakt mit Rezept-Umrechnung, Registry für besondere Items, Verkauf/Kauf an Händler mit Vergleichen und Tauschen, Abgleich beim Laden, Postfach, Direkthandel, Kontor mit Einstellen/Kaufen/Zurückziehen in Buckets (1.7).
- **Vollversion:** Siedlungs-Sperre mit Laufzeit-Pause und 14-Tage-Rückgabe, Warenströme zwischen Siedlungen, Wanderhändler, Gerüchte-Brett „zuletzt gesehen in …“ (Gerüchte ohne Spielernamen), Admin-Werkzeug zur Registry-Suche.
- **Bewusst vereinfachen:** Normale Ausrüstung bekommt **keine** experienceweite ID. Den Bestand gibt es pro Siedlung, nicht pro einzelnem Händler-NPC. Kontor nur Sofortkauf, kein Auktionshaus.

### 1.7 Handelskontor je Siedlung (D-0008 Punkt 6, D-0009 Punkt 6, `market.md`)

35 getrennte Märkte (10 Hauptstädte + 25 Dörfer), auf allen Servern gleich. Nur Sofortkauf. Angebote laufen höchstens 72 h, je Spieler bis 8 aktive Angebote.

**Datenhaltung (DataStore `Kontor`, MemoryStore nur als Lese-Cache aktiver Kontore):**

| Schlüssel | Inhalt | Schreiber |
|---|---|---|
| `<siedlungId>/<kategorie>` (Bucket, z. B. `sandspund/waffen`, unter 50 Zeichen) | `{ v, rev, offers = { { offerId, seller, templateId/uid, qty, price, listedAt, expiresAt, lockBase } }, hist = { [templateId] = { letzte 30 Preise } } }` | Verkäufer-/Käufer-Server per `UpdateAsync` |

- **Warum Buckets:** Eine Datei je Siedlung wäre bei einer belebten Hauptstadt der heißeste Schlüssel. Je Kategorie (Annahme 8; bei Hitzepunkten zusätzlich nach Hash der `templateId` teilen, Wert in `data/balance/market.json`) verteilt sich die Last, und kein Bucket wird groß: 100 Angebote × ca. 100 Byte = 10 KB. Gesamt 35 × 8 = 280 Schlüssel, ca. 3 MB, unkritisch (L8).
- **Einstellen:** `UpdateAsync` fügt das Angebot an. **Kaufen:** `UpdateAsync` entfernt das Angebot, nur wenn es noch da ist (Vergleichen und Tauschen, L9). Wer zweiter ist, bekommt „bereits verkauft“ und behält das Gold. Gold und Ware laufen über Handels-Journal (`tradeId`) und Postfach (1.3).
- **Unikate im Kontor:** `owner.kind = "kontor"` in der Registry, gesetzt vor dem Eintrag im Bucket. Das Angebot ist damit Escrow.
- **Sperre bei Eroberung:** Der Zustand der Siedlung kommt aus dem Weltzustand (Abschnitt 5.4). Jede Kontor-Aktion liest ihn ohne Cache (`UseCache = false`, L6) und lehnt bei `erobert` ab. Damit ist die Rangfolge „wer zuerst beim Server ankommt, gilt“ (`market.md`) eindeutig, weil beides auf dem Weltzustand-Schlüssel entschieden wird.
- **Laufzeit anhalten ohne Massenschreiben:** Der Siedlungseintrag führt `gesperrtGesamt` (Summe aller bisherigen Sperrzeiten) und `gesperrtSeit` (laufende Sperre). Ein Angebot merkt sich `lockBase = gesperrtGesamt` beim Einstellen. Die wirksame Ablaufzeit ist `expiresAt + (gesperrtGesamt − lockBase) + laufende Sperrdauer`. Das ist eine reine Funktion `KontorRules.effectiveExpiry`, und kein einziges Angebot muss beim Sperren geändert werden.
- **14-Tage-Rückgabe:** Ist eine Siedlung 14 Tage am Stück gesperrt, arbeitet der Leader ihre Buckets ab: je Angebot ein Postfach-Eintrag (idempotent über `offerId`), dann Angebot im Bucket als zurückgegeben markieren, Gebühr zurück. Höchstens 20 Angebote je Minute, damit L3 und L30 unberührt bleiben. Bei 1000 Angeboten dauert das ca. 50 min. Das ist ein einmaliger Vorgang.
- **Stadtangriff:** Das Kontor ist nur auf dem betroffenen Server geschlossen (lokales Flag). Keine Cloud-Schreibzugriffe.
- **Referenzpreis:** Median der letzten 30 Verkäufe je Gegenstand und Kontor steht in `hist` desselben Buckets. Ohne Verkäufe: Grundwert; mit weniger als 5: Median über alle Kontore, den berechnet der Leader im Takt in den Bucket-Kopf (kein Lesen aller 280 Buckets bei jedem Aufruf).

**Rechnung (Beispiel 1000 Spieler, 50 Server; Annahme: 10 % der Spieler öffnen ein Kontor, je 3 Aktionen pro Stunde):** 100 × 3 / 60 = 5 Aktionen/min. Jede Aktion kostet ca. 1 Zustandsprüfung + 1 Bucket-Lesen + 1 Bucket-Schreiben + 1 Postfach-Schreiben. Das sind 5 Schreibvorgänge und 10 Lesevorgänge je Minute gegen 20.300 bzw. 40.300 (L31) → unkritisch. Bei Spitzenlast in einer Hauptstadt (z. B. 30 Aktionen/min auf demselben Bucket) wären das 30 × 10 KB = 300 KB/min gegen 4 MB/min (L5). Die Schreibkonflikte (Annahme L4, 6 s) sind der eigentliche Engpass: Dann hilft das Teilen des Buckets nach `templateId`-Hash.

**Risiko:** Die Angebotslisten sind bis zu 4 s alt (Cache L6). Der Kauf läuft darum immer über `UpdateAsync` und nie über die angezeigte Liste.

---

## 2. Kartografie: Fog of War, Karten erstellen, verkaufen, fälschen

**Bewertung: umsetzbar mit Einschränkungen.**
**Aufwand:** MVP M (2–3 PW), Vollversion L (4–5 PW), Playtest Mensch ca. 5–6 h.
**Einschränkungen:** Eine Fälschung verändert **Markierungen und abgedeckte Felder**, nicht das Geländebild selbst. Der Nebel ist ein Raster je Ebene, nicht pixelgenau. Die Karte ist eine 2D-Oberfläche. Der Nebel liegt nicht als 3D-Effekt in der Welt.

### 2.1 Gemeinsames Raster
Jede Ebene bekommt ein **Kartenraster**, zum Beispiel 64 × 64 Felder. Die Feldgröße steht in `data/balance/` und wird aus der Ebenengröße abgeleitet. Dasselbe Raster nutzen Fog of War, Karten-Items, Monster-Regionen (System 4) und Gilden-Aufträge. Es ist ein gemeinsamer Baustein (Abschnitt 6).

### 2.2 Fog of War (pro Spieler)
- **Erkunden entscheidet nur der Server:** Jede Sekunde liest er die Position (`HumanoidRootPart`) jedes Spielers und setzt die Bits der Felder im Sichtradius. Der Client meldet keine erkundeten Felder.
- **Speicher:** 1 Bit pro Feld. 64 × 64 = 4096 Bit = 512 Byte je Ebene. 100 Ebenen = 51,2 KB roh. Der DataStore speichert `buffer` direkt (L27, geprüft), also kein Base64-Umweg nötig (sonst ca. 68 KB). Das passt deutlich in einen Profil-Schlüssel (4 MB, L1). Mit einem 32 × 32-Raster wäre es nur ein Viertel. Wie ein `buffer` gegen L1 zählt, ist nicht dokumentiert: im ersten Test prüfen.
- **Übertragung:** Nur an den eigenen Client per RemoteEvent. Beim Betreten einer Ebene geht das ganze Bitfeld (512 Byte), danach nur neue Felder. Keine Attribute am `Player` verwenden, denn die sehen alle Clients.
- **Darstellung:** Das Geländebild jeder Ebene erzeugt der Client zur Laufzeit aus den Leveldaten (ASCII-Level → Farbraster). Das braucht keine Bild-Uploads. Darüber liegt der Nebel als Raster aus zusammengefassten Frames. Optional kommt `EditableImage` für bessere Leistung in Frage (Verfügbarkeit und Speicherlimits: Annahme, prüfen).
- **Bekannt aus Karte vs. selbst erkundet:** zweites Bitfeld „aus Karten bekannt“, in der Darstellung blasser.

### 2.3 Karte als Item
Inhalt und Exemplar werden getrennt. Der Inhalt ist unveränderlich und wird einmal geschrieben. Davon kann es viele Exemplare geben (Kopien zum Verkaufen).

**Karteninhalt** (DataStore `Maps`, Schlüssel `content/<GUID>`, einmal geschrieben, danach nur gelesen). Kartenwerte (Qualität, Formate, Markierungsgrenze, Lageabweichung, Abklingzeiten) stehen **nur** in `data/items/books.json` (`maps.*`); Auswirkungen auf dieses Modell: 2.7.
```
{ v = 1, contentId, ebene = 17,
  format = "small" | "medium" | "large",                          -- Schlüssel von books.json maps.formats
  area = { x0, y0, x1, y1 },                                      -- Ausschnitt im Kartenraster, Kantenlänge = sideShare × Rasterseite
  coverage = <buffer: Bitfeld des Ausschnitts>,
  markers = { { t = "nest" | "hoard" | "resource" | "path" | "danger", x, y, ref?, seenAt }, ... },
                                                                  -- Anzahl <= MapRules.markerLimit(format, quality); x, y = Lage MIT Abweichung
  errorCells = <Ganzzahl>,                                        -- Lageabweichung dieser Qualität (maps.positionErrorCellsByQuality), öffentlich
  claimedAuthor = <userId>, claimedAuthorName = "<Name zum Zeitpunkt>",
  createdAt, quality = 1..5,                                      -- Skala = maps.qualityToMapQuality
  copyOf = <contentId>?,                                          -- nur Vollversion (Kopie, 2.7)
  -- nur Server, nie an Clients (auch `ref` wird vor dem Senden entfernt):
  truth = { realAuthor = <userId>, forged = false | { level, fakeMarkers = {Index}, fakeCells = n } } }
```
- **Größe:** Das Bitfeld hängt am Format: Rasterfläche × `areaShare` / 8 Byte (bei 64 × 64: groß 512, mittel 128, klein 32 Byte, als `buffer`). Dazu Markierungen × ca. 40 Byte und ca. 0,3 KB Kopf und `truth`. Das ergibt **ca. 0,4 KB (kleine, mangelhafte Karte) bis ca. 2,1 KB (große, epische Karte)**, also weit unter L1. Die frühere Angabe „2–2,5 KB“ ist jetzt der Höchstfall.
- **Exemplar** im Inventar: `{ kind = "map", templateId = "map.<Ebene>.<Format>", quality, contentId, copyNo }`, ca. 90 Byte, **Einzelstück** (kein Zähler, siehe 2.7 zu „Stapelware“). Der Stadtplan des Händlers hat keinen gespeicherten Inhalt (2.7). Originale können „besondere Items“ der Registry aus System 1 sein, Kopien sind Einzelstücke.
- **Erstellen:** Der Server kopiert den Ausschnitt aus dem eigenen Fog des Spielers. Er übernimmt nur echte Markierungen, die der Spieler wirklich gesehen hat (der Server merkt sich Sichtungen von Horten und Brutstätten). Er verbraucht Material wie Papier und Tinte (Crafting, T-0005). Die Qualität bestimmt Genauigkeit und Anzahl der Markierungen.
- **Verkaufen:** über Händler (System 1) oder Spielerhandel. Beim Lesen einer gekauften Karte werden die Felder ins Bitfeld „aus Karten bekannt“ übernommen.

### 2.4 Fälschen und Erkennen
- **Fälschen** ist eine Spielaktion, die nur der Server ausführt. Der Spieler wählt, was er fälscht:
  - falsche oder entfernte Markierungen, zum Beispiel ein erfundener Schatzhort
  - Felder als erkundet zeigen, die er nie gesehen hat
  - einen fremden, bekannten Kartografen als Autor angeben
- Der Server legt dann einen neuen Inhalt mit `truth.forged` an. Fälschen braucht Fertigkeit und Material (`maps.forgery.inputFactor`) und hat eine Abklingzeit (`maps.forgery.cooldownSeconds`, persistent im Profil, 2.7). Für die Fälschung gelten dieselben Grenzen wie für jede Karte (`MapRules.validate`, 2.7).
- **Erkennbar, weil der Server die Wahrheit kennt:**
  - Die Aktion „Echtheit prüfen“ (Fertigkeit, Lupe, Kartografen-NPC) würfelt serverseitig: eigene Fertigkeit gegen `forged.level`. Bei Erfolg zeigt sie dem Prüfenden die falschen Markierungen oder den falschen Autor.
  - Spielerseitig erkennbar: Felder, die der Spieler selbst erkundet hat, widersprechen der Karte. Der Client zeigt solche Widersprüche nur mit Daten an, die der Spieler ohnehin kennt.
- **Veraltet ist nicht gefälscht:** Monster ziehen weiter (System 4). Markierungen tragen deshalb einen Zeitstempel (`seenAt`). Die Prüfung unterscheidet „veraltet“ von „gefälscht“.
- **Ungenau ist nicht gefälscht:** Eine Markierung weicht höchstens um `errorCells` Felder von der echten Lage ab (2.7). Die Echtheitsprüfung und die Widerspruchsanzeige vergleichen deshalb mit dieser Toleranz; eine Abweichung innerhalb der Toleranz ist nie ein Hinweis auf Fälschung.
- **Anti-Exploit:** `truth` verlässt nie den Server. Der Client bekommt nur Anzeigedaten (L29). Wer den Client-Speicher ausliest, findet deshalb keine Echtheits-Information.

### 2.5 Risiken
| Risiko | Minderung |
|---|---|
| Speed- oder Teleport-Hacks decken die Karte schneller auf | serverseitige Bewegungsprüfung (gemeinsamer Baustein); Felder nur bei plausibler Bewegung setzen |
| UI-Leistung auf Handys mit großem Raster | Frames zeilenweise zusammenfassen, nur sichtbaren Ausschnitt zeichnen; 32 × 32 als Ausweichlösung |
| Spam vieler Karten-Inhalte (DataStore-Speicher, L8) | Herstellungskosten, Abklingzeit, Kopien teilen sich einen Inhalt, Inhalte ohne Exemplare später aufräumen |
| Fälschen als Betrug zwischen Spielern | gewollt als Spielmechanik. Muss klar kommuniziert werden, und Handelsfenster sollen „ungeprüft“ anzeigen. Gewollt (D-0008 Punkt 10): erfahrene Kartografen erkennen Fälschungen, eine falsche Karte kostet nie Items. |

### 2.6 MVP und Vollversion
- **MVP:** Fog je Spieler (Server erkundet, Profil speichert), Kartenansicht, Karte aus eigenem Fog erstellen, Karte lesen (Felder übernehmen), Verkauf über Händler, Fälschen nur von Markierungen und Autor, Prüfen per NPC.
- **Vollversion:** Fertigkeit und Qualität der Kartografie, Fälschen abgedeckter Felder, Widerspruchsanzeige, Kopieren an der Kartentafel, berühmte Kartografen (Ruf), Markierungen mit Verfallszeit.

### 2.7 Kartenwerte aus `data/items/books.json` (T-0014 a, Quelle: `design/systems/scribe.md`)

Die Werte werden hier **nicht** wiederholt. Die Spalte „Schlüssel“ nennt die einzige Stelle (`maps.*` in `books.json`), alles andere liest daraus. Der Aufwand von System 2 ändert sich nicht (MVP M, Vollversion L); die Punkte unten sind Teil der Bausteine `RegionGrid` und `MapRules` (rein, `src/shared/`).

| Wert | Schlüssel | Datenmodell | Größe des Karten-Items | Fälschungsprüfung |
|---|---|---|---|---|
| Qualität 1–5 | `qualityToMapQuality` | Feld `quality` im Inhalt (2.3, schon vorgesehen). Das Handwerksergebnis „mangelhaft“ erzeugt trotzdem eine Karte (Qualität 1), anders als bei Büchern. | keine | keine eigene. Eine Fälschung hat ebenfalls eine Qualität. |
| Markierungsgrenze je Qualität | `formats.*.markerCap`, `markerCapShareByQuality`, `markersMaxAbsolute` | Die Grenze wird **nicht gespeichert**, sondern berechnet: `MapRules.markerLimit(format, quality)` (rein, aufgerundet, nie über `markersMaxAbsolute`). Neues Feld `format` im Inhalt. | Inhalt wächst mit der Grenze (ca. 40 Byte je Markierung), Höchstfall siehe 2.3 | `MapRules.validate(content)` prüft sie beim Erstellen, **beim Fälschen** (echte plus gefälschte Markierungen zusammen) und beim Laden. Sonst könnte ein Fälscher in eine schlechte Karte die volle Zahl packen. Annahme, game-designer bitte bestätigen. |
| Lageabweichung | `positionErrorCellsByQuality` | Feld `errorCells` im Inhalt (öffentlich). Der Server verschiebt jede Markierung beim Erstellen um höchstens so viele Felder (Zufall geseedet mit `contentId`, begrenzt aufs Raster, testbar) und speichert **nur die verschobene Lage**. `ref` (Verweis auf Nest oder Hort) bleibt auf dem Server, denn sonst könnte ein Client die echte Lage nachschlagen. | +1 Byte | Toleranz für Widerspruchsanzeige und Echtheitsprüfung (2.4). Weil die Abweichung in **Feldern** gilt, hängt der Fehler in Studs am Raster (Feldgröße in `data/balance/`); eine Umstellung auf 32 × 32 verdoppelt ihn. |
| Abklingzeit Erstellen | `createCooldownSeconds` | kein Datenfeld. Pro Spieler im Server-Speicher (Rate-Limit im `RemoteGateway`), weil Servertausch hier nur Zutaten spart. | – | – |
| Fälschen: Zutaten × Faktor, aufgerundet | `forgery.inputFactor`, `roundUp` | kein eigenes Rezept gespeichert: `ScribeRules.forgeInputs(format)` leitet es aus dem Rezept des Formats ab (Rohling und Schliffsteine). | – | Die Fälschung ist technisch ein normaler Inhalt mit `truth.forged` (2.3). |
| Fälschen: Abklingzeit | `forgery.cooldownSeconds` | **Profilfeld** `cooldowns = { [aktion] = erlaubtAb }` (Unix-Sekunden, fehlt = leer). Nur im Server-Speicher würde ein Servertausch die Sperre aufheben. Migration: siehe `architecture.md` („Spielerprofil“). | – | Begrenzt auch Schreibvorgänge auf `Maps`. |
| Händler prüft nicht, Lesen kostet nichts | `forgery.merchantChecksAuthenticity`, `readingForgeryCostsItems`, Text in `scribe.md` | Händlerankauf und Lesen greifen **nie** auf `truth` zu. Der Fog-Zuwachs aus einer Fälschung wird nicht zurückgenommen, also braucht das Bitfeld „aus Karten bekannt“ keine Herkunft je Bit. | – | Entlarvung ist nur Anzeige (2.4); keine Rückabwicklung. |
| Kopie (nur Vollversion) | `copy.*` (Zutaten × Faktor, Qualität höchstens die des Originals) | Gleiche Qualität: gleicher Inhalt, `copyNo` + 1. Schlechtere Qualität: **neuer Inhalt** mit `copyOf`, weil der Inhalt unveränderlich ist und weniger Markierungen hat. | – | Die Kopie **erbt `truth`** (auch `forged`). Sonst würde Kopieren eine Fälschung „waschen“. Pflichttest. |
| Stadtplan des Händlers | `merchant.cityMap` | Kein DataStore-Eintrag: statischer Inhalt `contentId = "static:citymap.<Ebene>"`, vom Server aus den Leveldaten erzeugt (unbegrenzt verkauft, sonst entstünde bei jedem Verkauf ein Schreibvorgang). | – | nicht fälschbar, `truth.forged = false` |

**Weitere Folgen:**
- **„Stapelware“ trifft auf `contentId`:** `books.json` (`writing.tradeNote`) und `scribe.md` nennen Bücher und Karten Stapelware, Karten tragen aber eine eigene `contentId`. Ein Zähler je Vorlage geht dort nicht. Entscheidung (Annahme): Bücher und Rohlinge bleiben Zähler `{ [templateId#q] = anzahl }`; **Karten sind Einzelstücke im Profil** (2.3). „Stapelware“ gilt für die Preisgruppe, nicht für die Speicherung.
- **Kontor (1.7):** Das Kontor-Angebot einer Karte trägt zusätzlich `contentId` (ca. +45 Byte, also ca. 150 Byte je Angebot, ein Bucket mit 100 Angeboten bleibt unter ca. 15 KB). `hist` und Referenzpreis laufen je Vorlage **und Qualität** (Schlüssel `<templateId>#q<n>`). Weil allein Karten 100 Ebenen × 3 Formate × 5 Qualitäten ergeben können, braucht `hist` eine Obergrenze (Vorschlag: 100 Schlüssel je Bucket, der am längsten nicht gehandelte fällt heraus; Wert nach `data/balance/market.json`), sonst wächst der Bucket unbegrenzt. Vorschlag: Die Kategorie „Bücher“ wird in drei Buckets nach Art geteilt (Klassenbuch, Skillbuch, Karte). Das macht aus der Annahme „8 Kategorien“ 10 (350 Schlüssel je Experience, unkritisch, L8). Ohne Verkäufe gilt der Grundwert: Er ist eine reine Funktion `ScribeRules.baseValue(template, quality)` nach den Formeln in `books.json` (`pricing.*`), geprüft gegen die Referenzwerte aus `scribe.md` und `tools/balance/scribe_prices.py`.
- **Waisen im `Maps`-Speicher:** Händlerankauf und Lesen vernichten Exemplare (angekaufte Ware verfällt, `scribe.md`), den Inhalt aber nicht. Im MVP gibt es keine Kopien, Exemplar und Inhalt sind also 1:1: Der Server löscht den Inhalt, wenn er das Exemplar verbraucht oder dem Händler verkauft (`RemoveAsync`, gedrosselt, L30). Ein Absturz dazwischen lässt eine Waise zurück, das ist tragbar. In der Vollversion (Kopien teilen Inhalte) braucht der Inhalt einen Zähler `copies`, den `UpdateAsync` beim Erstellen, Verbrauchen und Verkaufen führt.
- **Markierungen aus Sichtungen:** Die Markierungsgrenze liegt unter der Zahl möglicher Sichtungen. `CraftStart` (`scribe.md`) sendet nur Ebene und Format, und der Client sendet nie Markierungen. Zwei Lücken: (1) **Ausschnitt** bei Klein und Mittel (Position fehlt); Vorschlag: der Client sendet `x0, y0` (Ganzzahlen, Server prüft Raster, Kantenlänge des Formats, Mindestabdeckung). (2) **Auswahl** der Markierungen über der Grenze; Vorschlag: der Server wählt nach Art und Aktualität, der Client darf nur Arten ausschließen. Die Sichtungen im Profil brauchen eine Obergrenze je Ebene (Wert game-designer), sonst wächst das Profil unbegrenzt.
- **Raster:** Die Seitenlängen aus `sideShare` müssen ganze Felder ergeben; die Rasterseite muss durch 4 teilbar sein (64 und 32 erfüllen das). `RegionGrid` prüft das beim Laden der Balancing-Daten.
- **Studio-Tests (im Ticket von System 2, Fake-Zeit, Fake-Store):** (1) `markerLimit` für alle Formate und Qualitäten gegen die Daten, nie über 32; (2) `validate` weist Fälschung mit zu vielen Markierungen ab; (3) Lageabweichung höchstens `errorCells`, bleibt im Raster, gleiche Karte bei gleichem Seed; (4) `forgeInputs` aufgerundet; (5) Fälschen-Abklingzeit wirkt nach Neuanmeldung; (6) `baseValue` gegen Referenzwerte; (7) Kopie erbt `truth` (Vollversion); (8) `ref` und `truth` fehlen in der Clientsicht des Inhalts.

---

## 3. Klassen-Seltenheit, Kombination, Weitergabe per Buch/Training

**Bewertung: umsetzbar.**
**Aufwand:** MVP M (2 PW), Vollversion M (3 PW), Playtest Mensch ca. 5 h ohne Balancing.
Technisch ist das System klein, weil es fast nur das eigene Spielerprofil betrifft. Der große Aufwand liegt bei den **Inhalten** (Skills je Klasse, Animationen, Balancing). Er gehört zu game-designer und gameplay-programmer und ist hier nicht eingerechnet.

### 3.1 Datenmodell
**Katalog** (Daten, nicht Code): `data/classes/classes.json` und `data/classes/combinations.json`
```
classes:      { id, rarity = "common"|"uncommon"|"rare"|"epic"|"legendary", skills = {skillId}, acquire = { "play"|"train"|"npc"|"combine"|"milestone" } }
combinations: { inputs = { "<classA>", "<classB>" }, result = "<classC>", requires = { minProgress = 1.0, level?, quest? } }
milestones:   { id, result = "<legendaryClassId>", condition = "<serverseitiges Ereignis>" }   -- alle legendären Klassen sind weltweit einmalig (D-0008 Punkt 4)
```
Kombinationen stehen **ausdrücklich in einer Tabelle**. Es gibt keine allgemeine „jede mit jeder“-Regel, sonst wächst die Zahl der Kombinationen quadratisch. Die kombinierte Klasse übernimmt Skills beider Ausgangsklassen (Liste im Katalog) und bekommt eigene Skills dazu.

**Spielerprofil** (Teil des Spieler-Datensatzes, Version + Migration):
```
classes = { v = 1,
  owned = { [classId] = { progress = 0..1, source, since } },     -- 1.0 = vollständig erlernt
  active = { primary = classId, secondary = classId? },
  milestones = { [milestoneId] = timestamp } }
skills = { [skillId] = { rank, progress = 0..1 } }
```
Größe: wenige KB, unkritisch (L1).

### 3.2 Erwerb, Kombination, Lernfortschritt
- **Gewöhnlich, ungewöhnlich, selten:** Der Server vergibt sie bei serverseitigen Ereignissen (Questabschluss, Trainer-NPC, Nutzungszähler). Der Client fordert nichts an, außer „Ich will bei Trainer X lernen“ (mit Abstandsprüfung).
- **Kombination:** Die reine Funktion `ClassRules.combine(profile, a, b, catalog) -> (resultId?, reason?)` lässt sich im TestRunner testen. Ob die Ausgangsklassen danach erhalten bleiben, entscheidet das Design (T-0005).
- **Legendär:** Nur für Meilensteine, weltweit je einmal, höchstens eine je Spieler (D-0008 Punkt 4, D-0009 Punkt 3). Der Server beansprucht die Klasse atomar im Weltzustand, mit Anwärterliste und Inaktivitätsablauf. Das ist ein eigenes System: Abschnitt 5.3. Das Profil hält nur einen Verweis (`legendary = classId?`); maßgeblich ist der Weltzustand.
- **Weitergabe per Buch:** Ein Buch ist ein Einzelstück `{ kind = "classBook"|"skillBook", target, quality, author }`. Beim Lesen setzt der Server `progress = max(progress, anteil[quality])`. Die Anteile kommen aus T-0005 und `data/balance/`. Danach verbraucht der Server das Buch oder bindet es an den Spieler.
- **Weitergabe per Training:**
  - Lehrer und Schüler sind auf demselben Server. Beide bestätigen (Anfrage mit serverseitiger Sitzungs-ID).
  - Der Server prüft den Abstand und zählt die Trainingszeit selbst. Der Lehrer braucht `progress = 1.0`.
  - Abklingzeiten und Tageslimits gelten.
- **Restfortschritt:** Der Server erhöht ihn bei Nutzung (Skill-Einsatz im Kampf), Trainer-Sitzungen oder Aufgaben, bis 1.0 erreicht ist.
- Optional: Seltenheits-Statistik („nur 0,3 % besitzen diese Klasse“) über einen `IncrementAsync`-Zähler je Klasse.

### 3.3 Anti-Exploit und Risiken
| Risiko | Minderung |
|---|---|
| Zweitkonten trainieren sich gegenseitig oder schreiben Bücher am Fließband | Bücher kosten Material und Zeit; Tageslimits; Lehrer braucht Mindeststufe; Schüler-Abklingzeit |
| Epische Klassen werden durch Weitergabe häufig | Regel im Design: epische Bücher geben nur einen kleinen Anteil oder nur höchste Qualität; legendär nicht übertragbar (entschieden, `classes.md`) |
| Trainings-AFK-Farmen | serverseitige Aktivitätsprüfung (Eingaben/Bewegung), Höchstdauer |
| Katalogfehler (Kombination ohne Ergebnis, Kreis) | Prüfskript für die Katalog-JSONs (Python in `tools/`) und Studio-Test |

### 3.4 MVP und Vollversion
- **MVP:** Katalog, Profilfelder, Erwerb über NPC/Quest, Kombination aus der Tabelle, Bücher mit Anteil nach Qualität, Fortschritt durch Nutzung.
- **Vollversion:** Spieler-zu-Spieler-Training, Seltenheits-Statistik (die weltweit einmaligen Legendären sind jetzt System 5), Buch-Herstellung als Crafting-Beruf.

---

## 4. Monster-Roaming: Brutstätten, Entwicklung, Gebietsansprüche, Stadtangriffe, Gilden-Aufträge

**Bewertung: umsetzbar mit Einschränkungen.**
**Aufwand:** MVP XL (6–7 PW), Vollversion XL (12–14 PW), Playtest Mensch ca. 14–18 h, davon ca. 5 h mit mehreren Live-Servern. Neu gegenüber T-0007: Dörfer als Weltzustand mit Eroberung und Befreiung (Abschnitt 5.4), Fraktionsentwicklung, Gilden-Aufträge zu Dörfern (5 Arten), Hort-Bosse in eroberten Dörfern (der Kampf selbst ist gameplay-programmer).
**Einschränkungen:**
- Die Welt wird **abstrakt auf Regions-Ebene** simuliert. Einzelne Monster werden nicht dauerhaft verfolgt, außer wenige benannte Elite-Monster.
- Konkrete Monster gibt es nur in der Nähe von Spielern.
- Ein Angriff auf eine Siedlung läuft **auf jedem Server mit dieser Siedlung gleichzeitig als eigene Instanz** (D-0008 Punkt 11). Das Ergebnis wird zusammengezählt. Hauptstädte werden nur belagert und nie dauerhaft erobert, **Dörfer können fallen** (Abschnitt 5.4).
- Voraussetzung ist ein NPC-/Kampfsystem von gameplay-programmer. Es ist nicht in dieser Schätzung enthalten.

### 4.1 Zwei Ebenen der Simulation
| Ebene | Wo | Was |
|---|---|---|
| **Weltzustand (abstrakt)** | ein gewählter Leader-Server, Takt alle 5–15 min (`data/balance/`) | je Region: Besitzer-Familie, Population, Durchschnittsstufe, Statpunkt-Verteilung, Brutstätten, Druck auf Nachbarn und Städte |
| **Lokale Monster (konkret)** | jeder Server, nur nahe Spielern | erzeugt NPCs aus dem Regionszustand (Familie, Stufe, Stats), meldet Tötungen und Niederlagen als Delta zurück |

**Region** = Gruppe von Kartenraster-Feldern (Abschnitt 2.1). Annahme: 10–20 Regionen je Ebene, also 1000–2000 insgesamt.

**Regionszustand (kompakt):**
```
{ owner = familyId | 0, pop = 0..cap, lvl, stat = { a1, a2, a3, a4, a5, a6 },   -- Statpunkte der Population auf die 6 Attribute (Namen aus T-0005)
  nests = { { id, family, hp, tier, growth } }, pressure, lastTick }
```
Größe ca. 60–150 Byte je Region. Für 100 Ebenen ergibt das 150–300 KB, aufgeteilt in **einen DataStore-Schlüssel je Thema/Place**, also 10 Schlüssel zu ca. 15–30 KB.

### 4.2 Datenhaltung und Kontingente
- **Dauerhaft:** DataStore `World`, Schlüssel `theme/<n>` (Regionen, Population, Fraktion). Der Leader schreibt nach jedem Takt (10 Schlüssel alle 5–15 min, weit unter L3/L4/L31). Nur der Leader schreibt diesen Schlüssel. Der Zustand der Dörfer liegt getrennt in `settlements/<n>` (Abschnitt 5.4), damit Befreiungen nicht auf den Leader-Takt warten.
- **Lesen:** Jeder Server liest alle 60 s nur den Schlüssel seines Themas. Rechnung bei 50 Servern: 50 × 30 KB = 1,5 MB/min je Schlüssel. Erlaubt sind 25 MB/min (L5) → unkritisch.
- **Warum nicht alles in MemoryStore:** Bei wenig Spielern ist der Speicher zu klein (10 Spieler → 76 KB, L10) und Werte sind auf 32 KB begrenzt (L12). MemoryStore nutzen wir nur für kleine, heiße Daten:
  - die Leader-Sperre (Schlüssel mit Ablaufzeit)
  - Ereignis-Flags (Stadtangriff läuft)
  - die **Delta-Warteschlange**: `MemoryStoreQueue`, Server legen gesammelte Tötungen ab, der Leader liest, wendet an und löscht. Die Doku nennt für `Queue:ReadAsync` eine Abfrage alle 2 s (L11, `roblox-limits-docs.md`): Der Leader liest mit Wartezeit, nicht in einer engen Schleife. Die Länge der Warteschlange passt in die Quote nur, wenn die Deltas klein sind (Zähler je Region, keine Einzelereignisse).
- **Benachrichtigung:** MessagingService (L14–L18) nur für „Stadtangriff in 10 min“ oder „Brutstätte zerstört“. Da die Zustellung nicht garantiert ist (L18), pollen alle Server zusätzlich den Zustand. MessagingService ist nie die Quelle der Wahrheit.

### 4.3 Simulation ohne Spieler in der Nähe
- **Takt-Funktion (rein, testbar):** `WorldSim.step(state, dt, rng, balance) -> state, events`. Der Zufallsgenerator ist geseedet (Seed = Taktnummer), damit Tests und Wiederholungen dasselbe Ergebnis liefern.
  - **Brüten:** Population wächst mit der Zahl und Stufe der Brutstätten bis zur Obergrenze.
  - **Entwicklung:** Die Population sammelt Erfahrung (Zeit, besiegte Spieler, eroberte Regionen). Steigt die Stufe, verteilt die Familie Statpunkte nach ihrem Profil (zum Beispiel Bestien vor allem auf körperliche Attribute). Gespawnte Monster bekommen Basiswerte der Familie + Entwicklung der Region. Das entspricht dem Leveln mit Statpunkten wie bei Spielern, nur auf Ebene der Population.
  - **Gebiete:** Bei Überbevölkerung greift die Familie eine Nachbarregion an. Stärke gegen Stärke, mit Zufall. Der Gewinner übernimmt die Region.
  - **Stadtdruck:** Regionen neben einer Stadt sammeln `pressure`. Über einer Schwelle entsteht das Ereignis „Stadtangriff“.
  - **Gegenkräfte (Pflicht):** Spieler-Tötungen, Stadtwachen, natürlicher Rückgang, Obergrenzen. Sonst erobern Monster bei wenig Spielern alles.
- **Leader-Wahl:** Ein Server übernimmt die Sperre `MemoryStore leader/world` (Ablaufzeit 60 s, Erneuerung alle 20 s). Fällt er aus, übernimmt ein anderer. Damit kein Takt doppelt läuft, führt der Zustand eine `tick`-Nummer. Der Leader schreibt nur, wenn sie noch dem erwarteten Wert entspricht (Vergleichen und Tauschen, L9).
- **Kein Server läuft:** Der nächste Leader holt die verpassten Takte nach, mit Obergrenze (zum Beispiel höchstens 24 h). Weil die Takt-Funktion deterministisch ist, ergibt das dasselbe Ergebnis wie im Dauerbetrieb.
- **Benannte Elite-Monster (Vollversion):** wenige, je Thema höchstens ca. 10. Sie haben einen eigenen Eintrag mit Stufe, Stats und Siegen über Spieler und wandern zwischen Regionen. Ihre Daten funktionieren wie die Registry aus System 1.

### 4.4 Lokale Monster: Leistung und Server-Autorität
- NPCs erscheinen nur im Aktivierungsradius um Spieler und verschwinden außerhalb. Der Gesamtbestand pro Server ist begrenzt (L24: Annahme 100–300, mit MicroProfiler messen).
- Eigene schlanke NPC-Steuerung: Zustandsmaschine mit 5–10 Hz. Bewegung serverseitig per CFrame oder `AlignPosition`, der Client glättet nur. Kein volles Humanoid je Monster, wo es vermeidbar ist (Annahme, prüfen).
- **Physik-Besitz beim Server** (`SetNetworkOwner(nil)`, L23), damit Clients Monster nicht verschieben oder einfrieren können.
- Wegfindung über vorberechnete Wegpunkte je Ebene (aus den Leveldaten). `ComputeAsync` nur selten und gecacht (L25).
- Schaden, Tod, Beute und Erfahrung entscheidet nur der Server. Treffer-Remotes prüfen Reichweite, Sichtlinie und Abklingzeit (L29).
- StreamingEnabled (L22): Clients bekommen nur Monster in ihrer Nähe. Das spart Bandbreite.

### 4.5 Stadtangriffe als Events
- Der Leader erzeugt das Ereignis mit Startzeit (Vorwarnung, zum Beispiel 10 min). Gespeichert wird es im Weltzustand plus MemoryStore-Flag, angekündigt per MessagingService.
- **Jeder Server, der die Stadt geladen hat, führt den Angriff selbst aus.** Er schickt Wellen nach Familie und Stufe der angreifenden Region. Am Ende meldet er sein Ergebnis (Verteidigung gelungen ja/nein, Tötungen) über die Delta-Warteschlange.
- Der Leader fasst die Ergebnisse zusammen, zum Beispiel nach Mehrheit oder gewichtet nach Spielerzahl. Er setzt die Folgen: Regionsdruck sinkt, oder die Siedlung erleidet Nachteile. **Hauptstadt:** nur zeitweilige Nachteile (geschlossene Dienste), nie dauerhaft. **Dorf:** gilt die Verteidigung als gescheitert und ist die Fraktion stark genug, wechselt es in den Zustand `erobert` (Abschnitt 5.4); das sperrt sein Kontor und seine Dienste (Abschnitt 1.7).
- **Alternative:** ein reservierter Server nur für den Angriff, zu dem Spieler teleportieren. Das ist begrenzt durch die Spielerzahl je Server (L20) und den Teleport-Aufwand. Nur für Boss-Angriffe empfohlen (Vollversion).
- Leere Server ohne Spieler in der Siedlung werten den Angriff abstrakt aus (Wache gegen Stärke). Dörfer ohne Spieler auf allen Servern werden vom Leader allein im Takt ausgewertet.

### 4.6 Gilden-Aufträge
- Die Auftragstafel jeder Hauptstadt erzeugt der Server aus dem Weltzustand: Brutstätten, Horte, Elite-Monster in den Nachbarregionen und der Zustand der Dörfer. Beispiele: „Brutstätte in Region R zerstören“, „Population in Region R unter X senken“. Für Dörfer (`world-plan.md`): *Vorboten abwehren*, *Aufklärung*, *Nachschub*, *Dorf zurückerobern* (Hort-Anführer besiegen, Gruppenauftrag), *Wiederaufbau* (nach der Befreiung). Die Prüfung läuft wie bei allen Aufträgen auf dem Server des Spielers gegen sein Profil; nur *Dorf zurückerobern* ändert den Weltzustand (Abschnitt 5.4).
- Abschluss prüft nur der Server: Tötung des Brutstätten-Bosses in R auf diesem Server. Danach geht ein Delta an die Welt (Brutstätte zerstört, neu ab Zeitpunkt T).
- Aufträge sind pro Spieler gespeichert (Profil), die Tafel selbst ist experienceweit gleich. Wer zuerst eine Brutstätte zerstört, beendet den Auftrag für alle. Die anderen bekommen einen Teilbonus (Design).

### 4.7 Risiken
| Risiko | Minderung |
|---|---|
| Unkontrolliertes Wachstum bei wenig Spielern | Simulationstempo an aktive Spielerzahl koppeln; Obergrenzen; Startregionen (Ebenen 1–10) und alle Hauptstädte können nicht erobert werden; Fraktionsentwicklung hat Obergrenze, Rückeroberung setzt sie zurück (D-0008 Punkt 12) |
| Alle Dörfer eines Themas fallen, kaum Spieler online | Eroberung braucht mindestens eine Mindest-Wartezeit je Dorf (Wert in `data/balance/`, game-designer); die Fraktion erobert höchstens ein Dorf je Takt |
| Leader-Ausfall, doppelte Takte | Sperre mit Ablaufzeit + `tick`-Nummer mit Vergleichen und Tauschen |
| Server-Leistung bei vielen NPCs | Aktivierungsradius, NPC-Budget, schlanke Steuerung, MicroProfiler-Messungen in Playtests |
| Verlorene Deltas (Server-Absturz) | Deltas klein und häufig senden (alle 30 s); Verlust einzelner Tötungen ist vertretbar |
| Schwer zu testen (viele Server, lange Zeiträume) | reine `WorldSim`-Funktion mit Zeitraffer-Tests im TestRunner; Mehrserver-Test nur in privater Test-Experience (L26) |
| Spieler verstehen den Weltzustand nicht | Weltkarte zeigt Gebietsbesitz (Schnittstelle zu System 2), Ankündigungen, Gilden-Tafel |

### 4.8 MVP und Vollversion
- **MVP:** Regionen und Weltzustand je Thema, Leader-Takt mit Brüten, Stufen und Statpunkten der Population, Gebietswechsel zwischen Nachbarn, lokales Spawnen aus dem Zustand, Delta-Rückmeldung, Gilden-Tafel mit „Brutstätte zerstören“, Angriff auf Siedlungen als lokale Instanz mit einfacher Auswertung, **Dörfer: Zustandsautomat mit Eroberung, Hort-Anführer, Befreiung und Sperre von Kontor/Diensten**.
- **Vollversion:** benannte Elite-Monster mit eigener Entwicklung, Boss-Angriffe auf reservierten Servern, Folgen für Händler und Siedlungen, Familienkonflikte untereinander, Weltkarte mit Frontverläufen, Fraktionsentwicklung mit allen Stufen, die fünf Gilden-Auftragsarten für Dörfer.

---

## 5. Weltzustand für alle Server: Themen-Tor, legendäre Klassen, Dörfer, Inaktivität (D-0008, D-0009)

**Bewertung: umsetzbar mit Einschränkungen.**
**Aufwand:** MVP M (2–3 PW), Vollversion L (3–4 PW), Playtest Mensch ca. 6–8 h, davon ca. 3 h mit mehreren Live-Servern. Nicht enthalten: Boss-Kampf, Gruppen-Skalierung (n_max = 20), Beutetabellen und Halle der Legenden als Oberfläche (gameplay-programmer, ui-designer).
**Einschränkungen:**
- Eine Änderung erreicht andere Server nach höchstens 60 s (Polling; MessagingService ist nur ein Hinweis, L18). `stats.md` und `classes.md` fordern genau das.
- Spielerprofile abwesender Spieler sind gesperrt oder gehören einer anderen Sitzung. Der Weltzustand ist deshalb **immer maßgeblich**, und Profile gleichen sich beim Einloggen damit ab (wie die Item-Registry, 1.3).
- Zeit ist Serveruhr UTC. Abweichungen von Sekunden zwischen Servern sind möglich. Keine Regel hängt an Sekundengenauigkeit; der Respawn-Zeitpunkt ist auf einige Sekunden unscharf (`stats.md` Regel 5 nennt 10 s Schonfrist).

### 5.1 Schlüssel und Last

DataStore `World` (alle Werte klein, alle Schreibvorgänge mit `UpdateAsync` und Vergleich):

| Schlüssel | Inhalt | Größe | Schreiber | Leser und Takt |
|---|---|---|---|---|
| `gate/<1..10>` | `{ v, zustand, besiegtAm, respawnAm, zyklus, siegeImZyklus }` | ca. 100 B | Server mit dem ersten Sieg | Server des Themas, alle 30–60 s |
| `legendary` | `{ v, rev, klassen = { <klassenId> = { zustand, traeger, seit, anwaerter[≤100] = {u, t}, historie[≤50] = {u, von, bis} } } }`; kein `lastSeen` mehr (Aktivität kommt aus `Presence`, 5.3) | ca. 29 KB im Höchstfall | siegender Server und Wiedereintritt (gesammelt, höchstens 1 Schreibvorgang je Server und 60 s); Leader (Sweeper, Verfall) | alle Server, alle 60 s |
| `settlements/<1..10>` | je Siedlung des Themas: `{ zustand, seit, gesperrtSeit, gesperrtGesamt, fraktionRef, rev }` | ca. 0,5 KB | Leader (Eroberung); Server mit dem Sieg über den Hort-Anführer (Befreiung) | Server des Themas, alle 30–60 s |
| `theme/<n>` | Roaming-Zustand (Abschnitt 4) | 15–30 KB | nur Leader | Server des Themas, 60 s |

Dazu: `Presence` (OrderedDataStore, Schlüssel = userId, Wert = Tagesnummer UTC des letzten Besuchs), `Inactive/<userId>` (Abwicklungsmarke, 5.6), `worldQuestItems` (Index der Welt-Quest-Items, ca. 8 KB).

**Grundlast je Server und Minute:** gate 1–2 Lesezugriffe, legendary 1, settlements 1–2, theme 1: etwa 5. Bei 50 Servern 250 Lesezugriffe/min gegen 300 + 40 × 1000 = 40.300 (L31): 0,6 %. Bei 1 Server mit 10 Spielern: 5 gegen 460 (L3) und 700 (L31). Lesedurchsatz je Schlüssel: `legendary` 50 × 30 KB = 1,5 MB/min gegen 25 MB/min (L5, 6 %). Bei über ca. 200 Servern wird der Wert kritisch; Reserve: ein kleiner Revisions-Schlüssel `legendaryRev` (1 KB) wird gepollt, der große nur bei Änderung gelesen. Schreibdurchsatz `legendary`: kein Schreibvorgang je Spieler mehr. Geschrieben wird nur bei Vergabe, Freigabe, Wiedereintritt (gesammelt, 5.3) und beim Verfall durch den Leader (höchstens 1 × je Tag plus 1 je Trägerwechsel). Höchstgrenze 1 Schreibvorgang je Server und 60 s: bei 50 Servern 50 × 30 KB = 1,5 MB/min gegen 4 MB/min (L5, 38 %); die Grenze von 4 MB/min wäre bei ca. 130 gleichzeitig schreibenden Servern erreicht (Intervall dann in `classes.json` erhöhen, siehe 5.3).

### 5.2 Themen-Tor und Boss-Respawn (`stats.md`)

Der Torzustand ist eine Funktion der Zeit, kein Takt: `GateRules.state(gate, now) -> "geschlossen" | "offen" | "erwachtBald"` (rein, `src/shared/`).
- `offen`, solange `now < respawnAm`; `erwachtBald` ab `respawnAm − 10 min`; danach `geschlossen`. Der Respawn braucht **keinen Schreibvorgang und keinen Leader**. `zyklus` wird beim nächsten ersten Sieg erhöht.
- **Erster Sieg:** `GateRules.claimWin(gate, now, respawnDauer) -> gate?` läuft im `UpdateAsync`-Callback. Er schreibt nur, wenn `state == geschlossen`. Ist das Tor schon offen (auch im Nachzügler-Fenster), antwortet er „kein erster Sieg“: die Gruppe wird trotzdem voll belohnt (Regel „Randfälle“ in `stats.md`), `siegeImZyklus` wird erhöht. Respawn-Dauern kommen aus `data/balance/bosses.json` (8, 8, 12, 12, 16, 16, 24, 24, 48, 48 h).
- **Nachzügler-Fenster (15 min):** `besiegtAm + 15 min` ist ein absoluter Zeitpunkt aus dem Weltzustand. Jeder Server leitet daraus selbst ab, ob der Boss noch bekämpfbar ist. Laufende Kämpfe werden nie vom Weltzustand beendet (lokale Regel, kein Cloud-Zugriff).
- **Wirkung auf anderen Servern:** innerhalb von 60 s per Polling; MessagingService liefert einen Hinweis „Tor offen“, damit es meist schneller geht.
- **Wer darf durch:** Der Quell-Server (Boss-Ebene x0) prüft beim Wechsel ins nächste Thema: Tor offen **oder** das Profil führt die Zielhauptstadt in `betreten[]` (Regel 4). Hauptstadt-Portale und Hub prüfen nur das Profil. Der Weltzustand wird dafür einmal ohne Cache gelesen (`UseCache = false`, L6).
- **Schreibfehler:** Der siegende Server öffnet das Tor lokal sofort und wiederholt den Schreibvorgang (3 Versuche, dann alle 10 s bis 10 min). Verliert er danach den Sieg (Absturz), bleibt das Tor zu: seltener Randfall, kein Datenverlust beim Spieler (Beute und Titel im Profil). Weltzustand nicht lesbar: zuletzt bekannter Zustand, sonst `geschlossen` (wie `stats.md`).
- **Aufwand:** klein. Reine Funktion, 10 Schlüssel, ein Poller. Der Kampfteil liegt bei gameplay-programmer.

### 5.3 Weltweit einmalige legendäre Klassen (`classes.md`)

**Ein Schlüssel für alle 5 Klassen** (`legendary`). Grund: Die Regel „höchstens eine je Spieler“ (D-0009) ist über mehrere Schlüssel nicht atomar prüfbar. In einem Schlüssel entscheidet ein einziger `UpdateAsync` über beides. Die Pfade `legendary/<klassenId>` in `classes.md` sind dann logische Teile dieses Schlüssels (kein Widerspruch zum Design).

`LegendaryRules` (rein, testbar mit Fake-Zeit):
- `claim(state, userId, classId, now) -> state, ergebnis`: Ist die Klasse `frei` **und** `userId` Träger keiner anderen Klasse → `vergeben`. Ist sie vergeben → `userId` kommt in die Anwärterliste (nach Erfüllungszeitpunkt `t`, ohne Doppel). Ist `userId` bereits Träger einer anderen Klasse → nur Titel und Historie, nie Anwärter (Regel 6).
- `reenter(state, userId, classId, erfuelltAm, now) -> state, ergebnis`: Wiedereintritt eines verfallenen Anwärters mit seinem **ursprünglichen** Erfüllungszeitpunkt. Idempotent (schon in der Liste: nichts). Träger einer Klasse: abgelehnt. Klasse `frei`: Spieler erhält sie (Regel „erster Anwärter, der sich einloggt“, `classes.md`). Sonst Einsortieren nach `erfuelltAm`; bei 101 Einträgen fällt der letzte heraus (`classes.md` Regel 8).
- `pruneCandidates(state, presenceDays, today, config) -> state, entfernte`: entfernt Anwärter, deren letzter Besuchstag älter als 60 Tage ist (`legendary.candidates.removeAfterInactiveDays`). Fehlt ein Presence-Wert, gilt `t` als letzter Besuch.
- `expire(state, presenceDays, today, config) -> state, ereignisse`: Ist der letzte Besuchstag des Trägers älter als 30 Tage, geht die Klasse an den ersten Anwärter mit Besuch in den letzten 14 Tagen, der selbst kein Träger ist; sonst wird sie `frei`. Die Besuchstage übergibt der Aufrufer (reine Funktion, kein Cloud-Zugriff). Alle Konstanten stammen aus `data/balance/classes.json`.
- `release(state, userId)`: sofortige Freigabe (Löschanfrage, Sperre).
- `reconcile(state, userId, profile) -> aktion`: beim Einloggen. Weltzustand sagt „Träger = ich“, Profil hat nichts → Klasse ins Profil. Profil hat die Klasse, Weltzustand sagt „nicht mehr ich“ → Klasse aus dem Profil, Meldung aus `classes.md` einmal anzeigen, Titel und Wappen bleiben. **Neu:** Profil führt eine Kandidatur (`profile.anwaerter[klassenId] = erfuelltAm`), Weltzustand hat keinen Eintrag → Aktion `wiedereintreten` (siehe unten).

**Ablauf bei Meilenstein:** (1) Server prüft das Profil (Sitzung gesperrt, also sicher): keine legendäre Klasse? (2) `UpdateAsync` mit `claim`. (3) Bei „vergeben“ trägt der Server die Klasse ins Profil ein, bei „Anwärter“ die Kandidatur `anwaerter[klassenId] = erfuelltAm`; Profil wird sofort gespeichert. Stürzt der Server zwischen (2) und (3) ab, ist der Weltzustand schon korrekt und `reconcile` beim nächsten Login holt (3) nach. Zwei Server gleichzeitig: nur ein `UpdateAsync` sieht `frei`; der andere wird Anwärter („Jemand war schneller – du bist Anwärter Nr. x“).

**Aktivität kommt aus `Presence` (neu in T-0013 b, ersetzt `lastSeen` in `legendary`):** `Presence` (5.6) wird ohnehin einmal je Spieler und Tag geschrieben (Sitzung ab 1 Minute, entspricht `classes.md`). `legendary` bekommt dadurch **keine Schreibvorgänge je Spieler mehr**. Wer den Besuchstag braucht (Verfall, Ablauf), liest ihn mit `GetAsync` auf `Presence`.

**Verfall der Anwärter (Leader-Sweeper, 1 × je Tag, fester Zeitpunkt, außerhalb der Stoßzeit):**
1. Der Leader liest `legendary` (1 Lesezugriff) und wählt nur Anwärter mit `t < heute − 60`. Wer früher als vor 60 Tagen eingetragen wurde, kann nicht verfallen sein, weil zum Erfüllungszeitpunkt eine Sitzung bestand. Das sind höchstens 500 Kandidaten, im Regelfall wenige.
2. Er liest deren `Presence`-Wert einzeln (`GetAsync`), gedrosselt auf höchstens 30 je Minute (unter L3 und L30; 500 Lesezugriffe brauchen ca. 17 min, einmal je Tag).
3. **Ein** `UpdateAsync` auf `legendary` entfernt alle abgelaufenen Anwärter gemeinsam (`pruneCandidates`, Vergleich über `rev`, bei Konflikt neu lesen). Das ist 1 Schreibvorgang je Tag für alle Klassen, nicht einer je Spieler. Ist nichts abgelaufen, wird nicht geschrieben.
4. Der Verfall verliert keine Daten: Der Erfüllungszeitpunkt bleibt im **Profil** des Spielers (`anwaerter[klassenId] = erfuelltAm`, wird beim Meilenstein geschrieben). Die Liste ist nur eine Ableitung.

**Träger-Ablauf (Leader-Sweeper, stündlich):** höchstens 5 `Presence`-Lesezugriffe (je vergebene Klasse einer). Nur wenn einer älter als 30 Tage ist, folgen `expire` und ein Schreibvorgang. Die Kandidaten-Prüfung „Besuch in den letzten 14 Tagen“ liest `Presence` nur in der Reihenfolge der Liste bis zum ersten Treffer (höchstens 100 Lesezugriffe, seltener Fall).

**Wiedereintritt (Rückkehrer mit Kandidatur):** beim Einloggen vergleicht `reconcile` die Kandidatur im Profil mit dem zuletzt gelesenen `legendary` (höchstens 60 s alt, kein eigener Lesezugriff).
- Steht der Spieler in der Liste: nichts zu tun (der Normalfall, **kein** Schreibvorgang).
- Steht er nicht darin, und die Liste ist nicht voll oder sein `erfuelltAm` liegt vor dem des letzten Eintrags: Anfrage in die **serverlokale Sammelliste** (Spieler, Klasse, `erfuelltAm`). Liegt er hinter dem letzten Eintrag einer vollen Liste: kein Schreibvorgang (er bleibt im Profil vermerkt und wird nie ein Spitzenlast-Auslöser).
- Die Sammelliste wird höchstens alle 60 s (± 30 s Zufallsversatz je Server, damit nicht alle Server gleichzeitig schreiben) mit **einem** `UpdateAsync` geleert, der alle Anfragen über `reenter` einarbeitet, sortiert nach `erfuelltAm`. Eine Rückkehrwelle (viele Spieler nach langer Pause) kostet damit höchstens einen Schreibvorgang je Server und Minute, unabhängig von der Spielerzahl. Das Intervall steht in `data/balance/classes.json` (Vorschlag: `legendary.candidates.flushIntervalSec = 60`; Feld ergänzt der game-designer bzw. systems-programmer im Daten-Ticket).
- Der Spieler spielt währenddessen normal weiter; die Anzeige „Platz x“ in der Halle der Legenden erscheint nach dem nächsten Poll.

**Größe von `legendary` (Höchstfall):** Anwärter `{"u":<userId, bis 11 Stellen>,"t":<Unix-Sekunden, 10 Stellen>}` ca. 32 B × 100 = 3,2 KB je Klasse; Historie `{"u","von","bis"}` ca. 50 B × 50 = 2,5 KB je Klasse; Kopf ca. 0,1 KB. Summe 5 Klassen ca. 29 KB, also etwa so groß wie bisher angenommen: der Wegfall von `lastSeen` gleicht das Feld `t` im Anwärter-Eintrag aus. Weit unter dem Wertlimit; für L5 zählen volle KB, also 29–30 KB je Lese- oder Schreibvorgang.
**Revisionsfeld:** `rev` (Zähler) im Kopf steigt bei jedem Schreibvorgang; das ist der Anschluss für den Revisions-Schlüssel aus 5.1.
**Meldungen:** „<Name> ist die erste Legende: <Klasse>!“ per MessagingService (Hinweis) und beim nächsten Poll aus `historie`.
**Anwärter-Obergrenze:** 100 je Klasse (bestätigt in T-0011, `classes.md` Regel 8). Über 100: weitere Erfüller landen nicht in der Liste, behalten aber Titel und Eintrag in der Halle der Legenden.
**Profil-Änderung (für den Baustein PlayerData):** neues Feld `anwaerter = { [klassenId] = erfuelltAm }` (Zahl, Unix-Sekunden). Das erfordert eine Migration der Profil-Version (Feld fehlt in alten Profilen = leer). Das Feld wird entfernt, sobald der Spieler Träger wird oder die Klasse erhält. Vorgemerkt in Abschnitt 6 und `architecture.md` („Spielerprofil“).

### 5.4 Dörfer: Eroberung und Befreiung (`world-plan.md`, D-0008 Punkt 12)

25 Dörfer, in `data/world/settlements.json` (Folge-Ticket; Quelle `world-plan.md`: Id, Thema, Ebene). Zustandsautomat `SettlementRules` (rein): `frei → bedroht → erobert → befreit → frei`.
- **Hauptstädte** haben keinen Zustand `erobert`: `SettlementRules.apply` lehnt es ab (Pflichttest). Sie kennen nur Belagerung als lokales Ereignis.
- **Eroberung:** Das Ergebnis des Dorfangriffs (4.5) setzt der Leader im Takt auf `erobert` (nur von `bedroht` aus), mit `seit` und `gesperrtSeit`. Die Fraktion wächst im Roaming-Zustand `theme/<n>`; `settlements` verweist nur darauf (Einzelschreiber je Schlüssel bleibt gewahrt).
- **Befreiung:** Der Server, auf dem die Gruppe den Hort-Anführer besiegt, schreibt `UpdateAsync` auf `settlements/<n>`: `erobert → befreit`, `gesperrtGesamt += (now − gesperrtSeit)`, `gesperrtSeit = nil`. Wer zuerst schreibt, gewinnt (wie 5.2); weitere Gruppen werden belohnt. Der Leader liest die Befreiung im nächsten Takt und setzt die Fraktion zurück (Anfangsstufe, `world-plan.md`). Nach einer Wartezeit (Wert game-designer) geht `befreit` in `frei` über, ohne Schreibvorgang (Zeitfunktion wie das Tor).
- **Folgen auf allen Servern (Polling 30–60 s):** Dienste, Händler und Gilden-Aushang des Dorfs gesperrt; Kontor gesperrt (1.7); Hort-Anführer erscheint im Dorf. Die Hort-Ebenen der Fraktion sind Roaming-Daten (4.1).
- **Annahme:** Für den Hort-Anführer gelten dieselben Regeln wie beim Themen-Tor (Nachzügler-Fenster, laufende Kämpfe laufen weiter). `stats.md` regelt das nur für Themen-Bosse: game-designer bitte bestätigen.
- **Belastung:** Schreibvorgänge nur bei Eroberung oder Befreiung (selten). Lesen siehe 5.1.

### 5.5 Kontor je Hauptstadt und Dorf

Siehe 1.7. Der Siedlungszustand aus 5.4 ist die einzige Quelle der Sperre.

### 5.6 Inaktivität nach 30 Tagen (`market.md`, `classes.md`, D-0009 Punkt 4)

**Aktivitätsnachweis:** `Presence` (OrderedDataStore, Wert = Tagesnummer UTC). Ein Server schreibt sie, wenn ein Spieler eine Minute gespielt hat, höchstens einmal je Tag. Kosten: pro aktivem Spieler und Tag 1 Ordered-Write (Limit 30 + 5 × Spieler je Server, L3; experienceweit 300 + 20 × CU, L31) → unkritisch. Der Leader-Sweeper liest aufsteigend sortiert (`GetSortedAsync`, ältester zuerst, Seite bis 100, L32) bis zur Grenze `heute − 30`. Auflist-Limit 5 + 2 × Spieler (L3): Seitenabruf höchstens alle 10 s.

**Abwicklung je Spieler** (idempotent, mit Marke `Inactive/<userId> = { state = "aktiv" | "pruefen" | "erledigt", lease, done[] }`):
1. Sweeper setzt die Marke von `aktiv` auf `pruefen` (`UpdateAsync`, mit 10-min-Lease), nur wenn `Presence` weiterhin alt ist.
2. **(a) Händler-gekaufte Unikate:** Der Sweeper liest das Profil und das Postfach **nur lesend** (`GetAsync`, keine Sitzungssperre) und nimmt die Registry-Verweise. Je Unikat: `UpdateAsync` auf der Registry mit Bedingung `owner = Spieler` **und** `acquired.via = "vendor"` → `owner = Händler` (Bereich „Besondere Ware“, auch über die Grenze von 20 hinaus, `market.md`). Gold (40 % des Grundwerts, `data/balance/market.json`) kommt als Postfach-Eintrag mit `tradeId = inactive:<userId>:<uid>` (idempotent).
3. **(b) Selbst hergestellte Gegenstände, per Handel oder Kontor erworbene Stücke, Gold, Stufen, Klassen:** nichts. Der Sweeper kennt diese Fälle nicht; die Bedingung `acquired.via = "vendor"` ist die einzige Auswahl.
4. **(c) Welt-Quest-Items:** Der Sweeper liest `worldQuestItems` (kleiner Index), und für jedes Item mit `owner = Spieler`: Registry-`UpdateAsync` → zurück an `worldQuest.source`, Postfach-Eintrag „Wegbereiter“ (Abzeichen), Gerücht an die Gilden-Tafel (Eintrag im Weltzustand der Siedlung, Text über Lokalisierung).
5. **Legendäre Klasse:** nicht Teil dieser Marke. `LegendaryRules.expire` (stündlich) und `pruneCandidates` (täglich) laufen im Leader-Sweeper (5.3) und lesen dieselbe `Presence`.
6. Marke auf `erledigt`.

**Rückkehr:** Beim Einloggen liest der Server `Inactive/<userId>`. `pruefen` mit gültiger Lease: kurz warten (Anzeige „Dein Held kehrt zurück“), abgelaufene Lease: Schritte selbst zu Ende führen (idempotent). `erledigt`: Meldung einmal anzeigen („Dein Held hat sein Erbstück weitergegeben …“, Lokalisierung), Registry-Verweise im Profil abgleichen (1.3), Postfach abholen, Marke auf `aktiv`. So gewinnt immer genau einer das Rennen zwischen Sweeper und Rückkehr.

**Lasten:** je inaktivem Spieler etwa 3 Lesezugriffe und 2 + n Schreibvorgänge (n = betroffene Unikate). Nach dem Ende einer Saison kann eine Welle entstehen (z. B. 10.000 Spieler): Der Sweeper drosselt auf höchstens 50 % des Server-Limits (L3) und höchstens 20 Warteschlangen-Einträge (L30), das sind rund 100 Spieler je Minute. Die Welle läuft dann über etwa 100 Minuten ab. Wirkung auf die Spieler: keine, weil die Rückgabe an den Händler nur das Stück betrifft, das ohnehin niemand nutzt.

**Annahme zum Umfang von (a):** Nur **Unikate** (Registry) werden zurückgegeben. Normale Einzelstücke (Ausrüstung mit Qualität, nur im Profil) bleiben beim Spieler, denn ein Server darf nicht in ein fremdes, gesperrtes Profil schreiben. `market.md` nennt „Einzelstück“; es meint dort laut Abschnitt „Besondere Gegenstände“ die Unikate. game-designer bitte bestätigen.

**Löschanfragen (L28):** Das Lösch-Skript muss auch `Presence`, `Inactive`, `legendary` (Träger, Anwärter, Historie) und Postfach bereinigen. `LegendaryRules.release` gibt die Klasse sofort weiter.

### 5.7 Risiken

| Risiko | Minderung |
|---|---|
| Uhrabweichung zwischen Servern lässt den Boss kurz zu früh oder zu spät erscheinen | alle Entscheidungen mit Toleranz (Respawn-Schonfrist 10 s, Fenster 15 min); nur `os.time()` (UTC), keine lokalen Zeitzonen |
| Weltzustand ist wegen Drosselung oder Ausfall nicht lesbar | zuletzt bekannter Zustand, sonst Tor `geschlossen`; erworbener Zugang (Profil `betreten[]`) bleibt unberührt; Warnung im Log |
| `legendary` wird zum heißen Schlüssel | keine Schreibvorgänge je Spieler (Aktivität aus `Presence`), Wiedereintritte gesammelt (höchstens 1 Schreibvorgang je Server und 60 s), Verfall in einem Schreibvorgang je Tag, Revisions-Schlüssel (5.1), Obergrenze der Anwärter |
| Siegender Server stürzt vor dem Schreiben des Tors ab | Wiederholung mit Frist; seltener Verlust akzeptiert, Belohnungen der Spieler unberührt |
| Sweeper und Rückkehr kollidieren | Marke mit Lease, idempotente Schritte (5.6) |
| Massenwelle von Rückgaben nach Inaktivität | gedrosselter Sweeper (5.6) |
| Dienst (DataStore) wird von Studio-Tests nicht abgedeckt (L26) | `GateRules`, `LegendaryRules`, `SettlementRules`, `KontorRules`, Sweeper-Logik als reine Funktionen mit Fake-Zeit und Fake-Store im TestRunner; Mehrserver-Test nur live (3 h im Playtest-Plan) |
| Schreibfehler bei zwei Schlüsseln nacheinander (Weltzustand, dann Profil) | Weltzustand zuerst, Profil danach, `reconcile` beim Einloggen (5.3) |

### 5.8 MVP und Vollversion
- **MVP:** `GateRules` mit 10 Schlüsseln und Poller, Boss-Anbindung (Schnittstelle: `WorldGate.claimWin`, `WorldGate.state`), `LegendaryRules` mit `claim`, `reenter`, `pruneCandidates`, `reconcile` und `expire` (inklusive Sammelliste für Wiedereintritte), `Presence` + Sweeper für (a) und (c) und Legendäre, Marke `Inactive`, Postfach für Rückgaben, Rückkehr-Meldung.
- **Vollversion:** Halle der Legenden mit Anwärter-Plätzen, Meldungen an alle Server, Zeitraffer-Testwerkzeug, Admin-Werkzeug (Weltzustand ansehen, Tor und Legendäre zurücksetzen, ohne Schlüssel einzugeben), Revisions-Schlüssel, Gerüchte-Anbindung, Lösch-Skript.

---

## 6. Übergreifende Architektur-Empfehlung

Gemeinsame Bausteine, die einmal gebaut und von allen Systemen genutzt werden. Mit „rein“ markierte Teile kommen ohne Roblox-Dienste aus und sind im Studio-TestRunner testbar. Für alles mit DataStore oder MemoryStore gibt es eine Fake-Implementierung im Speicher mit derselben Schnittstelle. Damit laufen die Logik-Tests auch ohne API-Zugriff.

| Baustein | Ort | Aufgabe | Genutzt von |
|---|---|---|---|
| **PlayerData** | `src/server/` | Spielerprofil mit Session-Sperre, Wiederholung, Versionsnummer, Migration, Autosave, `PlayerRemoving` + `BindToClose`, Übergabe bei Teleport; Felder `betreten[]`, `legendary`, Tag des letzten Presence-Eintrags. **Vorgemerkte Migration (T-0014 a):** neue Felder `anwaerter = { [klassenId] = erfuelltAm }` (5.3) und `cooldowns = { [aktion] = erlaubtAb }` (2.7); fehlt ein Feld, gilt es als leer; Versionsnummer des Profils steigt um 1. Einzelheiten und Test: `architecture.md`, Abschnitt „Spielerprofil“ | 1, 2, 3, 4, 5 |
| **ItemRegistry** (Definitionen) | `src/shared/` (rein) + `data/items/` | Item-Vorlagen, Klassen stapelbar/Einzelstück/besonders | 1, 2, 3 |
| **UniqueItems** | `src/server/` | Registry besonderer Items, Besitzwechsel mit Vergleichen und Tauschen, Abgleich beim Laden | 1, 2, 4 (Elite-Beute) |
| **Ledger / Mailbox** | `src/server/` | Gold- und Item-Buchungen an abwesende Spieler (Postfach), Handels-Journal | 1, 5 |
| **RemoteGateway** | `src/shared/` + `src/server/` | zentrale Remote-Liste mit Prüfregeln (Typ, Bereich, Rate-Limit, Abstand) | alle |
| **RegionGrid** | `src/shared/` (rein) + `data/` | Kartenraster und Regionen je Ebene, Umrechnung Weltposition ↔ Feld ↔ Region | 2, 4 |
| **Leader** | `src/server/` | Leader-Wahl über MemoryStore-Sperre mit Ablaufzeit; Aufgaben: Wirtschaftstakt, Welttakt, Inaktivitäts-Sweeper, 14-Tage-Rückgabe der Kontore | 1, 4, 5 |
| **WorldState** | `src/server/` | Laden, Polling, Sichern des Weltzustands (Schlüssel aus 5.1); Vergleichen-und-Tauschen-Schreiber mit Wiederholung; Delta-Warteschlange | 1, 4, 5 |
| **GateRules / LegendaryRules / SettlementRules / KontorRules** | `src/shared/` (rein) | Zustandsregeln des Weltzustands (5.2–5.4, 1.7), mit Fake-Zeit testbar | 1, 4, 5 |
| **Presence + Sweeper** | `src/server/` | Aktivitätsnachweis (OrderedDataStore), Inaktivitätsablauf (5.6) | 5 |
| **Signals + CrossServerBus** | `src/shared/` / `src/server/` | lokale Ereignisse; serverübergreifende Benachrichtigung über MessagingService mit Polling-Fallback | 1, 2, 4, 5 |
| **MovementGuard** | `src/server/` | Plausibilitätsprüfung der Bewegung (Speed/Teleport) | 2, 4 |

**Grundregeln:**
- Die Wahrheit liegt im DataStore.
- MemoryStore ist ein schneller, flüchtiger Zwischenspeicher.
- MessagingService ist nur eine Benachrichtigung.
- Jeder Besitzwechsel ist ein Vergleichen und Tauschen auf genau einem Schlüssel.
- Reine Regeln (Wirtschaft, Kombination, Simulation, Fälschung, Tor, Legendäre, Dörfer, Kontor) sind von den Diensten getrennt.
- Der Weltzustand ist maßgeblich; Profile gleichen sich beim Einloggen damit ab. Kein Server schreibt in das gesperrte Profil eines anderen Spielers.
- Zeitabhängige Zustände (Tor, Kontor-Laufzeit, Sperren) sind Funktionen der Zeit und nicht von einem Takt abhängig.

**Fremdbibliotheken:** Für PlayerData gibt es bewährte Open-Source-Module für Profile mit Session-Sperre. Ein solches Modul zu nutzen, verlangt eine Lizenzprüfung und die Freigabe durch den Menschen. Ohne Freigabe baue ich ein eigenes, schlankes Modul.

### Empfohlene Umsetzungsreihenfolge
1. **Bausteine** (M): PlayerData, RemoteGateway, ItemRegistry, RegionGrid. Dazu die Place-Aufteilung entscheiden (Abschnitt 0).
2. **System 3 – Klassen** (M): geringstes Risiko, betrifft nur das Profil, liefert früh spielbaren Fortschritt.
3. **System 5 – Weltzustand, MVP** (M): Themen-Tor und Legendäre brauchen nur `WorldState` mit Vergleichen-und-Tauschen, keinen Leader. Erster Mehrserver-Test in privater Test-Experience (kleinster Fall).
4. **System 2 – Kartografie, MVP** (M): braucht RegionGrid und Items, aber keine serverübergreifende Logik.
5. **System 1 – Markt, MVP** (L): UniqueItems, Leader, Postfach, Kontor, MemoryStore. Der Inaktivitäts-Sweeper (5.6) folgt, sobald UniqueItems stehen.
6. **System 4 – Roaming, MVP** (XL): braucht WorldState, Leader, `SettlementRules` und ein fertiges NPC-/Kampfsystem (gameplay-programmer).
7. Vollversionen in derselben Reihenfolge, gesteuert durch Playtest-Ergebnisse.

## Offene Punkte

Beantwortet und entfernt (T-0010): Place-Aufteilung (D-0008 Punkt 15), private Test-Experience (Punkt 16), gerüchtebasiertes Tracking (Punkt 8), Inaktivität (Punkt 9, D-0009 Punkt 4), Fälschen (Punkt 10), legendäre Meilensteine weltweit einmalig (Punkt 4), Stadtangriffe auf jedem Server (Punkt 11).

An den Menschen:
1. Open-Source-Modul für Spielerprofile (D-0008 Punkt 17): Der Vorschlag mit Lizenz folgt im Baustein-Ticket. Die Freigabe gibt der Mensch. Ohne Freigabe entsteht ein eigenes, schlankes Modul (siehe Aufwand der Bausteine).
2. Private Test-Experience veröffentlichen, bevor System 5 (Mehrserver-Test) und System 1 getestet werden (D-0008 Punkt 16).

An den game-designer (Annahmen dieser Studie, bitte bestätigen):
3. Anwärterliste je legendärer Klasse auf 100 Einträge: bestätigt in T-0011. Verfall nach 60 Tagen und Wiedereintritt mit ursprünglichem Zeitpunkt: eingearbeitet (5.3). Offen für game-designer: Spieler, der Träger wird, wird aus den Anwärterlisten anderer Klassen entfernt (Annahme, `classes.md` Regel 6 nennt nur „nicht Anwärter werden“).
4. Hort-Anführer eroberter Dörfer: dieselben Regeln wie Themen-Tor (Nachzügler-Fenster, laufende Kämpfe) (5.4).
5. Rückgabe bei Inaktivität (a) betrifft nur Unikate der Registry, nicht normale Einzelstücke (5.6).
6. Anzahl der Kontor-Kategorien (Annahme 8; Vorschlag 10 mit drei Buch-/Karten-Buckets, 2.7) und Mindest-Wartezeit zwischen zwei Dorf-Eroberungen (4.7, 1.7).
7. Karten (T-0014 a, 2.7): (a) Die Markierungsgrenze gilt auch für Fälschungen (echte plus gefälschte Markierungen). (b) Karten sind Einzelstücke im Profil, nicht Stapelware (`scribe.md` und `books.json` `writing.tradeNote` sprechen von Stapelware). (c) `CraftStart` braucht für kleine und mittlere Karten den Ausschnitt (`x0, y0`) und eine Regel, welche Markierungen über der Grenze mitkommen. (d) Obergrenze der gespeicherten Sichtungen je Ebene. (e) Wovon hängt die Fertigkeitsstufe `forged.level` beim Fälschen ab (Schreiber-Berufsstufe oder eigene Fertigkeit)? (f) Fälschen-Abklingzeit gilt je Spieler über alle Server (Profilfeld `cooldowns`).

An den systems-programmer: Annahmen L4, L14–L19 gezielt gegen die Doku-Seiten prüfen (MessagingService, Reichweite über Places); sie tragen Tor und Weltzustand. L9 ist geprüft (T-0016).

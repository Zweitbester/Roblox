# System: Dorf-Eroberung und Befreiung (Zahlen)

> Ticket T-0011 · Stand 2026-12-18 · Status: Entwurf (Startwerte, im Playtest prüfen)
> Grundlage: D-0008 Punkt 12 (Dörfer werden zu Boss-Horten), D-0009, D-0010 (Weltzustand), `design/world/bestiary.md` (Anführer, Familien), `stats.md` (Hort-Boss), `market.md` (Kontor-Sperre), `design/tech/feasibility.md` Abschnitt 5.4
> Werte: `data/balance/conquest.json`; Hort-Boss-Werte und Belohnungen: `data/balance/bosses.json`

## Ziel / Spielgefühl
- Die Welt lebt: Monster können Dörfer erobern, Spieler befreien sie wieder. Es soll sich dringend, aber nie ungerecht anfühlen.
- Nie dauerhafter Verlust: Hauptstädte fallen nie; in jedem Thema bleibt mindestens ein Dorf frei; ein befreites Dorf ist erst nach einer Schutzfrist wieder angreifbar.
- Gemeinsam (Pillar): Eine Befreiung ist ein Gruppenereignis, das allen Servern zugutekommt.

## Zustände eines Dorfes (Weltzustand, alle Server)

`frei` → `bedroht` → `erobert` → `befreit` → `frei`. Hauptstädte kennen nur Angriffsereignisse (lokal, ohne Zustand `erobert`).

| Zustand | Dauer | Wirkung |
|---|---|---|
| `frei` | beliebig | alles geöffnet; Fraktion kann das Dorf bedrohen, wenn die Abstandsregeln unten es erlauben |
| `bedroht` | 30 bis 180 min | Vorboten und Patrouillen; Gildenaufträge „Vorboten abwehren“ und „Aufklärung“. Wehren Spieler die Vorboten ab, kehrt das Dorf nach `frei` zurück und ist 6 h lang vor neuen Drohungen geschützt |
| `erobert` | bis zur Befreiung | Boss-Hort mit benanntem Anführer (Hort-Boss, Stufe der Dorfebene + 5); Dienste, Händler, Gilden-Aushang, Rast und **Kontor gesperrt** (`market.md`); keine automatische Erholung |
| `befreit` | 24 h Schutzfrist | Dienste und Kontor öffnen sofort; die Fraktion fällt auf ihre Anfangsstufe zurück; das Dorf kann nicht bedroht werden. Danach `frei` (reine Zeitfunktion, kein Schreibvorgang) |

## Regeln
1. **Abstandsregeln (Antwort auf T-0010-Annahme 4):**
   - Die Fraktion eines Themas erobert höchstens **ein Dorf je 6 h** (`minHoursBetweenConquestsPerTheme`).
   - Ein einzelnes Dorf kann frühestens **24 h nach seiner Befreiung** wieder erobert werden (`minHoursBetweenConquestsPerVillage` = Schutzfrist).
   - In jedem Thema bleibt **mindestens ein Dorf** nicht erobert (`minFreeVillagesPerTheme`). Themen mit 2 Dörfern: höchstens 1 erobert; mit 3 Dörfern: höchstens 2.
   - Grund: Auch bei wenig Spielern darf die Welt nicht verwaisen; Spieler sollen immer ein offenes Dorf mit Händler und Kontor in ihrem Thema haben.
2. **Hort-Anführer: Regeln wie das Themen-Tor (Antwort auf T-0010-Annahme 2)** (`stats.md`, Themen-Tor, Regeln 1 bis 3):
   - Der erste Sieg schreibt `erobert → befreit` atomar in den Weltzustand; auf anderen Servern sehen Spieler es nach höchstens 60 s.
   - **Nachzügler-Fenster: 5 Minuten** (nicht 15, Änderung gegenüber der Annahme): Ein Hort-Kampf dauert 1 bis 3 Minuten (`stats.md`); 15 Minuten hielten den Anführer unnötig lange auf allen Servern und würden viele Kämpfe provozieren, ohne dass jemand Sinn darin sieht. In 5 Minuten können Gruppen, die schon vor dem Anführer standen, ihren Kampf beginnen. Kämpfe, die im Fenster beginnen, laufen bis zum Ende und werden voll belohnt (`bosses.json` → `rewards.hort`, jeder Teilnehmer voll).
   - **Laufende Kämpfe enden nie durch den Weltzustand**; scheitert die Gruppe, verschwindet der Anführer ohne Nachteil und kehrt auf dem Server zurück, solange das Dorf `erobert` ist.
3. **Fraktionsstufen (Schwellen):** Eroberer (1 Dorf erobert) → Kriegsbande (2 Dörfer erobert **oder** 1 Dorf seit 48 h erobert) → Reich (2 Dörfer erobert **und** seit 48 h). Wirkung (`conquest.json` → `faction.stages`): Brutrate ×1,0 / ×1,25 / ×1,5, Patrouillenstufen +1 / +2 / +3 (höchstens +5 über der Grundstufe der Familie). Befreiung setzt die Fraktion zurück (`liberated.factionResetsToStartLevel`).
4. **Belohnung:** Hort-Boss-Belohnung je Teilnehmer (`bosses.json` → `rewards.hort`: 6 Spielminuten XP und Gold, 25 KP, 3 Kernsplitter + 25 % Monsterkern). Zusätzlich zählt die Befreiung für den Meilenstein „Hortbrecher“ (3 **verschiedene** Dörfer) und für die Gildenaufträge.
5. **Kontor und Dienste** folgen dem Zustand (`market.md`): gesperrt bei `erobert`, offen bei `befreit`.
6. **Nur Server-Autorität:** Zustand, Fraktionsstufe, Anführer-LP, Teilnehmer und Belohnung entscheidet der Server (Zeit/Weltzustand wie D-0010).

## Randfälle
- Zwei Server siegen fast gleichzeitig: Der erste Schreibvorgang setzt `befreit`; beide Gruppen werden voll belohnt.
- Dorf wird `erobert`, während Spieler darin stehen: Sie werden nach Abschluss des Ereignisses an den Dorfrand versetzt (Lage: level-designer); kein Verlust.
- Alle Dörfer eines Themas außer einem sind erobert und kaum jemand spielt: Die Regel „mindestens ein freies Dorf“ verhindert weitere Eroberungen; vorhandene bleiben bestehen, bis jemand befreit (14-Tage-Regel für Kontor-Waren in `market.md` greift).
- Weltzustand nicht lesbar: Server nutzt den zuletzt bekannten Zustand; ist keiner bekannt, gilt `frei`.
- Befreiung und Eroberung im selben Takt des Leaders: Die Befreiung gewinnt (die Schutzfrist beginnt).

## Feedback
- Zustand sichtbar am Dorfeingang und auf der Karte (nicht nur Farbe: Symbol Banner/Schädel/Flamme); Meldung bei Eroberung und Befreiung auf allen Servern des Themas (Text über Lokalisierung).

## Akzeptanzkriterien
- [ ] Hauptstädte erreichen nie den Zustand `erobert` (Pflichttest in `SettlementRules`)
- [ ] Je Thema nie alle Dörfer gleichzeitig erobert; höchstens ein Dorf je Thema und 6 h neu erobert; kein Dorf innerhalb von 24 h nach der Befreiung erneut erobert (Test mit Fake-Zeit)
- [ ] Nachzügler-Fenster 5 min und „laufende Kämpfe laufen weiter“ (Test); Werte stehen in `conquest.json`
- [ ] Meilenstein „Hortbrecher“ zählt nur verschiedene Dörfer (Test)

## Offene Fragen an den Menschen
1. ~~Selbstbefreiung nach langer Zeit~~ – entschieden in D-0011: Dörfer werden nie von selbst frei, nur durch Spieler.
2. Die Welt-Beschreibung (`design/world/bestiary.md`) sagt, Hort-Anführer lassen „einzigartige Gegenstände“ fallen; `stats.md` gibt Hort-Bossen kein Unikat. Hier gilt `stats.md` (nur Kerne und Kernsplitter). Abstimmung mit dem level-designer nötig.

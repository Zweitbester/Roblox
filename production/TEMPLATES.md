# Vorlagen

## Ticket (in BACKLOG.md und im Auftrag an einen Agenten)

```
### T-0000 – <kurzer Titel>
- Agent: <agent-name>
- Meilenstein: <Konzept | Prototyp | Vertical Slice | Alpha | Beta | Launch>
- Priorität: <Muss | Soll | Kann>
- Status: offen
- Abhängig von: <T-xxxx oder –>
- Ziel: <ein bis zwei Sätze, was am Ende anders ist>
- Kontext lesen: <Dateien, die der Agent kennen muss>
- Ausgaben: <genaue Pfade der zu erstellenden/ändernden Dateien>
- Akzeptanzkriterien:
  - [ ] <prüfbares Kriterium>
  - [ ] <prüfbares Kriterium>
- Nicht Teil dieses Tickets: <Abgrenzung>
```

## Übergabebericht (production/handoffs/T-0000.md)

```
# Übergabe T-0000 – <Titel>
- Agent: <agent-name>
- Ergebnis: erledigt | teilweise | blockiert
- Geänderte/neue Dateien:
  - <Pfad> – <was>
- Akzeptanzkriterien: <je Kriterium erfüllt/nicht erfüllt + Nachweis, z. B. Testausgabe>
- Getroffene Annahmen:
- Offene Punkte / Risiken:
- Vorschlag für Folge-Tickets (Agent + Ziel):
```

## Bugreport (production/bugs/B-0000.md)

```
# B-0000 – <Titel>
- Schwere: Blocker | Kritisch | Mittel | Gering
- Gefunden in: <Ticket/Build/Commit>
- Schritte zum Reproduzieren:
- Erwartet:
- Tatsächlich:
- Nachweis: <Log, Testausgabe, Screenshot-Pfad>
- Vermuteter Bereich / Agent:
```

## Statusbericht an den Menschen

```
## Status <Datum> – Meilenstein <Name> (<x>% der Muss-Tickets erledigt)
- Erledigt seit letztem Bericht:
- In Arbeit:
- Blockiert (und was gebraucht wird):
- Entscheidungen, die du treffen musst:
- Nächste Schritte:
```

# UI: Statpunkte verteilen (T-0056)

Umsetzung: `src/client/StatPoints.client.luau`, `ui/StatWindowView.luau`, `ui/StatHintView.luau`, `ui/SideBar.luau`, Regeln `src/shared/StatPlan.luau`. Texte: `data/localization/stats.json`.

## Flow
```
CharacterChanged -> freie Punkte > 0: Zahl am Knopf "Werte" (pulsiert, ohne Puls bei "Bewegung reduzieren")
                 -> Stufe gestiegen: Einblendung 5 s
P / Steuerkreuz rechts / Knopf "Werte" -> Fenster
  + / -           nur Planung, Vorschau rechnet mit
  Bestätigen      -> Knopf zeigt "Sicher? Nochmal" (3 s) -> zweiter Druck sendet AllocateStats
  Zurücksetzen    verwirft die Planung
  Schließen / Esc / B / Rücktaste / anderes Fenster: Planung verfällt
Antwort -> Meldungszeile (stats.answer.<code>)
```

## Wireframe (Handy quer und PC)
```
+--------------------------------------------------------------+
| Deine Werte                                                  |
| Stufe 5 · Freie Punkte: 5                                    |
| Lebenspunkte 170 → 190 · Schaden je Treffer 12.1 → 12.8      |
| +----------------------------------------------------------+ |
| | Attribute                                                | |
| | Stärke: 15 → 17   ★ Empfohlen             +2   [−] [+]   | |
| | Gut für Krieger! Stärkere Nahkampf-Treffer.              | |
| | ... 5 weitere Attribute, darunter "Vorschau" (alle Werte)| |
| +----------------------------------------------------------+ |
| Bestätigte Punkte kannst du zurzeit nicht zurückholen.       |
| [Bestätigen] [Zurücksetzen]                     [Schließen]  |
+--------------------------------------------------------------+
```
- Fensterfläche wie alle Listenfenster (`WindowArea`): weicht dem Chat aus, lässt unten den HUD-Streifen frei, wenn die Höhe reicht.
- Handy quer: etwa zwei Attributzeilen sichtbar, der Rest scrollt; Vorschauzeile bleibt oben stehen.
- Handy hochkant: nicht optimiert (Zeilentitel werden gekürzt, wie beim Inventar).
- Touch-Ziele: Plus/Minus 64 x 56, Fußknöpfe 56 hoch.

## Seitenleiste
Linker Rand, leicht über der Mitte: 1 Inventar, 2 Werte. Je 120 x 56. Tränke liegen an der Skill-Leiste (`potions.md`).

## Textlängen-Budgets
| Schlüssel | Zeichen (höchstens) |
|---|---|
| `ui.stats.button` / `buttonKey` | 10 |
| `ui.stats.confirm`, `confirmAgain`, `reset` | 16 |
| `attr.<id>.explain` | 55 |
| `ui.stats.finalNote`, `noPoints`, `stats.answer.*` | 75 |

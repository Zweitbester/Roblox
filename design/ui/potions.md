# UI: Tränke benutzen (T-0055)

Umsetzung: `ui/PotionView.luau` (Knöpfe, Tasten), Lage in `ui/SkillBarView.luau`, `ConsumableClient.luau`, `src/shared/PotionChoice.luau`, "Benutzen" in `ui/InventoryWindowView.luau`. Texte: `data/localization/consumables.json`.

## Lage
```
PC / Gamepad (unten Mitte)                 Handy quer (rechts unten)
[1][2][3][4][5][6][✚ Q][◆ F]                  (◆)
                                                   (✚)        (6)
                                                          (5)     (3)
                                                       (4)    (2)
                                                             (1)    [Angriff]
                                                                         [Sprung]
```
- Nicht in der Seitenleiste: links liegt im Kampf der Daumen am Joystick.
- Touch: außerhalb des Skill-Bogens (quer 160 Grad, hoch 112 Grad), Manatrank in derselben Richtung weiter außen; Größe wie die Skills (mindestens 48).
- Manatrank-Knopf nur, wenn man Manatränke besitzt.
- Schmales Fenster am PC: "Skills" und "Klassen" rücken über die Leiste.

## Bedienung
| | Heiltrank | Manatrank |
|---|---|---|
| Tastatur | Q | F |
| Gamepad | LT | LB + LT |
| Touch / Maus | Knopf | Knopf |

R bleibt „Veredeln“ an der Werkbank. Feste UI-Tasten stehen in `src/shared/KeyBindings.luau` (Test gegen Doppelbelegungen).

## Zustände
Anzahl "×n" (alle Tränke der Gruppe); ohne Trank ausgegraut (Antippen erklärt, wo es welche gibt); Abklingzeit als Füllung mit Restzeit; Meldung in der Hinweiszeile der Skill-Leiste bzw. im Inventar.

## Auswahlregel
Der schwächste vorhandene Trank, der das Fehlende ganz auffüllt; reicht keiner, der stärkste. Veraltete Tränke zählen halb, bei Gleichstand die niedrigere Stufe.

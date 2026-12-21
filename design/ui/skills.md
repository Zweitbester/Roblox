# UI: Skill-Leiste und Skillbaum

> T-0019 (UI-Teil) · Stand 2026-12-19 · Umsetzung: `src/client/SkillBar.client.luau`, `src/client/ui/SkillBarView.luau`, `SkillTreeView.luau`, `SkillFormat.luau` (rein, getestet), `UiKit.luau`
> Daten: `SkillClient` (T-0019 Logik). Texte: `data/localization/client.json` (`ui.skill.*`, `skill.*`, `ui.combat.attack`). Stil: `UiTheme.luau` (neu: Zweig- und Ressourcenfarben, Zweig-Symbole).
> Keine Grafik-Assets: Skills zeigen bis zum Icon-Auftrag die ersten zwei Buchstaben des Namens (Platzhalter), Zweige erkennt man an Symbol und Farbe.

## Skill-Leiste (HUD)

Zustände je Slot (nie nur über Farbe):
| Zustand | Darstellung |
|---|---|
| leer | halbtransparent, Text "Leer", dünner Rahmen |
| bereit | Zweigfarbe als Rahmen, Namenskürzel, Zweig-Symbol (▲ Nahkampf, ● Fernkampf, ◆ Magie) oben rechts, Rang unten rechts |
| Abklingzeit | dunkler Füllstand von unten (1 = gestartet, 0 = bereit) und Restzeit als Zahl ("3.4", ab 10 s ganze Sekunden, ab 60 s "1:05") |
| keine Ressource | roter Rahmen, "!" unten links, Kürzel abgeblendet |
| lädt auf | goldener dicker Rahmen, "…" statt Kürzel (Gezielter Schuss) |

Tastenhinweis oben links im Knopf: Tastatur 1 bis 6, Gamepad X, Y, RB und LB+X, LB+Y, LB+RB (aus `skillCast.json`), Touch keiner. Mauszeiger über einem Slot: Hinweiszeile "Name · Rang · Kosten · Abklingzeit". Ablehnungen des Servers (kein Ziel, zu weit, keine Sicht, keine Ressource, betäubt ...) erscheinen 2,5 s als Text in der Hinweiszeile. Ressourcenbalken (Ausdauer orange, Mana blau) mit Text "Ausdauer 80/100"; ein Balken ohne Höchstwert entfällt (Krieger ohne Mana).

### PC / Gamepad (Querformat und Hochformat)
```
                    Hinweiszeile (Ablehnung / Slot-Info)
                   [#### Ausdauer 80/100 ##########]
                   [#### Mana 30/60 ####          ]
        [1][2][3][4][5][6]                              [Skills (K)]
```
Leiste unten Mitte, 6 x 64 Entwurfspixel mit 8 Abstand, `UIScale` = Bildschirmhöhe / 800 (0,7 bis 1,75). Knopf "Skills" unten rechts mit Tastenhinweis (K bzw. Pfeil oben auf dem Gamepad).

### Touch (Handy / Tablet)
```
Querformat (Daumen rechts):                 Hochformat:
 [Skills]                    oben rechts          [Skills]
                  (6)                                        (6)
              (5)                                         (5)
        (4)        (3)                                 (4)(3)
              (2)  [Angriff]                              (2)
         (1)       [Sprung]  <- Roblox                 (1) [Angriff] [Sprung]
 Joystick                                         Joystick
        [Ausdauer-/Manabalken Mitte unten]
```
- Innerer Bogen Slot 1 bis 3, äußerer Bogen Slot 4 bis 6, beide links über dem Angriffsknopf (`SkillFormat.arcLayout`). Querformat: Slot 1 links vom Angriffsknopf, Slot 3 darüber (180 bis 90 Grad); Hochformat: 135 bis 45 Grad, damit der Bogen nach oben statt nach links wächst und das Daumenfeld des Joysticks frei bleibt. Sprungknopf unten rechts bleibt unberührt.
- Knopfgröße mindestens 64 Pixel; reicht der Platz nach oben nicht (kleines Querformat, Platz für den "Skills"-Knopf oben rechts), schrumpfen die Knöpfe bis auf 75 % (48 Pixel, Untergrenze der Vorgabe).
- Angriffsknopf (aus `CombatInput`): Beschriftung "Angriff", Schrift 20; die Lage der Skill-Knöpfe richtet sich nach der tatsächlichen Lage dieses Knopfs.
- Tippen löst `SkillClient.activate(slot)` aus. Ein leerer Slot zeigt "Slot leer. Belege ihn im Skillbaum.". Zielen per Ziehen (Flächen-Skills): nicht Teil dieser Lieferung; bis dahin zielt die Zielhilfe (siehe offene Punkte im Bericht).
- Eingabeart wird je Bild erkannt (`isTouchMode`): Touch zuletzt benutzt = Bogen, Maus/Tastatur/Gamepad zuletzt benutzt = Leiste unten.

## Skillbaum (Taste K, Gamepad Steuerkreuz oben, Knopf "Skills")

### Ablauf
```
Leiste/K/D-Pad oben -> Fenster (nur wenn ein Charakter existiert, sonst nichts)
 Reiter Zweig (LB/RB) -> Skill in der Liste wählen -> Details
   Lernen / Aufwerten  -> LearnSkill  -> Antwort als Text (skill.answer.<code>)
   Slot 1-6 wählen     -> AssignSkillSlot (ein Skill liegt nur in einem Slot, Verschieben)
   Slot leeren         -> AssignSkillSlot(slot, nil)
 Zurücksetzen -> Bestätigungsdialog mit Kosten -> ResetSkills -> Antwort als Text
 B / Schließen / K     -> Fenster zu (offener Dialog: zuerst nur der Dialog)
```
Vorauswahl: Zweig der Affinität der Klasse, erster Skill der ersten Reihe.

### Wireframe (Querformat)
```
+----------------------------------------------------------------------+
| Skills                                   [A wählen B schließen LB/RB] |
| Freie Skillpunkte: 7  ·  Stufe 12                                     |
| [✓ ★ ▲ Nahkampf  ] [  ● Fernkampf   ] [  ◆ Magie       ]            |
| [   12 Punkte    ] [   0 Punkte     ] [   3 Punkte     ]            |
| +-------------------------+ +--------------------------------------+ |
| | Reihe 1: von Anfang an..| | Wirbelhieb                           | |
| | [✓ Wuchtschlag [1] ●●○○○] ▲ Nahkampf · Reihe 2                  | |
| | [  Fußtritt        ○○○··] | Kreis um sich ...                    | |
| | Reihe 2: 5 Punkte ... frei| Rang 2 von 5   ●●○○○                | |
| | [  Wirbelhieb      ●○○○○] | 25 Ausdauer · 8 s Abklingzeit        | |
| |  ...                     | [Aufwerten auf Rang 3 – Kosten: 1]    | |
| |                          | Auf Slot legen                        | |
| |                          | [1][2][3][4][5][6]   [Slot leeren]    | |
| +-------------------------+ +--------------------------------------+ |
| (Meldung: Antwort des Servers, Fehler in Hellrot)                     |
| [ Zurücksetzen ]                                  [   Schließen   ]  |
+----------------------------------------------------------------------+
```
Hochformat: Liste oben (50 %), Details darunter, Reiter und Fußzeile gleich. Gesperrte Reihen: Kopf "gesperrt", Einträge gedämpft, Rangpunkte bleiben sichtbar; ein gesperrter Skill kann gewählt werden und erklärt in den Details, warum er gesperrt ist.

Rangpunkte als Text: ● erreicht, ○ noch möglich, · über der Obergrenze ohne Affinität (Rang 3). "★" am Reiter = Affinität (Rang bis 5).

### Ablehnungen verständlich
Lernen/Slot/Zurücksetzen: `skill.answer.<code>` (tierLevel "Deine Stufe ist noch zu niedrig für diese Reihe.", tierPoints, noPoints, affinityCap, maxRank, noGold, nothingToReset ...). Die Schaltfläche "Lernen" bleibt wählbar, auch wenn der Kauf nicht möglich ist: Tippen zeigt den Grund (auch für Gamepad und Screenreader-Nutzung ohne Farbe); der Grund steht zusätzlich dauerhaft unter der Schaltfläche. Unbekannter Code: "Das hat nicht geklappt." Fehlt die Antwort: `noAnswer`.

### Zurücksetzen
Dialog "Skills zurücksetzen?" mit Text "Alle Ränge und Slots werden geleert ..." und Kosten ("kostenlos (das erste Mal)" oder "{n} Gold" aus `getView().resetCost`). Voreinstellung (Gamepad-Fokus) ist "Abbrechen". Ist nichts ausgegeben, erscheint "Es gibt nichts zurückzusetzen." ohne Dialog. Während der Dialog offen ist, ist der Rest des Fensters gesperrt (`Interactable = false`).

## Bedienung
| Eingabe | Aktion |
|---|---|
| Touch / Maus | Skill-Knopf tippen/klicken; Skillbaum: Reiter, Liste, Schaltflächen; Listen per Wischen/Mausrad scrollen |
| Tastatur | 1 bis 6 lösen aus, K öffnet/schließt den Skillbaum; Tab/Pfeile über die GuiService-Auswahl |
| Gamepad | X, Y, RB (mit LB gehalten Slot 4 bis 6); Steuerkreuz oben öffnet den Skillbaum; im Fenster Stick/Steuerkreuz = Auswahl (Reiter, Liste, Details und Fußzeile sind `SelectionGroup`s), A = aktivieren, B = Dialog/Fenster zu, LB/RB = Zweig wechseln; während das Fenster offen ist, lösen Skill- und Angriffstasten nichts aus |

## Barrierefreiheit
- Textgröße mindestens 16 (Entwurfspixel), Touch-Ziele 56 bis 64, im Bogen mindestens 48 Pixel.
- Kontrast Text auf Fläche über 4,5 : 1 (Farben aus `UiTheme`); Zweigfarben (hell, auf dunkler Fläche) nur als Zusatz zu Symbol (▲ ● ◆) und Text. Ressourcen: Farbe plus Text mit Zahlen. Auswahl: Haken und dicker Rahmen, nicht nur Farbe. Keine Sperre nur durch Grau: Text "gesperrt".
- Keine Bildschirmwackel-, Blitz- oder Pulsanimation; die Abklingzeit-Anzeige ist ein ruhiger Füllstand (nichts abzuschalten).
- Alle Texte über `UiText` (de/en).

## Ereignisse / Schnittstellen
- Liest nur `SkillClient` (`getSlots`, `getResources`, `getView`, `getConfig`, `canLearn`, `learn`, `assign`, `reset`, `activate`, `onChanged`, `onFeedback`). Keine neuen Remotes, keine Logik im UI.
- UI-Sounds (Vorschlag an sound-designer): Slot ausgelöst (kein eigener Ton nötig, Skill-Ton kommt vom Skill), "keine Ressource" (kurzer dumpfer Ton, Hook: `onFeedback` Rejected/noResource und `activate` -> noResource), Skillbaum öffnen/schließen, Lernen/Aufwerten (Erfolg), Ablehnung, Slot belegen, Zurücksetzen bestätigen.
- Icons (Vorschlag an pixel-artist): 24 Skill-Symbole (je Zweig 8, 64 x 64 und 32 x 32, Rahmenform je Zweig), Symbol für den Angriffsknopf, Zweig-Symbole (Nahkampf, Fernkampf, Magie).

## Nachtrag T-0041 (Ränge durch Nutzung, Wut/Energie, Gedächtnis)

- Ressourcenbalken über der Leiste: Wut (rot-orange), Energie (gelbgrün), Mana (hellblau), je mit Namen und Zahl ("Wut 40/200"). Sichtbar nur, was ein belegter Skill nutzt (ohne belegte Slots alle mit Höchstwert). Reicht eine Ressource für einen belegten Skill nicht, bekommt ihr Balken roten dicken Rahmen und ein "!" vor dem Text; der Slot hat den roten Rahmen und "!". Tippen auf den Slot: Hinweiszeile "Nicht genug Wut." (bzw. Energie/Mana).
- Slot unten rechts: "R3" (Rang). Rang-Aufstieg: goldene Meldung 4 s über der Hinweiszeile ("Skill: Rang 5", Zeile 2 "Neuer Bonus: ..." bei Rang 5/8/10).
- Skillbaum: Kopf "Gedächtnis: 12 von 30 · Frei: 18 · Stufe 14", Reiter "n Gedächtnis". Details: Rangpunkte, Rang-XP-Balken ("Rang 2: 26 / 40 Rang-XP", am Maximum "Höchster Rang erreicht"), Abschnitt "Rang-Boni" mit drei Zeilen (Status "✓ Rang 5 erreicht" / "Ab Rang 8" / "Rang 10: nur mit Affinität erreichbar", Wirkung darunter; nicht umgesetzte Wirkungen zusätzlich "Bald verfügbar"), dann "Lernen – n Gedächtnispunkte" oder "Vergessen" (Rückfrage mit Gedächtnis-Rückgabe, Goldkosten, "Rang und Rang-XP bleiben erhalten", Hinweis auf Slot). Abbrechen ist vorgewählt (Gamepad), Esc/B bricht ab.
- Klassenfenster, Reiter Sammlung: Abschnitt "Klassen-Skills" mit Rang (n von max) und Rang-XP; gesperrte Skills "noch gesperrt"; passive ohne Rang.
- Gerätetest: PC (K, C), Handy hochkant/quer, Gamepad (A wählen, B zu, LB/RB Zweig).


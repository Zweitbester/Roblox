# UI: Klassenfenster und Hinweise

> T-0034 · Stand 2026-12-19 · Umsetzung: `src/client/ClassClient.luau` (Zustand, Aufrufe), `src/client/Classes.client.luau` (Taste C, Gamepad Steuerkreuz unten), `src/client/ui/ClassWindowView.luau` (Fenster), `ClassNoticeView.luau` (Hinweise im Spielbild), `ClassFormat.luau` (rein, getestet), `ClassText.luau`, `ClassUi.luau` (Verbindung zum Skillbaum), Knopf "Klassen" in `SkillBarView.luau`.
> Daten: Remotes aus `production/handoffs/T-0028.md` (`GetClasses`, `SetClasses`, `CombineClasses`, `ReadBook`, `OfferTraining`, `StartTraining`, `StopTraining`, `ClassesChanged`, `ClassFeedback`). Texte: `data/localization/client.json` (`ui.class.*`, `class.*`). Stil: `UiTheme` (neu: `UiTheme.rarity`, nur additiv).
> Keine Grafik-Assets: Klassen zeigen Name, Seltenheit mit Ziffer und Zweig-Symbol; Klassen-Icons wären ein Auftrag an den pixel-artist.

## Ablauf
```
Taste C / Steuerkreuz unten / Knopf "Klassen" -> Fenster (nur mit Charakter; schließt den Skillbaum)
 Reiter (LB/RB): Sammlung | Kombinieren | Weitergabe
  Sammlung:    Klasse wählen -> Als Hauptklasse / Als Nebenklasse / Nebenklasse entfernen -> SetClasses
  Kombinieren: Rezept wählen -> Vorschau -> "Kombinieren ..." -> Dialog (Verlust genannt, 1 s halten) -> CombineClasses
  Weitergabe:  Buch lesen (ReadBook) · Angebot annehmen (StartTraining) · Sitzung beenden (StopTraining)
               Training anbieten: Klasse + Spieler wählen (OfferTraining)
 B / Schließen / C -> Fenster zu (offener Dialog: zuerst nur der Dialog)
```

## Wireframe Querformat (Reiter Sammlung)
```
+----------------------------------------------------------------------+
| Klassen                                  [A wählen B schließen LB/RB] |
| Haupt: Krieger  ·  Neben: keine                                       |
| [✓ Sammlung       ] [  Kombinieren    ] [  Weitergabe    ]            |
| +---------------------------+ +-------------------------------------+ |
| | [✓ Krieger · Hauptklasse  ] | Krieger                             | |
| | [  Gewöhnlich (I) · Rang 4] | Gewöhnlich (I)                      | |
| | [  Magier · Nebenklasse   ] | Zweig: ▲ Nahkampf                   | |
| | [  Selten (III) · Rang 10 ] | Frontkämpfer, hält Gegner auf sich. | |
| | [  Jäger                  ] | Rang 4 von 10                       | |
| | [  Gewöhnlich (I) · wird  ] | [#######-----]                      | |
| | [  erlernt: 40 %          ] | Noch 80 Klassenpunkte bis Rang 5    | |
| |                           | Einsetzen                           | |
| |                           | [ Als Hauptklasse wählen ]          | |
| |                           | [ Als Nebenklasse wählen ]          | |
| +---------------------------+ +-------------------------------------+ |
| (Meldung: Antwort des Servers, Fehler in Hellrot)                     |
|                                                    [   Schließen   ]  |
+----------------------------------------------------------------------+
```
Hochformat: Liste oben (45 %), Details darunter; Reiter und Fußzeile gleich. Reiter "Weitergabe" nutzt die ganze Breite (eine Spalte, scrollbar).

### Reiter Kombinieren (Detail rechts)
```
Du gibst
 • Krieger · Meisterschaft erreicht
 • Kleriker · Rang 4 von 10
Du erhältst
 Feldkaplan                      (unbekanntes Rezept: großes "?" und Hinweistext)
 Ungewöhnlich (II)
 Kosten und Voraussetzungen: • 500 Gold  • (Stufe, Material, Prüfung, Sperrfrist je Seltenheit)
 Achtung: Krieger und Kleriker gehen in der neuen Klasse auf ... (rot, fett)
 [ Kombinieren ... ]  Grund dauerhaft darunter (Rezept unbekannt / nicht gemeistert)

Dialog "Klassen kombinieren?"  Text, Verlust (rot), Kosten
 [ Abbrechen ]   (Voreinstellung, Gamepad-Fokus)
 [ Halten zum Bestätigen ]   Füllstand 1 s (aus classes.json combination.confirmHoldSeconds)
```
Silhouetten: Rezepte erscheinen, sobald eine Eingangsklasse gemeistert ist; das Ergebnis bleibt "?" bis zum Rezept. Reihenfolge: bereit, bekannt, Silhouette; dann Seltenheit.

### Reiter Weitergabe
Abschnitte untereinander: Klassenbuch lesen (Text, Liste der Bücher aus dem Inventar falls angebunden, Knopf), Trainingsangebot an dich (Annehmen), Laufendes Training (Balken, Zeit, Beenden), Training anbieten (Klasse wählen, Spielerliste mit "nah"/"zu weit weg"; Meister-Klassen = Rang 10). Zeiten und Abstände laufen im Takt von 0,5 s weiter, ohne die Liste neu zu bauen.

## Hinweise im Spielbild (ClassNoticeView)
Oben Mitte unter der Roblox-Leiste, Breite höchstens 460, übereinander: Rückmeldung (4 s: Rang, neue Klasse, Buch, Trainingsende mit Grund), Angebot (Text, Restzeit, [Annehmen] [Später]), laufende Sitzung (Balken, Zeit, [Beenden]). Auf dem Gamepad sind die Knöpfe nicht wählbar (sie stören die Auswahl im Spiel); der Text nennt stattdessen die Taste des Klassenfensters, wo das Angebot angenommen wird.

## Seltenheit (nicht nur Farbe)
Name plus Ziffer: Gewöhnlich (I), Ungewöhnlich (II), Selten (III), Episch (IV), Legendär (V). Die Farbe (`UiTheme.rarity`) ist Zusatz an Rahmen und Titel.

## Antwortcodes
Alle Codes aus T-0028 haben `class.answer.<code>`; dazu clientseitig `unknown`, `noAnswer`, `noMain`, `alreadyMain`, `alreadySub`, `acquiring`. `requirementMissing:<Name>` hängt `class.requirement.<Name>` an. Eine Ablehnung zeigt die Meldezeile unten (Fehler in Hellrot); die Schaltfläche bleibt wählbar, auch wenn die Vorprüfung "nicht möglich" sagt (Tippen zeigt den Grund, dauerhaft steht er darunter).

## Bedienung
| Eingabe | Aktion |
|---|---|
| Touch / Maus | Knopf "Klassen" (neben "Skills"), Reiter, Listen, Schaltflächen; Bestätigung: Knopf gedrückt halten, bis er voll ist; Listen per Wischen/Mausrad |
| Tastatur | C öffnet/schließt; Tab/Pfeile über die GuiService-Auswahl; Bestätigung: Eingabetaste halten |
| Gamepad | Steuerkreuz unten öffnet; Stick/Steuerkreuz = Auswahl, A = aktivieren (im Dialog A halten), B = Dialog/Fenster zu, LB/RB = Reiter; Skill-/Angriffstasten ruhen bei offenem Fenster |

## Barrierefreiheit
Textgröße mindestens 16, Touch-Ziele 56 (Hinweisknöpfe 48), Kontrast aus `UiTheme`, Seltenheit mit Ziffer, Auswahl mit Haken und dickem Rahmen, kein Blitzen oder Wackeln, kein Zeitdruck außer dem Angebot (60 s, mit Restzeit). Wer nicht halten kann: Halten ist 1 s und läuft auch per Tastatur; ein Ersatz ohne Halten steht nicht im Plan (offener Punkt im Bericht).

## Schnittstellen
- Liest nur `ClassClient` (`getView`, `getEntry`, `getTraining`, `getBooks`, `choose`, `combine`, `readBook`, `offerTraining`, `acceptOffer`, `dismissOffer`, `stopTraining`, `onChanged`, `onFeedback`, `setBookSource`). Keine Logik im UI.
- Inventar (T-0030) ruft `ClassClient.setBookSource(function() return { { itemId = ..., label = ... } } end)` auf; ohne Quelle sendet "Buch lesen" einen Platzhalter und der Server antwortet `noBook`.
- UI-Sounds (Vorschlag an sound-designer): Fenster öffnen/schließen, Klasse wählen, Hauptklasse gesetzt, Halten (steigender Ton), Kombination geglückt (großer Jingle), Buch gelesen, Angebot erhalten, Training gestartet/beendet, Rang erreicht, Ablehnung.
- Icons (Vorschlag an pixel-artist): 51 Klassen-Symbole (Rahmenform je Seltenheit, 64 und 32 Pixel), Symbol Klassenbuch, Symbol Training.

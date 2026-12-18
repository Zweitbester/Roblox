# Übergabebericht T-0008 (Teil Welt) – level-designer

## Geändert
- `design/world/world-plan.md`: Hauptstadt (x1, einziges Portal) vs. Dörfer (kein Portal/Wegstein), globales Themen-Tor mit Boss-Respawn, Gatekeeper-Regeln (Zahlen verwiesen auf `stats.md`/`crafting.md`), Abschnitt „Dörfer und Eroberung“ inkl. Gilden-Aufträgen, Dörfer-Überblick, offene Fragen ersetzt.
- `design/world/themes/01..10-*.md`: Hauptstadt-Markierung in der Ebenentabelle, Dorf-Markierung, Abschnitt „Siedlungen“ (Name, Ebene, Stimmung, Dienste, erobernde Familie, Hort-Anführer, Eroberungszustände).
- `design/world/bestiary.md`: Abschnitt „Eroberung“ mit Regeln und 25 Hort-Anführern (eigene Namen).

## Ergebnis
25 Dörfer (Wälder 2, Seen 3, Jungle 3, Sumpf 2, Berge 2, Schnee 2, Wüste 3, Höhlen 3, Himmel 3, Hölle 2), je auf Ebenen ohne Hort/Wegstein/Boss.

## Offene Punkte
1. Portal-Funktion nicht definiert (Annahme: verbindet Hauptstädte und Hub).
2. „Dörfer der Ebene“ als „desselben Themas“ gelesen.
3. Dörfer ohne Handelskontor (Annahme).
4. Respawn-Zeiten, Fraktionsschwellen, Hauptstadt-Belagerungsfolgen: game-designer.
5. Dorf-Layouts für ASCII-Level und 25 Anführer-Modelle/Asset-Bedarf: Folgetickets (level-designer, 3d-artist); Status-Trigger (Dorf erobert) für gameplay-programmer.
- Kein Code, kein Build nötig.

## Nachtrag (Teamlead-Entscheidung, Angleichung an stats.md und market.md)
- Tor sperrt nur Spieler, die die nächste Hauptstadt noch nie betreten haben; wer sie betreten hat, behält Portal und Wegstein. Aussage „Boss erneut besiegen“ gestrichen.
- Handelskontor in jeder Hauptstadt und jedem Dorf; bei Eroberung gesperrt. Annahme „Dörfer ohne Kontor“ entfällt.
- Jede Boss-Arena hat einen Rückkehrpunkt davor (kein Wegstein). Folgeaufgabe: bei den ASCII-Leveln der Boss-Ebenen einplanen, Marker in `design/levels/legend.md` ggf. ergänzen.
- Annahmen Portal-Funktion und „Dörfer desselben Themas“ bestätigt; offene Punkte 1-3 sind erledigt.
- Geändert: `world-plan.md`, `themes/01..10-*.md`.

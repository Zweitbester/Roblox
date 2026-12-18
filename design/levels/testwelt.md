# Level: Testwelt

**Ziel:** Technischer Test (kein Spielkonzept). Laufen, Springen, Stufen erklimmen mit der Standardsteuerung von Roblox.

**Größe:** 24 x 12 Felder, rundum Wand. Ein Spielerstart `P` (Spalte 3, Reihe 2).

## Aufbau
- West: freier Platz, 8 x 10 Felder Boden, mit dem Start.
- Mitte: Gang, 4 Felder lang, 1 Feld breit, zwischen Wänden (Reihe 8).
- Ost: Raum mit freier Fläche; in der Nordost-Ecke Treppe und Podest.
- Treppe: 2 Felder breit, von Süden nach Norden `1` -> `2` -> `3`, links von Wand `#` begrenzt, rechts Außenwand.
- Podest: 10 x 3 Felder aus `3` im Norden des Ostraums. Südkante ist Wand, Westkante Wand: der einzige Zugang ist die Treppe.

## Spannungskurve
Ruhig und ohne Gegner: Start im offenen Platz (Bewegung testen) -> enger Gang (Orientierung) -> Treppe (Springen, Stufen) -> Podest als Ziel mit Überblick.

## Neue Elemente
Stufen 1-3, Gang, Podest. Keine Gegner, Items, Secrets.

## Metriken
Stufe = 3 Studs, Feld = 8 Studs (Startwerte). Podest = 9 Studs hoch.

## Risiko
Standard-Sprunghöhe in Roblox liegt bei etwa 7,2 Studs: jede Stufe (3 Studs) ist erreichbar, das Podest (9 Studs) nur über die Treppe. Im Playtest bestätigen.

## Playtest-Schritte (Mensch)
1. Start, über den Platz laufen und springen.
2. Durch den Gang in den Ostraum.
3. Treppe hinauf bis zum Podest.
4. Prüfen, ob das Podest von keiner anderen Stelle aus erreichbar ist.

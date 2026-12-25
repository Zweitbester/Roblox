"""Lebensraeume der Wald-Gegner (T-0063): wo welche Art auf der Karte stehen darf.

Gemeinsame Quelle fuer make_waldebenen.py (Platzierung) und check_habitats.py (Pruefung). Koordinaten hier 0-basiert
(x = Spalte - 1, y = Reihe - 1), Rechtecke als (x0, x1, y0, y1) einschliesslich.

Merkmale eines Feldes (tags):
  dorf   in einer Siedlung (Stadt, Dorf): hier steht kein Gegner
  lager  in einem Raeuberlager
  weg    hoechstens ROAD_REACH Felder von einem Weg
  tief   viele Baeume ringsum (DEEP_TREES im Fenster von 9 x 9 Feldern), weder Weg noch Lager
  licht  alles, was nicht tief ist
  wasser Wasser in hoechstens WATER_REACH Feldern
  fels   Gelaendestufe in hoechstens ROCK_REACH Feldern
  pilz   Pilzhain (Sporlinge)
  hain   alter Hain mit Steinringen bzw. Kronen (Baumhexen)
Baeume stehen im Level als '#' (einzeln stehend); als Baum zaehlt jedes '#' im Fenster.
"""

ROAD_REACH = 4
WATER_REACH = 4
ROCK_REACH = 3
DEEP_REACH = 4
DEEP_TREES = 9
VILLAGE_MARGIN = 3  # Gegner halten diesen Abstand zum Rand einer Siedlung

# Art -> (mindestens eines davon, keines davon)
SPECIES: dict[str, tuple[set[str], set[str]]] = {
    "waldraeuber": ({"lager", "weg"}, {"dorf"}),
    "dornenhase": ({"licht"}, {"dorf", "lager"}),
    "wurzelkriecher": ({"licht", "tief", "fels"}, {"dorf", "lager"}),
    "grauwolf": ({"licht", "tief"}, {"dorf", "lager"}),
    "sporling": ({"pilz"}, {"dorf", "lager"}),
    "hornkeiler": ({"wasser", "tief", "fels"}, {"dorf", "lager"}),
    "baumhexe": ({"hain"}, {"dorf", "lager"}),
    "nachtkauz": ({"tief", "fels", "hain"}, {"dorf", "lager"}),
    "rindenwaechter": ({"tief", "fels", "hain"}, {"dorf", "lager"}),
    "gluehwisp": ({"wasser", "tief", "hain"}, {"dorf", "lager"}),
}

WHOLE = (1, 62, 1, 62)

# Je Ebene: Siedlungen, Lager, Wege, Pilzhaine, alte Haine
PLACES: dict[int, dict[str, list[tuple[int, int, int, int]]]] = {
    1: {"dorf": [(16, 47, 6, 32)], "weg": [(48, 62, 18, 21), (2, 15, 18, 21), (30, 33, 33, 45)]},
    2: {"weg": [(1, 62, 31, 34)]},
    3: {
        "dorf": [(19, 45, 19, 45)],
        "lager": [(46, 58, 44, 55)],
        "weg": [(1, 18, 29, 34), (46, 62, 29, 34)],
        "pilz": [WHOLE],
    },
    4: {
        "lager": [(34, 54, 24, 42)],
        "weg": [(1, 22, 5, 10), (19, 24, 5, 32), (19, 36, 27, 32), (52, 62, 31, 36), (57, 62, 36, 53), (50, 62, 48, 55)],
    },
    5: {"weg": [(28, 35, 28, 35)]},
    6: {"weg": [(1, 8, 40, 43), (56, 62, 30, 33)]},
    7: {"weg": [(1, 11, 29, 34), (54, 62, 29, 34)]},
    8: {
        "dorf": [(3, 24, 14, 50)],
        "weg": [(1, 26, 29, 34), (60, 62, 29, 34)],
        "pilz": [(26, 62, 2, 62)],
        "hain": [(26, 62, 14, 50)],
    },
    9: {
        "lager": [(28, 37, 44, 55), (48, 58, 44, 56)],
        "weg": [(1, 18, 28, 35), (19, 27, 30, 32), (28, 36, 28, 35), (31, 33, 18, 43), (38, 47, 11, 13), (38, 47, 48, 50), (59, 62, 47, 50)],
    },
    10: {"weg": [(1, 34, 50, 55), (29, 35, 37, 55)]},
}


def inside(rects: list[tuple[int, int, int, int]], x: int, y: int, margin: int = 0) -> bool:
    return any(x0 - margin <= x <= x1 + margin and y0 - margin <= y <= y1 + margin for x0, x1, y0, y1 in rects)


def window(grid, x: int, y: int, reach: int):
    for yy in range(max(0, y - reach), min(len(grid), y + reach + 1)):
        for xx in range(max(0, x - reach), min(len(grid[yy]), x + reach + 1)):
            yield xx, yy, grid[yy][xx]


def tags(grid, layer: int, x: int, y: int) -> set[str]:
    places = PLACES[layer]
    out = {name for name in ("lager", "pilz", "hain") if inside(places.get(name, []), x, y)}
    if inside(places.get("dorf", []), x, y, VILLAGE_MARGIN):
        out.add("dorf")
    if inside(places.get("weg", []), x, y, ROAD_REACH):
        out.add("weg")
    trees = sum(1 for xx, yy, ch in window(grid, x, y, DEEP_REACH)
                if ch == "#" and 0 < xx < len(grid[0]) - 1 and 0 < yy < len(grid) - 1)
    out.add("tief" if trees >= DEEP_TREES and not out & {"weg", "lager", "dorf"} else "licht")
    if any(ch == "~" for _, _, ch in window(grid, x, y, WATER_REACH)):
        out.add("wasser")
    if any(ch.isdigit() for _, _, ch in window(grid, x, y, ROCK_REACH)):
        out.add("fels")
    return out


def allowed(species: str, found: set[str]) -> bool:
    need, forbidden = SPECIES[species]
    return bool(need & found) and not forbidden & found

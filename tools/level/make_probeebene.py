"""Erzeugt data/levels/probeebene.txt: eine volle 64 x 64 Probeebene fuer das Instanzbudget (T-0024).

Reproduzierbar (feste Zufallszahlen). Die Ebene ist ein Waldstueck: Randwand, verstreute Baeume (Wand),
Teiche, Huegel mit Treppen, ein Hort mit Monster-Spawns, Ausgaenge links (<) und rechts (>).
Sie erfuellt die Regeln des Ebenentyps "normal". Kein Spiellevel, nur Messobjekt.

Aufruf:  .venv/Scripts/python tools/level/make_probeebene.py [--count]
  ohne Parameter: schreibt die Datei; --count: zusaetzlich die erwartete Instanzzahl mit
  Zusammenfassen (gleiches Verfahren wie src/shared/CellMerge.luau, Kantenlaenge hoechstens 16).
"""

import random
import sys
from pathlib import Path

SIZE = 64
MAX_SPAN = 16
SEED = 24
TREE_SHARE = 0.10
MONSTER_SPAWNS = 24
OUTPUT = Path(__file__).resolve().parents[2] / "data" / "levels" / "probeebene.txt"


def build() -> list[list[str]]:
    rng = random.Random(SEED)
    grid = [["."] * SIZE for _ in range(SIZE)]

    for i in range(SIZE):
        grid[0][i] = grid[SIZE - 1][i] = "#"
        grid[i][0] = grid[i][SIZE - 1] = "#"

    for row in range(1, SIZE - 1):
        for column in range(1, SIZE - 1):
            if rng.random() < TREE_SHARE:
                grid[row][column] = "#"

    def fill(row0: int, row1: int, col0: int, col1: int, char: str) -> None:
        for row in range(row0, row1 + 1):
            for column in range(col0, col1 + 1):
                grid[row][column] = char

    # Teiche (Wasser ersetzt den Boden)
    for row0, row1, col0, col1 in ((10, 16, 10, 20), (40, 47, 44, 55), (22, 26, 30, 34)):
        fill(row0, row1, col0, col1, "~")

    # Huegel mit Treppe: Stufen 1 bis 4 nebeneinander
    fill(50, 56, 6, 22, ".")
    for step in range(1, 5):
        fill(51, 54, 8 + step * 2, 9 + step * 2, str(step))

    # Plateau mit zwei Hoehen
    fill(8, 14, 40, 52, ".")
    fill(9, 13, 42, 50, "2")
    fill(10, 12, 44, 48, "3")

    # Hort: 7 x 7 Bereich, in der Mitte ein M
    fill(28, 36, 40, 48, ".")
    fill(29, 35, 41, 47, "H")
    grid[32][44] = "M"

    # Monster-Spawns im Wald
    placed = 0
    while placed < MONSTER_SPAWNS:
        row, column = rng.randrange(2, SIZE - 2), rng.randrange(2, SIZE - 2)
        if grid[row][column] == ".":
            grid[row][column] = "M"
            placed += 1

    # Ausgaenge (4 Felder breit, Vorplatz frei) und Spielerstart
    fill(30, 33, 1, 6, ".")
    fill(30, 33, SIZE - 7, SIZE - 2, ".")
    for row in range(30, 34):
        grid[row][0] = "<"
        grid[row][SIZE - 1] = ">"
    grid[31][3] = "P"
    return grid


def count_instances(grid: list[list[str]]) -> tuple[int, int]:
    """Zaehlt Instanzen ohne und mit Zusammenfassen (Greedy wie CellMerge.merge)."""
    groups: dict[str, set[tuple[int, int]]] = {}
    single = 0
    for row, line in enumerate(grid):
        for column, char in enumerate(line):
            if char == "P":
                single += 1
                continue
            if char == "~":
                keys = ["WaterBed", "Water"]
            else:
                keys = ["Floor"]
                if char == "#":
                    keys.append("Wall")
                elif char.isdigit():
                    keys.append("Block" + char)
                elif char == "B":
                    keys.append("BossArena")
                elif char in "RWMH<>OT":
                    single += 1
            for key in keys:
                groups.setdefault(key, set()).add((column, row))
    unmerged = single + sum(len(cells) for cells in groups.values())
    rects = 0
    for cells in groups.values():
        free = set(cells)
        for column, row in sorted(cells, key=lambda c: (c[1], c[0])):
            if (column, row) not in free:
                continue
            width = 1
            while width < MAX_SPAN and (column + width, row) in free:
                width += 1
            depth = 1
            while depth < MAX_SPAN and all((column + k, row + depth) in free for k in range(width)):
                depth += 1
            for dr in range(depth):
                for dc in range(width):
                    free.discard((column + dc, row + dr))
            rects += 1
    return unmerged, single + rects


def main() -> None:
    grid = build()
    text = "\n".join("".join(line) for line in grid) + "\n"
    OUTPUT.write_text(text, encoding="utf-8", newline="\n")
    print(f"geschrieben: {OUTPUT}")
    if "--count" in sys.argv:
        unmerged, merged = count_instances(grid)
        print(f"Instanzen ohne Zusammenfassen: {unmerged}, mit Zusammenfassen: {merged}")


if __name__ == "__main__":
    main()

"""Erzeugt die zehn Wald-Ebenen (data/levels/wald01_... bis wald10_...) und data/world/layerMonsters.json (T-0025).

Reproduzierbar (feste Zufallszahlen je Ebene). Jede Ebene ist 64 x 64 Felder gross (Weltplan). Aufruf:
    C:/Python315/python.exe tools/level/make_waldebenen.py
Danach pruefen:  C:/Python315/python.exe tools/level/check_levels.py

Koordinaten im Skript: grid[y][x], 0-basiert. In layerMonsters.json sind Spalten und Reihen 1-basiert (wie der Parser).
Quellen: design/world/themes/01-waelder.md, design/world/bestiary.md, design/levels/legend.md.
"""

import json
import math
import random
from pathlib import Path

from check_levels import arrival_cell, safe_arrival_cells

ROOT = Path(__file__).resolve().parents[2]
LEVELS = ROOT / "data" / "levels"
S = 64
WORLD = json.loads((ROOT / "data" / "balance" / "world.json").read_text(encoding="utf-8"))
ARRIVAL_SAFE = safe_arrival_cells(WORLD["cellSize"])  # Felder, T-0053 (Herleitung in check_levels.py)

NAMES = {
    1: "wald01_lindenrast",
    2: "wald02_birkenallee",
    3: "wald03_pilzgrund",
    4: "wald04_raeuberschlucht",
    5: "wald05_dornenhecken",
    6: "wald06_nachtforst",
    7: "wald07_keilersuhle",
    8: "wald08_hexenhain",
    9: "wald09_wipfelweg",
    10: "wald10_eichenthron",
}

WALKABLE_FIXABLE = set(".~123456789")


class Layer:
    def __init__(self, number: int, fill: str = ".") -> None:
        self.number = number
        self.rng = random.Random(1000 + number)
        self.g = [[fill] * S for _ in range(S)]
        for i in range(S):
            self.g[0][i] = self.g[S - 1][i] = "#"
            self.g[i][0] = self.g[i][S - 1] = "#"
        self.zones: list[dict] = []
        self.gather_zones: list[dict] = []
        self.hort_species: list[str] = []
        self.npcs: dict[str, list[dict]] = {"vendors": [], "stations": []}

    # ---- Grundwerkzeuge -------------------------------------------------
    def rect(self, x0: int, x1: int, y0: int, y1: int, ch: str) -> None:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if 0 <= x < S and 0 <= y < S:
                    self.g[y][x] = ch

    def set(self, x: int, y: int, ch: str) -> None:
        self.g[y][x] = ch

    def disc(self, cx: float, cy: float, r: float, ch: str, only: str = "") -> None:
        for y in range(1, S - 1):
            for x in range(1, S - 1):
                if math.hypot(x - cx, y - cy) <= r and (only == "" or self.g[y][x] in only):
                    self.g[y][x] = ch

    def trees(self, share: float, x0: int = 1, x1: int = S - 2, y0: int = 1, y1: int = S - 2) -> None:
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                if self.g[y][x] == "." and self.rng.random() < share:
                    self.g[y][x] = "#"

    def path(self, pts: list[tuple[int, int]], width: int) -> None:
        half = width // 2
        for (ax, ay), (bx, by) in zip(pts, pts[1:]):
            steps = max(abs(bx - ax), abs(by - ay), 1)
            for i in range(steps + 1):
                x = round(ax + (bx - ax) * i / steps)
                y = round(ay + (by - ay) * i / steps)
                for dy in range(-half, width - half):
                    for dx in range(-half, width - half):
                        px, py = x + dx, y + dy
                        if 1 <= px < S - 1 and 1 <= py < S - 1:
                            self.g[py][px] = "."

    def exit_west(self, y0: int, y1: int, lead: int = 4) -> None:
        for y in range(y0, y1 + 1):
            self.g[y][0] = "<"
            for x in range(1, lead + 1):
                self.g[y][x] = "."

    def exit_east(self, y0: int, y1: int, lead: int = 4) -> None:
        for y in range(y0, y1 + 1):
            self.g[y][S - 1] = ">"
            for x in range(S - 1 - lead, S - 1):
                self.g[y][x] = "."

    # ---- Erreichbarkeit ---------------------------------------------------
    @staticmethod
    def height(ch: str) -> int:
        return int(ch) if ch.isdigit() else 0

    def find(self, ch: str) -> list[tuple[int, int]]:
        return [(x, y) for y in range(S) for x in range(S) if self.g[y][x] == ch]

    def reach(self) -> set[tuple[int, int]]:
        start = self.find("P")[0]
        seen = {start}
        stack = [start]
        while stack:
            x, y = stack.pop()
            h = self.height(self.g[y][x])
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < S and 0 <= ny < S) or (nx, ny) in seen:
                    continue
                c = self.g[ny][nx]
                if c == "#":
                    continue
                if abs(self.height(c) - h) > 1:
                    continue
                seen.add((nx, ny))
                stack.append((nx, ny))
        return seen

    def seal_pockets(self) -> None:
        """Nicht erreichbare Boden-, Block- und Wasserfelder werden zu Wand (Baum)."""
        seen = self.reach()
        for y in range(S):
            for x in range(S):
                if (x, y) not in seen and self.g[y][x] in WALKABLE_FIXABLE:
                    self.g[y][x] = "#"

    # ---- Monster-Spawns -----------------------------------------------------
    def arrivals(self) -> list[tuple[float, float, float]]:
        """Sperrkreise um die Ankunftsfelder neben < und > (T-0053). Erst nach exit_* und seal_pockets gueltig."""
        cells = (arrival_cell(self.g, ch, WORLD["arrivalDistanceCells"]) for ch in "<>")
        return [(c[0], c[1], ARRIVAL_SAFE) for c in cells if c is not None]

    def scatter(
        self,
        count: int,
        rect: tuple[int, int, int, int],
        species: list[str],
        min_dist: float = 6,
        safe: list[tuple[float, float, float]] | None = None,
    ) -> None:
        """Setzt count Spawnpunkte M in rect (x0, x1, y0, y1) auf erreichbare Bodenfelder."""
        x0, x1, y0, y1 = rect
        seen = self.reach()
        keep_away: list[tuple[float, float, float]] = list(safe or []) + self.arrivals()
        for ch, radius in (("P", 12), ("<", 10), (">", 6), ("R", 10), ("W", 8), ("O", 8)):
            for x, y in self.find(ch):
                keep_away.append((x, y, radius))
        existing = self.find("M")
        cells: list[tuple[int, int]] = []
        placed = 0
        tries = 0
        while placed < count and tries < 20000:
            tries += 1
            x, y = self.rng.randint(x0, x1), self.rng.randint(y0, y1)
            if self.g[y][x] != "." or (x, y) not in seen:
                continue
            if any(math.hypot(x - ax, y - ay) < r for ax, ay, r in keep_away):
                continue
            if any(math.hypot(x - mx, y - my) < min_dist for mx, my in existing):
                continue
            self.g[y][x] = "M"
            existing.append((x, y))
            cells.append((x, y))
            placed += 1
        if placed < count:
            raise RuntimeError(f"Ebene {self.number}: nur {placed} von {count} M in {rect}")
        self.zones.append({"species": species, "cells": cells})

    def fixed_m(self, pts: list[tuple[int, int]], species: list[str]) -> None:
        for x, y in pts:
            assert self.g[y][x] == ".", (self.number, x, y, self.g[y][x])
            self.g[y][x] = "M"
        self.zones.append({"species": species, "cells": list(pts)})

    def finalize_zones(self) -> list[dict]:
        """B-0002: Zone = Huellrechteck der M-Felder einer Gruppe. Gewinnt (kleinste Flaeche, sonst erste, wie
        SpawnService.smallestZone) an einem M eine andere Gruppe, bekommt dieses M eine eigene 1 x 1-Zone."""
        groups = [z for z in self.zones if "cells" in z]
        out: list[dict] = []
        for z in groups:
            xs = [c[0] for c in z["cells"]]
            ys = [c[1] for c in z["cells"]]
            out.append(
                {"c0": min(xs) + 1, "r0": min(ys) + 1, "c1": max(xs) + 1, "r1": max(ys) + 1, "species": z["species"], "count": 0}
            )

        def area(q: dict) -> int:
            return (q["c1"] - q["c0"] + 1) * (q["r1"] - q["r0"] + 1)

        def winner(col: int, row: int) -> dict:
            best = None
            for q in out:
                if q["c0"] <= col <= q["c1"] and q["r0"] <= row <= q["r1"] and (best is None or area(q) < area(best)):
                    best = q
            assert best is not None
            return best

        for z, q in zip(groups, list(out)):
            for x, y in z["cells"]:
                if winner(x + 1, y + 1) is not q:
                    out.append({"c0": x + 1, "r0": y + 1, "c1": x + 1, "r1": y + 1, "species": z["species"], "count": 0})
        for z in groups:
            for x, y in z["cells"]:
                winner(x + 1, y + 1)["count"] += 1
        out = [q for q in out if q["count"] > 0]
        for z in groups:
            for x, y in z["cells"]:
                assert winner(x + 1, y + 1)["species"] == z["species"], (self.number, x, y)
        return out

    # ---- Sammelstellen (T-0036 Teil c) -------------------------------------
    def reach_without_gather(self) -> set[tuple[int, int]]:
        """Wie reach(), aber G zaehlt als Hindernis (Sammelstellen kollidieren)."""
        start = self.find("P")[0]
        seen = {start}
        stack = [start]
        while stack:
            x, y = stack.pop()
            h = self.height(self.g[y][x])
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = x + dx, y + dy
                if not (0 <= nx < S and 0 <= ny < S) or (nx, ny) in seen:
                    continue
                c = self.g[ny][nx]
                if c in "#G" or abs(self.height(c) - h) > 1:
                    continue
                seen.add((nx, ny))
                stack.append((nx, ny))
        return seen

    def gather(self, count: int, rect: tuple[int, int, int, int], line: str, min_dist: float = 3) -> None:
        """Setzt count Sammelstellen G in rect (x0, x1, y0, y1); die Zone ist genau das Rechteck."""
        x0, x1, y0, y1 = rect
        seen = self.reach()
        keep_away: list[tuple[float, float, float]] = []
        for ch, radius in (("P", 5), ("<", 4), (">", 4), ("R", 4), ("W", 3), ("O", 3), ("M", 2), ("H", 2), ("T", 3), ("B", 3)):
            for x, y in self.find(ch):
                keep_away.append((x, y, radius))
        existing = self.find("G")
        placed = 0
        tries = 0
        while placed < count and tries < 20000:
            tries += 1
            x, y = self.rng.randint(x0, x1), self.rng.randint(y0, y1)
            if self.g[y][x] != "." or (x, y) not in seen:
                continue
            if any(math.hypot(x - ax, y - ay) < r for ax, ay, r in keep_away):
                continue
            if any(math.hypot(x - gx, y - gy) < min_dist for gx, gy in existing):
                continue
            before = self.reach_without_gather()
            self.g[y][x] = "G"
            after = self.reach_without_gather()
            if (before - after) - {(x, y)}:
                self.g[y][x] = "."  # wuerde einen Weg abschneiden
                continue
            existing.append((x, y))
            placed += 1
        if placed < count:
            raise RuntimeError(f"Ebene {self.number}: nur {placed} von {count} G in {rect}")
        self.gather_zones.append({"c0": x0 + 1, "r0": y0 + 1, "c1": x1 + 1, "r1": y1 + 1, "line": line})

    def text(self) -> str:
        return "\n".join("".join(row) for row in self.g) + "\n"


# =============================================================================
# Ebene 1: Lindenrast-Lichtung (Hauptstadt, Tutorial)
# =============================================================================
def layer1() -> Layer:
    L = Layer(1)
    L.trees(0.10)
    # Palisade der Stadt
    L.rect(16, 47, 6, 32, "#")
    L.rect(17, 46, 7, 31, ".")
    # Tore: West, Ost (Strasse y 18..21), Sued (x 30..33)
    L.rect(16, 16, 18, 21, ".")
    L.rect(47, 47, 18, 21, ".")
    L.rect(30, 33, 32, 32, ".")
    # Drei kurze Pfade
    L.rect(2, 15, 17, 22, ".")  # West: Sammelwald
    L.rect(2, 11, 13, 26, ".")
    L.rect(48, 62, 18, 21, ".")  # Ost: zum Ausgang
    L.rect(22, 42, 33, 51, ".")  # Sued: Uebungswiese
    # Haeuser der Stadt (massive Waende, Dienste siehe design/levels/wald-ebenen.md)
    huts = [
        (18, 8, 5, 4),  # Abenteurergilde
        (41, 8, 5, 4),  # Haendlerin Tilda
        (18, 24, 5, 4),  # Handwerksplaetze
        (41, 24, 5, 4),  # Handelskontor
        (24, 8, 3, 3),
        (37, 8, 3, 3),
        (24, 25, 3, 3),
        (37, 25, 3, 3),
    ]
    for x, y, w, h in huts:
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    # Portal (2 x 2), Wegstein, Spielerstart
    L.rect(31, 32, 11, 12, "O")
    L.set(28, 15, "W")
    L.set(31, 29, "P")
    # Uebungshuegel fuer den Sprung (Stufen 1 und 2)
    L.rect(35, 40, 39, 44, "1")
    L.rect(36, 39, 40, 43, "2")
    # Ausgang nach oben
    L.exit_east(18, 21)
    L.seal_pockets()
    # Uebungsgegner: Dornenhasen direkt hinter dem Suedtor, in Sichtweite des Starts
    L.fixed_m([(28, 37), (34, 38), (30, 42)], ["dornenhase"])
    L.fixed_m([(24, 46), (41, 47)], ["wurzelkriecher"])
    # Mindestens ARRIVAL_SAFE Felder von der Ankunft am > und ausser Reichweite der Stadt (Osttor Spalte 48)
    L.fixed_m([(51, 18), (53, 21)], ["grauwolf"])
    # Dienste (T-0037, B-0001/B-0003): Tilda vor ihrem Haus (NO), Werkbaenke auf dem Handwerksplatz sued des
    # SW-Hauses; Spalte/Reihe 1-basiert. Frei begehbar, weder an Toren/Strassen (Reihe 19-22) noch am Start.
    L.npcs["vendors"].append({"id": "lindenrast.kraemer", "column": 44, "row": 14})
    L.npcs["stations"].append({"id": "schmied.esse", "column": 21, "row": 30})
    L.npcs["stations"].append({"id": "lederer.gerbtisch", "column": 23, "row": 30})
    return L


# =============================================================================
# Ebene 2: Birkenallee (Hort Wolfsbau)
# =============================================================================
def layer2() -> Layer:
    L = Layer(2)
    L.trees(0.30)
    L.rect(1, 62, 28, 35, ".")  # die Allee
    for x in range(5, 62, 6):  # Birkenstaemme am Rand der Allee
        L.set(x, 28, "#")
        L.set(x + 3, 35, "#")
    L.rect(12, 15, 12, 27, ".")  # Abzweig Nord 1
    L.rect(8, 19, 5, 13, ".")  # Birkenhain
    L.rect(46, 49, 15, 27, ".")  # Abzweig Nord 2
    L.rect(41, 55, 7, 16, ".")  # Lichtung mit Rudel
    L.rect(28, 31, 36, 46, ".")  # Abzweig Sued 1 zum Wolfsbau
    L.rect(21, 38, 47, 59, ".")
    L.rect(50, 53, 36, 44, ".")  # Abzweig Sued 2
    L.rect(45, 58, 45, 53, ".")
    # Wolfsbau: kleiner Hort, zwei Spawns im Bereich
    L.rect(26, 33, 51, 56, "#")  # Felsenring um den Bau
    L.rect(27, 32, 52, 55, "H")
    L.rect(28, 31, 56, 56, ".")  # Zugang von Sueden
    L.rect(28, 31, 57, 59, ".")
    L.rect(28, 31, 47, 50, ".")
    L.rect(28, 31, 50, 51, ".")
    L.set(29, 53, "M")
    L.set(30, 54, "M")
    L.hort_species = ["grauwolf"]
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    L.seal_pockets()
    L.scatter(3, (15, 30, 28, 35), ["dornenhase"], 6)
    L.scatter(3, (45, 58, 8, 15), ["grauwolf"], 4)
    L.scatter(3, (45, 58, 46, 52), ["grauwolf"], 4)
    L.scatter(4, (1, 62, 26, 37), ["wurzelkriecher"], 6)
    L.scatter(3, (9, 18, 6, 12), ["dornenhase"], 4)
    L.scatter(2, (33, 62, 28, 35), ["grauwolf"], 5)
    L.zones.append(
        {"c0": 27, "r0": 52, "c1": 32, "r1": 55, "species": ["grauwolf"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 3: Pilzgrund (Dorf Moosbruck)
# =============================================================================
def layer3() -> Layer:
    L = Layer(3)
    cx, cy = 32, 32
    L.trees(0.12)
    # Senke mit Randhuegel (1, 2, 3, 2, 1) wie ein Krater
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = math.hypot(x - cx, y - cy)
            if d <= 14:
                L.g[y][x] = "."
            elif d <= 15.2:
                L.g[y][x] = "1"
            elif d <= 16.4:
                L.g[y][x] = "2"
            elif d <= 17.6:
                L.g[y][x] = "3"
            elif d <= 18.8:
                L.g[y][x] = "2"
            elif d <= 20:
                L.g[y][x] = "1"
    # Pfade
    L.path([(1, 31), (12, 31)], 6)
    L.path([(52, 31), (62, 31)], 6)
    # Pilzkappen (2 x 2 Bloecke) im Wald
    for _ in range(18):
        x, y = L.rng.randint(2, 60), L.rng.randint(2, 60)
        if math.hypot(x - cx, y - cy) > 22 and all(L.g[y + j][x + i] == "." for i in range(2) for j in range(2)):
            L.rect(x, x + 1, y, y + 1, "1")
    # Dorf Moosbruck im Becken (Kreis bis r 11)
    L.disc(cx, cy, 13, ".", only="#1")
    huts = [
        (24, 24, 4, 3),
        (30, 22, 5, 3),
        (37, 24, 4, 3),
        (22, 31, 3, 4),
        (24, 38, 4, 3),
        (30, 40, 5, 3),
        (37, 38, 4, 3),
        (28, 28, 2, 2),
        (35, 36, 2, 2),
    ]
    for x, y, w, h in huts:
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    # Zone des Hort-Anfuehrers (nach Eroberung): Ostplatz des Dorfs
    L.rect(37, 42, 29, 34, "H")
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    L.set(6, 34, "R")
    L.seal_pockets()
    L.scatter(4, (2, 22, 2, 18), ["sporling"], 6)
    L.scatter(3, (44, 62, 2, 18), ["sporling", "wurzelkriecher"], 6)
    L.scatter(3, (2, 22, 46, 62), ["wurzelkriecher"], 6)
    L.scatter(3, (44, 62, 46, 62), ["waldraeuber"], 7)
    L.scatter(2, (52, 62, 25, 38), ["sporling"], 6)
    return L


# =============================================================================
# Ebene 4: Raeuberschlucht (Hort Raeuberlager)
# =============================================================================
def layer4() -> Layer:
    L = Layer(4, "#")
    L.rect(1, 22, 5, 10, ".")  # Zugang
    L.rect(19, 24, 5, 32, ".")  # erste Schlucht nach Sueden
    L.rect(19, 36, 27, 32, ".")  # Bogen zum Lager
    L.rect(34, 54, 24, 42, ".")  # Lagerkessel
    L.rect(52, 62, 31, 36, ".")  # Ausgang aus dem Kessel
    L.rect(57, 62, 36, 53, ".")  # zweite Schlucht nach Sueden
    L.rect(50, 62, 48, 55, ".")
    # Felsvorspruenge (Stufen 1, 2, 3 = Leitern) als Flankenwege
    for y in range(13, 27):
        L.rect(23, 24, y, y, "3")
    L.rect(23, 24, 12, 12, "2")
    L.rect(23, 24, 11, 11, "1")
    L.rect(23, 24, 27, 27, "2")
    L.rect(23, 24, 28, 28, "1")
    for y in range(40, 51):
        L.rect(57, 58, y, y, "3")
    L.rect(57, 58, 39, 39, "2")
    L.rect(57, 58, 38, 38, "1")
    L.rect(57, 58, 51, 51, "2")
    L.rect(57, 58, 52, 52, "1")
    # Zelte im Lager (massive Waende) und Hort
    for x, y, w, h in ((36, 26, 3, 3), (36, 38, 3, 3), (51, 26, 3, 3), (51, 38, 3, 3), (44, 24, 3, 2)):
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    L.rect(40, 49, 30, 37, "H")
    L.rect(43, 46, 32, 35, ".")  # Lagerfeuerplatz (Mitte frei, Hort bleibt ein Ring)
    L.hort_species = ["waldraeuber"]
    L.exit_west(6, 9)
    L.exit_east(51, 54)
    L.set(3, 7, "P")
    L.seal_pockets()
    L.scatter(2, (15, 22, 5, 10), ["waldraeuber"], 4)
    L.scatter(3, (19, 24, 14, 32), ["waldraeuber"], 6)
    L.scatter(2, (36, 54, 24, 42), ["waldraeuber", "grauwolf"], 6)
    L.scatter(2, (19, 36, 28, 32), ["grauwolf", "waldraeuber"], 7)
    L.scatter(1, (59, 62, 41, 46), ["hornkeiler"], 6)
    L.scatter(2, (57, 62, 33, 46), ["waldraeuber"], 4)
    L.zones.append(
        {"c0": 41, "r0": 31, "c1": 50, "r1": 38, "species": ["waldraeuber"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 5: Dornenhecken (Wegstein-Ebene, Labyrinth)
# =============================================================================
def layer5() -> Layer:
    L = Layer(5, "#")
    n = 21
    rng = L.rng
    visited = [[False] * n for _ in range(n)]
    open_edges: set[tuple[int, int, int, int]] = set()
    stack = [(0, 0)]
    visited[0][0] = True
    while stack:
        i, j = stack[-1]
        options = [
            (i + di, j + dj)
            for di, dj in ((1, 0), (-1, 0), (0, 1), (0, -1))
            if 0 <= i + di < n and 0 <= j + dj < n and not visited[j + dj][i + di]
        ]
        if not options:
            stack.pop()
            continue
        ni, nj = rng.choice(options)
        visited[nj][ni] = True
        open_edges.add((min(i, ni), min(j, nj), max(i, ni), max(j, nj)))
        stack.append((ni, nj))
    # Schleifen: einige zusaetzliche Durchgaenge
    extra = 0
    while extra < 22:
        i, j = rng.randrange(n - 1), rng.randrange(n)
        if rng.random() < 0.5:
            edge = (i, j, i + 1, j)
        else:
            edge = (j, i, j, i + 1)
        if edge not in open_edges:
            open_edges.add(edge)
            extra += 1
    for j in range(n):
        for i in range(n):
            L.rect(3 * i + 1, 3 * i + 2, 3 * j + 1, 3 * j + 2, ".")
    for a, b, c, d in open_edges:
        if c == a + 1:  # Nachbar rechts
            L.rect(3 * a + 3, 3 * a + 3, 3 * b + 1, 3 * b + 2, ".")
        else:  # Nachbar unten
            L.rect(3 * a + 1, 3 * a + 2, 3 * b + 3, 3 * b + 3, ".")
    # Mitte: Wegstein-Lichtung (8 x 8)
    L.rect(28, 35, 28, 35, ".")
    L.set(31, 31, "W")
    L.exit_west(1, 2, lead=0)
    L.exit_east(61, 62, lead=0)
    L.set(2, 1, "P")
    L.seal_pockets()
    L.scatter(6, (3, 60, 3, 26), ["dornenhase", "wurzelkriecher"], 7)
    L.scatter(6, (3, 60, 38, 60), ["dornenhase", "wurzelkriecher"], 7)
    L.scatter(2, (24, 40, 24, 40), ["rindenwaechter"], 6)
    return L


# =============================================================================
# Ebene 6: Nachtforst (Hort Kauzhorst, Lampenlichtungen)
# =============================================================================
LAMPS6 = [(8, 41), (20, 52), (30, 36), (24, 18), (40, 10), (46, 48)]


def layer6() -> Layer:
    L = Layer(6)
    L.trees(0.30)
    for cx, cy in LAMPS6:
        L.disc(cx, cy, 4, ".")
    L.path([(1, 41), (8, 41), (20, 52), (30, 36), (24, 18), (40, 10), (52, 18)], 3)
    L.path([(30, 36), (46, 48), (56, 40), (58, 31), (62, 31)], 3)
    L.path([(52, 18), (58, 26), (58, 31)], 3)
    # Kauzhorst: grosse Lichtung mit Hort-Scheibe
    L.disc(52, 18, 8, ".")
    L.disc(52, 18, 4, "H")
    L.disc(52, 18, 1, "#")  # Horstbaum in der Mitte
    L.exit_west(40, 43)
    L.exit_east(30, 33)
    L.set(3, 41, "P")
    for x, y in ((50, 16), (54, 16), (52, 20)):
        L.set(x, y, "M")
    L.hort_species = ["nachtkauz"]
    L.seal_pockets()
    safe = [(cx, cy, 6) for cx, cy in LAMPS6]
    L.scatter(5, (2, 62, 2, 62), ["grauwolf"], 7, safe)
    L.scatter(4, (2, 62, 2, 62), ["gluehwisp"], 8, safe)
    L.scatter(3, (2, 62, 2, 62), ["nachtkauz"], 10, safe)
    L.zones.append(
        {"c0": 48, "r0": 14, "c1": 57, "r1": 23, "species": ["nachtkauz"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 7: Keilersuhle (Hort Keilerrotte, Schlammarena)
# =============================================================================
def layer7() -> Layer:
    L = Layer(7)
    L.trees(0.14)
    L.rect(11, 54, 8, 56, ".")  # Arena ohne Baeume
    L.path([(1, 31), (11, 31)], 6)
    L.path([(54, 31), (62, 31)], 6)
    pools = [(20, 22, 6, 4), (36, 15, 7, 3), (47, 29, 4, 6), (24, 44, 7, 4), (40, 50, 6, 3), (15, 36, 3, 5)]
    for cx, cy, rx, ry in pools:
        for y in range(cy - ry, cy + ry + 1):
            for x in range(cx - rx, cx + rx + 1):
                if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 <= 1:
                    L.g[y][x] = "~"
    # Huegel
    for cx, cy, r, tops in ((30, 30, 5, 3), (45, 17, 4, 2), (20, 12, 3, 2)):
        for y in range(cy - r, cy + r + 1):
            for x in range(cx - r, cx + r + 1):
                d = math.hypot(x - cx, y - cy)
                if d <= r and L.g[y][x] == ".":
                    step = 1 + int((r - d) / (r / tops + 0.01))
                    L.g[y][x] = str(min(step, tops))
    # Hort Keilerrotte
    L.rect(34, 43, 36, 42, "H")
    for x, y in ((38, 39), (41, 38)):
        L.set(x, y, "M")
    L.hort_species = ["hornkeiler", "dornenhase"]
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    L.seal_pockets()
    L.scatter(3, (12, 53, 9, 55), ["hornkeiler"], 12)
    L.scatter(5, (12, 53, 9, 55), ["grauwolf"], 8)
    L.scatter(4, (12, 53, 9, 55), ["dornenhase"], 8)
    L.zones.append(
        {"c0": 35, "r0": 37, "c1": 44, "r1": 43, "species": ["hornkeiler"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 8: Hexenhain (Dorf Eulenhalt)
# =============================================================================
def layer8() -> Layer:
    L = Layer(8)
    cx, cy = 44, 32
    L.trees(0.14)
    # Dorfwiese im Westen
    L.rect(3, 24, 14, 50, ".")
    # Steinringe
    rings = {18: ("W", "E"), 12: ("N", "S"), 6: ("W",)}
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = math.hypot(x - cx, y - cy)
            for radius, gaps in rings.items():
                if abs(d - radius) < 0.6:
                    in_gap = False
                    for gap in gaps:
                        if gap == "W" and x < cx and abs(y - cy) <= 2:
                            in_gap = True
                        if gap == "E" and x > cx and abs(y - cy) <= 2:
                            in_gap = True
                        if gap == "N" and y < cy and abs(x - cx) <= 2:
                            in_gap = True
                        if gap == "S" and y > cy and abs(x - cx) <= 2:
                            in_gap = True
                    L.g[y][x] = "." if in_gap else "#"
                elif d < radius - 0.6 and radius == 18 and L.g[y][x] == "#" and d > 0:
                    pass
    # innerhalb der Ringe keine Zufallsbaeume
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = math.hypot(x - cx, y - cy)
            if d < 17.4 and not any(abs(d - r) < 0.6 for r in rings) and L.g[y][x] == "#":
                L.g[y][x] = "."
    L.path([(1, 31), (26, 31)], 6)
    L.path([(60, 31), (62, 31)], 6)
    # Bannsteine (Stufe 3, einzelne Felder)
    for x, y in ((44, 17), (44, 47), (35, 32), (53, 32)):
        L.set(x, y, "3")
    # Dorf: Baumhaus-Plattformen (Stufe 2 mit Treppe 1) und Huetten
    for x, y in ((6, 16), (17, 18), (7, 42), (17, 44)):
        L.rect(x, x + 3, y, y + 3, "2")
        L.rect(x + 1, x + 2, y + 4, y + 4, "1")
    for x, y, w, h in ((11, 22, 4, 3), (11, 36, 4, 3), (20, 24, 3, 3), (20, 38, 3, 3), (6, 28, 3, 3), (6, 35, 3, 3)):
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    L.rect(17, 22, 29, 34, "H")  # Zone des Hort-Anfuehrers (Lichtung am Hainrand)
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    L.set(6, 33, "R")
    L.seal_pockets()
    ring_zone = (26, 62, 2, 62)
    L.scatter(4, ring_zone, ["baumhexe"], 9)
    L.scatter(4, ring_zone, ["gluehwisp"], 8)
    L.scatter(3, ring_zone, ["sporling"], 8)
    L.scatter(2, (2, 24, 2, 11), ["grauwolf"], 8)
    L.scatter(2, (2, 24, 53, 62), ["grauwolf"], 8)
    return L


# =============================================================================
# Ebene 9: Wipfelweg (Hort Harzbaumnest)
# =============================================================================
def layer9() -> Layer:
    L = Layer(9, "#")
    # Startpocke
    L.rect(1, 8, 28, 36, ".")
    # Plattform A, Bruecke, Plattform B
    L.rect(9, 18, 28, 35, ".")
    L.rect(19, 27, 30, 32, ".")
    L.rect(28, 36, 28, 35, ".")
    # Nord: Bruecke zu C, Plattform C, Bruecke zu D, Plattform D mit Harzbaum (Hort)
    L.rect(31, 33, 18, 27, ".")
    L.rect(28, 37, 8, 17, ".")
    L.rect(38, 47, 11, 13, ".")
    L.rect(48, 58, 6, 17, ".")
    # Sued: Bruecke zu E, Plattform E, Bruecke zu F, Plattform F, Ausgang
    L.rect(31, 33, 36, 43, ".")
    L.rect(28, 37, 44, 55, ".")
    L.rect(38, 47, 48, 50, ".")
    L.rect(48, 58, 44, 56, ".")
    L.rect(59, 62, 47, 50, ".")
    # Kronenstufen (Sprungpassage nach oben): 1, 2, 3 am Ostrand von B
    L.rect(37, 38, 29, 34, "1")
    L.rect(39, 40, 29, 34, "2")
    L.rect(41, 46, 29, 34, "3")
    # Aussichtskrone mit Harz
    # Harzbaumnest: Stamm in der Mitte der Plattform D, Hort als Ring
    L.rect(50, 56, 8, 15, "H")
    L.rect(52, 54, 10, 13, "#")
    L.hort_species = ["rindenwaechter", "waldraeuber"]
    L.exit_west(30, 33)
    L.exit_east(47, 50)
    L.set(3, 31, "P")
    L.seal_pockets()
    # H ist ein Ring um den Stamm; M am Ring
    for x, y in ((50, 8), (56, 15), (50, 15)):
        L.set(x, y, "M")
    L.scatter(2, (14, 18, 28, 35), ["waldraeuber"], 4)
    L.scatter(2, (29, 36, 9, 16), ["nachtkauz", "waldraeuber"], 6)
    L.scatter(2, (29, 36, 45, 54), ["rindenwaechter"], 6)
    L.scatter(2, (49, 57, 45, 55), ["waldraeuber"], 6)
    L.scatter(2, (29, 36, 29, 34), ["nachtkauz"], 3)
    L.scatter(2, (39, 46, 11, 13), ["rindenwaechter"], 5)
    L.zones.append(
        {"c0": 51, "r0": 9, "c1": 57, "r1": 16, "species": ["rindenwaechter"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 10: Eichenthron (Boss Urahn Knorrmahd)
# =============================================================================
ARENA = (32, 22, 11)


def layer10() -> Layer:
    L = Layer(10)
    L.trees(0.12)
    cx, cy, r = ARENA
    L.rect(1, 36, 51, 56, ".")  # Zugang
    L.path([(1, 53), (32, 53), (32, 38)], 6)
    # Arena: Ring aus Wurzelwand, Innenflaeche B
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = math.hypot(x - cx, y - cy)
            if d <= r:
                L.g[y][x] = "B"
            elif d <= r + 1.5:
                L.g[y][x] = "#"
            elif d <= r + 4:
                L.g[y][x] = "."
    # Wurzelwand quer ueber die Karte: das Suedtor (x 30..34) ist der einzige Weg zur Arena und zum Themen-Tor
    L.rect(1, 62, 35, 36, "#")
    L.rect(30, 34, 35, 36, ".")  # Suedtor
    L.rect(30, 34, 34, 34, "B")  # Arenaeingang
    L.rect(30, 33, 8, 10, ".")  # Nordtor
    L.rect(30, 33, 4, 9, ".")
    for k in range(6):  # Wurzelhindernisse (2 x 2) in der Arena
        ang = math.radians(30 + 60 * k)
        x = round(cx + 6.5 * math.cos(ang))
        y = round(cy + 6.5 * math.sin(ang))
        L.rect(x, x + 1, y, y + 1, "#")
    # Tor-Wand quer ueber den Nordrand (T-0052): nur durch T kommt man in die Nische dahinter (Reihe 1,
    # Platz fuer den spaeteren Uebergang ins naechste Thema). Ohne die Wand laeuft man am Tor vorbei.
    L.rect(1, S - 2, 1, 3, "#")
    L.rect(30, 33, 1, 1, ".")
    L.rect(30, 33, 2, 3, "T")
    L.set(32, 37, "R")
    L.exit_west(52, 55)
    L.set(3, 53, "P")
    L.seal_pockets()
    L.scatter(3, (12, 52, 40, 50), ["rindenwaechter"], 5)
    L.scatter(3, (12, 52, 40, 50), ["wurzelkriecher"], 5)
    L.scatter(2, (6, 28, 50, 56), ["gluehwisp"], 8)
    return L


BUILDERS = [layer1, layer2, layer3, layer4, layer5, layer6, layer7, layer8, layer9, layer10]

# Sammelstellen je Ebene: (Linie, Rechteck x0, x1, y0, y1 0-basiert, Anzahl). Die Rechtecke sind zugleich die
# Zonen in layerGather.json und ueberlappen sich nie. Siedlungen, Boss-Arena und Hort-Flaechen liegen ausserhalb.
GATHER: dict[int, list[tuple[str, tuple[int, int, int, int], int]]] = {
    1: [
        ("wood", (2, 15, 13, 26), 5),
        ("wood", (49, 62, 2, 16), 2),
        ("herb", (49, 62, 23, 33), 3),
        ("ore", (22, 42, 45, 51), 4),
        ("crystal", (49, 62, 34, 50), 2),
    ],
    2: [
        ("wood", (6, 30, 29, 34), 3),
        ("wood", (8, 19, 5, 13), 3),
        ("ore", (36, 60, 29, 34), 3),
        ("ore", (21, 27, 47, 59), 2),
        ("herb", (45, 58, 45, 53), 3),
        ("crystal", (41, 55, 7, 16), 2),
    ],
    3: [
        ("herb", (2, 22, 2, 18), 3),
        ("herb", (44, 62, 2, 18), 3),
        ("wood", (2, 22, 46, 62), 3),
        ("ore", (44, 62, 46, 62), 3),
        ("crystal", (52, 62, 22, 40), 2),
    ],
    4: [
        ("ore", (2, 22, 5, 10), 3),
        ("wood", (19, 24, 11, 32), 3),
        ("crystal", (25, 36, 27, 32), 2),
        ("ore", (57, 62, 36, 47), 2),
        ("herb", (50, 62, 48, 55), 2),
    ],
    5: [
        ("herb", (1, 62, 1, 26), 4),
        ("crystal", (1, 62, 27, 37), 2),
        ("wood", (1, 31, 38, 62), 3),
        ("ore", (32, 62, 38, 62), 3),
    ],
    6: [
        ("wood", (1, 31, 1, 30), 3),
        ("ore", (1, 31, 31, 62), 3),
        ("crystal", (32, 62, 1, 25), 3),
        ("herb", (32, 62, 26, 62), 4),
    ],
    7: [
        ("wood", (1, 10, 1, 62), 3),
        ("ore", (55, 62, 1, 62), 3),
        ("herb", (12, 53, 9, 30), 4),
        ("crystal", (12, 53, 44, 56), 3),
    ],
    8: [
        ("wood", (2, 62, 1, 13), 4),
        ("herb", (2, 62, 52, 62), 3),
        ("ore", (26, 43, 14, 50), 3),
        ("crystal", (44, 62, 14, 50), 3),
    ],
    9: [
        ("wood", (9, 27, 28, 35), 2),
        ("herb", (28, 36, 28, 35), 2),
        ("crystal", (28, 37, 8, 17), 3),
        ("ore", (48, 58, 6, 17), 2),
        ("ore", (28, 37, 44, 55), 3),
        ("wood", (48, 58, 44, 56), 2),
    ],
    10: [
        ("wood", (1, 30, 38, 50), 3),
        ("herb", (1, 30, 51, 62), 3),
        ("ore", (31, 62, 38, 50), 3),
        ("crystal", (31, 62, 51, 62), 2),
    ],
}


def write_npcs(npc_layers: dict[str, dict]) -> None:
    """data/world/layerNpcs.json (T-0037). dev.testwelt: die heutigen Weltpositionen aus vendors.json und
    craftingMvp.json, zurueckgerechnet mit x = (Spalte - (Breite + 1) / 2) * cellSize (KitImporter). Testwelt 24 x 12:
    Haendlerin (-52, -28) = Spalte 6, Reihe 3; Esse (-52, -40) = Spalte 6, Reihe 1,5 (Wand/Rand, daher Reihe 2);
    Gerbtisch (-44, -40) = Spalte 7, Reihe 1,5 (ebenso Reihe 2)."""
    data = {
        "version": 1,
        "source": "T-0037, erzeugt von tools/level/make_waldebenen.py. Spalten und Reihen 1-basiert wie im Parser.",
        "note": (
            "Haendler (id = Schluessel in vendors.json) und Werkbaenke (id = Stations-Id aus craftingMvp.json) je Ebene. "
            "Weltposition = Feldmitte: x = (Spalte - (Breite + 1) / 2) * cellSize, z = (Reihe - (Hoehe + 1) / 2) * cellSize. "
            "Ebene ohne Eintrag = keine Haendler und keine Stationen. dev: Entwicklungs-Level nach Levelname. "
            "Wald-Doerfer (Ebene 3 Moosbruck, 8 Eulenhalt): bewusst ohne Eintrag, siehe design/levels/wald-ebenen.md."
        ),
        "layers": npc_layers,
        "dev": {
            "testwelt": {
                "vendors": [{"id": "lindenrast.kraemer", "column": 6, "row": 3}],
                "stations": [
                    {"id": "schmied.esse", "column": 6, "row": 2},
                    {"id": "lederer.gerbtisch", "column": 7, "row": 2},
                ],
            }
        },
    }
    out = ROOT / "data" / "world" / "layerNpcs.json"
    out.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("geschrieben:", out.name)


def main() -> None:
    LEVELS.mkdir(parents=True, exist_ok=True)
    monsters: dict[str, dict] = {}
    npc_layers: dict[str, dict] = {}
    gather_layers: dict[str, dict] = {}
    for builder in BUILDERS:
        layer = builder()
        for line, rect, count in GATHER[layer.number]:
            layer.gather(count, rect, line)
        gather_layers[str(layer.number)] = {"level": NAMES[layer.number], "zones": layer.gather_zones}
        path = LEVELS / f"{NAMES[layer.number]}.txt"
        path.write_text(layer.text(), encoding="utf-8", newline="\n")
        if layer.npcs["vendors"] or layer.npcs["stations"]:
            npc_layers[str(layer.number)] = layer.npcs
        monsters[str(layer.number)] = {
            "level": NAMES[layer.number],
            "zones": layer.finalize_zones(),
            "hort": [
                {"c0": z["c0"], "r0": z["r0"], "c1": z["c1"], "r1": z["r1"], "species": z["species"]}
                for z in layer.zones
                if z.get("hort")
            ],
            "hortSpecies": layer.hort_species,
        }
        print("geschrieben:", path.name)
    data = {
        "version": 1,
        "source": "T-0025, erzeugt von tools/level/make_waldebenen.py. Spalten und Reihen 1-basiert wie im Parser.",
        "note": (
            "Ein M-Feld gehoert zu der Zone (Rechteck), in der es liegt; die Art waehlt der Server aus "
            "species (Gruppengroesse und Stufe nach forestMonsters.json). Liegen mehrere Zonen ueber einem M "
            "(Zonen duerfen sich ueberlappen), gilt die kleinste Zone. M-Felder im Hort-Bereich (H) und "
            "H-Felder selbst nutzen hortSpecies. Boss-Ebene 10: Boss steht im Mittelpunkt von arena."
        ),
        "arena": {"layer": 10, "centerColumn": ARENA[0] + 1, "centerRow": ARENA[1] + 1, "radiusCells": ARENA[2]},
        "layers": monsters,
    }
    out = ROOT / "data" / "world" / "layerMonsters.json"
    out.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("geschrieben:", out.name)
    write_npcs(npc_layers)
    # layerGather.json: nur "layers" wird ersetzt, "dev" und Kopf bleiben erhalten (T-0036 Teil c)
    gpath = ROOT / "data" / "world" / "layerGather.json"
    gdata = json.loads(gpath.read_text(encoding="utf-8"))
    gdata["layers"] = gather_layers
    gpath.write_text(json.dumps(gdata, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print("geschrieben:", gpath.name)


if __name__ == "__main__":
    main()

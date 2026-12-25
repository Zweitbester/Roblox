"""Erzeugt die zehn Wald-Ebenen (data/levels/wald01_... bis wald10_...) und data/world/layerMonsters.json (T-0025).

Seit T-0063 sind die Ebenen offen: Wand ('#') sind nur noch Kartenrand, Gebaeude (Haeuser, Zelte, Stadtpalisade),
Boss-Arena mit Tor-Gang und einzeln stehende Baeume (sperren im Spiel nur am Stamm). Gliederung durch begehbares
Gelaende (hoechstens eine Stufe je Schritt), Baumgruppen und Wasser. Gegner stehen nach Lebensraum (habitats.py).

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
import habitats

ROOT = Path(__file__).resolve().parents[2]
LEVELS = ROOT / "data" / "levels"
S = 64
SPAWN_MARGIN = 4  # Felder zum Kartenrand, damit verteilte Spawns nicht in den Ecken kleben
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

    def grove(self, share: float, clear: list[tuple[int, int, int, int]] | None = None,
              area: tuple[int, int, int, int] = (1, S - 2, 1, S - 2)) -> None:
        """Einzeln stehende Baeume auf share der Bodenfelder in area. Kein Baum beruehrt (auch ueber Eck) Wand,
        Gelaende oder einen anderen Baum: So bleibt jedes Feld erreichbar und jede Baumgruppe offen."""
        x0, x1, y0, y1 = area
        clear = list(clear or [])
        special = [(x, y) for y in range(S) for x in range(S) if self.g[y][x] in "PRWOT<>H"]
        cells = [(x, y) for y in range(y0, y1 + 1) for x in range(x0, x1 + 1) if self.g[y][x] == "."]
        wanted = round(len(cells) * share)
        self.rng.shuffle(cells)
        placed = 0
        for x, y in cells:
            if placed >= wanted:
                break
            if habitats.inside(clear, x, y):
                continue
            if any(abs(x - sx) <= 2 and abs(y - sy) <= 2 for sx, sy in special):
                continue
            if any(ch == "#" or ch.isdigit() for _, _, ch in habitats.window(self.g, x, y, 1)):
                continue
            self.g[y][x] = "#"
            placed += 1

    def raise_to(self, x: int, y: int, steps: int) -> None:
        """Hebt ein Bodenfeld auf steps Stufen (nie Sonderfelder, Wasser oder Wand)."""
        if 1 <= x < S - 1 and 1 <= y < S - 1 and self.g[y][x] in ".123":
            if steps > self.height(self.g[y][x]):
                self.g[y][x] = str(steps)

    def mound(self, cx: int, cy: int, top: int) -> None:
        """Stufenkegel (Raute): Mitte top Stufen, je Feld Abstand eine weniger."""
        for y in range(cy - top + 1, cy + top):
            for x in range(cx - top + 1, cx + top):
                steps = top - abs(x - cx) - abs(y - cy)
                if steps > 0:
                    self.raise_to(x, y, steps)

    def ridge(self, rects: list[tuple[int, int, int, int]], profile: dict[int, int]) -> None:
        """Gelaendewall um die Flaechen rects: Hoehe nach Abstand (Schachbrett) zur naechsten Flaeche."""
        for y in range(1, S - 1):
            for x in range(1, S - 1):
                d = min(max(x0 - x, x - x1, y0 - y, y - y1, 0) for x0, x1, y0, y1 in rects)
                if profile.get(d, 0) > 0:
                    self.raise_to(x, y, profile[d])

    def relax(self) -> None:
        """Senkt Stufen, bis sich Nachbarfelder um hoechstens eine Stufe unterscheiden (Waende zaehlen nicht)."""
        changed = True
        while changed:
            changed = False
            for y in range(1, S - 1):
                for x in range(1, S - 1):
                    h = self.height(self.g[y][x])
                    if h == 0:
                        continue
                    low = min(
                        (self.height(c) for c in (self.g[y][x + 1], self.g[y][x - 1], self.g[y + 1][x], self.g[y - 1][x]) if c != "#"),
                        default=0,
                    )
                    if h > low + 1:
                        self.g[y][x] = str(low + 1) if low + 1 > 0 else "."
                        changed = True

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

    def verify_open(self) -> None:
        """Jedes Boden-, Block- und Wasserfeld muss vom Start erreichbar sein (T-0063)."""
        seen = self.reach()
        lost = [(x, y) for y in range(S) for x in range(S) if (x, y) not in seen and self.g[y][x] != "#"]
        if lost:
            raise RuntimeError(f"Ebene {self.number}: {len(lost)} Felder unerreichbar, z. B. {lost[:5]}")

    # ---- Monster-Spawns -----------------------------------------------------
    def arrivals(self) -> list[tuple[float, float, float]]:
        """Sperrkreise um die Ankunftsfelder neben < und > (T-0053). Erst nach exit_* und seal_pockets gueltig."""
        cells = (arrival_cell(self.g, ch, WORLD["arrivalDistanceCells"]) for ch in "<>")
        return [(c[0], c[1], ARRIVAL_SAFE) for c in cells if c is not None]

    def spawn(
        self,
        species: str,
        count: int,
        area: tuple[int, int, int, int] = habitats.WHOLE,
        safe: list[tuple[float, float, float]] | None = None,
    ) -> None:
        """Setzt count Spawnpunkte der Art: nur in ihrem Lebensraum und moeglichst gleichmaessig verteilt (jeder neue
        Punkt so weit wie moeglich von allen vorhandenen)."""
        x0, x1, y0, y1 = area
        seen = self.reach()
        keep_away: list[tuple[float, float, float]] = list(safe or []) + self.arrivals()
        for ch, radius in (("P", 12), ("<", 10), (">", 6), ("R", 10), ("W", 8), ("O", 8), ("H", 3)):
            for x, y in self.find(ch):
                keep_away.append((x, y, radius))
        cells = []
        for y in range(max(y0, SPAWN_MARGIN), min(y1, S - 1 - SPAWN_MARGIN) + 1):
            for x in range(max(x0, SPAWN_MARGIN), min(x1, S - 1 - SPAWN_MARGIN) + 1):
                if self.g[y][x] != "." or (x, y) not in seen:
                    continue
                # Gruppen streuen 5 Studs: nicht direkt neben Stamm, Wand oder Stufe
                if any(ch.isdigit() for _, _, ch in habitats.window(self.g, x, y, 1)):
                    continue
                if "#" in (self.g[y][x - 1], self.g[y][x + 1], self.g[y - 1][x], self.g[y + 1][x]):
                    continue
                if any(math.hypot(x - ax, y - ay) < r for ax, ay, r in keep_away):
                    continue
                if habitats.allowed(species, habitats.tags(self.g, self.number, x, y)):
                    cells.append((x, y))
        self.rng.shuffle(cells)
        for _ in range(count):
            existing = self.find("M")
            best = max(cells, key=lambda c: min((math.dist(c, m) for m in existing), default=0.0), default=None)
            if best is None or (existing and min(math.dist(best, m) for m in existing) < 4):
                raise RuntimeError(f"Ebene {self.number}: kein Platz mehr fuer {species}")
            self.g[best[1]][best[0]] = "M"
            cells.remove(best)
            self.zones.append({"species": [species], "cells": [best]})

    def fixed_m(self, pts: list[tuple[int, int]], species: list[str]) -> None:
        for x, y in pts:
            assert self.g[y][x] == ".", (self.number, x, y, self.g[y][x])
            self.g[y][x] = "M"
        self.zones.append({"species": species, "cells": list(pts)})

    def finalize_zones(self) -> list[dict]:
        """Je M-Feld eine 1 x 1-Zone mit seiner Art: keine Ueberlappungen (B-0002), der Lebensraum bleibt erhalten."""
        return [
            {"c0": x + 1, "r0": y + 1, "c1": x + 1, "r1": y + 1, "species": z["species"], "count": 1}
            for z in self.zones
            if "cells" in z
            for x, y in z["cells"]
        ]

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
    L.grove(0.07, clear=[(16, 47, 6, 33), (48, 62, 17, 22), (2, 15, 18, 21), (22, 42, 33, 45)])
    L.verify_open()
    # Uebungsgegner: Dornenhasen direkt hinter dem Suedtor, in Sichtweite des Starts
    L.fixed_m([(28, 37), (34, 38), (30, 42)], ["dornenhase"])
    L.spawn("wurzelkriecher", 1, (2, 14, 36, 60))
    L.spawn("wurzelkriecher", 1, (44, 62, 40, 60))
    # Mindestens ARRIVAL_SAFE Felder von der Ankunft am > und ausser Reichweite der Stadt (Osttor Spalte 48)
    L.fixed_m([(51, 18), (53, 21)], ["dornenhase"])  # Grauwolf erst ab Ebene 2 (T-0063)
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
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    # Wolfsbau: kleiner Hort in einer Felsmulde (Wall mit Zugang von Sueden)
    L.rect(27, 32, 52, 55, "H")
    L.ridge([(27, 32, 52, 55)], {1: 1, 2: 2, 3: 1})
    L.rect(28, 31, 56, 59, ".")
    L.relax()
    for x in range(5, 62, 6):  # Birkenstaemme am Rand der Allee
        L.set(x, 28, "#")
        L.set(x + 3, 35, "#")
    L.set(29, 53, "M")
    L.set(30, 54, "M")
    L.hort_species = ["grauwolf"]
    # Dichter Birkenwald; Allee, Birkenhain und Lichtungen bleiben frei
    L.grove(0.13, clear=[(1, 62, 28, 35), (8, 19, 5, 13), (41, 55, 7, 16), (21, 38, 47, 59), (45, 58, 45, 53)])
    L.verify_open()
    L.spawn("dornenhase", 3, (1, 31, 1, 62))
    L.spawn("dornenhase", 3, (32, 62, 1, 62))
    L.spawn("grauwolf", 3, (1, 62, 1, 27))
    L.spawn("grauwolf", 3, (1, 62, 36, 62))
    L.spawn("grauwolf", 2, (33, 62, 1, 62))
    L.spawn("wurzelkriecher", 4)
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
    # Raeuberlager am Ostweg: vier Zelte um einen freien Platz
    for x, y in ((48, 45), (54, 45), (48, 53), (54, 53)):
        L.rect(x, x + 1, y, y + 1, "#")
    L.relax()
    L.grove(0.075, clear=[(19, 45, 19, 45), (46, 58, 44, 55), (1, 18, 29, 34), (46, 62, 29, 34)])
    L.verify_open()
    L.spawn("waldraeuber", 3, (46, 58, 44, 55))
    L.spawn("sporling", 2, (1, 31, 1, 31))
    L.spawn("sporling", 2, (32, 62, 1, 31))
    L.spawn("sporling", 2, (1, 31, 32, 62))
    L.spawn("sporling", 1, (32, 62, 32, 62))
    L.spawn("wurzelkriecher", 3)
    L.spawn("dornenhase", 2)
    return L


# =============================================================================
# Ebene 4: Raeuberschlucht (Hort Raeuberlager)
# =============================================================================
# Talgrund der Schlucht (zugleich Wege, habitats.py)
GORGE4 = [(1, 22, 5, 10), (19, 24, 5, 32), (19, 36, 27, 32), (34, 54, 24, 42), (52, 62, 31, 36), (57, 62, 36, 53), (50, 62, 48, 55)]


def layer4() -> Layer:
    L = Layer(4)
    L.exit_west(6, 9)
    L.exit_east(51, 54)
    L.set(3, 7, "P")
    # Zelte im Lager (Gebaeude) und Hort
    for x, y, w, h in ((36, 26, 3, 3), (36, 38, 3, 3), (51, 26, 3, 3), (51, 38, 3, 3), (44, 24, 3, 2)):
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    L.rect(40, 49, 30, 37, "H")
    L.rect(43, 46, 32, 35, ".")  # Lagerfeuerplatz (Mitte frei, Hort bleibt ein Ring)
    L.hort_species = ["waldraeuber"]
    # Felswaende der Schlucht: begehbare Terrassen 1-2-2-1 um den Talgrund, dahinter Bergwald
    L.ridge(GORGE4, {1: 1, 2: 2, 3: 2, 4: 1})
    L.relax()
    L.grove(0.11, clear=GORGE4)
    L.verify_open()
    L.spawn("waldraeuber", 4, (34, 54, 24, 42))
    L.spawn("waldraeuber", 2, (1, 33, 1, 33))
    L.spawn("waldraeuber", 2, (50, 62, 36, 55))
    L.spawn("grauwolf", 1, (1, 30, 36, 62))
    L.spawn("grauwolf", 1, (30, 62, 1, 20))
    L.spawn("hornkeiler", 1, (25, 50, 45, 62))
    L.spawn("wurzelkriecher", 1, (1, 18, 13, 40))
    L.zones.append(
        {"c0": 41, "r0": 31, "c1": 50, "r1": 38, "species": ["waldraeuber"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 5: Dornenhecken (Wegstein-Ebene, Labyrinth)
# =============================================================================
def layer5() -> Layer:
    L = Layer(5)
    n, step = 12, 5  # 12 x 12 Kammern, 4 Felder breit, Hecke 1 Feld (kniehoch, ueberspringbar)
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
    extra = 0  # Schleifen: zusaetzliche Durchgaenge
    while extra < 50:
        i, j = rng.randrange(n - 1), rng.randrange(n)
        edge = (i, j, i + 1, j) if rng.random() < 0.5 else (j, i, j, i + 1)
        if edge not in open_edges:
            open_edges.add(edge)
            extra += 1
    L.set(2, 1, "P")
    L.set(31, 31, "W")
    L.exit_west(1, 2, lead=0)
    L.exit_east(61, 62, lead=0)
    centre = (27, 36, 27, 36)  # Wegstein-Lichtung
    for j in range(n):
        for i in range(n):
            x, y = step * i + 2, step * j + 1
            hedge = []
            if i < n - 1 and (i, j, i + 1, j) not in open_edges:
                hedge += [(x + 4, y + k) for k in range(5)]
            if j < n - 1 and (i, j, i, j + 1) not in open_edges:
                hedge += [(x + k, y + 4) for k in range(5)]
            for hx, hy in hedge:
                if not habitats.inside([centre], hx, hy):
                    L.raise_to(hx, hy, 1)
    L.relax()
    L.grove(0.05, clear=[centre, (1, 7, 1, 4), (56, 62, 59, 62)])
    L.verify_open()
    L.spawn("dornenhase", 3, (1, 62, 1, 31))
    L.spawn("dornenhase", 2, (1, 62, 32, 62))
    L.spawn("wurzelkriecher", 3, (1, 62, 32, 62))
    L.spawn("wurzelkriecher", 2, (1, 62, 1, 31))
    L.spawn("grauwolf", 1, (32, 62, 1, 31))
    L.spawn("grauwolf", 1, (1, 31, 32, 62))
    # Rindenwaechter stehen an den Hecken um die Lichtung
    L.spawn("rindenwaechter", 2, (18, 45, 18, 45))
    return L


# =============================================================================
# Ebene 6: Nachtforst (Hort Kauzhorst, Lampenlichtungen)
# =============================================================================
LAMPS6 = [(8, 41), (20, 52), (30, 36), (24, 18), (40, 10), (46, 48)]


def layer6() -> Layer:
    L = Layer(6)
    L.disc(52, 18, 4, "H")
    L.set(52, 18, "#")  # Horstbaum in der Mitte
    L.exit_west(40, 43)
    L.exit_east(30, 33)
    L.set(3, 41, "P")
    for x, y in ((50, 16), (54, 16), (52, 20)):
        L.set(x, y, "M")
    L.hort_species = ["nachtkauz"]
    # Moortuempel (Irrlichter) und Felsbuckel im Forst
    for cx, cy, r in ((14, 14, 3), (37, 56, 4), (55, 52, 3)):
        L.disc(cx, cy, r, "~", only=".")
    for cx, cy in ((8, 24), (20, 34), (44, 30), (60, 8), (16, 60)):
        L.mound(cx, cy, 3)
    L.relax()
    clear = [(cx - 4, cx + 4, cy - 4, cy + 4) for cx, cy in LAMPS6]
    clear += [(1, 8, 40, 43), (56, 62, 30, 33), (44, 60, 10, 26)]
    L.grove(0.14, clear=clear)
    L.verify_open()
    safe = [(cx, cy, 6) for cx, cy in LAMPS6]
    for area in ((1, 31, 1, 31), (32, 62, 1, 31), (1, 31, 32, 62), (32, 62, 32, 62)):
        L.spawn("grauwolf" if area[0] == area[2] else "nachtkauz", 1, area, safe)
    L.spawn("gluehwisp", 3, safe=safe)
    L.spawn("grauwolf", 2, safe=safe)
    L.spawn("wurzelkriecher", 3, safe=safe)
    L.zones.append(
        {"c0": 48, "r0": 14, "c1": 57, "r1": 23, "species": ["nachtkauz"], "count": 0, "hort": True}
    )
    return L


# =============================================================================
# Ebene 7: Keilersuhle (Hort Keilerrotte, Schlammarena)
# =============================================================================
def layer7() -> Layer:
    L = Layer(7)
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
    L.relax()
    L.grove(0.07, clear=[(11, 54, 8, 56), (1, 11, 29, 34), (54, 62, 29, 34)])
    L.grove(0.015, area=(12, 53, 9, 55))  # einzelne tote Baeume in der Suhle
    L.verify_open()
    L.spawn("hornkeiler", 3, (12, 53, 9, 55))
    L.spawn("grauwolf", 4)
    L.spawn("dornenhase", 3)
    L.spawn("wurzelkriecher", 2)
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
    L.set(6, 33, "R")
    L.exit_west(30, 33)
    L.exit_east(30, 33)
    L.set(3, 31, "P")
    L.rect(17, 22, 29, 34, "H")  # Zone des Hort-Anfuehrers (Lichtung am Hainrand)
    for x, y, w, h in ((11, 22, 4, 3), (11, 36, 4, 3), (20, 24, 3, 3), (20, 38, 3, 3), (6, 28, 3, 3), (6, 35, 3, 3)):
        L.rect(x, x + w - 1, y, y + h - 1, "#")
    # Steinringe als niedrige, begehbare Waelle mit Luecken
    rings = {18: ("W", "E"), 12: ("N", "S"), 6: ("W",)}
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = math.hypot(x - cx, y - cy)
            for radius, gaps in rings.items():
                if abs(d - radius) < 0.6:
                    in_gap = any(
                        (gap == "W" and x < cx and abs(y - cy) <= 2)
                        or (gap == "E" and x > cx and abs(y - cy) <= 2)
                        or (gap == "N" and y < cy and abs(x - cx) <= 2)
                        or (gap == "S" and y > cy and abs(x - cx) <= 2)
                        for gap in gaps
                    )
                    if not in_gap:
                        L.raise_to(x, y, 1)
    for radius in rings:  # Menhire auf den Ringen
        for deg in (45, 135, 225, 315):
            L.mound(round(cx + radius * math.cos(math.radians(deg))), round(cy + radius * math.sin(math.radians(deg))), 2)
    for x, y in ((44, 17), (44, 47), (35, 32), (53, 32)):  # Bannsteine
        L.mound(x, y, 3)
    # Dorf: Baumhaus-Plattformen (Stufe 2) mit Aufgang
    for x, y in ((6, 16), (17, 18), (7, 42), (17, 44)):
        for yy in range(y - 1, y + 5):
            for xx in range(x - 1, x + 5):
                L.raise_to(xx, yy, 2 if x <= xx <= x + 3 and y <= yy <= y + 3 else 1)
    L.relax()
    L.grove(0.075, clear=[(3, 24, 14, 50), (1, 26, 29, 34), (60, 62, 29, 34), (26, 62, 30, 34)])
    L.verify_open()
    ring_zone = (26, 62, 2, 62)
    L.spawn("baumhexe", 4, (26, 62, 14, 50))
    L.spawn("gluehwisp", 4, ring_zone)
    L.spawn("sporling", 3, ring_zone)
    L.spawn("wurzelkriecher", 1, ring_zone)
    L.spawn("grauwolf", 2, (2, 30, 2, 13))
    L.spawn("grauwolf", 1, (2, 30, 51, 62))
    return L


# =============================================================================
# Ebene 9: Wipfelweg (Hort Harzbaumnest)
# =============================================================================
# Bohlenwege und Plattformen (zu ebener Erde), ringsum begehbare Kronenhuegel und alte Baeume
DECKS9 = [
    (1, 8, 28, 36), (9, 18, 28, 35), (19, 27, 30, 32), (28, 36, 28, 35), (31, 33, 18, 27), (28, 37, 8, 17),
    (38, 47, 11, 13), (48, 58, 6, 17), (31, 33, 36, 43), (28, 37, 44, 55), (38, 47, 48, 50), (48, 58, 44, 56),
    (59, 62, 47, 50),
]


def layer9() -> Layer:
    L = Layer(9)
    L.exit_west(30, 33)
    L.exit_east(47, 50)
    L.set(3, 31, "P")
    # Harzbaumnest: Stamm in der Mitte der Plattform D, Hort als Ring
    L.rect(50, 56, 8, 15, "H")
    L.rect(52, 54, 10, 13, "#")
    L.hort_species = ["rindenwaechter", "nachtkauz"]
    # Zelte der Ausguck-Lager auf den Plattformen E und F
    for x, y in ((28, 44), (36, 54), (57, 44), (48, 55)):
        L.rect(x, x + 1, y, y + 1, "#")
    decks = set()
    for x0, x1, y0, y1 in DECKS9:
        decks |= {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}
    for y in range(1, S - 1):
        for x in range(1, S - 1):
            d = min(max(x0 - x, x - x1, y0 - y, y - y1, 0) for x0, x1, y0, y1 in DECKS9)
            if (x, y) not in decks and d in (1, 2, 3):
                L.raise_to(x, y, 2 if d == 2 else 1)
    # Kronenstufen und Aussichtskrone am Ostrand von B
    L.rect(37, 38, 29, 34, "1")
    L.rect(39, 40, 29, 34, "2")
    L.rect(41, 46, 29, 34, "3")
    L.relax()
    L.grove(0.11, clear=DECKS9)
    L.verify_open()
    for x, y in ((50, 8), (56, 15), (50, 15)):
        L.set(x, y, "M")
    L.spawn("waldraeuber", 2, (28, 37, 44, 55))
    L.spawn("waldraeuber", 2, (48, 58, 44, 56))
    L.spawn("nachtkauz", 1, (1, 31, 1, 26))
    L.spawn("nachtkauz", 1, (32, 62, 18, 42))
    L.spawn("nachtkauz", 1, (1, 27, 38, 62))
    L.spawn("rindenwaechter", 3)
    L.spawn("grauwolf", 2)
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
    L.rect(30, 34, 34, 34, "B")  # Arenaeingang
    # Tor-Gang (T-0063): nur er und die Arena sind noch umwandet, links und rechts davon ist offener Wald
    for y in range(1, 12):
        for x in (29, 34):
            if L.g[y][x] != "B":
                L.g[y][x] = "#"
    L.rect(30, 33, 4, 10, ".")  # Nordtor und Gang
    for k in range(6):  # Wurzelhindernisse (2 x 2) in der Arena
        ang = math.radians(30 + 60 * k)
        x = round(cx + 6.5 * math.cos(ang))
        y = round(cy + 6.5 * math.sin(ang))
        L.rect(x, x + 1, y, y + 1, "#")
    L.rect(30, 33, 1, 1, ".")  # Nische hinter dem Tor (Platz fuer den Uebergang ins naechste Thema)
    L.rect(30, 33, 2, 3, "T")
    L.set(32, 37, "R")
    L.exit_west(52, 55)
    L.set(3, 53, "P")
    arena = [(cx - r - 3, cx + r + 3, cy - r - 3, cy + r + 3)]  # Zone "roots" in layerDecor.json
    L.grove(0.08, clear=arena + [(27, 36, 1, 12), (1, 34, 50, 55), (29, 35, 37, 55)])
    L.verify_open()
    L.spawn("rindenwaechter", 2, (1, 62, 36, 62))
    L.spawn("rindenwaechter", 1, (1, 28, 1, 35))
    L.spawn("wurzelkriecher", 2, (1, 62, 36, 62))
    L.spawn("wurzelkriecher", 1, (36, 62, 1, 35))
    L.spawn("gluehwisp", 1, (1, 28, 1, 62))
    L.spawn("gluehwisp", 1, (36, 62, 1, 62))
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
        "source": "T-0025/T-0063, erzeugt von tools/level/make_waldebenen.py. Spalten und Reihen 1-basiert wie im Parser.",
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

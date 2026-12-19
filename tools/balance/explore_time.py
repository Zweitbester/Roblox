"""Simulation: Zeit zum Aufdecken einer Ebene in Abhaengigkeit vom Sichtradius (T-0023, T-0015 Teil a).

Ein Erkunder laeuft auf einer zufaelligen 64 x 64-Ebene (Hindernisse als Klumpen) immer zum naechsten
Feld, von dem aus mindestens ein Achtel der Sichtflaeche neu waere, bis 95 % der begehbaren Felder
gesehen sind. Das ist der Idealweg (Untergrenze). Ein echter Spieler braucht laut Annahme das
Dreifache (Wirkungsgrad 0,3) plus Zeit fuer Kaempfe. Werte: data/balance/cartography.json.

Aufruf:  C:/Python315/python.exe tools/balance/explore_time.py   (Exit-Code 1, wenn der Basisradius
die Zielzeit verfehlt)
"""

from __future__ import annotations

import collections
import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CART = json.loads((ROOT / "data" / "balance" / "cartography.json").read_text(encoding="utf-8"))
WORLD = json.loads((ROOT / "data" / "balance" / "world.json").read_text(encoding="utf-8"))
N = WORLD["mapGridSize"]
CELL = WORLD["cellSize"]
WALK_SPEED = 16.0  # Studs/s, Standardlaufgeschwindigkeit Roblox
CELLS_PER_SECOND = WALK_SPEED / CELL
SEEDS = range(6)
COVER = 0.95


def make_layer(seed: int, blocked_share: float) -> list[list[int]]:
    rnd = random.Random(seed)
    grid = [[0] * N for _ in range(N)]
    blocked, target = 0, int(N * N * blocked_share)
    while blocked < target:
        cx, cy, r = rnd.randrange(N), rnd.randrange(N), rnd.choice([1, 1, 2, 2, 3, 4])
        for y in range(max(0, cy - r), min(N, cy + r + 1)):
            for x in range(max(0, cx - r), min(N, cx + r + 1)):
                if (x - cx) ** 2 + (y - cy) ** 2 <= r * r and not grid[y][x]:
                    grid[y][x] = 1
                    blocked += 1
    return grid


def largest_walkable(grid: list[list[int]]) -> set[tuple[int, int]]:
    seen: set[tuple[int, int]] = set()
    best: list[tuple[int, int]] = []
    for y in range(N):
        for x in range(N):
            if grid[y][x] == 0 and (x, y) not in seen:
                comp, queue = [], collections.deque([(x, y)])
                seen.add((x, y))
                while queue:
                    a, b = queue.popleft()
                    comp.append((a, b))
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        c, d = a + dx, b + dy
                        if 0 <= c < N and 0 <= d < N and grid[d][c] == 0 and (c, d) not in seen:
                            seen.add((c, d))
                            queue.append((c, d))
                if len(comp) > len(best):
                    best = comp
    return set(best)


def disk(radius: int) -> list[tuple[int, int]]:
    return [(dx, dy) for dx in range(-radius, radius + 1) for dy in range(-radius, radius + 1) if dx * dx + dy * dy <= radius * radius + 0.5]


def ideal_steps(walk: set[tuple[int, int]], radius: int) -> int:
    offsets = disk(radius)
    known: set[tuple[int, int]] = set()

    def reveal(p: tuple[int, int]) -> None:
        for dx, dy in offsets:
            c = (p[0] + dx, p[1] + dy)
            if c in walk:
                known.add(c)

    pos, steps = min(walk), 0
    reveal(pos)
    need = int(COVER * len(walk))
    while len(known) < need:
        queue, seen, found = collections.deque([(pos, 0)]), {pos}, None
        while queue:
            p, dist = queue.popleft()
            gain = sum(1 for dx, dy in offsets if (p[0] + dx, p[1] + dy) in walk and (p[0] + dx, p[1] + dy) not in known)
            if gain >= max(3, len(offsets) // 8):
                found = (p, dist)
                break
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                c = (p[0] + dx, p[1] + dy)
                if c in walk and c not in seen:
                    seen.add(c)
                    queue.append((c, dist + 1))
        if not found:
            break
        pos = found[0]
        steps += found[1]
        reveal(pos)
    return steps


def main() -> int:
    ex = CART["exploration"]
    base = CART["vision"]["baseRadiusCells"]
    print(f"Raster {N} x {N}, Feld {CELL} Studs, Tempo {WALK_SPEED:.0f} Studs/s = {CELLS_PER_SECOND:.1f} Felder/s")
    print(f"Wirkungsgrad echter Spieler {ex['efficiencyOfPlayers']}, Kampfzeit {ex['encounterMinutes']} min, Ziel {ex['targetMinutesPerLayer']} min\n")
    print("| Hindernisanteil | Radius (Felder) | Idealweg (min) | geschätzt echt (min) |")
    print("|---|---|---|---|")
    estimate_at_base: list[float] = []
    for blocked in (0.2, 0.3, 0.4):
        for radius in (2, 3, 4, 5, 6):
            minutes = []
            for seed in SEEDS:
                walk = largest_walkable(make_layer(seed, blocked))
                minutes.append(ideal_steps(walk, radius) / CELLS_PER_SECOND / 60)
            ideal = sum(minutes) / len(minutes)
            real = ideal / ex["efficiencyOfPlayers"] + ex["encounterMinutes"]
            mark = " (Basis)" if radius == base else ""
            print(f"| {blocked:.0%} | {radius}{mark} | {ideal:.1f} | {real:.0f} |")
            if radius == base:
                estimate_at_base.append(real)
    lo, hi = ex["reasonableRangeMinutes"]
    bad = [e for e in estimate_at_base if not lo <= e <= hi]
    if bad:
        print(f"\nFEHLER: Basisradius {base}: Schätzungen {[round(e) for e in estimate_at_base]} ausserhalb {lo}-{hi} min")
        return 1
    print(f"\nBasisradius {base}: {min(estimate_at_base):.0f}-{max(estimate_at_base):.0f} min, Ziel {ex['targetMinutesPerLayer']} min (Bereich {lo}-{hi}).")
    return 0


if __name__ == "__main__":
    sys.exit(main())

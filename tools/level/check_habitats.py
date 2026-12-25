"""Prueft die Lebensraum-Regeln der Wald-Gegner und das offene Gelaende (T-0063).

Aufruf:  .venv/Scripts/python tools/level/check_habitats.py
Exit-Code 1 bei Fehlern. Je Ebene:
  1. Jede Art jeder Spawn-Zone (M) und jedes Horts steht in ihrem Lebensraum (habitats.py).
  2. Keine Art kommt auf einer Ebene unterhalb ihrer Mindeststufe vor (niedrigere auf hoeheren ist erlaubt).
  3. Jedes Feld ausser Wand ist vom Start erreichbar (Stufe fuer Stufe).
  4. Nachbarfelder unterscheiden sich um hoechstens MAX_STEP Stufen (Wasser zaehlt als eine Stufe unter Boden).
"""

import json
import sys
from pathlib import Path

import habitats

ROOT = Path(__file__).resolve().parents[2]
MAX_STEP = 2
N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))


def load(rel: str):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def height(ch: str) -> int:
    return -1 if ch == "~" else int(ch) if ch.isdigit() else 0


def check_layer(layer: int, grid: list[str], entry: dict, monsters: dict) -> list[str]:
    problems: list[str] = []
    zones, hort = entry["zones"], entry.get("hort", [])

    def area(z: dict) -> int:
        return (z["c1"] - z["c0"] + 1) * (z["r1"] - z["r0"] + 1)

    def smallest(candidates: list[dict], x: int, y: int) -> dict | None:
        hit = [z for z in candidates if z["c0"] <= x + 1 <= z["c1"] and z["r0"] <= y + 1 <= z["r1"]]
        return min(hit, key=area) if hit else None

    used: set[str] = set()
    for y, line in enumerate(grid):
        for x, ch in enumerate(line):
            in_hort = smallest(hort, x, y) if entry.get("hortSpecies") else None
            if ch == "M":
                zone = smallest(zones, x, y)
                species = entry["hortSpecies"] if in_hort else zone["species"] if zone else []
                if not species:
                    problems.append(f"M in Spalte {x + 1}, Reihe {y + 1} ohne Art")
            elif ch == "H" and in_hort:
                species = entry["hortSpecies"]
            else:
                continue
            found = habitats.tags(grid, layer, x, y)
            for name in species:
                used.add(name)
                if ch == "H" or in_hort:
                    # Horte sind gesetzte Nester: nur das Verbot (Siedlung, Lager) zaehlt
                    if "dorf" in found:
                        problems.append(f"Hort mit {name} in einer Siedlung (Spalte {x + 1}, Reihe {y + 1})")
                elif not habitats.allowed(name, found):
                    problems.append(f"{name} in Spalte {x + 1}, Reihe {y + 1} ausserhalb des Lebensraums ({sorted(found)})")
    for name in sorted(used):
        if monsters[name]["levelMin"] > layer:
            problems.append(f"{name} (ab Stufe {monsters[name]['levelMin']}) steht auf der niedrigeren Ebene {layer}")

    cells = {(x, y): ch for y, line in enumerate(grid) for x, ch in enumerate(line)}
    start = next(c for c, ch in cells.items() if ch == "P")
    seen, stack = {start}, [start]
    while stack:
        x, y = stack.pop()
        for dx, dy in N4:
            n = (x + dx, y + dy)
            ch = cells.get(n, "#")
            if ch != "#" and n not in seen and abs(max(height(ch), 0) - max(height(cells[(x, y)]), 0)) <= 1:
                seen.add(n)
                stack.append(n)
    lost = [c for c, ch in cells.items() if ch != "#" and c not in seen]
    if lost:
        problems.append(f"{len(lost)} Felder ohne Zugang, z. B. {sorted(lost)[:3]} (0-basiert)")
    for (x, y), ch in cells.items():
        for n in ((x + 1, y), (x, y + 1)):
            other = cells.get(n, "#")
            if "#" not in (ch, other) and abs(height(ch) - height(other)) > MAX_STEP:
                problems.append(f"Stufensprung {ch}/{other} bei Spalte {x + 1}, Reihe {y + 1}")
    return problems


def main() -> int:
    data = load("data/world/layerMonsters.json")["layers"]
    monsters = load("data/balance/forestMonsters.json")["monsters"]
    failed = False
    for entry in load("data/world/layers.json")["layers"]:
        layer = entry["layer"]
        grid = (ROOT / "data/levels" / f"{entry['level']}.txt").read_text(encoding="utf-8").rstrip("\n").split("\n")
        problems = check_layer(layer, grid, data[str(layer)], monsters)
        walls = sum(line.count("#") for line in grid)
        spawns = sum(line.count("M") for line in grid)
        species = sorted({s for z in data[str(layer)]["zones"] for s in z["species"]})
        print(f"Ebene {layer:>2} {'FEHLER' if problems else 'OK '} M {spawns}, '#' {walls * 100 // 4096} %: {', '.join(species)}")
        for p in problems[:10]:
            failed = True
            print("    -", p)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

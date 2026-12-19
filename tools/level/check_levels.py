"""Prueft die Wald-Ebenen (T-0025): Nachbau von LevelParser.parse/checkRules, Erreichbarkeit und Instanzbudget.

Aufruf:  C:/Python315/python.exe tools/level/check_levels.py [Levelname ...]
Ohne Parameter: alle Ebenen aus data/world/layers.json. Exit-Code 1 bei Fehlern.

Geprueft wird wie in src/shared/LevelParser.luau und LayerPlan.luau:
  erlaubte Zeichen (inkl. G = Sammelstelle, T-0036: jedes G liegt in einer Zone von data/world/layerGather.json), genau ein P, hoechstens ein R und W, zusammenhaengende Gruppen (H < > O T B),
  Regeln je Ebenentyp (Tabelle in design/levels/legend.md), Typ gegen den Weltplan.
Zusaetzlich (nicht im Parser): Erreichbarkeit von P aus (Hoehenunterschied hoechstens 1 Stufe je Schritt,
Wasser watbar), jedes M und H, R, W, O, T, B, < und > muss erreichbar sein; Instanzzahl mit Zusammenfassen
(gleiches Greedy-Verfahren wie CellMerge.merge, Kantenlaenge hoechstens mergeMaxCells).
"""

import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
ALLOWED = set(' .#PRMHWG~<>OTB123456789')
BUDGET = 5000
KINDS = {
    #            R    W    <    >    H    O    T    B   (+ Pflicht, - verboten, o erlaubt)
    "normal": "- - + + o - - -",
    "waystone": "- + + + o - - -",
    "village": "+ - + + o - - -",
    "capital": "- + o + - + - -",
    "boss": "+ - + - - - + +",
}
FEATURES = ["R", "W", "<", ">", "H", "O", "T", "B"]
NEIGHBOURS = ((1, 0), (-1, 0), (0, 1), (0, -1))


def expected_kind(layer: int, villages: set[int]) -> str:
    pos = (layer - 1) % 10 + 1
    if pos == 1:
        return "capital"
    if pos == 10:
        return "boss"
    if pos == 5:
        return "waystone"
    if layer in villages:
        return "village"
    return "normal"


def groups(cells: set[tuple[int, int]]) -> int:
    seen: set[tuple[int, int]] = set()
    count = 0
    for cell in cells:
        if cell in seen:
            continue
        count += 1
        stack = [cell]
        seen.add(cell)
        while stack:
            x, y = stack.pop()
            for dx, dy in NEIGHBOURS:
                n = (x + dx, y + dy)
                if n in cells and n not in seen:
                    seen.add(n)
                    stack.append(n)
    return count


def count_instances(grid: list[str], max_span: int) -> tuple[int, int]:
    merge: dict[str, set[tuple[int, int]]] = {}
    single = 0
    for y, line in enumerate(grid):
        for x, ch in enumerate(line):
            if ch == " ":
                continue
            if ch == "P":
                single += 1
                continue
            if ch == "~":
                keys = ["WaterBed", "Water"]
            else:
                keys = ["Floor"]
                if ch == "#":
                    keys.append("Wall")
                elif ch.isdigit():
                    keys.append("Block" + ch)
                elif ch == "B":
                    keys.append("BossArena")
                elif ch in "RWMH<>OTG":
                    single += 1
            for key in keys:
                merge.setdefault(key, set()).add((x, y))
    unmerged = single + sum(len(c) for c in merge.values())
    rects = 0
    for cells in merge.values():
        free = set(cells)
        for x, y in sorted(cells, key=lambda c: (c[1], c[0])):
            if (x, y) not in free:
                continue
            w = 1
            while w < max_span and (x + w, y) in free:
                w += 1
            d = 1
            while d < max_span and all((x + k, y + d) in free for k in range(w)):
                d += 1
            for dy in range(d):
                for dx in range(w):
                    free.discard((x + dx, y + dy))
            rects += 1
    return unmerged, single + rects


def gather_zones(gather: dict, layer: int) -> list[dict]:
    entry = gather.get("layers", {}).get(str(layer))
    return entry["zones"] if entry else []


def check_gather(by: dict[str, set[tuple[int, int]]], zones: list[dict], lines: set[str]) -> list[str]:
    """Sammelstellen (G): jede liegt in einer Zone von layerGather.json, jede Zone nennt eine bekannte Linie."""
    problems: list[str] = []
    for zone in zones:
        if zone["line"] not in lines:
            problems.append(f"layerGather.json: unbekannte Linie {zone['line']!r}")
    for x, y in sorted(by.get("G", set()), key=lambda c: (c[1], c[0])):
        column, row = x + 1, y + 1
        if not any(z["c0"] <= column <= z["c1"] and z["r0"] <= row <= z["r1"] for z in zones):
            problems.append(f"G in Spalte {column}, Reihe {row} liegt in keiner Zone von layerGather.json")
    return problems


def check(name: str, kind: str, max_span: int, zones: list[dict] | None = None, lines: set[str] | None = None) -> tuple[list[str], str]:
    problems: list[str] = []
    text = (ROOT / "data" / "levels" / f"{name}.txt").read_text(encoding="utf-8")
    grid = text.replace("\r", "").split("\n")
    if grid and grid[-1] == "":
        grid.pop()
    by: dict[str, set[tuple[int, int]]] = {}
    for y, line in enumerate(grid):
        for x, ch in enumerate(line):
            if ch not in ALLOWED:
                problems.append(f"unbekanntes Zeichen {ch!r} Reihe {y + 1}, Spalte {x + 1}")
            elif ch != " ":
                by.setdefault(ch, set()).add((x, y))
    width = max(len(line) for line in grid)
    if width != 64 or len(grid) != 64:
        problems.append(f"Groesse {width} x {len(grid)} statt 64 x 64")
    if len(by.get("P", ())) != 1:
        problems.append(f"{len(by.get('P', ()))} Spielerstarts P")
        return problems, ""
    for ch in "RW":
        if len(by.get(ch, ())) > 1:
            problems.append(f"mehr als ein {ch}")
    for ch in "H<>OTB":
        if groups(by.get(ch, set())) > 1:
            problems.append(f"{ch} bildet {groups(by[ch])} getrennte Gruppen")
    for feature, need in zip(FEATURES, KINDS[kind].split()):
        present = len(by.get(feature, ())) > 0
        if need == "+" and not present:
            problems.append(f"{feature} fehlt (Typ {kind})")
        if need == "-" and present:
            problems.append(f"{feature} nicht erlaubt (Typ {kind})")

    problems += check_gather(by, zones or [], lines or set())

    # Erreichbarkeit
    def height(ch: str) -> int:
        return int(ch) if ch.isdigit() else 0

    start = next(iter(by["P"]))
    seen = {start}
    stack = [start]
    while stack:
        x, y = stack.pop()
        h = height(grid[y][x])
        for dx, dy in NEIGHBOURS:
            nx, ny = x + dx, y + dy
            if not (0 <= ny < len(grid) and 0 <= nx < len(grid[ny])):
                continue
            c = grid[ny][nx]
            if c in "# " or (nx, ny) in seen or abs(height(c) - h) > 1:
                continue
            seen.add((nx, ny))
            stack.append((nx, ny))
    for ch in "MHRWGO<>TB":
        lost = by.get(ch, set()) - seen
        if lost:
            problems.append(f"{len(lost)} Felder {ch} nicht erreichbar (z. B. Spalte {min(lost)[0] + 1}, Reihe {min(lost)[1] + 1})")
    # Regel: R vor der Arena, nicht in der Arena; T hinter der Arena (nur ueber die Arena erreichbar)
    if kind == "boss":
        blocked = set(by.get("B", set()))
        seen2 = {start}
        stack = [start]
        while stack:
            x, y = stack.pop()
            h = height(grid[y][x])
            for dx, dy in NEIGHBOURS:
                nx, ny = x + dx, y + dy
                if not (0 <= ny < len(grid) and 0 <= nx < len(grid[ny])):
                    continue
                c = grid[ny][nx]
                if c in "# " or (nx, ny) in seen2 or (nx, ny) in blocked or abs(height(c) - h) > 1:
                    continue
                seen2.add((nx, ny))
                stack.append((nx, ny))
        if not by["R"] <= seen2:
            problems.append("R nur ueber die Arena erreichbar")
        if by["T"] & seen2:
            problems.append("T ist an der Arena vorbei erreichbar")
    unmerged, merged = count_instances(grid, max_span)
    if merged >= BUDGET:
        problems.append(f"Instanzbudget: {merged} >= {BUDGET}")
    counts = {ch: len(by.get(ch, ())) for ch in "MH<>"}
    info = f"{merged} Instanzen (einzeln {unmerged}), M {counts['M']}, H {counts['H']}, erreichbar {len(seen)}"
    return problems, info


def main() -> int:
    layers = json.loads((ROOT / "data" / "world" / "layers.json").read_text(encoding="utf-8"))
    world = json.loads((ROOT / "data" / "balance" / "world.json").read_text(encoding="utf-8"))
    settlements = json.loads((ROOT / "data" / "world" / "settlements.json").read_text(encoding="utf-8"))
    villages = {s["level"] for s in settlements if s["type"] == "village"}
    max_span = world["mergeMaxCells"]
    gather = json.loads((ROOT / "data" / "world" / "layerGather.json").read_text(encoding="utf-8"))
    materials = json.loads((ROOT / "data" / "items" / "materials.json").read_text(encoding="utf-8"))
    lines = set(materials["lines"])
    wanted = sys.argv[1:]
    failed = False
    used: dict[str, int] = {}
    for entry in sorted(layers["layers"], key=lambda e: e["layer"]):
        if wanted and entry["level"] not in wanted:
            continue
        exp = expected_kind(entry["layer"], villages)
        problems: list[str] = []
        if entry["kind"] != exp:
            problems.append(f"Typ {entry['kind']} statt {exp} (Weltplan)")
        if entry["level"] in used:
            problems.append("Level doppelt belegt")
        used[entry["level"]] = entry["layer"]
        more, info = check(entry["level"], entry["kind"], max_span, gather_zones(gather, entry["layer"]), lines)
        problems += more
        status = "OK " if not problems else "FEHLER"
        print(f"Ebene {entry['layer']:>2} {entry['level']:<24} {entry['kind']:<9} {status} {info}")
        for p in problems:
            failed = True
            print("    -", p)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

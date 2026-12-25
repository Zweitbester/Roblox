"""Prueft Kollision und Erreichbarkeit der Wald-Ebenen im Feinraster (T-0060, D-0037).

Aufruf:  .venv/Scripts/python tools/level/check_colliders.py [--map Ebene]
Exit-Code 1 bei Fehlern. --map gibt die Baumgruppen einer Ebene als Karte aus (t = Stamm, # = Wand).

Python-Nachbau der betroffenen Teile von src/shared/DecorRules.luau (hash, Wandarten, openTrees, Baum- und
Buschplaetze), CrownRules.luau und KitMapping.luau. Wer dort die Regel aendert, aendert sie auch hier. Geprueft wird
die Obermenge: alle Busch-Kandidaten, auch solche, die das Budget spaeter ausduennt. Je Ebene:
  1. Feinraster (1 Stud, Figur mit Radius BODY_RADIUS): Jedes Feld, das im Feldraster (check_levels.py) erreichbar
     ist, bleibt erreichbar; kein anderes Feld kommt hinzu. Pflichtziele M H R W G O T B < > in der Feldmitte.
  2. Das geschlossene Themen-Tor laesst sich nicht umgehen.
  3. Stamm- und Buschkerne liegen im eigenen Feld; feste Buesche stehen nie neben Bloecken, Kerne unter Kletterhoehe.
  4. Hoechster Standplatz plus Sprung bleibt unter der Oberkante der Sperren ueber Waenden.
  5. Instanzen je Ebene (nach oben abgeschaetzt) unter dem Ziel, Welt unter WORLD_BUDGET.
"""

import json
import math
import sys
from collections import deque
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
BODY_RADIUS = 1.2  # Studs; Figur ist rund 2 breit
JUMP_STUDS = 7.2
LAYER_BUDGET = 5000
WORLD_BUDGET = 20000
N4 = ((0, -1), (0, 1), (-1, 0), (1, 0))  # wie NEIGHBOURS
N8 = N4 + ((-1, -1), (1, -1), (-1, 1), (1, 1))  # wie AROUND
MODULUS, MULTIPLIER = 2147483647, 48271
SALT_TREE, SALT_SCALE, SALT_X, SALT_Z, SALT_UNDER, SALT_PICK, SALT_SCATTER = 1, 3, 4, 5, 6, 8, 100
SALT_TOP, SALT_MOSS, SALT_EDGE = 7, 20, 30
KINDS = {"P": "spawn", "R": "returnPoint", "W": "waystone", "M": "monsterSpawn", "H": "hort", "G": "gatherNode",
         "<": "exitDown", ">": "exitUp", "O": "portal", "T": "themeGate", "B": "bossArena"}

sys.path.insert(0, str(Path(__file__).resolve().parent))
import check_levels  # noqa: E402  (arrival_cell)


def load(rel: str):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def roll(layer: int, c: int, r: int, salt: int) -> float:
    h = 12345
    for v in (layer, c, r, salt, 0):
        h = ((h + v) * MULTIPLIER) % MODULUS
        h = (h ^ (h >> 13)) % MODULUS
    return ((h * MULTIPLIER) % MODULUS) / MODULUS


def pick(entries: list, value: float) -> str:
    rest = value * sum(w for _, w in entries)
    for name, weight in entries:
        rest -= weight
        if rest < 0:
            return name
    return entries[-1][0]


def in_zone(z: dict, c: int, r: int) -> bool:
    if "radius" in z:
        return (c - z["column"]) ** 2 + (r - z["row"]) ** 2 <= z["radius"] ** 2
    return z["c0"] <= c <= z["c1"] and z["r0"] <= r <= z["r1"]


def groups(cells, steps) -> list[list]:
    waiting = set(cells)
    out = []
    for first in sorted(waiting, key=lambda p: (p[1], p[0])):
        if first not in waiting:
            continue
        waiting.discard(first)
        group = [first]
        for c, r in group:
            for dc, dr in steps:
                n = (c + dc, r + dr)
                if n in waiting:
                    waiting.discard(n)
                    group.append(n)
        out.append(group)
    return out


def steps_of(ch: str) -> int:
    return int(ch) if ch.isdigit() else 0


def merged(cells: dict, max_span: int) -> int:
    """Anzahl Rechtecke wie CellMerge.merge; cells: Feld -> Schluessel."""
    free = dict(cells)
    count = 0
    for c, r in sorted(cells, key=lambda p: (p[1], p[0])):
        key = free.get((c, r))
        if key is None:
            continue
        w = 1
        while w < max_span and free.get((c + w, r)) == key:
            w += 1
        d = 1
        while d < max_span and all(free.get((c + k, r + d)) == key for k in range(w)):
            d += 1
        for dr in range(d):
            for dc in range(w):
                del free[(c + dc, r + dr)]
        count += 1
    return count


class Layer:
    def __init__(self, entry: dict, decor: dict, world: dict, npcs: dict):
        self.number, self.name = entry["layer"], entry["level"]
        self.cfg, self.world = decor, world
        self.level = decor["levels"][self.name]
        self.grid = (ROOT / "data/levels" / f"{self.name}.txt").read_text(encoding="utf-8").rstrip("\n").split("\n")
        self.cells = {(c, r): ch for r, line in enumerate(self.grid, 1) for c, ch in enumerate(line, 1) if ch != " "}
        self.w, self.h = max(map(len, self.grid)), len(self.grid)
        self.npcs = npcs
        self.trees, self.closed = self.find_trees()
        self.colliders = self.find_colliders()

    def roll(self, cell, salt):
        return roll(self.number, cell[0], cell[1], salt)

    def is_wall(self, p) -> bool:
        return self.cells.get(p) == "#"

    def find_trees(self):
        wanted, loose = set(), []
        for p, ch in self.cells.items():
            if ch != "#":
                continue
            zone = next((z for z in self.level.get("zones", []) if in_zone(z, *p)), None)
            if zone:
                if self.cfg["wallKinds"][zone["kind"]].get("trees"):
                    wanted.add(p)
            elif not (p[0] in (1, self.w) or p[1] in (1, self.h)):
                loose.append(p)
        for group in groups(loose, N4):
            if len(group) <= self.level["treeGroupMaxCells"]:
                wanted |= set(group)
        closed = set()
        for group in groups(wanted, N8):
            ring = {(c + dc, r + dr) for c, r in group for dc, dr in N8}
            ring = {p for p in ring if p in self.cells and not self.is_wall(p) and steps_of(self.cells[p]) <= 1}
            if len(groups(ring, N4)) > 1:
                closed |= set(group)
        return wanted - closed, closed

    def solid(self, prop: str, cell, dx: float, dz: float) -> tuple:
        spec = self.cfg["props"][prop]
        scale = spec["scale"] * (1 + (self.roll(cell, SALT_SCALE) * 2 - 1) * spec["scaleJitter"])
        half = self.world["cellSize"] / 2
        x = (cell[0] - 1) * 2 * half + half + dx
        z = (cell[1] - 1) * 2 * half + half + dz
        kind = "bush" if prop.startswith("Bush") else "tree"
        return kind, cell, x, z, spec["collider"]["diameter"] * scale / 2, spec["collider"].get("height", 0) * scale

    def beside_block(self, p) -> bool:
        return any(self.cells.get((p[0] + dc, p[1] + dr), ".").isdigit() for dc, dr in N8)

    def keep_out(self) -> set:
        radius = self.cfg["keepOutCells"]
        spots = [(p, radius[KINDS[ch]]) for p, ch in self.cells.items() if ch in KINDS]
        for ch in "<>":
            a = check_levels.arrival_cell(self.grid, ch, self.world["arrivalDistanceCells"])
            if a:
                spots.append(((a[0] + 1, a[1] + 1), radius["arrival"]))
        for e in self.npcs.get("vendors", []) + self.npcs.get("stations", []):
            spots.append(((e["column"], e["row"]), radius["npc"]))
        return {(c + dc, r + dr) for (c, r), k in spots for dc in range(-k, k + 1) for dr in range(-k, k + 1)}

    def find_colliders(self) -> list[tuple]:
        out = []
        shape, jitter = self.cfg["shape"], self.cfg["shape"]["treeJitterStuds"]
        for p in sorted(self.trees):
            dx, dz = ((self.roll(p, s) * 2 - 1) * jitter for s in (SALT_X, SALT_Z))
            out.append(self.solid(pick(self.level["trees"], self.roll(p, SALT_TREE)), p, dx, dz))
            if self.roll(p, SALT_UNDER) < self.level["underbrushShare"] and not self.beside_block(p):
                bush = pick(self.level["bushes"], self.roll(p, SALT_UNDER + SALT_PICK))
                for dc, dr in N4:
                    if self.cells.get((p[0] + dc, p[1] + dr), "#") != "#":
                        inset = self.world["cellSize"] / 2 - shape["underbrushInsetStuds"]
                        out.append(self.solid(bush, p, dc * inset, dr * inset))
                        break
        blocked = self.keep_out()
        for p, ch in self.cells.items():
            if ch != "." or p in blocked or any(in_zone(z, *p) for z in self.level.get("clear", [])):
                continue
            # Obermenge: Buesche auch dort, wo eine fruehere Streu-Regel das Feld schon belegt
            for number, rule in enumerate(self.level["scatter"], 1):
                if "collider" not in self.cfg["props"][rule["prop"]]:
                    continue
                if self.roll(p, SALT_SCATTER + number) >= rule["share"] or self.beside_block(p):
                    continue
                for dc, dr in N4:
                    if self.is_wall((p[0] + dc, p[1] + dr)) and self.cells.get((p[0] - dc, p[1] - dr)) == ".":
                        s = shape["edgeShiftStuds"]
                        out.append(self.solid(rule["prop"], p, dc * s, dr * s))
                        break
        return out

    def coarse(self) -> set:
        start = next(p for p, ch in self.cells.items() if ch == "P")
        seen, stack = {start}, [start]
        while stack:
            p = stack.pop()
            for dc, dr in N4:
                n = (p[0] + dc, p[1] + dr)
                ch = self.cells.get(n, "#")
                if ch != "#" and n not in seen and abs(steps_of(ch) - steps_of(self.cells[p])) <= 1:
                    seen.add(n)
                    stack.append(n)
        return seen

    def fine(self, gate_closed: bool = False) -> tuple[set, list]:
        """Erreichte Felder und Raster der erreichten Punkte (1 Stud, Punkt in der Mitte jedes Studs)."""
        size = self.world["cellSize"]
        width, depth = self.w * size, self.h * size
        height = [[None] * width for _ in range(depth)]  # None = gesperrt
        for (c, r), ch in self.cells.items():
            if (ch == "#" and (c, r) not in self.trees) or (gate_closed and ch == "T"):
                continue
            for z in range((r - 1) * size, r * size):
                for x in range((c - 1) * size, c * size):
                    height[z][x] = steps_of(ch)
        reach = math.ceil(BODY_RADIUS)
        solid = [(dx, dz) for dx in range(-reach, reach + 1) for dz in range(-reach, reach + 1)
                 if math.hypot(max(0, abs(dx) - 0.5), max(0, abs(dz) - 0.5)) < BODY_RADIUS]
        free = [[False] * width for _ in range(depth)]
        for z in range(depth):
            for x in range(width):
                if height[z][x] is None:
                    continue
                free[z][x] = all(0 <= x + dx < width and 0 <= z + dz < depth and height[z + dz][x + dx] is not None
                                 for dx, dz in solid)
        for _, _, cx, cz, radius, _ in self.colliders:
            limit = radius + BODY_RADIUS
            for z in range(max(0, int(cz - limit)), min(depth, int(cz + limit) + 1)):
                for x in range(max(0, int(cx - limit)), min(width, int(cx + limit) + 1)):
                    if math.hypot(x + 0.5 - cx, z + 0.5 - cz) < limit:
                        free[z][x] = False
        c, r = next(p for p, ch in self.cells.items() if ch == "P")
        start = ((c - 1) * size + size // 2, (r - 1) * size + size // 2)
        seen = [[False] * width for _ in range(depth)]
        seen[start[1]][start[0]] = True
        queue = deque([start])
        reached = set()
        while queue:
            x, z = queue.popleft()
            reached.add((x // size + 1, z // size + 1))
            for dx, dz in N4:
                nx, nz = x + dx, z + dz
                if 0 <= nx < width and 0 <= nz < depth and free[nz][nx] and not seen[nz][nx] \
                        and abs(height[nz][nx] - height[z][x]) <= 1:
                    seen[nz][nx] = True
                    queue.append((nx, nz))
        return reached, seen

    def decoration(self) -> int:
        """Requisiten und Dachteile, nach oben abgeschaetzt (Moos- und Randstreifen einzeln je Feld gezaehlt)."""
        limits, level = self.cfg["limits"], self.level
        kinds = self.cfg["wallKinds"]
        count = len(self.trees) + 2 * sum(1 for z in level.get("zones", []) if kinds[z["kind"]].get("roof"))
        blocked = self.keep_out()
        floor = sum(1 for p, ch in self.cells.items() if ch == "." and p not in blocked and any(
            self.roll(p, SALT_SCATTER + n) < rule["share"] for n, rule in enumerate(level["scatter"], 1)))
        count += min(floor, limits["maxFloorDecor"])
        count += sum(1 for k, p, *_ in self.colliders if k == "bush" and p in self.trees)
        reach = limits["topReachCells"]
        for p, ch in self.cells.items():
            if ch != "#" or p in self.trees:
                continue
            zone = next((z for z in level.get("zones", []) if in_zone(z, *p)), None)
            border = p[0] in (1, self.w) or p[1] in (1, self.h)
            kind = kinds[zone["kind"] if zone else level["border"] if border else level["wall"]]
            near = any(self.cells.get((p[0] + dc, p[1] + dr), "#") != "#"
                       for dc in range(-reach, reach + 1) for dr in range(-reach, reach + 1))
            count += kind.get("top") is not None and near and self.roll(p, SALT_TOP) < kind.get("topShare", 0)
            for i, (dc, dr) in enumerate(N4):
                if self.cells.get((p[0] + dc, p[1] + dr), "#") != "#":
                    count += self.roll(p, SALT_MOSS + i) < kind.get("mossShare", 0)
                    count += self.roll(p, SALT_EDGE + i) < kind.get("edgeShare", 0)
        return min(count, limits["maxInstancesPerLayer"])

    def instances(self) -> tuple[int, int, int]:
        """(Koerper dieser Aufgabe: Staemme, Buesche, Sperren; Platten; Obergrenze der ganzen Ebene)."""
        span = self.world["mergeMaxCells"]
        crowns = merged({p: "k" for p, ch in self.cells.items() if ch == "#" and p not in self.trees}, span)
        slabs = merged({p: ch for p, ch in self.cells.items() if ch.isdigit()}, span)
        for dc, dr in N4:
            slabs += merged({p: str(p[1] if dc == 0 else p[0]) for p, ch in self.cells.items()
                             if ch == "~" and self.cells.get((p[0] + dc, p[1] + dr)) != "~"}, span)
        _, base = check_levels.count_instances(self.grid, span)
        # Ebene ohne Dekoration (mit allen Waenden) + Platz fuer geteilte Flaechen + Dekoration
        bodies = len(self.colliders) + crowns
        return bodies, slabs, base + 150 + self.decoration() + slabs + bodies


def check(layer: Layer) -> tuple[list[str], str, int]:
    problems = []
    size, world = layer.world["cellSize"], layer.world
    coarse = layer.coarse()
    reached, seen = layer.fine()
    lost = coarse - reached
    gained = {p for p in reached - coarse if p not in layer.trees}
    if lost:
        problems.append(f"{len(lost)} Felder nicht mehr erreichbar, z. B. {sorted(lost)[:4]}")
    if gained:
        problems.append(f"{len(gained)} Felder neu erreichbar, z. B. {sorted(gained)[:4]}")
    for p, ch in layer.cells.items():
        if ch in KINDS and not seen[(p[1] - 1) * size + size // 2][(p[0] - 1) * size + size // 2]:
            problems.append(f"Mitte von {ch} in Spalte {p[0]}, Reihe {p[1]} nicht erreichbar")
    gate = [p for p, ch in layer.cells.items() if ch == "T"]
    if gate:
        behind, _ = layer.fine(gate_closed=True)
        rows = {r for _, r in gate}
        strip = {(c, r + d) for c, r in gate for d in (-1, 1)} - set(gate)
        beyond = {p for p in strip if layer.cells.get(p) == "." and p[1] not in rows and p[1] < min(rows)}
        if not beyond or beyond & behind:
            problems.append("Themen-Tor: Streifen dahinter fehlt oder ist bei geschlossenem Tor erreichbar")
    for kind, (c, r), x, z, radius, height in layer.colliders:
        # Buesche an einer Wand duerfen in die Wand ragen; auf Baumfeldern bleibt alles im Feld
        over = max(abs(x - (c - 0.5) * size), abs(z - (r - 0.5) * size)) + radius - size / 2
        if (c, r) in layer.trees and over > 0.1:
            problems.append(f"{kind} in Spalte {c}, Reihe {r} ragt {over:.2f} Studs aus dem Feld")
        if kind == "bush" and height + JUMP_STUDS >= world["wallHeight"]:
            problems.append(f"Busch in Spalte {c}, Reihe {r} ist mit {height:.1f} Studs eine Kletterhilfe")
    border = [p for p in layer.trees if p[0] in (1, layer.w) or p[1] in (1, layer.h)]
    if border:
        problems.append(f"Baum ohne Wand am Kartenrand: {border[:3]}")
    highest = max([steps_of(ch) for ch in layer.cells.values()]) * world["stepHeight"]
    highest = max(highest, world["waystoneHeight"])
    if highest + JUMP_STUDS >= world["wallHeight"] + world["crownHeight"]:
        problems.append("Sprung vom hoechsten Block reicht ueber die Sperren der Wandkronen")
    bodies, slabs, total = layer.instances()
    if total >= LAYER_BUDGET:
        problems.append(f"Instanzen {total} >= {LAYER_BUDGET}")
    trunks = sum(1 for k in layer.colliders if k[0] == "tree")
    info = (f"{len(coarse)} Felder erreichbar, {trunks} Staemme, {len(layer.colliders) - trunks} Buschkerne (hoechstens), "
            f"{len(layer.closed)} Baumfelder bleiben Wand {sorted(layer.closed)[:3] or ''}, "
            f"{bodies} Koerper, {slabs} Platten, hoechstens {total} Instanzen")
    return problems, info, total


def main() -> int:
    decor, world = load("data/world/layerDecor.json"), load("data/balance/world.json")
    npcs = load("data/world/layerNpcs.json")["layers"]
    shown = int(sys.argv[2]) if len(sys.argv) == 3 and sys.argv[1] == "--map" else None
    failed, total = False, 0
    for entry in load("data/world/layers.json")["layers"]:
        layer = Layer(entry, decor, world, npcs.get(str(entry["layer"]), {}))
        if shown is not None:
            if shown == layer.number:
                for r, line in enumerate(layer.grid, 1):
                    print("".join("t" if (c, r) in layer.trees else ch for c, ch in enumerate(line, 1)))
            continue
        problems, info, count = check(layer)
        total += count
        print(f"Ebene {layer.number:>2} {'FEHLER' if problems else 'OK '} {info}")
        for p in problems[:12]:
            failed = True
            print("    -", p)
    if shown is None:
        print(f"Welt: hoechstens {total} Instanzen (Grenze {WORLD_BUDGET})")
        failed = failed or total > WORLD_BUDGET
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

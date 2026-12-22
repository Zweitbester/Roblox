"""Prueft die Wald-Ebenen (T-0025): Nachbau von LevelParser.parse/checkRules, Erreichbarkeit und Instanzbudget.

Aufruf:  C:/Python315/python.exe tools/level/check_levels.py [Levelname ...]
Ohne Parameter: alle Ebenen aus data/world/layers.json. Exit-Code 1 bei Fehlern.

Geprueft wird wie in src/shared/LevelParser.luau und LayerPlan.luau:
  erlaubte Zeichen (inkl. G = Sammelstelle, T-0036: jedes G liegt in einer Zone von data/world/layerGather.json), genau ein P, hoechstens ein R und W, zusammenhaengende Gruppen (H < > O T B),
  Regeln je Ebenentyp (Tabelle in design/levels/legend.md), Typ gegen den Weltplan.
Zusaetzlich (nicht im Parser): Erreichbarkeit von P aus (Hoehenunterschied hoechstens 1 Stufe je Schritt,
Wasser watbar), jedes M und H, R, W, O, T, B, < und > muss erreichbar sein; Instanzzahl mit Zusammenfassen
(gleiches Greedy-Verfahren wie CellMerge.merge, Kantenlaenge hoechstens mergeMaxCells).
T-0037: NPC-Felder aus data/world/layerNpcs.json (Boden, erreichbar, nicht in Wand oder Boss-Arena, Abstand zu Start,
Gegnern und Ausgaengen, versperren keinen Weg; nur in Hauptstadt/Dorf; Ids gegen vendors.json und craftingMvp.json),
dev.testwelt, Themen-Tor der Boss-Ebene (T-0052, check_gate: kein Weg am geschlossenen Tor vorbei), und gleich grosse, sich ueberlappende Zonen (layerMonsters.json, layerGather.json) sind Fehler.
T-0053: Ankunftsfelder neben < und > (Nachbau von src/shared/LayerArrival.luau) halten zu jedem M und H mindestens
safe_arrival_cells() Abstand, damit niemand beim Ebenenwechsel sofort angegriffen wird.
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


NPC_MIN_START = 5  # Felder (40 Studs) bis zum Spielerstart P, damit niemand beim Erscheinen zugestellt wird
NPC_MIN_MONSTER = 5
NPC_MIN_EXIT = 3
NPC_MIN_APART = 2


def zone_area(z: dict) -> int:
    return (z["c1"] - z["c0"] + 1) * (z["r1"] - z["r0"] + 1)


def check_zone_overlaps(zones: list[dict], label: str) -> list[str]:
    """Gleich grosse Zonen duerfen sich nicht ueberlappen: SpawnService/GatherService waehlen dort die erste (B-0002)."""
    problems: list[str] = []
    for i, a in enumerate(zones):
        for j in range(i + 1, len(zones)):
            b = zones[j]
            if zone_area(a) != zone_area(b):
                continue
            if a["c0"] <= b["c1"] and b["c0"] <= a["c1"] and a["r0"] <= b["r1"] and b["r0"] <= a["r1"]:
                problems.append(
                    f"{label}: Zone {i} und {j} sind gleich gross ({zone_area(a)} Felder) und ueberlappen "
                    f"(Spalte {a['c0']}-{a['c1']}/Reihe {a['r0']}-{a['r1']} und Spalte {b['c0']}-{b['c1']}/Reihe {b['r0']}-{b['r1']})"
                )
    return problems


def check_monster_zones(by: dict[str, set[tuple[int, int]]], entry: dict | None) -> list[str]:
    """Zonen aus layerMonsters.json: keine gleich grossen Ueberlappungen, jedes M ausserhalb des Horts liegt in einer Zone."""
    if not entry:
        return []
    problems = check_zone_overlaps(entry["zones"], "layerMonsters.json zones")
    problems += check_zone_overlaps(entry.get("hort", []), "layerMonsters.json hort")
    for x, y in sorted(by.get("M", set()), key=lambda c: (c[1], c[0])):
        column, row = x + 1, y + 1
        in_zone = any(z["c0"] <= column <= z["c1"] and z["r0"] <= row <= z["r1"] for z in entry["zones"])
        in_hort = any(z["c0"] <= column <= z["c1"] and z["r0"] <= row <= z["r1"] for z in entry.get("hort", []))
        if not in_zone and not in_hort:
            problems.append(f"M in Spalte {column}, Reihe {row} liegt in keiner Zone von layerMonsters.json")
    return problems


def check_npcs(
    grid: list[str],
    by: dict[str, set[tuple[int, int]]],
    seen: set[tuple[int, int]],
    npcs: dict,
    vendor_ids: set[str],
    station_ids: set[str],
    min_start: float,
    label: str,
    min_apart: int = NPC_MIN_APART,
) -> list[str]:
    """NPC-Felder (Haendler, Werkbaenke): Bodenfeld, erreichbar, frei, Abstand, kein Weg abgeschnitten."""
    problems: list[str] = []
    entries: list[tuple[str, str, int, int]] = []
    for kind, ids in (("vendors", vendor_ids), ("stations", station_ids)):
        for e in npcs.get(kind, []):
            if e["id"] not in ids:
                problems.append(f"{label}: {kind[:-1]} {e['id']!r} ist nicht in {'vendors.json' if kind == 'vendors' else 'craftingMvp.json'}")
            entries.append((kind, e["id"], e["column"], e["row"]))
    blocked: set[tuple[int, int]] = set()
    for kind, nid, column, row in entries:
        x, y = column - 1, row - 1
        where = f"{label}: {nid} (Spalte {column}, Reihe {row})"
        if not (0 <= y < len(grid) and 0 <= x < len(grid[y])):
            problems.append(f"{where} liegt ausserhalb der Karte")
            continue
        ch = grid[y][x]
        if ch != ".":
            problems.append(f"{where} steht nicht auf einem Bodenfeld '.' (Feld {ch!r})")
            continue
        if (x, y) not in seen:
            problems.append(f"{where} ist vom Start nicht erreichbar")
        if (x, y) in blocked:
            problems.append(f"{where} teilt sich das Feld mit einem anderen NPC")
        blocked.add((x, y))
        free = sum(1 for dx, dy in NEIGHBOURS if grid[y + dy][x + dx] not in "# G")
        if free < 3:
            problems.append(f"{where} ist zugebaut (nur {free} von 4 Nachbarfeldern frei, Prompt-Reichweite 8 Studs = 1 Feld)")
        for ch2, need in (("B", 3), ("H", 2), ("M", NPC_MIN_MONSTER), ("P", min_start), ("<", NPC_MIN_EXIT), (">", NPC_MIN_EXIT), ("R", NPC_MIN_EXIT), ("W", 2), ("T", 3)):
            for ox, oy in by.get(ch2, ()):
                d = ((ox - x) ** 2 + (oy - y) ** 2) ** 0.5
                if d < need:
                    why = "in der Boss-Arena" if ch2 == "B" else f"zu nah an {ch2} (Abstand {d:.1f} Felder, mindestens {need})"
                    problems.append(f"{where} liegt {why}")
                    break
        for kind2, nid2, c2, r2 in entries:
            if (c2, r2) != (column, row) and abs(c2 - column) + abs(r2 - row) < min_apart:
                problems.append(f"{where} steht direkt neben {nid2}")
    # Kein NPC darf einen Weg abschneiden: Erreichbarkeit mit NPC-Feldern als Hindernis
    if blocked:
        def height(c: str) -> int:
            return int(c) if c.isdigit() else 0

        start = next(iter(by["P"]))
        reach = {start}
        stack = [start]
        while stack:
            x, y = stack.pop()
            for dx, dy in NEIGHBOURS:
                nx, ny = x + dx, y + dy
                if not (0 <= ny < len(grid) and 0 <= nx < len(grid[ny])):
                    continue
                c = grid[ny][nx]
                if c in "# " or (nx, ny) in reach or (nx, ny) in blocked or abs(height(c) - height(grid[y][x])) > 1:
                    continue
                reach.add((nx, ny))
                stack.append((nx, ny))
        lost = (seen - blocked) - reach
        if lost:
            problems.append(f"{label}: NPC-Felder schneiden {len(lost)} Felder ab (z. B. Spalte {min(lost)[0] + 1}, Reihe {min(lost)[1] + 1})")
    return problems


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


JUMP_HEIGHT = 7.2  # Studs, Roblox-Standardsprung (legend.md, Abschnitt "Hoehen")
AROUND = NEIGHBOURS + ((1, 1), (1, -1), (-1, 1), (-1, -1))


# Ankunft beim Ebenenwechsel (T-0053). Zeichen wie in LayerArrival.luau: PASSABLE bzw. STANDABLE.
ARRIVAL_PASSABLE = set(".PRWMH<>OB")
ARRIVAL_STANDABLE = set(".PRW")
# Puffer ueber die Wahrnehmung hinaus: 2 Felder = 16 Studs, rund 1 s Laufweg (Standard 16 Studs/s) zum Umsehen.
ARRIVAL_BUFFER_CELLS = 2


def arrival_reach_studs() -> float:
    """Groesster Abstand Feldmitte zu Feldmitte, aus dem ein Wald-Gegner eine Figur bemerkt. CombatService misst
    Abstand minus monster.bodyRadius <= aggroRange; Gruppenmitglieder stehen bis groupScatterStuds neben dem Feld."""
    def balance(name: str) -> dict:
        return json.loads((ROOT / "data" / "balance" / f"{name}.json").read_text(encoding="utf-8"))

    forest = balance("forestMonsters")
    default = forest["defaults"]["aggroRange"]
    aggro = max(m.get("aggroRange", default) for m in forest["monsters"].values())
    return aggro + balance("combat")["monster"]["bodyRadius"] + balance("encounters")["spawn"]["groupScatterStuds"]


def safe_arrival_cells(cell_size: float) -> float:
    """Mindestabstand (Luftlinie in Feldern, Waende zaehlen nicht: die Aggro prueft keine Sicht) Ankunft zu M/H."""
    return arrival_reach_studs() / cell_size + ARRIVAL_BUFFER_CELLS


def arrival_cell(grid, exit_char: str, min_cells: int) -> tuple[int, int] | None:
    """Wie LayerArrival.besideExit: Breitensuche ab den Ausgangsfeldern; erstes Ankunftsfeld ab min_cells Schritten,
    sonst das weiteste. Unter gleich weiten das naechst der Ausgangsmitte, dann Lesereihenfolge. 0-basiert (x, y)."""
    exits = [(x, y) for y, line in enumerate(grid) for x, ch in enumerate(line) if ch == exit_char]
    if not exits:
        return None
    cx = sum(x for x, _ in exits) / len(exits)
    cy = sum(y for _, y in exits) / len(exits)
    seen = set(exits)
    frontier = exits
    distance = 0
    fallback = None
    while frontier:
        distance += 1
        following: list[tuple[int, int]] = []
        for x, y in frontier:
            for dx, dy in NEIGHBOURS:
                n = (x + dx, y + dy)
                if not (0 <= n[1] < len(grid) and 0 <= n[0] < len(grid[n[1]])):
                    continue
                if n in seen or grid[n[1]][n[0]] not in ARRIVAL_PASSABLE:
                    continue
                seen.add(n)
                following.append(n)
        standable = [(x, y) for x, y in following if grid[y][x] in ARRIVAL_STANDABLE]
        if standable:
            fallback = min(standable, key=lambda c: ((c[0] - cx) ** 2 + (c[1] - cy) ** 2, c[1], c[0]))
            if distance >= min_cells:
                return fallback
        frontier = following
    return fallback


def check_arrivals(grid: list[str], by: dict[str, set[tuple[int, int]]], world: dict) -> list[str]:
    """Kein M oder H naeher als safe_arrival_cells() an einer Ankunftsstelle."""
    problems: list[str] = []
    need = safe_arrival_cells(world["cellSize"])
    for exit_char in "<>":
        if not by.get(exit_char):
            continue
        cell = arrival_cell(grid, exit_char, world["arrivalDistanceCells"])
        if cell is None:
            problems.append(f"kein Ankunftsfeld neben {exit_char}")
            continue
        enemies = by.get("M", set()) | by.get("H", set())
        near = sorted((((x - cell[0]) ** 2 + (y - cell[1]) ** 2) ** 0.5, x, y) for x, y in enemies)
        near = [n for n in near if n[0] < need]
        if near:
            d, x, y = near[0]
            problems.append(
                f"Ankunft am {exit_char} (Spalte {cell[0] + 1}, Reihe {cell[1] + 1}): {len(near)} M/H-Felder naeher als "
                f"{need:.2f} Felder (naechstes {grid[y][x]} in Spalte {x + 1}, Reihe {y + 1}, {d:.1f} Felder)"
            )
    return problems


def check_gate(grid: list[str], world: dict) -> list[str]:
    """Themen-Tor (T-0052): Der Streifen direkt hinter dem Tor (Seite abgewandt von P, Torbreite) ist Boden, bei offenem
    Tor erreichbar und bei geschlossenem nicht.

    Geschlossen wird absichtlich grosszuegig gerechnet: T ist gesperrt, sonst zaehlt jede Flaeche mit ihrer echten Hoehe,
    auch Wandkronen (wallHeight); hinauf geht alles bis JUMP_HEIGHT (zwei Stufen, so kaeme man ueber einen Block neben
    der Wand auf die Wand), hinunter beliebig tief, diagonal auch zwischen zwei Ecken. Offen wird streng gerechnet:
    gehen ueber Kanten, hoechstens eine Stufe, keine Waende."""
    cells = {(x, y): ch for y, line in enumerate(grid) for x, ch in enumerate(line) if ch != " "}
    start = next(c for c, ch in cells.items() if ch == "P")
    gate = [c for c, ch in cells.items() if ch == "T"]
    if not gate:
        return []
    x0, x1 = min(x for x, _ in gate), max(x for x, _ in gate)
    y0, y1 = min(y for _, y in gate), max(y for _, y in gate)
    dx, dy = start[0] - (x0 + x1) / 2, start[1] - (y0 + y1) / 2
    # quer zur laengeren Seite, bei Quadraten quer zur Richtung, in der P weiter weg liegt (wie KitImporter)
    if x1 - x0 > y1 - y0 or (x1 - x0 == y1 - y0 and abs(dy) >= abs(dx)):
        row = y0 - 1 if dy > 0 else y1 + 1
        strip = [(x, row) for x in range(x0, x1 + 1)]
    else:
        column = x0 - 1 if dx > 0 else x1 + 1
        strip = [(column, y) for y in range(y0, y1 + 1)]
    if any(cells.get(c) != "." for c in strip):
        return ["hinter dem Themen-Tor fehlt eine Bodenreihe in Torbreite"]

    def surface(ch: str) -> float:
        if ch == "#":
            return world["wallHeight"]
        if ch == "~":
            return -world["waterDepth"]
        return int(ch) * world["stepHeight"] if ch.isdigit() else 0

    def flood(closed: bool) -> set[tuple[int, int]]:
        seen = {start}
        stack = [start]
        while stack:
            x, y = stack.pop()
            here = surface(cells[(x, y)])
            for ox, oy in AROUND if closed else NEIGHBOURS:
                n = (x + ox, y + oy)
                ch = cells.get(n)
                if ch is None or n in seen:
                    continue
                if closed:
                    if ch == "T" or surface(ch) - here > JUMP_HEIGHT:
                        continue
                elif ch == "#" or abs(surface(ch) - here) > world["stepHeight"]:
                    continue
                seen.add(n)
                stack.append(n)
        return seen

    problems: list[str] = []
    bypass = flood(True) & set(strip)
    if bypass:
        x, y = min(bypass)
        problems.append(f"Themen-Tor umgehbar: {len(bypass)} Felder dahinter auch bei geschlossenem T erreichbar (z. B. Spalte {x + 1}, Reihe {y + 1})")
    if not set(strip) <= flood(False):
        problems.append("Feld hinter dem Themen-Tor auch bei offenem T nicht erreichbar")
    return problems


def check(
    name: str,
    kind: str,
    max_span: int,
    zones: list[dict] | None = None,
    lines: set[str] | None = None,
    monsters: dict | None = None,
    npcs: dict | None = None,
    ids: tuple[set[str], set[str]] = (set(), set()),
    dev: bool = False,
    world: dict | None = None,
) -> tuple[list[str], str]:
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
    problems += check_zone_overlaps(zones or [], "layerGather.json")
    problems += check_monster_zones(by, monsters)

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
    if npcs is not None:
        if not dev and (npcs.get("vendors") or npcs.get("stations")) and kind not in ("capital", "village"):
            problems.append(f"NPCs in einer Ebene vom Typ {kind} (nur Hauptstadt und Dorf)")
        if not dev and kind == "capital" and not (npcs.get("vendors") and len(npcs.get("stations", [])) >= 2):
            problems.append("Hauptstadt ohne Haendlerin oder ohne beide Werkbaenke in layerNpcs.json")
        problems += check_npcs(grid, by, seen, npcs, ids[0], ids[1], 2 if dev else NPC_MIN_START, "dev " + name if dev else "NPC", 1 if dev else NPC_MIN_APART)
    if world is not None:
        problems += check_arrivals(grid, by, world)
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
        if world is not None:
            problems += check_gate(grid, world)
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
    monsters = json.loads((ROOT / "data" / "world" / "layerMonsters.json").read_text(encoding="utf-8"))
    npc_data = json.loads((ROOT / "data" / "world" / "layerNpcs.json").read_text(encoding="utf-8"))
    vendor_ids = set(json.loads((ROOT / "data" / "balance" / "vendors.json").read_text(encoding="utf-8"))["vendors"])
    station_ids = set(json.loads((ROOT / "data" / "balance" / "craftingMvp.json").read_text(encoding="utf-8"))["stations"])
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
        more, info = check(
            entry["level"],
            entry["kind"],
            max_span,
            gather_zones(gather, entry["layer"]),
            lines,
            monsters["layers"].get(str(entry["layer"])),
            npc_data["layers"].get(str(entry["layer"]), {}),
            (vendor_ids, station_ids),
            world=world,
        )
        problems += more
        status = "OK " if not problems else "FEHLER"
        print(f"Ebene {entry['layer']:>2} {entry['level']:<24} {entry['kind']:<9} {status} {info}")
        for p in problems:
            failed = True
            print("    -", p)
    # Entwicklungs-Level mit NPCs (dev.<Levelname> in layerNpcs.json)
    for level, npcs in npc_data.get("dev", {}).items():
        if wanted and level not in wanted:
            continue
        more, info = check(level, "normal", max_span, None, lines, None, npcs, (vendor_ids, station_ids), dev=True)
        npc_problems = [p for p in more if p.startswith("dev ")]
        print(f"Dev   {level:<24} NPC       {'OK ' if not npc_problems else 'FEHLER'} {len(npcs.get('vendors', []))} Haendler, {len(npcs.get('stations', []))} Stationen")
        for p in npc_problems:
            failed = True
            print("    -", p)
    for number in npc_data["layers"]:
        if number not in {str(e["layer"]) for e in layers["layers"]}:
            failed = True
            print(f"    - layerNpcs.json: Ebene {number} gibt es nicht im Weltplan")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())

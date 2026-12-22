"""Wald-Kit (T-0026): Markierungen, Wegstein, Portal, Themen-Tor, Requisiten und skalierbare Randstreifen.

Aufruf:
    blender -b --factory-startup -P tools/art/blender/forest_kit.py -- [--only Waystone,TreeOak1] [--no-preview]

Bewusst NICHT geliefert: Floor, Wall, WaterBed, Water, Block1-9, BossArena. Der LevelBuilder fasst diese
Felder zu großen Rechtecken zusammen (T-0024); ein Modell je Feld würde das Instanzbudget sprengen.
Statt dessen: skalierbare Randstreifen (WallMossStrip, FloorEdgeStrip), siehe design/art/forest-kit.md.
Alle Maße in Studs (1 Blender-Einheit = 1 Stud). Feld = 8 x 8 Studs.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import BUDGET, Args, Mesher, finish_failures, run_kit_asset  # noqa: E402

CELL = 8.0
MARK = 6.0  # markerFootprint 0.75 * 8
STONE = 4.0  # waystoneFootprint 0.5 * 8


def chevron(m: Mesher, z: float, direction: int, color: str = "signalQuest", y: float = 0.0, scale: float = 1.0):
    """Flacher Pfeil (V-Form) auf dem Boden; direction +1 zeigt nach +Y (vorn), -1 nach -Y."""
    for sx in (-1, 1):
        m.box(
            (sx * 0.85 * scale, y, z),
            (2.1 * scale, 0.65 * scale, 0.12),
            color,
            rot=(0, 0, -direction * sx * 38),
        )


# ----------------------------------------------------------------------------- Markierungen
def build_ReturnPoint():
    m = Mesher(11)
    m.prism((0, 0, 0), 3.0, 0.3, "stoneLight", sides=8)
    m.prism((0, 0, 0.3), 2.5, 0.1, "signalSafe", sides=8)
    m.prism((0, 0, 0.4), 1.9, 0.08, "stone", sides=8)
    m.prism((0, 0, 0.4), 0.7, 0.8, "stoneDark", sides=6, radius_top=0.55)
    m.prism((0, 0, 1.2), 0.5, 1.0, "signalSafe", sides=4, radius_top=0.0)
    return {"ReturnPoint": m}, {"tris": BUDGET["module"], "max_xy": MARK, "max_h": 2.5}


def build_Waystone():
    m = Mesher(12)
    g = Mesher(13)
    m.box((0, 0, 0.25), (4.0, 4.0, 0.5), "stoneDark")
    m.box((0, 0, 0.75), (3.3, 3.3, 0.5), "stone", taper=(0.92, 0.92))
    m.box((0, 0, 3.0), (2.2, 2.2, 4.0), "stoneLight", taper=(0.6, 0.6))
    m.prism((0, 0, 5.0), 0.78, 0.5, "stone", sides=4, radius_top=0.0, rot=(0, 0, 45))
    # Moos am Fuß
    m.blob((1.35, 1.1, 0.55), 0.45, "moss", sub=1, scale=(1, 1, 0.6))
    m.blob((-1.25, -1.2, 0.55), 0.4, "moss", sub=1, scale=(1, 1, 0.6))
    # leuchtendes Band und Spitzenkristall (eigenes Teil für Neon in Studio)
    g.box((0, 0, 2.6), (2.0, 2.0, 0.3), "signalSafe")
    g.prism((0, 0, 5.0), 0.45, 0.95, "signalSafe", sides=4, radius_top=0.0, rot=(0, 0, 45))
    return {"Waystone": m, "Waystone_Glow": g}, {"tris": BUDGET["landmark"], "max_xy": STONE, "max_h": 6.0}


def build_MonsterSpawn():
    m = Mesher(14)
    m.prism((0, 0, 0), 2.6, 0.2, "dark", sides=8)
    m.prism((0, 0, 0.2), 1.6, 0.06, "danger", sides=8)
    for i in range(6):
        a = math.radians(i * 60 + 15)
        m.prism((2.1 * math.cos(a), 2.1 * math.sin(a), 0.2), 0.3, 1.0, "danger", sides=4, radius_top=0.0)
    return {"MonsterSpawn": m}, {"tris": BUDGET["module"], "max_xy": MARK, "max_h": 1.5}


def build_Hort():
    m = Mesher(15)
    m.blob((0, 0, 0.0), 2.8, "woodDark", sub=2, scale=(1, 1, 0.3), jitter=0.12)
    m.blob((0, 0, 0.5), 1.8, "bark", sub=1, scale=(1, 1, 0.35), jitter=0.1)
    for i in range(8):
        a = math.radians(i * 45 + 10)
        r = 2.3
        tilt = (math.degrees(math.sin(a)) * 0.0, 0, 0)
        m.prism(
            (r * math.cos(a), r * math.sin(a), 0.1),
            0.38,
            1.9 + 0.3 * (i % 2),
            "danger" if i % 2 else "woodLight",
            sides=4,
            radius_top=0.0,
            rot=(-18 * math.sin(a), 18 * math.cos(a), 0),
        )
    for i, (x, y) in enumerate([(0.4, 0.2), (-0.6, -0.3), (0.1, -0.7)]):
        m.blob((x, y, 0.95), 0.55, "cream", sub=1, scale=(0.8, 0.8, 1.1))
    return {"Hort": m}, {"tris": BUDGET["module"], "max_xy": MARK, "max_h": 3.0}


def build_ExitUp():
    m = Mesher(16)
    m.box((0, 0, 0.15), (6.0, 6.0, 0.3), "stoneLight")
    # drei Stufen, die nach vorn (+Y) ansteigen
    for i in range(3):
        m.box((0, -1.6 + i * 1.3, 0.3 + 0.15 * (i + 1)), (4.4, 1.2, 0.3 * (i + 1)), "stone" if i % 2 else "stoneDark")
    chevron(m, 1.3, +1, y=1.9, scale=0.8)
    return {"ExitUp": m}, {"tris": BUDGET["module"], "max_xy": MARK, "max_h": 2.0}


def build_ExitDown():
    m = Mesher(17)
    m.box_inset((0, 0, 0.2), (6.0, 6.0, 0.4), "stoneLight", "dark", 0.7, 0.28)
    # Stufen nach unten (eingelassen)
    m.box((0, 0.9, 0.17), (4.6, 1.2, 0.04), "stoneDark")
    chevron(m, 0.2, -1, y=-0.3)
    return {"ExitDown": m}, {"tris": BUDGET["module"], "max_xy": MARK, "max_h": 1.0}


def build_PlayerSpawn():
    m = Mesher(18)
    # Platte 8 x 8 x 1, Oberkante bei Y = 0 in Studio (Unterkante -1 wird beim Export gesetzt)
    m.box_inset((0, 0, 0.5), (8.0, 8.0, 1.0), "woodLight", "ground", 0.9, 0.1)
    m.prism((0, 0, 0.9), 2.4, 0.1, "gold", sides=8)
    m.prism((0, 0, 0.9), 1.5, 0.1, "leaf", sides=8)  # flach: gleiche Oberkante, kein Überstand
    return {"PlayerSpawn": m}, {"tris": BUDGET["module"], "max_xy": CELL, "max_h": 1.0, "bottom": -1.0}


# ----------------------------------------------------------------------------- Portal, Tor
def build_Portal():
    m = Mesher(19)
    g = Mesher(20)
    m.box((0, 0, 0.2), (6.0, 2.2, 0.4), "stoneDark")
    m.box((2.5, 0, 4.2), (1.0, 1.4, 7.6), "stoneLight", taper=(0.85, 0.85))
    m.box((-2.5, 0, 4.2), (1.0, 1.4, 7.6), "stoneLight", taper=(0.85, 0.85))
    m.box((0, 0, 8.3), (6.0, 1.4, 1.0), "stoneLight")
    m.box((0, 0, 9.0), (4.4, 1.0, 0.5), "stone")
    # Eckschrägen
    m.box((1.9, 0, 7.4), (1.4, 1.2, 0.9), "stone", rot=(0, 45, 0))
    m.box((-1.9, 0, 7.4), (1.4, 1.2, 0.9), "stone", rot=(0, -45, 0))
    # Zierstücke in Gold und Efeu
    for z in (2.0, 3.8, 5.6):
        m.box((2.5, 0.75, z), (0.5, 0.15, 0.5), "gold")
        m.box((-2.5, 0.75, z), (0.5, 0.15, 0.5), "gold")
    m.blob((0, 0.2, 9.6), 0.5, "signalSafe", sub=1, scale=(1, 0.6, 1.2))
    m.blob((2.6, 0.5, 0.7), 0.5, "moss", sub=1, scale=(1, 1, 0.6))
    g.prism((0, 0, 4.2), 2.1, 0.12, "signalSafe", sides=12, rot=(90, 0, 0), squash=(1.0, 1.6), from_center=True)
    return {"Portal": m, "Portal_Glow": g}, {"tris": BUDGET["landmark"], "max_xy": 6.2, "max_h": 10.5}


def build_ThemeGate():
    """Rahmen, zwei Flügel, Siegel. Offen blendet der Spielcode Flügel und Siegel aus (keine Animation).
    R/L aus Sicht des Tors (Vorderseite +Y): R liegt bei +X."""
    m = Mesher(21)
    g = Mesher(22)
    for sx in (-1, 1):
        m.box((sx * 3.3, 0, 6.0), (1.4, 2.4, 12.0), "woodDark", taper=(0.85, 0.9))
        m.box((sx * 3.3, 1.25, 1.2), (1.0, 0.3, 1.0), "gold")
        m.box((sx * 3.3, 1.25, 10.6), (1.0, 0.3, 1.0), "gold")
    m.box((0, 0, 11.0), (8.0, 2.2, 2.0), "wood")
    # Torflügel: Bohlen stoßen ohne Fuge aneinander, reichen in Pfosten (ab |x| 2,6) und Sturz (ab z 10)
    doors = {}
    for side, sx, seed in (("L", -1, 23), ("R", 1, 24)):
        d = Mesher(seed)
        edge = 2.75  # Außenkante, im Pfosten verdeckt
        height = 10.05
        width = edge / 3
        for i in range(3):
            d.box((sx * width * (i + 0.5), 0, height / 2), (width, 0.7, height), "woodLight" if i % 2 else "wood")
        # Schlagleiste: zeigt die Teilung in zwei Flügel ohne Spalt
        d.box((sx * 0.07, 0, height / 2), (0.14, 0.8, height), "woodDark")
        for z in (2.0, 6.8):
            d.box((sx * (0.4 + edge) / 2, 0.5, z), (edge - 0.4, 0.3, 0.45), "dark")
        # Dornenranke: liegt quer vor der Öffnung und verschwindet deshalb mit dem Flügel
        top = (-0.5, 1.2, 7.0) if sx < 0 else (0.7, 1.2, 8.0)
        mid = (sx * 2.0, 1.4, 4.0 if sx < 0 else 4.2)
        d.tube([(sx * 3.6, 1.1, 0.5), mid, top], [0.35, 0.3, 0.08], "leafDark", sides=4)
        doors[f"ThemeGate_Door{side}"] = d
    # Siegel (Boss-Violett, beidseitig) als eigenes Teil
    for sy in (-1, 1):
        g.prism((0, sy * 0.45, 5.6), 1.2, 0.2, "signalBoss", sides=8, rot=(90, 0, 0), from_center=True)
        g.prism((0, sy * 0.58, 5.6), 0.5, 0.1, "white", sides=4, rot=(90, 0, 45), from_center=True)
    limits = {
        "tris": BUDGET["landmark"],
        "max_xy": CELL,
        "max_h": 12.0,
        # zweites Vorschaubild `ThemeGate_offen.png` ohne diese Teile
        "open_hides": [*doors, "ThemeGate_Glow"],
    }
    return {"ThemeGate": m, **doors, "ThemeGate_Glow": g}, limits


# ----------------------------------------------------------------------------- Requisiten
def build_TreeOak1():
    m = Mesher(31)
    m.prism((0, 0, 0), 0.8, 4.2, "wood", sides=6, radius_top=0.5, jitter=0.04)
    for a in (20, 140, 260):
        r = math.radians(a)
        m.prism((0.55 * math.cos(r), 0.55 * math.sin(r), 0), 0.35, 0.9, "woodDark", sides=4, radius_top=0.1,
                rot=(-35 * math.sin(r), 35 * math.cos(r), 0))
    m.blob((0, 0, 6.3), 3.0, "leaf", sub=2, scale=(1, 1, 0.8), jitter=0.2)
    m.blob((1.7, 0.7, 5.3), 1.7, "leafLight", sub=1, jitter=0.2)
    m.blob((-1.6, -0.6, 5.6), 1.8, "leafDark", sub=1, jitter=0.2)
    m.blob((0.2, -1.5, 5.2), 1.5, "leaf", sub=1, jitter=0.2)
    return {"TreeOak1": m}, {"tris": BUDGET["prop"], "max_xy": CELL, "max_h": 10.0}


def build_TreeOak2():
    m = Mesher(32)
    m.prism((0, 0, 0), 0.65, 6.0, "woodDark", sides=5, radius_top=0.4, jitter=0.05)
    m.prism((0, 0, 4.0), 0.3, 2.2, "wood", sides=4, radius_top=0.1, rot=(-40, 0, 0))
    m.prism((0, 0, 4.4), 0.3, 2.0, "wood", sides=4, radius_top=0.1, rot=(35, 20, 0))
    m.blob((0, 0, 8.6), 2.3, "leafLight", sub=2, scale=(1, 1, 1.1), jitter=0.18)
    m.blob((0, -1.8, 6.6), 1.7, "leaf", sub=1, jitter=0.18)
    m.blob((1.2, 1.5, 7.0), 1.6, "leafDark", sub=1, jitter=0.18)
    m.blob((-1.5, 1.0, 6.2), 1.2, "leaf", sub=1, jitter=0.15)
    return {"TreeOak2": m}, {"tris": BUDGET["prop"], "max_xy": CELL, "max_h": 12.0}


def build_TreePine():
    m = Mesher(33)
    m.prism((0, 0, 0), 0.6, 2.0, "bark", sides=5, radius_top=0.45)
    for i, (r, h) in enumerate([(3.0, 3.4), (2.4, 3.0), (1.7, 2.8)]):
        m.prism((0, 0, 1.6 + i * 2.2), r, h, "leafDark" if i % 2 == 0 else "leaf", sides=7, radius_top=0.0,
                rot=(0, 0, i * 17), jitter=0.08)
    return {"TreePine": m}, {"tris": BUDGET["prop"], "max_xy": CELL, "max_h": 10.0}


def build_Bush1():
    m = Mesher(34)
    m.blob((0, 0, 0.9), 1.4, "leaf", sub=2, scale=(1, 1, 0.75), jitter=0.12)
    m.blob((1.1, 0.4, 0.7), 0.9, "leafLight", sub=1, jitter=0.1)
    m.blob((-0.9, -0.5, 0.7), 0.95, "leafDark", sub=1, jitter=0.1)
    return {"Bush1": m}, {"tris": BUDGET["prop_small"], "max_xy": 4.0, "max_h": 2.5}


def build_Bush2():
    m = Mesher(35)
    m.blob((0, 0, 0.8), 1.2, "leafDark", sub=1, scale=(1.2, 1, 0.8), jitter=0.1)
    m.blob((0.9, 0.2, 0.7), 0.8, "leaf", sub=1, jitter=0.1)
    m.blob((-0.8, 0.3, 0.7), 0.8, "leaf", sub=1, jitter=0.1)
    for x, y, z in [(0.6, -0.9, 1.0), (-0.2, -1.0, 0.9), (1.4, -0.3, 1.3)]:
        m.blob((x, y, z), 0.22, "rust", sub=1)
    return {"Bush2": m}, {"tris": BUDGET["prop_small"], "max_xy": 4.0, "max_h": 2.5}


def build_Rock1():
    m = Mesher(36)
    m.blob((0, 0, 0.8), 1.5, "stone", sub=2, scale=(1.1, 1.0, 0.7), jitter=0.18)
    return {"Rock1": m}, {"tris": BUDGET["prop_small"], "max_xy": 4.0, "max_h": 2.2}


def build_Rock2():
    m = Mesher(37)
    m.blob((0, 0, 1.0), 1.4, "stoneDark", sub=1, scale=(1, 1, 1.0), jitter=0.2)
    m.blob((1.5, 0.5, 0.6), 0.9, "stone", sub=1, jitter=0.15)
    m.blob((-0.4, -1.3, 0.5), 0.8, "stoneLight", sub=1, jitter=0.15)
    m.blob((0.2, 0.2, 2.0), 0.45, "moss", sub=1, scale=(1.4, 1.4, 0.5))
    return {"Rock2": m}, {"tris": BUDGET["prop_small"], "max_xy": 5.0, "max_h": 3.0}


def build_Stump():
    m = Mesher(38)
    m.prism((0, 0, 0), 1.2, 1.3, "wood", sides=8, radius_top=0.95, jitter=0.04)
    m.prism((0, 0, 1.3), 0.9, 0.06, "woodLight", sides=8)
    for a in (30, 150, 270):
        r = math.radians(a)
        m.prism((1.0 * math.cos(r), 1.0 * math.sin(r), 0), 0.3, 0.6, "woodDark", sides=4, radius_top=0.08,
                rot=(-50 * math.sin(r), 50 * math.cos(r), 0))
    m.blob((0.7, -0.4, 1.0), 0.35, "moss", sub=1, scale=(1, 1, 0.5))
    return {"Stump": m}, {"tris": BUDGET["prop_small"], "max_xy": 3.0, "max_h": 2.0}


def build_FallenLog():
    m = Mesher(39)
    m.prism((-2.6, 0, 0.8), 0.8, 5.2, "wood", sides=7, radius_top=0.65, rot=(0, 90, 0), jitter=0.04)
    m.prism((2.6, 0, 0.8), 0.45, 0.1, "woodLight", sides=7, rot=(0, 90, 0))
    m.prism((-0.6, 0.5, 1.2), 0.22, 1.3, "woodDark", sides=4, radius_top=0.05, rot=(-50, 0, 0))
    m.blob((0.5, -0.2, 1.5), 0.55, "moss", sub=1, scale=(1.6, 1, 0.4))
    return {"FallenLog": m}, {"tris": BUDGET["prop_small"], "max_xy": 6.0, "max_h": 2.5}


def build_Mushrooms():
    m = Mesher(40)
    for x, y, h, r, c in [(0, 0, 1.3, 0.9, "mushroomCap"), (1.2, 0.5, 0.8, 0.6, "gold"), (-0.9, 0.8, 0.9, 0.55, "mushroomCap")]:
        m.prism((x, y, 0), 0.22, h, "cream", sides=4)
        m.prism((x, y, h - 0.05), r, 0.5, c, sides=5, radius_top=0.2)
        m.blob((x + 0.2 * r, y, h + 0.4), 0.14, "white", sub=1)
    return {"Mushrooms": m}, {"tris": BUDGET["prop_small"], "max_xy": 4.0, "max_h": 2.0}


def build_GrassTuft():
    m = Mesher(41)
    for i in range(7):
        a = math.radians(i * 51)
        m.prism((0.35 * math.cos(a), 0.35 * math.sin(a), 0), 0.18, 1.1 + 0.3 * (i % 3), "leafLight" if i % 2 else "moss",
                sides=3, radius_top=0.0, rot=(-14 * math.sin(a), 14 * math.cos(a), 0))
    return {"GrassTuft": m}, {"tris": BUDGET["prop_small"], "max_xy": 2.0, "max_h": 2.0}


# ----------------------------------------------------------------------------- skalierbare Randstreifen
def build_WallMossStrip():
    """Länge 8 entlang X. In Studio NUR die X-Größe strecken (Länge der Wand); Y/Z bleiben."""
    m = Mesher(51)
    m.box((0, 0, 0.25), (8.0, 1.6, 0.5), "moss")
    for i in range(4):
        m.box((-3.0 + i * 2.0, 0.2 * (-1) ** i, 0.65), (1.1, 0.9, 0.3), "leafLight" if i % 2 else "leaf")
    return {"WallMossStrip": m}, {"tris": BUDGET["module"], "max_xy": 8.0, "max_h": 1.0}


def build_FloorEdgeStrip():
    """Länge 8 entlang X: Grasrand und Kiesel am Übergang Boden/Wand oder Wasser. Nur X strecken."""
    m = Mesher(52)
    m.box((0, 0, 0.15), (8.0, 0.9, 0.3), "leaf")
    for i in range(4):
        m.box((-3.0 + i * 2.0, 0.3 * (-1) ** i, 0.35), (0.7, 0.5, 0.3), "stoneLight" if i % 2 else "stone", rot=(0, 0, 20 * i))
    return {"FloorEdgeStrip": m}, {"tris": BUDGET["module"], "max_xy": 8.0, "max_h": 1.0}


ASSETS = {
    # Markierungen aus KitMapping (Bauteil-Namen verbindlich)
    "ReturnPoint": build_ReturnPoint,
    "Waystone": build_Waystone,
    "MonsterSpawn": build_MonsterSpawn,
    "Hort": build_Hort,
    "ExitUp": build_ExitUp,
    "ExitDown": build_ExitDown,
    "PlayerSpawn": build_PlayerSpawn,
    "Portal": build_Portal,
    "ThemeGate": build_ThemeGate,
    # Requisiten
    "TreeOak1": build_TreeOak1,
    "TreeOak2": build_TreeOak2,
    "TreePine": build_TreePine,
    "Bush1": build_Bush1,
    "Bush2": build_Bush2,
    "Rock1": build_Rock1,
    "Rock2": build_Rock2,
    "Stump": build_Stump,
    "FallenLog": build_FallenLog,
    "Mushrooms": build_Mushrooms,
    "GrassTuft": build_GrassTuft,
    # skalierbare Randstreifen
    "WallMossStrip": build_WallMossStrip,
    "FloorEdgeStrip": build_FloorEdgeStrip,
}


def main():
    args = Args()
    failures = []
    for name, fn in ASSETS.items():
        if not args.wants(name):
            continue
        parts, limits = fn()
        err = run_kit_asset(args, name, parts, limits)
        if err:
            failures.append(err)
    finish_failures(failures)


main()

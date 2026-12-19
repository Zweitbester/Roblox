"""Die 10 Wald-Gegner (T-0026): Mesh, Rig (6-9 Knochen) und Animationen idle/laufen/angreifen/sterben.

Aufruf:
    blender -b --factory-startup -P tools/art/blender/forest_enemies.py -- [--only Grauwolf,Sporling] [--no-preview]

Blickrichtung +Y, +X = rechts, Pivot zwischen den Füßen am Boden (Root-Knochen am Boden).
Schwebende Gegner (Nachtkauz, Gluehwisp): Mesh-Unterkante über dem Pivot, `hover` im Manifest.
Animationen: je Clip eine FBX (`<Name>_<clip>.fbx`), 30 fps. Rotationen sind Welt-Achsen der Ruhepose.
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (  # noqa: E402
    BUDGET,
    Args,
    Clip,
    Mesher,
    Rig,
    finish_failures,
    run_creature,
    track,
    wave,
)


def keys(*groups):
    out = []
    for g in groups:
        out.extend(g)
    return out


# ------------------------------------------------------------------ Vierbeiner-Grundgerüst
def quad_rig(name, body_z, fy, by, leg_x, head_pos, tail_pos, jaw_pos=None):
    r = Rig(name)
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Body", "Root", (0, 0, body_z), (0, 0.6, body_z))
    r.bone("Head", "Body", head_pos, (head_pos[0], head_pos[1] + 0.6, head_pos[2]))
    if jaw_pos:
        r.bone("Jaw", "Head", jaw_pos, (jaw_pos[0], jaw_pos[1] + 0.5, jaw_pos[2]))
    r.bone("Tail", "Body", tail_pos, (tail_pos[0], tail_pos[1] - 0.5, tail_pos[2]))
    for s, sx in (("R", 1), ("L", -1)):
        r.bone(f"Leg_F_{s}", "Body", (sx * leg_x, fy, body_z - 0.2), (sx * leg_x, fy, 0.05))
        r.bone(f"Leg_B_{s}", "Body", (sx * leg_x, by, body_z - 0.2), (sx * leg_x, by, 0.05))
    return r


def quad_clips(body_z, walk_amp=35, gallop=False, jaw=False, strike=0.9, rear=0.4, half=0.6):
    idle = keys(
        wave("Body", 60, loc=(0, 0, 0.05)),
        wave("Head", 60, rot=(5, 0, 0), phase=0.2),
        wave("Tail", 60, rot=(0, 0, 14)),
    )
    legs = []
    for leg, ph in (("Leg_F_R", 0), ("Leg_B_L", 0), ("Leg_F_L", 0.5), ("Leg_B_R", 0.5)):
        if gallop:
            ph = 0 if "_F_" in leg else 0.2
        legs += wave(leg, 24, rot=(walk_amp, 0, 0), phase=ph)
    walk = keys(
        legs,
        wave("Body", 24, cycles=2, loc=(0, 0, 0.1 if not gallop else 0.2), rot=(3 if not gallop else 7, 0, 0)),
        wave("Head", 24, cycles=2, rot=(-3, 0, 0)),
        wave("Tail", 24, rot=(0, 0, 12), phase=0.25),
    )
    atk = keys(
        track("Body", [(0, (0, 0, 0)), (6, (10, 0, 0), (0, -rear, 0.05)), (10, (-8, 0, 0), (0, strike, -0.05)), (24, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (6, (15, 0, 0)), (10, (-25, 0, 0)), (24, (0, 0, 0))]),
        track("Leg_F_R", [(0, (0, 0, 0)), (6, (-20, 0, 0)), (10, (30, 0, 0)), (24, (0, 0, 0))]),
        track("Leg_F_L", [(0, (0, 0, 0)), (6, (-20, 0, 0)), (10, (30, 0, 0)), (24, (0, 0, 0))]),
        track("Tail", [(0, (0, 0, 0)), (10, (-25, 0, 0)), (24, (0, 0, 0))]),
        track("Jaw", [(0, (0, 0, 0)), (6, (-35, 0, 0)), (10, (0, 0, 0)), (24, (0, 0, 0))]) if jaw else [],
    )
    die = keys(
        track(
            "Body",
            [(0, (0, 0, 0)), (10, (0, -25, 0), (0, 0, -0.15)), (26, (0, -90, 0), (0, 0, -(body_z - half))), (40, (0, -90, 0), (0, 0, -(body_z - half)))],
        ),
        track("Head", [(0, (0, 0, 0)), (26, (-15, 0, 15)), (40, (-15, 0, 15))]),
        track("Leg_F_R", [(0, (0, 0, 0)), (26, (-35, 0, 0)), (40, (-35, 0, 0))]),
        track("Leg_F_L", [(0, (0, 0, 0)), (26, (-20, 0, 0)), (40, (-20, 0, 0))]),
        track("Leg_B_R", [(0, (0, 0, 0)), (26, (25, 0, 0)), (40, (25, 0, 0))]),
        track("Leg_B_L", [(0, (0, 0, 0)), (26, (35, 0, 0)), (40, (35, 0, 0))]),
        track("Tail", [(0, (0, 0, 0)), (26, (0, 0, 30)), (40, (0, 0, 30))]),
    )
    return [Clip("idle", 60, idle, True), Clip("laufen", 24, walk, True), Clip("angreifen", 24, atk), Clip("sterben", 40, die)]


def quad_legs(m, fy, by, leg_x, body_z, r_foot, r_top, sides=4, front_len=None, color="furDark", paw="furLight", paw_size=(0.3, 0.45, 0.14)):
    for s in ("{s}",):
        m.prism((leg_x, fy, 0.14), r_foot, body_z - 0.35, color, bone="Leg_F_{s}", sides=sides, radius_top=r_top, mirror=True)
        m.prism((leg_x, by, 0.14), r_foot, body_z - 0.35, color, bone="Leg_B_{s}", sides=sides, radius_top=r_top * 1.15, mirror=True)
        m.box((leg_x, fy + 0.05, 0.07), paw_size, paw, bone="Leg_F_{s}", mirror=True)
        m.box((leg_x, by + 0.05, 0.07), paw_size, paw, bone="Leg_B_{s}", mirror=True)


def eyes(m, y, z, x=0.28, size=(0.16, 0.12, 0.16), color="glow", bone="Head"):
    m.box((x, y, z), size, color, bone=bone, mirror=True)


# ------------------------------------------------------------------ 1 Dornenhase
def build_Dornenhase():
    m = Mesher(101)
    bz = 1.0
    r = quad_rig("Dornenhase", bz, 0.55, -0.5, 0.38, (0, 0.95, 1.3), (0, -1.0, 1.1))
    m.blob((0, 0.0, bz), (0.7, 1.0, 0.65), "furBrown", bone="Body", sub=2)
    m.blob((0, -0.55, bz + 0.05), (0.78, 0.7, 0.7), "furBrown", bone="Body", sub=1)
    m.blob((0, 0.4, bz - 0.2), (0.5, 0.6, 0.4), "furLight", bone="Body", sub=1)
    for i in range(5):  # Dornen
        y = -0.8 + i * 0.4
        m.prism((0, y, bz + 0.55 - 0.05 * abs(i - 2)), 0.16, 0.7, "gold" if i % 2 else "woodLight", bone="Body", sides=3, radius_top=0.0)
    m.blob((0, 1.1, 1.35), 0.5, "furBrown", bone="Head", sub=1, scale=(1, 1.05, 0.95))
    m.box((0, 1.55, 1.2), (0.32, 0.35, 0.28), "furLight", bone="Head")
    m.box((0, 1.74, 1.28), (0.14, 0.1, 0.1), "pink", bone="Head")
    m.prism((0.22, 1.0, 1.65), 0.17, 1.0, "furBrown", bone="Head", sides=3, radius_top=0.05, rot=(-10, 0, 0), mirror=True)
    m.prism((0.2, 1.05, 1.62), 0.07, 0.8, "pink", bone="Head", sides=3, radius_top=0.02, rot=(-10, 0, 0), mirror=True)
    eyes(m, 1.45, 1.5, 0.26, color="black")
    m.blob((0, -1.05, bz + 0.05), 0.24, "white", bone="Tail", sub=1)
    quad_legs(m, 0.55, -0.5, 0.38, bz, 0.12, 0.2, color="furBrown")
    return m, r, quad_clips(bz, 40, gallop=True, strike=0.7), {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 2 Wurzelkriecher
def build_Wurzelkriecher():
    m = Mesher(102)
    bz = 0.9
    r = Rig("Wurzelkriecher")
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Body", "Root", (0, 0, bz), (0, 0.6, bz))
    r.bone("Bud", "Body", (0, 0.2, bz + 0.7), (0, 0.2, bz + 1.4))
    legs = []
    for i, y in enumerate((0.9, 0.0, -0.9)):
        for s, sx in (("R", 1), ("L", -1)):
            n = f"Leg_{i + 1}_{s}"
            legs.append(n)
            r.bone(n, "Body", (sx * 0.8, y, bz), (sx * 1.6, y, 0.5))
    m.blob((0, 0, bz), (1.3, 1.5, 0.8), "bark", bone="Body", sub=2, jitter=0.08)
    m.blob((0, -0.3, bz + 0.45), (1.0, 1.0, 0.5), "moss", bone="Body", sub=1, jitter=0.08)
    for i in range(5):
        a = math.radians(i * 72 + 20)
        m.prism((0.7 * math.cos(a), -0.4 + 0.7 * math.sin(a), bz + 0.5), 0.22, 0.9, "leaf", bone="Body", sides=3, radius_top=0.0)
    eyes(m, 1.4, bz + 0.15, 0.45, (0.22, 0.14, 0.2), "glow", "Body")
    m.box((0, 1.45, bz - 0.2), (0.9, 0.2, 0.2), "dark", bone="Body")
    for x in (-0.3, 0.0, 0.3):
        m.prism((x, 1.5, bz - 0.12), 0.07, 0.25, "cream", bone="Body", sides=3, radius_top=0.0, rot=(180, 0, 0))
    # Knospe
    for i in range(5):
        a = math.radians(i * 72)
        m.prism((0.3 * math.cos(a), 0.2 + 0.3 * math.sin(a), bz + 0.7), 0.25, 0.9, "rust", bone="Bud", sides=3, radius_top=0.0,
                rot=(-22 * math.sin(a), 22 * math.cos(a), 0))
    m.blob((0, 0.2, bz + 0.85), 0.3, "gold", bone="Bud", sub=1)
    for i, y in enumerate((0.9, 0.0, -0.9)):
        for s, sx in (("R", 1), ("L", -1)):
            pts = [(sx * 0.8, y, bz), (sx * 1.6, y + 0.2, bz + 0.5), (sx * 2.3, y + 0.5, 0.0)]
            m.tube(pts, [0.28, 0.22, 0.05], "woodDark" if i == 1 else "wood", bone=f"Leg_{i + 1}_{s}", sides=4)
    idle = keys(wave("Body", 60, loc=(0, 0, 0.03)), wave("Bud", 60, rot=(0, 6, 0)))
    walk = []
    for i in range(3):
        for s in ("R", "L"):
            ph = 0 if (i + (s == "R")) % 2 == 0 else 0.5
            sgn = 1 if s == "R" else -1
            walk += wave(f"Leg_{i + 1}_{s}", 20, rot=(0, 0, 22 * sgn), loc=(0, 0, 0.12), phase=ph)
    walk += wave("Body", 20, cycles=2, loc=(0, 0, 0.05))
    atk = keys(
        track("Body", [(0, (0, 0, 0)), (7, (-10, 0, 0), (0, -0.4, 0.1)), (11, (12, 0, 0), (0, 1.2, 0.15)), (22, (0, 0, 0))]),
        track("Bud", [(0, (0, 0, 0)), (7, (-35, 0, 0)), (11, (45, 0, 0)), (22, (0, 0, 0))]),
    )
    die = keys(
        track("Body", [(0, (0, 0, 0)), (20, (0, 0, 0), (0, 0, -0.45))]),
        track("Bud", [(0, (0, 0, 0)), (20, (60, 0, 0))]),
        *[
            track(n, [(0, (0, 0, 0)), (20, (0, -45 if n.endswith("R") else 45, 0), (0, 0, 0.1))])
            for n in legs
        ],
    )
    clips = [Clip("idle", 60, idle, True), Clip("laufen", 20, walk, True), Clip("angreifen", 22, atk), Clip("sterben", 28, die)]
    for c in clips:
        if c.name == "sterben":
            c.keys += track("Body", [(28, (0, 0, 0), (0, 0, -0.45))])
    return m, r, clips, {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ Humanoide Grundlage
def human_rig(name, hip_z, shoulder_z, head_z, leg_x=0.4, arm_x=0.95, extra=()):
    r = Rig(name)
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Hips", "Root", (0, 0, hip_z), (0, 0, hip_z + 0.5))
    r.bone("Torso", "Hips", (0, 0, hip_z + 0.3), (0, 0, shoulder_z))
    r.bone("Head", "Torso", (0, 0, head_z - 0.5), (0, 0, head_z + 0.6))
    r.bone("Arm_R", "Torso", (arm_x, 0, shoulder_z - 0.2), (arm_x, 0, shoulder_z - 1.6))
    r.bone("Arm_L", "Torso", (-arm_x, 0, shoulder_z - 0.2), (-arm_x, 0, shoulder_z - 1.6))
    r.bone("Leg_R", "Hips", (leg_x, 0, hip_z), (leg_x, 0, 0.1))
    r.bone("Leg_L", "Hips", (-leg_x, 0, hip_z), (-leg_x, 0, 0.1))
    for e in extra:
        r.bone(*e)
    return r


def human_clips(hip_z, atk_keys, die_lean=90, walk_amp=32, arm_amp=25, idle_arm=5, atk_frames=24):
    idle = keys(
        wave("Torso", 60, rot=(2, 0, 0), loc=(0, 0, 0.04)),
        wave("Head", 60, rot=(3, 0, 0), phase=0.2),
        wave("Arm_R", 60, rot=(0, -idle_arm, 0), phase=0.1),
        wave("Arm_L", 60, rot=(0, idle_arm, 0), phase=0.1),
    )
    walk = keys(
        wave("Leg_R", 24, rot=(walk_amp, 0, 0)),
        wave("Leg_L", 24, rot=(walk_amp, 0, 0), phase=0.5),
        wave("Arm_R", 24, rot=(arm_amp, 0, 0), phase=0.5),
        wave("Arm_L", 24, rot=(arm_amp, 0, 0)),
        wave("Hips", 24, cycles=2, loc=(0, 0, 0.1)),
        wave("Torso", 24, rot=(0, 0, 6)),
    )
    die = keys(
        track("Hips", [(0, (0, 0, 0)), (12, (-15, 0, 0), (0, 0, -0.3)), (30, (die_lean, 0, 0), (0, 0, -(hip_z - 1.1))), (44, (die_lean, 0, 0), (0, 0, -(hip_z - 1.1)))]),
        track("Head", [(0, (0, 0, 0)), (30, (-25, 0, 10)), (44, (-25, 0, 10))]),
        track("Arm_R", [(0, (0, 0, 0)), (30, (-40, -30, 0)), (44, (-40, -30, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (30, (-20, 35, 0)), (44, (-20, 35, 0))]),
        track("Leg_R", [(0, (0, 0, 0)), (30, (-20, 0, 0)), (44, (-20, 0, 0))]),
        track("Leg_L", [(0, (0, 0, 0)), (30, (-5, 0, 0)), (44, (-5, 0, 0))]),
    )
    return [Clip("idle", 60, idle, True), Clip("laufen", 24, walk, True), Clip("angreifen", atk_frames, atk_keys), Clip("sterben", 44, die)]


def limb(m, x, top, bottom, r_top, r_bot, color, bone, sides=4):
    m.prism((x, 0, bottom), r_bot, top - bottom, color, bone=bone, sides=sides, radius_top=r_top)


# ------------------------------------------------------------------ 3 Waldräuber
def build_Waldraeuber():
    m = Mesher(103)
    r = human_rig("Waldraeuber", 2.3, 4.5, 5.2)
    limb(m, 0.4, 2.3, 0.35, 0.3, 0.24, "woodDark", "Leg_R", 5)
    limb(m, -0.4, 2.3, 0.35, 0.3, 0.24, "woodDark", "Leg_L", 5)
    m.box((0.4, 0.12, 0.2), (0.55, 0.9, 0.4), "dark", bone="Leg_R")
    m.box((-0.4, 0.12, 0.2), (0.55, 0.9, 0.4), "dark", bone="Leg_L")
    m.box((0, 0, 2.4), (1.4, 0.8, 0.7), "woodDark", bone="Hips")
    m.box((0, 0, 3.6), (1.5, 0.9, 1.8), "leafDark", bone="Torso", taper=(1.15, 1.0))
    m.box((0, 0, 2.95), (1.55, 0.95, 0.2), "gold", bone="Torso")
    m.blob((0, 0.05, 5.0), 0.58, "furLight", bone="Head", sub=1)
    m.prism((0, -0.15, 5.0), 0.75, 1.0, "leaf", bone="Head", sides=5, radius_top=0.0, rot=(-25, 0, 0))
    m.box((0, 0.48, 4.9), (0.85, 0.2, 0.35), "dark", bone="Head")
    eyes(m, 0.52, 5.15, 0.2, (0.15, 0.08, 0.1), "glow", "Head")
    for s in (1, -1):
        b = "Arm_R" if s == 1 else "Arm_L"
        limb(m, s * 0.95, 4.3, 2.9, 0.22, 0.17, "leafDark", b)
        m.box((s * 0.95, 0.0, 2.8), (0.32, 0.32, 0.32), "furLight", bone=b)
    m.tube([(-1.0, 0.1, 1.9), (-1.0, 0.45, 2.9), (-1.0, 0.1, 3.9)], [0.07, 0.09, 0.07], "woodLight", bone="Arm_L", sides=3)
    m.box((-1.0, 0.12, 2.9), (0.03, 0.03, 2.0), "cream", bone="Arm_L")
    m.prism((0.3, -0.6, 3.5), 0.26, 1.3, "woodDark", bone="Torso", sides=5, rot=(15, 15, 0))
    for i in range(3):
        m.prism((0.22 + 0.1 * i, -0.62 - 0.05 * i, 4.8), 0.07, 0.5, "gold", bone="Torso", sides=3, radius_top=0.0)
    atk = keys(
        track("Arm_L", [(0, (0, 0, 0)), (6, (85, 0, 0)), (20, (85, 0, 0)), (28, (0, 0, 0))]),
        track("Arm_R", [(0, (0, 0, 0)), (6, (60, 0, 0)), (14, (80, 0, 20)), (18, (80, 0, 0)), (28, (0, 0, 0))]),
        track("Torso", [(0, (0, 0, 0)), (14, (0, 0, -12)), (18, (0, 0, 6)), (28, (0, 0, 0))]),
    )
    return m, r, human_clips(2.3, atk, atk_frames=28), {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 4 Grauwolf
def build_Grauwolf():
    m = Mesher(104)
    bz = 2.0
    r = quad_rig("Grauwolf", bz, 1.0, -1.0, 0.6, (0, 1.7, 2.6), (0, -1.8, 2.2), jaw_pos=(0, 2.35, 2.35))
    m.blob((0, 0, bz), (0.85, 1.5, 0.85), "furGrey", bone="Body", sub=2)
    m.blob((0, 0.95, bz + 0.1), (0.95, 0.8, 0.9), "furDark", bone="Body", sub=1)
    for i in range(6):
        m.prism((0, 1.1 - i * 0.45, bz + 0.78 - 0.04 * i), 0.2, 0.55, "furDark", bone="Body", sides=3, radius_top=0.0)
    m.blob((0, 1.9, 2.6), 0.62, "furGrey", bone="Head", sub=1, scale=(1, 1, 0.95))
    m.prism((0, 2.15, 2.4), 0.36, 0.95, "furLight", bone="Head", sides=4, radius_top=0.2, rot=(-90, 0, 45))
    m.box((0, 3.1, 2.45), (0.22, 0.15, 0.15), "black", bone="Head")
    m.prism((0.3, 1.75, 3.0), 0.22, 0.65, "furDark", bone="Head", sides=3, radius_top=0.0, mirror=True)
    eyes(m, 2.4, 2.8, 0.3, (0.2, 0.14, 0.14), "glow")
    m.box((0, 2.75, 2.12), (0.5, 0.9, 0.16), "furLight", bone="Jaw")
    for x in (-0.18, 0.18):
        m.prism((x, 3.0, 2.2), 0.07, 0.2, "white", bone="Jaw", sides=3, radius_top=0.0)
        m.prism((x, 3.0, 2.38), 0.07, 0.2, "white", bone="Head", sides=3, radius_top=0.0, rot=(180, 0, 0))
    m.tube([(0, -1.5, 2.2), (0, -2.0, 2.0), (0, -2.5, 1.4)], [0.28, 0.32, 0.1], "furDark", bone="Tail", sides=4)
    quad_legs(m, 1.0, -1.0, 0.6, bz, 0.18, 0.3, sides=5, color="furGrey", paw_size=(0.4, 0.6, 0.15))
    return m, r, quad_clips(bz, 38, gallop=False, jaw=True, strike=1.1, half=0.85), {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 5 Sporling
def build_Sporling():
    m = Mesher(105)
    r = Rig("Sporling")
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Body", "Root", (0, 0, 0.9), (0, 0, 1.8))
    r.bone("Cap", "Body", (0, 0, 2.0), (0, 0, 2.9))
    for s, sx in (("R", 1), ("L", -1)):
        r.bone(f"Arm_{s}", "Body", (sx * 0.75, 0, 1.7), (sx * 0.75, 0, 0.9))
        r.bone(f"Leg_{s}", "Body", (sx * 0.4, 0, 0.7), (sx * 0.4, 0, 0.05))
    m.prism((0, 0, 0.7), 0.85, 1.5, "cream", bone="Body", sides=7, radius_top=0.6, jitter=0.03)
    m.blob((0, 0.2, 1.0), (0.6, 0.45, 0.5), "furLight", bone="Body", sub=1)
    m.prism((0, 0, 2.1), 2.0, 0.55, "mushroomCap", bone="Cap", sides=9, radius_top=1.5)
    m.blob((0, 0, 2.55), (1.5, 1.5, 0.8), "mushroomCap", bone="Cap", sub=2)
    for x, y, z in [(0.7, 0.7, 3.15), (-0.8, 0.2, 3.1), (0.1, -0.9, 3.15), (-0.2, 0.9, 3.0)]:
        m.blob((x, y, z), 0.26, "white", bone="Cap", sub=1, scale=(1, 1, 0.5))
    m.prism((0, 0, 1.95), 1.7, 0.18, "furLight", bone="Cap", sides=9, radius_top=0.9)
    eyes(m, 0.62, 1.45, 0.28, (0.2, 0.1, 0.28), "black", "Body")
    m.box((0, 0.62, 1.0), (0.4, 0.1, 0.12), "dark", bone="Body")
    for s in ("{s}",):
        m.prism((0.85, 0, 0.95), 0.12, 0.85, "furLight", bone="Arm_{s}", sides=3, radius_top=0.2, mirror=True)
        m.blob((0.85, 0, 0.85), 0.2, "sporeGlow", bone="Arm_{s}", sub=1, mirror=True)
        m.prism((0.4, 0, 0.12), 0.2, 0.65, "furLight", bone="Leg_{s}", sides=4, radius_top=0.26, mirror=True)
        m.box((0.4, 0.12, 0.08), (0.45, 0.65, 0.16), "cream", bone="Leg_{s}", mirror=True)
    idle = keys(wave("Body", 60, loc=(0, 0, 0.04)), wave("Cap", 60, rot=(3, 0, 4), phase=0.15), wave("Arm_R", 60, rot=(0, -6, 0)), wave("Arm_L", 60, rot=(0, 6, 0)))
    walk = keys(
        wave("Leg_R", 22, rot=(30, 0, 0)), wave("Leg_L", 22, rot=(30, 0, 0), phase=0.5),
        wave("Body", 22, rot=(0, 6, 0)), wave("Body", 22, cycles=2, loc=(0, 0, 0.1)),
        wave("Cap", 22, cycles=2, rot=(5, 0, 0), phase=0.25),
        wave("Arm_R", 22, rot=(20, 0, 0), phase=0.5), wave("Arm_L", 22, rot=(20, 0, 0)),
    )
    atk = keys(
        track("Cap", [(0, (0, 0, 0)), (8, (-22, 0, 0)), (12, (28, 0, 0)), (26, (0, 0, 0))]),
        track("Body", [(0, (0, 0, 0)), (8, (-8, 0, 0)), (12, (14, 0, 0), (0, 0.3, -0.05)), (26, (0, 0, 0))]),
        track("Arm_R", [(0, (0, 0, 0)), (8, (-30, -30, 0)), (12, (50, 0, 0)), (26, (0, 0, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (8, (-30, 30, 0)), (12, (50, 0, 0)), (26, (0, 0, 0))]),
    )
    die = keys(
        track("Body", [(0, (0, 0, 0)), (16, (0, 0, 0), (0, 0, -0.5)), (28, (0, 0, 0), (0, 0, -0.55))]),
        track("Cap", [(0, (0, 0, 0)), (10, (-15, 0, 0)), (28, (35, 0, 20), (0, 0.4, -0.25))]),
        track("Arm_R", [(0, (0, 0, 0)), (28, (0, -50, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (28, (0, 50, 0))]),
        track("Leg_R", [(0, (0, 0, 0)), (28, (-25, 0, 0))]),
        track("Leg_L", [(0, (0, 0, 0)), (28, (10, 0, 0))]),
    )
    clips = [Clip("idle", 60, idle, True), Clip("laufen", 22, walk, True), Clip("angreifen", 26, atk), Clip("sterben", 28, die)]
    return m, r, clips, {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 6 Hornkeiler (Elite)
def build_Hornkeiler():
    m = Mesher(106)
    bz = 2.4
    r = quad_rig("Hornkeiler", bz, 1.4, -1.4, 0.95, (0, 2.5, 2.6), (0, -2.4, 2.8), jaw_pos=(0, 3.3, 2.0))
    m.blob((0, 0, bz), (1.5, 2.3, 1.35), "furDark", bone="Body", sub=2, jitter=0.06)
    m.blob((0, 1.2, bz + 0.2), (1.6, 1.2, 1.4), "furBrown", bone="Body", sub=2, jitter=0.06)
    for i in range(7):
        m.prism((0, 1.8 - i * 0.6, bz + 1.15 - 0.06 * abs(i - 2)), 0.3, 0.8, "furDark", bone="Body", sides=4, radius_top=0.0)
    for i, (x, y) in enumerate([(0.9, 0.9), (-0.9, 0.9), (0.9, -0.3), (-0.9, -0.3)]):
        m.box((x, y, bz + 0.85), (0.9, 0.9, 0.18), "cream" if i < 2 else "stoneLight", bone="Body", rot=(0, 18 if x > 0 else -18, 0))
    m.blob((0, 2.55, 2.55), 1.0, "furBrown", bone="Head", sub=2, scale=(1.1, 1.1, 1.0), jitter=0.05)
    m.box((0, 3.4, 2.25), (1.1, 1.0, 0.9), "pink", bone="Head", taper=(0.9, 0.9))
    m.box((0, 3.92, 2.3), (0.9, 0.12, 0.5), "furLight", bone="Head")
    m.prism((0.55, 3.6, 2.0), 0.24, 1.3, "cream", bone="Head", sides=4, radius_top=0.0, rot=(-30, 20, 0), mirror=True)
    m.prism((0.7, 2.5, 3.1), 0.38, 2.0, "cream", bone="Head", sides=5, radius_top=0.0, rot=(-20, 45, 0), mirror=True)
    eyes(m, 3.3, 2.85, 0.5, (0.24, 0.14, 0.2), "glow")
    m.box((0, 3.4, 1.8), (0.9, 0.9, 0.3), "furLight", bone="Jaw")
    m.tube([(0, -2.2, 2.8), (0, -2.7, 3.2), (0, -3.0, 2.6)], [0.18, 0.15, 0.06], "furDark", bone="Tail", sides=3)
    quad_legs(m, 1.4, -1.4, 0.95, bz, 0.3, 0.45, sides=5, color="furDark", paw="stoneDark", paw_size=(0.65, 0.85, 0.2))
    return m, r, quad_clips(bz, 28, gallop=False, jaw=True, strike=1.6, half=1.35), {"tris": BUDGET["elite"]}


# ------------------------------------------------------------------ 7 Baumhexe
def build_Baumhexe():
    m = Mesher(107)
    r = Rig("Baumhexe")
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Hips", "Root", (0, 0, 1.4), (0, 0, 2.2))
    r.bone("Torso", "Hips", (0, 0, 3.0), (0, 0, 4.4))
    r.bone("Head", "Torso", (0, 0, 4.6), (0, 0, 5.8))
    r.bone("Hair", "Head", (0, -0.4, 5.5), (0, -0.9, 4.6))
    r.bone("Arm_R", "Torso", (0.8, 0, 4.2), (0.8, 0, 2.8))
    r.bone("Arm_L", "Torso", (-0.8, 0, 4.2), (-0.8, 0, 2.8))
    m.prism((0, 0, 0.0), 1.55, 3.4, "danger", bone="Hips", sides=7, radius_top=0.7, jitter=0.04)
    for i in range(7):
        a = math.radians(i * 51.4)
        m.prism((1.4 * math.cos(a), 1.4 * math.sin(a), 0.55), 0.28, 0.55, "woodDark", bone="Hips", sides=3, radius_top=0.0, rot=(180, 0, 0))
    m.prism((0, 0, 3.1), 0.72, 1.4, "leafDark", bone="Torso", sides=6, radius_top=0.55)
    m.prism((0, 0, 3.1), 0.78, 0.2, "gold", bone="Torso", sides=6)
    m.blob((0, 0.05, 5.1), 0.6, "moss", bone="Head", sub=1, scale=(1, 1, 1.15))
    m.prism((0, 0.55, 5.0), 0.12, 0.8, "woodLight", bone="Head", sides=3, radius_top=0.0, rot=(-100, 0, 0))
    eyes(m, 0.5, 5.25, 0.25, (0.18, 0.1, 0.12), "glow")
    m.prism((0, 0.0, 5.6), 0.7, 0.35, "woodDark", bone="Head", sides=6, radius_top=0.5)
    for i, a in enumerate((-60, -25, 15, 55)):  # Astkrone
        pts = [(0, 0, 5.8), (math.sin(math.radians(a)) * 0.7, 0, 6.4), (math.sin(math.radians(a)) * 1.4, 0, 7.0)]
        m.tube(pts, [0.12, 0.09, 0.03], "woodLight", bone="Head", sides=3)
        m.blob(pts[-1], 0.25, "leafLight" if i % 2 else "rust", bone="Head", sub=1)
    m.tube([(0, -0.4, 5.5), (0, -0.7, 4.8), (0, -0.8, 3.9)], [0.35, 0.3, 0.1], "leafDark", bone="Hair", sides=4)
    m.tube([(0.3, -0.4, 5.4), (0.4, -0.6, 4.9), (0.45, -0.7, 4.3)], [0.2, 0.15, 0.04], "moss", bone="Hair", sides=3)
    for s, sx in (("R", 1), ("L", -1)):
        m.tube([(sx * 0.8, 0, 4.2), (sx * 1.0, 0.15, 3.5), (sx * 1.0, 0.4, 2.8)], [0.2, 0.15, 0.1], "moss", bone=f"Arm_{s}", sides=4)
        m.blob((sx * 1.0, 0.45, 2.7), 0.2, "moss", bone=f"Arm_{s}", sub=1)
    m.tube([(1.0, 0.45, 0.0), (1.0, 0.45, 3.0), (1.0, 0.45, 5.6)], [0.14, 0.12, 0.1], "wood", bone="Arm_R", sides=4)
    m.blob((1.0, 0.45, 5.9), 0.38, "glow", bone="Arm_R", sub=1)
    for a in (0, 120, 240):
        m.prism((1.0 + 0.3 * math.cos(math.radians(a)), 0.45 + 0.3 * math.sin(math.radians(a)), 5.4), 0.08, 0.7, "woodDark", bone="Arm_R", sides=3, radius_top=0.0, rot=(0, 0, 0))
    idle = keys(wave("Hips", 60, rot=(0, 3, 0), loc=(0, 0, 0.05)), wave("Torso", 60, rot=(2, 0, 0)), wave("Hair", 60, rot=(8, 0, 0), phase=0.3), wave("Head", 60, rot=(0, 0, 4), phase=0.2))
    walk = keys(
        wave("Hips", 28, rot=(0, 4, 0)), wave("Hips", 28, cycles=2, loc=(0, 0, 0.12)),
        wave("Torso", 28, rot=(0, 0, 5)), wave("Hair", 28, cycles=2, rot=(10, 0, 0), phase=0.2),
        wave("Arm_R", 28, rot=(12, 0, 0), phase=0.5), wave("Arm_L", 28, rot=(12, 0, 0)),
    )
    atk = keys(
        track("Arm_R", [(0, (0, 0, 0)), (10, (150, 0, 0)), (14, (150, 0, 0)), (18, (55, 0, 0)), (30, (0, 0, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (10, (120, 0, 0)), (18, (80, 0, 0)), (30, (0, 0, 0))]),
        track("Torso", [(0, (0, 0, 0)), (10, (-12, 0, 0)), (18, (14, 0, 0)), (30, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (10, (-15, 0, 0)), (18, (10, 0, 0)), (30, (0, 0, 0))]),
    )
    die = keys(
        track("Hips", [(0, (0, 0, 0)), (14, (-12, 0, 0), (0, 0, -0.2)), (34, (80, 0, 0), (0, 0, -1.0)), (46, (80, 0, 0), (0, 0, -1.0))]),
        track("Head", [(0, (0, 0, 0)), (34, (-20, 0, 10))]),
        track("Arm_R", [(0, (0, 0, 0)), (34, (-30, -40, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (34, (-30, 40, 0))]),
        track("Hair", [(0, (0, 0, 0)), (34, (30, 0, 0))]),
    )
    clips = [Clip("idle", 60, idle, True), Clip("laufen", 28, walk, True), Clip("angreifen", 30, atk), Clip("sterben", 46, die)]
    return m, r, clips, {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 8 Nachtkauz (schwebt)
def build_Nachtkauz():
    m = Mesher(108)
    r = Rig("Nachtkauz")
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Body", "Root", (0, 0, 3.0), (0, 0.6, 3.0))
    r.bone("Head", "Body", (0, 0.2, 3.8), (0, 0.8, 3.8))
    r.bone("Tail", "Body", (0, -0.7, 2.7), (0, -1.5, 2.5))
    r.bone("Wing_R", "Body", (0.7, 0, 3.4), (1.6, 0, 3.4))
    r.bone("Wing_L", "Body", (-0.7, 0, 3.4), (-1.6, 0, 3.4))
    m.blob((0, 0, 3.0), (0.95, 0.85, 1.2), "furBrown", bone="Body", sub=2, rot=(-10, 0, 0))
    m.blob((0, 0.35, 2.85), (0.65, 0.5, 0.9), "furLight", bone="Body", sub=1)
    m.blob((0, 0.3, 3.95), (0.85, 0.75, 0.75), "furBrown", bone="Head", sub=1)
    m.blob((0.35, 0.8, 3.95), (0.45, 0.2, 0.45), "cream", bone="Head", sub=1, mirror=True)
    eyes(m, 1.0, 3.95, 0.35, (0.32, 0.14, 0.32), "glow")
    m.box((0.35, 1.1, 3.95), (0.14, 0.05, 0.14), "black", bone="Head", mirror=True)
    m.prism((0, 1.05, 3.75), 0.16, 0.45, "gold", bone="Head", sides=4, radius_top=0.0, rot=(-110, 0, 0))
    m.prism((0.5, 0.25, 4.5), 0.2, 0.7, "furDark", bone="Head", sides=3, radius_top=0.0, rot=(0, 15, 0), mirror=True)
    for s, sx in (("R", 1), ("L", -1)):
        b = f"Wing_{s}"
        m.box((sx * 1.9, 0.0, 3.35), (2.4, 0.18, 1.3), "furBrown", bone=b, taper=(1.0, 1.0))
        m.box((sx * 3.2, 0.0, 3.1), (1.3, 0.14, 0.9), "furDark", bone=b)
        for i in range(3):
            m.prism((sx * (1.6 + i * 0.9), 0.0, 2.7), 0.22, 0.8 - 0.1 * i, "furLight", bone=b, sides=3, radius_top=0.05, rot=(0, 0, 0))
    m.box((0, -1.2, 2.55), (0.9, 0.9, 0.12), "furDark", bone="Tail", rot=(-10, 0, 0))
    for sx in (-0.35, 0.35):
        m.prism((sx, 0.2, 1.95), 0.1, 0.5, "gold", bone="Body", sides=3, radius_top=0.14)
        m.box((sx, 0.35, 1.9), (0.3, 0.4, 0.08), "gold", bone="Body")
    flap = keys(
        wave("Wing_R", 20, rot=(0, 35, 0)),
        wave("Wing_L", 20, rot=(0, -35, 0)),
        wave("Body", 20, loc=(0, 0, 0.3), phase=0.25),
    )
    idle = keys(
        wave("Wing_R", 40, rot=(0, 18, 0)), wave("Wing_L", 40, rot=(0, -18, 0)),
        wave("Body", 40, loc=(0, 0, 0.25), phase=0.25), wave("Head", 40, rot=(0, 0, 10), phase=0.1),
    )
    walk = keys(
        wave("Wing_R", 16, rot=(0, 40, 0)), wave("Wing_L", 16, rot=(0, -40, 0)),
        wave("Body", 16, loc=(0, 0, 0.2), rot=(-8, 0, 0), phase=0.25), wave("Tail", 16, rot=(10, 0, 0)),
    )
    atk = keys(
        track("Wing_R", [(0, (0, 0, 0)), (6, (0, -45, 0)), (10, (0, 25, 0)), (22, (0, 0, 0))]),
        track("Wing_L", [(0, (0, 0, 0)), (6, (0, 45, 0)), (10, (0, -25, 0)), (22, (0, 0, 0))]),
        track("Body", [(0, (0, 0, 0)), (6, (20, 0, 0), (0, -0.3, 0.5)), (11, (-65, 0, 0), (0, 1.6, -1.2)), (22, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (11, (30, 0, 0)), (22, (0, 0, 0))]),
    )
    die = keys(
        track("Body", [(0, (0, 0, 0)), (14, (-50, 0, 25), (0, 0.4, -1.0)), (28, (-90, 0, 40), (0, 1.0, -2.05)), (36, (-90, 0, 40), (0, 1.0, -2.05))]),
        track("Wing_R", [(0, (0, 0, 0)), (14, (0, 50, 0)), (28, (0, 80, 0))]),
        track("Wing_L", [(0, (0, 0, 0)), (14, (0, -30, 0)), (28, (0, -70, 0))]),
        track("Head", [(0, (0, 0, 0)), (28, (20, 0, 0))]),
    )
    clips = [Clip("idle", 40, idle, True), Clip("laufen", 16, walk, True), Clip("angreifen", 22, atk), Clip("sterben", 36, die)]
    return m, r, clips, {"tris": BUDGET["enemy"], "hover": True}


# ------------------------------------------------------------------ 9 Rindenwächter
def build_Rindenwaechter():
    m = Mesher(109)
    r = human_rig("Rindenwaechter", 2.9, 6.0, 7.0, leg_x=0.95, arm_x=2.2)
    for s, sx in (("R", 1), ("L", -1)):
        m.box((sx * 0.95, 0, 1.55), (1.3, 1.3, 2.6), "bark", bone=f"Leg_{s}", taper=(0.85, 0.85), jitter=0.05)
        m.box((sx * 0.95, 0.2, 0.2), (1.6, 2.0, 0.4), "woodDark", bone=f"Leg_{s}")
        m.prism((sx * 2.2, 0, 3.3), 0.65, 2.6, "bark", bone=f"Arm_{s}", sides=5, radius_top=0.8, jitter=0.04)
        m.box((sx * 2.2, 0.0, 3.1), (1.2, 1.2, 1.1), "woodDark", bone=f"Arm_{s}", jitter=0.05)
        m.blob((sx * 2.2, 0, 6.0), 0.95, "moss", bone=f"Arm_{s}", sub=1, scale=(1.1, 1, 0.7))
    m.box((0, 0, 3.0), (2.8, 1.7, 0.8), "woodDark", bone="Hips")
    m.box((0, 0, 4.6), (3.3, 2.2, 3.0), "bark", bone="Torso", taper=(1.2, 1.0), jitter=0.06)
    m.box((0, 1.1, 4.9), (2.0, 0.3, 1.6), "woodLight", bone="Torso", rot=(0, 0, 0))
    m.box((0, 1.12, 4.9), (0.9, 0.2, 0.9), "gold", bone="Torso", rot=(0, 45, 0))
    m.blob((0, -0.3, 6.3), (1.6, 1.0, 0.5), "moss", bone="Torso", sub=1)
    m.box((0, 0.1, 6.8), (1.6, 1.4, 1.3), "wood", bone="Head", taper=(0.9, 0.9), jitter=0.04)
    m.box((0, 0.85, 6.65), (1.0, 0.2, 0.3), "dark", bone="Head")
    eyes(m, 0.78, 7.05, 0.38, (0.3, 0.1, 0.24), "glow")
    for x, h in ((-0.5, 1.0), (0.0, 1.4), (0.5, 1.0)):
        m.tube([(x, 0, 7.4), (x * 1.3, 0, 7.4 + h * 0.6), (x * 1.6, 0, 7.4 + h)], [0.14, 0.1, 0.03], "woodLight", bone="Head", sides=3)
    m.blob((0.8, 0, 8.4), 0.4, "leafLight", bone="Head", sub=1)
    m.blob((-0.8, 0, 8.3), 0.4, "leaf", bone="Head", sub=1)
    # Rindenschild am linken Arm
    m.box((-3.0, 0.4, 3.2), (0.5, 2.0, 2.8), "woodLight", bone="Arm_L", taper=(0.9, 0.9))
    m.box((-3.3, 0.4, 3.2), (0.25, 1.2, 1.8), "gold", bone="Arm_L")
    atk = keys(
        track("Arm_R", [(0, (0, 0, 0)), (12, (150, 0, 0)), (16, (150, 0, 0)), (20, (45, 0, 0)), (34, (0, 0, 0))]),
        track("Torso", [(0, (0, 0, 0)), (12, (-14, 0, 0)), (20, (18, 0, 0), (0, 0.3, 0)), (34, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (12, (-10, 0, 0)), (20, (14, 0, 0)), (34, (0, 0, 0))]),
        track("Arm_L", [(0, (0, 0, 0)), (12, (40, 0, 0)), (34, (0, 0, 0))]),
    )
    return m, r, human_clips(2.9, atk, die_lean=85, walk_amp=25, arm_amp=18, idle_arm=3, atk_frames=34), {"tris": BUDGET["enemy"]}


# ------------------------------------------------------------------ 10 Glühwisp (schwebt)
def build_Gluehwisp():
    m = Mesher(110)
    r = Rig("Gluehwisp")
    r.bone("Root", None, (0, 0, 0.05), (0, 0, 0.4))
    r.bone("Core", "Root", (0, 0, 3.0), (0, 0.6, 3.0))
    r.bone("Ring", "Core", (0, 0, 3.0), (0, 0, 3.5))
    r.bone("Tail1", "Core", (0, -0.5, 2.6), (0, -1.4, 2.0))
    r.bone("Tail2", "Tail1", (0, -1.4, 2.0), (0, -2.1, 1.5))
    m.blob((0, 0, 3.0), 0.8, "glow", bone="Core", sub=2)
    m.blob((0, 0, 3.0), 0.55, "white", bone="Core", sub=1)
    m.box((0.28, 0.62, 3.1), (0.16, 0.1, 0.3), "dark", bone="Core", mirror=True)
    for i in range(6):
        a = math.radians(i * 60)
        m.box((1.35 * math.cos(a), 1.35 * math.sin(a), 3.0), (0.3, 0.3, 0.3), "gold", bone="Ring", rot=(0, 0, i * 60 + 45))
    for i in range(3):
        a = math.radians(i * 120 + 30)
        m.prism((0.4 * math.cos(a), 0.4 * math.sin(a), 3.5), 0.22, 0.8, "glowSoft", bone="Core", sides=3, radius_top=0.0)
    m.prism((0, -0.8, 2.6), 0.5, 1.5, "glowSoft", bone="Tail1", sides=5, radius_top=0.1, rot=(-60, 0, 0))
    m.prism((0, -1.5, 2.1), 0.3, 1.2, "gold", bone="Tail2", sides=5, radius_top=0.0, rot=(-60, 0, 0))
    idle = keys(wave("Core", 40, loc=(0, 0, 0.3)), wave("Tail1", 40, rot=(0, 0, 14), phase=0.2), wave("Tail2", 40, rot=(0, 0, 18), phase=0.35),
                track("Ring", [(0, (0, 0, 0)), (10, (0, 0, 90)), (20, (0, 0, 180)), (30, (0, 0, 270)), (40, (0, 0, 360))]))
    walk = keys(wave("Core", 20, loc=(0, 0, 0.2), rot=(-14, 0, 0), phase=0.25), wave("Tail1", 20, rot=(14, 0, 8)), wave("Tail2", 20, rot=(10, 0, 12), phase=0.2),
                track("Ring", [(0, (0, 0, 0)), (5, (0, 0, 90)), (10, (0, 0, 180)), (15, (0, 0, 270)), (20, (0, 0, 360))]))
    atk = keys(
        track("Core", [(0, (0, 0, 0)), (8, (20, 0, 0), (0, -0.5, 0.2)), (12, (-10, 0, 0), (0, 0.6, 0)), (22, (0, 0, 0))]),
        track("Ring", [(0, (0, 0, 0)), (8, (0, 0, 360)), (22, (0, 0, 720))]),
        track("Tail1", [(0, (0, 0, 0)), (8, (-25, 0, 0)), (12, (25, 0, 0)), (22, (0, 0, 0))]),
    )
    die = keys(
        track("Core", [(0, (0, 0, 0)), (10, (0, 0, 0), (0, 0, 0.3)), (26, (0, 0, 0), (0, 0, -2.4)), (32, (0, 0, 0), (0, 0, -2.4))]),
        track("Ring", [(0, (0, 0, 0)), (26, (0, 0, 540))]),
        track("Tail1", [(0, (0, 0, 0)), (26, (-40, 0, 0))]),
        track("Tail2", [(0, (0, 0, 0)), (26, (-50, 0, 0))]),
    )
    clips = [Clip("idle", 40, idle, True), Clip("laufen", 20, walk, True), Clip("angreifen", 22, atk), Clip("sterben", 32, die)]
    return m, r, clips, {"tris": BUDGET["enemy"], "hover": True}


ENEMIES = {
    "dornenhase": ("Dornenhase", build_Dornenhase),
    "wurzelkriecher": ("Wurzelkriecher", build_Wurzelkriecher),
    "waldraeuber": ("Waldraeuber", build_Waldraeuber),
    "grauwolf": ("Grauwolf", build_Grauwolf),
    "sporling": ("Sporling", build_Sporling),
    "hornkeiler": ("Hornkeiler", build_Hornkeiler),
    "baumhexe": ("Baumhexe", build_Baumhexe),
    "nachtkauz": ("Nachtkauz", build_Nachtkauz),
    "rindenwaechter": ("Rindenwaechter", build_Rindenwaechter),
    "gluehwisp": ("Gluehwisp", build_Gluehwisp),
}


def main():
    args = Args()
    failures = []
    for folder, (name, fn) in ENEMIES.items():
        if not (args.wants(name) or args.wants(folder)):
            continue
        mesher, rig, clips, limits = fn()
        err = run_creature(args, folder, name, mesher, rig, clips, limits)
        if err:
            failures.append(err)
    finish_failures(failures)



main()

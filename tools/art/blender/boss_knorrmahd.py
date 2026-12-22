"""Boss Urahn Knorrmahd (T-0026): ein uralter, wandelnder Baum. Mesh, Rig (16 Knochen) und
Animationen idle/laufen/angreifen/sterben/phasenwechsel (Brüllen, genau 3 s = 90 Bilder = Unverwundbarkeit).

Aufruf:
    blender -b --factory-startup -P tools/art/blender/boss_knorrmahd.py -- [--no-preview]

Maße: rund 28 Studs hoch, Spannweite der Arme rund 18 Studs (Arena-Mindestradius 40, Wurzelhieb-Reichweite 10).
Blickrichtung +Y, +X = rechts, Pivot zwischen den Füßen am Boden.
Eigene Gestaltung: knorriger Waldriese mit Moosbart, Astkrone und Wurzelarmen; Augen leuchten (Neon in Studio).
"""

import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import (  # noqa: E402
    BUDGET,
    MAX_BONES_BOSS,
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


def build():
    m = Mesher(200)
    r = Rig("Knorrmahd")
    r.bone("Root", None, (0, 0, 0.1), (0, 0, 1.0))
    r.bone("Hips", "Root", (0, 0, 9.0), (0, 0, 10.0))
    r.bone("Chest", "Hips", (0, 0, 10.0), (0, 0, 17.0))
    r.bone("Head", "Chest", (0, 1.0, 17.0), (0, 1.0, 21.0))
    r.bone("Crown", "Head", (0, 0, 21.0), (0, 0, 24.0))
    r.bone("Beard", "Head", (0, 3.2, 17.5), (0, 3.4, 13.5))
    for s, sx in (("R", 1), ("L", -1)):
        r.bone(f"ArmUp_{s}", "Chest", (sx * 5.0, 0, 15.2), (sx * 7.4, 1.2, 11.6))
        r.bone(f"ArmLow_{s}", f"ArmUp_{s}", (sx * 7.4, 1.2, 11.6), (sx * 7.9, 3.4, 6.6))
        r.bone(f"LegUp_{s}", "Hips", (sx * 2.8, 0, 8.4), (sx * 3.3, 0.5, 4.2))
        r.bone(f"LegLow_{s}", f"LegUp_{s}", (sx * 3.3, 0.5, 4.2), (sx * 3.5, 1.2, 0.4))
    r.bone("Tendril_R", "Chest", (3.2, -3.0, 13.0), (4.5, -4.5, 9.0))
    r.bone("Tendril_L", "Chest", (-3.2, -3.0, 13.0), (-4.5, -4.5, 9.0))
    assert len(r.bones) <= MAX_BONES_BOSS

    # ---------------- Becken und Rumpf
    m.blob((0, 0, 9.2), (4.4, 3.6, 2.6), "woodDark", bone="Hips", sub=2, jitter=0.2)
    m.prism((0, 0, 9.5), 4.0, 8.5, "bark", bone="Chest", sides=9, radius_top=3.5, jitter=0.25)
    m.prism((0, 0, 16.5), 3.6, 1.2, "woodDark", bone="Chest", sides=9, radius_top=3.0, jitter=0.15)
    for i, (a, z, h) in enumerate([(20, 11.0, 4.2), (110, 12.5, 3.6), (200, 10.5, 4.5), (290, 13.0, 3.4), (340, 14.5, 3.0)]):
        ar = math.radians(a)
        m.box((3.6 * math.cos(ar), 3.6 * math.sin(ar), z), (1.3, 0.9, h), "woodLight" if i % 2 else "woodDark", bone="Chest", rot=(0, 0, a - 90), jitter=0.12)
    m.blob((2.0, -2.4, 15.9), (2.2, 1.5, 0.8), "moss", bone="Chest", sub=2, jitter=0.15)
    m.blob((-2.4, 1.6, 16.3), (1.8, 1.8, 0.7), "leafDark", bone="Chest", sub=1, jitter=0.15)
    m.blob((-3.4, 2.2, 11.5), (1.0, 1.0, 1.5), "moss", bone="Chest", sub=1, jitter=0.12)
    m.blob((3.2, 2.6, 12.5), (1.2, 1.0, 1.6), "moss", bone="Chest", sub=1, jitter=0.12)
    # Rückenranken
    for s, sx in (("R", 1), ("L", -1)):
        pts = [(sx * 3.0, -2.6, 13.4), (sx * 4.0, -3.8, 11.0), (sx * 4.6, -4.4, 8.4)]
        m.tube(pts, [0.9, 0.7, 0.2], "wood", bone=f"Tendril_{s}", sides=5, jitter=0.05)
        m.blob(pts[-1], 0.5, "leaf", bone=f"Tendril_{s}", sub=1)
    # Rückenknoten
    m.blob((0, -3.6, 14.0), (1.8, 1.0, 1.8), "woodLight", bone="Chest", sub=2, jitter=0.15)

    # ---------------- Kopf (Gesicht an der Stirnseite)
    m.box((0, 1.4, 19.0), (5.4, 4.4, 5.0), "bark", bone="Head", taper=(0.88, 0.88), jitter=0.12)
    m.box((0, 3.4, 20.5), (5.0, 0.8, 1.0), "woodDark", bone="Head", rot=(-10, 0, 0))  # Brauenwulst
    for s, sx in (("R", 1), ("L", -1)):
        m.box((sx * 1.6, 3.8, 19.4), (1.3, 0.7, 0.8), "glow", bone="Head", rot=(0, 0, -sx * 12))
        m.box((sx * 1.6, 4.0, 19.4), (0.4, 0.3, 0.4), "black", bone="Head")
        m.box((sx * 2.0, 3.6, 20.6), (2.0, 0.6, 0.6), "woodDark", bone="Head", rot=(0, 0, -sx * 22))
    m.prism((0, 3.4, 18.3), 0.8, 2.0, "woodLight", bone="Head", sides=4, radius_top=0.2, rot=(-80, 0, 45))  # Nase
    m.box((0, 3.6, 16.8), (3.4, 0.9, 0.9), "dark", bone="Head")  # Mund
    for x in (-1.2, -0.4, 0.4, 1.2):
        m.prism((x, 4.0, 17.2), 0.22, 0.7, "cream", bone="Head", sides=3, radius_top=0.0, rot=(180, 0, 0))
    m.blob((2.9, 2.2, 19.2), 0.9, "woodLight", bone="Head", sub=1, jitter=0.1)  # Ohrknoten
    m.blob((-2.9, 2.2, 19.0), 0.9, "woodLight", bone="Head", sub=1, jitter=0.1)

    # ---------------- Krone: Geweih aus Ästen mit Laub
    for i, a in enumerate((-70, -38, -10, 14, 40, 68)):
        ar = math.radians(a)
        base = (math.sin(ar) * 1.6, 0.6, 21.3)
        mid = (math.sin(ar) * 3.0, 0.2, 23.0 + 0.4 * (i % 2))
        tip = (math.sin(ar) * 4.3, -0.4, 25.0 + 0.6 * (i % 3))
        m.tube([base, mid, tip], [0.55, 0.4, 0.1], "wood", bone="Crown", sides=5, jitter=0.04)
        m.blob(tip, 0.9, ("leafLight", "leaf", "leafDark")[i % 3], bone="Crown", sub=2 if i % 2 == 0 else 1, jitter=0.15)
        m.blob(mid, 0.8, "leaf", bone="Crown", sub=1, jitter=0.12)
    m.blob((0, 0.2, 22.8), (2.6, 2.2, 1.4), "leaf", bone="Crown", sub=2, jitter=0.2)
    m.blob((-1.0, 0.4, 24.2), (1.8, 1.6, 1.2), "leafLight", bone="Crown", sub=2, jitter=0.2)
    m.blob((1.2, -0.4, 24.0), (1.6, 1.5, 1.1), "leafDark", bone="Crown", sub=2, jitter=0.2)
    for i in range(4):  # Beeren in Akzentfarbe
        a = math.radians(i * 90 + 30)
        m.blob((1.7 * math.cos(a), 1.3 * math.sin(a) + 0.3, 23.6), 0.28, "rust", bone="Crown", sub=1)

    # ---------------- Moosbart
    for i, x in enumerate((-1.8, -0.6, 0.6, 1.8)):
        L = 4.5 - 0.7 * (i % 2)
        m.tube([(x, 3.9, 16.6), (x * 1.1, 4.3, 16.6 - L * 0.5), (x * 1.2, 4.1, 16.6 - L)], [0.5, 0.4, 0.08], "moss" if i % 2 else "leafLight", bone="Beard", sides=4, jitter=0.04)

    # ---------------- Arme (Wurzelarme mit Pranken)
    for s, sx in (("R", 1), ("L", -1)):
        m.blob((sx * 5.0, 0, 15.4), (2.2, 2.0, 1.8), "woodDark", bone=f"ArmUp_{s}", sub=2, jitter=0.15)
        m.blob((sx * 5.2, 0.4, 16.3), (1.7, 1.5, 0.8), "moss", bone=f"ArmUp_{s}", sub=1, jitter=0.12)
        m.tube([(sx * 5.0, 0, 15.2), (sx * 6.4, 0.6, 13.6), (sx * 7.4, 1.2, 11.6)], [1.6, 1.4, 1.2], "bark", bone=f"ArmUp_{s}", sides=6, jitter=0.1)
        m.blob((sx * 7.4, 1.2, 11.6), 1.5, "woodLight", bone=f"ArmUp_{s}", sub=1, jitter=0.12)  # Ellbogenknoten
        m.tube([(sx * 7.4, 1.2, 11.6), (sx * 7.7, 2.4, 9.0), (sx * 7.9, 3.4, 6.8)], [1.3, 1.5, 1.6], "wood", bone=f"ArmLow_{s}", sides=6, jitter=0.1)
        m.blob((sx * 7.9, 3.4, 6.0), (2.0, 1.8, 1.7), "woodDark", bone=f"ArmLow_{s}", sub=2, jitter=0.15)
        for k, dx in enumerate((-1.1, -0.4, 0.4, 1.1)):
            m.tube([(sx * 7.9 + dx, 3.6, 5.4), (sx * 7.9 + dx * 1.4, 4.6, 4.2), (sx * 7.9 + dx * 1.6, 5.7, 3.4)], [0.55, 0.4, 0.06], "woodLight", bone=f"ArmLow_{s}", sides=4, jitter=0.03)

    # ---------------- Beine (Wurzelstämme mit Zehen)
    for s, sx in (("R", 1), ("L", -1)):
        m.tube([(sx * 2.8, 0, 8.6), (sx * 3.1, 0.3, 6.4), (sx * 3.3, 0.5, 4.2)], [2.0, 1.8, 1.6], "bark", bone=f"LegUp_{s}", sides=6, jitter=0.1)
        m.blob((sx * 3.3, 0.6, 4.2), 1.9, "woodDark", bone=f"LegUp_{s}", sub=1, jitter=0.15)
        m.tube([(sx * 3.3, 0.5, 4.2), (sx * 3.4, 0.9, 2.2), (sx * 3.5, 1.2, 1.0)], [1.5, 1.6, 1.9], "wood", bone=f"LegLow_{s}", sides=6, jitter=0.1)
        m.box((sx * 3.5, 1.8, 0.5), (4.0, 4.6, 1.0), "woodDark", bone=f"LegLow_{s}", taper=(0.9, 0.9))  # Sohle ohne Jitter (Pivot)
        for k, dx in enumerate((-1.3, 0.0, 1.3)):
            m.prism((sx * 3.5 + dx, 3.6, 0.7), 0.65, 1.8, "woodLight", bone=f"LegLow_{s}", sides=4, radius_top=0.0, rot=(-80, 0, 45))
        m.blob((sx * 3.8, -0.2, 0.9), (1.4, 1.2, 0.8), "moss", bone=f"LegLow_{s}", sub=1, jitter=0.1)

    # ================= Animationen (30 fps)
    idle = keys(
        wave("Hips", 90, loc=(0, 0, 0.12)),
        wave("Chest", 90, rot=(2.0, 0, 1.5), phase=0.1),
        wave("Head", 90, rot=(-2.5, 0, 3.0), phase=0.3),
        wave("Crown", 90, rot=(2.5, 0, 2.5), phase=0.5),
        wave("Beard", 90, rot=(5.0, 0, 0), phase=0.4),
        wave("ArmUp_R", 90, rot=(0, -2.5, 0), phase=0.2), wave("ArmUp_L", 90, rot=(0, 2.5, 0), phase=0.2),
        wave("ArmLow_R", 90, rot=(3.0, 0, 0), phase=0.35), wave("ArmLow_L", 90, rot=(3.0, 0, 0), phase=0.35),
        wave("Tendril_R", 90, rot=(0, 5, 0), phase=0.6), wave("Tendril_L", 90, rot=(0, -5, 0), phase=0.6),
    )
    walk = keys(
        wave("LegUp_R", 36, rot=(26, 0, 0)), wave("LegUp_L", 36, rot=(26, 0, 0), phase=0.5),
        wave("LegLow_R", 36, rot=(-18, 0, 0), phase=0.25), wave("LegLow_L", 36, rot=(-18, 0, 0), phase=0.75),
        wave("Hips", 36, cycles=2, loc=(0, 0, 0.35)),
        wave("Hips", 36, rot=(0, 0, 5)),
        wave("Chest", 36, rot=(0, 3, -7), phase=0.5),
        wave("ArmUp_R", 36, rot=(16, 0, 0), phase=0.5), wave("ArmUp_L", 36, rot=(16, 0, 0)),
        wave("ArmLow_R", 36, rot=(10, 0, 0), phase=0.7), wave("ArmLow_L", 36, rot=(10, 0, 0), phase=0.2),
        wave("Head", 36, cycles=2, rot=(-3, 0, 0), phase=0.2), wave("Crown", 36, cycles=2, rot=(4, 0, 0), phase=0.35),
        wave("Beard", 36, cycles=2, rot=(6, 0, 0), phase=0.4),
    )
    # Wurzelhieb: rechter Arm hoch, Schlag nach vorn unten (Reichweite 10 Studs, 1,0 s Vorwarnung = 30 Bilder)
    attack = keys(
        track("ArmUp_R", [(0, (0, 0, 0)), (30, (145, -10, 0)), (38, (35, 0, 0)), (46, (20, 0, 0)), (70, (0, 0, 0))]),
        track("ArmLow_R", [(0, (0, 0, 0)), (30, (-25, 0, 0)), (38, (25, 0, 0)), (70, (0, 0, 0))]),
        track("ArmUp_L", [(0, (0, 0, 0)), (30, (20, 25, 0)), (46, (10, 10, 0)), (70, (0, 0, 0))]),
        track("Chest", [(0, (0, 0, 0)), (30, (-14, 0, 8)), (38, (22, 0, -6), (0, 0.8, 0)), (50, (14, 0, -3), (0, 0.5, 0)), (70, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (30, (-12, 0, 0)), (38, (14, 0, 0)), (70, (0, 0, 0))]),
        track("Hips", [(0, (0, 0, 0)), (30, (0, 0, 0), (0, -0.5, 0)), (38, (0, 0, 0), (0, 0.8, -0.3)), (70, (0, 0, 0))]),
        track("Crown", [(0, (0, 0, 0)), (30, (-8, 0, 0)), (40, (12, 0, 0)), (70, (0, 0, 0))]),
        track("Beard", [(0, (0, 0, 0)), (38, (-18, 0, 0)), (70, (0, 0, 0))]),
    )
    # Phasenwechsel: Brüllen, 90 Bilder = 3 s (Unverwundbarkeit laut boss-knorrmahd.md)
    roar = keys(
        track("Chest", [(0, (0, 0, 0)), (90, (0, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (20, (-30, 0, 0)), (70, (-30, 0, 0)), (90, (0, 0, 0))]),
        track("ArmUp_R", [(0, (0, 0, 0)), (20, (20, -85, 0)), (70, (20, -85, 0)), (90, (0, 0, 0))]),
        track("ArmUp_L", [(0, (0, 0, 0)), (20, (20, 85, 0)), (70, (20, 85, 0)), (90, (0, 0, 0))]),
        track("ArmLow_R", [(0, (0, 0, 0)), (20, (25, 0, 0)), (70, (25, 0, 0)), (90, (0, 0, 0))]),
        track("ArmLow_L", [(0, (0, 0, 0)), (20, (25, 0, 0)), (70, (25, 0, 0)), (90, (0, 0, 0))]),
        track("Hips", [(0, (0, 0, 0)), (20, (0, 0, 0), (0, 0, -0.5)), (70, (0, 0, 0), (0, 0, -0.5)), (90, (0, 0, 0))]),
        wave_shake("Chest", 10, (-24, 0, 0)),
        wave_shake("Crown", 6),
        wave("Beard", 90, cycles=6, rot=(10, 0, 0)),
        wave("Tendril_R", 90, cycles=4, rot=(0, 12, 0)), wave("Tendril_L", 90, cycles=4, rot=(0, -12, 0)),
    )
    die = keys(
        track("Hips", [(0, (0, 0, 0)), (20, (0, 0, 0), (0, 0.4, -1.6)), (50, (25, 0, 0), (0, 1.5, -2.5)), (75, (25, 0, 0), (0, 1.5, -2.5))]),
        track("LegUp_R", [(0, (0, 0, 0)), (20, (45, 0, 0)), (50, (95, 0, 0)), (75, (95, 0, 0))]),
        track("LegUp_L", [(0, (0, 0, 0)), (20, (40, 0, 0)), (50, (90, 0, 0)), (75, (90, 0, 0))]),
        track("LegLow_R", [(0, (0, 0, 0)), (20, (-60, 0, 0)), (50, (-95, 0, 0)), (75, (-95, 0, 0))]),
        track("LegLow_L", [(0, (0, 0, 0)), (20, (-60, 0, 0)), (50, (-95, 0, 0)), (75, (-95, 0, 0))]),
        track("Chest", [(0, (0, 0, 0)), (20, (-8, 0, 0)), (50, (60, 0, 0)), (75, (62, 0, 0))]),
        track("Head", [(0, (0, 0, 0)), (20, (-18, 0, 0)), (50, (35, 0, 12)), (75, (38, 0, 12))]),
        track("Crown", [(0, (0, 0, 0)), (50, (25, 0, 10)), (75, (28, 0, 10))]),
        track("ArmUp_R", [(0, (0, 0, 0)), (20, (25, -30, 0)), (50, (75, -20, 0)), (75, (80, -20, 0))]),
        track("ArmUp_L", [(0, (0, 0, 0)), (20, (25, 30, 0)), (50, (75, 20, 0)), (75, (80, 20, 0))]),
        track("ArmLow_R", [(0, (0, 0, 0)), (50, (20, 0, 0))]),
        track("ArmLow_L", [(0, (0, 0, 0)), (50, (20, 0, 0))]),
        track("Beard", [(0, (0, 0, 0)), (50, (40, 0, 0)), (75, (40, 0, 0))]),
    )
    clips = [
        Clip("idle", 90, idle, True),
        Clip("laufen", 36, walk, True),
        Clip("angreifen", 70, attack),
        Clip("sterben", 75, die),
        Clip("phasenwechsel", 90, roar),
    ]
    return m, r, clips, {"tris": BUDGET["boss"], "bones": MAX_BONES_BOSS}


def wave_shake(bone, cycles=10, base=(0, 0, 0)):
    """Zittern beim Brüllen: nur zwischen Bild 20 und 70 (Amplitude 0 an den Rändern)."""
    out = []
    n = cycles * 2
    for i in range(n + 1):
        f = 20 + round(50 * i / n)
        amp = 1.8 if i % 2 else -1.8
        if i in (0, n):
            amp = 0.0
        out.append((bone, f, (base[0], base[1], base[2] + amp), (0, 0, 0)))
    return out


def main():
    args = Args()
    if not args.wants("Knorrmahd"):
        return
    mesher, rig, clips, limits = build()
    err = run_creature(args, "knorrmahd", "Knorrmahd", mesher, rig, clips, limits, subdir="bosses")
    finish_failures([err] if err else [])


main()

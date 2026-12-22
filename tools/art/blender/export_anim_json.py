"""Animationsdaten für Roblox-KeyframeSequences als JSON (T-0051a).

Aufruf:
    blender -b --factory-startup -P tools/art/blender/export_anim_json.py -- [--only Name,Name] [--clips angreifen]

Quelle sind die Build-Skripte (`forest_enemies.py`, `boss_knorrmahd.py`): Rig und Clips werden wie beim
FBX-Export aufgebaut und je Bild ausgewertet. Die FBX bleiben unberührt. Ziel: `assets/models/anims/`.

Umrechnung Blender -> Roblox (gemessen an tools/art/blender/reference/studio_knorrmahd.json):
Die importierten Bones haben gegenüber den Blender-Knochen um 180 Grad um ihre Längsachse (lokales Y)
gedrehte Achsen. Daher Pose.CFrame = D * matrix_basis * D mit D = diag(-1, 1, -1).

Prüfung: check_anim_json.py
"""

import json
import os
import sys
from pathlib import Path

import bpy
from mathutils import Matrix

sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import common  # noqa: E402

OUT = common.DEFAULT_OUT / "anims"
D = Matrix.Diagonal((-1.0, 1.0, -1.0, 1.0))

# Trefferzeitpunkt im Clip `angreifen` (Bildnummer, design/art/forest-kit.md Abschnitte 5 und 6)
HIT_FRAMES = {
    "Dornenhase": 10,
    "Wurzelkriecher": 11,
    "Waldraeuber": 14,  # Abschuss
    "Grauwolf": 10,
    "Sporling": 12,
    "Hornkeiler": 10,
    "Baumhexe": 18,
    "Nachtkauz": 11,
    "Rindenwaechter": 20,
    "Gluehwisp": 12,
    "Knorrmahd": 38,
}
PRIORITY = {"idle": "Idle", "laufen": "Movement"}  # alle anderen: Action

# Fehlergrenzen beim Ausdünnen, etwas unter den Vorgaben (0,5 Grad, 0,01 Studs)
MAX_ANGLE_DEG = 0.45
MAX_DIST = 0.009
DECIMALS = 3
TIME_DECIMALS = 4
IDENTITY_ANGLE_DEG = 0.05
IDENTITY_DIST = 0.001


def load_creatures() -> list:
    """Liefert [(Name, Mesher, Rig, Clips)] aus den Build-Skripten, ohne dass diese etwas bauen."""
    argv = sys.argv
    sys.argv = [argv[0], "--", "--only", "__none__"]
    try:
        import boss_knorrmahd
        import forest_enemies
    finally:
        sys.argv = argv
    out = []
    for name, build in forest_enemies.ENEMIES.values():
        mesher, rig, clips, _limits = build()
        out.append((name, mesher, rig, clips))
    mesher, rig, clips, _limits = boss_knorrmahd.build()
    out.append(("Knorrmahd", mesher, rig, clips))
    return out


def to_studio(basis: Matrix) -> Matrix:
    return D @ basis @ D


def components(m: Matrix) -> list:
    """12 Zahlen in der Reihenfolge von CFrame:GetComponents() (x, y, z, R00..R22 zeilenweise)."""
    values = [m[0][3], m[1][3], m[2][3]] + [m[r][c] for r in range(3) for c in range(3)]
    out = []
    for v in values:
        v = round(v, DECIMALS)
        out.append(int(v) if v == int(v) else v)
    return out


def from_components(c: list) -> Matrix:
    return Matrix(
        ((c[3], c[4], c[5], c[0]), (c[6], c[7], c[8], c[1]), (c[9], c[10], c[11], c[2]), (0, 0, 0, 1))
    )


def interpolate(a: Matrix, b: Matrix, alpha: float):
    """Wie CFrame:Lerp: Position linear, Drehung auf dem kürzesten Weg. Gibt (Position, Quaternion)."""
    qa, qb = a.to_quaternion(), b.to_quaternion()
    qb.make_compatible(qa)
    return a.to_translation().lerp(b.to_translation(), alpha), qa.slerp(qb, alpha)


def error(true: Matrix, pos, quat):
    """(Winkelfehler in Grad, Abstand in Studs)."""
    angle = true.to_quaternion().rotation_difference(quat).angle
    angle = min(angle, 2 * 3.141592653589793 - angle)
    return angle * 180 / 3.141592653589793, (true.to_translation() - pos).length


def sample_clip(rig_obj, clip) -> list:
    """Je Bild ein Dict {Knochen: Pose-Matrix in Roblox-Achsen}."""
    common.apply_clip(rig_obj, clip)
    frames = []
    for f in range(clip.frames + 1):
        bpy.context.scene.frame_set(f)
        frames.append({pb.name: to_studio(pb.matrix_basis.copy()) for pb in rig_obj.pose.bones})
    return frames


def thin(frames: list, bones: list, forced: set) -> list:
    """Wählt gemeinsame Schlüsselbilder für alle Knochen (schlechtestes Bild zuerst hinzufügen).

    Gemeinsam, weil eine fehlende Pose in einer KeyframeSequence als Identität gesetzt wird.
    Gemessen wird gegen die gerundeten Werte, die in der JSON stehen.
    """
    rounded = [{b: from_components(components(fr[b])) for b in bones} for fr in frames]
    keep = sorted({0, len(frames) - 1} | forced)
    while True:
        worst, worst_frame = 1.0, None
        for a, b in zip(keep, keep[1:]):
            for f in range(a + 1, b):
                alpha = (f - a) / (b - a)
                for bone in bones:
                    angle, dist = error(frames[f][bone], *interpolate(rounded[a][bone], rounded[b][bone], alpha))
                    score = max(angle / MAX_ANGLE_DEG, dist / MAX_DIST)
                    if score > worst:
                        worst, worst_frame = score, f
        if worst_frame is None:
            return keep
        keep = sorted(keep + [worst_frame])


def clip_data(name: str, rig, rig_obj, clip) -> dict:
    frames = sample_clip(rig_obj, clip)
    identity = Matrix.Identity(4)
    active = []
    for bone in rig.names():
        for fr in frames:
            angle, dist = error(fr[bone], identity.to_translation(), identity.to_quaternion())
            if angle > IDENTITY_ANGLE_DEG or dist > IDENTITY_DIST:
                active.append(bone)
                break
    hit = HIT_FRAMES[name] if clip.name == "angreifen" else None
    keep = thin(frames, active, set() if hit is None else {hit})
    rig_name = f"{name}_Rig"
    data = {
        "name": f"{name}_{clip.name}",
        "loop": clip.loop,
        "priority": PRIORITY.get(clip.name, "Action"),
        "length": round(clip.frames / common.FPS, TIME_DECIMALS),
    }
    if hit is not None:
        data["hit"] = round(hit / common.FPS, TIME_DECIMALS)
    data["rig"] = rig_name
    data["bones"] = {bone: parent or rig_name for bone, parent, _head, _tail in rig.bones}
    data["frames"] = [
        {"t": round(f / common.FPS, TIME_DECIMALS), "p": {b: components(frames[f][b]) for b in active}}
        for f in keep
    ]
    return data


def main() -> None:
    args = common.Args()
    OUT.mkdir(parents=True, exist_ok=True)
    for name, _mesher, rig, clips in load_creatures():
        if not args.wants(name):
            continue
        common.reset_scene()
        rig_obj = rig.build()
        for clip in clips:
            if args.clips is not None and clip.name not in args.clips:
                continue
            data = clip_data(name, rig, rig_obj, clip)
            path = OUT / f"{name}_{clip.name}.json"
            text = json.dumps(data, separators=(",", ":")) + "\n"
            path.write_text(text, encoding="utf-8", newline="\n")
            print(
                f"[JSON] {path.name}: {len(text)} Byte, {len(data['frames'])}/{clip.frames + 1} Bilder, "
                f"{len(data['frames'][0]['p'])} Knochen"
            )


if __name__ == "__main__":
    main()

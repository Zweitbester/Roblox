"""Prüft die Animations-JSON aus export_anim_json.py (T-0051a).

Aufruf:
    blender -b --factory-startup -P tools/art/blender/check_anim_json.py

1. Ruhelagen aller Bones von Knorrmahd und Dornenhase: Blender (umgerechnet) gegen Studio-Auszug.
2. Länge der fünf Knorrmahd-Clips gegen Studio.
3. Knorrmahd_laufen an den vier Studio-Zeitpunkten, alle Knochen, alle 12 Komponenten. Die JSON weicht seit
   dem T-0051a-Nachtrag ab (Wellen addiert); verglichen wird deshalb der alte Stand (`merge=False`) mit
   derselben Umrechnung `to_studio`.
4. Alle 41 JSON gegen die vorhandenen FBX (Re-Import), an jedem Bild: Fehler unter 0,5 Grad / 0,01 Studs.
5. Aufbau: Kopffelder, Hierarchie, Zeiten, Trefferzeit.
6. Sprünge und offene Schleifen, je Bild aus der FBX.
7. Mesh, Gewichte und Bindepose jeder Clip-FBX wie in `<Name>.fbx`.
Beendet sich mit Fehlercode 1, sobald eine Prüfung scheitert.
"""

import json
import os
import sys

import bpy
from mathutils import Matrix, Vector

sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import common  # noqa: E402
import export_anim_json as exp  # noqa: E402

REFERENCE = common.ROOT / "tools" / "art" / "blender" / "reference" / "studio_knorrmahd.json"
TOL_REST = 0.001  # je Komponente; die Referenz ist auf 4 Stellen gerundet
TOL_SAMPLE = 0.01  # je Komponente
TOL_LENGTH = 0.001  # Sekunden
TOL_ANGLE = 0.5  # Grad
TOL_DIST = 0.01  # Studs
# Sprünge: größte erlaubte Änderung von einem Bild zum nächsten (schnellster gewollter Wert: Ring 45 Grad)
MAX_STEP_DEG = 60.0
MAX_STEP_DIST = 1.0
# Schleifen: Beschleunigung an der Naht gegenüber dem Rest des Clips
SEAM_WINDOW = 3  # Bilder je Seite der Naht
SEAM_FACTOR = 1.2
SEAM_SLACK_DEG = 0.1
SEAM_SLACK_DIST = 0.003
TOL_CLOSED_DEG = 0.05
TOL_CLOSED_DIST = 0.002
# Blender (x, y, z) -> Roblox-Welt des Imports (-x, z, y)
WORLD = Matrix(((-1, 0, 0, 0), (0, 0, 1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))

failures: list[str] = []


def expect(ok: bool, text: str) -> None:
    if not ok:
        failures.append(text)


def max_diff(a: list, b: list) -> float:
    return max(abs(x - y) for x, y in zip(a, b))


def at_time(data: dict, t: float, bone: str):
    """(Position, Quaternion) des Knochens zur Zeit t, linear zwischen den Schlüsselbildern."""
    frames = data["frames"]

    def matrix(i: int) -> Matrix:
        c = frames[i]["p"].get(bone)
        return exp.from_components(c) if c else Matrix.Identity(4)

    i = 0
    while i < len(frames) - 2 and frames[i + 1]["t"] <= t + 1e-4:
        i += 1
    t0, t1 = frames[i]["t"], frames[i + 1]["t"]
    alpha = min(max((t - t0) / (t1 - t0), 0.0), 1.0)
    return exp.interpolate(matrix(i), matrix(i + 1), alpha)


def load_json(name: str, clip: str) -> dict:
    return json.loads((exp.OUT / f"{name}_{clip}.json").read_text(encoding="utf-8"))


def check_rest(creature, reference: dict) -> None:
    name, mesher, rig, _clips = creature
    common.reset_scene()
    rig_obj = rig.build()
    mesh = mesher.to_object(name, bpy.data.materials.new("Dummy"))
    mn, mx = common.world_bounds([mesh])
    ref = reference["bones"][name]
    expect(set(ref) == set(rig.names()), f"{name}: Knochennamen weichen ab")
    worst, naive = 0.0, 0.0
    for bone in rig_obj.data.bones:
        entry = ref[bone.name]
        if bone.parent:
            expect(entry["parent"] == bone.parent.name, f"{name}.{bone.name}: anderer Elternknochen")
            rel = bone.parent.matrix_local.inverted() @ bone.matrix_local
            predicted = exp.to_studio(rel)
            naive = max(naive, max_diff(exp.components(rel), entry["cf"]))
        else:  # Root hängt am MeshPart, dessen Ursprung in der Mitte der Hüllbox liegt
            predicted = WORLD @ bone.matrix_local @ exp.D
            offset = WORLD.to_3x3() @ (Vector(bone.head_local) - (mn + mx) / 2)
            predicted.translation = offset
        diff = max_diff(exp.components(predicted), entry["cf"])
        worst = max(worst, diff)
        expect(diff <= TOL_REST, f"{name}.{bone.name}: Ruhelage weicht um {diff:.4f} ab")
    print(f"Ruhelage {name}: {len(ref)} Bones, größte Abweichung {worst:.5f} (ohne Umrechnung D: {naive:.3f})")


def legacy_walk(creature) -> list:
    """Knorrmahd_laufen wie vor dem Nachtrag (der Stand, der in Studio importiert wurde)."""
    _name, _mesher, rig, clips = creature
    clip = next(c for c in clips if c.name == "laufen")
    common.reset_scene()
    rig_obj = rig.build()
    common.apply_clip(rig_obj, clip, merge=False)
    frames = []
    for f in range(clip.frames + 1):
        bpy.context.scene.frame_set(f)
        frames.append({pb.name: exp.to_studio(pb.matrix_basis.copy()) for pb in rig_obj.pose.bones})
    return frames


def check_reference(reference: dict, old_walk: list) -> None:
    for name, anim in reference["anims"].items():
        data = load_json(*name.split("_", 1))
        diff = abs(data["length"] - anim["last"])
        expect(diff <= TOL_LENGTH, f"{name}: Länge {data['length']} statt {anim['last']}")
        expect(abs(data["frames"][-1]["t"] - anim["last"]) <= TOL_LENGTH, f"{name}: letztes Bild fehlt")
        print(f"Länge {name}: {data['length']} s (Studio {anim['last']:.4f} s)")
    for sample in reference["sample"]:
        worst, worst_bone = 0.0, "-"
        frame = old_walk[round(sample["t"] * common.FPS)]
        for bone, entry in sample["poses"].items():
            m = frame.get(bone, Matrix.Identity(4))  # Rig-Knoten: Identität
            diff = max_diff(exp.components(m), entry["cf"])
            if diff > worst:
                worst, worst_bone = diff, bone
        expect(worst <= TOL_SAMPLE, f"laufen t={sample['t']:.2f} {worst_bone}: {worst:.4f}")
        print(f"Knorrmahd_laufen (alter Stand) t={sample['t']:.2f}: {len(sample['poses'])} Posen, max. {worst:.4f} ({worst_bone})")


def rotation_vector(a, b) -> Vector:
    """Drehung von a nach b als Vektor (Richtung = Achse, Länge = Grad, kürzester Weg)."""
    q = a.rotation_difference(b)
    if q.w < 0:
        q.negate()
    axis, angle = q.to_axis_angle()
    return Vector(axis) * (angle * 180 / 3.141592653589793)


def check_motion(label: str, loop: bool, frames: list) -> None:
    """`frames`: je Bild {Knochen: (Position, Quaternion)}."""
    count = len(frames) - 1
    for bone in frames[0]:
        pos = [f[bone][0] for f in frames]
        rot = [f[bone][1] for f in frames]
        turn = [rotation_vector(rot[i], rot[i + 1]) for i in range(count)]
        move = [pos[i + 1] - pos[i] for i in range(count)]
        for i in range(count):
            expect(
                turn[i].length <= MAX_STEP_DEG and move[i].length <= MAX_STEP_DIST,
                f"{label} {bone}: Sprung bei Bild {i} ({turn[i].length:.0f} Grad, {move[i].length:.2f} Studs)",
            )
        if not loop:
            continue
        closed_deg, closed_dist = rotation_vector(rot[0], rot[-1]).length, (pos[-1] - pos[0]).length
        expect(
            closed_deg <= TOL_CLOSED_DEG and closed_dist <= TOL_CLOSED_DIST,
            f"{label} {bone}: Schleife offen ({closed_deg:.3f} Grad, {closed_dist:.4f} Studs)",
        )
        # Geschwindigkeitsänderung bei Bild i, ringförmig; Bild 0 ist die Naht
        for steps, slack, unit in ((turn, SEAM_SLACK_DEG, "Grad"), (move, SEAM_SLACK_DIST, "Studs")):
            accel = [(steps[i] - steps[i - 1]).length for i in range(count)]
            near = [i for i in range(count) if min(i, count - i) <= SEAM_WINDOW]
            seam = max(accel[i] for i in near)
            rest = max(accel[i] for i in range(count) if i not in near)
            expect(
                seam <= rest * SEAM_FACTOR + slack,
                f"{label} {bone}: Naht ruckt ({seam:.3f} {unit} je Bild², sonst höchstens {rest:.3f})",
            )


def mesh_and_bind(path) -> tuple:
    """(Eckpunkte mit Gewichten, Knochen-Ruhelagen) einer FBX, gerundet zum Vergleich."""
    common.reset_scene()
    bpy.ops.import_scene.fbx(filepath=str(path), use_anim=False)
    objects = bpy.context.scene.objects
    rig_obj = next(o for o in objects if o.type == "ARMATURE")
    mesh = next(o for o in objects if o.type == "MESH")
    names = [g.name for g in mesh.vertex_groups]
    verts = [
        (tuple(round(c, 4) for c in v.co), tuple((names[g.group], round(g.weight, 4)) for g in v.groups))
        for v in mesh.data.vertices
    ]
    faces = [tuple(p.vertices) for p in mesh.data.polygons]
    bones = {
        b.name: tuple(round(x, 4) for row in b.matrix_local for x in row) for b in rig_obj.data.bones
    }
    return verts, faces, bones


def check_fbx_clip(name: str, subdir: str, clip, data: dict) -> tuple[float, float]:
    folder = common.DEFAULT_OUT / subdir / name.lower()
    path = folder / f"{name}_{clip.name}.fbx"
    expect(mesh_and_bind(path) == mesh_and_bind(folder / f"{name}.fbx"), f"{path.name}: Mesh oder Bindepose anders")
    common.reset_scene()
    bpy.ops.import_scene.fbx(filepath=str(path), anim_offset=0.0)
    rig_obj = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    worst_angle, worst_dist = 0.0, 0.0
    frames = []
    for f in range(clip.frames + 1):
        bpy.context.scene.frame_set(f)
        frames.append({})
        for pb in rig_obj.pose.bones:
            # Aus den animierten Eigenschaften zusammengesetzt: matrix_basis des Re-Imports enthält die
            # Verschiebung nicht. Die Werte sind bereits Studs (die Skalierung 0,01 sitzt nur am Objekt).
            if pb.rotation_mode == "QUATERNION":
                rotation = pb.rotation_quaternion.normalized()
            else:
                rotation = pb.rotation_euler.to_quaternion()
            basis = Matrix.LocRotScale(pb.location, rotation, None)
            frames[-1][pb.name] = (pb.location.copy(), rotation.copy())
            angle, dist = exp.error(exp.to_studio(basis), *at_time(data, f / common.FPS, pb.name))
            worst_angle, worst_dist = max(worst_angle, angle), max(worst_dist, dist)
    check_motion(f"{name}_{clip.name}", clip.loop, frames)
    return worst_angle, worst_dist


def check_structure(name: str, rig, clip, data: dict) -> None:
    label = f"{name}_{clip.name}"
    times = [f["t"] for f in data["frames"]]
    expect(data["name"] == label, f"{label}: Name")
    expect(data["loop"] == (clip.name in ("idle", "laufen")), f"{label}: loop")
    expect(data["priority"] == exp.PRIORITY.get(clip.name, "Action"), f"{label}: priority")
    expect(times == sorted(set(times)) and times[0] == 0, f"{label}: Zeiten")
    expect(abs(times[-1] - clip.frames / common.FPS) <= TOL_LENGTH, f"{label}: Länge")
    expect(set(data["bones"]) == set(rig.names()), f"{label}: Knochenliste")
    keys = {tuple(f["p"]) for f in data["frames"]}
    expect(len(keys) == 1, f"{label}: nicht jedes Bild hat dieselben Knochen")
    if clip.name == "angreifen":
        expect(data.get("hit") in times, f"{label}: Trefferzeit ist kein Schlüsselbild")
    else:
        expect("hit" not in data, f"{label}: unerwartete Trefferzeit")


def main() -> None:
    reference = json.loads(REFERENCE.read_text(encoding="utf-8"))
    creatures = exp.load_creatures()
    for creature in creatures:
        if creature[0] in reference["bones"]:
            check_rest(creature, reference)
    check_reference(reference, legacy_walk(next(c for c in creatures if c[0] == "Knorrmahd")))
    count = 0
    for name, _mesher, rig, clips in creatures:
        subdir = "bosses" if name == "Knorrmahd" else "enemies"
        for clip in clips:
            data = load_json(name, clip.name)
            check_structure(name, rig, clip, data)
            angle, dist = check_fbx_clip(name, subdir, clip, data)
            expect(angle <= TOL_ANGLE and dist <= TOL_DIST, f"{data['name']} gegen FBX: {angle:.3f} Grad, {dist:.4f}")
            size = (exp.OUT / f"{data['name']}.json").stat().st_size
            print(
                f"FBX {data['name']}: {angle:.3f} Grad, {dist:.4f} Studs, {size} Byte, "
                f"Länge {data['length']}, Treffer {data.get('hit', '-')}"
            )
            count += 1
    print(f"{count} Clips geprüft")
    if failures:
        print("PRÜFUNG FEHLGESCHLAGEN:\n  " + "\n  ".join(failures))
        sys.exit(1)
    print("PRÜFUNG OK")


main()

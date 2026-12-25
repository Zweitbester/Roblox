"""Gemeinsame Helfer für alle Blender-Skripte (T-0026, Wald-Kit, Gegner, Boss).

Aufruf der Skripte (headless):
    blender -b --factory-startup -P tools/art/blender/<skript>.py -- [--only Name,Name] [--no-preview]
                                                                      [--out <Ordner>] [--clips idle,laufen]

Konventionen (Details: design/art/forest-kit.md):
- 1 Blender-Einheit = 1 Stud. Z ist oben. Die Figur blickt nach +Y, +X ist ihre rechte Seite.
  FBX-Export mit Y oben / -Z vorn: Blender +Y wird zu Roblox -Z (Blickrichtung), Blender Z wird zu Roblox Y.
- Pivot (Objekt-Ursprung): Mitte der Unterkante (Kit) bzw. zwischen den Füßen am Boden (Gegner).
- Maßstab in der FBX: Rohwert = Stud, UnitScaleFactor 1, alle Knoten-Skalierungen 1 (T-0048, siehe export_fbx).
- Farben nur über eine gemeinsame Palettentextur (`forest_palette.png`, 8 x 8 Felder, 16 px je Feld).
  Sie ist in jede FBX eingebettet und liegt zusätzlich im selben Ordner.
  Jede Fläche zeigt mit ihren UVs auf die Mitte eines Feldes. Ein Material, eine Textur.
- Flat Shading, keine Vertex-Farben, keine Normal-Maps.
"""

import json
import math
import os
import random
import struct
import sys
import zlib
from pathlib import Path

import bmesh
import bpy
from io_scene_fbx import export_fbx_bin
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import check_fbx  # noqa: E402

ROOT = Path(__file__).resolve().parents[3]
DEFAULT_OUT = ROOT / "assets" / "models"
FACING = "+Y"  # Blickrichtung in Blender (siehe Kopfkommentar)

# --------------------------------------------------------------------------------------
# Palette (design/art-style.md Abschnitt 3: Wälder; Abschnitt 6: Signalfarben)
# Reihenfolge = Position in der Textur (8 Spalten, zeilenweise von links oben). NICHT umsortieren,
# sonst ändern sich die UVs aller Modelle. Neue Farben nur hinten anfügen (max. 64).
# --------------------------------------------------------------------------------------
PALETTE: dict[str, str] = {
    # Wälder-Grundpalette
    "ground": "#6E8F4A",
    "leaf": "#3F7A3A",
    "wood": "#8A6240",
    "gold": "#E8C25A",
    "rust": "#C9553D",
    "dark": "#24331F",
    "light": "#DCEBC0",
    "danger": "#7A3A6B",
    # Varianten (höchstens +-8 % Helligkeit, plus Fell/Stein)
    "leafLight": "#58994A",
    "leafDark": "#2F5E2E",
    "woodDark": "#5E412A",
    "woodLight": "#A98058",
    "stone": "#8A8A84",
    "stoneDark": "#5F625E",
    "stoneLight": "#B3B3AA",
    "cream": "#EDE3C8",
    # Fell
    "furBrown": "#8F6B4A",
    "furGrey": "#8C8F94",
    "furDark": "#4F5257",
    "furLight": "#C9B493",
    "pink": "#D98C8C",
    "bark": "#6B5238",
    "moss": "#5F8F3F",
    "mushroomCap": "#B8503A",
    # Signalfarben (nur für Spielfunktion: sicher, interaktiv, Boss; art-style.md Abschnitt 6)
    "signalSafe": "#5AC8FA",
    "signalQuest": "#FFD60A",
    "signalBoss": "#B455FF",
    # Leuchtendes (Augen, Glut, Kristall; mit Neon-Material in Studio)
    "glow": "#FFE680",
    "glowSoft": "#F2E6A0",
    "sporeGlow": "#B58AD0",
    "black": "#14170F",
    "white": "#F4F4EA",
}
PALETTE_NAMES = list(PALETTE)
PALETTE_COLS = 8
PALETTE_ROWS = 8
PALETTE_CELL = 16
assert len(PALETTE) <= PALETTE_COLS * PALETTE_ROWS

# Dreiecks-Budgets nach design/art-style.md Abschnitt 2 (Obergrenze je Kategorie)
BUDGET = {
    "prop_small": 150,
    "prop": 400,
    "module": 300,
    "landmark": 1500,
    "enemy": 800,
    "elite": 1200,
    "boss": 4000,
}
MAX_BONES_ENEMY = 15
MAX_BONES_BOSS = 24
FPS = 30
# Blenders Exporter multipliziert bei FBX_SCALE_NONE ohne apply_unit_scale fest mit 100 (Meter -> cm) und
# legt den Faktor als Skalierung auf die Wurzelknoten (Mesh bzw. Armature). 0,01 hebt das genau auf.
FBX_GLOBAL_SCALE = 0.01


# --------------------------------------------------------------------------------------
# Kommandozeile
# --------------------------------------------------------------------------------------
class Args:
    def __init__(self):
        argv = sys.argv
        argv = argv[argv.index("--") + 1 :] if "--" in argv else []
        self.only: set[str] | None = None
        self.preview = True
        self.out = DEFAULT_OUT
        self.clips: set[str] | None = None  # nur diese Clip-FBX neu schreiben (Mesh, Vorschau, Manifest bleiben)
        i = 0
        while i < len(argv):
            a = argv[i]
            if a == "--only":
                self.only = set(argv[i + 1].split(","))
                i += 1
            elif a == "--clips":
                self.clips = set(argv[i + 1].split(","))
                i += 1
            elif a == "--no-preview":
                self.preview = False
            elif a == "--out":
                self.out = Path(argv[i + 1]).resolve()
                i += 1
            i += 1

    def wants(self, name: str) -> bool:
        return self.only is None or name in self.only


# --------------------------------------------------------------------------------------
# Palette
# --------------------------------------------------------------------------------------
def _hex_rgb(h: str) -> tuple[int, int, int]:
    h = h.lstrip("#")
    return int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)


def write_palette_png(path: Path) -> None:
    """Schreibt die Palettentextur (deterministisch, ohne Zusatzbibliotheken)."""
    width = PALETTE_COLS * PALETTE_CELL
    height = PALETTE_ROWS * PALETTE_CELL
    rows = []
    for py in range(height):
        row = bytearray([0])
        r_idx = py // PALETTE_CELL
        for px in range(width):
            idx = r_idx * PALETTE_COLS + px // PALETTE_CELL
            if idx < len(PALETTE_NAMES):
                rgb = _hex_rgb(PALETTE[PALETTE_NAMES[idx]])
            else:
                rgb = (255, 0, 255)  # unbenutzt: Magenta, damit Fehler auffallen
            row.extend(rgb)
        rows.append(bytes(row))
    raw = b"".join(rows)

    def chunk(tag: bytes, data: bytes) -> bytes:
        c = struct.pack(">I", len(data)) + tag + data
        return c + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n"
    png += chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9))
    png += chunk(b"IEND", b"")
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)


def palette_uv(color: str) -> tuple[float, float]:
    idx = PALETTE_NAMES.index(color)
    col, row = idx % PALETTE_COLS, idx // PALETTE_COLS
    return (col + 0.5) / PALETTE_COLS, 1.0 - (row + 0.5) / PALETTE_ROWS


def make_material(palette_path: Path) -> bpy.types.Material:
    img = bpy.data.images.load(str(palette_path))
    img.colorspace_settings.name = "sRGB"
    mat = bpy.data.materials.new("ForestPalette")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 1.0
    return mat


# --------------------------------------------------------------------------------------
# Szene
# --------------------------------------------------------------------------------------
def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.unit_settings.system = "METRIC"
    sc.unit_settings.scale_length = 1.0
    sc.render.fps = FPS


# --------------------------------------------------------------------------------------
# Mesher: baut einen Mesh aus Grundkörpern, je Fläche eine Palettenfarbe, je Körper ein Knochen
# --------------------------------------------------------------------------------------
class Mesher:
    def __init__(self, seed: int = 1):
        self.bm = bmesh.new()
        self.col = self.bm.faces.layers.int.new("col")
        # Alle Datenschichten sofort anlegen: später hinzugefügte Schichten machen Eckpunkt-Verweise ungültig.
        self.dl = self.bm.verts.layers.deform.verify()
        self.uv = self.bm.loops.layers.uv.verify()
        self.rng = random.Random(seed)
        self.names: list[str] = []  # Knochennamen; Gewichte stehen sofort in der Deform-Schicht

    # -- interne Helfer --
    def _finish_part(self, verts, color: str, bone: str | None, jitter: float):
        verts = [v for v in verts if v.is_valid]
        # Feste Reihenfolge (Erzeugung): Die Iteration eines Sets aus BMVerts folgt Speicheradressen, der
        # Jitter fiele sonst bei jedem Lauf anders aus und das Asset wäre nicht reproduzierbar.
        self.bm.verts.index_update()
        found = {w for v in verts for f in v.link_faces for w in f.verts} | set(verts)
        verts = sorted(found, key=lambda v: v.index)
        if jitter > 0:
            for v in verts:
                v.co += Vector(
                    (
                        self.rng.uniform(-jitter, jitter),
                        self.rng.uniform(-jitter, jitter),
                        self.rng.uniform(-jitter, jitter),
                    )
                )
        faces = {f for v in verts for f in v.link_faces}
        cidx = PALETTE_NAMES.index(color)
        for f in faces:
            f[self.col] = cidx
        if bone:
            if bone not in self.names:
                self.names.append(bone)
            gi = self.names.index(bone)
            for v in verts:
                v[self.dl].clear()
                v[self.dl][gi] = 1.0
        return verts, faces

    @staticmethod
    def _matrix(pos, rot, scale):
        m = Matrix.Translation(Vector(pos))
        m = m @ Euler([math.radians(a) for a in rot], "XYZ").to_matrix().to_4x4()
        m = m @ Matrix.Diagonal(Vector((*scale, 1.0)))
        return m

    def _each(self, mirror: bool, bone: str | None, fn, pos, rot):
        """Ruft fn einmal (oder zweimal gespiegelt, +X = rechts = 'R') auf."""
        if not mirror:
            fn(pos, rot, bone)
            return
        b_r = bone.replace("{s}", "R") if bone else None
        b_l = bone.replace("{s}", "L") if bone else None
        fn(pos, rot, b_r)
        mpos = (-pos[0], pos[1], pos[2])
        mrot = (rot[0], -rot[1], -rot[2])
        fn(mpos, mrot, b_l)

    # -- Grundkörper --
    def box(
        self,
        pos,
        size,
        color: str,
        bone: str | None = None,
        rot=(0, 0, 0),
        taper=(1.0, 1.0),
        mirror: bool = False,
        jitter: float = 0.0,
    ):
        """Quader, `pos` = Mitte. `taper` skaliert die Oberseite in X/Y (Pyramidenstumpf)."""

        def make(p, r, b):
            res = bmesh.ops.create_cube(self.bm, size=1.0)
            verts = res["verts"]
            for v in verts:
                if v.co.z > 0:
                    v.co.x *= taper[0]
                    v.co.y *= taper[1]
            m = self._matrix(p, r, size)
            bmesh.ops.transform(self.bm, matrix=m, verts=verts)
            self._finish_part(verts, color, b, jitter)

        self._each(mirror, bone, make, pos, rot)

    def prism(
        self,
        pos,
        radius: float,
        height: float,
        color: str,
        bone: str | None = None,
        sides: int = 6,
        radius_top: float | None = None,
        rot=(0, 0, 0),
        squash=(1.0, 1.0),
        mirror: bool = False,
        jitter: float = 0.0,
        from_center: bool = False,
    ):
        """Zylinder/Kegelstumpf. `pos` = Mitte der Grundfläche (from_center: Mitte des Körpers).
        radius_top = 0 ergibt einen Kegel (Spitze). Dreht um `pos`."""
        rt = radius if radius_top is None else radius_top

        def make(p, r, b):
            res = bmesh.ops.create_cone(
                self.bm,
                cap_ends=True,
                cap_tris=False,
                segments=sides,
                radius1=radius,
                radius2=max(rt, 0.0001),
                depth=height,
            )
            verts = res["verts"]
            off = 0.0 if from_center else height / 2
            m = self._matrix(p, r, (squash[0], squash[1], 1.0)) @ Matrix.Translation((0, 0, off))
            bmesh.ops.transform(self.bm, matrix=m, verts=verts)
            self._finish_part(verts, color, b, jitter)

        self._each(mirror, bone, make, pos, rot)

    def blob(
        self,
        pos,
        radius,
        color: str,
        bone: str | None = None,
        sub: int = 1,
        scale=(1.0, 1.0, 1.0),
        rot=(0, 0, 0),
        mirror: bool = False,
        jitter: float = 0.0,
    ):
        """Ikosphäre (sub 1 = 20 Dreiecke, sub 2 = 80). `radius` Zahl oder (rx, ry, rz)."""
        rr = (radius, radius, radius) if isinstance(radius, (int, float)) else radius

        def make(p, r, b):
            res = bmesh.ops.create_icosphere(self.bm, subdivisions=sub, radius=1.0)
            verts = res["verts"]
            m = self._matrix(p, r, (rr[0] * scale[0], rr[1] * scale[1], rr[2] * scale[2]))
            bmesh.ops.transform(self.bm, matrix=m, verts=verts)
            self._finish_part(verts, color, b, jitter)

        self._each(mirror, bone, make, pos, rot)

    def box_inset(
        self,
        pos,
        size,
        color: str,
        inset_color: str,
        inset: float,
        depth: float,
        bone: str | None = None,
    ):
        """Quader mit eingelassener Fläche in der Oberseite (Rune, Pfeil-Rahmen). `depth` > 0 = vertieft."""
        res = bmesh.ops.create_cube(self.bm, size=1.0)
        verts = res["verts"]
        bmesh.ops.transform(self.bm, matrix=self._matrix(pos, (0, 0, 0), size), verts=verts)
        bmesh.ops.recalc_face_normals(self.bm, faces=list({f for v in verts for f in v.link_faces}))
        top = list({f for v in verts for f in v.link_faces if f.normal.z > 0.9})
        out = bmesh.ops.inset_region(self.bm, faces=top, thickness=inset, depth=0.0)
        for f in top:  # die ursprüngliche Fläche bleibt die innere
            for v in f.verts:
                v.co.z -= depth
        part_faces = set(top) | set(out["faces"])
        part_verts = list({v for f in part_faces for v in f.verts} | set(verts))
        self._finish_part(part_verts, color, bone, 0.0)
        cidx = PALETTE_NAMES.index(inset_color)
        for f in top:
            f[self.col] = cidx

    def tube(
        self,
        points,
        radii,
        color: str,
        bone: str | None = None,
        sides: int = 5,
        mirror: bool = False,
        jitter: float = 0.0,
    ):
        """Gebogenes Rohr aus Kegelstümpfen entlang einer Punktfolge (z. B. Wurzeln, Äste, Schwänze)."""
        for i in range(len(points) - 1):
            a = Vector(points[i])
            b = Vector(points[i + 1])
            d = b - a
            length = d.length
            if length < 1e-4:
                continue
            self.prism(
                tuple(a),
                radii[i],
                length,
                color,
                bone=bone,
                sides=sides,
                radius_top=radii[i + 1],
                rot=_euler_xyz_from_quat(d),
                mirror=mirror,
                jitter=jitter,
            )

    # -- Abschluss --
    def triangulate_and_paint(self):
        self._orient_outward()
        bmesh.ops.triangulate(self.bm, faces=self.bm.faces[:])
        uv = self.uv
        for f in self.bm.faces:
            u, v = palette_uv(PALETTE_NAMES[f[self.col]])
            for loop in f.loops:
                loop[uv].uv = (u, v)

    def _orient_outward(self):
        """Richtet jedes zusammenhängende Teil für sich nach außen aus (T-0061).

        Die Körper stecken ineinander (Stamm im Tannenfächer). recalc_face_normals über das ganze Mesh rät
        dann falsch und stülpt einzelne Körper um; in Roblox sind sie dadurch von außen durchsichtig.
        """
        self.bm.faces.index_update()
        done: set = set()
        for seed in self.bm.faces:
            if seed.index in done:
                continue
            done.add(seed.index)
            part, stack = [], [seed]
            while stack:
                face = stack.pop()
                part.append(face)
                for vert in face.verts:
                    for other in vert.link_faces:
                        if other.index not in done:
                            done.add(other.index)
                            stack.append(other)
            part.sort(key=lambda f: f.index)
            bmesh.ops.recalc_face_normals(self.bm, faces=part)
            # Gegenprobe über das Volumen: bei geschlossenen Körpern eindeutig
            for f in part:
                f.normal_update()
            center = sum((f.calc_center_median() for f in part), Vector()) / len(part)
            volume = sum((f.calc_center_median() - center).dot(f.normal) * f.calc_area() for f in part)
            if volume < 0:
                bmesh.ops.reverse_faces(self.bm, faces=part)

    def bounds(self):
        xs = [v.co.x for v in self.bm.verts]
        ys = [v.co.y for v in self.bm.verts]
        zs = [v.co.z for v in self.bm.verts]
        return (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))

    def translate(self, offset):
        bmesh.ops.translate(self.bm, vec=Vector(offset), verts=self.bm.verts[:])

    def to_object(self, name: str, material) -> bpy.types.Object:
        names = self.names
        self.triangulate_and_paint()
        mesh = bpy.data.meshes.new(name)
        self.bm.to_mesh(mesh)
        self.bm.free()
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
        mesh.materials.append(material)
        obj = bpy.data.objects.new(name, mesh)
        bpy.context.scene.collection.objects.link(obj)
        for n in names:
            obj.vertex_groups.new(name=n)
        return obj


def _euler_xyz_from_quat(direction: Vector):
    """Euler (Grad, XYZ), der die +Z-Achse auf `direction` dreht (für Rohre)."""
    d = direction.normalized()
    q = d.to_track_quat("Z", "X" if abs(d.y) > 0.9 else "Y")
    e = q.to_euler("XYZ")
    return (math.degrees(e.x), math.degrees(e.y), math.degrees(e.z))


# --------------------------------------------------------------------------------------
# Rig und Animation
# --------------------------------------------------------------------------------------
class Rig:
    """Knochenliste. Knochen mit Kopf (Gelenk) und Schwanz; Eltern müssen vorher definiert sein."""

    def __init__(self, name: str):
        self.name = name
        self.bones: list[tuple[str, str | None, tuple, tuple]] = []

    def bone(self, name: str, parent: str | None, head, tail) -> None:
        self.bones.append((name, parent, tuple(head), tuple(tail)))

    def build(self) -> bpy.types.Object:
        arm = bpy.data.armatures.new(self.name + "_Rig")
        obj = bpy.data.objects.new(self.name + "_Rig", arm)
        bpy.context.scene.collection.objects.link(obj)
        bpy.context.view_layer.objects.active = obj
        obj.select_set(True)
        bpy.ops.object.mode_set(mode="EDIT")
        made = {}
        for name, parent, head, tail in self.bones:
            eb = arm.edit_bones.new(name)
            eb.head = head
            t = Vector(tail)
            if (t - Vector(head)).length < 0.05:
                t = Vector(head) + Vector((0, 0, 0.1))
            eb.tail = t
            eb.roll = 0.0
            if parent:
                eb.parent = made[parent]
            made[name] = eb
        bpy.ops.object.mode_set(mode="OBJECT")
        return obj

    def names(self):
        return [b[0] for b in self.bones]


def bind(mesh_obj, rig_obj) -> None:
    mesh_obj.parent = rig_obj
    mod = mesh_obj.modifiers.new("Armature", "ARMATURE")
    mod.object = rig_obj


def wave(
    bone,
    frames: int,
    cycles: int = 1,
    rot=(0, 0, 0),
    loc=(0, 0, 0),
    phase: float = 0.0,
    rot_off=(0, 0, 0),
    loc_off=(0, 0, 0),
    steps: int = 8,
):
    """Sinus-Schlüsselbilder: Wert = Offset + Amplitude * sin(2*pi*(t*cycles + phase)).
    Winkel in Grad um die Welt-Achsen der Ruhepose, Verschiebung in Studs.

    In Schleifen-Clips werden alle Wellen eines Knochens addiert und auf jedem Bild berechnet
    (`resolve_keys`); `steps` gilt nur für Clips ohne Schleife."""
    spec = (frames, cycles, tuple(rot), tuple(loc), phase, tuple(rot_off), tuple(loc_off))
    keys = []
    n = steps * cycles
    for i in range(n + 1):
        frame = round(i / n * frames)
        key = WaveKey((bone, frame, *_wave_value(spec, i / n)))
        key.spec = spec
        keys.append(key)
    return keys


class WaveKey(tuple):
    """(Knochen, Bild, Drehung, Verschiebung) und zusätzlich die Parameter der Welle (`spec`)."""

    spec: tuple


def _wave_value(spec: tuple, t: float):
    _frames, cycles, rot, loc, phase, rot_off, loc_off = spec
    s = math.sin(2 * math.pi * (t * cycles + phase))
    return (
        tuple(rot_off[k] + rot[k] * s for k in range(3)),
        tuple(loc_off[k] + loc[k] * s for k in range(3)),
    )


def spin(bone, frames_degrees):
    """Gleichmäßige Drehung um die Hochachse: [(Bild, Grad)], dazwischen linear, ein Schlüssel je Bild.

    Einzelne weit auseinander liegende Schlüssel reichen nicht: 360 Grad sind als Drehung dasselbe wie 0.
    """
    keys = []
    for (f0, a0), (f1, a1) in zip(frames_degrees, frames_degrees[1:]):
        for f in range(f0 if not keys else f0 + 1, f1 + 1):
            angle = a0 + (a1 - a0) * (f - f0) / (f1 - f0)
            keys.append((bone, f, (0, 0, angle), (0, 0, 0)))
    return keys


def pose(bone, frame: int, rot=(0, 0, 0), loc=(0, 0, 0)):
    return [(bone, frame, tuple(rot), tuple(loc))]


def track(bone, frames_values):
    """Einzelne Schlüsselbilder: [(frame, rot, loc?)]"""
    out = []
    for item in frames_values:
        f, r = item[0], item[1]
        l = item[2] if len(item) > 2 else (0, 0, 0)
        out.append((bone, f, tuple(r), tuple(l)))
    return out


class Clip:
    def __init__(self, name: str, frames: int, keys, loop: bool = False):
        self.name = name
        self.frames = frames
        self.keys = keys
        self.loop = loop


def resolve_keys(clip: Clip) -> list:
    """Schlüsselbilder je Knochen ohne widersprüchliche Einträge.

    Jedes Schlüsselbild setzt Drehung und Verschiebung. Zwei Quellen auf demselben Knochen würden sich
    daher gegenseitig überschreiben (Ruckeln). In Schleifen werden Wellen addiert, alles andere ist ein Fehler.
    """
    label = f"{clip.name}: Knochen"
    specs: dict = {}
    for k in clip.keys:
        if isinstance(k, WaveKey):
            specs.setdefault(k[0], {})[id(k.spec)] = k.spec
    other = [k for k in clip.keys if not isinstance(k, WaveKey)]
    if clip.loop:
        keys = list(other)
        for bone, waves in specs.items():
            if any(k[0] == bone for k in other):
                raise ValueError(f"{label} {bone} hat Welle und Einzelschlüssel")
            if any(spec[0] != clip.frames for spec in waves.values()):
                raise ValueError(f"{label} {bone}: Welle passt nicht zur Clip-Länge")
            for f in range(clip.frames + 1):
                values = [_wave_value(spec, f / clip.frames) for spec in waves.values()]
                rot = tuple(sum(v[0][i] for v in values) for i in range(3))
                loc = tuple(sum(v[1][i] for v in values) for i in range(3))
                keys.append((bone, f, rot, loc))
    else:
        for bone, waves in specs.items():
            if len(waves) > 1:
                raise ValueError(f"{label} {bone} hat mehrere Wellen (nur in Schleifen addierbar)")
        keys = list(clip.keys)
    seen: dict = {}
    for bone, frame, rot, loc in keys:
        if seen.setdefault((bone, frame), (rot, loc)) != (rot, loc):
            raise ValueError(f"{label} {bone}: Bild {frame} zweimal mit verschiedenen Werten")
    return keys


def apply_clip(rig_obj, clip: Clip, merge: bool = True) -> None:
    """Legt eine Action für den Clip an und setzt sie auf das Rig.

    `merge=False` setzt die Schlüssel ungeprüft in Listenreihenfolge (Stand vor dem T-0051a-Nachtrag);
    das braucht nur check_anim_json.py für den Vergleich mit dem Studio-Auszug.
    """
    rig_obj.animation_data_create()
    # Ruhepose
    for pb in rig_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)
    action = bpy.data.actions.new(f"{rig_obj.name}_{clip.name}")
    rig_obj.animation_data.action = action
    keys = resolve_keys(clip) if merge else clip.keys
    for bone_name, frame, rot, loc in sorted(keys, key=lambda k: (k[0], k[1])):
        pb = rig_obj.pose.bones[bone_name]
        m3 = pb.bone.matrix_local.to_3x3()
        r_world = Euler([math.radians(a) for a in rot], "XYZ").to_matrix()
        q = (m3.inverted() @ r_world @ m3).to_quaternion()
        pb.rotation_quaternion = q
        pb.location = m3.inverted() @ Vector(loc)
        pb.keyframe_insert("rotation_quaternion", frame=frame)
        pb.keyframe_insert("location", frame=frame)
    scene = bpy.context.scene
    scene.frame_start = 0
    scene.frame_end = clip.frames


def clear_pose(rig_obj) -> None:
    if rig_obj.animation_data:
        rig_obj.animation_data.action = None
    for pb in rig_obj.pose.bones:
        pb.rotation_mode = "QUATERNION"
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.location = (0, 0, 0)


# --------------------------------------------------------------------------------------
# Prüfung, Export, Vorschau, Manifest
# --------------------------------------------------------------------------------------
def count_tris(objs) -> int:
    total = 0
    for o in objs:
        if o.type != "MESH":
            continue
        me = o.data
        me.calc_loop_triangles()
        total += len(me.loop_triangles)
    return total


def world_bounds(objs):
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        if o.type != "MESH":
            continue
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            for k in range(3):
                mn[k] = min(mn[k], w[k])
                mx[k] = max(mx[k], w[k])
    return mn, mx


def check_asset(name, objs, rig_obj, limits: dict, kind: str):
    """Automatische Prüfung: Budget, Maße, Pivot. Gibt (Messwerte, Fehlerliste) zurück."""
    tris = count_tris(objs)
    mn, mx = world_bounds(objs)
    size = mx - mn
    errors = []
    if tris > limits["tris"]:
        errors.append(f"{tris} Dreiecke > Budget {limits['tris']}")
    if "max_xy" in limits and max(size.x, size.y) > limits["max_xy"] + 1e-3:
        errors.append(f"Grundfläche {size.x:.2f} x {size.y:.2f} > {limits['max_xy']}")
    if "max_h" in limits and size.z > limits["max_h"] + 1e-3:
        errors.append(f"Höhe {size.z:.2f} > {limits['max_h']}")
    bottom = limits.get("bottom", 0.0)  # erwartete Unterkante (PlayerSpawn: -1)
    if not limits.get("hover") and abs(mn.z - bottom) > 0.05:
        errors.append(f"Unterkante {mn.z:.3f} liegt nicht bei {bottom}")
    if kind == "kit" and not limits.get("off_center"):
        cx, cy = (mn.x + mx.x) / 2, (mn.y + mx.y) / 2
        if abs(cx) > 0.05 or abs(cy) > 0.05:
            errors.append(f"Mitte der Grundfläche ({cx:.2f}, {cy:.2f}) liegt nicht im Ursprung")
    bones = len(rig_obj.data.bones) if rig_obj else 0
    if rig_obj:
        cap = limits.get("bones", MAX_BONES_ENEMY)
        if bones > cap:
            errors.append(f"{bones} Knochen > {cap}")
    # Roblox-Achsen: X = Breite, Y = Höhe (Blender Z), Z = Tiefe (Blender Y)
    measured = {
        "tris": tris,
        "sizeStuds": [round(size.x, 2), round(size.z, 2), round(size.y, 2)],
        "minY": round(mn.z, 3),
        "bones": bones,
    }
    return measured, errors


def _relative_vid_path(img, _scene_data):
    """Ersatz für export_fbx_bin._gen_vid_path: nur der Dateiname, nie ein absoluter Pfad.

    Der Exporter schreibt sonst auch bei path_mode STRIP/COPY den vollen Pfad (mit Benutzernamen) in die
    FBX. Zum Einbetten liest er das Bild über `img.filepath`, das bleibt unberührt.
    """
    name = os.path.basename(bpy.path.abspath(img.filepath))
    return name, name


def export_fbx(path: Path, objs, anim: bool = False) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    write_palette_png(path.parent / check_fbx.TEXTURE_NAME)
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    original_vid_path = export_fbx_bin._gen_vid_path
    export_fbx_bin._gen_vid_path = _relative_vid_path
    try:
        _run_fbx_export(path, anim)
    finally:
        export_fbx_bin._gen_vid_path = original_vid_path


def _run_fbx_export(path: Path, anim: bool) -> None:
    bpy.ops.export_scene.fbx(
        filepath=str(path),
        use_selection=True,
        object_types={"ARMATURE", "MESH"},
        apply_unit_scale=False,
        apply_scale_options="FBX_SCALE_NONE",
        global_scale=FBX_GLOBAL_SCALE,
        axis_forward="-Z",
        axis_up="Y",
        use_mesh_modifiers=True,
        mesh_smooth_type="FACE",
        add_leaf_bones=False,
        primary_bone_axis="Y",
        secondary_bone_axis="X",
        use_armature_deform_only=True,
        path_mode="COPY",
        embed_textures=True,
        bake_anim=anim,
        bake_anim_use_all_bones=True,
        bake_anim_use_nla_strips=False,
        bake_anim_use_all_actions=False,
        bake_anim_force_startend_keying=True,
        bake_anim_simplify_factor=0.0,
        bake_anim_step=1.0,
    )


def render_preview(path: Path, objs, size: int = 384, view=(1.0, 1.5, 0.8)) -> None:
    """Workbench-Vorschau (ohne GPU): Dreiviertelansicht von vorn rechts, Boden als Bezug."""
    sc = bpy.context.scene
    mn, mx = world_bounds(objs)
    center = (mn + mx) / 2
    dim = max((mx - mn).x, (mx - mn).y, (mx - mn).z, 1.0)
    # Bodenplatte nur für die Vorschau
    ground_mat = bpy.data.materials.new("PreviewGround")
    ground_mat.diffuse_color = (0.62, 0.72, 0.5, 1.0)
    ground_size = dim * 2.2
    bpy.ops.mesh.primitive_plane_add(size=ground_size, location=(center.x, center.y, min(mn.z, 0.0) - 0.02))
    ground = bpy.context.active_object
    ground.data.materials.append(ground_mat)
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.type = "ORTHO"
    cam_data.ortho_scale = dim * 1.7
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    sc.collection.objects.link(cam)
    direction = Vector(view).normalized()
    cam.location = center + direction * dim * 4
    cam.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    sc.camera = cam
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.render.resolution_x = size
    sc.render.resolution_y = size
    sc.render.image_settings.file_format = "PNG"
    sc.render.film_transparent = False
    sc.view_settings.view_transform = "Standard"
    sh = sc.display.shading
    sh.light = "STUDIO"
    sh.color_type = "TEXTURE"
    sh.show_shadows = True
    sh.show_cavity = False
    world = bpy.data.worlds.new("PreviewWorld")
    world.color = (0.82, 0.9, 0.95)
    sc.world = world
    sc.render.filepath = str(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ground)  # sonst läge beim nächsten Bild eine zweite Platte deckungsgleich


def update_manifest(out_dir: Path, key: str, entry: dict) -> None:
    mpath = out_dir / "manifest.json"
    data = {}
    if mpath.exists():
        data = json.loads(mpath.read_text(encoding="utf-8"))
    data[key] = entry
    ordered = {k: data[k] for k in sorted(data)}
    mpath.write_text(json.dumps(ordered, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def ensure_palette(out_dir: Path) -> Path:
    p = out_dir / "forest_palette.png"
    write_palette_png(p)
    return p


def report(name: str, measured: dict, errors: list[str]) -> None:
    status = "OK " if not errors else "FEHLER"
    print(
        f"[{status}] {name}: {measured['tris']} Dreiecke, "
        f"{measured['sizeStuds'][0]} x {measured['sizeStuds'][1]} x {measured['sizeStuds'][2]} Studs (B x H x T), "
        f"Unterkante {measured['minY']}, Knochen {measured['bones']}"
    )
    for e in errors:
        print(f"      -> {e}")


def finish_failures(failures: list[str]) -> None:
    if failures:
        print("PRÜFUNG FEHLGESCHLAGEN: " + ", ".join(failures))
        sys.exit(1)


# --------------------------------------------------------------------------------------
# Ablauf je Asset
# --------------------------------------------------------------------------------------
def run_kit_asset(args: Args, name: str, parts: dict, limits: dict, subdir: str = "kit") -> str | None:
    """Baut ein statisches Kit-Modell. `parts` = {Objektname: Mesher}. Mehrere Teile ergeben beim Import
    in Studio ein Model mit mehreren MeshParts (z. B. Rahmen und Leuchtfläche). Gibt Fehlertext oder None."""
    reset_scene()
    out = args.out / subdir
    pal = ensure_palette(args.out)
    mat = make_material(pal)
    # Pivot: Mitte der Grundfläche, Unterkante auf `bottom` (alle Teile gemeinsam)
    mins = [m.bounds()[0] for m in parts.values()]
    maxs = [m.bounds()[1] for m in parts.values()]
    mn = [min(v[k] for v in mins) for k in range(3)]
    mx = [max(v[k] for v in maxs) for k in range(3)]
    bottom = limits.get("bottom", 0.0)
    off = (
        0.0 if limits.get("off_center") else -(mn[0] + mx[0]) / 2,
        0.0 if limits.get("off_center") else -(mn[1] + mx[1]) / 2,
        bottom - mn[2],
    )
    objs = []
    for oname, m in parts.items():
        m.translate(off)
        objs.append(m.to_object(oname, mat))
    measured, errors = check_asset(name, objs, None, limits, "kit")
    report(name, measured, errors)
    if errors:
        return f"{name}: " + "; ".join(errors)
    export_fbx(out / f"{name}.fbx", objs)
    errors = check_fbx.check(out / f"{name}.fbx", measured["sizeStuds"])
    if errors:
        return f"{name}: " + "; ".join(errors)
    if args.preview:
        render_preview(out / f"{name}.png", objs, 320)
        if limits.get("open_hides"):
            for o in objs:
                o.hide_render = o.name in limits["open_hides"]
            render_preview(out / f"{name}_offen.png", objs, 320)
    update_manifest(
        args.out,
        f"{subdir}/{name}",
        {**measured, "budget": limits["tris"], "parts": list(parts), "files": [f"{subdir}/{name}.fbx"]},
    )
    return None


def run_creature(
    args: Args,
    folder: str,
    name: str,
    mesher: Mesher,
    rig: Rig,
    clips: list,
    limits: dict,
    subdir: str = "enemies",
) -> str | None:
    """Baut Mesh + Rig, prüft, exportiert `<Name>.fbx` (Bindepose) und `<Name>_<Clip>.fbx` je Animation."""
    reset_scene()
    out = args.out / subdir / folder
    pal = ensure_palette(args.out)
    mat = make_material(pal)
    rig_obj = rig.build()
    mesh_obj = mesher.to_object(name, mat)
    bind(mesh_obj, rig_obj)
    measured, errors = check_asset(name, [mesh_obj], rig_obj, limits, "creature")
    unweighted = [
        v.index for v in mesh_obj.data.vertices if not any(g.weight > 0 for g in v.groups)
    ]
    if unweighted:
        errors.append(f"{len(unweighted)} Eckpunkte ohne Knochengewicht")
    report(name, measured, errors)
    if errors:
        return f"{name}: " + "; ".join(errors)
    files = []
    if args.clips is None:
        export_fbx(out / f"{name}.fbx", [rig_obj, mesh_obj])
        files.append(f"{subdir}/{folder}/{name}.fbx")
    else:
        clips = [c for c in clips if c.name in args.clips]
    for clip in clips:
        apply_clip(rig_obj, clip)
        export_fbx(out / f"{name}_{clip.name}.fbx", [rig_obj, mesh_obj], anim=True)
        files.append(f"{subdir}/{folder}/{name}_{clip.name}.fbx")
        print(f"      Animation {clip.name}: {clip.frames} Bilder bei {FPS} fps, Schleife={clip.loop}")
    for f in files:
        errors += [f"{f}: {e}" for e in check_fbx.check(args.out / f, measured["sizeStuds"])]
    if errors:
        return f"{name}: " + "; ".join(errors)
    if args.clips is not None:
        return None
    clear_pose(rig_obj)
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    if args.preview:
        render_preview(out / f"{name}.png", [mesh_obj], 384 if limits["tris"] < 3000 else 512)
    update_manifest(
        args.out,
        f"{subdir}/{name}",
        {
            **measured,
            "budget": limits["tris"],
            "bonesList": rig.names(),
            "clips": {c.name: {"frames": c.frames, "fps": FPS, "loop": c.loop} for c in clips},
            "files": files,
        },
    )
    return None

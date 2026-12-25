"""Prüft FBX-Dateien direkt auf Dateiebene, ohne Blender-Import (T-0048).

Ein Re-Import in Blender gleicht die FBX-Einheit selbst aus und verdeckt Maßstabsfehler. Dieses Modul liest
die Binärdatei: UnitScaleFactor, Knoten-Skalierung, Rohkoordinaten, Knochen, Animationskurven, Texturpfade.

Aufruf (aus der Projektwurzel, ohne Zusatzbibliotheken):
    .venv/Scripts/python tools/art/blender/check_fbx.py [Modellordner]
"""

import json
import math
import struct
import sys
import zlib
from pathlib import Path

UNIT_SCALE_FACTOR = 1.0  # FBX-Einheit je Stud; siehe export_fbx in common.py
SCALE_TOLERANCE = 1e-4
SIZE_TOLERANCE = 0.01  # Studs; manifest.json ist auf 2 Stellen gerundet
TEXTURE_NAME = "forest_palette.png"
LOOP_TOLERANCE = 0.01  # Grad bzw. Studs zwischen erstem und letztem Schlüssel


# ------------------------------------------------------------------ Binärformat
def parse(path: Path):
    data = path.read_bytes()
    if not data.startswith(b"Kaydara FBX Binary"):
        raise ValueError(f"{path}: keine binäre FBX")
    version = struct.unpack_from("<I", data, 23)[0]
    head = "<QQQ" if version >= 7500 else "<III"
    scalar = {b"Y": "<h", b"C": "<?", b"I": "<i", b"F": "<f", b"D": "<d", b"L": "<q"}
    array = {b"f": "f", b"d": "d", b"l": "q", b"i": "i", b"b": "b"}

    def node(pos):
        end, count, _ = struct.unpack_from(head, data, pos)
        pos += struct.calcsize(head)
        length = data[pos]
        name = data[pos + 1 : pos + 1 + length].decode("ascii")
        pos += 1 + length
        if end == 0:
            return None, pos
        props = []
        for _i in range(count):
            t = data[pos : pos + 1]
            pos += 1
            if t in scalar:
                props.append(struct.unpack_from(scalar[t], data, pos)[0])
                pos += struct.calcsize(scalar[t])
            elif t in array:
                n, enc, size = struct.unpack_from("<III", data, pos)
                raw = data[pos + 12 : pos + 12 + size]
                pos += 12 + size
                if enc:
                    raw = zlib.decompress(raw)
                props.append(struct.unpack(f"<{n}{array[t]}", raw))
            else:  # S, R
                n = struct.unpack_from("<I", data, pos)[0]
                props.append(data[pos + 4 : pos + 4 + n])
                pos += 4 + n
        children = []
        while pos < end:
            child, pos = node(pos)
            if child is None:
                break
            children.append(child)
        return (name, props, children), end

    top, pos = [], 27
    while True:
        item, pos = node(pos)
        if item is None:
            return top
        top.append(item)


def _find(nodes, name):
    return [n for n in nodes if n[0] == name]


def _props70(n) -> dict:
    out = {}
    for block in _find(n[2], "Properties70"):
        for p in block[2]:
            out[p[1][0].decode()] = p[1][4:]
    return out


# ------------------------------------------------------------------ Matrizen (Zeilen x Spalten)
def _mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def _diag(x, y, z):
    return [[x, 0, 0, 0], [0, y, 0, 0], [0, 0, z, 0], [0, 0, 0, 1]]


def _trans(v):
    m = _diag(1, 1, 1)
    for i in range(3):
        m[i][3] = v[i]
    return m


def _rot(deg):
    """FBX-Standardreihenfolge XYZ: R = Rz * Ry * Rx."""
    out = _diag(1, 1, 1)
    for axis in (2, 1, 0):
        a = math.radians(deg[axis])
        c, s = math.cos(a), math.sin(a)
        i, j = (axis + 1) % 3, (axis + 2) % 3
        m = _diag(1, 1, 1)
        m[i][i], m[i][j], m[j][i], m[j][j] = c, -s, s, c
        out = _mul(out, m)
    return out


# ------------------------------------------------------------------ Flächenrichtung
def _shells(points, indices) -> list[dict]:
    """Zerlegt ein Mesh in zusammenhängende Teile (gemeinsame Eckpunkte) und misst je Teil die Richtung.

    Roblox zeigt nur Vorderseiten. Ein Teil ist richtig herum, wenn es geschlossen ist, benachbarte Flächen
    jede gemeinsame Kante gegenläufig durchlaufen und das Volumen mit Vorzeichen positiv ist. Selbstdurch-
    dringungen innerhalb eines Teils (verdrehte Spitzen) erkennt diese Prüfung nicht.
    """
    polygons, current = [], []
    for i in indices:
        current.append(i if i >= 0 else ~i)  # der letzte Index eines Vielecks ist bitweise negiert
        if i < 0:
            polygons.append(current)
            current = []

    root = list(range(len(points)))

    def find(i):
        while root[i] != i:
            root[i] = root[root[i]]
            i = root[i]
        return i

    for p in polygons:
        for i in p[1:]:
            root[find(i)] = find(p[0])
    groups: dict = {}
    for p in polygons:
        groups.setdefault(find(p[0]), []).append(p)

    out = []
    for faces in groups.values():
        used = sorted({i for p in faces for i in p})
        center = [sum(points[i][k] for i in used) / len(used) for k in range(3)]
        edges: dict = {}
        volume = 0.0
        for p in faces:
            for a, b in zip(p, p[1:] + p[:1]):
                edges.setdefault((min(a, b), max(a, b)), []).append(a < b)
            a = [points[p[0]][k] - center[k] for k in range(3)]
            for j in range(1, len(p) - 1):
                b = [points[p[j]][k] - center[k] for k in range(3)]
                c = [points[p[j + 1]][k] - center[k] for k in range(3)]
                volume += (
                    a[0] * (b[1] * c[2] - b[2] * c[1])
                    + a[1] * (b[2] * c[0] - b[0] * c[2])
                    + a[2] * (b[0] * c[1] - b[1] * c[0])
                ) / 6
        out.append(
            {
                "faces": len(faces),
                "height": (min(points[i][1] for i in used), max(points[i][1] for i in used)),
                "volume": volume,
                "openEdges": sum(1 for e in edges.values() if len(e) != 2),
                "flippedEdges": sum(1 for e in edges.values() if len(e) == 2 and e[0] == e[1]),
            }
        )
    return out


def facing_errors(shells) -> list[str]:
    errors = []
    for name, s in shells:
        where = f"{name}, Teil mit {s['faces']} Flächen, Höhe {s['height'][0]:.2f} bis {s['height'][1]:.2f}"
        if s["openEdges"]:
            errors.append(f"Fläche fehlt oder Teil offen ({where}): {s['openEdges']} offene Kanten")
        if s["flippedEdges"]:
            errors.append(f"Einzelne Flächen verdreht ({where}): {s['flippedEdges']} Kanten")
        if s["volume"] <= 0:
            errors.append(f"Flächen zeigen nach innen ({where}): Volumen {s['volume']:.3f}")
    return errors


# ------------------------------------------------------------------ Auswertung
def inspect(path: Path) -> dict:
    top = parse(path)
    settings = _props70(_find(top, "GlobalSettings")[0])
    objects = _find(top, "Objects")[0][2]
    by_id = {n[1][0]: n for n in objects}
    links = [c[1] for c in _find(top, "Connections")[0][2]]
    parent = {}
    for c in links:
        if c[0] == b"OO" and c[1] in by_id and by_id[c[1]][0] == "Model":
            if c[2] == 0 or by_id.get(c[2], ("",))[0] == "Model":
                parent[c[1]] = c[2]

    def local(n):
        p = _props70(n)
        m = _trans(p.get("Lcl Translation", (0, 0, 0)))
        m = _mul(m, _rot(p.get("PreRotation", (0, 0, 0))))
        m = _mul(m, _rot(p.get("Lcl Rotation", (0, 0, 0))))
        return _mul(m, _diag(*p.get("Lcl Scaling", (1, 1, 1))))

    def world(mid):
        m = _diag(1, 1, 1)
        while mid in by_id:
            m = _mul(local(by_id[mid]), m)
            mid = parent.get(mid, 0)
        return m

    mn, mx = [1e30] * 3, [-1e30] * 3
    shells = []
    for c in links:
        if c[0] != b"OO" or c[1] not in by_id or by_id[c[1]][0] != "Geometry":
            continue
        verts = _find(by_id[c[1]][2], "Vertices")[0][1][0]
        m = world(c[2])
        points = []
        for i in range(0, len(verts), 3):
            v = verts[i : i + 3]
            point = [sum(m[k][j] * v[j] for j in range(3)) + m[k][3] for k in range(3)]
            points.append(point)
            for k in range(3):
                mn[k], mx[k] = min(mn[k], point[k]), max(mx[k], point[k])
        indices = _find(by_id[c[1]][2], "PolygonVertexIndex")[0][1][0]
        name = by_id[c[2]][1][1].split(b"\x00")[0].decode()
        shells += [(name, s) for s in _shells(points, indices)]

    models = [n for n in objects if n[0] == "Model"]
    scales = [s for n in models for s in _props70(n).get("Lcl Scaling", (1.0, 1.0, 1.0))]
    # Knochen: Name -> (Lcl Translation, Länge des Versatzes zum Elternknochen)
    bones = {}
    for n in models:
        if n[1][2] == b"LimbNode":
            name = n[1][1].split(b"\x00")[0].decode()
            t = _props70(n).get("Lcl Translation", (0.0, 0.0, 0.0))
            bones[name] = (tuple(t), math.sqrt(sum(x * x for x in t)))

    # Animationskurven je Kanal ("T", "R", "S") und Knochen
    curves: dict = {}
    for c in links:
        if c[0] == b"OP" and by_id.get(c[1], ("",))[0] == "AnimationCurveNode" and c[2] in by_id:
            channel = c[3].decode()[4]  # "Lcl Translation" -> T
            name = by_id[c[2]][1][1].split(b"\x00")[0].decode()
            values = {}
            for d in links:
                if d[0] == b"OP" and d[2] == c[1]:
                    keys = _find(by_id[d[1]][2], "KeyValueFloat")[0][1][0]
                    values[d[3].decode()[-1]] = keys
            curves[(channel, name)] = values

    # Skin-Cluster: Skalierung der Bindematrizen (Spaltenlängen)
    cluster_scales = []
    for n in objects:
        if n[0] == "Deformer":
            for key in ("Transform", "TransformLink"):
                for m in _find(n[2], key):
                    v = m[1][0]
                    cluster_scales += [math.sqrt(sum(v[col * 4 + i] ** 2 for i in range(3))) for col in range(3)]

    textures, embedded = [], 0
    for n in objects:
        if n[0] in ("Video", "Texture"):
            for child in n[2]:
                if child[0] in ("Filename", "FileName", "RelativeFilename"):
                    textures.append(child[1][0].decode("utf-8"))
                if child[0] == "Content" and child[1]:
                    embedded += len(child[1][0])
            if "Path" in _props70(n):
                textures.append(_props70(n)["Path"][0].decode("utf-8"))

    return {
        "unitScale": settings["UnitScaleFactor"][0],
        # je zusammenhängendem Teil: (Objektname, Messwerte aus _shells)
        "shells": shells,
        # Effektive Größe in FBX-Einheiten (Knotenkette angewendet), Reihenfolge B x H x T
        "size": [mx[k] - mn[k] for k in range(3)],
        "nodeScale": (min(scales), max(scales)),
        "clusterScale": (min(cluster_scales), max(cluster_scales)) if cluster_scales else None,
        "bones": bones,
        "curves": curves,
        "textures": textures,
        "embeddedBytes": embedded,
    }


def check(path: Path, size_studs, loop: bool = False) -> list[str]:
    """Gibt die Liste der Verstöße zurück (leer = in Ordnung). `loop`: Kurven müssen sich schließen."""
    r = inspect(path)
    errors = facing_errors(r["shells"])
    if loop:
        if not r["curves"]:
            errors.append("Schleife ohne Animationskurven")
        for (channel, bone), values in r["curves"].items():
            for axis, keys in values.items():
                gap = keys[-1] - keys[0]
                if channel == "R":  # Grad: eine volle Umdrehung ist dieselbe Lage
                    gap = (gap + 180) % 360 - 180
                if abs(gap) > LOOP_TOLERANCE:
                    errors.append(f"Schleife offen: {bone} {channel}.{axis} um {gap:.3f}")
    if abs(r["unitScale"] - UNIT_SCALE_FACTOR) > SCALE_TOLERANCE:
        errors.append(f"UnitScaleFactor {r['unitScale']} statt {UNIT_SCALE_FACTOR}")
    if any(abs(s - 1.0) > SCALE_TOLERANCE for s in r["nodeScale"]):
        errors.append(f"Knoten-Skalierung {r['nodeScale']} statt 1")
    if r["clusterScale"] and any(abs(s - 1.0) > SCALE_TOLERANCE for s in r["clusterScale"]):
        errors.append(f"Skalierung der Bindematrizen {r['clusterScale']} statt 1")
    for (channel, bone), values in r["curves"].items():
        if channel == "S" and any(abs(v - 1.0) > SCALE_TOLERANCE for c in values.values() for v in c):
            errors.append(f"Skalierungskurve auf {bone} ungleich 1")
    if any(abs(a - b) > SIZE_TOLERANCE for a, b in zip(r["size"], size_studs)):
        errors.append("Größe " + " x ".join(f"{v:.2f}" for v in r["size"]) + f" statt {size_studs}")
    if not r["embeddedBytes"]:
        errors.append("Textur nicht eingebettet")
    if any(t != TEXTURE_NAME for t in r["textures"]):
        errors.append(f"Texturverweis mit Pfad: {sorted(set(r['textures']))}")
    if not (path.parent / TEXTURE_NAME).is_file():
        errors.append(f"{TEXTURE_NAME} fehlt neben der FBX")
    return errors


def main() -> None:
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[3] / "assets" / "models"
    manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
    listed = {f: entry["sizeStuds"] for entry in manifest.values() for f in entry["files"]}
    on_disk = {p.relative_to(root).as_posix() for p in root.rglob("*.fbx")}
    failures = [f"{f}: nicht im Manifest" for f in sorted(on_disk - set(listed))]
    failures += [f"{f}: Datei fehlt" for f in sorted(set(listed) - on_disk)]
    loops = {
        f
        for entry in manifest.values()
        for clip, info in entry.get("clips", {}).items()
        if info["loop"]
        for f in entry["files"]
        if f.endswith(f"_{clip}.fbx")
    }
    for f in sorted(on_disk & set(listed)):
        failures += [f"{f}: {e}" for e in check(root / f, listed[f], f in loops)]
    print(f"{len(on_disk)} FBX geprüft, {len(failures)} Verstöße")
    for line in failures:
        print("  " + line)
    sys.exit(1 if failures else 0)


if __name__ == "__main__":
    main()

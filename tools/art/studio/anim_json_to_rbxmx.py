"""Wandelt assets/models/anims/*.json in KeyframeSequence-Dateien (.rbxmx) für den Animation-Upload um.

Aufruf: .venv/Scripts/python tools/art/studio/anim_json_to_rbxmx.py [Namensanfang]
Ausgabe: assets/models/anims/upload/<Name>_<clip>.rbxmx
"""
import json
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parents[3]
SRC = ROOT / "assets/models/anims"
OUT = SRC / "upload"
PRIORITY = {"Idle": 0, "Movement": 1, "Action": 2}
IDENTITY = [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1]
TAGS = ["X", "Y", "Z", "R00", "R01", "R02", "R10", "R11", "R12", "R20", "R21", "R22"]


def orthonormal(v):
    """Gerundete Drehmatrix wieder rechtwinklig machen."""
    u, _, vt = np.linalg.svd(np.array(v[3:], float).reshape(3, 3))
    r = u @ vt
    assert np.linalg.det(r) > 0, "gespiegelte Pose"
    return list(v[:3]) + list(r.flatten())


class Writer:
    def __init__(self):
        self.parts, self.count = [], 0

    def open(self, cls, props):
        self.count += 1
        self.parts.append(f'<Item class="{cls}" referent="R{self.count}"><Properties>{props}</Properties>')

    def close(self):
        self.parts.append("</Item>")


def convert(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    children = {}
    for bone, parent in data["bones"].items():
        children.setdefault(parent, []).append(bone)
    w = Writer()
    name = lambda n: f'<string name="Name">{n}</string>'
    w.open("KeyframeSequence", name(data["name"]) + f'<bool name="Loop">{str(data["loop"]).lower()}</bool>'
           f'<token name="Priority">{PRIORITY[data["priority"]]}</token>')

    def pose(bone, values):
        comps = orthonormal(values.get(bone, IDENTITY))
        cf = "".join(f"<{t}>{c:.7g}</{t}>" for t, c in zip(TAGS, comps))
        w.open("Pose", name(bone) + f'<CoordinateFrame name="CFrame">{cf}</CoordinateFrame><float name="Weight">1</float>')
        for child in sorted(children.get(bone, [])):
            pose(child, values)
        w.close()

    hit_placed = data.get("hit") is None
    for frame in data["frames"]:
        w.open("Keyframe", name("Keyframe") + f'<float name="Time">{frame["t"]}</float>')
        if data.get("hit") is not None and abs(frame["t"] - data["hit"]) < 0.001:
            w.open("KeyframeMarker", name("Hit") + '<string name="Value"></string>')
            w.close()
            hit_placed = True
        pose(data["rig"], frame["p"])
        w.close()
    w.close()
    assert hit_placed, f"{path.name}: kein Keyframe zur Trefferzeit"
    out = OUT / (path.stem + ".rbxmx")
    out.write_text('<roblox version="4">' + "".join(w.parts) + "</roblox>\n", encoding="utf-8", newline="\n")
    return out


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    prefix = sys.argv[1] if len(sys.argv) > 1 else ""
    files = [convert(p) for p in sorted(SRC.glob(prefix + "*.json"))]
    print(f"{len(files)} Dateien, größte {max(f.stat().st_size for f in files) // 1024} KB")

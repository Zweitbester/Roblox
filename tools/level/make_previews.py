"""Uebersichtsbild je Wald-Ebene nach design/levels/preview/ (T-0063): Gelaende und farbige Gegner-Spawns.

Aufruf:  .venv/Scripts/python tools/level/make_previews.py
"""

import json
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "design" / "levels" / "preview"
CELL = 10
LEGEND = 190

GROUND = {
    ".": (126, 158, 90), "#": (90, 62, 42), "~": (70, 140, 190), "1": (170, 160, 112), "2": (188, 176, 134),
    "3": (206, 194, 160), "P": (255, 255, 255), "R": (255, 180, 240), "W": (120, 255, 255), "<": (30, 30, 30),
    ">": (30, 30, 30), "O": (190, 120, 255), "T": (190, 120, 255), "B": (165, 140, 110), "H": (196, 150, 90),
    "G": (240, 220, 80), "M": (126, 158, 90),
}
SPECIES = {
    "dornenhase": (255, 255, 255), "wurzelkriecher": (110, 60, 20), "waldraeuber": (220, 30, 30),
    "grauwolf": (110, 110, 120), "sporling": (255, 130, 200), "hornkeiler": (255, 140, 0),
    "baumhexe": (150, 40, 200), "nachtkauz": (30, 40, 140), "rindenwaechter": (20, 90, 30),
    "gluehwisp": (255, 250, 60),
}


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    monsters = json.loads((ROOT / "data/world/layerMonsters.json").read_text(encoding="utf-8"))["layers"]
    layers = json.loads((ROOT / "data/world/layers.json").read_text(encoding="utf-8"))["layers"]
    for entry in layers:
        grid = (ROOT / "data/levels" / f"{entry['level']}.txt").read_text(encoding="utf-8").rstrip("\n").split("\n")
        data = monsters[str(entry["layer"])]
        size = len(grid) * CELL
        image = Image.new("RGB", (size + LEGEND, size), (245, 242, 232))
        draw = ImageDraw.Draw(image)
        border = len(grid) - 1
        for y, line in enumerate(grid):
            for x, ch in enumerate(line):
                box = (x * CELL, y * CELL, x * CELL + CELL - 1, y * CELL + CELL - 1)
                inner = 0 < x < border and 0 < y < border
                draw.rectangle(box, fill=GROUND[ch] if ch != "#" else GROUND["."] if inner else GROUND["#"])
                if ch == "#" and inner:
                    # Wand: Feld mit Nachbarwand, Baum: einzeln stehend
                    near = any(grid[y + dy][x + dx] == "#" for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))
                    if near:
                        draw.rectangle(box, fill=GROUND["#"])
                    else:
                        draw.ellipse(box, fill=(40, 90, 45))
        used: list[str] = []
        for zone in data["zones"]:
            x, y = zone["c0"] - 1, zone["r0"] - 1
            name = zone["species"][0]
            for hort in data["hort"]:
                if hort["c0"] <= x + 1 <= hort["c1"] and hort["r0"] <= y + 1 <= hort["r1"] and data["hortSpecies"]:
                    name = data["hortSpecies"][0]
            used.append(name)
            draw.ellipse((x * CELL - 2, y * CELL - 2, x * CELL + CELL + 1, y * CELL + CELL + 1), fill=SPECIES[name], outline=(0, 0, 0))
        draw.text((size + 10, 10), f"Ebene {entry['layer']}: {entry['level']}", fill=(0, 0, 0))
        row = 34
        for name in sorted(set(used)):
            draw.ellipse((size + 10, row, size + 22, row + 12), fill=SPECIES[name], outline=(0, 0, 0))
            draw.text((size + 28, row), f"{name} ({used.count(name)})", fill=(0, 0, 0))
            row += 18
        row += 12
        for ch, label in (("#", "Wand"), (".", "Boden"), ("1", "Stufe 1-3"), ("~", "Wasser"), ("H", "Hort"), ("G", "Sammelstelle"),
                          ("P", "Start"), ("R", "Rueckkehrpunkt"), ("W", "Wegstein"), ("<", "Ausgang")):
            draw.rectangle((size + 10, row, size + 22, row + 12), fill=GROUND[ch], outline=(0, 0, 0))
            draw.text((size + 28, row), label, fill=(0, 0, 0))
            row += 18
        draw.ellipse((size + 10, row, size + 22, row + 12), fill=(40, 90, 45))
        draw.text((size + 28, row), "Baum (nur Stamm sperrt)", fill=(0, 0, 0))
        image.save(OUT / f"{entry['level']}.png")
        print("geschrieben:", entry["level"] + ".png")


if __name__ == "__main__":
    main()

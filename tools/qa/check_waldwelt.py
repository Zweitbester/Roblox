"""Statische Pruefung der Wald-Daten fuer den Playtest (T-0032). Aufruf: C:/Python315/python.exe tools/qa/check_waldwelt.py
Prueft: (1) Lokalisierung de/en vollstaendig und gleiche Platzhalter, (2) layerMonsters.json: jedes M in einer Zone,
Arten bekannt, Zonen-Anzahl <= M-Felder, (3) layerNpcs.json: Ids bekannt, Felder frei, nur Ebene 1."""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CELL = 8
problems: list[str] = []
notes: list[str] = []


def load(rel: str):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


# (1) Lokalisierung
keys = 0
for f in sorted((ROOT / "data/localization").glob("*.json")):
    for k, v in json.loads(f.read_text(encoding="utf-8")).items():
        keys += 1
        if not isinstance(v, dict) or not str(v.get("de", "")).strip() or not str(v.get("en", "")).strip():
            problems.append(f"{f.name}: {k} fehlt de oder en")
        elif set(re.findall(r"\{(\w+)\}", v["de"])) != set(re.findall(r"\{(\w+)\}", v["en"])):
            problems.append(f"{f.name}: {k} Platzhalter unterschiedlich")

# (2) Gegnerzonen
layers = load("data/world/layers.json")["layers"]
zones = load("data/world/layerMonsters.json")["layers"]
known = set(load("data/balance/forestMonsters.json")["monsters"].keys())
grids = {}
for entry in layers:
    n = entry["layer"]
    grid = (ROOT / "data/levels" / (entry["level"] + ".txt")).read_text(encoding="utf-8").rstrip("\n").split("\n")
    grids[n] = grid
    z = zones[str(n)]
    for s in z["zones"] + [{"species": z.get("hortSpecies", []), "count": 0, "c0": 0, "r0": 0, "c1": 0, "r1": 0}]:
        for sp in s["species"]:
            if sp not in known:
                problems.append(f"Ebene {n}: unbekannte Art {sp}")
    inzone = [0] * len(z["zones"])
    for r, line in enumerate(grid, 1):
        for c, ch in enumerate(line, 1):
            if ch != "M":
                continue
            hit = [i for i, s in enumerate(z["zones"]) if s["c0"] <= c <= s["c1"] and s["r0"] <= r <= s["r1"]]
            inhort = any(s["c0"] <= c <= s["c1"] and s["r0"] <= r <= s["r1"] for s in z.get("hort", []))
            if not hit and inhort:
                continue
            if not hit:
                problems.append(f"Ebene {n}: M ({c},{r}) liegt in keiner Gegnerzone")
            else:
                i = min(hit, key=lambda i: (z["zones"][i]["c1"] - z["zones"][i]["c0"] + 1) * (z["zones"][i]["r1"] - z["zones"][i]["r0"] + 1))
                inzone[i] += 1
    for i, s in enumerate(z["zones"]):
        if s["count"] > inzone[i]:  # nur Hinweis: SpawnService wertet count nicht aus
            notes.append(f"Ebene {n}: Zone {i} nennt count {s['count']}, hat {inzone[i]} M-Felder (kleinere Zone gewinnt)")

# (3) Haendler und Werkbaenke (layerNpcs.json): bekannte Ids, Feld frei (Lage/Abstaende prueft check_levels.py)
npcs = load("data/world/layerNpcs.json")
vendor_ids = set(load("data/balance/vendors.json")["vendors"].keys())
station_ids = set(load("data/balance/craftingMvp.json")["stations"].keys())
for n_str, entry in npcs["layers"].items():
    grid = grids[int(n_str)]
    for kind, known in (("vendors", vendor_ids), ("stations", station_ids)):
        for item in entry.get(kind, []):
            ch = grid[item["row"] - 1][item["column"] - 1]
            print(f"Ebene {n_str}: {item['id']} bei Feld {item['column']}/{item['row']} ist {ch!r}")
            if item["id"] not in known:
                problems.append(f"Ebene {n_str}: unbekannte Id {item['id']}")
            if ch != ".":
                problems.append(f"Ebene {n_str}: {item['id']} steht nicht auf freiem Boden (Feld {ch!r})")
extra = sorted(set(npcs["layers"]) - {str(e["layer"]) for e in layers})
if extra:
    problems.append(f"layerNpcs.json: Ebenen ohne Eintrag in layers.json: {extra}")
for n in range(2, 11):
    if str(n) in npcs["layers"]:
        problems.append(f"Ebene {n}: Haendler/Werkbaenke nicht vorgesehen (B-0003)")

print(f"{keys} Lokalisierungsschluessel geprueft")
for n in notes:
    print("Hinweis:", n)
if problems:
    print("PROBLEME:")
    for p in problems:
        print(" -", p)
    sys.exit(1)
print("Alles in Ordnung.")

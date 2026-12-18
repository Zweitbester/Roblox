"""Preise und Zutatenwerte der Schreiber-Waren (T-0013 Teil c).

Liest data/balance/{market,classes}.json und data/items/{materials,books}.json.
Aufruf:  python tools/balance/scribe_prices.py        (Tabellen fuer design/systems/scribe.md)
Als Modul: check_balance_data.py importiert die Funktionen.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def _load(rel: str) -> dict:
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


market = _load("data/balance/market.json")
classes = _load("data/balance/classes.json")
books = _load("data/items/books.json")

P = books["pricing"]
RAW = market["values"]["rawMaterial"]
INC = market["values"]["incomePerHour"]
UNIT = _load("data/items/materials.json")["processing"]["intermediateValueMultiplier"]


def half_up(x: float) -> int:
    return int(math.floor(x + 0.5 + 1e-9))


def income(level: float) -> float:
    return INC["base"] * INC["growth"] ** level


def raw_value(tier: int) -> float:
    return RAW["base"] * RAW["growth"] ** (RAW["exponentPerTheme"] * tier + RAW["exponentOffset"])


def inter_value(tier: int) -> float:
    return UNIT * raw_value(tier)


def blank_cost(name: str) -> float:
    b = books["blanks"][name]
    return sum(n * inter_value(b["materialTier"]) for n in b["inputs"].values())


def input_value(inputs: dict, tier: int) -> float:
    total = 0.0
    for k, n in inputs.items():
        total += n * (blank_cost(k) if k in books["blanks"] else inter_value(tier))
    return total


def start_share(class_rarity: str, quality: str) -> float:
    cap = classes["rarities"][class_rarity]["acquisitionCapBookAndTraining"]
    return min(cap, classes["books"]["startShareTable"][class_rarity][quality])


def knowledge_class(class_rarity: str, quality: str) -> float:
    r = classes["rarities"][class_rarity]
    hours = start_share(class_rarity, quality) * r["acquisitionNeedKp"] / P["kpPerHourAssumption"]
    return P["valueShareOfSavedTime"] * income(r["minLevelToLearn"]) * hours


def class_book(class_rarity: str, quality: str) -> tuple[float, float]:
    """(Grundwert, Zutatenwert)"""
    rec = books["writing"]["classBook"]["byClassRarity"][class_rarity]
    mats = input_value(rec["inputs"], rec["materialTier"])
    return P["materialMarkup"] * mats + knowledge_class(class_rarity, quality), mats


def skill_book(class_rarity: str, quality: str) -> tuple[float, float]:
    rec = books["writing"]["skillBook"]["byOwnerClassRarity"][class_rarity]
    mats = input_value(rec["inputs"], rec["materialTier"])
    return P["materialMarkup"] * mats + P["skillBookShareOfClassBook"] * knowledge_class(class_rarity, quality), mats


def marker_cap(fmt: str, quality: str) -> int:
    m = books["maps"]
    return math.ceil(m["formats"][fmt]["markerCap"] * m["markerCapShareByQuality"][quality] - 1e-9)


def map_value(layer: int, fmt: str, quality: str) -> tuple[float, float]:
    m = books["maps"]
    f = m["formats"][fmt]
    tier = math.ceil(layer / 10)
    mats = input_value(f["inputs"], tier)
    know = P["valueShareOfSavedTime"] * income(layer) * (m["exploreHoursPerLayer"] * f["areaShare"] + m["markerHours"] * marker_cap(fmt, quality))
    return P["materialMarkup"] * mats + know, mats


def city_map_price(layer: int) -> float:
    m = books["maps"]
    return P["valueShareOfSavedTime"] * income(layer) * m["exploreHoursPerLayer"]


def blank_price(name: str) -> float:
    return books["blanks"][name]["merchantMarkup"] * blank_cost(name)


if __name__ == "__main__":
    print("Leeres Buch: Herstellkosten %.1f, Haendlerpreis %d" % (blank_cost("emptyBook"), half_up(blank_price("emptyBook"))))
    print("Leere Karte: Herstellkosten %.1f, Haendlerpreis %d" % (blank_cost("mapBlank"), half_up(blank_price("mapBlank"))))
    print("\nKlassenbuch  Grundwert (Zutatenwert) je Buchqualitaet")
    for cr in ("common", "uncommon", "rare"):
        row = []
        for q in ("common", "uncommon", "rare", "epic"):
            v, m = class_book(cr, q)
            row.append("%s %d" % (q, half_up(v)))
        print(" ", cr, "Zutaten %.1f" % class_book(cr, "common")[1], "|", ", ".join(row), "| Anteil Zutaten bei gewoehnlich %.0f %%" % (100 * class_book(cr, "common")[1] / class_book(cr, "common")[0]))
    print("\nSkillbuch")
    for cr in ("common", "uncommon", "rare"):
        row = []
        for q in ("common", "uncommon", "rare", "epic"):
            v, m = skill_book(cr, q)
            row.append("%s %d" % (q, half_up(v)))
        print(" ", cr, "Zutaten %.1f" % skill_book(cr, "common")[1], "|", ", ".join(row), "| Anteil %.0f %%" % (100 * skill_book(cr, "common")[1] / skill_book(cr, "common")[0]))
    print("\nKarten (Ebene, Format, Qualitaet gewoehnlich / episch): Grundwert, Zutatenwert, Zutatenanteil bei gewoehnlich")
    for layer in (5, 15, 25, 35, 45, 55, 65, 75, 85, 95):
        out = []
        for fmt in ("small", "medium", "large"):
            vc, mc = map_value(layer, fmt, "common")
            ve, _ = map_value(layer, fmt, "epic")
            out.append("%s %d/%d (Z %d, %.0f %%)" % (fmt, half_up(vc), half_up(ve), half_up(mc), 100 * mc / vc))
        print(" Ebene", layer, "|", "; ".join(out), "| Stadtplan %d" % half_up(city_map_price(layer)))
    print("\nLehrerpreise Buchrezepte (2 x Grundwert gewoehnlich):")
    for cr in ("common", "uncommon", "rare"):
        print(" ", cr, "Klassenbuch", half_up(2 * class_book(cr, "common")[0]), "Skillbuch", half_up(2 * skill_book(cr, "common")[0]))
    print("Kartenrezepte (Thema, Rezeptstufe, Preis Mittel/gewoehnlich bei Ebene 10t-5):")
    for t in range(1, 11):
        print(" ", t, 5 * (t - 1) + 3, half_up(2 * map_value(10 * t - 5, "medium", "common")[0]))

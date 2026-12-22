"""Konsistenzpruefung der Balancing-Daten gegen die Spec-Tabellen (T-0009).

Nur Standardbibliothek. Aufruf:  python tools/balance/check_balance_data.py
Beendet mit Exit-Code 1, wenn eine Pruefung fehlschlaegt.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
DATA = ROOT / "data" / "balance"
errors: list[str] = []


def load(name: str) -> dict:
    return json.loads((DATA / f"{name}.json").read_text(encoding="utf-8"))


def check(cond: bool, msg: str) -> None:
    if not cond:
        errors.append(msg)


def half_up(x: float) -> int:
    return int(math.floor(x + 0.5 + 1e-9))


stats, prog, races, skills = load("stats"), load("progression"), load("races"), load("skills")
classes, bosses, market, crafting = load("classes"), load("bosses"), load("market"), load("crafting")

# --- stats / progression -----------------------------------------------------
pts = stats["pointsPerLevel"] * (stats["levelCap"] - 1) + stats["bonusPoints"]["amount"] * (
    stats["levelCap"] // stats["bonusPoints"]["everyLevels"]
)
check(pts == 228, f"Statpunkte bis Stufe 100: {pts} != 228")
xp = prog["xpToNextLevel"]
total = 0
by_level = {}
for lv in range(1, 100):
    need = round(xp["factor"] * lv ** xp["exponent"] / xp["roundTo"]) * xp["roundTo"]
    total += need
    by_level[lv] = (need, total)
for row in prog["referenceXpTable"]:
    need, tot = by_level[row["level"]]
    check(need == row["xpToNext"], f"XP Stufe {row['level']}: {need} != {row['xpToNext']}")
    check(abs(tot - row["xpTotal"]) / row["xpTotal"] < 0.02, f"XP gesamt Stufe {row['level']}: {tot} != {row['xpTotal']}")

# --- races -------------------------------------------------------------------
check(len(races["races"]) == 12, "Rassen != 12")
for rid, r in races["races"].items():
    s = sum(r["attributeBonus"].values())
    want = races["attributeBonusSumHuman"] if rid == "mensch" else races["attributeBonusSum"]
    check(s == want, f"Rasse {rid}: Bonus-Summe {s} != {want}")
    check(len(r["traits"]) == 2, f"Rasse {rid}: Merkmale != 2")

# --- skills ------------------------------------------------------------------
sk = skills["points"]
check(sk["perLevel"] * 99 + sk["bonusAmount"] * 10 + sk["fromSpecialQuests"] == sk["totalAtLevelCap"], "Skillpunkte != 119")
for bid, b in skills["branches"].items():
    check(len(b["skills"]) == 8, f"Zweig {bid}: Skills != 8")
    tiers = sorted(s["tier"] for s in b["skills"].values())
    check(tiers == [1, 1, 2, 2, 3, 3, 4, 4], f"Zweig {bid}: Tiers {tiers}")

# --- Skills: Gedaechtnispunkte, Rang-XP, Wut/Energie (T-0040, D-0026) -----------------------------
mem, ru, rs = skills["memory"], skills["rankUse"], load("skillCast")["resources"]
unlock = mem["unlockCostByTier"]
check(len(unlock) == len(skills["tiers"]) == 4, "Gedaechtnis: Kosten je Tier != 4 Eintraege")
for bid, b in skills["branches"].items():
    check(sum(unlock[s_["tier"] - 1] for s_ in b["skills"].values()) == mem["fullBranchCost"], f"Zweig {bid}: Gedaechtniskosten != fullBranchCost")
    check(b["resourceV2"] == rs["byBranch"][bid], f"Zweig {bid}: resourceV2 != resources.byBranch")
check(2 * mem["fullBranchCost"] <= sk["totalAtLevelCap"], "zwei Zweige voll nicht moeglich")
check(3 * mem["fullBranchCost"] > sk["totalAtLevelCap"] + 5, "drei Zweige voll moeglich")
check(
    [t["memoryInBranch"] for t in skills["tiers"]] == [sum(unlock[:i]) for i in range(4)],
    "tiers[].memoryInBranch != Summe der Kosten der niedrigeren Tiers (je Tier ein Skill)",
)
check(len(ru["xpToRank"]) == ru["maxRank"] and ru["xpToRank"][0] == 0, "xpToRank: Laenge/Start")
check(ru["maxRankWithoutAffinity"] <= ru["maxRank"] and ru["bonusRanks"] == sorted(ru["bonusRanks"]) and ru["bonusRanks"][-1] == ru["maxRank"], "rankUse: Rangobergrenzen/bonusRanks")
check(all(a < b_ for a, b_ in zip(ru["xpToRank"], ru["xpToRank"][1:])), "xpToRank nicht aufsteigend")
check(0 < ru["cooldownWeight"]["min"] <= ru["cooldownWeight"]["max"], "cooldownWeight min/max")
check(ru["enemy"]["zeroAtLevelDelta"] < ru["enemy"]["fullFromLevelDelta"] <= 0, "enemy: Stufenunterschiede")
check(ru["enemyBudgetXp"]["normal"] < ru["enemyBudgetXp"]["elite"] < ru["enemyBudgetXp"]["boss"], "enemyBudgetXp nicht aufsteigend")
check(rs["rage"]["gainBasicHit"] > 0 and rs["rage"]["max"] >= max(
    s_["cost"] for s_ in skills["branches"]["melee"]["skills"].values()
), "Wut: Hoechstwert unter den Skill-Kosten")
check(
    rs["energy"]["max"] == {k: stats["derived"]["stamina"][k] for k in ("base", "perConstitution", "perDexterity")},
    "resources.energy.max != stats.json derived.stamina",
)
# Rang-Boni (D-0027): jeder aktive Skill (Zweig und Klasse) hat genau einen Bonus je Bonus-Rang, anwendbar und definiert
import sys as _sys

_sys.path.insert(0, str(Path(__file__).resolve().parent))
import gen_skill_bonuses as _gen  # noqa: E402

_bonus = load("skillBonuses")
check(_bonus["bonusRanks"] == ru["bonusRanks"], "skillBonuses.bonusRanks != skills.json rankUse.bonusRanks")
_expected, _bonus_errors = _gen.build()
for _msg in _bonus_errors:
    check(False, f"Rang-Bonus: {_msg}")
check(_bonus["skills"] == _expected["skills"], "skillBonuses.json passt nicht zum Erzeuger (gen_skill_bonuses.py neu ausfuehren)")
check(_bonus["effects"] == _expected["effects"], "skillBonuses.json: Wirkungen weichen vom Erzeuger ab")
_active = {sid for sid, s_ in load("classSkills")["skills"].items() if s_["kind"] != "passive"} | {sid for b_ in skills["branches"].values() for sid in b_["skills"]}
check(set(_bonus["skills"]) == _active, "skillBonuses: Skill-Menge != aktive Skills")
for _sid, _list in _bonus["skills"].items():
    check(len(_list) == len(ru["bonusRanks"]) and len(set(_list)) == len(_list), f"skillBonuses {_sid}: Anzahl oder doppelte Wirkung")
for _eid, _e in _bonus["effects"].items():
    _vals = _e["values"]
    check(set(_vals) <= {str(r_) for r_ in ru["bonusRanks"]}, f"Wirkung {_eid}: Rang ausserhalb bonusRanks")
    _nums = [next(iter(_vals[k_].values())) for k_ in sorted(_vals, key=int) if isinstance(next(iter(_vals[k_].values())), (int, float))]
    check(all(abs(a_) <= abs(b_) for a_, b_ in zip(_nums, _nums[1:])), f"Wirkung {_eid}: Werte wachsen nicht mit dem Rang")
check(skills["rankUse"]["classSkills"]["maxRankByAccess"]["main"] == ru["maxRank"], "Klassen-Skill Hauptklasse: Obergrenze != maxRank")
_cs = load("classSkills")["skills"]
check(
    all(s_["cost"] <= rs["rage"]["max"] for s_ in _cs.values() if s_["branch"] == "melee"),
    "Klassen-Skill (Nahkampf) kostet mehr Wut als der Hoechstwert",
)
check(
    all(s_["cost"] <= rs["energy"]["max"]["base"] for s_ in _cs.values() if s_["branch"] == "ranged"),
    "Klassen-Skill (Fernkampf) kostet mehr Energie als der Mindest-Hoechstwert",
)

# --- bosses ------------------------------------------------------------------
sc = bosses["scaling"]


def monster_lp(level: int) -> float:
    m = stats["monster"]["hp"]
    return m["base"] + m["perLevel"] * level + m["perLevelSquared"] * level**2


for n, want_me in ((1, 84), (2, 133), (3, 174), (4, 210), (5, 243), (8, 332), (10, 384), (15, 502), (20, 607)):
    me = sc["bossTypes"]["theme"]["lpMonsterEquivalentsAtReference"] * (n / sc["referenceGroup"]) ** sc["lpExponent"]
    check(abs(me - want_me) <= 1, f"Boss n={n}: {me:.1f} != {want_me}")
check(round(210 * 0.25**0.66 * monster_lp(50)) == 82430 or abs(210 * 0.25**0.66 * monster_lp(50) - 82430) < 50, "Boss-LP solo Stufe 50")
check(bosses["participation"]["raidMax"] == 20, "Raid != 20")
hours = [t["respawnHours"] for t in bosses["themes"]]
check(hours == [8, 8, 12, 12, 16, 16, 24, 24, 48, 48], f"Respawn {hours}")
check([t["bossLayer"] for t in bosses["themes"]] == list(range(10, 101, 10)), "Boss-Ebenen")

# --- market ------------------------------------------------------------------
v = market["values"]
for lvl, income, item, raw_t, raw in ((10, 65, 24, 1, 4), (30, 173, 65, 3, 10), (50, 459, 172, 5, 27), (70, 1217, 456, 7, 72), (100, 5260, 1973, 10, 309)):
    check(round(v["incomePerHour"]["base"] * v["incomePerHour"]["growth"] ** lvl) == income, f"Einnahmen Stufe {lvl}")
    check(round(v["item"]["base"] * v["item"]["growth"] ** lvl) == item, f"Item Stufe {lvl}")
    e = v["rawMaterial"]["exponentPerTheme"] * raw_t + v["rawMaterial"]["exponentOffset"]
    check(round(v["rawMaterial"]["base"] * v["rawMaterial"]["growth"] ** e) == raw, f"Rohstoff t={raw_t}")
econ = market["economy"]
check(abs(sum(econ["sources"].values()) - 1.0) < 1e-9, "Quellen != 100 %")
check(abs(sum(econ["sinks"].values()) - econ["sinkShareTarget"]) < 1e-9, "Senken != 85 %")
check(market["inactivity"]["days"] == classes["legendary"]["inactivityDays"] == 30, "Frist != 30")

# --- classes -----------------------------------------------------------------
cl = classes["classes"]
count = {r: sum(1 for c in cl.values() if c["rarity"] == r and not c.get("combination")) for r in classes["rarities"]}
check(count["common"] == 10 and count["uncommon"] == 10 and count["rare"] == 10, f"Klassenzahlen {count}")
check(count["legendary"] == 5, "Legendaere != 5")
rec = classes["recipes"]
check(len(rec) == 16, "Rezepte != 16")
order = {r: d["order"] for r, d in classes["rarities"].items()}
inv = {v: k for k, v in order.items()}
for r in rec:
    a, b = (cl[i]["rarity"] for i in r["inputs"])
    out = cl[r["result"]]["rarity"]
    want = inv[min(order[a] + 1, 4)] if a == b else inv[max(order[a], order[b])]
    check(out == want, f"Rezept {r['id']}: {out} != {want}")
    check(cl[r["result"]].get("combination") is True, f"Rezept {r['id']}: Ergebnis nicht als Kombination markiert")
    check(len(set(r["inputs"])) == 2, f"Rezept {r['id']}: gleiche Eingaenge")
for cid, c in cl.items():
    if "statsFrom" in c:
        check(cl[c["statsFrom"]]["rarity"] == "common", f"{cid}: statsFrom nicht gewoehnlich")
        if "pathPrevious" in c:
            check(cl[c["pathPrevious"]]["pathBase"] == c["pathBase"], f"{cid}: Pfad")
legend_claims = sorted(c["milestoneOrder"] for c in cl.values() if c["rarity"] == "legendary")
check(legend_claims == [1, 2, 3, 4, 5], "milestoneOrder")
bk = classes["books"]
for crow, f in (("common", 1.0), ("uncommon", 0.85), ("rare", 0.7)):
    for q, share in bk["qualityShare"].items():
        got = half_up(share * f * 100) / 100
        check(abs(bk["startShareTable"][crow][q] - got) < 1e-9, f"Lernanteil {crow}/{q}: {bk['startShareTable'][crow][q]} != {got}")
check(abs(classes["rarities"]["rare"]["acquisitionNeedKp"] * 0.65 - 2600) < 1e-9, "Beispiel 2600 KP")

# --- Klassen-Skills (T-0011) -------------------------------------------------
cs = load("classSkills")
skl = cs["skills"]
bud = cs["budget"]
check(all(s["kind"] in cs["kinds"] for s in skl.values()), "Skill mit unbekannter Art")
owner: dict[str, str] = {}
for cid, c in cl.items():
    if "skills" not in c:
        continue
    lst = c["skills"]
    check(len(lst) == len(set(lst)), f"{cid}: doppelte Skills")
    check(all(s in skl for s in lst), f"{cid}: unbekannter Skill")
    if c.get("combination"):
        a, b = c["inputs"]
        check(lst == cl[a]["skills"] + cl[b]["skills"] + [c["ownSkills"]["1"], c["ownSkills"]["10"]], f"{cid}: Skills != Eingaenge + 2 eigene")
        own = [c["ownSkills"]["1"], c["ownSkills"]["10"]]
    elif "statsFrom" in c:
        base = cl[c["pathBase"]]["skills"]
        check(lst[:2] == base[:2] and len(lst) == 4, f"{cid}: Pfadklasse erbt Rang 1/3 der Grundklasse nicht")
        own = lst[2:]
    else:
        check(len(lst) == 4, f"{cid}: Skills != 4")
        own = lst
    for sid in own:
        check(sid not in owner, f"Skill {sid} gehoert zwei Klassen")
        owner[sid] = c["rarity"]
check(set(owner) == set(skl), f"Skills ohne Klasse: {sorted(set(skl) - set(owner))}")
check(len(skl) == 132, f"Skillzahl {len(skl)} != 132")
for cid, c in cl.items():
    if c.get("combination"):
        check(c["primaryAttribute"] != c["secondaryAttribute"], f"{cid}: Haupt == Zweitattribut")
        check(c["primaryAttribute"] in stats["attributes"] and c["secondaryAttribute"] in stats["attributes"], f"{cid}: Attribut")
        sa, sb = (cl[cl[i].get("statsFrom", i)] for i in c["inputs"])
        check(c["lpFactor"] == math.ceil((sa["lpFactor"] + sb["lpFactor"]) / 2) + 1, f"{cid}: LP-Faktor")
        check(c["primaryAttribute"] == sa["primaryAttribute"], f"{cid}: Hauptattribut != A")
        check(set(c["affinity"]) == {sa["affinity"], sb["affinity"]}, f"{cid}: Affinitaet")


def single_budget(cd: float) -> float:
    return bud["singleBase"] + bud["singlePerCooldown"] * cd


for sid, s in skl.items():
    p = bud["rarityPower"][owner[sid]]
    cd = s["cooldownSeconds"]
    kind = s["kind"]
    if kind in cs["damageKinds"] and "factor" in s:
        total = s["factor"] * s.get("hits", 1) + s.get("dotTicks", 0) * s.get("dotFactor", 0)
        b = single_budget(cd) * (bud["areaFactor"] if kind in ("area", "zone", "trap") else 1.0)
        low = b * (bud["lowerFactorSecondary"] if s.get("secondary") else bud["lowerFactorPrimary"])
        check(total <= b * bud["upperTolerance"] * p + 1e-9, f"Skill {sid}: Faktor {total:.2f} > Budget {b * bud['upperTolerance'] * p:.2f}")
        check(total >= low - 1e-9, f"Skill {sid}: Faktor {total:.2f} < Mindestwert {low:.2f}")
        if kind in ("strike", "area") and s["cost"] > 0:
            cc = bud["manaCost"] if s["branch"] == "magic" else bud["resourceCost"]
            want = min(cc["max"], cc["base"] + cc["perCooldown"] * cd)
            check(want * bud["costBand"]["min"] <= s["cost"] <= want * bud["costBand"]["max"], f"Skill {sid}: Kosten {s['cost']} ausserhalb {want:.0f} x Band")
    if kind in cs["healKinds"] and "factor" in s:
        hb = bud["healBase"] + bud["healPerCooldown"] * cd
        check(s["factor"] <= hb * bud["upperTolerance"] * p + 1e-9, f"Skill {sid}: Heilfaktor {s['factor']} > Budget {hb * bud['upperTolerance'] * p:.2f}")
    if kind in cs["buffKinds"]:
        up = s["value"] * s["durationSeconds"] / cd
        check(up <= bud["buffUptimeMax"] * p + 1e-9, f"Skill {sid}: Wirkdauer-Anteil {up:.3f} > {bud['buffUptimeMax'] * p:.3f}")
    check((kind == "passive") == (cd == 0 and s["cost"] == 0), f"Skill {sid}: Passiv <-> Kosten/Abklingzeit")

# --- crafting ----------------------------------------------------------------
check(len(crafting["professions"]) == 6 and len(crafting["minigames"]) == 3, "Berufe/Minispiele")
tiers = crafting["quality"]["tiers"]
check([t["minE"] for t in tiers] == sorted(t["minE"] for t in tiers), "Qualitaetsgrenzen")
check(abs(1.36**2 - 1.85) < 0.01, "Qualitaetsfaktor episch^2")
tk = crafting["minigames"]["taktschmieden"]
check(tk["strikes"] * tk["points"]["core"] == 100, "Taktschmieden max != 100")
calm = crafting["quality"]["calmMode"]["minigameScore"]
check(0.8 * calm + 10 + 15 == 57, "Ruhiger Modus max E != 57")

# --- Gegenstandsdaten (T-0011) ------------------------------------------------
ITEMS = ROOT / "data" / "items"


def load_items(name: str) -> dict:
    return json.loads((ITEMS / f"{name}.json").read_text(encoding="utf-8"))


equip, mats, cons, rec, uniq = (load_items(n) for n in ("equipment", "materials", "consumables", "recipes", "uniques"))
slots = equip["slots"]
armor_slots = {k: v for k, v in slots.items() if v["group"] == "armor"}
check(abs(sum(v["armorShare"] for v in armor_slots.values()) - 1.0) < 1e-9, "Ruestungsanteile != 1,0")
avg_vf = sum(v["valueFactor"] for v in slots.values()) / len(slots)
check(0.95 <= avg_vf <= 1.05, f"Mittel der Slot-Wertfaktoren {avg_vf:.3f} nicht 1,0")
check(equip["armorClasses"]["heavy"]["base"] == 6 and equip["armorClasses"]["heavy"]["perItemLevel"] == 6, "schwere Ruestung != 6 + 6L")
check(equip["armorClasses"]["cloth"]["base"] == 2 and equip["armorClasses"]["cloth"]["perItemLevel"] == 2, "Stoff != 2 + 2L")
check(equip["weapons"]["damageBase"] == stats["derived"]["weaponDamage"]["base"] and equip["weapons"]["damagePerItemLevel"] == stats["derived"]["weaponDamage"]["perItemLevel"], "Waffenschaden != stats.json")
check(all(v["kontorCategory"] in equip["kontorCategories"] for v in slots.values()), "Kontor-Kategorie unbekannt")
check(equip["kontorCategories"] == market["kontor"]["categories"], "Kontor-Kategorien: equipment != market")
check(len(equip["kontorCategories"]) == 10, "Kontor-Kategorien != 10")
for cls in classes["classes"].values():
    if "armorClass" in cls:
        check(cls["armorClass"] in equip["armorClasses"], "Ruestungsart unbekannt")

raw_v = market["values"]["rawMaterial"]


def raw_value(tier: int) -> float:
    return raw_v["base"] * raw_v["growth"] ** (raw_v["exponentPerTheme"] * tier + raw_v["exponentOffset"])


unit_mult = mats["processing"]["intermediateValueMultiplier"]
inter = {line["intermediate"] for line in mats["lines"].values()}
sch = rec["scheme"]
count_recipes = 0
for fid, fam in rec["families"].items():
    s_ = slots[fam["slot"]]
    check(all(k in inter for k in fam["inputs"]), f"{fid}: unbekannte Zutat")
    if fam.get("merchantInputs"):
        check(sum(fam["merchantInputs"].values()) == sum(fam["inputs"].values()), f"{fid}: Haendlerzutaten != Summe")
    for tier in range(1, sch["tiers"] + 1):
        for off in sch["offsetsInTier"]:
            rl = sch["recipeLevelPerTier"] * (tier - 1) + off
            il = sch["itemLevelPerRecipeLevel"] * rl
            count_recipes += 1
            check(rl <= sch["maxRecipeLevel"] and il <= 100, f"{fid} t{tier}: Stufe zu hoch")
            item_value = market["values"]["item"]["base"] * market["values"]["item"]["growth"] ** il * s_["valueFactor"]
            share = sum(fam["inputs"].values()) * unit_mult * raw_value(tier) / item_value
            lo, hi = sch["valueCheck"]["inputValueShareMin"], sch["valueCheck"]["inputValueShareMax"]
            check(lo <= share <= hi, f"{fid} t{tier} Stufe {rl}: Zutatenwert {share:.2f} ausserhalb {lo}-{hi}")
check(count_recipes == len(rec["families"]) * 20, "Rezeptzahl")
# Kern-Stufe der Rezepte deckt alle 10 Themen ab
check(max(-(-(sch["recipeLevelPerTier"] * 9 + max(sch["offsetsInTier"])) // crafting["cores"]["recipes"]["coreTierDivisor"]) for _ in [0]) == 10, "Kernstufe deckt nicht alle 10 Themen")

g = mats["gathering"]
avg_yield = (g["yieldPerNode"]["min"] + g["yieldPerNode"]["max"]) / 2
for tier in (1, 5, 10):
    lvl = 10 * tier - 5
    income = g["assumedNodesPerHour"] * avg_yield * mats["incomeCheck"]["sellRate"] * mats["incomeCheck"]["assumedSaturation"] * raw_value(tier)
    base_income = market["values"]["incomePerHour"]["base"] * market["values"]["incomePerHour"]["growth"] ** lvl
    check(mats["incomeCheck"]["shareOfBaseIncomeMin"] <= income / base_income <= mats["incomeCheck"]["shareOfBaseIncomeMax"], f"Sammeln Stufe {tier}: {income / base_income:.2f} des Grundeinkommens")

use = cons["spendEstimate"]["assumedUsePerHourAveragePlayer"]
base_units = (
    use["heal"] * cons["potions"]["heal"]["valueFactor"]
    + use["ammoPieces"] * cons["ammo"]["arrow"]["valueFactorPerPiece"]
    + use["catalystI"] * cons["catalysts"]["I"]["valueFactor"]
    + use["oilI"] * cons["oils"]["oilI"]["valueFactor"]
)
share = base_units * market["values"]["item"]["base"] / market["values"]["incomePerHour"]["base"]
check(abs(share - cons["spendEstimate"]["targetShareOfIncome"]) <= cons["spendEstimate"]["tolerance"], f"Verbrauchsgueter {share:.3f} != 25 % der Einnahmen")
check(cons["potions"]["heal"]["fractionOfMaxHp"] == 0.35 and cons["potions"]["heal"]["cooldownSeconds"] == 30, "Heiltrank != 35 % / 30 s (Boss-Simulation)")
check(abs(cons["catalysts"]["I"]["qualityBonus"] - crafting["quality"]["catalystBonus"]["I"]) < 1e-9 and cons["catalysts"]["III"]["qualityBonus"] == crafting["quality"]["catalystBonus"]["III"], "Katalysator-Boni != crafting.json")
check(cons["catalysts"]["III"]["coreSplitters"] == crafting["cores"]["catalystIIICost"]["splitters"], "Katalysator III Kernsplitter")

themes = {t["bossId"]: t for t in bosses["themes"]}
check(len(uniq["templates"]) == 60, "Unikat-Vorlagen != 60")
for bid, t in themes.items():
    mine = [u for u in uniq["templates"].values() if u["boss"] == bid]
    check(len(mine) == uniq["templatesPerBoss"] == 6, f"{bid}: Vorlagen != 6")
    check(all(u["itemLevel"] == min(100, t["bossLayer"] + 5) and u["effect"] in uniq["effects"] for u in mine), f"{bid}: Stufe/Effekt")
    check(all(u["slot"] in slots for u in mine), f"{bid}: Slot")
    for name, cap in uniq["effectCaps"].items():
        e = uniq["effects"][name]
        check(e["base"] + e["perTier"] * 10 <= cap, f"Unikat-Effekt {name} ueber Obergrenze")

# --- Weltzustand-Werte (Eroberung) ---------------------------------------------
cq = load("conquest")
check(cq["capitalsConquerable"] is False, "Hauptstaedte duerfen nicht eroberbar sein")
check(cq["limits"]["minHoursBetweenConquestsPerVillage"] <= cq["liberated"]["protectionHours"], "Dorf-Mindestabstand > Schutzfrist nach Befreiung")
check(cq["leaderFight"]["stragglerWindowMinutes"] < bosses["gate"]["stragglerWindowMinutes"], "Hort-Nachzuegler-Fenster nicht kuerzer als Themen-Tor")
check(cq["limits"]["minFreeVillagesPerTheme"] >= 1, "mindestens ein freies Dorf je Thema")
check(classes["legendary"]["candidates"]["max"] == 100, "Anwaerter != 100")
check(classes["legendary"]["candidates"]["removeAfterInactiveDays"] > classes["legendary"]["candidateActiveWithinDays"], "Anwaerter-Entfernung vor Aktivitaetsfenster")
check(market["inactivity"]["appliesTo"] == "registryUniquesOnly", "Inaktivitaet nur Registry-Unikate")

# --- Schreiber: Buecher und Karten (T-0013 Teil c) -------------------------------
import scribe_prices as sp  # liegt im selben Ordner

bk_ = sp.books
for line in mats["lines"].values():
    check(len(line["tiers"]) == 10 and [t["tier"] for t in line["tiers"]] == list(range(1, 11)), "Materialnamen: 10 Stufen je Linie")
    check(all(t["name"] for t in line["tiers"]) and line["name"] and line["intermediateName"], "Materialnamen leer")
check(len({t["name"] for line in mats["lines"].values() for t in line["tiers"]}) == 50, "Rohstoffnamen nicht eindeutig (50 erwartet)")
check(crafting["professions"]["schreiber"]["hasCoreRecipes"] is False, "Schreiber hat Kernrezepte")
check(bk_["writing"]["bookQualities"][-1] == "epic" and "legendary" not in bk_["writing"]["bookQualities"], "Buecher hoechstens episch")
check(set(bk_["writing"]["bookQualities"]) <= set(bk["qualityShare"]), "Buchqualitaet unbekannt")
check(bk_["writing"]["classBook"]["learnableClassRarities"] == bk["allowedClassRarities"], "Buch-Klassenseltenheiten != classes.json")
valid_inputs = set(inter) | set(bk_["blanks"])
learn_rarities = ("common", "uncommon", "rare")
for kind, key in (("classBook", "byClassRarity"), ("skillBook", "byOwnerClassRarity")):
    for r, rec_ in bk_["writing"][kind][key].items():
        rr = classes["rarities"][r]
        check(rec_["recipeLevel"] == rr["minLevelToLearn"], f"{kind} {r}: Rezeptstufe != Mindeststufe zum Lernen")
        check(rec_["materialTier"] == -(-rr["minLevelToLearn"] // 10), f"{kind} {r}: Materialstufe")
        check(set(rec_["inputs"]) <= valid_inputs and rec_["inputs"].get("emptyBook") == 1, f"{kind} {r}: Zutaten")
        check(rec_["recipeLevel"] <= crafting["professionRules"]["maxLevel"], f"{kind} {r}: Rezeptstufe > 50")
        prev = 0.0
        for q in bk_["writing"]["bookQualities"]:
            v, m_ = (sp.class_book if kind == "classBook" else sp.skill_book)(r, q)
            share_in = m_ / v if q == "common" else None
            if share_in is not None:
                check(bk_["pricing"]["inputValueMinShare"] <= share_in <= bk_["pricing"]["inputValueMaxShare"], f"{kind} {r}: Zutatenanteil {share_in:.2f}")
            check(v > prev, f"{kind} {r} {q}: Preis steigt nicht mit der Qualitaet")
            prev = v
            check(sp.start_share(r, q) <= rr["acquisitionCapBookAndTraining"] + 1e-9, f"{kind} {r} {q}: Lernanteil ueber Obergrenze")
cls_rar = {cid: c["rarity"] for cid, c in cl.items()}
check(sum(1 for r in cls_rar.values() if r in learn_rarities) == 38, "Buchklassen != 38")
check(sum(1 for r in owner.values() if r in learn_rarities) == 96, "Skillbuecher != 96")
check(bk_["writing"]["skillBook"]["applicationPointsNeeded"] == skills["foreignSkills"]["applicationPointsNeeded"], "Skillbuch: Anwendungspunkte != skills.json")
check(bk_["pricing"]["kpPerHourAssumption"] == 150, "KP/h != 150")
for name, b in bk_["blanks"].items():
    check(set(b["inputs"]) <= inter, f"Rohling {name}: Zutaten")
    check(b["recipeLevel"] <= rec["learn"]["startKnownRecipeLevelMax"], f"Rohling {name} nicht von Anfang an bekannt")
mp = bk_["maps"]
for fid, f in mp["formats"].items():
    check(abs(f["sideShare"] ** 2 - f["areaShare"]) < 1e-9, f"Kartenformat {fid}: Flaeche != Seite^2")
    check(f["markerCap"] <= mp["markersMaxAbsolute"] == 32, f"Kartenformat {fid}: Markierungen > 32")
    check(set(f["inputs"]) <= valid_inputs, f"Kartenformat {fid}: Zutaten")
check(mp["formats"]["large"]["markerCap"] == mp["markersMaxAbsolute"] and mp["markerCapShareByQuality"]["epic"] == 1.0, "Grosse Karte, episch: nicht 32 Markierungen")
check(list(mp["qualityToMapQuality"].values()) == [1, 2, 3, 4, 5], "Kartenqualitaet 1..5")
check(5 * 0 + 3 <= rec["learn"]["startKnownRecipeLevelMax"] and 5 * 9 + 3 <= crafting["professionRules"]["maxLevel"], "Kartenrezept-Stufen")
for layer in range(1, 101):
    for fmt in mp["formats"]:
        prev = 0.0
        for q in mp["markerCapShareByQuality"]:
            v, m_ = sp.map_value(layer, fmt, q)
            if q == "common":
                check(bk_["pricing"]["inputValueMinShare"] <= m_ / v <= bk_["pricing"]["inputValueMaxShare"], f"Karte Ebene {layer} {fmt}: Zutatenanteil {m_ / v:.2f}")
            check(v >= prev - 1e-9, f"Karte Ebene {layer} {fmt} {q}: Preis sinkt mit der Qualitaet")
            prev = v
check(market["merchants"]["buchKarten"]["buyRate"] == bk_["merchant"]["buyRate"], "Haendler-Ankaufsrate Buecher")
check(market["merchants"]["production"]["buchKarten"]["baseStock"] == bk_["merchant"]["sells"], "Basisbestand Buch- und Kartenhaendler != books.json")
check(bk_["learn"]["teacherGoldMultipleOfItemValue"] == rec["learn"]["teacherGoldMultipleOfItemValue"], "Lehrerpreis-Faktor Buecher")

# --- Kampf, Wald-Gegner, Boss Knorrmahd, Kartografie (T-0023) --------------------------------------
import contextlib  # noqa: E402
import io  # noqa: E402
import re  # noqa: E402

import explore_time as et  # noqa: E402
import forest_balance as fb  # noqa: E402

combat_ = load("combat")
forest = load("forestMonsters")
cart = load("cartography")
world_ = load("world")
mon_ = combat_["monster"]
check(mon_["leashDistance"] >= max(mon_["aggroRange"], mon_["attackRange"]), "combat.json: Leine kuerzer als Aggro/Angriffsreichweite")
check(combat_["basicAttack"]["cooldownToleranceSeconds"] < combat_["basicAttack"]["cooldownSeconds"], "combat.json: Toleranz >= Abklingzeit")
check(mon_["xpLevelExponent"] == prog["xpPerMinute"]["exponent"], "combat.json: XP-Stufenexponent != progression.json xpPerMinute.exponent")
primary = {c["primaryAttribute"] for c in classes["classes"].values() if "primaryAttribute" in c}
check(combat_["regen"]["combatSeconds"] == load("skillCast")["combatSeconds"] and combat_["regen"]["combatTriggers"] == load("skillCast")["combatTriggers"], "combat.json regen != skillCast.json Kampfdefinition")
check(primary <= set(combat_["basicAttack"]["rangeByAttribute"]), f"combat.json: Reichweite fehlt fuer {sorted(primary - set(combat_['basicAttack']['rangeByAttribute']))}")

# Wald-Gegner gegen design/world/bestiary.md (Abschnitt 1 Waelder)
bestiary = (ROOT / "design" / "world" / "bestiary.md").read_text(encoding="utf-8")
section = bestiary.split("## 1 W")[1].split("\n## ")[0]
names = {"Dornenhase": "dornenhase", "Wurzelkriecher": "wurzelkriecher", "Waldr\u00e4uber": "waldraeuber", "Grauwolf": "grauwolf", "Sporling": "sporling", "Hornkeiler": "hornkeiler", "Baumhexe": "baumhexe", "Nachtkauz": "nachtkauz", "Rindenw\u00e4chter": "rindenwaechter", "Gl\u00fchwisp": "gluehwisp"}
rows = {}
for line in section.splitlines():
    m = re.match(r"\| (?!\*\*Boss)([^|]+?) \|[^|]*\| ([NFMU]) \| (\d+)-(\d+) \|", line)
    if m:
        rows[re.sub(r" \(Elite\)", "", m.group(1))] = (m.group(2), int(m.group(3)), int(m.group(4)), "(Elite)" in m.group(1))
check(set(forest["monsters"]) == set(names.values()) and len(forest["monsters"]) == 10, "forestMonsters.json: nicht genau die 10 Wald-Gegner")
check(set(rows) == set(names), f"bestiary.md: Wald-Zeilen nicht lesbar ({sorted(rows)})")
for de, mid in names.items():
    if de in rows and mid in forest["monsters"]:
        fm = forest["monsters"][mid]
        check((fm["role"], fm["levelMin"], fm["levelMax"], fm["elite"]) == rows[de], f"{mid}: Rolle/Stufen/Elite != bestiary.md {rows[de]}")
        grp = fm.get("group", forest["defaults"]["group"])
        check(1 <= grp["min"] <= grp["max"] <= 4, f"{mid}: Gruppengroesse")
        check(fm["nameKey"] == f"enemy.{mid}.name", f"{mid}: nameKey")
        for ab in fm.get("abilities", []):
            check(ab["kind"] in {"leap", "flee", "ambush", "reposition", "surround", "dotZone", "healAllies", "charge", "groundMarker", "healCurse", "dive", "nightActivity", "shieldAllies", "projectile", "keepDistance", "lureToHazards"}, f"{mid}: unbekannte Faehigkeit {ab['kind']}")

# Boss Knorrmahd
kn = bosses["profiles"]["knorrmahd"]
th = {t["bossId"]: t for t in bosses["themes"]}["knorrmahd"]
check(kn["level"] == th["bossLayer"] == 10 and kn["type"] == "theme", "Knorrmahd: Stufe/Ebene/Art")
check(len(kn["phases"]) == 3, "Knorrmahd: Phasen != 3")
check(all(a["telegraphSeconds"] >= sc["fairness"]["minTelegraphSeconds"] for ph in kn["phases"] for a in ph["abilities"] if "telegraphSeconds" in a), "Knorrmahd: Vorwarnung kuerzer als fairness.minTelegraphSeconds")
check(kn["summon"]["monsterId"] in forest["monsters"], "Knorrmahd: Add-Art unbekannt")
check(forest["monsters"][kn["summon"]["monsterId"]]["family"] == kn["family"], "Knorrmahd: Adds nicht aus der Familie des Bosses")

# Kartografie
check(cart["sightings"]["maxPerLayer"] >= bk_["maps"]["markersMaxAbsolute"], "Sichtungen je Ebene < Markierungsgrenze")
check(cart["sightings"]["maxTotal"] * cart["sightings"]["bytesPerSightingEstimate"] <= 100_000, "Sichtungen im Profil > 100 KB")
check(set(cart["markerSelection"]["priorityOrder"]) == set(cart["markerSelection"]["kinds"]) and len(cart["markerSelection"]["priorityOrder"]) == 5, "Markierungsarten/Prioritaet")
side_cells = world_["mapGridSize"]
check(all(int(side_cells * f["sideShare"]) % cart["cutout"]["snapCells"] == 0 for f in bk_["maps"]["formats"].values()), "Kartenausschnitt: Seitenlaenge kein Vielfaches von snapCells")
check(cart["kontor"]["categoryCount"] == len(cart["kontor"]["categoriesAfterSplit"]) == len(equip["kontorCategories"]) == 10, "Kontor: 10 Kategorien nach Teilung")
check(cart["kontor"]["categoriesAfterSplit"] == market["kontor"]["categories"], "Kontor: Kategorien cartography != market")
check(set(cart["kontor"]["categoriesAfterSplit"]) >= {"klassenbuecher", "skillbuecher", "karten"}, "Kontor: Buecher-Teilung")
check(cart["forgery"]["check"]["minChance"] <= cart["forgery"]["check"]["baseChance"] <= cart["forgery"]["check"]["maxChance"], "Faelschen: Chancen")
check(cart["forgery"]["npcChecker"]["level"] <= crafting["professionRules"]["maxLevel"], "Kartograf-NPC: Stufe ueber Berufsmaximum")
check(abs(cart["exploration"]["targetMinutesPerLayer"] / 60 - bk_["maps"]["exploreHoursPerLayer"]) < 1e-9, "Aufdeckzeit je Ebene != books.json maps.exploreHoursPerLayer")

# Crafting-MVP (T-0029): craftingMvp.json gegen crafting.json und recipes.json
mvp = load("craftingMvp")
check(len(mvp["professions"]) == 2 and set(mvp["professions"]) <= set(crafting["professions"]), "craftingMvp: Berufe unbekannt oder nicht zwei")
check(all(crafting["professions"][p]["minigame"] == "taktschmieden" for p in mvp["professions"]), "craftingMvp: nur Taktschmieden im MVP")
check(all(st["profession"] in mvp["professions"] for st in mvp["stations"].values()) and {st["profession"] for st in mvp["stations"].values()} == set(mvp["professions"]), "craftingMvp: Station je Beruf")
check(all("position" not in st and isinstance(st["nameKey"], str) for st in mvp["stations"].values()), "craftingMvp: Stationen haben keine feste Position mehr (T-0037, Platz in data/world/layerNpcs.json)")
vendors_ = load("vendors")
check(all("position" not in v and isinstance(v["nameKey"], str) for v in vendors_["vendors"].values()), "vendors: Haendler haben keine feste Position mehr (T-0037, Platz in data/world/layerNpcs.json)")
_npcs_path = ROOT / "data" / "world" / "layerNpcs.json"
if _npcs_path.exists():
    _npcs = json.loads(_npcs_path.read_text(encoding="utf-8"))
    _entries = list(_npcs.get("layers", {}).values()) + list(_npcs.get("dev", {}).values())
    check(all(e["id"] in vendors_["vendors"] for ent in _entries for e in ent.get("vendors", [])), "layerNpcs: unbekannte Haendler-Id")
    check(all(e["id"] in mvp["stations"] for ent in _entries for e in ent.get("stations", [])), "layerNpcs: unbekannte Stations-Id")
check(mvp["taktschmieden"]["roundSweeps"] >= 2 and mvp["taktschmieden"]["zoneMinGapOfBar"] < 0.5, "craftingMvp: Schlaglaenge/Zonenabstand")
check(1 <= mvp["start"]["professionLevel"] <= crafting["professionRules"]["maxLevel"] and mvp["start"]["bonusFloor"] <= crafting["quality"]["formula"]["professionBonusMax"], "craftingMvp: Startwerte")
check(crafting["session"]["expireSeconds"] > mvp["taktschmieden"]["roundSweeps"] * 1.6 * crafting["minigames"]["taktschmieden"]["strikes"], "Sitzung verfaellt vor dem letzten Schlag moeglich")
check(1.6 * mvp["taktschmieden"]["roundSweeps"] * 1000 + mvp["taktschmieden"]["maxPressSlackMilliseconds"] <= 60000, "CraftRound: pressMs-Grenze der Remote (60000)")
craft_texts = json.loads((ROOT / "data" / "localization" / "crafting.json").read_text(encoding="utf-8"))
check(all({"de", "en"} <= set(v) for v in craft_texts.values()), "crafting.json (Texte): de/en fehlt")
check(all(f"craft.prof.{p}" in craft_texts for p in crafting["professions"]), "crafting.json (Texte): Berufsname fehlt")
check(all(st["nameKey"] in craft_texts for st in mvp["stations"].values()), "crafting.json (Texte): Stationsname fehlt")

# Sammeln und Veredeln (T-0036 Teil b): gathering.json gegen materials.json und Texte
gath = load("gathering")
gather_texts = json.loads((ROOT / "data" / "localization" / "gathering.json").read_text(encoding="utf-8"))
check(all({"de", "en"} <= set(v) for v in gather_texts.values()), "gathering.json (Texte): de/en fehlt")
check(all(f"gather.prompt.{ln}" in gather_texts for ln in mats["lines"]), "gathering.json (Texte): Prompt je Rohstofflinie fehlt")
check(all(f"gather.fail.{c}" in gather_texts for c in ("noTool", "toolTooLow", "depleted", "tooFar", "noSpace", "nothing", "other")), "gathering.json (Texte): Fehlertext fehlt")
check(gath["validation"]["minSecondsBetweenGathers"] <= mats["gathering"]["secondsPerNode"], "gathering.json: Mindestabstand groesser als die Sammeldauer (blockiert echtes Sammeln)")
check(0 < gath["validation"]["holdToleranceSeconds"] < mats["gathering"]["secondsPerNode"], "gathering.json: Haltetoleranz")
check(0 < gath["tool"]["brokenYieldFactor"] <= 1, "gathering.json: brokenYieldFactor")
check(gath["nodes"]["reachStuds"] >= gath["nodes"]["promptDistanceStuds"] and gath["processing"]["reachStuds"] >= gath["processing"]["promptDistanceStuds"], "gathering.json: Server-Reichweite kleiner als Prompt-Reichweite")
check(gath["processing"]["stationFolder"] == mvp["service"]["stationFolder"], "gathering.json: Stationsordner != craftingMvp.json")
check(mats["processing"]["ratio"] == 1, "materials.json: Veredeln nicht 1 : 1 (GatherActionRules rechnet 1 : 1)")

# Ebenen im selben Server (T-0053): Abstand gegen Streaming-Reichweite (default.project.json)
_project = json.loads((ROOT / "default.project.json").read_text(encoding="utf-8"))
_stream = _project["tree"]["Workspace"]["$properties"]
_extent = world_["mapGridSize"] * world_["cellSize"]
check(world_["layerSpacingStuds"] - _extent >= _stream["StreamingTargetRadius"] + 128, "world.json: Luecke zwischen den Ebenen kleiner als StreamingTargetRadius + 128")
check(_stream["StreamingTargetRadius"] >= _extent, "default.project.json: StreamingTargetRadius kleiner als eine Ebene")
check(_stream["StreamOutBehavior"] == "Opportunistic", "default.project.json: ohne StreamOutBehavior Opportunistic bleiben Nachbarebenen beim Client geladen")

# Simulationen: Ziele aus forest_balance.py und explore_time.py
with contextlib.redirect_stdout(io.StringIO()):
    fb.main()
    et_rc = et.main()
errors.extend(f"Simulation: {f}" for f in fb.failures)
check(et_rc == 0, "Simulation explore_time.py: Basisradius verfehlt die Zielzeit")

if errors:
    print("FEHLER:")
    for e in errors:
        print(" -", e)
    sys.exit(1)
print("Alle Pruefungen bestanden.")

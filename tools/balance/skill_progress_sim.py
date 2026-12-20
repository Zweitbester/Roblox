"""Simulation: Gedaechtnispunkte, Rang-XP und Ressourcen Wut/Energie (T-0040, D-0026).

Liest data/balance/{skills,skillCast,stats}.json. Nur Standardbibliothek.
Aufruf:  C:/Python315/python.exe tools/balance/skill_progress_sim.py   (Exit-Code 1 bei verletzten Zielen)

Die Tabellen stehen in design/systems/skills.md. Alle Spielerannahmen stehen im Abschnitt "Annahmen" unten;
die Ergebnisse sind Naeherungen fuer das Balancing, kein Ersatz fuer den Playtest.
"""

from __future__ import annotations

import json
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
D = ROOT / "data" / "balance"


def load(name: str) -> dict:
    return json.loads((D / f"{name}.json").read_text(encoding="utf-8"))


skills, cast, stats = load("skills"), load("skillCast"), load("stats")
failures: list[str] = []


def expect(cond: bool, msg: str) -> None:
    if not cond:
        failures.append(msg)


# --- Annahmen ------------------------------------------------------------------------------
COMBAT_SHARE = 0.4  # Anteil der Spielzeit im Kampf (Laufen, Sammeln, Handeln, Suchen)
ENEMY_FACTOR = 0.9  # mittlerer Gegnerfaktor (meist gleichstufig, manche etwas niedriger)
SLACK_SECONDS = 1.5  # mittlere Wartezeit zwischen Ablauf der Abklingzeit und dem naechsten Einsatz
HIT_CHANCE = 0.85  # Trefferchance des Spielers (stats.md Naeherung)
MONSTER_HIT_CHANCE = 0.7
MONSTER_HIT_FRACTION_OF_MAX_HP = 0.06  # Monsterschaden je Treffer in Anteil der max. LP des Spielers
MONSTER_INTERVAL = 1.5  # combat.json monster.attackIntervalSeconds


# --- 1. Gedaechtnispunkte --------------------------------------------------------------------
def total_points(level: int, quests: int = 10, human: bool = False) -> int:
    p = skills["points"]
    total = p["perLevel"] * (level - 1) + p["bonusAmount"] * (level // p["bonusEveryLevels"]) + min(quests, p["fromSpecialQuests"])
    if human:
        total += min(5, level // 20)
    return total


unlock = skills["memory"]["unlockCostByTier"]
branch_cost = sum(unlock[s["tier"] - 1] for s in next(iter(skills["branches"].values()))["skills"].values())
print("== Gedaechtnispunkte (GP) ==")
print(f"Freischaltkosten je Stufe (Tier 1-4): {unlock}; Zweig voll = {branch_cost} GP")
expect(branch_cost == skills["memory"]["fullBranchCost"], f"fullBranchCost {skills['memory']['fullBranchCost']} != {branch_cost}")
for bid, b in skills["branches"].items():
    expect(sum(unlock[s["tier"] - 1] for s in b["skills"].values()) == branch_cost, f"Zweig {bid}: Kosten != {branch_cost}")
cap_pts, cap_human = total_points(100), total_points(100, human=True)
print(f"GP bei Stufe 100: {cap_pts} (Mensch {cap_human}); zwei Zweige voll = {2 * branch_cost}, drei = {3 * branch_cost}")
expect(cap_pts == skills["points"]["totalAtLevelCap"], "GP bei Stufe 100 != totalAtLevelCap")
expect(2 * branch_cost <= cap_pts, "zwei Zweige voll nicht moeglich")
expect(3 * branch_cost > cap_human, "drei Zweige voll moeglich")
tiers = skills["tiers"]
# Voraussetzung "von jeder niedrigeren Stufe mindestens ein Skill" entspricht der Summe der Einzelkosten
need = [0]
for t in range(1, 4):
    need.append(sum(unlock[:t]))
expect([t["memoryInBranch"] for t in tiers] == need, f"memoryInBranch {[t['memoryInBranch'] for t in tiers]} != {need}")
print("Voraussetzung GP im Zweig je Tier:", need, "| Mindeststufe:", [t["minLevel"] for t in tiers])
print()
print("| Stufe | GP gesamt | Skills eines Zweigs (guenstigste Reihenfolge) | GP uebrig |")
print("|---|---|---|---|")


def learn_in_branch(level: int, pts: int) -> tuple[int, int]:
    known = 0
    spent = 0
    for tier in range(1, 5):
        if level < tiers[tier - 1]["minLevel"] or spent < tiers[tier - 1]["memoryInBranch"]:
            break
        for _ in range(2):
            if pts - spent >= unlock[tier - 1]:
                spent += unlock[tier - 1]
                known += 1
    return known, pts - spent


for lv in (2, 5, 10, 25, 40, 50, 70, 100):
    pts = total_points(lv, quests=0 if lv < 50 else 10)
    known, left = learn_in_branch(lv, pts)
    print(f"| {lv} | {pts} | {known} von 8 | {left} |")
print()

# --- 2. Rang-XP --------------------------------------------------------------------------------
ru = skills["rankUse"]
xp_to = ru["xpToRank"]
expect(all(a < b for a, b in zip(xp_to, xp_to[1:])), "xpToRank nicht aufsteigend")
cw = ru["cooldownWeight"]


def weight(cooldown: float) -> float:
    return max(cw["min"], min(cw["max"], (cooldown + cw["offsetSeconds"]) / cw["referenceSeconds"]))


def enemy_factor(delta: int) -> float:
    e = ru["enemy"]
    if delta >= e["fullFromLevelDelta"]:
        return 1.0
    if delta <= e["zeroAtLevelDelta"]:
        return 0.0
    return (delta - e["zeroAtLevelDelta"]) / (e["fullFromLevelDelta"] - e["zeroAtLevelDelta"])


print("== Rang-XP: Gegnerfaktor nach Stufenunterschied (Gegner minus Spieler) ==")
print("| Unterschied | " + " | ".join(str(d) for d in (0, -2, -3, -4, -5, -6, -8)) + " |")
print("|---|" + "---|" * 7)
print("| Faktor | " + " | ".join(f"{enemy_factor(d):.2f}" for d in (0, -2, -3, -4, -5, -6, -8)) + " |")
print()
def fmt_time(h: float) -> str:
    return f"{h * 60:.0f} min" if h < 1 else f"{h:.1f} h"


max_rank = ru["maxRank"]
expect(len(xp_to) == max_rank, "xpToRank braucht einen Eintrag je Rang (maxRank)")
cd_cases = [("Funkenlanze", 1.5), ("Wuchtschlag", 4), ("Fussstritt/Wirbelhieb", 8), ("Erdspalter", 15), ("Klingenfuror", 45), ("Klassen-Skill 90 s", 90), ("Klassen-Skill 120 s", 120), ("Klassen-Skill 180 s", 180)]
print(f"== Rang-XP: Zeit bis Rang 2 bis {max_rank} (Spielzeit bei Dauereinsatz des Skills) ==")
print("Kampfanteil", COMBAT_SHARE, "| Gegnerfaktor", ENEMY_FACTOR, "| Wartezeit", SLACK_SECONDS, "s; Rang-XP kumuliert:", xp_to)
print("| Abklingzeit | XP je Einsatz | XP je Spielstunde | " + " | ".join(f"Rang {r}" for r in range(2, max_rank + 1)) + " |")
print("|---|---|---|" + "---|" * (max_rank - 1))
rates: list[float] = []
for name, cd in cd_cases:
    per_use = weight(cd) * ENEMY_FACTOR
    xp_h = per_use * 3600 * COMBAT_SHARE / (cd + SLACK_SECONDS)
    rates.append(xp_h)
    print(f"| {name} ({cd:g} s) | {per_use:.2f} | {xp_h:.0f} | " + " | ".join(fmt_time(xp_to[r - 1] / xp_h) for r in range(2, max_rank + 1)) + " |")
core = rates[:5]  # Skills bis 45 s Abklingzeit (alle Zweig-Skills)
t = lambda r, xp_h: xp_to[r - 1] / xp_h
print(f"Zweig-Skills: gleiche Rate {min(core):.0f} bis {max(core):.0f} XP/h; Rang 2 nach {fmt_time(t(2, max(core)))}, Rang 5 nach {fmt_time(t(5, max(core)))}, Rang {max_rank} nach {fmt_time(t(max_rank, min(core)))}")
expect(t(2, min(core)) * 60 <= 5, "Rang 2 dauert laenger als 5 Minuten")
expect(t(5, min(core)) <= 2.0, "Rang 5 dauert laenger als 2 Stunden")
expect(60 <= t(max_rank, min(core)) <= 150, "Rang 10 ausserhalb 60 bis 150 Stunden")
expect(min(rates) >= 0.6 * max(rates), "langsamster Klassen-Skill unter 60 % der Rate")
ratios = [(xp_to[r] - xp_to[r - 1]) / max(1, (xp_to[r - 1] - xp_to[r - 2])) for r in range(2, max_rank)]
print("Verhaeltnis der Rangabstaende (XP bis zum naechsten Rang / vorheriger Abstand):", ", ".join(f"{x:.1f}" for x in ratios))
expect(all(2.0 <= x <= 3.0 for x in ratios[1:]), "Rangabstaende wachsen nicht gleichmaessig steil (2,0 bis 3,0)")
bonus_ranks = ru["bonusRanks"]
print("Bonus-Raenge", bonus_ranks, "nach", ", ".join(fmt_time(t(r, min(core))) for r in bonus_ranks))
print()

print("== Wie viele Raenge? Gleiche Zeit bis zum Hoechstrang (", fmt_time(t(max_rank, min(core))), "), geometrische Kurve ab Rang 2 nach", fmt_time(t(2, min(core))), ") ==")
print("| Raenge | Faktor je Rang | Aufstiege in den ersten 10 h | in den ersten 50 h | laengste Wartezeit | kuerzester Abstand |")
print("|---|---|---|---|---|---|")
t2, ttop = t(2, min(core)), t(max_rank, min(core))
for n in (5, 6, 8, 10, 12, 15):
    q = (ttop / t2) ** (1 / (n - 2))
    times = [t2 * q ** k for k in range(n - 1)]
    gaps = [times[0]] + [b - a for a, b in zip(times, times[1:])]
    print(f"| {n} | {q:.2f} | {sum(1 for x in times if x <= 10)} | {sum(1 for x in times if x <= 50)} | {fmt_time(max(gaps))} | {fmt_time(min(gaps))} |")
print()

# --- 2b. Zahlenwachstum der Raenge ------------------------------------------------------------
nr = ru["numericRank"]


def numeric_rank(r: int) -> float:
    return r if r <= nr["fullUntilRank"] else nr["fullUntilRank"] + (r - nr["fullUntilRank"]) * nr["stepAfter"]


print("== Zahlenwachstum je Rang: Skillfaktor Rang 1 / 5 / 10 (Zweig-Skills mit Faktor) ==")
print("| Skill | Rang 1 | Rang 5 | Rang 10 | Rang 10 gegen Rang 5 |")
print("|---|---|---|---|---|")
worst = 0.0
for bid, b in skills["branches"].items():
    for sid, sk in b["skills"].items():
        if "baseFactor" not in sk:
            continue
        f = lambda r: sk["baseFactor"] + (numeric_rank(r) - 1) * sk["perRank"]
        gain = f(10) / f(5)
        worst = max(worst, gain)
        print(f"| {sid} | {f(1):.2f} | {f(5):.2f} | {f(10):.2f} | +{(gain - 1) * 100:.0f} % |")
cscale = ru["classSkills"]["scalePerNumericRank"]
print(f"Klassen-Skills: Primaerwert x (1 + {cscale} x (n - 1)): Rang 5 +{cscale * 4 * 100:.0f} %, Rang 10 +{cscale * (numeric_rank(10) - 1) * 100:.0f} % gegen Rang 1")
expect(worst <= 1.30, f"Rang 10 staerker als 30 % ueber Rang 5 ({worst:.2f})")
expect(cscale * (numeric_rank(10) - 1) <= 0.30, "Klassen-Skill Rang 10 mehr als 30 % ueber Rang 1")
print()

# --- 3. Ressourcen: Wut und Energie gegen die alte Ausdauer --------------------------------------
class Skill:
    def __init__(self, sid: str, d: dict, rank: int, hits: int = 1, lock: float | None = None):
        self.sid, self.cost, self.cd = sid, d["cost"], d["cooldownSeconds"]
        self.factor = (d["baseFactor"] + (rank - 1) * d["perRank"]) * hits
        self.lock = lock if lock is not None else skills["globalCooldownSeconds"]
        self.ready_at = 0.0
        self.uses = 0


def run(model: str, kit: list[Skill], seconds: int, max_pool: float, ranged: bool) -> dict:
    res = cast["resources"]
    rng = random.Random(1)
    dt = 0.1
    t = 0.0
    pool = {"rage": 0.0, "energy": max_pool, "stamina": max_pool}[model]
    blocked_until = 0.0
    lock_until = 0.0
    basic_ready = 0.0
    next_monster = 0.7
    damage = 0.0
    starved = 0.0  # Zeit, in der ein Skill bereit, aber nicht bezahlbar war
    last_trigger = 0.0
    basic_hits = 0
    skill_hits = 0
    wut_gained = 0.0
    while t < seconds:
        in_combat = (t - last_trigger) <= cast["combatSeconds"]
        # Monster schlaegt zu
        if t >= next_monster:
            next_monster += MONSTER_INTERVAL
            last_trigger = t
            if model == "rage" and rng.random() < MONSTER_HIT_CHANCE:
                g = res["rage"]["gainHitTaken"]
                gain = min(g["maxPerHit"], g["flat"] + g["perMaxHpFraction"] * MONSTER_HIT_FRACTION_OF_MAX_HP)
                pool = min(res["rage"]["max"], pool + gain)
                wut_gained += gain
        # Regeneration
        if model == "stamina" and t >= blocked_until:
            pool = min(max_pool, pool + stats["derived"]["staminaRegen"]["perSecond"] * dt)
        if model == "energy" and t >= blocked_until:
            pool = min(max_pool, pool + res["energy"]["regenPerSecond"] * dt)
        if model == "rage" and not in_combat:
            pool = max(0.0, pool - res["rage"]["decayPerSecond"] * dt)
        # Aktion
        if t >= lock_until:
            chosen = None
            for sk in kit:
                if t >= sk.ready_at:
                    if pool + 1e-9 >= sk.cost:
                        chosen = sk
                        break
                    starved += dt
            if chosen is not None:
                pool -= chosen.cost
                if model in ("stamina", "energy"):
                    blocked_until = t + (stats["derived"]["staminaRegen"]["delaySeconds"] if model == "stamina" else res["energy"]["regenDelaySeconds"])
                chosen.ready_at = t + chosen.cd
                chosen.uses += 1
                lock_until = t + chosen.lock
                damage += chosen.factor * HIT_CHANCE
                last_trigger = t
                if model == "rage":
                    pool = min(res["rage"]["max"], pool + res["rage"]["gainSkillHit"] * HIT_CHANCE)
                    wut_gained += res["rage"]["gainSkillHit"] * HIT_CHANCE
                skill_hits += 1
            elif t >= basic_ready:
                basic_ready = t + 0.6
                lock_until = t + 0.6
                damage += 1.0 * HIT_CHANCE
                last_trigger = t
                basic_hits += 1
                if model == "rage":
                    pool = min(res["rage"]["max"], pool + res["rage"]["gainBasicHit"] * HIT_CHANCE)
                    wut_gained += res["rage"]["gainBasicHit"] * HIT_CHANCE
        t += dt
    return {"dps": damage / seconds, "starved": starved / seconds, "skillUses": sum(s.uses for s in kit), "wut": wut_gained / seconds}


def kit_melee(rank: int) -> list[Skill]:
    m = skills["branches"]["melee"]["skills"]
    return [Skill(n, m[n], rank) for n in ("wuchtschlag", "wirbelhieb", "sturmlauf", "fusstritt")]


def kit_ranged(rank: int) -> list[Skill]:
    r = skills["branches"]["ranged"]["skills"]
    return [
        Skill("gezielterSchuss", r["gezielterSchuss"], rank, lock=r["gezielterSchuss"]["chargeSeconds"] + 0.5),
        Skill("faecherschuss", r["faecherschuss"], rank, hits=2),
        Skill("rueckzugsschuss", r["rueckzugsschuss"], rank),
        Skill("giftpfeil", r["giftpfeil"], rank),
    ]


st = stats["derived"]
print("== Ressourcen: 120 s Dauerkampf gegen einen Gegner, Stufe 10, Rang 3 ==")
print("(Schaden in Basisangriffs-Einheiten je Sekunde; Basisangriff = 1,0 x 0,85 Trefferchance je 0,6 s = 1,42)")
print("| Modell | Schaden/s | Skills/min | Zeit ohne Ressource fuer bereiten Skill | Ressource/s Zuwachs |")
print("|---|---|---|---|---|")
res_melee_old = run("stamina", kit_melee(3), 120, st["stamina"]["base"] + 15 + 10 * 0 , False)
res_melee_new = run("rage", kit_melee(3), 120, cast["resources"]["rage"]["max"], False)
max_energy = cast["resources"]["energy"]["max"]
e_max = max_energy["base"] + max_energy["perConstitution"] * 12 + max_energy["perDexterity"] * 20
res_rng_old = run("stamina", kit_ranged(3), 120, st["stamina"]["base"] + 12 + 0.5 * 20, True)
res_rng_new = run("energy", kit_ranged(3), 120, e_max, True)
for name, r in (
    ("Nahkampf alt (Ausdauer 115, 15/s)", res_melee_old),
    ("Nahkampf neu (Wut)", res_melee_new),
    ("Fernkampf alt (Ausdauer 118, 15/s)", res_rng_old),
    (f"Fernkampf neu (Energie {e_max:.0f}, {cast['resources']['energy']['regenPerSecond']}/s)", res_rng_new),
):
    print(f"| {name} | {r['dps']:.2f} | {r['skillUses'] / 2:.1f} | {r['starved'] * 100:.0f} % | {r['wut']:.1f} |")
expect(res_melee_new["dps"] >= 0.85 * res_melee_old["dps"], "Nahkampf mit Wut mehr als 15 % schwaecher als mit Ausdauer")
expect(res_melee_new["dps"] <= 1.10 * res_melee_old["dps"], "Nahkampf mit Wut mehr als 10 % staerker als mit Ausdauer")
expect(res_rng_new["dps"] >= 0.95 * res_rng_old["dps"], "Fernkampf mit Energie schwaecher als mit Ausdauer")
expect(res_melee_new["starved"] > 0.05, "Wut zwingt nie zu Entscheidungen")
expect(res_melee_new["starved"] < 0.6, "Wut blockiert zu oft")

# Kaltstart: Zeit bis zum ersten Skill (Wut startet bei 0)
print()
print("== Kaltstart (Wut 0): Basisangriffe bis zum ersten Skill ==")
rage = cast["resources"]["rage"]
for sid, cost in (("fusstritt", 10), ("wuchtschlag", 15), ("sturmlauf", 20), ("wirbelhieb", 25), ("erdspalter", 40), ("klingenfuror", 50)):
    hits = -(-cost // rage["gainBasicHit"])
    print(f"- {sid} (Kosten {cost}): {hits} Treffer = {hits * 0.6 / HIT_CHANCE:.1f} s ohne Getroffenwerden")
first = -(-skills["branches"]["melee"]["skills"]["wuchtschlag"]["cost"] // rage["gainBasicHit"]) * 0.6 / HIT_CHANCE
expect(first <= 4.0, f"erster Skill dauert {first:.1f} s")
print()
print("== Wut-Abbau: von 100 auf 0 in", round(rage["max"] / rage["decayPerSecond"], 1), "s ausserhalb des Kampfes ==")

# Konsistenz mit stats.json (Energie = bisherige Ausdauer)
sm = cast["resources"]["energy"]["max"]
expect(sm == {k: st["stamina"][k] for k in ("base", "perConstitution", "perDexterity")}, "resources.energy.max != stats.json derived.stamina")

if failures:
    print("\nFEHLER:")
    for f in failures:
        print(" -", f)
    sys.exit(1)
print("\nAlle Ziele erreicht.")

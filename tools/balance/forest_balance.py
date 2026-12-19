"""Simulation: Wald-Gegner, Erfahrungskurve Stufe 1-10 und Boss Urahn Knorrmahd (T-0023).

Liest data/balance/{stats,progression,combat,forestMonsters,bosses,skills}.json und
data/items/consumables.json. Nur Standardbibliothek.
Aufruf:  C:/Python315/python.exe tools/balance/forest_balance.py   (Exit-Code 1 bei verletzten Zielen)

Annahmen zur Spielerleistung stehen unten im Abschnitt "Annahmen" und in design/systems/combat.md.
Alle Ergebnisse sind Naeherungen fuer die Balance, kein Ersatz fuer den Playtest.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
D = ROOT / "data" / "balance"


def load(name: str, folder: Path = D) -> dict:
    return json.loads((folder / f"{name}.json").read_text(encoding="utf-8"))


stats, prog, combat = load("stats"), load("progression"), load("combat")
forest, bosses = load("forestMonsters"), load("bosses")
potion = load("consumables", ROOT / "data" / "items")["potions"]["heal"]
failures: list[str] = []


def expect(cond: bool, msg: str) -> None:
    if not cond:
        failures.append(msg)


# --- Annahmen ------------------------------------------------------------------------------
KILLS_PER_MINUTE = 6  # gleichstufige Gegner, mit Laufen und Suchen
KILL_SHARE_OF_XP = 0.75  # Rest: Aufgaben, Boss, Entdeckung
MAX_STEP_MINUTES = 4.0  # groesster erlaubter Zuwachs der Zeit je Stufe von einer Stufe zur naechsten (D-0021)
UPTIME_BOSS = 0.7  # Anteil der Kampfzeit mit Schaden gegen Bosse (stats.md)
SWITCH_SECONDS = 0.8  # Zielwechsel zwischen Gegnern einer Gruppe
# Skills eines Stufe-10-Charakters (10 Punkte + einige Aufgabenpunkte; Raenge nach skills.json)
WARRIOR_SKILLS = {
    "wuchtschlag": dict(f=2.2, cd=4, cost=15),  # Rang 3
    "wirbelhieb": dict(f=1.35, cd=8, cost=25),  # Rang 2
    "sturmlauf": dict(f=1.15, cd=12, cost=20),  # Rang 2
    "fusstritt": dict(f=0.6, cd=8, cost=10),  # Rang 1
}
MAGE_SKILLS = {
    "funkenlanze": dict(f=1.8, cd=1.5, cost=12),  # Rang 2, Mana 6 x (1 + L/10) aufgerundet
    "frostfessel": dict(f=0.9, cd=10, cost=16),  # Rang 2
}

M_HP = stats["monster"]["hp"]
M_DMG = stats["monster"]["damage"]
D_DER = stats["derived"]


def ml(level: float) -> float:
    return M_HP["base"] + M_HP["perLevel"] * level + M_HP["perLevelSquared"] * level**2


def ms(level: float) -> float:
    return M_DMG["base"] + M_DMG["perLevel"] * level


def protection(armor: float, attacker_level: int) -> float:
    p = D_DER["protection"]
    return min(p["max"], armor / (armor + p["armorBase"] + p["perAttackerLevel"] * attacker_level))


def hit_chance(p: float, e: float) -> float:
    h = D_DER["hitChance"]
    return min(h["max"], max(h["min"], h["base"] + h["spread"] * (p - e) / (p + e)))


def crit_chance(dex: float) -> float:
    c = D_DER["crit"]
    return min(c["max"], c["base"] + c["perDexterityAbove"] * (dex - c["dexterityBaseline"]))


# --- Spielerfiguren (Build wie stats.md / boss_scaling.py) -------------------------------
class Build:
    def __init__(self, name: str, shares: dict[str, float], lp_factor: int, armor_base: int, armor_per: int, main: str):
        self.name, self.shares, self.lp_factor = name, shares, lp_factor
        self.armor_base, self.armor_per, self.main = armor_base, armor_per, main

    def points(self, lvl: int) -> float:
        return 2 * (lvl - 1) + 3 * (lvl // 10)

    def attr(self, lvl: int, key: str) -> float:
        bonus = 2 if key == self.main else 0
        return 10 + bonus + self.shares.get(key, 0.0) * self.points(lvl)

    def lp(self, lvl: int) -> float:
        # wie boss_scaling.py: +2 Zweitattribut auf KON beim Krieger (stats.md-Tabelle)
        kon = self.attr(lvl, "constitution") + (2 if self.name == "Krieger" else 0)
        return 50 + 10 * kon + self.lp_factor * lvl

    def armor(self, lvl: int) -> float:
        return self.armor_base + self.armor_per * lvl

    def weapon(self, lvl: int) -> float:
        w = D_DER["weaponDamage"]
        return w["base"] + w["perItemLevel"] * lvl

    def dmg_per_hit(self, lvl: int) -> float:
        return self.weapon(lvl) * (1 + self.attr(lvl, self.main) / D_DER["damage"]["attributeDivisor"])

    def eff_factor(self, lvl: int, enemy_dex: float = 10.0, enemy_level: int | None = None) -> float:
        """Erwarteter Schadensfaktor je Angriff (Treffer, Krit, Streiftreffer)."""
        lv = enemy_level if enemy_level is not None else lvl
        acc = D_DER["accuracy"]
        p = acc["perLevel"] * lvl + acc["perDexterity"] * self.attr(lvl, "dexterity") + acc["perActionAttribute"] * self.attr(lvl, self.main)
        e = D_DER["evasion"]["perLevel"] * lv + D_DER["evasion"]["perDexterity"] * enemy_dex
        h = hit_chance(p, e)
        c = crit_chance(self.attr(lvl, "dexterity"))
        graze = D_DER["hitChance"]["grazeDamageFactor"]
        return h * (1 - c) + h * c * D_DER["crit"]["damageFactor"] + (1 - h) * graze

    def evasion(self, lvl: int) -> float:
        return D_DER["evasion"]["perLevel"] * lvl + D_DER["evasion"]["perDexterity"] * self.attr(lvl, "dexterity")


WARRIOR = Build("Krieger", {"strength": 0.55, "constitution": 0.35, "dexterity": 0.10}, 12, 6, 6, "strength")
MAGE = Build("Magier", {"intelligence": 0.55, "wisdom": 0.25, "constitution": 0.20}, 6, 2, 2, "intelligence")


def rotation_factor(skills: dict, basic_cd: float, pool: float, regen_fn, total: float = 120.0) -> float:
    """Zeitschrittsimulation: Skillfaktor je Sekunde (Basisangriff = 1,0 je Schlag)."""
    t, dt = 0.0, 0.05
    ready = {k: 0.0 for k in skills}
    last_gcd, last_spend, last_basic = -9.0, -9.0, -9.0
    res, got = pool, 0.0
    while t < total:
        res = min(pool, res + regen_fn(t, last_spend) * dt)
        used = False
        if t - last_gcd >= 0.5:
            best = None
            for k, s in skills.items():
                if ready[k] <= t and res >= s["cost"] and (best is None or s["f"] > skills[best]["f"]):
                    best = k
            if best:
                s = skills[best]
                ready[best], last_gcd, last_spend = t + s["cd"], t, t
                res -= s["cost"]
                got += s["f"]
                used = True
        if not used and t - last_basic >= basic_cd:
            last_basic = t
            got += 1.0
        t += dt
    return got / total


def player_dps(build: Build, lvl: int) -> float:
    """Schaden/s mit Basisangriff und Skills bei vollem Einsatz (ohne Uptime), gegen Boss (Ausweichen 2L + 10)."""
    basic_cd = combat["basicAttack"]["cooldownSeconds"]
    if build is WARRIOR:
        pool = D_DER["stamina"]["base"] + build.attr(lvl, "constitution") + 0.5 * build.attr(lvl, "dexterity")
        regen = D_DER["staminaRegen"]["perSecond"]
        delay = D_DER["staminaRegen"]["delaySeconds"]
        f = rotation_factor(WARRIOR_SKILLS, basic_cd, pool, lambda t, last: regen if t - last >= delay else 0.0)
    else:
        mana = D_DER["mana"]
        pool = mana["base"] + mana["perIntelligence"] * build.attr(lvl, "intelligence") + mana["perWisdom"] * build.attr(lvl, "wisdom") + mana["perLevel"] * lvl
        base_regen = D_DER["manaRegen"]["fractionOfMana"] * pool + D_DER["manaRegen"]["perWisdom"] * build.attr(lvl, "wisdom")
        combat_s = load("skillCast")["combatSeconds"]
        mult = D_DER["manaRegen"]["combatMultiplier"]
        f = rotation_factor(MAGE_SKILLS, basic_cd, pool, lambda t, last: base_regen * (mult if t - last < combat_s else 1.0), total=240.0)
    return f * build.dmg_per_hit(lvl) * build.eff_factor(lvl, 10.0)


# --- 1. Erfahrung Stufe 1-10 -----------------------------------------------------------------
def xp_to_next(lvl: int) -> int:
    x = prog["xpToNextLevel"]
    return round(x["factor"] * lvl ** x["exponent"] / x["roundTo"]) * x["roundTo"]


def starter_factor(layer: int) -> float:
    """Einstiegsbonus (D-0021): voll bis untilLayer, dann linear auf 0 bei fadeEndLayer.
    Muss Progression.starterFactor im Code entsprechen. Ohne fadeEndLayer: alter Sprung nach untilLayer."""
    s = prog["starterBonus"]
    if layer <= s["untilLayer"]:
        return 1 + s["xpBonus"]
    end = s.get("fadeEndLayer")
    if end is None or end <= s["untilLayer"] or layer >= end:
        return 1.0
    return 1 + s["xpBonus"] * (end - layer) / (end - s["untilLayer"])


def xp_per_kill(level: int, xp_factor: float = 1.0, elite: bool = False) -> int:
    m = combat["monster"]
    base = m["baseXp"] * level ** m["xpLevelExponent"] * xp_factor
    if elite:
        base *= m["eliteXpFactor"]
    base *= starter_factor(level)  # Simulation: Ebene = Stufe
    return max(1, math.floor(base + 0.5))


def section_xp() -> None:
    print("\n### Erfahrung je Kill und Zeit je Stufe (gleichstufige Gegner, Ebene = Stufe)\n")
    print("| Stufe | Starterfaktor | XP bis nächste | XP je Kill (normal) | Kills | Minuten (6 Kills/min) | Minuten gesamt |")
    print("|---|---|---|---|---|---|---|")
    total = 0.0
    times = {}
    minutes_by_level = {}
    for lvl in range(1, 13):
        xp = xp_per_kill(lvl)
        kills = xp_to_next(lvl) / xp
        minutes = kills / KILLS_PER_MINUTE
        total += minutes
        times[lvl + 1] = total
        minutes_by_level[lvl] = minutes
        print(f"| {lvl} | {starter_factor(lvl):.2f} | {xp_to_next(lvl)} | {xp} | {kills:.0f} | {minutes:.1f} | {total:.1f} |")
    print(f"\nStufe 5 nach {times[5]:.0f} min, Stufe 10 nach {times[10] / 60:.2f} h.")
    expect(10 <= times[5] <= 20, f"Stufe 5 nach {times[5]:.1f} min (Ziel rund 15)")
    expect(times[10] <= 120, f"Stufe 10 nach {times[10]:.0f} min (Ziel unter 2 h)")
    # Kein Sprung (D-0021): die Zeit je Stufe waechst von Stufe zu Stufe, jeder Schritt hoechstens MAX_STEP_MINUTES
    # (vorher: Sprung von 7,9 auf 14,3 min = +6,4 min bei Stufe 5 auf 6).
    for lvl in range(2, 13):
        step = minutes_by_level[lvl] - minutes_by_level[lvl - 1]
        expect(0 < step <= MAX_STEP_MINUTES, f"Zeit je Stufe {lvl - 1}->{lvl}: Schritt {step:+.1f} min (erlaubt 0 bis {MAX_STEP_MINUTES})")
    s = prog["starterBonus"]
    expect(starter_factor(s["fadeEndLayer"]) == 1.0 and starter_factor(s["fadeEndLayer"] - 1) > 1.0, "Starterbonus endet nicht genau bei fadeEndLayer")
    expect(all(starter_factor(n) >= starter_factor(n + 1) for n in range(1, 30)), "Starterbonus steigt wieder")
    expect(8 <= s["fadeEndLayer"] <= 12, f"fadeEndLayer {s['fadeEndLayer']} nicht etwa Stufe 10")
    # Kontrolle: Anteil der Kill-XP an der Soll-Kurve 28 L^1.1 (mit Starterbonus als Obergrenze)
    pm = prog["xpPerMinute"]
    for lvl in (3, 6, 9, 11, 12):
        rate = xp_per_kill(lvl) * KILLS_PER_MINUTE
        target = pm["factor"] * lvl ** pm["exponent"] * KILL_SHARE_OF_XP * starter_factor(lvl)
        expect(abs(rate / target - 1) < 0.15, f"XP/min Stufe {lvl}: {rate:.0f} statt {target:.0f}")


def section_death() -> None:
    """Todesregeln (D-0021): Erfahrungsschuld ab Ebene 11. Pruefung: mild, also Zeitverlust je Tod klein."""
    d = combat["death"]
    expect(d["freeUntilLayer"] == 10, "death.freeUntilLayer != 10 (D-0021: Ebenen 1-10 ohne Strafe)")
    expect(0 < d["debtFractionOfLevelXp"] <= d["maxDebtFractionOfLevelXp"] <= 0.25, "death: Schuldanteile ungueltig")
    expect(0 < d["repayShare"] <= 1, "death.repayShare nicht in (0, 1]")
    print("\n### Todesschuld ab Ebene 11 (Erfahrungsschuld, nie Stufenverlust)\n")
    print("| Stufe | XP bis nächste | Schuld je Tod | Obergrenze | Spielzeit je Tod (min) | Obergrenze (min) |")
    print("|---|---|---|---|---|---|")
    pm = prog["xpPerMinute"]
    for lvl in (11, 15, 20, 30, 50, 70, 99):
        need = xp_to_next(lvl) if lvl < 99 else round(prog["xpToNextLevel"]["factor"] * 99 ** prog["xpToNextLevel"]["exponent"] / 10) * 10
        debt = math.ceil(need * d["debtFractionOfLevelXp"])
        cap = math.ceil(need * d["maxDebtFractionOfLevelXp"])
        rate = pm["factor"] * lvl ** pm["exponent"]  # Soll-XP je Minute
        minutes = debt / rate  # Die Schuld frisst repayShare der XP; die Zeit, bis sie weg ist, ist (debt / repayShare) / rate, der Verlust nur debt / rate
        cap_min = cap / rate
        print(f"| {lvl} | {need} | {debt} | {cap} | {minutes:.1f} | {cap_min:.1f} |")
        expect(minutes <= 10 and cap_min <= 30, f"Todesschuld Stufe {lvl}: {minutes:.1f} min je Tod, Obergrenze {cap_min:.1f} min (zu hart)")


# --- 2. Wald-Gegner ----------------------------------------------------------------------------
def monster_stats(mid: str, level: int) -> dict:
    d, m = forest["defaults"], forest["monsters"][mid]
    elite = m["elite"]
    hp = m["hpFactor"] * ml(level) * (stats["monster"]["elite"]["hpFactor"] if elite else 1)
    dmg = m["damageFactor"] * ms(level) * (stats["monster"]["elite"]["damageFactor"] if elite else 1)
    interval = m.get("attackIntervalSeconds", d["attackIntervalSeconds"])
    armor = m.get("armor", d["armor"])
    return dict(
        hp=hp,
        dmg=dmg,
        interval=interval,
        speed=m.get("moveSpeed", d["moveSpeed"]),
        range=m.get("attackRange", d["attackRange"]),
        armor=armor["base"] + armor["perLevel"] * level,
        group=(m.get("group", d["group"])["min"], m.get("group", d["group"])["max"]),
        xp=xp_per_kill(level, m.get("xpFactor", d["xpFactor"]), elite),
    )


def ability_dps(mid: str, level: int) -> float:
    """Zusaetzlicher Schaden/s aus Faehigkeiten (Naeherung, trifft nicht immer)."""
    m = forest["monsters"][mid]
    extra = 0.0
    for a in m.get("abilities", []):
        k = a["kind"]
        if k in ("leap", "charge", "groundMarker", "dive") and "cooldownSeconds" in a:
            extra += a["damageFactor"] * ms(level) * (1.5 if m["elite"] else 1) * 0.5 / a["cooldownSeconds"]  # Haelfte trifft (Telegraph)
        elif k == "dotZone":
            extra += a["tickDamageFactor"] * ms(level) * (a["zoneSeconds"] / a["tickSeconds"]) * 0.5 / a["cooldownSeconds"]
    return extra


def fight(build: Build, level: int, mid: str, count: int) -> tuple[float, float, float]:
    """(Sekunden bis alle tot, LP-Verlust in Anteilen, Treffer bis ein Gegner faellt)."""
    s = monster_stats(mid, level)
    m = forest["monsters"][mid]
    p_hit = build.dmg_per_hit(level) * build.eff_factor(level, 10.0)
    p_hit *= 1 - protection(s["armor"], level)
    cd = combat["basicAttack"]["cooldownSeconds"]
    hits = math.ceil(s["hp"] / p_hit)
    kill_time = hits * cd + SWITCH_SECONDS
    # Monster gegen Spieler: Ruestung des Spielers 0 (MVP, T-0018), Monster ohne Krit, Streiftreffer bei Fehlwurf
    mp = D_DER["accuracy"]["perLevel"] * level + D_DER["accuracy"]["perDexterity"] * combat["monster"]["dexterity"]
    mh = hit_chance(mp, build.evasion(level))
    m_eff = mh + (1 - mh) * D_DER["hitChance"]["grazeDamageFactor"]
    dps_one = s["dmg"] * m_eff / s["interval"] + ability_dps(mid, level) * m_eff
    # freie Zeit des Fernkaempfers bis Nahkampfgegner heran sind
    free = 0.0
    if build is MAGE and m.get("attackKind", "melee") == "melee":
        free = max(0.0, (combat["basicAttack"]["rangeByAttribute"]["intelligence"] - s["range"]) / s["speed"])
    t, taken, alive = free, 0.0, count
    for _ in range(count):
        taken += alive * dps_one * kill_time
        t += kill_time
        alive -= 1
    # der Fernkaempfer trifft waehrend der freien Zeit schon: zieht den ersten Kill um 'free' vor
    if free > 0:
        saved = min(free, kill_time) * count * dps_one
        taken = max(0.0, taken - saved)
        t = max(t - free, 0.0)
    return t, taken / build.lp(level), float(hits)


def section_monsters() -> None:
    print("\n### Wald-Gegner (Stufenbereich laut bestiary.md)\n")
    print(
        "| Gegner | Rolle | Stufen | Gruppe | LP (min/max Stufe) | Schaden/Treffer | Treffer bis tot (Krieger) | XP/Kill | "
        "LP-Verlust Krieger (Gruppe) | LP-Verlust Magier (Gruppe) |"
    )
    print("|---|---|---|---|---|---|---|---|---|---|")
    for mid, m in forest["monsters"].items():
        lo, hi = m["levelMin"], m["levelMax"]
        slo, shi = monster_stats(mid, lo), monster_stats(mid, hi)
        grp = slo["group"]
        count = round((grp[0] + grp[1]) / 2 + 0.01)  # Mittel, aufgerundet bei .5
        worst = {}
        for b in (WARRIOR, MAGE):
            losses = []
            for lvl in (lo, hi):
                _, loss, hits = fight(b, lvl, mid, count)
                losses.append(loss)
                if b is WARRIOR:
                    limit_hits = 14 if m["elite"] else (8.5 if mid == "rindenwaechter" else 5.5)
                    expect(2.5 <= hits <= limit_hits, f"{mid} Stufe {lvl}: {hits:.0f} Treffer bis tot (Grenze {limit_hits})")
            worst[b.name] = max(losses)
            limit = 0.55 if m["elite"] else 0.40
            expect(max(losses) <= limit, f"{mid}: LP-Verlust {b.name} {max(losses):.0%} > {limit:.0%}")
        _, _, hits_lo = fight(WARRIOR, lo, mid, 1)
        _, _, hits_hi = fight(WARRIOR, hi, mid, 1)
        print(
            f"| {mid} | {m['role']}{' (Elite)' if m['elite'] else ''} | {lo}-{hi} | {grp[0]}-{grp[1]} | "
            f"{slo['hp']:.0f} / {shi['hp']:.0f} | {slo['dmg']:.1f} / {shi['dmg']:.1f} | {hits_lo:.0f} / {hits_hi:.0f} | "
            f"{slo['xp']} / {shi['xp']} | {worst['Krieger']:.0%} | {worst['Magier']:.0%} |"
        )
        # Fairness: Spezialangriffe mit Vorwarnung
        for a in m.get("abilities", []):
            if "telegraphSeconds" in a:
                expect(a["telegraphSeconds"] >= forest["defaults"]["minTelegraphSeconds"], f"{mid}/{a['id']}: Vorwarnung zu kurz")
        # Bestiary-Konsistenz
        expect(m["levelMin"] <= m["levelMax"] <= 10, f"{mid}: Stufen ausserhalb Wald")
        expect(combat["monster"]["leashDistance"] >= m.get("aggroRange", forest["defaults"]["aggroRange"]), f"{mid}: Leine kuerzer als Aggro")
        expect(m.get("leashDistance", forest["defaults"]["leashDistance"]) >= max(m.get("aggroRange", 20), m.get("attackRange", 6)), f"{mid}: Leine zu kurz")


# --- 3. Boss ------------------------------------------------------------------------------------
def boss_numbers() -> None:
    sc = bosses["scaling"]
    prof = bosses["profiles"]["knorrmahd"]
    lvl = prof["level"]
    base_me = sc["bossTypes"]["theme"]["lpMonsterEquivalentsAtReference"]
    dps_w = player_dps(WARRIOR, lvl)
    dps_m = player_dps(MAGE, lvl)
    avg_dps = (dps_w + dps_m) / 2
    print("\n### Spielerleistung Stufe 10 (Basisangriff + Skills, volle Uptime)\n")
    print(f"- Krieger: {dps_w:.0f} Schaden/s ({WARRIOR.dmg_per_hit(lvl):.0f} je Treffer), Magier: {dps_m:.0f} Schaden/s")
    print(f"- stats.md nimmt 1 Treffer/s an: Krieger {WARRIOR.dmg_per_hit(lvl) * WARRIOR.eff_factor(lvl):.0f} Schaden/s")
    print(f"- Verhältnis Simulation / Annahme: {dps_w / (WARRIOR.dmg_per_hit(lvl) * WARRIOR.eff_factor(lvl)):.2f}")

    # Phasen
    phases = prof["phases"]
    summon = prof["summon"]
    life = prof["addLifetimeAssumptionSeconds"]

    def phase_reduction(ph: dict) -> float:
        for a in ph["abilities"]:
            if a["kind"] == "summonWave":
                uptime = min(1.0, life / a["cooldownSeconds"])
                return 1 - uptime * (1 - summon["damageTakenFactorWhileAlive"])
        return 1.0

    print("\n### Boss Urahn Knorrmahd (Stufe 10)\n")
    print("| n | LP | Zielzeit Krieger | Zielzeit Magier | Zielzeit Mittel |")
    print("|---|---|---|---|---|")
    times = {}
    for n in (1, 2, 4, 8, 20):
        hp = base_me * (n / sc["referenceGroup"]) ** sc["lpExponent"] * ml(lvl) * prof["hpFactor"]
        t = {}
        for key, dps in (("war", dps_w), ("mage", dps_m), ("avg", avg_dps)):
            total = 0.0
            for ph in phases:
                share = ph["fromLpFraction"] - ph["toLpFraction"]
                total += hp * share / (n * dps * UPTIME_BOSS * phase_reduction(ph))
            total += prof["phaseChange"]["invulnerableSeconds"] * (len(phases) - 1)
            t[key] = total / 60
        times[n] = t
        print(f"| {n} | {hp:,.0f} | {t['war']:.1f} min | {t['mage']:.1f} min | {t['avg']:.1f} min |".replace(",", " "))
    expect(7.0 <= times[1]["avg"] <= 9.0, f"Boss solo {times[1]['avg']:.1f} min (Ziel 8)")
    expect(4.3 <= times[4]["avg"] <= 5.7, f"Boss n=4 {times[4]['avg']:.1f} min (Ziel 5)")
    expect(2.2 <= times[20]["avg"] <= 3.6, f"Boss n=20 {times[20]['avg']:.1f} min (Ziel 2,9)")

    # Schaden und Vorwarnung (solo und n = 4)
    print("\n| n | Schaden je Treffer (Einzelhieb) | größter Einzeltreffer | Treffer bis Krieger fällt (mit Rüstung) | Treffer bis Magier fällt | Anteil angekündigter Schaden | Ausweichquote solo (Krieger, mit Tränken) |")
    print("|---|---|---|---|---|---|---|")
    k_lp, m_lp = WARRIOR.lp(lvl), MAGE.lp(lvl)
    k_arm, m_arm = WARRIOR.armor(lvl), MAGE.armor(lvl)
    for n in (1, 4, 20):
        dmg_factor = sc["bossTypes"]["theme"]["damageFactorBase"] + sc["damagePerExtraParticipant"] * max(0, n - sc["referenceGroup"])
        raw = ms(lvl) * dmg_factor
        markers_base = sc["groundMarkers"]["base"] + n // sc["groundMarkers"]["perParticipants"]
        waves = summon_count = sc["summonsPerWave"]["base"] + n // sc["summonsPerWave"]["perParticipants"]
        tele_total = untele_total = 0.0
        time_total = 0.0
        potential = 0.0  # Schaden auf den Spieler mit Aggro, wenn er nie ausweicht (vor Ruestung)
        biggest = 0.0
        hp = base_me * (n / sc["referenceGroup"]) ** sc["lpExponent"] * ml(lvl) * prof["hpFactor"]
        for ph in phases:
            share = ph["fromLpFraction"] - ph["toLpFraction"]
            dur = hp * share / (n * avg_dps * UPTIME_BOSS * phase_reduction(ph))
            time_total += dur
            dm = ph["damageMultiplier"]
            rate_t = 0.0
            rate_u = 0.0
            for a in ph["abilities"]:
                if a["kind"] == "singleHit":
                    rate_t += raw * dm * a["damageFactor"] / sc["attackIntervalSeconds"]
                    biggest = max(biggest, raw * dm * a["damageFactor"])
                elif a["kind"] == "areaCircle":
                    rate_t += raw * dm * a["damageFactor"] / (sc["attackIntervalSeconds"] * a["everyNthAttack"])
                    biggest = max(biggest, raw * dm * a["damageFactor"])
                elif a["kind"] == "groundMarkers":
                    markers = markers_base + a["extraMarkers"]
                    # solo: jede Markierung zielt auf den einen Spieler; bei n>1 trifft im Mittel ein Marker je Spieler nur 1/n
                    per_player = markers if n == 1 else markers / n
                    rate_t += per_player * raw * dm * a["damageFactor"] / a["cooldownSeconds"]
                    biggest = max(biggest, raw * dm * a["damageFactor"])
                elif a["kind"] == "summonWave":
                    # Adds: nicht angekuendigt; pro Add (lifetime - 2 s Anlauf) / Schlagabstand Treffer, Rohschaden Stufe 9
                    hits = max(0.0, (life - 2.0) / forest["defaults"]["attackIntervalSeconds"])
                    per_add = hits * ms(summon["level"]) * forest["monsters"]["wurzelkriecher"]["damageFactor"]
                    rate_u += waves * per_add / a["cooldownSeconds"] / (1 if n == 1 else n)
            tele_total += rate_t * dur
            untele_total += rate_u * dur
        share_t = tele_total / (tele_total + untele_total)
        expect(share_t >= sc["fairness"]["minTelegraphedDamageShare"], f"Boss n={n}: angekuendigter Schaden {share_t:.0%}")
        expect(biggest < m_lp * 0.5, f"Boss n={n}: groesster Treffer {biggest:.0f} >= 50 % der Magier-LP")
        k_hit = raw * (1 - protection(k_arm, lvl))
        m_hit = raw * (1 - protection(m_arm, lvl))
        solo = "–"
        if n == 1:
            total_dmg = (tele_total + untele_total) * (1 - protection(k_arm, lvl))
            heal = math.floor(time_total / potion["cooldownSeconds"]) * potion["fractionOfMaxHp"] * k_lp
            need = max(0.0, 1 - (k_lp + heal) / total_dmg)
            solo = f"{need:.0%}"
            expect(0.70 <= need <= 0.88, f"Boss solo: Ausweichquote {need:.0%} (Ziel 70-88 %)")
        print(
            f"| {n} | {raw:.0f} | {biggest:.0f} | {k_lp / k_hit:.1f} | {m_lp / m_hit:.1f} | {share_t:.0%} | {solo} |"
        )
    print(f"\nAdds je Welle: n=1: {1 + 1 // 3}, n=4: {1 + 4 // 3}, n=20: {1 + 20 // 3}; Markierungen: n=1: {1 + 1 // 2}, n=4: {1 + 4 // 2}, n=20: {1 + 20 // 2} (plus 1 in Phase 3).")
    expect(1 + 20 // sc["summonsPerWave"]["perParticipants"] <= summon["maxAlive"], "Adds je Welle ueber maxAlive")
    # Phasenschwellen lueckenlos
    prev = 1.0
    for ph in phases:
        expect(abs(ph["fromLpFraction"] - prev) < 1e-9, "Phasenschwellen nicht lueckenlos")
        prev = ph["toLpFraction"]
    expect(prev == 0.0, "letzte Phase endet nicht bei 0")


def main() -> int:
    section_xp()
    section_death()
    section_monsters()
    boss_numbers()
    if failures:
        print("\nFEHLER:")
        for f in failures:
            print(" -", f)
        return 1
    print("\nAlle Ziele erfüllt.")
    return 0


if __name__ == "__main__":
    sys.exit(main())

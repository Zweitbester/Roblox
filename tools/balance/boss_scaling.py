"""Simulation: Boss-Skalierung nach Gruppengroesse (T-0008).

Rechnet die Tabellen in design/systems/stats.md (Abschnitt "Bosse") nach.
Nur Standardbibliothek. Aufruf:  .venv/Scripts/python tools/balance/boss_scaling.py

Die Werte werden aus data/balance/bosses.json, stats.json und data/items/consumables.json gelesen
(T-0011). Im Skript stehen nur noch die Annahmen zur Spielerleistung.
"""

from __future__ import annotations

import json
import math
from pathlib import Path

# --- Werte aus data/balance (T-0011: nicht mehr in diesem Skript festgeschrieben) ----------
ROOT = Path(__file__).resolve().parents[2]
_BOSSES = json.loads((ROOT / "data" / "balance" / "bosses.json").read_text(encoding="utf-8"))
_STATS = json.loads((ROOT / "data" / "balance" / "stats.json").read_text(encoding="utf-8"))
_ITEMS = ROOT / "data" / "items"
_POTIONS = json.loads((_ITEMS / "consumables.json").read_text(encoding="utf-8"))["potions"]["heal"]
_SC = _BOSSES["scaling"]

REF_GROUP = _SC["referenceGroup"]  # Referenzgruppe
RAID_MAX = _BOSSES["participation"]["raidMax"]  # max. Teilnehmer je Kampf
LP_EXP = _SC["lpExponent"]  # Exponent der LP-Skalierung
THEME_BOSS_ME = _SC["bossTypes"]["theme"]["lpMonsterEquivalentsAtReference"]  # Monster-Aequivalente (LP) bei n = 4
HORT_BOSS_ME = _SC["bossTypes"]["hort"]["lpMonsterEquivalentsAtReference"]
THEME_DMG_BASE = _SC["bossTypes"]["theme"]["damageFactorBase"]  # Schadensfaktor bis n = 4
HORT_DMG_BASE = _SC["bossTypes"]["hort"]["damageFactorBase"]
DMG_PER_EXTRA = _SC["damagePerExtraParticipant"]  # je Teilnehmer ueber 4
ATTACK_INTERVAL = _SC["attackIntervalSeconds"]  # s, Einzelangriff auf Ziel mit Aggro
AREA_EVERY = _SC["areaAttackEveryNthAttack"]  # jeder 3. Takt zusaetzlich ein Flaechenangriff auf alle

# Annahmen zur Spielerleistung (stats.md: Normal-Monster faellt nach ~4 Treffern); nur hier, keine Spielwerte
HITS_PER_MONSTER = 4.0
HITS_PER_SECOND = 1.0
UPTIME = 0.7  # Anteil Kampfzeit mit Schaden (Ausweichen, Mechaniken)

# Heiltrank (data/items/consumables.json)
POTION_HEAL = _POTIONS["fractionOfMaxHp"]  # Anteil max. LP
POTION_CD = float(_POTIONS["cooldownSeconds"])  # s

_MON_HP = _STATS["monster"]["hp"]
_MON_DMG = _STATS["monster"]["damage"]


def monster_lp(level: int) -> float:
    return _MON_HP["base"] + _MON_HP["perLevel"] * level + _MON_HP["perLevelSquared"] * level**2


def monster_raw_dmg(level: int) -> float:
    return _MON_DMG["base"] + _MON_DMG["perLevel"] * level


def lp_me(base_me: float, n: int) -> float:
    return base_me * (n / REF_GROUP) ** LP_EXP


def dmg_factor(base: float, n: int) -> float:
    return base + DMG_PER_EXTRA * max(0, n - REF_GROUP)


def seconds_per_me() -> float:
    return HITS_PER_MONSTER / (HITS_PER_SECOND * UPTIME)


def protection(armor: float, attacker_level: int) -> float:
    return min(0.75, armor / (armor + 40 + 12 * attacker_level))


def krieger(level: int) -> tuple[float, float]:
    # Build aus stats.md: 35 % der Punkte in KON, schwere Ruestung 6 + 6L
    points = 2 * (level - 1) + 3 * (level // 10)
    kon = 10 + 2 + 0.35 * points  # +2 Zweitattribut-Annahme wie stats.md-Tabelle
    lp = 50 + 10 * kon + 12 * level
    return lp, 6 + 6 * level


def magier(level: int) -> tuple[float, float]:
    points = 2 * (level - 1) + 3 * (level // 10)
    kon = 10 + 0.20 * points
    lp = 50 + 10 * kon + 6 * level
    return lp, 2 + 2 * level


def table(base_me: float, dmg_base: float, level: int, title: str) -> None:
    spm = seconds_per_me()
    k_lp, k_arm = krieger(level)
    m_lp, m_arm = magier(level)
    print(f"\n### {title} (Stufe {level}, Monster-LP {monster_lp(level):.0f})\n")
    print(
        "| n | LP (Monster-Äquiv.) | Boss-LP | Schadensfaktor | Zielzeit | "
        "Treffer bis Krieger fällt | Treffer bis Magier fällt | "
        "Solo: nötige Ausweichquote Krieger (mit Tränken) |"
    )
    print("|---|---|---|---|---|---|---|---|")
    for n in (1, 2, 3, 4, 5, 8, 10, 15, 20):
        me = lp_me(base_me, n)
        ttk = me * spm / n
        f = dmg_factor(dmg_base, n)
        raw = monster_raw_dmg(level) * f
        k_hit = raw * (1 - protection(k_arm, level))
        m_hit = raw * (1 - protection(m_arm, level))
        solo = "–"
        if n == 1:
            attacks = (ttk / ATTACK_INTERVAL) * (1 + 1 / AREA_EVERY)
            heal = math.floor(ttk / POTION_CD) * POTION_HEAL * k_lp
            allowed = (k_lp + heal) / k_hit
            solo = f"{max(0.0, 1 - allowed / attacks) * 100:.0f} %"
        print(
            f"| {n} | {me:.0f} | {me * monster_lp(level):,.0f} | {f:.2f} | "
            f"{ttk / 60:.1f} min | {k_lp / k_hit:.1f} | {m_lp / m_hit:.1f} | {solo} |".replace(
                ",", " "
            )
        )


def main() -> None:
    table(THEME_BOSS_ME, THEME_DMG_BASE, 50, "Themen-Boss")
    table(HORT_BOSS_ME, HORT_DMG_BASE, 50, "Hort-Boss")
    # Kontrolle: Zielzeiten sind stufenunabhaengig, Solo-Quote je Stufe
    for lvl in (10, 100):
        table(THEME_BOSS_ME, THEME_DMG_BASE, lvl, "Themen-Boss")


if __name__ == "__main__":
    main()

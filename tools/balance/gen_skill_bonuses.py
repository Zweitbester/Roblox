"""Erzeugt data/balance/skillBonuses.json (T-0040, D-0027): Rang-Boni aller aktiven Skills.

Quelle der Daten ist dieses Skript: Die Wirkungs-Definitionen (EFFECTS) legen die Zahlen je Bonus-Rang fest,
die 24 Zweig-Skills haben von Hand gewaehlte Boni (BRANCH_BONUSES), die aktiven Klassen-Skills bekommen
ihre Boni regelbasiert aus Art und Feldern des Skills (Auswahl deterministisch ueber crc32 der Skill-Id).

Aufruf:  C:/Python315/python.exe tools/balance/gen_skill_bonuses.py   (schreibt die Datei; Exit 1 bei Fehlern)
Nur Standardbibliothek. Alle Ideen sind eigen (keine Vorlagen anderer Spiele).
"""

from __future__ import annotations

import json
import sys
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
D = ROOT / "data" / "balance"

BONUS_RANKS = [5, 8, 10]  # Rang, bei dem der 1., 2., 3. Bonus frei wird (skills.json rankUse.bonusRanks)
DAMAGE = ["strike", "area", "zone", "trap", "summon"]
ALL = "all"

# Wirkungen. values: Bonus-Rang (Text) -> Parameter. Fehlt ein Rang, ist die Wirkung dort nicht erlaubt.
# Bedingungen: kinds (Art des Skills), anyField (mindestens eines im Skill), lacksField (keines davon),
# targetNot (Feld target darf nicht so lauten), branches, minCooldownSeconds, minCost.
EFFECTS: dict[str, dict] = {
    "costFactor": {
        "text": "Kosten sinken",
        "kinds": ALL,
        "minCost": 10,
        "values": {"5": {"value": -0.10}, "8": {"value": -0.15}, "10": {"value": -0.20}},
    },
    "cooldownFactor": {
        "text": "Abklingzeit sinkt",
        "kinds": ALL,
        "minCooldownSeconds": 6,
        "values": {"5": {"value": -0.05}, "8": {"value": -0.10}, "10": {"value": -0.15}},
    },
    "distanceAdd": {
        "text": "Reichweite oder Strecke waechst (Studs)",
        "kinds": ALL,
        "anyField": ["rangeStuds", "dashRangeStuds", "teleportStuds", "hopDistanceStuds", "distanceStuds", "dashStuds", "maxRangeStuds", "lineLengthStuds", "lengthStuds"],
        "values": {"5": {"studs": 2}, "8": {"studs": 4}, "10": {"studs": 6}},
    },
    "radiusAdd": {
        "text": "Wirkradius waechst (Studs; bei Durchmesser doppelt)",
        "kinds": ALL,
        "anyField": ["radiusStuds", "areaDiameterStuds"],
        "values": {"5": {"studs": 1.5}, "8": {"studs": 3}, "10": {"studs": 4.5}},
    },
    "durationFactor": {
        "text": "Dauer waechst",
        "kinds": ALL,
        "anyField": ["durationSeconds", "holdSeconds", "stanceSeconds", "lifetimeSeconds", "slowSeconds", "rootSeconds", "poisonSeconds"],
        "values": {"5": {"value": 0.10}, "8": {"value": 0.20}, "10": {"value": 0.30}},
    },
    "extraTargets": {
        "text": "Zusaetzliche Ziele, Geschosse, Wellen oder Begleiter",
        "kinds": ALL,
        "anyField": ["targetsByRank", "projectiles", "waves", "maxActive"],
        "values": {"8": {"count": 1}, "10": {"count": 2}},
    },
    "slowOnHit": {
        "text": "Treffer verlangsamt",
        "kinds": DAMAGE,
        "lacksField": ["slow", "rootSeconds", "slowSeconds"],
        "values": {"5": {"slow": 0.15, "seconds": 1.5}, "8": {"slow": 0.25, "seconds": 2}, "10": {"slow": 0.35, "seconds": 2.5}},
    },
    "stunOnHit": {
        "text": "Treffer betaeubt kurz (nicht Boss, Elite halbe Dauer, hoechstens alle 10 s je Ziel)",
        "kinds": ["strike", "area"],
        "lacksField": ["stunSeconds", "rootSeconds"],
        "values": {"10": {"seconds": 0.8, "internalCooldownSeconds": 10}},
    },
    "armorBreak": {
        "text": "Treffer reisst Ruestung auf",
        "kinds": ["strike", "area", "summon"],
        "lacksField": ["armorBreak"],
        "values": {"8": {"fraction": 0.08, "seconds": 4}, "10": {"fraction": 0.12, "seconds": 5}},
    },
    "critAdd": {
        "text": "Kritische Trefferchance dieses Skills",
        "kinds": ["strike", "area"],
        "values": {"5": {"value": 0.05}, "8": {"value": 0.10}, "10": {"value": 0.15}},
    },
    "bonusVsLowHp": {
        "text": "Mehr Schaden gegen Ziele mit wenig LP",
        "kinds": ["strike", "area"],
        "lacksField": ["bonusVsLowHp"],
        "values": {"8": {"hpBelow": 0.3, "bonus": 0.15}, "10": {"hpBelow": 0.3, "bonus": 0.30}},
    },
    "dotAdd": {
        "text": "Treffer laesst Ziel nachbluten oder brennen",
        "kinds": ["strike"],
        "lacksField": ["dotTicks", "poisonTicks"],
        "values": {"8": {"ticks": 3, "tickFactor": 0.10, "seconds": 3}, "10": {"ticks": 4, "tickFactor": 0.15, "seconds": 4}},
    },
    "resourceRefund": {
        "text": "Erstattet Anteil der Kosten bei Wirkung",
        "kinds": ALL,
        "minCost": 10,
        "values": {"5": {"value": 0.10}, "8": {"value": 0.20}, "10": {"value": 0.30}},
    },
    "lifeSteal": {
        "text": "Heilt Anteil des verursachten Schadens",
        "kinds": ["strike", "area"],
        "values": {"8": {"value": 0.04}, "10": {"value": 0.08}},
    },
    "selfShield": {
        "text": "Schild fuer den Anwender (Anteil der max. LP)",
        "kinds": ALL,
        "values": {"5": {"fraction": 0.03, "seconds": 4}, "8": {"fraction": 0.05, "seconds": 4}, "10": {"fraction": 0.08, "seconds": 5}},
    },
    "moveSpeedOnUse": {
        "text": "Anwender wird kurz schneller",
        "kinds": ALL,
        "values": {"5": {"value": 0.10, "seconds": 2}, "8": {"value": 0.15, "seconds": 3}, "10": {"value": 0.20, "seconds": 3}},
    },
    "damageReductionOnUse": {
        "text": "Anwender erleidet kurz weniger Schaden",
        "kinds": ALL,
        "values": {"8": {"value": 0.10, "seconds": 3}, "10": {"value": 0.15, "seconds": 4}},
    },
    "alliesShare": {
        "text": "Wirkt zu einem Anteil auch auf Verbuendete im Umkreis 10 Studs",
        "kinds": ["heal", "shield", "buff", "cleanse"],
        "targetNot": ["group"],
        "values": {"5": {"value": 0.25, "radiusStuds": 10}, "8": {"value": 0.50, "radiusStuds": 10}, "10": {"value": 0.75, "radiusStuds": 10}},
    },
    "knockbackAdd": {
        "text": "Stoesst zurueck (Studs; Elite halb, Boss nie)",
        "kinds": ["strike", "area"],
        "lacksField": ["knockbackStuds"],
        "values": {"5": {"studs": 1.5}, "8": {"studs": 3}, "10": {"studs": 4}},
    },
    "chargeFactor": {
        "text": "Aufladezeit sinkt",
        "kinds": ALL,
        "anyField": ["chargeSeconds", "castSeconds"],
        "values": {"5": {"value": -0.10}, "8": {"value": -0.20}, "10": {"value": -0.30}},
    },
    "selfCleanse": {
        "text": "Befreit den Anwender bei Einsatz von Verlangsamung (Rang 10: auch Festhalten)",
        "kinds": ALL,
        "minCooldownSeconds": 10,
        "values": {"8": {"removes": ["slow"]}, "10": {"removes": ["slow", "root"]}},
    },
    "echo": {
        "text": "Nachhall: zweiter Treffer nach kurzer Zeit",
        "kinds": ["strike", "area"],
        "anyField": ["factor", "baseFactor"],
        "values": {"10": {"factor": 0.35, "delaySeconds": 1.0}},
    },
    "cooldownResetChance": {
        "text": "Chance, dass die Abklingzeit sofort endet",
        "kinds": ALL,
        "minCooldownSeconds": 8,
        "values": {"8": {"value": 0.10}, "10": {"value": 0.20}},
    },
    "rageOnHit": {
        "text": "Zusaetzliche Wut bei Treffer",
        "kinds": ["strike", "area"],
        "branches": ["melee"],
        "values": {"5": {"amount": 2}, "8": {"amount": 3}, "10": {"amount": 5}},
    },
}

# Von Hand gewaehlte Boni der 24 Zweig-Skills: Rang 5 (klein), Rang 8 (besonderer Effekt), Rang 10 (Meisterschaft).
BRANCH_KINDS = {
    "wuchtschlag": "strike", "fusstritt": "strike", "wirbelhieb": "area", "sturmlauf": "strike",
    "kampfschrei": "buff", "konterhaltung": "buff", "erdspalter": "area", "klingenfuror": "buff",
    "gezielterSchuss": "strike", "rueckzugsschuss": "strike", "faecherschuss": "area", "fangnetz": "debuff",
    "giftpfeil": "strike", "markieren": "debuff", "pfeilhagel": "area", "durchschlagsschuss": "area",
    "funkenlanze": "strike", "heilendeHand": "heal", "frostfessel": "strike", "arkanerSchild": "shield",
    "kettenblitz": "area", "phasenschritt": "mobility", "flammensaeule": "zone", "segenskreis": "heal",
}
BRANCH_BONUSES: dict[str, list[str]] = {
    "wuchtschlag": ["critAdd", "armorBreak", "echo"],
    "fusstritt": ["costFactor", "slowOnHit", "stunOnHit"],
    "wirbelhieb": ["radiusAdd", "knockbackAdd", "resourceRefund"],
    "sturmlauf": ["distanceAdd", "damageReductionOnUse", "cooldownResetChance"],
    "kampfschrei": ["durationFactor", "radiusAdd", "selfShield"],
    "konterhaltung": ["durationFactor", "selfCleanse", "cooldownFactor"],
    "erdspalter": ["distanceAdd", "armorBreak", "stunOnHit"],
    "klingenfuror": ["durationFactor", "damageReductionOnUse", "cooldownFactor"],
    "gezielterSchuss": ["chargeFactor", "critAdd", "bonusVsLowHp"],
    "rueckzugsschuss": ["distanceAdd", "slowOnHit", "cooldownResetChance"],
    "faecherschuss": ["costFactor", "extraTargets", "armorBreak"],
    "fangnetz": ["durationFactor", "distanceAdd", "cooldownFactor"],
    "giftpfeil": ["distanceAdd", "durationFactor", "bonusVsLowHp"],
    "markieren": ["durationFactor", "distanceAdd", "resourceRefund"],
    "pfeilhagel": ["radiusAdd", "slowOnHit", "extraTargets"],
    "durchschlagsschuss": ["distanceAdd", "armorBreak", "echo"],
    "funkenlanze": ["distanceAdd", "critAdd", "echo"],
    "heilendeHand": ["costFactor", "selfShield", "alliesShare"],
    "frostfessel": ["durationFactor", "armorBreak", "stunOnHit"],
    "arkanerSchild": ["durationFactor", "alliesShare", "cooldownFactor"],
    "kettenblitz": ["distanceAdd", "extraTargets", "cooldownResetChance"],
    "phasenschritt": ["distanceAdd", "selfShield", "cooldownResetChance"],
    "flammensaeule": ["radiusAdd", "slowOnHit", "durationFactor"],
    "segenskreis": ["radiusAdd", "durationFactor", "resourceRefund"],
}

# Auswahlreihenfolge der Wirkungen je Bonus-Platz fuer Klassen-Skills
POOLS: list[list[str]] = [
    ["slowOnHit", "knockbackAdd", "rageOnHit", "critAdd", "alliesShare", "moveSpeedOnUse", "radiusAdd", "distanceAdd", "durationFactor", "selfShield", "costFactor", "resourceRefund"],
    ["armorBreak", "dotAdd", "extraTargets", "bonusVsLowHp", "lifeSteal", "alliesShare", "damageReductionOnUse", "selfCleanse", "slowOnHit", "critAdd", "radiusAdd", "durationFactor", "cooldownResetChance", "resourceRefund", "cooldownFactor"],
    ["echo", "stunOnHit", "extraTargets", "bonusVsLowHp", "alliesShare", "lifeSteal", "armorBreak", "critAdd", "radiusAdd", "selfShield", "durationFactor", "cooldownResetChance", "resourceRefund", "cooldownFactor"],
]
PICK_FROM_FIRST = 4  # je Platz wird aus den ersten gueltigen Eintraegen der Liste gewaehlt (Vielfalt, aber besondere Boni zuerst)


def applicable(effect: str, rank_slot: int, kind: str, branch: str, skill: dict) -> str | None:
    """Gibt None zurueck, wenn die Wirkung im Skill erlaubt ist, sonst den Grund."""
    e = EFFECTS.get(effect)
    if e is None:
        return f"unbekannte Wirkung {effect}"
    if str(BONUS_RANKS[rank_slot]) not in e["values"]:
        return f"{effect} nicht bei Rang {BONUS_RANKS[rank_slot]} erlaubt"
    if e["kinds"] != ALL and kind not in e["kinds"]:
        return f"{effect}: Art {kind} nicht erlaubt"
    if "anyField" in e and not any(f in skill for f in e["anyField"]):
        return f"{effect}: keines der Felder {e['anyField']}"
    if any(f in skill for f in e.get("lacksField", [])):
        return f"{effect}: Skill hat bereits {e['lacksField']}"
    if skill.get("target") in e.get("targetNot", []):
        return f"{effect}: Ziel {skill.get('target')} ausgeschlossen"
    if "branches" in e and branch not in e["branches"]:
        return f"{effect}: Zweig {branch} nicht erlaubt"
    if skill.get("cooldownSeconds", 0) < e.get("minCooldownSeconds", 0):
        return f"{effect}: Abklingzeit unter {e['minCooldownSeconds']}"
    if skill.get("cost", 0) < e.get("minCost", 0):
        return f"{effect}: Kosten unter {e['minCost']}"
    return None


def build() -> tuple[dict, list[str]]:
    skills = json.loads((D / "skills.json").read_text(encoding="utf-8"))
    cs = json.loads((D / "classSkills.json").read_text(encoding="utf-8"))["skills"]
    errors: list[str] = []
    out: dict[str, list[str]] = {}
    cast = json.loads((D / "skillCast.json").read_text(encoding="utf-8"))["skills"]
    for bid, b in skills["branches"].items():
        for sid, s0 in b["skills"].items():
            s = {**cast.get(sid, {}), **s0}  # Einsatzdaten (rangeStuds, targeting) gehoeren dazu
            picks = BRANCH_BONUSES[sid]
            assert len(picks) == 3, sid
            for slot, eff in enumerate(picks):
                why = applicable(eff, slot, BRANCH_KINDS[sid], bid, s)
                if why:
                    errors.append(f"{sid}: {why}")
            out[sid] = picks
    for sid, s in cs.items():
        if s["kind"] == "passive":
            continue
        chosen: list[str] = []
        for slot in range(3):
            valid = [e for e in POOLS[slot] if e not in chosen and applicable(e, slot, s["kind"], s["branch"], s) is None]
            if not valid:
                errors.append(f"{sid}: kein gueltiger Bonus fuer Platz {slot + 1}")
                continue
            top = valid[:PICK_FROM_FIRST]
            chosen.append(top[zlib.crc32(f"{sid}:{slot}".encode()) % len(top)])
        out[sid] = chosen
    doc = {
        "version": 1,
        "source": "tools/balance/gen_skill_bonuses.py (erzeugt, nicht von Hand aendern); Spec: design/systems/skills.md, Abschnitt Rang-Boni (D-0027)",
        "bonusRanks": BONUS_RANKS,
        "rule": "Der i-te Eintrag von skills[id] wird bei Rang bonusRanks[i] frei und bleibt danach aktiv. Parameter stehen in effects[id].values[Rang]. Mehrere Boni addieren sich bei gleichem Wirkungstyp nicht, weil ein Skill jede Wirkung nur einmal hat.",
        "effects": EFFECTS,
        "branchKinds": BRANCH_KINDS,
        "skills": out,
    }
    return doc, errors


def main() -> int:
    doc, errors = build()
    if errors:
        print("FEHLER:")
        for e in errors:
            print(" -", e)
        return 1
    (D / "skillBonuses.json").write_text(json.dumps(doc, ensure_ascii=False, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(f"skillBonuses.json: {len(doc['skills'])} Skills, {len(EFFECTS)} Wirkungen")
    return 0


if __name__ == "__main__":
    sys.exit(main())

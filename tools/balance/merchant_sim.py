"""Simulation: Haendler-Lager und Preisfaktoren (T-0011).

Liest data/balance/market.json (merchants.production, prices, dynamicStock) und rechnet fuer
eine Linie/Stufe des Materialhaendlers das Gleichgewicht aus Verkauf durch Spieler (Zufluss I je
Stunde), Verarbeitung im 10-Minuten-Takt (bis zur Kapazitaet), Nachfrage D je Stunde und
5 % Verfall je Stunde. Nur Standardbibliothek.

Aufruf:  python tools/balance/merchant_sim.py
"""

from __future__ import annotations

import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
market = json.loads((ROOT / "data" / "balance" / "market.json").read_text(encoding="utf-8"))

TICK_H = market["dynamicStock"]["tickMinutes"] / 60.0
DECAY_PER_TICK = (1 - market["dynamicStock"]["decayPerHour"]) ** TICK_H
SF = market["prices"]["stockFactor"]
SAT = market["prices"]["saturation"]
PROD = market["merchants"]["production"]


def stock_factor(target: float, stock: float) -> float:
    return min(SF["max"], max(SF["min"], (target / max(stock, 1.0)) ** SF["exponent"]))


def saturation(target: float, stock: float) -> float:
    return min(SAT["max"], max(SAT["min"], SAT["factorNumerator"] * target / (stock + target)))


def simulate(inflow_h: float, demand_h: float, capacity_tick: float, target: float, hours: float = 240.0) -> dict:
    lager, stock = 0.0, 0.0
    ticks = int(hours / TICK_H)
    sold_raw = 0.0
    bought = 0.0
    pay_sum = 0.0
    for _ in range(ticks):
        sat = saturation(target, lager)
        amount = inflow_h * TICK_H
        sold_raw += amount
        pay_sum += amount * sat
        lager += amount
        conv = min(lager, capacity_tick)
        lager -= conv
        stock += conv
        buy = min(stock, demand_h * TICK_H)
        stock -= buy
        bought += buy
        lager *= DECAY_PER_TICK
        stock *= DECAY_PER_TICK
    return {
        "lager": lager,
        "stock": stock,
        "satSell": pay_sum / sold_raw if sold_raw else 1.0,
        "stockFactor": stock_factor(target, stock),
        "unmetDemand": max(0.0, 1 - bought / (demand_h * TICK_H * ticks)) if demand_h else 0.0,
    }


def main() -> None:
    mat = PROD["material"]
    print("Materialhaendler je Linie und Stufe (Gleichgewicht nach 240 h)")
    print(f"Kapazitaet je Linie/Stufe und Takt: Hauptstadt {mat['capacityPerLineTierTick']['capital']}, Dorf {mat['capacityPerLineTierTick']['village']}")
    print("\n| Ort | Zufluss/h | Nachfrage/h | Lager | Bestand | Verkaufsfaktor Spieler | Preisfaktor Kauf | unerfuellte Nachfrage |")
    print("|---|---|---|---|---|---|---|---|")
    for place in ("capital", "village"):
        cap = mat["capacityPerLineTierTick"][place]
        tgt = mat["targetStock"][place]
        for inflow, demand in ((10, 0), (30, 20), (90, 30), (90, 90), (270, 90)):
            r = simulate(inflow, demand, cap, tgt)
            print(
                f"| {'Hauptstadt' if place == 'capital' else 'Dorf'} | {inflow} | {demand} | {r['lager']:.0f} | {r['stock']:.0f} | "
                f"{r['satSell']:.2f} | {r['stockFactor']:.2f} | {r['unmetDemand'] * 100:.0f} % |"
            )
    print("\nLesart: Verkaufsfaktor = Anteil des Ankaufpreises (0,25 x Grundwert), den Spieler wegen Sättigung bekommen (0,4 bis 1,0).")
    print("Ziel: bei normaler Last (Hauptstadt 30 bis 90 Stueck/h je Linie und Stufe, Dorf 10 bis 30) liegt der Verkaufsfaktor >= 0,6 und die unerfuellte Nachfrage < 10 %.")

    eq = PROD["waffenRuestung"]
    print("\nWaffen- und Ruestungshaendler (Eingaben je Takt)")
    print("| Ort | Kapazitaet (Zutaten/Takt) | Gegenstaende je Takt (4 Zutaten) | je Stunde |")
    print("|---|---|---|---|")
    for place in ("capital", "village"):
        cap = eq["capacityInputUnitsPerTick"][place]
        print(f"| {place} | {cap} | {cap / 4:.1f} | {cap / 4 / TICK_H:.0f} |")


if __name__ == "__main__":
    main()

"""Werkbank-Minispiel Taktschmieden (T-0031): Takt, Treffer (Kern/Zone), Fehler.
Spec design/systems/crafting.md: Kern = heller Klang, Zone = dumpf, daneben = Zischen/dumpf."""

from __future__ import annotations

import numpy as np
import sfxlib as S


def strike_core(rng: np.random.Generator, v: int) -> np.ndarray:
    """Kern-Treffer: heller Amboss-Ring."""
    t = S.tvec(0.6)
    f0 = [1500.0, 1400.0, 1620.0][v]
    ring = S.partials(
        t, f0, [1.0, 2.32, 3.87, 5.21], [1.0, 0.6, 0.4, 0.25], [0.28, 0.16, 0.1, 0.06]
    )
    click = S.bp(S.noise(rng, len(t)), 2500, 8000) * S.decay(t, 0.005)
    thud = S.sine(S.glide(t, 300.0, 140.0, 9.0)) * S.pluck_env(t, 0.001, 0.05)
    return S.lp(ring + 0.9 * click + 0.7 * thud, 9000)


def strike_zone(rng: np.random.Generator, v: int) -> np.ndarray:
    """Zonen-Treffer: dumpferer, kuerzerer Klang als der Kern."""
    t = S.tvec(0.4)
    f0 = [820.0, 760.0, 880.0][v]
    ring = S.partials(t, f0, [1.0, 2.32, 3.87], [1.0, 0.5, 0.25], [0.11, 0.06, 0.03])
    click = S.bp(S.noise(rng, len(t)), 1200, 4000) * S.decay(t, 0.006)
    thud = S.sine(S.glide(t, 280.0, 120.0, 9.0)) * S.pluck_env(t, 0.001, 0.06)
    return S.lp(0.8 * ring + 0.7 * click + 1.0 * thud, 3800)


def strike_fail(rng: np.random.Generator, v: int) -> np.ndarray:
    """Fehler: dumpfer Schlag mit weichem Zischen, nicht schrill."""
    t = S.tvec(0.28)
    n = len(t)
    thud = S.sine(S.glide(t, 330.0, 190.0, 8.0)) * S.pluck_env(t, 0.001, 0.05)
    mid = S.harmonic(S.glide(t, 420.0, 280.0, 6.0), count=4, rolloff=2.0) * S.pluck_env(t, 0.002, 0.06)
    hiss = S.bp(S.noise(rng, n), 1500, 4000) * S.attack(t, 0.02) * S.decay(t, 0.07)
    return S.lp(0.8 * thud + 0.9 * mid + 0.45 * hiss, 4000)


def beat_tick(rng: np.random.Generator, v: int) -> np.ndarray:
    """Takt: weicher Holzblock-Tick fuer den Pendel-Takt."""
    t = S.tvec(0.12)
    tick = S.partials(t, 900.0, [1.0, 2.4], [1.0, 0.35], [0.025, 0.012])
    click = S.bp(S.noise(rng, len(t)), 1500, 4000) * S.decay(t, 0.003)
    return S.lp(tick + 0.4 * click, 5000)


RECIPES = [
    S.Recipe("sfx_c_werkbank_kern", "C", 3, strike_core, "Minispiel: Treffer im Kern (craft.mg.hit.core)"),
    S.Recipe("sfx_c_werkbank_zone", "C", 3, strike_zone, "Minispiel: Treffer in der Zone (hit.zone)"),
    S.Recipe("sfx_b_werkbank_fehl", "B", 1, strike_fail, "Minispiel: daneben/knapp (hit.near, hit.miss)"),
    S.Recipe("sfx_b_werkbank_takt", "Bq", 1, beat_tick, "Minispiel: Pendel-Takt (leise, B-leise)"),
]

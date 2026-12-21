"""Sammel-SFX (T-0031): Holz, Erz, Kraut, Kristall (Klasse A, je 4 Varianten).
Linien nach data/items/materials.json: ore, wood, herb, hide, crystal. Haut ist nicht Teil dieses Tickets."""

from __future__ import annotations

import numpy as np
import sfxlib as S


def gather_wood(rng: np.random.Generator, v: int) -> np.ndarray:
    """Axthieb in Holz: hohler Schlag, Holz-Resonanz, kleine Splitter."""
    t = S.tvec(0.4)
    fb = [300.0, 270.0, 330.0, 285.0][v]
    thock = S.sine(S.glide(t, fb * 1.3, fb * 0.8, 9.0)) * S.pluck_env(t, 0.001, 0.06)
    hollow = S.partials(
        t, [430.0, 400.0, 460.0, 415.0][v], [1.0, 1.85, 2.7], [0.6, 0.4, 0.25], [0.06, 0.04, 0.03]
    )
    crack = S.bp(S.noise(rng, len(t)), 800, 3500) * S.decay(t, 0.01)
    out = 0.8 * thock + 1.0 * hollow + 0.9 * crack
    for _ in range(2):  # Splitter
        st = rng.uniform(0.06, 0.2)
        tb = S.tvec(0.03)
        S.place(out, S.bp(S.noise(rng, len(tb)), 2500, 5500) * S.decay(tb, 0.005), st, 0.3)
    return S.hp(out, 170)


def gather_ore(rng: np.random.Generator, v: int) -> np.ndarray:
    """Spitzhacke auf Erz: Klick, metallisches Klingen, dumpfer Unterschlag."""
    t = S.tvec(0.45)
    f0 = [1050.0, 980.0, 1130.0, 1010.0][v]
    clink = S.partials(t, f0, [1.0, 2.76, 5.4], [0.7, 0.45, 0.25], [0.14, 0.07, 0.035])
    click = S.bp(S.noise(rng, len(t)), 2000, 7000) * S.decay(t, 0.005)
    thud = S.sine(S.glide(t, 260.0, 120.0, 9.0)) * S.pluck_env(t, 0.001, 0.05)
    grit = S.bp(S.noise(rng, len(t)), 1500, 4500) * S.decay(t, 0.03) * 0.4
    return S.lp(1.0 * clink + 1.0 * click + 0.8 * thud + grit, 8000)


def gather_herb(rng: np.random.Generator, v: int) -> np.ndarray:
    """Kraut pfluecken: scharfes Schnipp, weiches Blatt-Rascheln, kleiner heller Ton."""
    t = S.tvec(0.42)
    n = len(t)
    snip = S.bp(S.noise(rng, n), 2500, 6000) * S.decay(t, 0.012)
    rustle = S.bp(S.noise(rng, n), 1800, 5500)
    am = np.zeros(n)
    for st in (0.03, 0.09 + 0.02 * v, 0.17):  # mehrere kurze Raschel-Impulse
        tb = S.tvec(0.09)
        S.place(am, S.attack(tb, 0.006) * S.decay(tb, 0.035), st, 1.0)
    f = [880.0, 988.0, 784.0, 932.0][v]
    tt = S.tvec(0.3)
    tone = S.sine(f, len(tt)) * S.pluck_env(tt, 0.004, 0.07)
    out = 1.0 * snip + 0.7 * rustle * am
    S.place(out, tone, 0.05, 0.35)
    return out


def gather_crystal(rng: np.random.Generator, v: int) -> np.ndarray:
    """Kristall: heller Glas-Ping aus D-Pentatonik mit kurzem Funkeln."""
    t = S.tvec(0.5)
    f = S.semitones(1174.66, [0, 4, 7, 9][v])  # D6, F#6, A6, B6
    ping = S.partials(
        t, f, [1.0, 2.41, 3.9, 5.6], [1.0, 0.45, 0.25, 0.12], [0.22, 0.12, 0.07, 0.04]
    )
    click = S.bp(S.noise(rng, len(t)), 3000, 8000) * S.decay(t, 0.004)
    out = ping + 0.5 * click
    for k in range(3):
        tb = S.tvec(0.12)
        sp = S.sine(f * [2.0, 1.5, 2.5][k], len(tb)) * S.pluck_env(tb, 0.001, 0.03)
        S.place(out, sp, 0.05 + 0.06 * k, 0.25)
    return out


RECIPES = [
    S.Recipe("sfx_a_sammeln_holz", "A", 4, gather_wood, "Sammeln Holz (Gather erfolgreich)"),
    S.Recipe("sfx_a_sammeln_erz", "A", 4, gather_ore, "Sammeln Erz"),
    S.Recipe("sfx_a_sammeln_kraut", "A", 4, gather_herb, "Sammeln Kraut"),
    S.Recipe("sfx_a_sammeln_kristall", "A", 4, gather_crystal, "Sammeln Kristall"),
]

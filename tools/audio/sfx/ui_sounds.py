"""UI- und Belohnungs-SFX (T-0031, T-0046): Kauf, Verkauf, Fenster auf/zu, Ressource fehlt,
Stufenaufstieg (Signatur), Skill-Rangaufstieg."""

from __future__ import annotations

import numpy as np
import sfxlib as S


def buy(rng: np.random.Generator, v: int) -> np.ndarray:
    """Kauf: zwei aufsteigende Muenz-Pings."""
    t = S.tvec(0.28)
    out = np.zeros(len(t))
    for f, s in [(1568.0, 0.0), (2093.0, 0.07)]:
        tb = S.tvec(0.22)
        p = S.partials(tb, f, [1.0, 2.76, 5.4], [1.0, 0.4, 0.15], [0.09, 0.04, 0.02])
        S.place(out, p, s, 1.0)
    click = S.bp(S.noise(rng, len(t)), 3000, 8000) * S.decay(t, 0.004)
    return out + 0.4 * click


def sell(rng: np.random.Generator, v: int) -> np.ndarray:
    """Verkauf: klimpernde Muenzen, abwaerts (Geld kommt in die Hand)."""
    t = S.tvec(0.28)
    out = np.zeros(len(t))
    for f, s, g in [(2093.0, 0.0, 0.9), (1760.0, 0.055, 1.0), (1397.0, 0.11, 0.9)]:
        tb = S.tvec(0.18)
        p = S.partials(tb, f, [1.0, 2.76, 5.4], [1.0, 0.4, 0.15], [0.06, 0.03, 0.015])
        click = S.bp(S.noise(rng, len(tb)), 3000, 8000) * S.decay(tb, 0.003)
        S.place(out, p + 0.5 * click, s, g)
    return out


def window_open(rng: np.random.Generator, v: int) -> np.ndarray:
    """Fenster auf: kurzer aufsteigender Hauch mit weichem Ton."""
    t = S.tvec(0.2)
    n = len(t)
    sweep = S.bp(S.noise(rng, n), 900, 3200) * np.sin(np.pi * np.clip(t / t[-1], 0, 1)) ** 1.5
    f = np.linspace(560.0, 780.0, n)
    tone = S.sine(f) * S.attack(t, 0.01) * S.decay(t, 0.08)
    return 0.8 * sweep + 0.9 * tone


def window_close(rng: np.random.Generator, v: int) -> np.ndarray:
    """Fenster zu: kurzer absteigender Hauch, Ton tiefer, leiser Abschluss."""
    t = S.tvec(0.18)
    n = len(t)
    sweep = S.bp(S.noise(rng, n), 700, 2600) * np.sin(np.pi * np.clip(t / t[-1], 0, 1)) ** 1.5
    f = np.linspace(700.0, 480.0, n)
    tone = S.sine(f) * S.attack(t, 0.008) * S.decay(t, 0.06)
    return 0.8 * sweep + 0.9 * tone


def resource_missing(rng: np.random.Generator, v: int) -> np.ndarray:
    """Ressource fehlt: leises, dumpfes Doppel-'bup', abwaerts, nicht schrill."""
    t = S.tvec(0.26)
    out = np.zeros(len(t))
    for f, s in [(400.0, 0.0), (310.0, 0.11)]:
        tb = S.tvec(0.14)
        p = S.harmonic(f, len(tb), count=5, rolloff=2.0) * S.pluck_env(tb, 0.003, 0.045)
        S.place(out, p, s, 1.0)
    return S.lp(out, 2500)


def level_up(rng: np.random.Generator, v: int) -> np.ndarray:
    """Stufenaufstieg (Signatur): drei aufsteigende Toene D-F#-A mit Glitzer-Schwanz."""
    dur = 2.7
    t = S.tvec(dur)
    n = len(t)
    out = np.zeros(n)
    for i, (st, tau) in enumerate([(0, 0.22), (4, 0.22), (7, 0.9)]):
        tn = S.tvec(2.0)
        f = S.semitones(587.33, st)
        note = S.partials(
            tn, f, [1.0, 2.0, 3.0, 4.01], [1.0, 0.45, 0.2, 0.1], [tau, tau * 0.7, tau * 0.5, tau * 0.35],
            atk=0.004,
        )  # fmt: skip
        S.place(out, note, 0.17 * i, 1.0)
    top = S.tvec(1.6)
    S.place(out, S.partials(top, 1174.66, [1.0, 2.0], [1.0, 0.3], [0.8, 0.4]), 0.34, 0.45)
    pent = [0, 2, 4, 7, 9, 12, 14]  # D-Pentatonik ueber D6
    for k in range(16):
        st = rng.uniform(0.42, 1.9)
        f = S.semitones(1174.66, pent[int(rng.integers(0, len(pent)))])
        tb = S.tvec(0.5)
        sp = S.partials(tb, f, [1.0, 2.41], [1.0, 0.3], [rng.uniform(0.08, 0.2), 0.05])
        S.place(out, sp, st, 0.4 * (1.0 - (st - 0.4) / 1.8) + 0.05)
    return S.reverb(out, rng, 1.0, 0.25)[: int(2.6 * S.SR)]


def rank_up(rng: np.random.Generator, v: int) -> np.ndarray:
    """Skill-Rangaufstieg: zwei Glockentoene A-D aufwaerts mit kleinem Funkeln."""
    t = S.tvec(0.85)
    out = np.zeros(len(t))
    for st, s in [(0, 0.0), (5, 0.11)]:
        tn = S.tvec(0.7)
        f = S.semitones(880.0, st)
        note = S.partials(tn, f, [1.0, 2.0, 3.01], [1.0, 0.35, 0.15], [0.35, 0.2, 0.1], atk=0.003)
        S.place(out, note, s, 1.0)
    for k in range(4):
        tb = S.tvec(0.2)
        f = S.semitones(1760.0, [0, 4, 7, 9][k])
        S.place(out, S.partials(tb, f, [1.0], [1.0], [0.07]), 0.2 + 0.06 * k, 0.25)
    return S.reverb(out, rng, 0.45, 0.2)[: int(0.8 * S.SR)]


RECIPES = [
    S.Recipe("sfx_b_kauf", "B", 1, buy, "Kauf beim Haendler (Handel)"),
    S.Recipe("sfx_b_verkauf", "B", 1, sell, "Verkauf an Haendler (Handel)"),
    S.Recipe("sfx_b_fenster_auf", "Bq", 1, window_open, "Fenster oeffnet (WindowManager opened)"),
    S.Recipe("sfx_b_fenster_zu", "Bq", 1, window_close, "Fenster schliesst (WindowManager closed)"),
    S.Recipe("sfx_b_ressource_fehlt", "Bq", 1, resource_missing, "SkillRejected noResource u. a. (leise)"),
    S.Recipe("sig_levelup", "E", 1, level_up, "Stufenaufstieg (LevelUp)"),
    S.Recipe("sfx_c_skill_rang", "C", 1, rank_up, "Skill-Rangaufstieg (RankUp, SkillService)"),
]

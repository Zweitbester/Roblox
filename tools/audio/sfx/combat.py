"""Kampf-SFX (T-0031): Treffer nah/fern, Magie, Treffer erhalten, Gegner-Vorwarnung, Gegner-Tod,
Boss-Stinger. Klassen nach design/audio-style.md Abschnitt 5."""

from __future__ import annotations

import numpy as np
import sfxlib as S


def melee_hit(rng: np.random.Generator, v: int) -> np.ndarray:
    """Nahkampf-Treffer: Holz-Pochen mit Knack, dumpf-warm (Material Wald)."""
    t = S.tvec(0.4)
    fb = [260.0, 235.0, 285.0][v]
    body = S.sine(S.glide(t, fb * 1.8, fb * 0.8, 10.0)) * S.pluck_env(t, 0.001, 0.07)
    knock = S.partials(
        t, [430.0, 370.0, 490.0][v], [1.0, 1.9, 2.9], [0.6, 0.4, 0.25], [0.05, 0.035, 0.025]
    )
    crack = S.bp(S.noise(rng, len(t)), 1200, 4200) * S.decay(t, 0.012)
    thud = S.lp(S.noise(rng, len(t)), 500) * S.decay(t, 0.05)
    scatter = S.lp(S.noise(rng, len(t)), 2500) * S.decay(t, 0.09) * S.attack(t, 0.01)
    return S.hp(0.8 * body + 0.9 * knock + 0.9 * crack + 0.5 * thud + 0.12 * scatter, 160)


def ranged_hit(rng: np.random.Generator, v: int) -> np.ndarray:
    """Fernkampf-Treffer: kurzes Zischen, spitzer Einschlag, Saiten-Zittern. Heller als Nahkampf."""
    t = S.tvec(0.45)
    t0 = 0.07
    tt = np.clip(t - t0, 0, None)
    whoosh = S.bp(S.noise(rng, len(t)), 1500, 6000) * np.where(
        t < t0, (t / t0) ** 2, 0.0
    )
    on = (t >= t0).astype(float)
    crack = S.bp(S.noise(rng, len(t)), 2000, 6500) * S.decay(tt, 0.008) * on
    tok = S.sine(S.glide(tt, 800.0, 330.0, 9.0)) * S.pluck_env(tt, 0.0005, 0.035) * on
    ftw = [520.0, 585.0, 465.0][v]
    twang = S.partials(tt, ftw, [1.0, 2.01, 3.02], [0.5, 0.25, 0.12], [0.16, 0.08, 0.05]) * on
    twang *= 1.0 + 0.3 * np.sin(2 * np.pi * 38.0 * tt)
    return S.lp(0.5 * whoosh + 1.0 * crack + 0.9 * tok + 0.8 * twang, 6500)


def magic(rng: np.random.Generator, v: int) -> np.ndarray:
    """Magie: aufsteigende Glockentoene (D-Pentatonik) mit Glitzerhauch und Gleitton."""
    dur = 1.0
    t = S.tvec(dur)
    n = len(t)
    seqs = [[0, 7, 12], [2, 9, 16], [4, 7, 14]]  # Halbtoene ueber D5: Pentatonik-Material
    out = np.zeros(n)
    for i, st in enumerate(seqs[v]):
        tn = S.tvec(0.7)
        note = S.partials(
            tn,
            S.semitones(587.33, st),
            [1.0, 2.0, 3.01, 4.2],
            [1.0, 0.35, 0.15, 0.08],
            [0.3, 0.2, 0.12, 0.08],
        )
        S.place(out, note, 0.07 * i, 0.8)
    ts = S.tvec(0.4)
    gl = S.sine(np.linspace(400.0, 1500.0, len(ts)))
    gl *= S.attack(ts, 0.05) * S.decay(ts, 0.15) * (1 + 0.2 * np.sin(2 * np.pi * 9 * ts))
    S.place(out, gl, 0.0, 0.18)
    shimmer = S.bp(S.noise(rng, n), 3500, 6500) * S.attack(t, 0.12) * S.decay(t, 0.22)
    out += 0.25 * shimmer
    return S.reverb(out, rng, 0.5, 0.3)[: int(0.95 * S.SR)]


def player_hurt(rng: np.random.Generator, v: int) -> np.ndarray:
    """Treffer erhalten: tonal fallender Doppelton mit dumpfem Schlag, nicht schreiend."""
    t = S.tvec(0.35)
    f0 = [430.0, 400.0, 460.0, 415.0][v]
    detune = 1.012
    a = S.harmonic(S.glide(t, f0, f0 * 0.62, 6.0), count=6, rolloff=2.0)
    b = S.harmonic(S.glide(t, f0 * detune, f0 * 0.62 * detune, 6.0), count=6, rolloff=2.0)
    tone = (a + b) * S.pluck_env(t, 0.002, 0.11)
    thud = S.lp(S.noise(rng, len(t)), 900) * S.decay(t, 0.03)
    click = S.bp(S.noise(rng, len(t)), 1500, 3500) * S.decay(t, 0.006)
    return S.lp(0.8 * tone + 0.7 * thud + 0.4 * click, 3500)


def telegraph_area(rng: np.random.Generator, v: int) -> np.ndarray:
    """Vorwarnung Flaeche/Kreis (Stampfer, Sporenwolke, Wurzelruf, Brutwelle): vier steigende Pulse."""
    t = S.tvec(0.95)
    out = np.zeros(len(t))
    notes = [523.25, 587.33, 659.25, 783.99]
    starts = [0.0, 0.26, 0.49, 0.68]
    for f, s in zip(notes, starts, strict=True):
        tp = S.tvec(0.14)
        p = S.lp(S.harmonic(f, len(tp), count=10, rolloff=1.0), 3200) * S.pluck_env(tp, 0.004, 0.07)
        S.place(out, p, s, 1.0)
    tp = S.tvec(0.28)
    p = S.lp(S.harmonic(1046.5, len(tp), count=8), 3600) * S.pluck_env(tp, 0.004, 0.14)
    S.place(out, p, 0.82, 1.2)
    return out


def telegraph_line(rng: np.random.Generator, v: int) -> np.ndarray:
    """Vorwarnung Linie/Ansturm (Keilerstoss): steigender Saegezahn-Sweep mit schnellerem Rattern."""
    t = S.tvec(1.0)
    n = len(t)
    f = 250.0 * (1900.0 / 250.0) ** (t / t[-1])
    tone = S.harmonic(f, count=8, rolloff=1.0)
    rate = 9.0 + 24.0 * (t / t[-1])
    trem = 0.55 + 0.45 * np.sin(S.phase(rate))
    grow = (t / t[-1]) ** 0.7
    grit = S.bp(S.noise(rng, n), 900, 5000) * 0.25
    y = S.lp((tone * trem + grit) * grow, 4500)
    tp = S.tvec(0.12)
    ping = S.sine(1900.0, len(tp)) * S.pluck_env(tp, 0.002, 0.05)
    S.place(y, ping, 0.88, 1.0)
    return y


def telegraph_single(rng: np.random.Generator, v: int) -> np.ndarray:
    """Vorwarnung Einzelziel (Sprung, Sturzflug, Hinterhalt, Hieb): zwei metallische Pings, zweiter dissonant."""
    t = S.tvec(0.75)
    out = np.zeros(len(t))
    ping = S.tvec(0.4)
    for f, s, g in [(1250.0, 0.0, 0.8), (1320.0, 0.0, 0.5), (1250.0, 0.26, 1.0), (1670.0, 0.26, 0.7)]:
        p = S.partials(ping, f, [1.0, 2.76, 5.4], [1.0, 0.5, 0.25], [0.12, 0.06, 0.03])
        S.place(out, p, s, g)
    low = S.tvec(0.3)
    thump = S.harmonic(330.0, len(low), count=6, rolloff=1.5) * S.pluck_env(low, 0.003, 0.08)
    S.place(out, thump, 0.26, 0.5)
    return out


def enemy_death(rng: np.random.Generator, v: int) -> np.ndarray:
    """Gegner-Tod: Luft laesst nach, kleines Laub-Zerbroeseln, kein Nachhall."""
    t = S.tvec(0.5)
    n = len(t)
    f0 = [520.0, 600.0][v]
    deflate = S.harmonic(S.glide(t, f0, 110.0, 6.0), count=5, rolloff=2.0) * S.pluck_env(t, 0.003, 0.12)
    puff = S.lp(S.noise(rng, n), 1800) * S.pluck_env(t, 0.005, 0.06)
    out = 0.9 * deflate + 0.8 * puff
    for k in range(5):
        st = rng.uniform(0.04, 0.3)
        tb = S.tvec(0.05)
        lo = rng.uniform(1400, 2500)
        crumb = S.bp(S.noise(rng, len(tb)), lo, lo * 2.2) * S.decay(tb, 0.008)
        S.place(out, crumb, st, 0.5 * (1.0 - st))
    if v == 1:  # Pilz/Geist-Variante: drei winzige Funken
        for k in range(3):
            tb = S.tvec(0.12)
            f = S.semitones(1318.5, [0, 4, 9][k])
            p = S.sine(f, len(tb)) * S.pluck_env(tb, 0.001, 0.04)
            S.place(out, p, 0.06 + 0.07 * k, 0.35)
    return S.lp(out, 7000)


def boss_stinger(rng: np.random.Generator, v: int) -> np.ndarray:
    """Boss-Stinger (Intro, Phase 2, Phase 3): tiefer Schlag mit Gong-Obertoenen und Cluster."""
    dur = 2.85
    t = S.tvec(dur)
    n = len(t)
    k = S.semitones(1.0, [0, 2, 4][v])
    base = 73.42 * k  # D2 aufwaerts
    sub = S.harmonic(S.glide(t, base * 1.6, base, 8.0), count=22, rolloff=1.0)
    sub = S.lp(sub, 1800) * S.pluck_env(t, 0.002, 0.9)
    impact = S.bp(S.noise(rng, n), 200, 2500) * S.decay(t, 0.06)
    gong = S.partials(
        t, 147.0 * k, [1.0, 1.47, 2.09, 2.57, 3.31, 4.73, 6.12],
        [1.0, 0.8, 0.7, 0.5, 0.4, 0.3, 0.2], [1.5, 1.2, 1.0, 0.8, 0.6, 0.45, 0.35],
    )  # fmt: skip
    cluster = np.zeros(n)
    for fc, g in [(146.83, 1.0), (155.56, 0.8), (220.0, 0.7), (329.63, 0.4)]:
        for det in (0.996, 1.004):
            cluster += g * S.harmonic(fc * k * det, n, count=14, rolloff=1.0)
    cutoff = 400.0 + 2000.0 * (1.0 - np.exp(-t / 0.12))
    cl = np.zeros(n)
    for i in range(0, n, 2048):  # Filter mit wandernder Grenzfrequenz, blockweise
        seg = cluster[i : i + 2048]
        cl[i : i + 2048] = S.lp(seg, float(cutoff[min(i, n - 1)]))
    cl *= S.attack(t, 0.03) * S.decay(t, 0.9)
    shimmer = np.zeros(n)
    for i in range(7):
        f = rng.uniform(1200, 3200)
        tp = S.tvec(1.0)
        S.place(shimmer, S.sine(f, len(tp)) * S.pluck_env(tp, 0.01, rng.uniform(0.25, 0.5)),
                rng.uniform(0.0, 0.5), rng.uniform(0.15, 0.3))  # fmt: skip
    out = 0.6 * sub + 0.9 * impact + 1.1 * gong + 0.5 * cl + 0.6 * shimmer
    if v == 2:  # Phase 3: zweiter Schlag
        second = S.lp(S.harmonic(base * 1.5, n, count=16), 1500) * S.pluck_env(t, 0.002, 0.5)
        sh = np.zeros(n)
        S.place(sh, second[: int(1.5 * S.SR)], 0.42, 0.8)
        out += sh
    return out[: int(2.85 * S.SR)]


RECIPES = [
    S.Recipe("sfx_c_treffer_nah", "C", 3, melee_hit, "Spieler trifft im Nahkampf (HitLanded)"),
    S.Recipe("sfx_c_treffer_fern", "C", 3, ranged_hit, "Spieler trifft mit Bogen/Armbrust (HitLanded)"),
    S.Recipe("sfx_c_magie", "C", 3, magic, "Zauber/Stab trifft (HitLanded, Magiefokus)"),
    S.Recipe("sfx_a_treffer_erhalten", "A", 4, player_hurt, "Spieler erhaelt Treffer (PlayerHurt)"),
    S.Recipe("sfx_d_telegraph_flaeche", "D", 1, telegraph_area, "Vorwarnung Kreis/Flaeche (Telegraph)"),
    S.Recipe("sfx_d_telegraph_linie", "D", 1, telegraph_line, "Vorwarnung Linie/Ansturm (Telegraph)"),
    S.Recipe("sfx_d_telegraph_einzel", "D", 1, telegraph_single, "Vorwarnung Einzelziel/Sprung (Telegraph)"),
    S.Recipe("sfx_c_gegner_tod", "C", 2, enemy_death, "Gegner stirbt (TargetDied)"),
    S.Recipe("sig_boss_stinger", "E", 3, boss_stinger, "Boss-Intro (01), Phase 2 (02), Phase 3 (03)"),
]

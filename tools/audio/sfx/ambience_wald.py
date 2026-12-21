"""Wald-Ambience Tag (T-0031): Wind, Blaetterrauschen, Vogelrufe aus Sinusketten.
Stereo, 40 s, nahtlos: Rauschen per FFT-Synthese (periodisch), Modulationen mit ganzzahligen Perioden
pro Loop, Vogelrufe zirkulaer platziert. Ziel: -26 LUFS, Peak -3 dBFS (Klasse F)."""

from __future__ import annotations

import numpy as np
import sfxlib as S

DURATION = 40.0


def _lfo(n: int, rng: np.random.Generator, cycles: list[int], depth: float) -> np.ndarray:
    """Langsame Modulation aus Sinus-Anteilen mit ganzzahligen Zyklen je Loop (0..1)."""
    t = np.arange(n) / n
    m = np.zeros(n)
    for c in cycles:
        m += np.sin(2 * np.pi * (c * t + rng.uniform()))
    m /= len(cycles)
    return 1.0 - depth + depth * (0.5 + 0.5 * m)


def _bird(kind: int, rng: np.random.Generator) -> np.ndarray:
    """Ein Vogelruf aus Sinus-Gleitern (Kette). kind 0 Triller, 1 Pfiff, 2 Absteiger."""
    if kind == 0:  # steigende Trillerkette
        n_chirps = int(rng.integers(5, 9))
        base = rng.uniform(2600, 3300)
        out = np.zeros(int(0.9 * S.SR))
        for i in range(n_chirps):
            tc = S.tvec(0.045)
            f = np.linspace(base + 60 * i, base + 60 * i + 500, len(tc))
            S.place(out, S.sine(f) * np.sin(np.pi * tc / tc[-1]) ** 2, 0.075 * i, 1.0)
        return out
    if kind == 1:  # zweitoniger Pfiff
        f1 = rng.uniform(2000, 2500)
        out = np.zeros(int(0.8 * S.SR))
        for f_a, f_b, st, du in [(f1, f1 * 1.2, 0.0, 0.2), (f1 * 0.85, f1 * 0.83, 0.28, 0.3)]:
            tc = S.tvec(du)
            f = np.linspace(f_a, f_b, len(tc))
            vib = 1 + 0.01 * np.sin(2 * np.pi * 22 * tc)
            S.place(out, S.sine(f * vib) * np.sin(np.pi * tc / tc[-1]) ** 1.5, st, 1.0)
        return out
    tc = S.tvec(0.55)  # Absteiger mit schnellem Tremolo
    f = np.linspace(rng.uniform(4000, 4500), rng.uniform(2900, 3200), len(tc))
    f = f * (1 + 0.035 * np.sin(2 * np.pi * 38 * tc))
    return S.sine(f) * np.sin(np.pi * tc / tc[-1]) ** 1.5


def build(rng: np.random.Generator, v: int) -> np.ndarray:
    n = int(DURATION * S.SR)
    chans = []
    for c in range(2):
        # Wind: tiefes, breites Rauschen mit langsamen Boeen (Zyklen je 40 s: 2, 3, 5, 7)
        wind = S.periodic_noise(
            rng, n, lambda f: (f / 180.0) / (1 + (f / 180.0) ** 2) * 1.0 / (1 + (f / 1100.0) ** 2) ** 1.5
        )
        wind *= _lfo(n, rng, [2, 3, 5, 7], 0.55)
        # Blaetterrauschen: hohes Band, durch Boeen und schnelles Flattern moduliert
        leaves = S.periodic_noise(
            rng, n, lambda f: 1.0 / (1 + (np.maximum(f, 1.0) / 2200.0) ** -4) / (1 + (f / 7500.0) ** 4)
        )
        flutter = S.periodic_noise(rng, n, lambda f: 1.0 / (1 + (f / 9.0) ** 4))
        gust = _lfo(n, rng, [3, 5, 8], 0.8) ** 2
        leaves *= gust * (0.55 + 0.45 * np.clip(0.6 + 0.4 * flutter, 0, 2) / 1.0)
        chans.append(1.0 * wind + 0.28 * leaves)
    bed = np.stack(chans, axis=1)

    birds = np.zeros((n, 2))
    n_events = 15
    starts = np.sort(rng.uniform(0.0, DURATION, n_events))
    last_kind = -1
    for s in starts:
        kind = int(rng.integers(0, 3))
        if kind == last_kind:
            kind = (kind + 1) % 3
        last_kind = kind
        call = _bird(kind, rng)
        far = rng.uniform() < 0.5
        gain = rng.uniform(0.22, 0.34) * (0.45 if far else 1.0)
        if far:
            call = S.lp(call, 3800)
        st = pan(call, rng.uniform(-0.8, 0.8))
        for ch in range(2):
            S.place(birds[:, ch], st[:, ch], s, gain, wrap=True)
        if rng.uniform() < 0.4:  # Antwort, leiser und anderswo
            ans = pan(_bird(kind, rng), rng.uniform(-0.8, 0.8))
            for ch in range(2):
                S.place(birds[:, ch], S.lp(ans[:, ch], 3800), s + rng.uniform(1.2, 2.5), gain * 0.5, wrap=True)
    return bed + birds


def pan(x: np.ndarray, p: float) -> np.ndarray:
    return S.pan(x, p)


RECIPES = [
    S.Recipe(
        "amb_01_waelder_tag", "F", 1, build, "Ambience Waelder Tag (Loop, 2D, Gruppe Ambience)", loop=True
    ),
]

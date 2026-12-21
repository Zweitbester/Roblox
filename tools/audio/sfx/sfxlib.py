"""Gemeinsame Bausteine fuer die SFX-Rezepte (T-0031).

Synthese (numpy/scipy), Normalisierung nach Klasse (design/audio-style.md, Abschnitt 5),
OGG-Export ueber ffmpeg (Pipe, keine Zwischendateien) und automatische Pruefung (Abschnitt 6).

Alle Rezepte sind reproduzierbar: Der Zufallsgenerator jedes Sounds wird aus einem festen
Basis-Seed und dem Dateinamen abgeleitet. Das Kodieren nutzt "bitexact", damit die OGG-Datei
bei jedem Lauf bytegleich ist.
"""

from __future__ import annotations

import hashlib
import subprocess
import zlib
from collections.abc import Callable
from dataclasses import dataclass, field
from pathlib import Path

import numpy as np
from scipy import signal
from scipy.ndimage import minimum_filter1d, uniform_filter1d

SR = 48000
BASE_SEED = 31_2026  # T-0031, Jahr 2026
ROOT = Path(__file__).resolve().parents[3]
OUT_DIR = ROOT / "assets" / "audio" / "sfx"
WAV_DIR = OUT_DIR / "wav"  # Upload-Format (Roblox nimmt WAV an, OGG wurde abgelehnt)

# Klassen nach design/audio-style.md, Abschnitt 5. "Bq" = leise UI-Untergruppe (B-leise, Abschnitt 5a).
# peak/rms in dBFS; max_len in Sekunden; kbps fuer Vorbis.
CLASSES: dict[str, dict[str, float]] = {
    "A": {"max_len": 0.5, "peak": -6.0, "rms": -20.0, "kbps": 96},
    "B": {"max_len": 0.3, "peak": -6.0, "rms": -22.0, "kbps": 96},
    "Bq": {"max_len": 0.3, "peak": -10.0, "rms": -26.0, "kbps": 96},
    "C": {"max_len": 1.2, "peak": -3.0, "rms": -18.0, "kbps": 96},
    "D": {"max_len": 1.5, "peak": -2.0, "rms": -16.0, "kbps": 96},
    "E": {"max_len": 3.0, "peak": -1.0, "rms": -14.0, "kbps": 96},
    "F": {"max_len": 60.0, "peak": -3.0, "lufs": -26.0, "kbps": 128},
}
RMS_TOL = 2.0
PEAK_TOL = 1.0
PEAK_MARGIN = 0.5  # Sicherheitsabstand zum Peak-Ziel, weil Vorbis leicht ueberschwingen kann
FADE_MS = 5.0
TAIL_SILENCE_MS = 20.0
ACTIVE_FLOOR_DB = -40.0  # "aktive Laenge": Huellkurve hoechstens 40 dB unter dem Peak
PHONE_BAND = (250.0, 6000.0)
PHONE_MIN_FRACTION = 0.5  # Anteil der Energie im Handy-Band (Klassen A bis D)


@dataclass
class Recipe:
    """Ein Sound (mit Varianten). build(rng, variant_index) -> float-Array (n,) oder (n, 2)."""

    name: str  # z. B. "sfx_a_sammeln_holz" (ohne Nummer)
    klass: str
    variants: int
    build: Callable[[np.random.Generator, int], np.ndarray]
    event: str = ""
    note: str = ""
    loop: bool = False
    files: list[str] = field(default_factory=list)

    def filename(self, variant: int) -> str:
        if self.variants == 1 and (self.name.startswith("sig_") or self.name.startswith("amb_")):
            return f"{self.name}.ogg"
        return f"{self.name}_{variant + 1:02d}.ogg"


# ---------------------------------------------------------------- Synthese-Bausteine


def tvec(duration: float) -> np.ndarray:
    return np.arange(int(round(duration * SR))) / SR


def db(x: float) -> float:
    return 20.0 * np.log10(max(x, 1e-12))


def lin(d: float) -> float:
    return float(10.0 ** (d / 20.0))


def phase(freq: np.ndarray | float, n: int | None = None) -> np.ndarray:
    f = np.full(n, freq, dtype=float) if np.isscalar(freq) else np.asarray(freq, dtype=float)
    return 2.0 * np.pi * np.cumsum(f) / SR


def sine(freq: np.ndarray | float, n: int | None = None) -> np.ndarray:
    return np.sin(phase(freq, n))


def harmonic(freq: np.ndarray | float, n: int | None = None, count: int = 12, rolloff: float = 1.0):
    """Bandbegrenzte Summe von Obertoenen (saegezahnartig bei rolloff 1)."""
    f = np.full(n, freq, dtype=float) if np.isscalar(freq) else np.asarray(freq, dtype=float)
    ph = phase(f)
    top = max(float(f.max()), 1.0)
    count = int(max(1, min(count, (SR / 2 - 1000) // top)))
    out = np.zeros_like(f)
    for k in range(1, count + 1):
        out += np.sin(k * ph) / k**rolloff
    return out


def decay(t: np.ndarray, tau: float) -> np.ndarray:
    return np.exp(-t / tau)


def attack(t: np.ndarray, atk: float) -> np.ndarray:
    return 1.0 - np.exp(-t / max(atk, 1e-4))


def pluck_env(t: np.ndarray, atk: float, tau: float) -> np.ndarray:
    return attack(t, atk) * decay(t, tau)


def glide(t: np.ndarray, f0: float, f1: float, curve: float = 4.0) -> np.ndarray:
    """Exponentiell zur Zielfrequenz f1 laufen (curve = Geschwindigkeit in 1/Dauer)."""
    d = max(float(t[-1]), 1e-6)
    return f1 + (f0 - f1) * np.exp(-curve * t / d)


def noise(rng: np.random.Generator, n: int) -> np.ndarray:
    return rng.standard_normal(n)


def _sos(kind: str, fc, fs: int = SR, order: int = 2):
    return signal.butter(order, fc, btype=kind, fs=fs, output="sos")


def lp(x: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("lowpass", fc, order=order), x, axis=0)


def hp(x: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("highpass", fc, order=order), x, axis=0)


def bp(x: np.ndarray, lo: float, hi: float, order: int = 2) -> np.ndarray:
    return signal.sosfilt(_sos("bandpass", [lo, hi], order=order), x, axis=0)


def resonator(x: np.ndarray, fc: float, q: float = 12.0) -> np.ndarray:
    b, a = signal.iirpeak(fc, q, fs=SR)
    return signal.lfilter(b, a, x, axis=0)


def partials(
    t: np.ndarray,
    f0: float,
    ratios: list[float],
    amps: list[float],
    taus: list[float],
    atk: float = 0.001,
) -> np.ndarray:
    """Summe abklingender Sinus-Teiltoene (Glocken, Metall, Glas, Holz)."""
    out = np.zeros_like(t)
    for r, a, tau in zip(ratios, amps, taus, strict=True):
        f = f0 * r
        if f >= SR / 2 - 500:
            continue
        out += a * np.sin(2 * np.pi * f * t) * pluck_env(t, atk, tau)
    return out


def semitones(base: float, n: float) -> float:
    return base * 2.0 ** (n / 12.0)


def place(buf: np.ndarray, sig: np.ndarray, start: float, gain: float = 1.0, wrap: bool = False):
    """Signal an Zeitpunkt start (s) in buf addieren (optional zirkulaer fuer Loops)."""
    i = int(round(start * SR))
    n = len(sig)
    if wrap:
        idx = (np.arange(n) + i) % len(buf)
        np.add.at(buf, idx, sig * gain)
        return
    if i >= len(buf):
        return
    j = min(len(buf), i + n)
    buf[i:j] += sig[: j - i] * gain


def reverb(x: np.ndarray, rng: np.random.Generator, rt60: float, wet: float, damp: float = 5000.0):
    """Einfacher Nachhall durch Faltung mit abklingendem Rauschen. Laenge bleibt len(x)."""
    n_ir = int(rt60 * 1.2 * SR)
    t = np.arange(n_ir) / SR
    ir = rng.standard_normal(n_ir) * np.exp(-6.9 * t / rt60)
    ir = lp(ir, damp)
    ir /= np.sqrt(np.sum(ir**2)) + 1e-12
    wet_sig = signal.fftconvolve(x, ir)[: len(x)]
    return x * (1.0 - wet * 0.5) + wet_sig * wet


def pan(x: np.ndarray, p: float) -> np.ndarray:
    """Mono -> Stereo, p in -1 (links) bis 1 (rechts), konstante Leistung."""
    ang = (p + 1.0) * np.pi / 4.0
    return np.stack([x * np.cos(ang), x * np.sin(ang)], axis=1)


def periodic_noise(rng: np.random.Generator, n: int, shape: Callable[[np.ndarray], np.ndarray]):
    """Rauschen mit Spektrum shape(f); durch FFT-Synthese exakt periodisch (nahtlose Loops)."""
    spec = rng.standard_normal(n // 2 + 1) + 1j * rng.standard_normal(n // 2 + 1)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    spec *= shape(f)
    spec[0] = 0
    out = np.fft.irfft(spec, n)
    return out / (np.std(out) + 1e-12)


# ---------------------------------------------------------------- Pegel und Messung


def peak_db(x: np.ndarray) -> float:
    return db(float(np.max(np.abs(x))))


def active_mask(x: np.ndarray) -> np.ndarray:
    mag = np.max(np.abs(x), axis=1) if x.ndim > 1 else np.abs(x)
    env = uniform_filter1d(mag, int(0.005 * SR))
    return env > env.max() * lin(ACTIVE_FLOOR_DB)


def rms_active_db(x: np.ndarray) -> float:
    m = active_mask(x)
    sel = x[m]
    return db(float(np.sqrt(np.mean(sel**2)))) if sel.size else -120.0


def lufs(x: np.ndarray) -> float | None:
    """Integrierte Lautheit nach EBU R128 (pyloudnorm); None bei Dateien unter 0,4 s."""
    if len(x) < int(0.4 * SR) + 1:
        return None
    try:
        import pyloudnorm as pyln

        meter = pyln.Meter(SR)
        v = float(meter.integrated_loudness(x))
        return None if not np.isfinite(v) else v
    except Exception:  # pragma: no cover - Messung ist Zusatzinformation
        return None


def phone_fraction(x: np.ndarray) -> float:
    """Energieanteil im Handy-Band (250 Hz bis 6 kHz) am Gesamtsignal (mono gemischt)."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    total = float(np.sum(m**2)) + 1e-18
    band = bp(m, PHONE_BAND[0], PHONE_BAND[1], order=4)
    return float(np.sum(band**2)) / total


def limiter(x: np.ndarray, ceiling_db: float, lookahead_ms: float = 2.0) -> tuple[np.ndarray, float]:
    """Look-ahead-Begrenzer. Rueckgabe: Signal und maximale Pegelreduktion in dB."""
    n = max(1, int(SR * lookahead_ms / 1000))
    mag = np.max(np.abs(x), axis=1) if x.ndim > 1 else np.abs(x)
    ceiling = lin(ceiling_db)
    gain = np.minimum(1.0, ceiling / np.maximum(mag, 1e-12))
    g = minimum_filter1d(gain, size=2 * n + 1, mode="nearest")
    g = uniform_filter1d(g, size=2 * n + 1, mode="nearest")
    y = x * (g[:, None] if x.ndim > 1 else g)
    return y, -db(float(g.min()))


def fade(x: np.ndarray, ms: float = FADE_MS) -> np.ndarray:
    n = min(int(SR * ms / 1000), len(x) // 2)
    if n < 2:
        return x
    ramp = 0.5 - 0.5 * np.cos(np.linspace(0, np.pi, n))
    y = x.copy()
    shape = (n, 1) if x.ndim > 1 else (n,)
    y[:n] *= ramp.reshape(shape)
    y[-n:] *= ramp[::-1].reshape(shape)
    return y


def normalise(x: np.ndarray, klass: str) -> tuple[np.ndarray, float]:
    """Auf RMS-Ziel der Klasse bringen, Peak-Ziel mit Begrenzer einhalten. -> (Signal, max. Reduktion dB)."""
    c = CLASSES[klass]
    x = x - np.mean(x, axis=0)
    x = fade(x)
    ceiling = c["peak"] - PEAK_MARGIN
    g = lin(c["rms"]) / max(float(np.sqrt(np.mean(x[active_mask(x)] ** 2))), 1e-12)
    y, red = x * g, 0.0
    for _ in range(10):
        y, red = limiter(x * g, ceiling)
        err = c["rms"] - rms_active_db(y)
        if abs(err) < 0.15:
            break
        g *= lin(err)
    return y, red


def normalise_loop(x: np.ndarray, klass: str = "F") -> np.ndarray:
    """Loops: auf LUFS-Ziel, Peak-Ziel per Begrenzer. Keine Fades (Naht muss stimmen)."""
    c = CLASSES[klass]
    x = x - np.mean(x, axis=0)
    cur = lufs(x)
    assert cur is not None
    y = x * lin(c["lufs"] - cur)
    # Begrenzer nur fuer vereinzelte Spitzen (z. B. Vogelrufe); der Loop bleibt zirkulaer, deshalb
    # wird das Signal fuer den Begrenzer dreifach aneinandergehaengt und die Mitte genommen.
    n = len(y)
    y3, _ = limiter(np.concatenate([y, y, y]), c["peak"] - PEAK_MARGIN, lookahead_ms=5.0)
    return y3[n : 2 * n]


# ---------------------------------------------------------------- Export und Pruefung

_FF_COMMON = ["ffmpeg", "-hide_banner", "-loglevel", "error", "-y"]


def encode_ogg(x: np.ndarray, kbps: int) -> bytes:
    """float32-Signal -> OGG/Vorbis (Bytes). bitexact: gleiche Eingabe = gleiche Datei."""
    ch = 1 if x.ndim == 1 else x.shape[1]
    raw = np.ascontiguousarray(x, dtype="<f4").tobytes()
    cmd = [
        *_FF_COMMON,
        "-f", "f32le", "-ar", str(SR), "-ac", str(ch), "-i", "-",
        "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact",
        "-c:a", "libvorbis", "-b:a", f"{kbps}k", "-f", "ogg", "-",
    ]  # fmt: skip
    res = subprocess.run(cmd, input=raw, capture_output=True, check=True)
    return res.stdout


def decode_ogg(data: bytes) -> np.ndarray:
    """OGG-Bytes -> float32 (n,) oder (n, 2) bei 48 kHz."""
    probe = subprocess.run(
        [*_FF_COMMON, "-i", "-", "-f", "f32le", "-ar", str(SR), "-"],
        input=data, capture_output=True, check=True,
    )  # fmt: skip
    return np.frombuffer(probe.stdout, dtype="<f4").astype(float)


def decode_ogg_channels(data: bytes, channels: int) -> np.ndarray:
    flat = subprocess.run(
        [*_FF_COMMON, "-i", "-", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-"],
        input=data, capture_output=True, check=True,
    ).stdout  # fmt: skip
    arr = np.frombuffer(flat, dtype="<f4").astype(float)
    return arr if channels == 1 else arr.reshape(-1, channels)


def encode_wav(x: np.ndarray) -> bytes:
    """float-Signal -> WAV (PCM 16 Bit, 48 kHz), deterministisch (Rundung, kein Dither)."""
    import io
    import wave

    ch = 1 if x.ndim == 1 else x.shape[1]
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype("<i2")
    buf = io.BytesIO()
    with wave.open(buf, "wb") as w:
        w.setnchannels(ch)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    return buf.getvalue()


def decode_wav(data: bytes) -> np.ndarray:
    """WAV (PCM 16 Bit, 48 kHz) -> float (n,) oder (n, Kanaele)."""
    import io
    import wave

    with wave.open(io.BytesIO(data), "rb") as w:
        assert w.getsampwidth() == 2 and w.getframerate() == SR, "WAV muss 16 Bit / 48 kHz sein"
        ch = w.getnchannels()
        arr = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32768.0
    return arr if ch == 1 else arr.reshape(-1, ch)


def seam_ratio(x: np.ndarray) -> float:
    """Sprung zwischen letztem und erstem Sample im Verhaeltnis zum 99-%-Perzentil der Sample-Spruenge."""
    m = x.mean(axis=1) if x.ndim > 1 else x
    steps = np.abs(np.diff(m))
    return float(abs(m[0] - m[-1]) / (np.percentile(steps, 99) + 1e-12))


def seed_for(name: str) -> int:
    return BASE_SEED * 1000 + (zlib.crc32(name.encode("ascii")) % 1_000_000)


def measure(x: np.ndarray, klass: str, loop: bool = False) -> dict:
    """Messwerte einer (dekodierten) Datei und Bewertung nach Klasse."""
    c = CLASSES[klass]
    channels = 1 if x.ndim == 1 else x.shape[1]
    n = len(x)
    length = n / SR
    pk = peak_db(x)
    res: dict = {
        "length": length, "peak": pk, "rms": rms_active_db(x), "lufs": lufs(x),
        "phone": phone_fraction(x), "channels": channels, "problems": [],
    }  # fmt: skip
    pr = res["problems"]
    if pk >= 0.0:
        pr.append("Peak >= 0 dBFS")
    if abs(pk - c["peak"]) > PEAK_TOL and pk > c["peak"]:
        pr.append(f"Peak {pk:.1f} ueber Ziel {c['peak']}")
    if length > c["max_len"] + 0.05 and not loop:
        pr.append(f"Laenge {length:.2f} s ueber {c['max_len']} s")
    if loop:
        res["seam"] = seam_ratio(x)
        if res["lufs"] is None or abs(res["lufs"] - c["lufs"]) > RMS_TOL:
            pr.append(f"LUFS {res['lufs']} ausserhalb {c['lufs']} +- {RMS_TOL}")
        if res["seam"] > 3.0:
            pr.append(f"Naht-Sprung {res['seam']:.1f}x")
    else:
        if abs(res["rms"] - c["rms"]) > RMS_TOL:
            pr.append(f"RMS {res['rms']:.1f} ausserhalb {c['rms']} +- {RMS_TOL}")
        first = abs(x[0]).max() if x.ndim > 1 else abs(x[0])
        last = abs(x[-1]).max() if x.ndim > 1 else abs(x[-1])
        if max(first, last) > 0.005:
            pr.append("Anfang oder Ende nicht auf Null (Klick)")
        if klass in ("A", "B", "Bq", "C", "D") and res["phone"] < PHONE_MIN_FRACTION:
            pr.append(f"Handy-Band nur {res['phone'] * 100:.0f} % der Energie")
    return res


def render(recipe: Recipe, variant: int) -> tuple[bytes, np.ndarray, float, bytes]:
    """Rezept ausfuehren -> (OGG-Bytes, dekodiertes Signal, Limiter-Reduktion, WAV-Bytes)."""
    name = recipe.filename(variant)
    rng = np.random.default_rng(seed_for(name))
    raw = recipe.build(rng, variant)
    if recipe.loop:
        y = normalise_loop(raw, recipe.klass)
        red = 0.0
    else:
        y, red = normalise(raw, recipe.klass)
        # Stille am Ende: Der Vorbis-Dekoder kuerzt je nach Encoder bis zu ~3 ms, das darf nicht in den Ausklang schneiden.
        pad = np.zeros((int(TAIL_SILENCE_MS * SR / 1000),) + y.shape[1:])
        y = np.concatenate([y, pad])
    data = encode_ogg(y, int(CLASSES[recipe.klass]["kbps"]))
    dec = decode_ogg_channels(data, 1 if y.ndim == 1 else y.shape[1])
    return data, dec, red, encode_wav(y)


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()[:16]

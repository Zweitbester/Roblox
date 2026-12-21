"""Gemeinsame Helfer fuer die Musik-Skripte (T-0031).

Ablauf je Stueck: Noten als Ereignisliste -> MIDI (3 identische Durchlaeufe)
-> FluidSynth-Render -> mittleren Durchlauf ausschneiden (enthaelt den Hall
des Vorgaengers, daher Naht ohne Sprung) -> Lautheit auf Ziel -> OGG.
"""
from __future__ import annotations

import json
import random
import shutil
import subprocess
import tempfile
from pathlib import Path

import numpy as np
import pretty_midi

ROOT = Path(__file__).resolve().parents[3]
SOUNDFONT = ROOT / "tools/audio/soundfonts/GeneralUser-GS.sf2"
OUT_DIR = ROOT / "assets/audio/music"
LOG_FILE = OUT_DIR / "loops.json"
SR = 48000
TARGET_LUFS = -16.0  # Klasse G, design/audio-style.md
MAX_TP = -1.0  # dBTP

# Klammer fuer Tonhoehen
N = pretty_midi.note_name_to_number


class Piece:
    """Sammelt Noten eines Loops (Zeit in Schlaegen) und rendert ihn."""

    def __init__(self, name: str, bpm: float, bars: int, seed: int, beats_per_bar: int = 4):
        self.name, self.bpm, self.bars, self.bpm_bar = name, bpm, bars, beats_per_bar
        self.rng = random.Random(seed)
        self.seed = seed
        self.tracks: dict[str, dict] = {}

    @property
    def loop_beats(self) -> int:
        return self.bars * self.bpm_bar

    def track(self, key: str, program: int, gain: float = 1.0, drum: bool = False) -> None:
        self.tracks[key] = {"program": program, "drum": drum, "gain": gain, "notes": []}

    def add(self, key: str, pitch: int, start: float, dur: float, vel: int = 80, human: bool = True) -> None:
        t = self.tracks[key]
        if human:  # kleine, nur positive Zeitstreuung und Anschlagstreuung (feste Seeds)
            start += self.rng.uniform(0.0, 0.02)
            vel += self.rng.randint(-5, 5)
        vel = int(max(1, min(127, vel * t["gain"])))
        t["notes"].append((pitch, start, dur, vel))

    def _midi(self, copies: int) -> pretty_midi.PrettyMIDI:
        pm = pretty_midi.PrettyMIDI(initial_tempo=self.bpm)
        spb = 60.0 / self.bpm
        for t in self.tracks.values():
            inst = pretty_midi.Instrument(program=t["program"], is_drum=t["drum"])
            for c in range(copies):
                off = c * self.loop_beats
                for pitch, start, dur, vel in t["notes"]:
                    s = (off + start) * spb
                    inst.notes.append(pretty_midi.Note(vel, pitch, s, s + dur * spb))
            pm.instruments.append(inst)
        return pm

    def render(self, out_name: str, notes: str = "") -> dict:
        import soundfile as sf
        import pyloudnorm as pyln

        tmp = Path(tempfile.mkdtemp(prefix="mus_"))
        mid, wav = tmp / "p.mid", tmp / "p.wav"
        self._midi(3).write(str(mid))
        subprocess.run(
            ["fluidsynth", "-ni", "-g", "0.7", "-r", str(SR), "-F", str(wav), str(SOUNDFONT), str(mid)],
            check=True, capture_output=True,
        )
        data, sr = sf.read(str(wav), dtype="float64")
        assert sr == SR
        loop_s = self.loop_beats * 60.0 / self.bpm
        n = round(loop_s * SR)
        if len(data) < 3 * n:
            data = np.vstack([data, np.zeros((3 * n - len(data), 2))])
        mid_copy = data[n : 2 * n]
        last_copy = data[2 * n : 3 * n]
        # Periodizitaet: Unterschied zwischen 2. und 3. Durchlauf (sollte ~0 sein)
        diff = float(np.max(np.abs(mid_copy - last_copy)))
        diff_db = 20 * np.log10(diff + 1e-12)
        # Naht: Sprung zwischen Ende und Anfang gegenueber dem normalen Sprung
        seam_jump = float(np.max(np.abs(data[2 * n] - data[2 * n - 1])))  # echte Fortsetzung
        wrap_jump = float(np.max(np.abs(mid_copy[0] - mid_copy[-1])))
        typ = float(np.percentile(np.abs(np.diff(mid_copy, axis=0)), 99.9))

        meter = pyln.Meter(SR)
        lufs0 = meter.integrated_loudness(mid_copy)
        gain_db = TARGET_LUFS - lufs0
        y = mid_copy * 10 ** (gain_db / 20)
        tp = _true_peak_db(y)
        if tp > MAX_TP:  # Pegel senken statt zu begrenzen (Loop bleibt unverfaelscht)
            gain_db -= tp - MAX_TP
            y = mid_copy * 10 ** (gain_db / 20)
            tp = _true_peak_db(y)
        lufs = meter.integrated_loudness(y)
        peak = 20 * np.log10(np.max(np.abs(y)))

        OUT_DIR.mkdir(parents=True, exist_ok=True)
        wav_out = tmp / "final.wav"
        sf.write(str(wav_out), y, SR, subtype="PCM_24")
        ogg = OUT_DIR / out_name
        subprocess.run(
            ["ffmpeg", "-y", "-loglevel", "error", "-i", str(wav_out), "-c:a", "libvorbis", "-b:a", "128k", str(ogg)],
            check=True,
        )
        # Dekodiert gegenpruefen: Laenge in Samples
        dec = tmp / "dec.wav"
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(ogg), "-ar", str(SR), str(dec)], check=True)
        dd, _ = sf.read(str(dec), dtype="float64")
        # WAV fuer den Roblox-Upload (OGG wird abgelehnt): PCM 16 Bit, direkt aus dem
        # normalisierten Signal y (nicht aus dem OGG), gleiche Laenge in Samples.
        wav_dir = OUT_DIR / "wav"
        wav_dir.mkdir(parents=True, exist_ok=True)
        wav_final = wav_dir / (Path(out_name).stem + ".wav")
        sf.write(str(wav_final), y, SR, subtype="PCM_16")
        wav_info = sf.info(str(wav_final))
        wav_data, _ = sf.read(str(wav_final), dtype="float64")
        info = {
            "file": out_name, "bpm": self.bpm, "bars": self.bars, "beats_per_bar": self.bpm_bar,
            "seed": self.seed, "loop_start_s": 0.0, "loop_end_s": round(len(y) / SR, 4),
            "length_s": round(len(y) / SR, 3), "loop_samples": len(y),
            "decoded_samples": len(dd), "lufs_integrated": round(float(lufs), 2),
            "true_peak_dbtp": round(float(tp), 2), "sample_peak_dbfs": round(float(peak), 2),
            "periodicity_diff_dbfs": round(float(diff_db), 1),
            "wrap_jump_vs_p99.9_diff": [round(wrap_jump, 5), round(typ, 5)],
            "size_kb": round(ogg.stat().st_size / 1024), "notes": notes,
            "wav_file": f"wav/{wav_final.name}", "wav_samples": wav_info.frames,
            "wav_samplerate": wav_info.samplerate, "wav_channels": wav_info.channels,
            "wav_subtype": wav_info.subtype,
            "wav_lufs_integrated": round(float(meter.integrated_loudness(wav_data)), 2),
            "wav_true_peak_dbtp": round(float(_true_peak_db(wav_data)), 2),
            "wav_size_kb": round(wav_final.stat().st_size / 1024),
        }
        shutil.rmtree(tmp, ignore_errors=True)
        _update_log(info)
        print(json.dumps(info, indent=1, ensure_ascii=False))
        return info


def _true_peak_db(y: np.ndarray) -> float:
    from scipy.signal import resample_poly

    up = resample_poly(y, 4, 1, axis=0)
    return float(20 * np.log10(np.max(np.abs(up)) + 1e-12))


def _update_log(info: dict) -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    log = json.loads(LOG_FILE.read_text(encoding="utf-8")) if LOG_FILE.exists() else {}
    log[info["file"]] = info
    LOG_FILE.write_text(json.dumps(dict(sorted(log.items())), indent=1, ensure_ascii=False), encoding="utf-8")

"""Alle SFX dieses Tickets erzeugen, messen und pruefen (T-0031).

Ausgabe: OGG nach assets/audio/sfx/ und WAV (PCM 16 Bit, 48 kHz) nach assets/audio/sfx/wav/.
Upload-Format ist WAV (Roblox lehnte OGG ab); die OGG-Dateien bleiben als Vorschau/Reserve.

Aufruf (Projektwurzel, Git Bash):
    .venv/Scripts/python tools/audio/sfx/build_all.py            # rendern + pruefen + Log schreiben
    .venv/Scripts/python tools/audio/sfx/build_all.py --check    # nur vorhandene OGG messen
    .venv/Scripts/python tools/audio/sfx/build_all.py --repro    # Rezepte neu rendern, mit Dateien vergleichen
Optional: Namensfilter als Argument (Teilstring), z. B. `... build_all.py sammeln`.
Rueckgabewert 1, wenn eine Pruefung fehlschlaegt.
"""

from __future__ import annotations

import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import ambience_wald  # noqa: E402
import combat  # noqa: E402
import craft  # noqa: E402
import gather  # noqa: E402
import sfxlib as S  # noqa: E402
import ui_sounds  # noqa: E402

LOG = Path(__file__).resolve().parent / "build-log.md"
MODULES = [ambience_wald, combat, gather, craft, ui_sounds]


def all_recipes() -> list[S.Recipe]:
    return [r for m in MODULES for r in m.RECIPES]


def fmt(v, spec: str) -> str:
    return "-" if v is None else format(v, spec)


def main(argv: list[str]) -> int:
    check_only = "--check" in argv
    repro = "--repro" in argv
    filters = [a for a in argv if not a.startswith("--")]
    S.OUT_DIR.mkdir(parents=True, exist_ok=True)
    S.WAV_DIR.mkdir(parents=True, exist_ok=True)
    rows = []
    failures = 0
    for recipe in all_recipes():
        for v in range(recipe.variants):
            fname = recipe.filename(v)
            if filters and not any(f in fname for f in filters):
                continue
            path = S.OUT_DIR / fname
            wpath = S.WAV_DIR / (Path(fname).stem + ".wav")
            red = 0.0
            if check_only:
                if not path.exists():
                    print(f"FEHLT {fname}")
                    failures += 1
                    continue
                data = path.read_bytes()
                ch = 2 if recipe.loop else 1
                dec = S.decode_ogg_channels(data, ch)
                if not wpath.exists():
                    print(f"FEHLT {wpath.name}")
                    failures += 1
                    continue
                wav = wpath.read_bytes()
            else:
                data, dec, red, wav = S.render(recipe, v)
                if repro:
                    same = path.exists() and path.read_bytes() == data
                    same_w = wpath.exists() and wpath.read_bytes() == wav
                    print(f"{'GLEICH' if same else 'ABWEICHUNG'} {fname}")
                    print(f"{'GLEICH' if same_w else 'ABWEICHUNG'} {wpath.name}")
                    failures += (0 if same else 1) + (0 if same_w else 1)
                    continue
                path.write_bytes(data)
                wpath.write_bytes(wav)
            m = S.measure(dec, recipe.klass, recipe.loop)
            wm = S.measure(S.decode_wav(wav), recipe.klass, recipe.loop)
            m["problems"] += [f"WAV: {p}" for p in wm["problems"]]
            m["wav"] = wm
            m["wav_kb"] = len(wav) / 1024
            status = "OK" if not m["problems"] else "PRUEFEN: " + "; ".join(m["problems"])
            if m["problems"]:
                failures += 1
            rows.append((fname, recipe.klass, m, red, len(data), S.sha(data), status))
            print(
                f"{fname:38s} {recipe.klass:2s} len {m['length']:.2f}s peak {m['peak']:6.1f} "
                f"rms {m['rms']:6.1f} lufs {fmt(m['lufs'], '6.1f')} phone {m['phone'] * 100:3.0f}% "
                f"lim {red:4.1f}dB {len(data) / 1024:5.1f}kB wav {m['wav']['peak']:6.1f}/{m['wav']['rms']:6.1f} "
                f"{m['wav_kb']:6.1f}kB  {status}"
            )
    if rows and not filters and not repro:
        write_log(rows)
    print(f"\n{len(rows)} Dateien geprueft, {failures} mit Befund.")
    return 1 if failures else 0


def write_log(rows) -> None:
    lines = [
        "# Build-Log SFX (T-0031)",
        "",
        "Erzeugt von `tools/audio/sfx/build_all.py`; Messung an der dekodierten OGG-Datei.",
        "RMS ueber die aktive Laenge (Huellkurve hoechstens 40 dB unter dem Peak). LUFS nur ab 0,4 s.",
        "Handy = Energieanteil zwischen 250 Hz und 6 kHz. Limiter = groesste Pegelreduktion im Rezept.",
        "",
        "| Datei | Kl. | Laenge s | Peak dBFS | RMS dBFS | LUFS | Handy % | Limiter dB | OGG kB | WAV Peak/RMS dBFS | WAV kB | Hash OGG | Befund |",
        "|---|---|---|---|---|---|---|---|---|---|---|---|---|",
    ]
    for fname, k, m, red, size, h, status in rows:
        lines.append(
            f"| {fname} | {k} | {m['length']:.2f} | {m['peak']:.1f} | {m['rms']:.1f} | "
            f"{fmt(m['lufs'], '.1f')} | {m['phone'] * 100:.0f} | {red:.1f} | {size / 1024:.1f} | "
            f"{m['wav']['peak']:.1f} / {m['wav']['rms']:.1f} | {m['wav_kb']:.1f} | {h} | {status} |"
        )
    total = sum(r[4] for r in rows) / 1024
    total_w = sum(r[2]["wav_kb"] for r in rows)
    lines += [
        "",
        f"Summe: {len(rows)} Dateien; OGG {total:.0f} kB, WAV {total_w:.0f} kB ({total_w / 1024:.2f} MB).",
        "",
    ]
    for fname, k, m, *_ in rows:
        if "seam" in m:
            lines.append(f"Loop-Naht {fname}: Sprung {m['seam']:.2f}x (Grenze 3x)")
    LOG.write_text("\n".join(lines) + "\n", encoding="utf-8")


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))

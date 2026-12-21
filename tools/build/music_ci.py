"""Hilfsskript fuer .github/workflows/music.yml (D-0028).

Unterbefehle:
  render   fuehrt alle tools/audio/music/mus_*.py nacheinander aus; jeder Fehler wird
           als Annotation (::error) ausgegeben, der Lauf geht mit den uebrigen Stuecken
           weiter und endet am Schluss mit Exitcode 1, falls ein Stueck scheiterte.
  summary  liest assets/audio/music/loops.json, schreibt eine Tabelle nach
           $GITHUB_STEP_SUMMARY und meldet Auffaelligkeiten als Annotation.
           Exitcode 1 nur, wenn Ergebnis fehlt oder Pflichtwerte verfehlt sind.

Nur Standardbibliothek. Laeuft auch lokal (ohne GITHUB_STEP_SUMMARY: Ausgabe auf stdout).
"""

# ruff: noqa: E501  (lange Meldungstexte)
from __future__ import annotations

import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
MUSIC_DIR = ROOT / "tools/audio/music"
OUT_DIR = ROOT / "assets/audio/music"
LOG_FILE = OUT_DIR / "loops.json"

# Ziele laut design/audio-style.md, Klasse G (Musik): -16 LUFS +-2 dB, max. -1 dBTP.
TARGET_LUFS = -16.0
LUFS_TOLERANCE = 2.0
MAX_TRUE_PEAK = -1.0
# Annahmen (kein Pflichtwert in audio-style.md, daher nur Hinweis, kein Fehler):
PERIODICITY_HINT_DB = -40.0  # 2. und 3. Durchlauf sollten sich kaum unterscheiden
WRAP_JUMP_FACTOR = 3.0  # Nahtsprung darf nicht deutlich ueber dem 99,9-%-Sprung liegen
TAIL_CHARS = 1500


def _escape(text: str) -> str:
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def annotate(level: str, title: str, message: str, file: str | None = None) -> None:
    props = f"title={_escape(title)}"
    if file:
        props = f"file={file},{props}"
    print(f"::{level} {props}::{_escape(message)}", flush=True)


def cmd_render() -> int:
    scripts = sorted(MUSIC_DIR.glob("mus_*.py"))
    if not scripts:
        annotate(
            "error",
            "Keine Musik-Skripte",
            f"Keine mus_*.py in {MUSIC_DIR.relative_to(ROOT)} gefunden.",
        )
        return 1
    failed: list[str] = []
    for script in scripts:
        rel = script.relative_to(ROOT).as_posix()
        print(f"::group::{rel}", flush=True)
        proc = subprocess.run(
            [sys.executable, str(script)],
            cwd=ROOT,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
            encoding="utf-8",
            errors="replace",
        )
        print(proc.stdout, flush=True)
        print("::endgroup::", flush=True)
        if proc.returncode != 0:
            failed.append(script.name)
            tail = proc.stdout[-TAIL_CHARS:]
            annotate(
                "error",
                f"{script.name} fehlgeschlagen",
                f"Exitcode {proc.returncode}. Ende der Ausgabe:\n{tail}",
                rel,
            )
        else:
            print(f"OK: {script.name}", flush=True)
    if failed:
        annotate(
            "error",
            "Musik-Render",
            f"{len(failed)} von {len(scripts)} Skript(en) fehlgeschlagen: {', '.join(failed)}",
        )
        return 1
    print(f"Alle {len(scripts)} Skripte erfolgreich.")
    return 0


def _write_summary(text: str) -> None:
    target = os.environ.get("GITHUB_STEP_SUMMARY")
    if target:
        with open(target, "a", encoding="utf-8") as fh:
            fh.write(text)
    else:
        print(text)


def cmd_summary() -> int:
    if not LOG_FILE.exists():
        annotate(
            "error",
            "loops.json fehlt",
            f"{LOG_FILE.relative_to(ROOT).as_posix()} wurde nicht erzeugt.",
        )
        _write_summary("## Musik-Render\n\nKein Ergebnis: `loops.json` fehlt.\n")
        return 1
    log: dict[str, dict] = json.loads(LOG_FILE.read_text(encoding="utf-8"))
    errors = 0
    rows: list[str] = []
    for name, i in sorted(log.items()):
        lufs = i.get("lufs_integrated")
        tp = i.get("true_peak_dbtp")
        per = i.get("periodicity_diff_dbfs")
        wrap, typ = i.get("wrap_jump_vs_p99.9_diff", [None, None])
        loop_n, dec_n = i.get("loop_samples"), i.get("decoded_samples")
        flags: list[str] = []
        if lufs is None or abs(lufs - TARGET_LUFS) > LUFS_TOLERANCE:
            annotate(
                "error",
                f"{name}: Lautheit",
                f"{lufs} LUFS, Ziel {TARGET_LUFS} +-{LUFS_TOLERANCE} dB",
            )
            flags.append("LUFS")
            errors += 1
        if tp is None or tp > MAX_TRUE_PEAK + 0.05:
            annotate("error", f"{name}: True Peak", f"{tp} dBTP, Grenze {MAX_TRUE_PEAK} dBTP")
            flags.append("TP")
            errors += 1
        if per is not None and per > PERIODICITY_HINT_DB:
            annotate(
                "warning",
                f"{name}: Periodizitaet",
                f"Unterschied 2./3. Durchlauf {per} dBFS (Hinweisgrenze {PERIODICITY_HINT_DB}); Loop evtl. nicht nahtlos",
            )
            flags.append("Periodizitaet")
        if wrap is not None and typ and wrap > WRAP_JUMP_FACTOR * typ:
            annotate(
                "warning",
                f"{name}: Naht",
                f"Sprung Ende/Anfang {wrap} gegenueber 99,9-%-Wert {typ} (Faktor {WRAP_JUMP_FACTOR}); Klick moeglich",
            )
            flags.append("Naht")
        if loop_n is not None and dec_n is not None and loop_n != dec_n:
            annotate(
                "notice",
                f"{name}: Laenge",
                f"Dekodiert {dec_n} Samples, Loop {loop_n} (Differenz {dec_n - loop_n}); bei Vorbis ueblich, bei Loop-Punkten beachten",
            )
        rows.append(
            f"| {name} | {i.get('length_s')} | {i.get('bpm')} | {i.get('bars')} | {lufs} | {tp} | "
            f"{i.get('sample_peak_dbfs')} | {per} | {wrap} / {typ} | {loop_n} | {dec_n} | {i.get('size_kb')} | "
            f"{'ACHTUNG: ' + ', '.join(flags) if flags else 'ok'} |"
        )
    head = (
        "## Musik-Render (D-0028)\n\n"
        f"Ziel Klasse G: {TARGET_LUFS} LUFS +-{LUFS_TOLERANCE} dB, max. {MAX_TRUE_PEAK} dBTP. "
        f"{len(log)} Datei(en), Quelle: `loops.json`.\n\n"
        "| Datei | Laenge s | BPM | Takte | LUFS | True Peak dBTP | Sample-Peak dBFS | Periodizitaet dBFS | Naht / p99.9 | Samples Loop | Samples dekodiert | KB | Status |\n"
        "|---|---|---|---|---|---|---|---|---|---|---|---|---|\n"
    )
    _write_summary(head + "\n".join(rows) + "\n")
    return 1 if errors else 0


def main() -> int:
    if len(sys.argv) != 2 or sys.argv[1] not in ("render", "summary"):
        print(__doc__)
        return 2
    return cmd_render() if sys.argv[1] == "render" else cmd_summary()


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Setzt die Ausgabe von `selene --display-style=json2` in GitHub-Annotationen um.

Aufruf:  selene_annotations.py <selene-ausgabe-datei> <selene-exitcode> [<stderr-datei>]

Nur Standardbibliothek. Erwartetes Format (json2): pro Zeile ein JSON-Objekt,
  {"type":"Diagnostic","severity":"Error|Warning|...","code":"...","message":"...",
   "primary_label":{"filename":"src/x.luau","span":{"start":12,"end":15,
                    "start_line":0,"start_column":4,"end_line":0,"end_column":7}, ...}, ...}
  {"type":"Summary","errors":N,"warnings":N,"parse_errors":N}
Das Format wird tolerant gelesen: Zeilen, die kein JSON sind, ganze JSON-Listen und
fehlende Felder fuehren nie zum Absturz. Zeile und Spalte werden bevorzugt aus dem
Byte-Offset `span.start` und der Quelldatei berechnet (1-basiert, unabhaengig davon,
ob die Felder start_line/start_column 0- oder 1-basiert sind); nur ohne lesbare Datei
wird start_line + 1 / start_column + 1 verwendet (Annahme: 0-basiert).

Exitcode: 0 nur, wenn Selene 0 lieferte und kein Befund (Fehler oder Warnung) gelesen wurde.
"""

from __future__ import annotations

import collections
import json
import sys
from pathlib import Path

MAX_RAW_IN_ANNOTATION = 1500  # Zeichen der Rohausgabe in der Notfall-Annotation


def esc_data(text: str) -> str:
    return text.replace("%", "%25").replace("\r", "%0D").replace("\n", "%0A")


def esc_prop(text: str) -> str:
    return esc_data(text).replace(":", "%3A").replace(",", "%2C")


def as_int(value: object) -> int | None:
    return value if isinstance(value, int) and not isinstance(value, bool) else None


def iter_objects(text: str):
    """Liefert (Objekt, None) fuer JSON-Objekte, (None, Zeile) fuer alles andere."""
    stripped = text.strip()
    if stripped.startswith("["):
        try:
            data = json.loads(stripped)
            if isinstance(data, list):
                for item in data:
                    yield (item, None) if isinstance(item, dict) else (None, str(item))
                return
        except ValueError:
            pass
    for line in text.splitlines():
        if not line.strip():
            continue
        try:
            obj = json.loads(line)
        except ValueError:
            yield None, line
            continue
        if isinstance(obj, dict):
            yield obj, None
        else:
            yield None, line


_source_cache: dict[str, bytes | None] = {}


def read_source(path: str) -> bytes | None:
    if path not in _source_cache:
        try:
            _source_cache[path] = Path(path).read_bytes()
        except OSError:
            _source_cache[path] = None
    return _source_cache[path]


def locate(filename: str, span: dict) -> tuple[int, int]:
    start = as_int(span.get("start"))
    source = read_source(filename) if filename else None
    if source is not None and start is not None and 0 <= start <= len(source):
        before = source[:start]
        line = before.count(b"\n") + 1
        col = start - (before.rfind(b"\n") + 1) + 1
        return line, col
    line0 = as_int(span.get("start_line"))
    col0 = as_int(span.get("start_column"))
    return (line0 + 1 if line0 is not None else 1, col0 + 1 if col0 is not None else 1)


def level_of(severity: str) -> str:
    s = severity.lower()
    if s == "error":
        return "error"
    if s == "warning":
        return "warning"
    return "notice"


def main(argv: list[str]) -> int:
    if len(argv) < 3:
        print("Aufruf: selene_annotations.py <ausgabe> <exitcode> [<stderr>]", file=sys.stderr)
        return 2
    out_path, exit_arg = Path(argv[1]), argv[2]
    err_path = Path(argv[3]) if len(argv) > 3 else None
    try:
        selene_exit = int(exit_arg)
    except ValueError:
        selene_exit = 1

    raw = out_path.read_text(encoding="utf-8", errors="replace") if out_path.exists() else ""
    err = (
        err_path.read_text(encoding="utf-8", errors="replace")
        if err_path is not None and err_path.exists()
        else ""
    )

    findings: list[dict] = []
    summary: dict | None = None
    unknown: list[str] = []
    for obj, other in iter_objects(raw):
        if obj is None:
            unknown.append(other or "")
        elif obj.get("type") == "Summary":
            summary = obj
        elif obj.get("type") == "Diagnostic" or "primary_label" in obj or "code" in obj:
            findings.append(obj)
        else:
            unknown.append(json.dumps(obj, ensure_ascii=False))

    # Rohausgabe immer im Log (fuer Angemeldete), Annotationen danach.
    print("=== Selene Rohausgabe (stdout) ===")
    print(raw.rstrip() or "(leer)")
    if err.strip():
        print("=== Selene stderr ===")
        print(err.rstrip())
    print(f"=== Selene Exitcode: {selene_exit} ===")

    counts: collections.Counter[str] = collections.Counter()
    lines: list[tuple[str, str]] = []  # (level, annotation)
    blocking = 0
    for d in findings:
        severity = str(d.get("severity", "Error"))
        level = level_of(severity)
        if level != "notice":
            blocking += 1
        code = str(d.get("code", "unbekannt"))
        counts[code] += 1
        message = str(d.get("message", ""))
        label = d.get("primary_label") if isinstance(d.get("primary_label"), dict) else {}
        filename = str(label.get("filename", "")).replace("\\", "/")
        span = label.get("span") if isinstance(label.get("span"), dict) else {}
        line, col = locate(filename, span)
        props = f"file={esc_prop(filename)},line={line},col={col}" if filename else ""
        head = f"::{level} {props}" if props else f"::{level}"
        lines.append((level, f"{head}::{esc_data(f'{code}: {message}')}"))

    # Fehler vor Warnungen: GitHub zeigt je Schritt nur die ersten 10 je Stufe.
    order = {"error": 0, "warning": 1, "notice": 2}
    lines.sort(key=lambda item: order[item[0]])

    failed = selene_exit != 0 or blocking > 0
    if failed:
        # Zusammenfassung zuerst, damit sie sicher unter den ersten 10 Fehlern liegt.
        if findings:
            per_code = ", ".join(f"{c}: {n}" for c, n in counts.most_common())
            text = f"Selene: {len(findings)} Befunde ({per_code})"
            if summary:
                text += (
                    f"; Selene-Summary errors={summary.get('errors')}"
                    f" warnings={summary.get('warnings')}"
                    f" parse_errors={summary.get('parse_errors')}"
                )
            print(f"::error title=Selene Zusammenfassung::{esc_data(text)}")
        else:
            # Kein Befund lesbar, aber Selene schlug fehl: Rohtext in die Annotation,
            # weil das Log ohne Anmeldung nicht sichtbar ist.
            parts = [f"Selene Exitcode {selene_exit}, keine Befunde im erwarteten JSON-Format lesbar."]
            snippet = (err.strip() + "\n" + raw.strip()).strip()
            if snippet:
                parts.append(snippet[:MAX_RAW_IN_ANNOTATION])
            print(f"::error title=Selene Rohausgabe::{esc_data(chr(10).join(parts))}")
    for _, annotation in lines:
        print(annotation)
    if unknown and failed:
        sample = " | ".join(unknown)[:MAX_RAW_IN_ANNOTATION]
        print(f"::warning title=Selene unbekannte Ausgabezeilen::{esc_data(sample)}")

    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))

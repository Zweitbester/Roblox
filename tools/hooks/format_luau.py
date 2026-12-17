"""Claude-Code-Hook: formatiert eine gerade bearbeitete .luau/.lua-Datei mit StyLua.

Liest die Hook-Daten (JSON) von stdin. Tut nichts bei anderen Dateitypen,
in ausgeschlossenen Ordnern oder wenn StyLua nicht installiert ist
(z. B. weil die Windows-Anwendungssteuerung die .exe blockiert).
Bricht den Agenten nie ab.
"""

import json
import shutil
import subprocess
import sys
from pathlib import Path

PROJECT_ROOT = Path(__file__).resolve().parents[2]
EXCLUDED_DIRS = frozenset({"Packages", "ServerPackages", "DevPackages", "build", ".git", ".venv"})
SUFFIXES = (".luau", ".lua")


def is_excluded(path: str) -> bool:
    """True, wenn ein Bestandteil des Pfads ein ausgeschlossener Ordner ist."""
    return any(part in EXCLUDED_DIRS for part in Path(path).resolve().parts)


def main() -> int:
    try:
        data = json.load(sys.stdin)
    except json.JSONDecodeError:
        return 0

    path = (data.get("tool_input") or {}).get("file_path", "")
    if not path.endswith(SUFFIXES) or is_excluded(path):
        return 0

    stylua = shutil.which("stylua")
    if stylua is None:
        print("Hinweis: stylua nicht gefunden – Datei nicht formatiert.", file=sys.stderr)
        return 0

    try:
        result = subprocess.run(
            [stylua, path], cwd=PROJECT_ROOT, capture_output=True, text=True, timeout=30
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        print(f"Hinweis: stylua nicht ausführbar ({exc}).", file=sys.stderr)
        return 0
    if result.returncode != 0:
        print(f"stylua meldet Probleme in {path}:\n{result.stderr}", file=sys.stderr)
    return 0


if __name__ == "__main__":
    sys.exit(main())

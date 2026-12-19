#!/usr/bin/env bash
# Baut das komplette Wald-Paket (T-0026) neu: Kit, 10 Gegner, Boss. Aufruf aus der Projektwurzel.
set -e
for s in forest_kit forest_enemies boss_knorrmahd; do
  blender -b --factory-startup -P "tools/art/blender/$s.py" -- "$@"
done

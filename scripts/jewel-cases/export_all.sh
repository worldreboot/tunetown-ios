#!/bin/bash
# Re-exports the original jewel case designs into TuneTown/JewelCases.
# Usage: scripts/jewel-cases/export_all.sh "<folder with the .blend files>" [path to blender]
set -euo pipefail

DESIGNS="${1:?Pass the folder that holds the .blend designs}"
BLENDER="${2:-/c/Program Files/Blender Foundation/Blender 4.4/blender.exe}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$ROOT/TuneTown/JewelCases"

# tier:design file
for pair in \
  "common:artist_edition_album_palette" \
  "uncommon:artist_edition_olivia_rodrigo" \
  "rare:artist_edition_gold_tier" \
  "epic:artist_edition_tune64_seal"; do
  tier="${pair%%:*}"
  design="${pair#*:}"
  "$BLENDER" -b --factory-startup "$DESIGNS/$design.blend" \
    --python "$ROOT/scripts/jewel-cases/export_jewel_cases.py" -- "$tier" "$OUT"
done

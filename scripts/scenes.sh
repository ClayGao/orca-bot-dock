#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
folder="$1"
shift
for lang in zh en; do
  mkdir -p "$root/out/$folder/$lang"
  for scene in "$@"; do
    "$root/build/bot-dock" --render "$scene" --lang "$lang" --crop --scale 2 --out "$root/out/$folder/$lang/$scene.png"
  done &
done
wait
ls "$root/out/$folder"/*

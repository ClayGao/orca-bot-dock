#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
dock="$root/build/bot-dock"
out="$root/out"
command -v ffmpeg >/dev/null || { echo "ffmpeg is needed for the films" >&2; exit 69; }
[ -x "$dock" ] || "$root/scripts/build.sh"
mkdir -p "$out/positions" "$out/states/zh" "$out/states/en" "$out/films" "$out/one-bot"

for desk in desktop laptop; do
  if [ "$desk" = desktop ]; then size=1920x1080; scale=1; else size=1512x982; scale=2; fi
  for place in left right top; do
    for scene in closed open; do
      "$dock" --render "$scene" --place "$place" --desk "$desk" --scale "$scale" --out "$out/positions/$size-$place-$scene.png" &
    done
  done
  wait
done

"$dock" --render all --lang zh --crop --scale 2 --out "$out/states/zh" &
"$dock" --render all --lang en --crop --scale 2 --place left --out "$out/states/en" &
for scene in closed eight-bots one-bot orca-closed waiting; do
  "$dock" --render "$scene" --place top --desk laptop --crop --scale 2 --out "$out/states/notch-$scene.png"
done
wait

film() {
  local name="$1" place="$2" desk="$3" file="$4"
  shift 4
  local work
  work="$(mktemp -d)"
  "$dock" --film "$name" --place "$place" --desk "$desk" --scale 1 --fps 60 --out "$work" "$@"
  ffmpeg -v error -y -framerate 60 -i "$work/%04d.png" -vf "tpad=stop_mode=clone:stop_duration=0.5" \
    -c:v libx264 -crf 14 -preset fast -pix_fmt yuv420p -movflags +faststart "$out/$file.mp4"
  mv "$work/trace.json" "$out/$file.json"
  rm -f "$work"/[0-9][0-9][0-9][0-9].png
  rmdir "$work"
}

for name in open close interrupt switch; do film "$name" right desktop "films/$name" & done
wait
film interrupt top laptop films/interrupt-notch &
film open right desktop films/open-reduced --reduced &
film drag right desktop films/drag &
film drag right laptop films/drag-notch &
wait
film grow right desktop films/grow &
film grow top laptop films/grow-notch &
wait
wait
for place in left right top; do
  for scene in closed open; do
    "$dock" --render "$scene" --solo --place "$place" --desk desktop --scale 1 --out "$out/one-bot/1920x1080-$place-$scene.png" &
  done
done
wait
film open right desktop one-bot/right-open --solo &
film interrupt right desktop one-bot/right-interrupt --solo &
film close right desktop one-bot/right-close --solo &
film open top desktop one-bot/top-open --solo &
wait
du -sh "$out"

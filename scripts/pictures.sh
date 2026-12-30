#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
dock="$root/build/bot-dock"
for tool in ffmpeg rsvg-convert; do
  command -v "$tool" >/dev/null || { echo "$tool is needed for the pictures" >&2; exit 69; }
done
[ -x "$dock" ] || "$root/scripts/build.sh"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
mkdir -p "$root/docs/images" "$root/media"

small() { ffmpeg -v error -y -i "$1" -vf "$3" -map_metadata -1 -frames:v 1 -compression_level 9 -pred mixed -pix_fmt rgb24 "$2"; }

still() {
  "$dock" --showcase "$1" ${3:+"$3"} --scale 2 --crop 660x440 --out "$work/$1-$2.png"
  small "$work/$1-$2.png" "$root/docs/images/$1-$2.png" null
}

page() {
  "$dock" --showcase "$1" ${3:+"$3"} --scale 2.25 --out "$work/$2.png"
  small "$work/$2.png" "$root/media/$2.png" "scale=$4:flags=lanczos"
}

film() {
  "$dock" --showcase "$1" ${3:+"$3"} --scale "$4" --fps 25 --out "$work/$1-$2"
  ffmpeg -v error -y -framerate 25 -i "$work/$1-$2/%04d.png" -filter_complex \
    "$5,split[a][b];[a]palettegen=stats_mode=full[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
    -loop 0 "$root/docs/images/$1-$2.gif"
}

rsvg-convert -w 512 -h 512 "$root/media/icon.svg" -o "$work/icon.png"
cp "$work/icon.png" "$root/media/icon.png"
for name in chat ask busy files left top paired options; do
  still "$name" light "" &
  still "$name" dark --night &
done
page ask cover "" 1600:1000 &
page busy screenshot-busy "" 2160:1350 &
page top screenshot-top --night 2160:1350 &
wait
film hero light "" 1.5 null &
film hero dark --night 1.5 null &
film drag light "" 1 null &
film drag dark --night 1 null &
wait

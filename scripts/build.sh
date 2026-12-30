#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
out="${1:-$root/build/bot-dock}"
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Bot Dock needs the Xcode Command Line Tools. Install them with: xcode-select --install" >&2
  exit 69
fi
mkdir -p "$(dirname "$out")"
if [ "${FAST:-}" = 1 ]; then
  objects="$root/build/objects-$(basename "$out")"
  mkdir -p "$objects"
  files=("$root"/native/Core/*.swift)
  for file in "$root"/native/App/*.swift; do
    if [ "${TESTS:-}" != 1 ] || [ "$(basename "$file")" != main.swift ]; then files+=("$file"); fi
  done
  if [ "${TESTS:-}" = 1 ]; then files+=("$root"/native/Tests/*.swift); fi
  {
    echo '{"": {"swift-dependencies": "'"$objects"'/all.swiftdeps"}'
    for file in "${files[@]}"; do
      name="$(basename "$file" .swift)"
      echo ',"'"$file"'": {"object": "'"$objects/$name"'.o", "swift-dependencies": "'"$objects/$name"'.swiftdeps"}'
    done
    echo '}'
  } > "$objects/map.json"
  swiftc -Onone -incremental -j 6 -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-name BotDock \
    -module-cache-path "$root/build/cache" -output-file-map "$objects/map.json" "${files[@]}" -o "$out"
  echo "$out"
  exit
fi
work="$(mktemp -d)"
fresh="$out.new.$$"
trap 'rm -rf "$work"; rm -f "$fresh"' EXIT
swiftc -O -wmo -swift-version 5 -target "$(uname -m)-apple-macosx14.0" -module-name BotDock \
  -module-cache-path "$work/cache" \
  "$root"/native/Core/*.swift "$root"/native/App/*.swift -o "$work/bot-dock"
strip -x "$work/bot-dock"
codesign --force --sign - "$work/bot-dock" 2>/dev/null
cp "$work/bot-dock" "$fresh"
mv -f "$fresh" "$out"
echo "$out"

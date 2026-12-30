#!/bin/bash
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
TESTS=1 FAST=1 "$root/scripts/build.sh" "$root/build/tests" || exit 1
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
pids=()
for group in motion text orca dock shape remote answer input ring; do
  "$root/build/tests" "$group" > "$work/$group" 2>&1 &
  pids+=($!)
done
bad=0
for pid in "${pids[@]}"; do wait "$pid" || bad=1; done
cat "$work"/*
exit $bad

#!/bin/bash
set -uo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root" || exit 1
FAST=1 scripts/build.sh "$root/build/dev" || exit 1
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
node --test 'test/*.test.js' > "$work/worker" 2>&1 &
worker=$!
scripts/test-native.sh > "$work/native" 2>&1
native=$?
wait "$worker"
worker=$?
cat "$work/native" "$work/worker"
echo "native tests: $([ $native = 0 ] && echo passed || echo FAILED), worker tests: $([ $worker = 0 ] && echo passed || echo FAILED)"
[ $native = 0 ] && [ $worker = 0 ]

#!/usr/bin/env bash
#
# Checks of the levels plugin (see src/Project.hx): a .levels file gives what
# the same file gives through the ldtk plugin, and the objects of a level are
# created from its entities.
#
# - headless node: run, every check must pass;
# - clay web: built only.
#
# Usage: tests/levels/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

echo "==> headless node"
LOG="$(mktemp -t ceramic-levels)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "levels:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "headless node: FAILED (log: $LOG)"
    exit 1
fi

echo "==> clay web"
ceramic clay build web --setup --assets "$@"

echo "levels: OK"

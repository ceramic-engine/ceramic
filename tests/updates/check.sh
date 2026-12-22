#!/usr/bin/env bash
#
# Checks of what is updated each frame (see src/Project.hx).
#
# Usage: tests/updates/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

LOG="$(mktemp -t ceramic-updates)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "updates:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "updates: FAILED (log: $LOG)"
    exit 1
fi
echo "updates: OK"

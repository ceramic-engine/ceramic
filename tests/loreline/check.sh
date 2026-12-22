#!/usr/bin/env bash
#
# Checks of the loreline plugin (see src/Project.hx): scripts and translations.
#
# Usage: tests/loreline/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

LOG="$(mktemp -t ceramic-loreline)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "loreline:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "loreline: FAILED (log: $LOG)"
    exit 1
fi
echo "loreline: OK"

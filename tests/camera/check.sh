#!/usr/bin/env bash
#
# Checks of ceramic.Camera (see src/Project.hx).
#
# Usage: tests/camera/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

LOG="$(mktemp -t ceramic-camera)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "camera:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "camera: FAILED (log: $LOG)"
    exit 1
fi
echo "camera: OK"

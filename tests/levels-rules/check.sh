#!/usr/bin/env bash
#
# Checks that the rule engine of the levels plugin gives the auto tiles that
# are stored in a file written by the LDtk editor (see src/Project.hx).
#
# The file is not part of this repository: its path is the first argument, or
# ../../../zenith/assets/worldMap.ldtk when there is none. It is only read.
#
# Usage: tests/levels-rules/check.sh [file.ldtk] [extra ceramic options]
#
set -eu

# A path given by the caller is relative to where it is called from
FILE=""
if [ $# -gt 0 ] && [ -f "$1" ]; then
    FILE="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
    shift
fi
cd "$(dirname "$0")"
[ -n "$FILE" ] || FILE="../../../zenith/assets/worldMap.ldtk"
if [ ! -f "$FILE" ]; then
    echo "levels-rules: SKIPPED (no file at $FILE)"
    exit 0
fi
cp "$FILE" assets/reference.txt

LOG="$(mktemp -t ceramic-levels-rules)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "rules:|FAILED" "$LOG" || true
if ! grep -q "layers, 0 failed" "$LOG"; then
    echo "levels-rules: FAILED (log: $LOG)"
    exit 1
fi

echo "levels-rules: OK"

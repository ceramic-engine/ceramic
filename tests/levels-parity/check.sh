#!/usr/bin/env bash
#
# Checks that the levels plugin builds the same thing as before from the
# same files (see src/Project.hx).
#
# Everything it builds from each `.levels` file of `in/` is written as text
# in `out/now/`, and compared with the text kept in `out/kept/`. So is what
# an export to LDtk gives from the same file, with what it leaves out.
#
# - `check.sh keep`: writes the texts in `out/kept/`. Done once, with the
#   version of the plugin that is the reference.
# - `check.sh`: writes the texts in `out/now/` and compares.
#
# The files of `in/` are made by `make-in.sh`. Nothing of `in/` or `out/` is
# part of the repository.
#
set -u
cd "$(dirname "$0")"
MODE="${1:-compare}"
[ "$MODE" = "keep" ] && TARGET="out/kept" || TARGET="out/now"
mkdir -p "$TARGET"
if ! ls in/*.levels > /dev/null 2>&1; then
    echo "levels-parity: SKIPPED (no file in in/: run make-in.sh)"
    exit 0
fi

LOG="$(mktemp -t ceramic-levels-parity)"
LEVELS_PARITY_IN="$(pwd)/in" LEVELS_PARITY_OUT="$(pwd)/$TARGET" ceramic headless run node --setup --assets > "$LOG" 2>&1 || true
grep -E "parity:|FAILED" "$LOG" || true
if ! grep -q "files, 0 failed" "$LOG"; then
    echo "levels-parity: FAILED (log: $LOG)"
    exit 1
fi
[ "$MODE" = "keep" ] && { echo "levels-parity: kept"; exit 0; }

failed=0
for kept in out/kept/*.txt; do
    name="$(basename "$kept")"
    if [ ! -f "out/now/$name" ]; then
        echo "levels-parity: $name: not written"
        failed=$((failed + 1))
    elif ! cmp -s "$kept" "out/now/$name"; then
        echo "levels-parity: $name: DIFFERS"
        diff "$kept" "out/now/$name" | head -6 | cut -c1-200
        failed=$((failed + 1))
    fi
done
if [ "$failed" -gt 0 ]; then
    echo "levels-parity: $failed FAILED"
    exit 1
fi
echo "levels-parity: OK"

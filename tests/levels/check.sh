#!/usr/bin/env bash
#
# Checks of the levels plugin (see src/Project.hx): a .levels file gives what
# the same file gives through the ldtk plugin, and the objects of a level are
# created from its entities.
#
# - headless node: run, every check must pass;
# - clay web: what is drawn when a layer has tiles of two images, whether the
#   file names two tilesets (a file of before) or one tileset of two images,
#   in the Electron runner with a hidden window. The other checks are not run
#   there.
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

# Some sandboxed shells export ELECTRON_RUN_AS_NODE, which breaks the runner
unset ELECTRON_RUN_AS_NODE

WEB_LOG="$(mktemp -t ceramic-levels-web)"
CERAMIC_RUNNER_MUTE_AUDIO=1 ceramic web project --run --hidden > "$WEB_LOG" 2>&1 &
WEB_PID=$!
WAITED=0
while kill -0 "$WEB_PID" 2>/dev/null; do
    # The app quits by itself once it printed its result
    if [ "$WAITED" -ge 60 ]; then
        echo "clay web: timed out"
        kill "$WEB_PID" 2>/dev/null || true
        break
    fi
    sleep 1
    WAITED=$((WAITED + 1))
done
grep -E "levels:|FAILED" "$WEB_LOG" || true
if ! grep -q "checks, 0 failed" "$WEB_LOG"; then
    echo "clay web: FAILED (log: $WEB_LOG)"
    exit 1
fi

echo "levels: OK"

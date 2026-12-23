#!/usr/bin/env bash
#
# Checks of ceramic.PixelViewport (see src/Project.hx).
#
# - headless node: the steps of the view and of what moves smoothly;
# - clay web: the same, then what is drawn, in the Electron runner with a
#   hidden window.
#
# Usage: tests/pixel-viewport/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

echo "==> headless node"
LOG="$(mktemp -t ceramic-pixel-viewport)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "pixel-viewport:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "headless node: FAILED (log: $LOG)"
    exit 1
fi

echo "==> clay web"
ceramic clay build web --setup --assets "$@"

# Some sandboxed shells export ELECTRON_RUN_AS_NODE, which breaks the runner
unset ELECTRON_RUN_AS_NODE

WEB_LOG="$(mktemp -t ceramic-pixel-viewport-web)"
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
grep -E "pixel-viewport:|FAILED" "$WEB_LOG" || true
if ! grep -q "checks, 0 failed" "$WEB_LOG"; then
    echo "clay web: FAILED (log: $WEB_LOG)"
    exit 1
fi

echo "pixel-viewport: OK"

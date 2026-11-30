#!/usr/bin/env bash
#
# Checks of the audio runtime (see src/Project.hx): busses, players, the
# master bus, mute and pause, the end of a sound, fades and filters.
#
# Nothing is heard: the checks run on the headless backend, where time passes
# for the sounds (their position follows the time of the app and they reach
# their end) and where what the runtime asks is kept to be read back.
#
# - headless node: run, every check must pass;
# - clay web: built, then run in the Electron runner with a hidden window and
#   its audio output muted (CERAMIC_RUNNER_MUTE_AUDIO): the same checks with
#   real Web Audio, and the level of what leaves the master bus measured
#   while a tone plays (bus and master volumes, mute, a filter on master).
#
# Usage: tests/audio/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

echo "==> headless node"
LOG="$(mktemp -t ceramic-audio)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "audio:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "headless node: FAILED (log: $LOG)"
    exit 1
fi

echo "==> clay web"
ceramic clay build web --setup --assets "$@"

# Some sandboxed shells export ELECTRON_RUN_AS_NODE, which breaks the runner
unset ELECTRON_RUN_AS_NODE

WEB_LOG="$(mktemp -t ceramic-audio-web)"
CERAMIC_RUNNER_MUTE_AUDIO=1 ceramic web project --run --hidden > "$WEB_LOG" 2>&1 &
WEB_PID=$!
WAITED=0
while kill -0 "$WEB_PID" 2>/dev/null; do
    # The app quits by itself once it printed its result
    if [ "$WAITED" -ge 120 ]; then
        echo "clay web: timed out"
        kill "$WEB_PID" 2>/dev/null || true
        break
    fi
    sleep 1
    WAITED=$((WAITED + 1))
done
grep -E "audio:|FAILED" "$WEB_LOG" || true
if ! grep -q "checks, 0 failed" "$WEB_LOG"; then
    echo "clay web: FAILED (log: $WEB_LOG)"
    exit 1
fi

echo "audio: OK"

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
# - unity (only when CERAMIC_UNITY_EDITOR is the path of a Unity editor
#   executable): exported, then played in that editor run in batch mode. The
#   same checks, then levels read where the sound leaves the audio listener:
#   bus and master volumes after the filters, a filter on master applied to
#   every bus, a filter added to a bus while a sound plays on it, the low
#   pass and the high pass of ceramic, 40 voices at once. And what makes the
#   audio of unity what it is: the engine and the worklets run as Burst
#   code, and the audio thread keeps mixing during garbage collections.
#   This one does play its tones on the audio output of the machine.
#   (`ceramic unity build unity --variant filter_host` hosts the engine in
#   OnAudioFilterRead instead of a scriptable generator.)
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

if [ -n "${CERAMIC_UNITY_EDITOR:-}" ]; then
    echo "==> unity"
    ceramic unity build unity --setup --assets "$@"

    # Plays the scene in the editor and quits it once the result is printed
    UNITY_PROJECT="$PWD/project/unity/audio"
    mkdir -p "$UNITY_PROJECT/Assets/Editor"
    cp unity/AudioCheckRunner.cs "$UNITY_PROJECT/Assets/Editor/"

    UNITY_LOG="$(mktemp -t ceramic-audio-unity)"
    "$CERAMIC_UNITY_EDITOR" -batchmode -projectPath "$UNITY_PROJECT" -executeMethod AudioCheckRunner.Run -logFile "$UNITY_LOG" &
    UNITY_PID=$!
    WAITED=0
    while kill -0 "$UNITY_PID" 2>/dev/null; do
        # The first run imports the whole project, which takes minutes
        if [ "$WAITED" -ge 900 ]; then
            echo "unity: timed out"
            kill "$UNITY_PID" 2>/dev/null || true
            break
        fi
        sleep 1
        WAITED=$((WAITED + 1))
    done
    grep -E "audio: |FAILED|error CS" "$UNITY_LOG" || true
    if ! grep -q "checks, 0 failed" "$UNITY_LOG"; then
        echo "unity: FAILED (log: $UNITY_LOG)"
        exit 1
    fi
fi

echo "audio: OK"

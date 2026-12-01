#!/usr/bin/env bash
#
# Checks of the audio events (see src/Project.hx): a bank loaded from a
# `.audio` file, its events played by constant and by name, the choice of a
# sound, the limits, the delay and the fades, the priorities.
#
# Nothing is heard:
# - headless node: time passes for the sounds, no audio device is opened;
# - clay web: built, then run in the Electron runner with a hidden window and
#   its audio output muted (CERAMIC_RUNNER_MUTE_AUDIO), with real Web Audio;
# - clay native (macOS only): built, then run with a window that is never
#   shown and the null audio device (CLAY_AUDIO_MUTED).
#
# Usage: tests/audio-events/check.sh [extra ceramic options]
#
set -eu
cd "$(dirname "$0")"

echo "==> headless node"
LOG="$(mktemp -t ceramic-audio-events)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "audio events:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "headless node: FAILED (log: $LOG)"
    exit 1
fi

echo "==> clay web"
ceramic clay build web --setup --assets "$@"

# Some sandboxed shells export ELECTRON_RUN_AS_NODE, which breaks the runner
unset ELECTRON_RUN_AS_NODE

WEB_LOG="$(mktemp -t ceramic-audio-events-web)"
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
grep -E "audio events:|FAILED" "$WEB_LOG" || true
if ! grep -q "checks, 0 failed" "$WEB_LOG"; then
    echo "clay web: FAILED (log: $WEB_LOG)"
    exit 1
fi

if [ "$(uname -s)" = Darwin ]; then
    echo "==> clay native (mac)"
    # clay_sdl_headless: the window of the test is never shown
    ceramic clay build mac --setup --assets -D clay_sdl_headless "$@"

    NATIVE_LOG="$(mktemp -t ceramic-audio-events-native)"
    # Never without the null audio device
    CLAY_AUDIO_MUTED=1 project/mac/audioevents.app/Contents/MacOS/audioevents > "$NATIVE_LOG" 2>&1 &
    NATIVE_PID=$!
    WAITED=0
    while kill -0 "$NATIVE_PID" 2>/dev/null; do
        if [ "$WAITED" -ge 120 ]; then
            echo "clay native: timed out"
            kill "$NATIVE_PID" 2>/dev/null || true
            break
        fi
        sleep 1
        WAITED=$((WAITED + 1))
    done
    grep -E "audio events:|FAILED" "$NATIVE_LOG" || true
    if ! grep -q "checks, 0 failed" "$NATIVE_LOG"; then
        echo "clay native: FAILED (log: $NATIVE_LOG)"
        exit 1
    fi
fi

# unity (only when CERAMIC_UNITY_EDITOR is the path of a Unity editor
# executable): exported, then played in that editor run in batch mode, with
# the audio output of the editor muted
if [ -n "${CERAMIC_UNITY_EDITOR:-}" ]; then
    echo "==> unity"
    ceramic unity build unity --setup --assets "$@"

    UNITY_PROJECT="$PWD/project/unity/audioevents"
    mkdir -p "$UNITY_PROJECT/Assets/Editor"
    cp unity/AudioEventsCheckRunner.cs "$UNITY_PROJECT/Assets/Editor/"

    UNITY_LOG="$(mktemp -t ceramic-audio-events-unity)"
    "$CERAMIC_UNITY_EDITOR" -batchmode -projectPath "$UNITY_PROJECT" -executeMethod AudioEventsCheckRunner.Run -logFile "$UNITY_LOG" &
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
    grep -E "audio events: |FAILED|error CS" "$UNITY_LOG" || true
    if ! grep -q "checks, 0 failed" "$UNITY_LOG"; then
        echo "unity: FAILED (log: $UNITY_LOG)"
        exit 1
    fi
fi

echo "audio events: all good"

#!/usr/bin/env bash
#
# Stress test of the audio filters on clay native (macOS), without any
# sound: the app runs with the null audio device (CLAY_AUDIO_MUTED=1), which
# keeps the mixer and the bus filters running on the audio thread, and it
# refuses to play anything on another device.
#
# The app first checks that filters act on the audio (low pass, a filter
# that writes a signature, removal), then, while sounds play on three
# buses, it adds, removes and moves filters, writes their params one by one
# and in batches, allocates, forces garbage collections and starts and
# stops sounds. It fails when:
#
# - it crashes, or a watchdog thread sees the main thread or the audio
#   thread stall (the stacks are then sampled into the logs folder);
# - `ready` does not fire exactly once for an add, or fires for a filter
#   that is not attached anymore;
# - a removed filter still processes after a quarter of a second;
# - a worklet sees half of a batch of params, params that were not set
#   yet, or does not end up with the last params written;
# - worklets are left once every filter is removed;
# - (standalone mode) the memory of the process grows.
#
# Two modes: `standalone` (worklets transpiled to plain C++, the audio thread
# never enters the hxcpp runtime: what a native build does by default) and
# `legacy` (worklets run through hxcpp on the audio thread, what a build
# does with `-D ceramic_no_standalone_audio_worklets`, which ceramic.yml
# sets for every variant that is not a standalone one). Both are run unless
# one is asked for.
#
# Usage: tests/audio-filters/check.sh [options] [extra ceramic options]
#   --legacy, --standalone   only this mode
#   --widen                  the variant that keeps both threads longer inside
#                            the sections where they hand data over
#   --tsan                   standalone mode with the worklet library and its glue
#                            checked by ThreadSanitizer (any report fails the run)
#   --variant NAME           another variant of ceramic.yml, built with the extra
#                            ceramic options given (for instance, legacy mode without
#                            the concurrent garbage collector:
#                            --variant legacy_nocgc -D ceramic_no_concurrent_gc)
#   --symbols                build with the hxcpp define HXCPP_DEBUG_LINK, which keeps
#                            the names of the functions in the binary, so that crash
#                            reports and `sample` show readable stacks. ceramic.yml
#                            already sets it for every variant: the option states it
#                            on the command line too, and fails if the binary that is
#                            about to run has no symbols.
#   --long                   5 minutes of stress for each run (default: 20 seconds)
#   --seconds N              N seconds of stress for each run
#   --runs N                 number of runs for each mode (default: 1)
#   --seed N                 seed of the random operations (default: from the clock)
#   --no-build               run the binaries of a previous build
#
set -u
cd "$(dirname "$0")"

MODES=""
WIDEN=0
TSAN=0
SECONDS_OF_STRESS=20
RUNS=1
SEED=""
BUILD=1
SYMBOLS=0
EXTRA=()

while [ $# -gt 0 ]; do
    case "$1" in
        --legacy) MODES="$MODES legacy" ;;
        --standalone) MODES="$MODES standalone" ;;
        --widen) WIDEN=1 ;;
        --tsan) TSAN=1; MODES="standalone" ;;
        --variant) shift; MODES="$MODES $1" ;;
        --long) SECONDS_OF_STRESS=300 ;;
        --seconds) shift; SECONDS_OF_STRESS="$1" ;;
        --runs) shift; RUNS="$1" ;;
        --seed) shift; SEED="$1" ;;
        --no-build) BUILD=0 ;;
        --symbols) SYMBOLS=1; EXTRA+=("-D" "HXCPP_DEBUG_LINK") ;;
        *) EXTRA+=("$1") ;;
    esac
    shift
done
[ -n "$MODES" ] || MODES="legacy standalone"

if [ "$(uname -s)" != Darwin ]; then
    echo "audio filters: only run on macOS for now"
    exit 0
fi

mkdir -p logs
APP_DIR="project/mac/audio-filters.app/Contents/MacOS"
FAILED=0

for MODE in $MODES; do

    VARIANT="$MODE"
    [ "$WIDEN" = 1 ] && VARIANT="${MODE}_widen"
    [ "$TSAN" = 1 ] && VARIANT="standalone_tsan"
    BIN="$APP_DIR/audio-filters-$VARIANT"

    if [ "$BUILD" = 1 ]; then
        echo "==> build $VARIANT"
        if [ "$VARIANT" = legacy ]; then
            ceramic clay build mac --setup --assets ${EXTRA[@]+"${EXTRA[@]}"} > "logs/build-$VARIANT.log" 2>&1
        else
            ceramic clay build mac --setup --assets --variant "$VARIANT" ${EXTRA[@]+"${EXTRA[@]}"} > "logs/build-$VARIANT.log" 2>&1
        fi
        if [ $? -ne 0 ]; then
            tail -n 30 "logs/build-$VARIANT.log"
            echo "audio filters: build of $VARIANT FAILED (log: $PWD/logs/build-$VARIANT.log)"
            exit 1
        fi
        # Every variant builds the same app: keep one binary for each
        cp "$APP_DIR/audio-filters" "$BIN"
    fi

    if [ ! -x "$BIN" ]; then
        echo "audio filters: $BIN is missing, run without --no-build"
        exit 1
    fi

    if [ "$SYMBOLS" = 1 ]; then
        if ! nm "$BIN" 2>/dev/null | grep -q "Audio_obj"; then
            echo "audio filters: $BIN has no symbols, build it with --symbols"
            exit 1
        fi
    fi

    RUN=1
    while [ "$RUN" -le "$RUNS" ]; do

        # (the process id keeps the logs of several scripts started together apart)
        LOG="logs/run-$VARIANT-$(date +%Y%m%d-%H%M%S)-$$-$RUN.log"
        echo "==> run $VARIANT ($RUN of $RUNS, $SECONDS_OF_STRESS seconds of stress, log: $PWD/$LOG)"

        # Never without the null audio device
        CLAY_AUDIO_MUTED=1 AUDIO_FILTERS_TEST_SECONDS="$SECONDS_OF_STRESS" AUDIO_FILTERS_TEST_SEED="$SEED" "$BIN" > "$LOG" 2>&1 &
        PID=$!

        # Time limit: the functional checks, the stress and a margin
        LIMIT=$((SECONDS_OF_STRESS + 90))
        STARTED=$(date +%s)
        SAMPLED=0
        TIMED_OUT=0
        while kill -0 "$PID" 2>/dev/null; do
            if [ "$SAMPLED" = 0 ] && grep -q "WATCHDOG" "$LOG" 2>/dev/null; then
                SAMPLED=1
                sample "$PID" 2 -file "${LOG%.log}.sample.txt" > /dev/null 2>&1
            fi
            if [ $(($(date +%s) - STARTED)) -gt "$LIMIT" ]; then
                TIMED_OUT=1
                sample "$PID" 2 -file "${LOG%.log}.sample.txt" > /dev/null 2>&1
                kill -9 "$PID" 2>/dev/null
                break
            fi
            sleep 0.5
        done
        wait "$PID" 2>/dev/null
        STATUS=$?

        grep -E "FAIL|WATCHDOG|stats |failed |RESULT" "$LOG" | grep -v "^\[audio-filters\] PASS" || true

        if grep -q "ThreadSanitizer" "$LOG"; then
            grep -c "WARNING: ThreadSanitizer" "$LOG" | sed 's/^/ThreadSanitizer reports: /'
        fi

        # A crash: the report of the system is kept next to the log (it is
        # written a few seconds after the process is gone)
        if ! grep -q "RESULT" "$LOG"; then
            WAITED=0
            while [ "$WAITED" -lt 20 ]; do
                REPORT=$(grep -l "\"pid\" : $PID," "$HOME/Library/Logs/DiagnosticReports/audio-filters-"*.ips 2>/dev/null | head -n 1)
                if [ -n "$REPORT" ]; then
                    cp "$REPORT" "${LOG%.log}.ips"
                    echo "crash report: $PWD/${LOG%.log}.ips"
                    break
                fi
                sleep 1
                WAITED=$((WAITED + 1))
            done
        fi

        if ! grep -q "Audio / backend: MiniAudio (null device, muted)" "$LOG"; then
            echo "audio filters: $VARIANT FAILED, the null audio device was not in use (log: $PWD/$LOG)"
            FAILED=1
        elif [ "$TIMED_OUT" = 1 ]; then
            echo "audio filters: $VARIANT FAILED, still running after $LIMIT seconds (log: $PWD/$LOG, stacks: $PWD/${LOG%.log}.sample.txt)"
            FAILED=1
        elif grep -q "WARNING: ThreadSanitizer" "$LOG"; then
            echo "audio filters: $VARIANT FAILED, ThreadSanitizer reported a data race (log: $PWD/$LOG)"
            FAILED=1
        elif ! grep -q "RESULT PASS" "$LOG"; then
            echo "audio filters: $VARIANT FAILED, exit status $STATUS (log: $PWD/$LOG)"
            FAILED=1
        else
            echo "audio filters: $VARIANT passed"
        fi

        RUN=$((RUN + 1))
    done

done

if [ "$FAILED" = 1 ]; then
    echo "audio filters: FAILED"
    exit 1
fi

echo "audio filters: OK"

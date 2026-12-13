#!/usr/bin/env bash
#
# Runs the checks of the schema, the fragments and the levels in Unity, in
# play mode: what a C# compile alone does not tell (a cast that fails when
# the code runs, an asset that does not load).
#
# Each test is exported for Unity, then the Unity editor runs its scene in
# play mode without a window (see CeramicBatchMode in the exported project)
# until the app quits. The test passes when it printed its count of checks
# with none failed, and Unity compiled it without error.
#
# Graphics are needed (no -nographics): the levels read the pixels of their
# tilesets. No sound is played.
#
# Usage: tests/unity/check.sh [test...]        (default: schema fragments levels)
#   UNITY=<path of the Unity editor binary>    (default: the newest one of Unity Hub on macOS)
#
set -u
cd "$(dirname "$0")/.."
TESTS=("$@")
[ ${#TESTS[@]} -eq 0 ] && TESTS=(schema fragments levels)

UNITY="${UNITY:-}"
if [ -z "$UNITY" ]; then
    UNITY="$(ls -d /Applications/Unity/Hub/Editor/*/Unity.app/Contents/MacOS/Unity 2>/dev/null | sort | tail -1)"
fi
if [ -z "$UNITY" ] || [ ! -x "$UNITY" ]; then
    echo "unity: SKIPPED (no Unity editor found: set UNITY)"
    exit 0
fi

failed=0
for name in "${TESTS[@]}"; do
    echo "==> $name"
    LOG="$(mktemp -t ceramic-unity-$name)"
    if ! ( cd "$name" && CERAMIC_ALLOW_MULTIPLE_INSTANCES=1 ceramic unity build unity --setup --assets > "$LOG.export" 2>&1 ); then
        echo "$name: FAILED (export, log: $LOG.export)"
        failed=$((failed + 1))
        continue
    fi
    PROJECT="$(ls "$name/project/unity" | head -1)"
    perl -e 'alarm 400; exec { $ARGV[0] } @ARGV' "$UNITY" -batchmode -projectPath "$PWD/$name/project/unity/$PROJECT" \
        -executeMethod CeramicBatchMode.Play -ceramicTimeout 300 -logFile "$LOG" > /dev/null 2>&1
    status=$?
    errors="$(grep -c "error CS" "$LOG")"
    line="$(sed 's/<[^>]*>//g' "$LOG" | grep -E "checks, [0-9]+ failed" | tail -1)"
    echo "$line"
    if [ "$status" -ne 0 ] || [ "$errors" != "0" ] || ! echo "$line" | grep -q "checks, 0 failed"; then
        sed 's/<[^>]*>//g' "$LOG" | grep "^FAILED" | head -20
        echo "$name: FAILED (Unity exit $status, $errors C# errors, log: $LOG)"
        failed=$((failed + 1))
    fi
done

if [ "$failed" -ne 0 ]; then
    echo "unity: $failed FAILED"
    exit 1
fi
echo "unity: OK"

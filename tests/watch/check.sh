#!/usr/bin/env bash
#
# Checks WatchDirectory on clay native for this host (see src/Project.hx):
# changes of a watched folder are told, and on desktop the folder is
# followed with the notifications of the system (ceramic.NativeFileWatch).
#
# Usage: tests/watch/check.sh [extra ceramic options]
#
set -eu
cd "$(dirname "$0")"

case "$(uname -s)" in
    Darwin) NATIVE=mac; BINARY="project/mac/watch.app/Contents/MacOS/watch" ;;
    Linux) NATIVE=linux; BINARY="project/linux/watch" ;;
    MINGW*|MSYS*|CYGWIN*) NATIVE=windows; BINARY="project/windows/watch.exe" ;;
    *) echo "watch: not checked on this system"; exit 0 ;;
esac

mkdir -p out
ceramic clay build "$NATIVE" --setup --assets "$@" > out/build.log 2>&1 || { tail -20 out/build.log; echo "watch: FAILED (build)"; exit 1; }

CLAY_AUDIO_MUTED=1 perl -e 'alarm 60; exec { $ARGV[0] } @ARGV' "$BINARY" > out/run.log 2>&1 || true
sed 's/\x1b\[[0-9;]*m//g' out/run.log | grep "WATCH" | sed 's/.*\(WATCH\)/\1/'
if sed 's/\x1b\[[0-9;]*m//g' out/run.log | grep -q "WATCH OK"; then
    echo "watch: OK"
else
    echo "watch: FAILED (see tests/watch/out/run.log)"
    exit 1
fi

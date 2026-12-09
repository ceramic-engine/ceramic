#!/usr/bin/env bash
#
# Tests of the audio engine of ceramic for Unity (../cs/CeramicAudioEngine.cs)
# outside of Unity. The engine is unsafe C# that needs nothing of Unity: it is
# built and run with .NET, with the audio filter worklets of ceramic compiled
# to Burst C# by Reflaxe/Burst.
#
# - what it mixes: levels of voices, busses and master, pan, pitch, loop,
#   end of a sound, filters on a bus and on master, volume after filters;
# - the hand over between threads: one thread mixes as fast as it can while
#   another one sends commands as fast as it can (sounds, volumes, filters).
#
# In Unity, the same engine is compiled by Burst and heard by
# tests/audio/check.sh.
#
# Usage: plugins/unity/audio/test/check.sh [seconds of stress, 5 by default]
#
set -eu
cd "$(dirname "$0")"

ROOT="$(cd ../../../.. && pwd)"
HAXE="$ROOT/tools/haxe"
OUT="$PWD/out"
PROJECT="$OUT/haxe"
BENCH="$ROOT/tests/audio-filters/burst"

echo "==> worklets to burst c#"
mkdir -p "$PROJECT/ceramic/macros"
python3 "$BENCH/extract.py" "$PROJECT" \
    "$ROOT/plugins/audio/runtime/src/ceramic/LowPassFilter.hx:ceramic:LowPassFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/HighPassFilter.hx:ceramic:HighPassFilterWorklet" \
    "$ROOT/tests/audio/src/UnityTestFilters.hx::ToneFilterWorklet"
for FILE in AudioFilterWorklet.hx AudioFilterBuffer.hx macros/AudioFiltersMacro.hx; do
    cp "$ROOT/plugins/audio/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done
for FILE in Float32Array.hx UInt8Array.hx; do
    cp "$ROOT/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done

"$HAXE" -cp "$PROJECT" -cp . -cp "$ROOT/plugins/unity/audio/src-burst" \
    -cp "$ROOT/git/reflaxe/src" "$ROOT/git/reflaxe/extraParams.hxml" -D reflaxe \
    -cp "$ROOT/git/reflaxe.Burst/std" -cp "$ROOT/git/reflaxe.Burst/std/burst/_std" \
    -cp "$ROOT/git/reflaxe.Burst/src" "$ROOT/git/reflaxe.Burst/extraParams.hxml" \
    -D burst-namespace=CeramicAudio.Worklets -D burst-output="$OUT/cs" Main

echo "==> engine"
# (no build server: one left running would keep the pipe of this script open)
dotnet build EngineTest.csproj -v q --nologo --disable-build-servers -p:UseSharedCompilation=false -o "$OUT/bin" > "$OUT/dotnet-build.log" 2>&1 || {
    cat "$OUT/dotnet-build.log"
    echo "engine: FAILED to build"
    exit 1
}
dotnet "$OUT/bin/EngineTest.dll" "${1:-5}"

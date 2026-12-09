#!/usr/bin/env bash
#
# The audio filter worklets of ceramic compiled to Burst C# by Reflaxe/Burst
# (what the unity build does with the worklets of an app), checked outside
# of Unity: the low pass, the high pass, the compressor, the echo, the
# reverb, the limiter and the distortion of ceramic, and a filter of a test,
# process a sweep over several blocks with their params changed on the way.
#
# The same program runs twice:
# - in the interpreter of Haxe, which is the reference;
# - compiled to Burst C#, built and run with .NET (the generated code is
#   plain unsafe C#).
#
# Every sample of both runs must match.
#
# The same worklets are compiled by Burst and heard in Unity by
# tests/audio/check.sh.
#
# Usage: tests/audio-filters/burst/check.sh
#
set -eu
cd "$(dirname "$0")"

ROOT="$(cd ../../.. && pwd)"
HAXE="$ROOT/tools/haxe"
OUT="$PWD/out"
PROJECT="$OUT/haxe"

echo "==> extract the worklets"
mkdir -p "$PROJECT/ceramic/macros"
python3 extract.py "$PROJECT" \
    "$ROOT/plugins/audio/runtime/src/ceramic/LowPassFilter.hx:ceramic:LowPassFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/HighPassFilter.hx:ceramic:HighPassFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/CompressorFilter.hx:ceramic:CompressorFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/EchoFilter.hx:ceramic:EchoFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/ReverbFilter.hx:ceramic:ReverbFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/LimiterFilter.hx:ceramic:LimiterFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/DistortionFilter.hx:ceramic:DistortionFilterWorklet" \
    "$ROOT/tests/audio/src/UnityTestFilters.hx::ToneFilterWorklet"
for FILE in AudioFilterWorklet.hx AudioFilterBuffer.hx macros/AudioFiltersMacro.hx; do
    cp "$ROOT/plugins/audio/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done
for FILE in Float32Array.hx UInt8Array.hx; do
    cp "$ROOT/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done

LIB="$ROOT/git/reflaxe.Burst/test/lib"

echo "==> interpreter of haxe"
"$HAXE" -cp "$PROJECT" -cp src -cp src-interp -cp "$LIB" -main Run --interp > "$OUT/interp.txt"

echo "==> burst c#"
"$HAXE" -cp "$PROJECT" -cp src -cp "$ROOT/plugins/unity/audio/src-burst" -cp "$LIB" \
    -cp "$ROOT/git/reflaxe/src" "$ROOT/git/reflaxe/extraParams.hxml" -D reflaxe \
    -cp "$ROOT/git/reflaxe.Burst/std" -cp "$ROOT/git/reflaxe.Burst/std/burst/_std" \
    -cp "$ROOT/git/reflaxe.Burst/src" "$ROOT/git/reflaxe.Burst/extraParams.hxml" \
    -D burst-namespace=FiltersBench -D burst-output="$OUT/cs" Main

# (no build server: one left running would keep the pipe of this script open)
dotnet build dotnet/Bench.csproj -v q --nologo --disable-build-servers -p:UseSharedCompilation=false -o "$OUT/bin" > "$OUT/dotnet-build.log" 2>&1 || {
    cat "$OUT/dotnet-build.log"
    echo "burst c#: FAILED to build"
    exit 1
}
dotnet "$OUT/bin/Bench.dll" > "$OUT/burst.txt"

echo "==> compare"
python3 compare.py "$OUT/interp.txt" "$OUT/burst.txt"

echo "audio filters in burst c#: OK"

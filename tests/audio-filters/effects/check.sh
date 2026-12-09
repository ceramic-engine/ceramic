#!/usr/bin/env bash
#
# Measures what three audio filter worklets of ceramic do to a signal, in
# the interpreter of Haxe (no audio device, no backend): the worklets are
# extracted as the build does it (see ../burst/extract.py), fed with test
# signals, and their output is measured.
#
# - Limiter: with look-ahead, a sudden peak never goes past the ceiling,
#   the gain starts going down before the peak and never jumps.
# - Distortion: the harmonics that fold back past half the sample rate
#   (aliasing) are much lower than with the plain curve.
# - Echo: a change of its time while a sound plays makes no jump in the
#   output.
#
# Usage: tests/audio-filters/effects/check.sh
#
set -eu
cd "$(dirname "$0")"

ROOT="$(cd ../../.. && pwd)"
HAXE="$ROOT/tools/haxe"
OUT="$PWD/out"
PROJECT="$OUT/haxe"

mkdir -p "$PROJECT/ceramic/macros"
python3 ../burst/extract.py "$PROJECT" \
    "$ROOT/plugins/audio/runtime/src/ceramic/LimiterFilter.hx:ceramic:LimiterFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/DistortionFilter.hx:ceramic:DistortionFilterWorklet" \
    "$ROOT/plugins/audio/runtime/src/ceramic/EchoFilter.hx:ceramic:EchoFilterWorklet"
for FILE in AudioFilterWorklet.hx AudioFilterBuffer.hx macros/AudioFiltersMacro.hx; do
    cp "$ROOT/plugins/audio/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done
for FILE in Float32Array.hx UInt8Array.hx; do
    cp "$ROOT/runtime/src/ceramic/$FILE" "$PROJECT/ceramic/$FILE"
done

"$HAXE" -cp "$PROJECT" -cp src -cp ../burst/src-interp -main Check --interp

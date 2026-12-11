#!/usr/bin/env bash
#
# Fills `in/` with the `.levels` files the check reads: the ones of
# tests/levels, and every LDtk project given, converted.
#
# Usage: tests/levels-parity/make-in.sh [file.ldtk ...]
#
set -u
cd "$(dirname "$0")"
mkdir -p in
cp ../levels/assets/caves.levels in/caves.levels
cp ../levels/assets/things.levels in/things.levels
mkdir -p in/things
cp ../levels/assets/things/Second.level in/things/Second.level
for file in "$@"; do
    name="$(basename "$file" .ldtk)"
    ( cd ../levels-format && haxe build.hxml --run Convert "$file" "../levels-parity/in/$name.levels" "out/$name-back.ldtk" 2>&1 | tail -1 )
done
ls in

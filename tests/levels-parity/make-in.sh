#!/usr/bin/env bash
#
# Fills `in/` with the `.levels` files the check reads: caves.levels of
# tests/levels, and every LDtk project given, converted. (things.levels of
# tests/levels is not one of them: its entities are of classes of that
# test, which this one does not have.)
#
# Usage: tests/levels-parity/make-in.sh [file.ldtk ...]
#
set -u
cd "$(dirname "$0")"
mkdir -p in
cp ../levels/assets/caves.levels in/caves.levels
for file in "$@"; do
    name="$(basename "$file" .ldtk)"
    ( cd ../levels-format && haxe build.hxml --run Convert "$file" "../levels-parity/in/$name.levels" "out/$name-back.ldtk" 2>&1 | tail -1 )
done
ls in

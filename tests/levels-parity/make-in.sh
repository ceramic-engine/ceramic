#!/usr/bin/env bash
#
# Fills `in/` with the `.levels` files the check reads: caves.levels of
# tests/levels, mixed.levels (a file written before a tileset had several
# images, where tiles and groups of rules name a tileset of their own),
# images.levels (a tileset of two images), shapes.levels (tiles that have
# collision shapes and tags, layers that collide), and every LDtk project given,
# converted. (things.levels of tests/levels is not one of them: its
# entities are of classes of that test, which this one does not have.)
#
# Usage: tests/levels-parity/make-in.sh [file.ldtk ...]
#
set -u
cd "$(dirname "$0")"
mkdir -p in
cp ../levels/assets/caves.levels in/caves.levels
cp ../levels/assets/mixed.levels in/mixed.levels
cp ../levels/assets/images.levels in/images.levels
cp ../levels/assets/shapes.levels in/shapes.levels
for file in "$@"; do
    name="$(basename "$file" .ldtk)"
    ( cd ../levels-format && haxe build.hxml --run Convert "$file" "../levels-parity/in/$name.levels" "out/$name-back.ldtk" 2>&1 | tail -1 )
done
ls in

#!/usr/bin/env bash
#
# Checks the `.levels` format: an LDtk project converted to a `.levels`
# file then exported again is the same project (see compare.py for what is
# left out), and a `.levels` file read back and written again is the same
# text. Then what a file gives when its tiles and its groups of rules name
# a tileset of their own, and when a tileset has several images (see
# src/OwnTilesets.hx). Then what makes one tileset of several, which is
# also how a file of before is written as a file is now (see
# src/MergeTilesets.hx). Then the collision shapes a tileset gives its tiles
# and the layers that collide (see src/Collisions.hx). Then what LDtk gets
# of the display settings of a type of entity, and what comes back of them
# (see src/Looks.hx).
#
# Usage: tests/levels-format/check.sh [file.ldtk ...]
#
# Without argument: caves.ldtk of tests/levels, and the map of zenith when
# it is there (../../../zenith/assets/worldMap.ldtk).
#
set -u
cd "$(dirname "$0")"
mkdir -p out

if [ $# -gt 0 ]; then
    FILES=("$@")
else
    FILES=(../levels/assets/caves.ldtk)
    [ -f ../../../zenith/assets/worldMap.ldtk ] && FILES+=(../../../zenith/assets/worldMap.ldtk)
fi

failed=0

# Numbers are written the same by the interpreter and by node
haxe build.hxml --run Floats out/floats-interp.txt || failed=$((failed + 1))
if command -v node > /dev/null; then
    haxe -cp src -cp ../../plugins/levels/lib/src -lib hxnodejs -main Floats --js out/floats.js && node out/floats.js out/floats-node.txt || failed=$((failed + 1))
    cmp out/floats-interp.txt out/floats-node.txt || { echo "levels-format: floats: the interpreter and node do not write the same"; failed=$((failed + 1)); }
fi

result="$(haxe build.hxml --run OwnTilesets ../levels/assets/mixed.levels ../levels/assets/caves.levels ../levels/assets/images.levels 2>&1)"
echo "$result" | tail -3
case "$result" in
    *"checks, 0 failed"*) ;;
    *) failed=$((failed + 1)) ;;
esac

result="$(haxe build.hxml --run MergeTilesets ../levels/assets/mixed.levels 2>&1)"
echo "$result" | tail -3
case "$result" in
    *"checks, 0 failed"*) ;;
    *) failed=$((failed + 1)) ;;
esac

result="$(haxe build.hxml --run Collisions 2>&1)"
echo "$result" | tail -3
case "$result" in
    *"checks, 0 failed"*) ;;
    *) failed=$((failed + 1)) ;;
esac

result="$(haxe build.hxml --run Looks 2>&1)"
echo "$result" | tail -3
case "$result" in
    *"checks, 0 failed"*) ;;
    *) failed=$((failed + 1)) ;;
esac

for file in "${FILES[@]}"; do
    name="$(basename "$file" .ldtk)"
    result="$(haxe build.hxml --run Convert "$file" "out/$name.levels" "out/$name-back.ldtk" 2>&1 | tail -1)"
    case "$result" in
        levels-format:*) ;;
        *) echo "levels-format: $name: FAILED to convert: ${result:0:300}"; failed=$((failed + 1)); continue ;;
    esac
    if ! python3 compare.py "$file" "out/$name-back.ldtk" > "out/$name.log" 2>&1; then
        head -8 "out/$name.log"
        failed=$((failed + 1))
    fi
    tail -1 "out/$name.log"
done

if [ "$failed" -gt 0 ]; then
    echo "levels-format: $failed FAILED"
    exit 1
fi
echo "levels-format: OK"

#!/usr/bin/env bash
#
# Checks of the shared schema (see src/Project.hx): the classes generated from
# assets/game.schema by the build, the registry filled at startup, a collection
# read from assets/items.collection, and the errors reported by the generator.
#
# - headless node: run, every check must pass;
# - clay web: built only.
#
# Usage: tests/schema/check.sh [extra ceramic options, e.g. --allow-multiple]
#
set -eu
cd "$(dirname "$0")"

echo "==> headless node"
LOG="$(mktemp -t ceramic-schema)"
ceramic headless run node --setup --assets "$@" > "$LOG" 2>&1 || true
grep -E "schema:|FAILED" "$LOG" || true
if ! grep -q "checks, 0 failed" "$LOG"; then
    echo "headless node: FAILED (log: $LOG)"
    exit 1
fi

# A `@schema` in a comment, a string or a regular expression is not a mark:
# src/Project.hx and src/game/NotMarked.hx only have those, src/game/Tricky.hx
# has a real one after literals that are hard to read
echo "==> modules marked @schema"
MODULES="$(grep '@:schemaModules' gen/schema/SchemaTypes.hx)"
EXPECTED='@:schemaModules("Hover", "game.Glow", "game.Lamp", "game.Tricky")'
if [ "$MODULES" != "$EXPECTED" ]; then
    echo "modules: FAILED"
    echo "  expected: $EXPECTED"
    echo "  found:    $MODULES"
    exit 1
fi

echo "==> clay web"
ceramic clay build web --setup --assets "$@"

echo "schema: OK"

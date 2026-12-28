package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks what the look of a type of entity gives when a file is exported
 * to LDtk:
 *
 *     Looks
 *
 * A type says how its entities are filled with the `background` of its
 * `editor`, next to `shape` and `border`. A type written before says it
 * with the `background` of its icon. LDtk has one number for it, how much
 * the entity is filled: none, the little it fills by default, or all.
 */
class Looks {

    static var checks = 0;

    static var failures = 0;

    static function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            Sys.println('levels-format: looks: FAILED $name');
        }

    }

    static final TEXT = '{
  "levels": 2,
  "id": "1a9e0000-0000-11ee-0000-000000000002",
  "tilesets": [],
  "schema": { "enums": {}, "types": {
    "FullNow": { "editor": { "width": 16, "height": 16, "icon": { "parts": [{ "name": "user" }] }, "background": "fill" }, "fields": {} },
    "EmptyNow": { "editor": { "width": 16, "height": 16, "icon": { "parts": [{ "name": "user" }] }, "border": "thin", "background": "none" }, "fields": {} },
    "VeiledNow": { "editor": { "width": 16, "height": 16, "icon": { "background": "fill", "parts": [{ "name": "user" }] }, "shape": "circle" }, "fields": {} },
    "DarkNow": { "editor": { "width": 16, "height": 16, "icon": { "parts": [{ "name": "user" }] }, "background": "dark" }, "fields": {} },
    "FullBefore": { "editor": { "width": 16, "height": 16, "icon": { "background": "fill", "parts": [{ "name": "user" }] } }, "fields": {} },
    "EmptyBefore": { "editor": { "width": 16, "height": 16, "icon": { "background": "none", "parts": [{ "name": "user" }] } }, "fields": {} },
    "VeiledBefore": { "editor": { "width": 16, "height": 16, "icon": { "parts": [{ "name": "user" }] } }, "fields": {} }
  } },
  "layers": [ { "id": "things", "name": "Things", "type": "Entities", "gridSize": 16 } ],
  "worlds": [ { "id": "1a9e0000-0000-11ee-0000-000000000003", "name": "World", "levels": [
    { "id": "1a9e0000-0000-11ee-0000-000000000004", "name": "One", "x": 0, "y": 0, "width": 64, "height": 64, "layers": [] }
  ] } ]
}';

    static function main() {

        final doc:LevelsJsonObject = LevelsJson.parse(TEXT);
        final ldtk = LevelsFormat.toLdtk(doc);
        final defs:LevelsJsonObject = ldtk.get('defs');
        final fills = new Map<String, Null<Float>>();
        for (item in LevelsFormat.items(defs.get('entities'))) {
            fills.set(item.get('identifier'), item.exists('fillOpacity') ? (item.get('fillOpacity') : Float) : null);
        }
        check('a type that says fill is full', fills.get('FullNow') == 1);
        check('a type that says none is empty', fills.get('EmptyNow') == 0);
        check('a type that says its shape and no background is veiled, whatever its icon says', fills.get('VeiledNow') != 0 && fills.get('VeiledNow') != 1);
        check('a dark background is neither empty nor full', fills.get('DarkNow') != 0 && fills.get('DarkNow') != 1);
        check('an icon of before that says fill is full', fills.get('FullBefore') == 1);
        check('an icon of before that says none is empty', fills.get('EmptyBefore') == 0);
        check('an icon of before that says nothing is veiled', fills.get('VeiledBefore') != 0 && fills.get('VeiledBefore') != 1);
        Sys.println('levels-format: looks: $checks checks, $failures failed');
        if (failures > 0) Sys.exit(1);

    }

}

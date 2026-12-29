package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks what the display settings of a type of entity give when a file
 * is exported to LDtk, and what LDtk says of an entity gives when its
 * project is read:
 *
 *     Looks
 *
 * A type says on its `editor` how much its entities are filled
 * (`backgroundOpacity`), the line around them (`border`) and how much it
 * shows (`borderOpacity`), how much their image shows (`imageOpacity`) and
 * whether their name is shown (`showName`). LDtk has a number for each of
 * the three and the same switch: nothing of them is lost either way.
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

    static function type(editor:String):String {
        return '{ "editor": { "width": 16, "height": 16, ' + editor + ' }, "fields": {} }';
    }

    static final ICON = '"icon": { "parts": [{ "name": "user" }] }';

    static final TILE = '"tile": { "tileset": "1a9e0000-0000-11ee-0000-000000000009", "x": 0, "y": 0, "w": 16, "h": 16 }';

    static final ZONE = '"resizable": { "x": true, "y": true }';

    static function iconOf(background:String):String {
        return '"icon": { "background": "' + background + '", "parts": [{ "name": "user" }] }';
    }

    /** Each type, then what LDtk gets of it: how much it is filled, how much its line and its image show, its name shown or not. */
    static final TYPES:Array<Array<Dynamic>> = [
        ['Quiet', ICON, 0.22, 0, 1, false],
        ['QuietImage', TILE, 0.22, 1, 1, false],
        ['QuietZone', ICON + ', ' + ZONE, 0, 1, 1, false],
        ['Sized', ICON + ', "resizable": { "minWidth": 16 }', 0.22, 0, 1, false],
        ['Opacity', ICON + ', "backgroundOpacity": 0.45', 0.45, 0, 1, false],
        ['Empty', ICON + ', "backgroundOpacity": 0', 0, 0, 1, false],
        ['Dark', ICON + ', "background": "dark"', 1, 0, 1, false],
        ['DarkHalf', ICON + ', "background": "dark", "backgroundOpacity": 0.6', 0.6, 0, 1, false],
        ['Lined', ICON + ', "border": "dashed"', 0.22, 1, 1, false],
        ['LinedHalf', ICON + ', "border": "double", "borderOpacity": 0.4', 0.22, 0.4, 1, false],
        ['ZoneFull', ICON + ', "backgroundOpacity": 1, ' + ZONE, 1, 1, 1, false],
        ['ZoneBare', ICON + ', "border": "none", ' + ZONE, 0, 0, 1, false],
        ['ZoneFaint', ICON + ', "borderOpacity": 0.4, "backgroundOpacity": 0.3, "showName": true, ' + ZONE, 0.3, 0.4, 1, true],
        ['ImageFaint', TILE + ', "imageOpacity": 0.6', 0.22, 1, 0.6, false],
        ['ImageBare', TILE + ', "border": "none", "showName": true', 0.22, 0, 1, true],
        // Written before the opacities: a background by its name
        ['NoneBefore', ICON + ', "border": "thin", "background": "none"', 0, 1, 1, false],
        ['VeilBefore', ICON + ', "shape": "circle", "background": "veil"', 0.22, 0, 1, false],
        ['FillBefore', ICON + ', "background": "fill"', 1, 0, 1, false],
        ['ShapeOnly', iconOf('fill') + ', "shape": "circle"', 0.22, 0, 1, false],
        ['ZoneVeilBefore', ICON + ', "background": "veil", ' + ZONE, 0.22, 1, 1, false],
        ['ZoneFillBefore', ICON + ', "background": "fill", ' + ZONE, 1, 1, 1, false],
        // Written before that: the background of the icon said the whole look
        ['IconNone', iconOf('none'), 0, 0, 1, false],
        ['IconVeil', iconOf('veil'), 0.22, 0, 1, false],
        ['IconFill', iconOf('fill'), 1, 0, 1, false],
        ['IconRound', iconOf('round'), 1, 0, 1, false],
        ['IconRing', iconOf('ring'), 1, 1, 1, false],
        ['IconDark', iconOf('dark'), 1, 1, 1, false],
        ['IconDarkRound', iconOf('dark-round'), 1, 1, 1, false],
        ['IconDarkThick', iconOf('dark-thick'), 1, 1, 1, false],
        ['IconDashed', iconOf('dashed'), 0, 1, 1, false],
        // (not for a type that can be resized or has an image: these never showed the background of their icon)
        ['IconFillZone', iconOf('fill') + ', ' + ZONE, 0, 1, 1, false],
        ['IconDarkImage', TILE + ', ' + iconOf('dark'), 0.22, 1, 1, false]
    ];

    static function text():String {
        return '{
  "levels": 2,
  "id": "1a9e0000-0000-11ee-0000-000000000002",
  "tilesets": [ { "id": "1a9e0000-0000-11ee-0000-000000000009", "name": "Tiles", "tileSize": 16, "images": [ { "image": "tiles.png", "pxWid": 64, "pxHei": 64 } ] } ],
  "schema": { "enums": {}, "types": {
    ' + [for (row in TYPES) '"' + row[0] + '": ' + type(row[1])].join(',\n    ') + ',
    "Listed": ' + type(ICON + ', "uiTile": { "tileset": "1a9e0000-0000-11ee-0000-000000000009", "x": 16, "y": 32, "w": 16, "h": 16 }, "allowOutOfBounds": true') + '
  } },
  "layers": [ { "id": "things", "name": "Things", "type": "Entities", "gridSize": 16 } ],
  "worlds": [ { "id": "1a9e0000-0000-11ee-0000-000000000003", "name": "World", "levels": [
    { "id": "1a9e0000-0000-11ee-0000-000000000004", "name": "One", "x": 0, "y": 0, "width": 64, "height": 64, "layers": [] }
  ] } ]
}';
    }

    static function entitiesOf(ldtk:LevelsJsonObject):Map<String, LevelsJsonObject> {
        final defs:LevelsJsonObject = ldtk.get('defs');
        return [for (item in LevelsFormat.items(defs.get('entities'))) (item.get('identifier') : String) => item];
    }

    static function editorsOf(doc:LevelsJsonObject):Map<String, LevelsJsonObject> {
        final types:LevelsJsonObject = (doc.get('schema') : LevelsJsonObject).get('types');
        return [for (name in types.keys) name => ((types.get(name) : LevelsJsonObject).get('editor') : LevelsJsonObject)];
    }

    static function main() {

        final doc:LevelsJsonObject = LevelsJson.parse(text());
        final ldtk = LevelsFormat.toLdtk(doc);
        final entities = entitiesOf(ldtk);
        for (row in TYPES) {
            final name:String = row[0];
            final item = entities.get(name);
            check('$name is filled by ${row[2]}', (item.get('fillOpacity') : Float) == (row[2] : Float));
            check('$name has a line of ${row[3]}', (item.get('lineOpacity') : Float) == (row[3] : Float));
            check('$name has an image of ${row[4]}', (item.get('tileOpacity') : Float) == (row[4] : Float));
            check('$name shows its name: ${row[5]}', (item.get('showName') : Bool) == (row[5] : Bool));
        }
        final listed = entities.get('Listed');
        final rect:LevelsJsonObject = listed.get('uiTileRect');
        check('the tile of the lists of LDtk is exported', rect != null && rect.get('x') == 16 && rect.get('y') == 32 && rect.get('w') == 16 && (rect.get('tilesetUid') is Int));
        check('an entity allowed out of its level is exported so', listed.get('allowOutOfBounds') == true);
        check('a type that says neither has neither', entities.get('Quiet').get('uiTileRect') == null && entities.get('Quiet').get('allowOutOfBounds') == false);

        // Read back from LDtk then exported again: LDtk gets the same numbers, and a file says only what is not by default
        final back:LevelsJsonObject = LevelsFormat.fromLdtk(ldtk);
        final editors = editorsOf(back);
        final again = entitiesOf(LevelsFormat.toLdtk(back));
        for (row in TYPES) {
            final name:String = row[0];
            final item = again.get(name);
            check('$name read back and exported again is the same',
                (item.get('fillOpacity') : Float) == (row[2] : Float) && (item.get('lineOpacity') : Float) == (row[3] : Float)
                && (item.get('tileOpacity') : Float) == (row[4] : Float) && (item.get('showName') : Bool) == (row[5] : Bool));
            check('$name read back has no background on its icon', !(editors.get(name).get('icon') is LevelsJsonObject) || !(editors.get(name).get('icon') : LevelsJsonObject).exists('background'));
        }
        for (name in ['Quiet', 'QuietImage', 'QuietZone']) {
            final editor = editors.get(name);
            var said = [for (key in ['border', 'borderOpacity', 'background', 'backgroundOpacity', 'imageOpacity', 'showName', 'uiTile', 'allowOutOfBounds']) if (editor.exists(key)) key];
            check('$name read back says nothing of its look (${said.join(' ')})', said.length == 0);
        }
        check('read back, a line LDtk draws is a thin border', editors.get('Lined').get('border') == 'thin' && !editors.get('Lined').exists('borderOpacity'));
        check('read back, a line that shows less says how much', editors.get('LinedHalf').get('border') == 'thin' && editors.get('LinedHalf').get('borderOpacity') == 0.4);
        check('read back, a zone has its line without saying it', !editors.get('ZoneFull').exists('border') && editors.get('ZoneFull').get('backgroundOpacity') == 1);
        check('read back, a zone without a line says none', editors.get('ZoneBare').get('border') == 'none');
        check('read back, an image without a line says none', editors.get('ImageBare').get('border') == 'none' && editors.get('ImageBare').get('showName') == true);
        check('read back, the opacity of an image is said', editors.get('ImageFaint').get('imageOpacity') == 0.6);
        check('read back, a dark background is a background of the color, as full', !editors.get('DarkHalf').exists('background') && editors.get('DarkHalf').get('backgroundOpacity') == 0.6);
        final tile:LevelsJsonObject = editors.get('Listed').get('uiTile');
        check('read back, the tile of the lists of LDtk is kept', tile != null && tile.get('x') == 16 && tile.get('y') == 32 && tile.get('tileset') == LevelsFormat.items(back.get('tilesets'))[0].get('id'));
        check('read back, an entity allowed out of its level is kept', editors.get('Listed').get('allowOutOfBounds') == true);
        check('read back, only the types that say it are allowed out', !editors.get('Quiet').exists('allowOutOfBounds'));

        // What LDtk gives by default to a new entity: filled by 0.08, no line, its name shown
        final plain:LevelsJsonObject = LevelsJson.parse(LevelsJson.print(ldtk));
        for (item in LevelsFormat.items((plain.get('defs') : LevelsJsonObject).get('entities'))) {
            if (item.get('identifier') != 'Quiet' && item.get('identifier') != 'QuietZone') continue;
            item.set('fillOpacity', 0.08);
            item.set('lineOpacity', 0);
            item.set('showName', true);
        }
        final fromPlain = editorsOf(LevelsFormat.fromLdtk(plain));
        check('an entity of LDtk left by default keeps its 0.08 and its name',
            fromPlain.get('Quiet').get('backgroundOpacity') == 0.08 && fromPlain.get('Quiet').get('showName') == true && !fromPlain.get('Quiet').exists('border'));
        check('a zone of LDtk left by default says it has no line',
            fromPlain.get('QuietZone').get('backgroundOpacity') == 0.08 && fromPlain.get('QuietZone').get('border') == 'none');

        Sys.println('levels-format: looks: $checks checks, $failures failed');
        if (failures > 0) Sys.exit(1);

    }

}

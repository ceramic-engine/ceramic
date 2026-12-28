package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks the collision shapes of a file:
 *
 *     Collisions
 *
 * The `collisions` of a tileset (a key for each shape, with its tiles) and
 * the `collides` of a layer: how a shape is given to a tile and written,
 * what becomes of the shapes when tiles get other numbers, when tilesets
 * are made one, and when a tileset of several images is exported to LDtk,
 * and that an import reads the two keys back. A shape is a name or a
 * rectangle in 64ths of a tile, `Rect(left,top,width,height)`: how one is
 * read, refused, written by a name when it is a named shape, and kept
 * through all of the above.
 */
class Collisions {

    static var checks = 0;

    static var failures = 0;

    static function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            Sys.println('levels-format: collisions: FAILED $name');
        }

    }

    /** A value written on one line. */
    static function flat(value:Dynamic):String {

        return ~/\s+/g.replace(LevelsJson.print(value, ''), '');

    }

    static final TEXT = '{
  "levels": 2,
  "id": "1a9e0000-0000-11ee-0000-000000000001",
  "tilesets": [
    { "id": "a", "name": "a", "tileSize": 16,
      "images": [ { "image": "a1.png", "firstId": 0, "pxWid": 64, "pxHei": 32 }, { "image": "a2.png", "firstId": 10000, "pxWid": 32, "pxHei": 32 } ],
      "collisions": { "Full": [1, 10002], "TopHalf": [14, 15, 10000], "Free": [3] },
      "tagsEnum": "Kind", "tags": [ { "enumValueId": "Low", "tileIds": [1, 10002] } ] },
    { "id": "b", "name": "b", "tileSize": 16,
      "images": [ { "image": "b1.png", "firstId": 0, "pxWid": 48, "pxHei": 32 } ],
      "collisions": { "LeftThin": [2], "Full": [4] } }
  ],
  "schema": { "enums": { "Kind": { "values": ["Low", "High"] } }, "types": {} },
  "layers": [
    { "id": "over", "name": "Over", "type": "Tiles", "gridSize": 16, "collides": true, "tileset": "b" },
    { "id": "decor", "name": "Decor", "type": "Tiles", "gridSize": 16, "collides": true, "tileset": "a" },
    { "id": "grid", "name": "Grid", "type": "IntGrid", "gridSize": 16, "collides": true,
      "intGridValues": [ { "value": 1, "name": "Full", "color": "#FF0000", "groupUid": 0 }, { "value": 3, "name": "TopHalf", "color": "#00FF00", "groupUid": 0 } ] },
    { "id": "plain", "name": "Plain", "type": "Tiles", "gridSize": 16, "tileset": "a" }
  ],
  "worlds": [
    { "id": "1a9e0000-0000-11ee-0000-000000000002", "name": "World", "layout": "Free", "levels": [
      { "id": "1a9e0000-0000-11ee-0000-0000000000a0", "name": "A", "x": 0, "y": 0, "width": 64, "height": 32, "layers": [
        { "layer": "over", "id": "1a9e0000-0000-11ee-0000-0000000000a1", "seed": 1, "tiles": [ { "x": 1, "y": 0, "t": 2 } ] },
        { "layer": "decor", "id": "1a9e0000-0000-11ee-0000-0000000000a2", "seed": 1,
          "tiles": [ { "x": 0, "y": 0, "t": 1 }, { "x": 1, "y": 0, "t": 14 }, { "x": 2, "y": 0, "t": 10000 }, { "x": 3, "y": 0, "t": 10002 } ] },
        { "layer": "grid", "id": "1a9e0000-0000-11ee-0000-0000000000a3", "seed": 1, "cells": [ [1,0,3,0], [0,0,0,2] ] },
        { "layer": "plain", "id": "1a9e0000-0000-11ee-0000-0000000000a4", "seed": 1, "tiles": [] }
      ] }
    ] }
  ]
}';

    static function fresh():LevelsJsonObject {

        return LevelsJson.parse(TEXT);

    }

    static function tileset(doc:LevelsJsonObject, id:String):LevelsJsonObject {

        for (item in LevelsFormat.items(doc.get('tilesets'))) if (item.get('id') == id) return item;
        return null;

    }

    static function layerDef(doc:LevelsJsonObject, name:String):LevelsJsonObject {

        for (item in LevelsFormat.items(doc.get('layers'))) if (item.get('name') == name) return item;
        return null;

    }

    static function main() {

        names();
        shapesOfTiles();
        written();
        renumbered();
        merged();
        exported();
        rects();
        Sys.println('levels-format: collisions: $checks checks, $failures failed');

    }

    static function names():Void {

        final all = LevelsFormat.COLLISIONS;
        check('names: 26 shapes (${all.length})', all.length == 26);
        check('names: none, full and free first', all[0] == 'None' && all[1] == 'Full' && all[2] == 'Free' && all[3] == 'TopHalf' && all[25] == 'RightWide');
        var twice = false;
        for (i in 0...all.length) if (all.indexOf(all[i]) != i) twice = true;
        check('names: each one once', !twice);

    }

    /** The same file with rectangles: one that has no name, one written with spaces, one that is a named shape, one out of the tile. */
    static function freshWithRects():LevelsJsonObject {

        final text = StringTools.replace(StringTools.replace(TEXT,
            '"collisions": { "Full": [1, 10002], "TopHalf": [14, 15, 10000], "Free": [3] }',
            '"collisions": { "Rect(8,24,48,32)": [5, 10001], "Full": [1, 10002], "Rect(0, 0, 64, 32)": [14, 15, 10000], "Free": [3], "Rect(4, 4, 8,8)": [6], "Rect(60,0,8,8)": [7] }'),
            '"collisions": { "LeftThin": [2], "Full": [4] }',
            '"collisions": { "LeftThin": [2], "Full": [4], "Rect(8,24,48,32)": [0], "Rect(2,60,9,3)": [1] }');
        return LevelsJson.parse(text);

    }

    static function rects():Void {

        // What a key is
        check('rects: the rectangle of a name', LevelsFormat.collisionRect('TopHalf').join(',') == '0,0,64,32' && LevelsFormat.collisionRect('Full').join(',') == '0,0,64,64'
            && LevelsFormat.collisionRect('RightThin').join(',') == '48,0,16,64' && LevelsFormat.collisionRect('Center').join(',') == '16,16,32,32');
        check('rects: none for None, Free and what is not a shape', LevelsFormat.collisionRect('None') == null && LevelsFormat.collisionRect('Free') == null
            && LevelsFormat.collisionRect('Nope') == null && LevelsFormat.collisionRect(null) == null);
        check('rects: read', LevelsFormat.collisionRect('Rect(8,24,48,32)').join(',') == '8,24,48,32' && LevelsFormat.collisionRect('Rect( 8, 24 ,48, 32 )').join(',') == '8,24,48,32'
            && LevelsFormat.collisionRect('Rect(63,63,1,1)').join(',') == '63,63,1,1' && LevelsFormat.collisionRect('Rect(0,0,64,64)').join(',') == '0,0,64,64');
        var read = '';
        for (text in ['Rect(0,0,65,64)', 'Rect(1,0,64,64)', 'Rect(0,60,10,5)', 'Rect(64,0,1,1)', 'Rect(0,0,0,10)', 'Rect(0,0,10,0)', 'Rect(-1,0,10,10)',
            'Rect(0,0,10)', 'Rect(0,0,10,10,10)', 'Rect(0,0,1.5,10)', 'Rect(a,0,10,10)', 'Rect(0,0,10,10', 'rect(0,0,10,10)', 'Rect(0,0,10,10) ', 'Rect(,,,)', 'Rect()',
            'Rect(0,0,100,10)', 'Rect(60,0,8,8)']) {
            if (LevelsFormat.collisionRect(text) != null || LevelsFormat.isCollision(text) || LevelsFormat.normalizedCollision(text) != null) read += text + ' ';
        }
        check('rects: refused when out of the tile, without a width or a height, or badly written ($read)', read == '');
        check('rects: written', LevelsFormat.collisionOfRect(8, 24, 48, 32) == 'Rect(8,24,48,32)' && LevelsFormat.collisionOfRect(63, 63, 1, 1) == 'Rect(63,63,1,1)');
        check('rects: written by a name when it is a named shape', LevelsFormat.collisionOfRect(0, 0, 64, 32) == 'TopHalf' && LevelsFormat.collisionOfRect(0, 0, 64, 64) == 'Full'
            && LevelsFormat.collisionOfRect(16, 0, 48, 64) == 'RightWide' && LevelsFormat.collisionOfRect(0, 48, 64, 16) == 'BottomThin');
        check('rects: not written when out of the tile', LevelsFormat.collisionOfRect(60, 0, 8, 8) == null && LevelsFormat.collisionOfRect(0, 0, 0, 8) == null
            && LevelsFormat.collisionOfRect(-1, 0, 8, 8) == null && LevelsFormat.collisionOfRect(0, 0, 8, 65) == null);
        check('rects: normalized', LevelsFormat.normalizedCollision('Rect(0, 0, 64, 32)') == 'TopHalf' && LevelsFormat.normalizedCollision('Rect( 4,4, 8 ,8)') == 'Rect(4,4,8,8)'
            && LevelsFormat.normalizedCollision('TopHalf') == 'TopHalf' && LevelsFormat.normalizedCollision('Free') == 'Free' && LevelsFormat.normalizedCollision('None') == 'None');
        check('rects: what is a shape', LevelsFormat.isCollision('TopHalf') && LevelsFormat.isCollision('Free') && LevelsFormat.isCollision('Rect(8,24,48,32)')
            && !LevelsFormat.isCollision('Nope') && !LevelsFormat.isCollision(null));

        // Read from a tileset: normalized, and what is not a shape as it is
        final doc = freshWithRects();
        final a = tileset(doc, 'a');
        check('rects: read by tile', LevelsFormat.collisionOfTile(a, 5) == 'Rect(8,24,48,32)' && LevelsFormat.collisionOfTile(a, 14) == 'TopHalf'
            && LevelsFormat.collisionOfTile(a, 6) == 'Rect(4,4,8,8)' && LevelsFormat.collisionOfTile(a, 7) == 'Rect(60,0,8,8)' && LevelsFormat.collisionOfTile(a, 1) == 'Full');
        final byTile = LevelsFormat.collisionsByTile(a);
        check('rects: all of them', [for (_ in byTile) 1].length == 10 && byTile.get(10001) == 'Rect(8,24,48,32)' && byTile.get(10000) == 'TopHalf' && byTile.get(6) == 'Rect(4,4,8,8)');

        // Given to a tile and written: the names first, then the rectangles by their numbers, then what is not a shape
        LevelsFormat.setCollisionOfTile(a, 2, 'Rect(8, 24, 48, 32)');
        LevelsFormat.setCollisionOfTile(a, 9, 'Rect(0,32,64,32)');
        LevelsFormat.setCollisionOfTile(a, 8, LevelsFormat.collisionOfRect(8, 3, 10, 10));
        check('rects: written in order (${flat(a.get('collisions'))})', flat(a.get('collisions'))
            == '{"Full":[1,10002],"Free":[3],"TopHalf":[14,15,10000],"BottomHalf":[9],"Rect(4,4,8,8)":[6],"Rect(8,3,10,10)":[8],"Rect(8,24,48,32)":[2,5,10001],"Rect(60,0,8,8)":[7]}');
        LevelsFormat.setCollisionOfTile(a, 2, null);
        LevelsFormat.setCollisionOfTile(a, 5, 'None');
        LevelsFormat.setCollisionOfTile(a, 10001, 'Center');
        check('rects: taken away, and replaced by a name (${flat(a.get('collisions'))})', LevelsFormat.collisionOfTile(a, 2) == null && flat(a.get('collisions'))
            == '{"Full":[1,10002],"Free":[3],"TopHalf":[14,15,10000],"BottomHalf":[9],"Center":[10001],"Rect(4,4,8,8)":[6],"Rect(8,3,10,10)":[8],"Rect(60,0,8,8)":[7]}');

        // Written in a file and read back
        final written = freshWithRects();
        final first = tileset(written, 'a');
        LevelsFormat.withCollisions(first, LevelsFormat.collisionsByTile(first));
        final text = LevelsJson.print(LevelsFormat.layout(written));
        check('rects: a key for each rectangle, its tiles on one line', text.indexOf('"Rect(8,24,48,32)": [5,10001]') != -1 && text.indexOf('"TopHalf": [14,15,10000]') != -1
            && text.indexOf('Rect(0, 0, 64, 32)') == -1 && text.indexOf('"Rect(4,4,8,8)": [6]') != -1);
        final again:LevelsJsonObject = LevelsJson.parse(text);
        check('rects: read back the same', LevelsJson.print(LevelsFormat.layout(again)) == text);
        // A file that is only read and written keeps its keys as they are
        final kept = LevelsJson.print(LevelsFormat.layout(freshWithRects()));
        check('rects: a file that is not changed keeps its keys', kept.indexOf('"Rect(0, 0, 64, 32)": [14,15,10000]') != -1 && kept.indexOf('"Rect(4, 4, 8,8)": [6]') != -1);

        // A file that has only named shapes is written as before a shape was a rectangle
        final plain = fresh();
        final before = LevelsJson.print(LevelsFormat.layout(plain));
        check('rects: the version of the file does not change', LevelsFormat.VERSION == 2 && before.indexOf('"levels": 2') != -1);
        check('rects: a file of named shapes, as it was written before', before.indexOf('"collisions": {\n        "Full": [1,10002],\n        "TopHalf": [14,15,10000],\n        "Free": [3]\n      }') != -1
            && before.indexOf('"collisions": {\n        "LeftThin": [2],\n        "Full": [4]\n      }') != -1);
        final b = tileset(plain, 'b');
        LevelsFormat.setCollisionOfTile(b, 0, 'TopHalf');
        LevelsFormat.setCollisionOfTile(b, 0, null);
        final plainA = tileset(plain, 'a');
        LevelsFormat.withCollisions(plainA, LevelsFormat.collisionsByTile(plainA));
        final after = LevelsJson.print(LevelsFormat.layout(plain));
        check('rects: and once its shapes are written again, only their order', after.indexOf('"collisions": {\n        "Full": [1,10002],\n        "Free": [3],\n        "TopHalf": [14,15,10000]\n      }') != -1
            && after.indexOf('"collisions": {\n        "Full": [4],\n        "LeftThin": [2]\n      }') != -1 && after.indexOf('Rect') == -1);

        // Renumbered: the second image starts at 20000, the tile 15 goes
        final renumbered = freshWithRects();
        final to = (tile:Int) -> tile >= 10000 ? tile + 10000 : (tile == 15 ? -1 : tile);
        final result = LevelsFormat.renumberTiles(renumbered, 'a', to);
        check('rects: the rectangles follow their tiles (${flat(tileset(renumbered, 'a').get('collisions'))})', result.entries == 5 && flat(tileset(renumbered, 'a').get('collisions'))
            == '{"Full":[1,20002],"Free":[3],"TopHalf":[14,20000],"Rect(4,4,8,8)":[6],"Rect(8,24,48,32)":[5,20001],"Rect(60,0,8,8)":[7]}');
        check('rects: the other tileset is left alone', flat(tileset(renumbered, 'b').get('collisions')) == '{"LeftThin":[2],"Full":[4],"Rect(8,24,48,32)":[0],"Rect(2,60,9,3)":[1]}');

        // Merged: the same rectangle of both tilesets is one key
        final merged = freshWithRects();
        LevelsFormat.mergeTilesets(merged, ['a', 'b'], null, null, []);
        check('rects: the rectangles of both tilesets (${flat(tileset(merged, 'a').get('collisions'))})', flat(tileset(merged, 'a').get('collisions'))
            == '{"Full":[1,10002,20004],"Free":[3],"TopHalf":[14,15,10000],"LeftThin":[20002],"Rect(2,60,9,3)":[20001],"Rect(4,4,8,8)":[6],"Rect(8,24,48,32)":[5,10001,20000],"Rect(60,0,8,8)":[7]}');

        // Exported to LDtk and read back
        final exported = freshWithRects();
        final sets = LevelsFormat.items(LevelsFormat.withOneImagePerTileset(exported, []).get('tilesets'));
        check('rects: the rectangles of each image (${flat(sets[0].get('collisions'))} ${flat(sets[1].get('collisions'))})',
            flat(sets[0].get('collisions')) == '{"Full":[1],"Free":[3],"TopHalf":[14,15],"Rect(4,4,8,8)":[6],"Rect(8,24,48,32)":[5],"Rect(60,0,8,8)":[7]}'
            && flat(sets[1].get('collisions')) == '{"Full":[2],"TopHalf":[0],"Rect(8,24,48,32)":[1]}');
        final ldtk = LevelsFormat.toLdtk(exported);
        final defs:LevelsJsonObject = ldtk.get('defs');
        final ldtkSets = LevelsFormat.items(defs.get('tilesets'));
        check('rects: in the tilesets of LDtk (${flat(ldtkSets[2].get('collisions'))})', flat(ldtkSets[1].get('collisions')) == '{"Full":[2],"TopHalf":[0],"Rect(8,24,48,32)":[1]}'
            && flat(ldtkSets[2].get('collisions')) == '{"Full":[4],"LeftThin":[2],"Rect(2,60,9,3)":[1],"Rect(8,24,48,32)":[0]}');
        final back = LevelsFormat.fromLdtk(ldtk);
        var shapes = '';
        for (set in LevelsFormat.items(back.get('tilesets'))) shapes += flat(set.get('collisions')) + ' ';
        check('rects: read back from LDtk ($shapes)', shapes == '{"Full":[1],"Free":[3],"TopHalf":[14,15],"Rect(4,4,8,8)":[6],"Rect(8,24,48,32)":[5],"Rect(60,0,8,8)":[7]} '
            + '{"Full":[2],"TopHalf":[0],"Rect(8,24,48,32)":[1]} {"Full":[4],"LeftThin":[2],"Rect(2,60,9,3)":[1],"Rect(8,24,48,32)":[0]} ');
        // And through LDtk again: nothing moves
        final twice = LevelsFormat.fromLdtk(LevelsFormat.toLdtk(back));
        var shapesTwice = '';
        for (set in LevelsFormat.items(twice.get('tilesets'))) shapesTwice += flat(set.get('collisions')) + ' ';
        check('rects: and the same after a second export', shapesTwice == shapes);

    }

    static function shapesOfTiles():Void {

        final doc = fresh();
        final a = tileset(doc, 'a');
        check('shapes: read by tile', LevelsFormat.collisionOfTile(a, 14) == 'TopHalf' && LevelsFormat.collisionOfTile(a, 10002) == 'Full'
            && LevelsFormat.collisionOfTile(a, 3) == 'Free' && LevelsFormat.collisionOfTile(a, 2) == null);
        final byTile = LevelsFormat.collisionsByTile(a);
        check('shapes: all of them', [for (_ in byTile) 1].length == 6 && byTile.get(15) == 'TopHalf');

        // The keys in the order of the shapes, the tiles from the lowest, at the place the key had
        LevelsFormat.setCollisionOfTile(a, 7, 'TopHalf');
        LevelsFormat.setCollisionOfTile(a, 5, 'RightWide');
        LevelsFormat.setCollisionOfTile(a, 1, 'BottomThin');
        check('shapes: written in order (${flat(a.get('collisions'))})',
            flat(a.get('collisions')) == '{"Full":[10002],"Free":[3],"TopHalf":[7,14,15,10000],"BottomThin":[1],"RightWide":[5]}');
        check('shapes: the key keeps its place (${a.keys.join(',')})', a.keys.join(',') == 'id,name,tileSize,images,collisions,tagsEnum,tags');
        LevelsFormat.setCollisionOfTile(a, 5, null);
        LevelsFormat.setCollisionOfTile(a, 1, 'None');
        check('shapes: taken away', LevelsFormat.collisionOfTile(a, 5) == null && LevelsFormat.collisionOfTile(a, 1) == null
            && flat(a.get('collisions')) == '{"Full":[10002],"Free":[3],"TopHalf":[7,14,15,10000]}');
        final b = tileset(doc, 'b');
        LevelsFormat.setCollisionOfTile(b, 2, null);
        LevelsFormat.setCollisionOfTile(b, 4, null);
        check('shapes: no key left when no tile has a shape', !b.exists('collisions'));
        LevelsFormat.setCollisionOfTile(b, 4, 'Center');
        check('shapes: the key is back', flat(b.get('collisions')) == '{"Center":[4]}');

    }

    static function written():Void {

        final doc = fresh();
        final text = LevelsJson.print(LevelsFormat.layout(doc));
        check('written: a key for each shape, its tiles on one line', text.indexOf('"TopHalf": [14,15,10000]') != -1);
        check('written: the layer says it collides', text.indexOf('"collides": true') != -1);
        final again:LevelsJsonObject = LevelsJson.parse(text);
        check('written: read back the same', LevelsJson.print(LevelsFormat.layout(again)) == text);

    }

    static function renumbered():Void {

        // The second image starts at 20000, and the tile 15 goes
        final doc = fresh();
        final to = (tile:Int) -> tile >= 10000 ? tile + 10000 : (tile == 15 ? -1 : tile);
        final counted = LevelsFormat.renumberTiles(doc, 'a', to, false);
        final a = tileset(doc, 'a');
        check('renumber: counted without a change (${counted.entries})', counted.entries == 4
            && flat(a.get('collisions')) == '{"Full":[1,10002],"TopHalf":[14,15,10000],"Free":[3]}');
        final result = LevelsFormat.renumberTiles(doc, 'a', to);
        check('renumber: the shapes follow their tiles (${flat(a.get('collisions'))})',
            result.entries == 4 && flat(a.get('collisions')) == '{"Full":[1,20002],"Free":[3],"TopHalf":[14,20000]}');
        check('renumber: the other tileset is left alone', flat(tileset(doc, 'b').get('collisions')) == '{"LeftThin":[2],"Full":[4]}');

        // Nothing moves: nothing is written again
        final same = fresh();
        final none = LevelsFormat.renumberTiles(same, 'a', tile -> tile);
        check('renumber: nothing to change', none.entries == 0 && flat(tileset(same, 'a').get('collisions')) == '{"Full":[1,10002],"TopHalf":[14,15,10000],"Free":[3]}');

    }

    static function merged():Void {

        final doc = fresh();
        final told:Array<String> = [];
        final result = LevelsFormat.mergeTilesets(doc, ['a', 'b'], null, null, told);
        final a = tileset(doc, 'a');
        check('merge: one tileset, three images', LevelsFormat.items(doc.get('tilesets')).length == 1 && LevelsFormat.images(a).length == 3);
        check('merge: the shapes of both, with their new numbers (${flat(a.get('collisions'))})',
            flat(a.get('collisions')) == '{"Full":[1,10002,20004],"Free":[3],"TopHalf":[14,15,10000],"LeftThin":[20002]}');
        check('merge: counted (${result.entries})', result.entries == 2);
        check('merge: after the images (${a.keys.join(',')})', a.keys.join(',') == 'id,name,tileSize,images,collisions,tagsEnum,tags');
        check('merge: the layers still say they collide', layerDef(doc, 'Over').get('collides') == true && layerDef(doc, 'Over').get('tileset') == 'a'
            && !layerDef(doc, 'Plain').exists('collides'));

    }

    static function exported():Void {

        final doc = fresh();
        final leftOut:Array<String> = [];
        final split = LevelsFormat.withOneImagePerTileset(doc, leftOut);
        final sets = LevelsFormat.items(split.get('tilesets'));
        check('export: a tileset for each image (${[for (set in sets) set.get('id')].join(',')})', sets.length == 3);
        final first = sets[0];
        final second = sets[1];
        check('export: the shapes of each image, with the numbers of the image (${flat(first.get('collisions'))} ${flat(second.get('collisions'))})',
            flat(first.get('collisions')) == '{"Full":[1],"Free":[3],"TopHalf":[14,15]}' && flat(second.get('collisions')) == '{"Full":[2],"TopHalf":[0]}');
        check('export: a tileset of one image keeps its shapes', flat(sets[2].get('collisions')) == '{"Full":[4],"LeftThin":[2]}');
        check('export: the document given is not changed', flat(tileset(doc, 'a').get('collisions')) == '{"Full":[1,10002],"TopHalf":[14,15,10000],"Free":[3]}');

        // LDtk has no shape: the keys are written as they are, and read back
        final ldtk = LevelsFormat.toLdtk(doc);
        final defs:LevelsJsonObject = ldtk.get('defs');
        final ldtkSets = LevelsFormat.items(defs.get('tilesets'));
        check('export: in the tilesets of LDtk', ldtkSets.length == 3 && flat(ldtkSets[1].get('collisions')) == '{"Full":[2],"TopHalf":[0]}');
        var collides = '';
        for (def in LevelsFormat.items(defs.get('layers'))) collides += def.get('identifier') + ':' + def.get('collides') + ' ';
        check('export: in the layers of LDtk ($collides)', collides == 'Over:true Decor:true Grid:true Plain:null ');

        final back = LevelsFormat.fromLdtk(ldtk);
        final backSets = LevelsFormat.items(back.get('tilesets'));
        var shapes = '';
        for (set in backSets) shapes += flat(set.get('collisions')) + ' ';
        check('import: the shapes are read back ($shapes)', shapes == '{"Full":[1],"Free":[3],"TopHalf":[14,15]} {"Full":[2],"TopHalf":[0]} {"Full":[4],"LeftThin":[2]} ');
        check('import: the layers that collide too', layerDef(back, 'Over').get('collides') == true && layerDef(back, 'Grid').get('collides') == true
            && !layerDef(back, 'Plain').exists('collides'));
        // The cells of a grid that collides are the numbers of the shapes: kept as they are
        var cells = '';
        for (world in LevelsFormat.items(back.get('worlds'))) for (level in LevelsFormat.items(world.get('levels'))) {
            for (layer in LevelsFormat.items(level.get('layers'))) if (layer.exists('cells')) cells = flat(layer.get('cells'));
        }
        check('import: the cells of a grid that collides ($cells)', cells == '[[1,0,3,0],[0,0,0,2]]');

    }

}

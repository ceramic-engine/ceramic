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
 * and that an import reads the two keys back.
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

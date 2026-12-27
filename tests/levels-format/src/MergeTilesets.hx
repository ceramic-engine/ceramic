package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks what makes one tileset of several:
 *
 *     MergeTilesets <mixed.levels>
 *
 * A file written before a tileset had several images, where tiles and
 * groups of rules name a tileset of their own (mixed.levels of
 * tests/levels), is written as a file is now: one tileset of two images,
 * and numbers that say the image. Then tilesets made one by hand, with
 * what they say of their tiles, their rectangles and what the schema
 * names them for. Then an export to LDtk of a type of entity that says
 * no color.
 */
class MergeTilesets {

    static var checks = 0;

    static var failures = 0;

    static function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            Sys.println('levels-format: merge tilesets: FAILED $name');
        }

    }

    /** A value written on one line. */
    static function flat(value:Dynamic):String {

        return ~/\s+/g.replace(LevelsJson.print(value, ''), '');

    }

    static function main() {

        final text = sys.io.File.getContent(Sys.args()[0]);
        before(text);
        byHand();
        override_();
        otherSize();
        takenOut();
        noColor();
        Sys.println('levels-format: merge tilesets: $checks checks, $failures failed');

    }

    /** A file of before, written as a file is now. */
    static function before(text:String):Void {

        final doc:LevelsJsonObject = LevelsJson.parse(text);
        check('before: the file names tilesets', LevelsFormat.namesTilesets(doc));
        final leftOut:Array<String> = [];
        LevelsFormat.withoutNamedTilesets(doc, leftOut);
        check('before: nothing is left out (${leftOut.join(' / ')})', leftOut.length == 0);
        check('before: the file names no tileset anymore', !LevelsFormat.namesTilesets(doc));

        final tilesets = LevelsFormat.items(doc.get('tilesets'));
        check('before: one tileset is left', tilesets.length == 1 && tilesets[0].get('id') == 'ground');
        final images = LevelsFormat.images(tilesets[0]);
        check('before: it has the two images', images.length == 2 && images[0].get('image') == 'mixed/ground.png' && images[1].get('image') == 'mixed/furniture.png');
        check('before: the second image starts at the next range', LevelsFormat.imageFirstId(images[0]) == 0 && LevelsFormat.imageFirstId(images[1]) == LevelsFormat.IMAGE_RANGE);

        final layers = LevelsFormat.items(doc.get('layers'));
        final groups = LevelsFormat.items(layers[1].get('ruleGroups'));
        final tilesOf = (group:LevelsJsonObject) -> [for (rule in LevelsFormat.items(group.get('rules'))) flat(rule.get('tiles'))].join(' ');
        check('before: the rules of the tileset of the layer keep their numbers (${tilesOf(groups[0])}, ${tilesOf(groups[2])})', tilesOf(groups[0]) == '[[1]]' && tilesOf(groups[2]) == '[[3]]');
        check('before: the rules of the other tileset have the numbers of its image (${tilesOf(groups[1])})', tilesOf(groups[1]) == '[[10004]] [[10000]] [[10002,10003]]');
        check('before: so does the optional group (${tilesOf(groups[3])})', tilesOf(groups[3]) == '[[10005]]');
        check('before: no group names a tileset', [for (group in groups) if (group.exists('tileset')) group].length == 0);

        final level = LevelsFormat.items(LevelsFormat.items(doc.get('worlds'))[0].get('levels'))[0];
        final tiles = LevelsFormat.items(LevelsFormat.items(level.get('layers'))[0].get('tiles'));
        final seen = [for (tile in tiles) tile.get('x') + ',' + tile.get('y') + ':' + tile.get('t') + (tile.exists('f') ? 'f' + tile.get('f') : '') + (tile.exists('tileset') ? '!' : '')].join(' ');
        check('before: the tiles ($seen)', seen == '0,1:0 1,1:10004 2,1:2f1 3,1:5 3,1:10002');

        final once = LevelsJson.print(LevelsFormat.layout(doc));
        LevelsFormat.withoutNamedTilesets(doc);
        check('before: twice gives the same', LevelsJson.print(LevelsFormat.layout(doc)) == once);
        final again:LevelsJsonObject = LevelsJson.parse(once);
        check('before: what is written is read back the same', LevelsJson.print(LevelsFormat.layout(again)) == once);

        // An export to LDtk puts down the same tiles where no level named a tileset for the layer
        final ldtkBefore = LevelsFormat.toLdtk(LevelsJson.parse(text));
        final ldtkNow = LevelsFormat.toLdtk(again);
        final gridTiles = (ldtk:LevelsJsonObject) -> flat(LevelsFormat.items(LevelsFormat.items(ldtk.get('levels'))[0].get('layerInstances'))[0].get('gridTiles'));
        check('before: an export puts down the same tiles as it did', gridTiles(ldtkBefore) == gridTiles(ldtkNow) && gridTiles(ldtkNow).length > 20);

    }

    static final HAND = '{
  "levels": 2,
  "id": "doc",
  "tilesets": [
    { "id": "a", "name": "a", "tileSize": 16,
      "images": [ { "image": "a1.png", "firstId": 0, "pxWid": 64, "pxHei": 32 }, { "image": "a2.png", "firstId": 10000, "pxWid": 32, "pxHei": 32 } ],
      "tagsEnum": "Kind", "tags": [ { "enumValueId": "Low", "tileIds": [1, 10002] } ] },
    { "id": "b", "name": "b", "tileSize": 16,
      "images": [ { "image": "b1.png", "firstId": 0, "pxWid": 48, "pxHei": 32 }, { "image": "a2.png", "firstId": 10000, "pxWid": 32, "pxHei": 32 } ],
      "tagsEnum": "Kind", "tags": [ { "enumValueId": "Low", "tileIds": [4] }, { "enumValueId": "High", "tileIds": [5, 10001] } ],
      "customData": [ { "tileId": 3, "data": "three" } ] },
    { "id": "c", "name": "c", "tileSize": 16, "images": [ { "image": "c1.png", "firstId": 0, "pxWid": 32, "pxHei": 32 } ],
      "tagsEnum": "Other", "tags": [ { "enumValueId": "Odd", "tileIds": [0] } ] },
    { "id": "big", "name": "big", "tileSize": 32, "images": [ { "image": "big.png", "firstId": 0, "pxWid": 64, "pxHei": 64 } ] }
  ],
  "schema": { "enums": { "Kind": { "values": ["Low", "High"] }, "Other": { "values": ["Odd"] } }, "types": {
    "Chest": { "editor": { "width": 16, "height": 16, "tileset": "b", "tile": { "tileset": "b", "x": 16, "y": 0, "w": 16, "h": 16 } },
      "fields": { "look": { "type": "Tile", "tileset": "b" }, "other": { "type": "Tile", "tileset": "a" } } }
  } },
  "layers": [
    { "id": "things", "name": "Things", "type": "Entities", "gridSize": 16 },
    { "id": "la", "name": "LA", "type": "Tiles", "gridSize": 16, "tileset": "a" },
    { "id": "lb", "name": "LB", "type": "IntGrid", "gridSize": 16, "tileset": "b",
      "intGridValues": [ { "value": 1, "name": "one", "tile": { "tileset": "b", "image": "a2.png", "x": 0, "y": 0, "w": 16, "h": 16 } } ],
      "ruleGroups": [ { "id": "g", "name": "G", "tile": { "tileset": "a", "x": 0, "y": 0, "w": 16, "h": 16 },
        "rules": [ { "seed": 1, "size": 1, "tiles": [[2, 10003]], "pattern": [1] }, { "seed": 2, "size": 1, "tiles": [[]], "pattern": [1] } ] } ] },
    { "id": "lc", "name": "LC", "type": "Tiles", "gridSize": 16, "tileset": "c" }
  ],
  "worlds": [ { "id": "w", "name": "World", "levels": [
    { "id": "l1", "name": "One", "x": 0, "y": 0, "width": 64, "height": 32, "layers": [
      { "layer": "things", "id": "l1t", "seed": 1, "entities": [
        { "id": "e1", "type": "Chest", "x": 0, "y": 0, "fields": { "look": { "tileset": "b", "x": 32, "y": 16, "w": 16, "h": 16 }, "other": { "tileset": "a", "image": "a2.png", "x": 0, "y": 0, "w": 16, "h": 16 } } } ] },
      { "layer": "la", "id": "l1a", "seed": 1, "tiles": [ { "x": 0, "y": 0, "t": 5 }, { "x": 1, "y": 0, "t": 10001 } ] },
      { "layer": "lb", "id": "l1b", "seed": 1, "cells": [[1,0,0,0],[0,0,0,0]] },
      { "layer": "lc", "id": "l1c", "seed": 1, "tiles": [ { "x": 0, "y": 0, "t": 1 } ] } ] },
    { "id": "l2", "name": "Two", "x": 64, "y": 0, "width": 64, "height": 32, "layers": [
      { "layer": "things", "id": "l2t", "seed": 1 },
      { "layer": "la", "id": "l2a", "seed": 1 },
      { "layer": "lb", "id": "l2b", "seed": 1, "cells": [[0,0,0,0],[0,0,0,0]] },
      { "layer": "lc", "id": "l2c", "seed": 1, "tiles": [ { "x": 0, "y": 0, "t": 2 }, { "x": 1, "y": 0, "t": 3 } ] } ] }
  ] } ]
}';

    /** Tilesets made one by hand. */
    static function byHand():Void {

        final doc:LevelsJsonObject = LevelsJson.parse(HAND);
        final leftOut:Array<String> = [];
        final done = LevelsFormat.mergeTilesets(doc, ['a', 'b', 'c'], 'world', 'world', leftOut);
        final tilesets = LevelsFormat.items(doc.get('tilesets'));
        check('by hand: two tilesets are left (${[for (tileset in tilesets) tileset.get('id')]})', tilesets.length == 2 && tilesets[0].get('id') == 'world' && tilesets[0].get('name') == 'world' && tilesets[1].get('id') == 'big');
        final images = LevelsFormat.images(tilesets[0]);
        final firsts = [for (image in images) image.get('image') + ' ' + image.get('firstId')].join(', ');
        // (a2.png was in both: it is there once)
        check('by hand: the images and their first numbers ($firsts)', firsts == 'a1.png 0, a2.png 10000, b1.png 20000, c1.png 30000');
        check('by hand: two images were added (${done.images})', done.images == 2);

        final world = tilesets[0];
        final tags = [for (item in LevelsFormat.items(world.get('tags'))) item.get('enumValueId') + ' ' + flat(item.get('tileIds'))].join(' ');
        check('by hand: the tags of the two tilesets of the same enum ($tags)', tags == 'Low [1,10002,20004] High [20005,10001]');
        check('by hand: the data of a tile (${flat(world.get('customData'))})', flat(world.get('customData')) == '[{"tileId":20003,"data":"three"}]');
        check('by hand: the tags of another enum are left out and told (${leftOut.join(' / ')})', leftOut.length == 1 && leftOut[0].indexOf('tileset c') != -1);
        check('by hand: what it says of its tiles comes after its images (${world.keys})', world.keys.join(',') == 'id,name,tileSize,images,tagsEnum,tags,customData');
        check('by hand: four entries came with the tilesets (${done.entries})', done.entries == 4);

        final layers = LevelsFormat.items(doc.get('layers'));
        check('by hand: the layers draw with the tileset that is left', layers[1].get('tileset') == 'world' && layers[2].get('tileset') == 'world' && layers[3].get('tileset') == 'world');
        final group = LevelsFormat.items(layers[2].get('ruleGroups'))[0];
        check('by hand: the tiles of a rule (${flat(LevelsFormat.items(group.get('rules'))[0].get('tiles'))})', flat(LevelsFormat.items(group.get('rules'))[0].get('tiles')) == '[[20002,10003]]');
        check('by hand: one rule changed (${done.rules})', done.rules == 1);
        check('by hand: the rectangle of a group of the tileset that is left (${flat(group.get('tile'))})', flat(group.get('tile')) == '{"tileset":"world","x":0,"y":0,"w":16,"h":16}');
        final value = LevelsFormat.items(layers[2].get('intGridValues'))[0];
        check('by hand: a rectangle that said its image (${flat(value.get('tile'))})', flat(value.get('tile')) == '{"tileset":"world","image":"a2.png","x":0,"y":0,"w":16,"h":16}');

        final types:LevelsJsonObject = (doc.get('schema') : LevelsJsonObject).get('types');
        final chest:LevelsJsonObject = types.get('Chest');
        final editor:LevelsJsonObject = chest.get('editor');
        check('by hand: the rectangle of a type says its image (${flat(editor.get('tile'))})', flat(editor.get('tile')) == '{"tileset":"world","image":"b1.png","x":16,"y":0,"w":16,"h":16}');
        check('by hand: the tileset of a type', editor.get('tileset') == 'world');
        final fields:LevelsJsonObject = chest.get('fields');
        check('by hand: the tileset of a field', (fields.get('look') : LevelsJsonObject).get('tileset') == 'world' && (fields.get('other') : LevelsJsonObject).get('tileset') == 'world');

        final levels = LevelsFormat.items(LevelsFormat.items(doc.get('worlds'))[0].get('levels'));
        final entity = LevelsFormat.items(LevelsFormat.items(levels[0].get('layers'))[0].get('entities'))[0];
        check('by hand: the value of a field of type Tile (${flat(entity.get('fields'))})',
            flat(entity.get('fields')) == '{"look":{"tileset":"world","image":"b1.png","x":32,"y":16,"w":16,"h":16},"other":{"tileset":"world","image":"a2.png","x":0,"y":0,"w":16,"h":16}}');
        final tilesOf = (level:Int, layer:Int) -> [for (tile in LevelsFormat.items(LevelsFormat.items(levels[level].get('layers'))[layer].get('tiles'))) '' + tile.get('t')].join(',');
        check('by hand: the tiles of the tileset that is left keep their numbers (${tilesOf(0, 1)})', tilesOf(0, 1) == '5,10001');
        check('by hand: the tiles of another one have the numbers of its image (${tilesOf(0, 3)} and ${tilesOf(1, 3)})', tilesOf(0, 3) == '30001' && tilesOf(1, 3) == '30002,30003');
        check('by hand: three tiles in two levels (${done.tiles}, ${done.levels})', done.tiles == 3 && done.levels == 2);
        check('by hand: three rectangles name another tileset (${done.rectangles})', done.rectangles == 3);

        // Tiles of another size are not of the same tileset
        var refused:String = null;
        try LevelsFormat.mergeTilesets(doc, ['world', 'big']) catch (e:Dynamic) refused = Std.string(e);
        check('by hand: tiles of another size are refused ($refused)', refused != null && refused.indexOf('same size') != -1);
        check('by hand: and nothing is changed then', LevelsFormat.items(doc.get('tilesets')).length == 2);

    }

    /** A layer of a level that names a tileset, as LDtk lets it. */
    static function override_():Void {

        final doc:LevelsJsonObject = LevelsJson.parse(HAND);
        final levels = LevelsFormat.items(LevelsFormat.items(doc.get('worlds'))[0].get('levels'));
        // The same tileset as the layer: nothing to keep
        LevelsFormat.items(levels[0].get('layers'))[1].set('tileset', 'a');
        // Another one, for tiles put down by hand: the two are one
        LevelsFormat.items(levels[1].get('layers'))[3].set('tileset', 'a');
        // Another one, for a layer of rules
        LevelsFormat.items(levels[1].get('layers'))[2].set('tileset', 'c');
        final leftOut:Array<String> = [];
        LevelsFormat.withoutNamedTilesets(doc, leftOut);
        check('override: no layer of a level names a tileset', !LevelsFormat.namesTilesets(doc));
        final ids = [for (tileset in LevelsFormat.items(doc.get('tilesets'))) (tileset.get('id') : String)].join(',');
        check('override: the tilesets that were mixed are one ($ids)', ids == 'a,big');
        final firsts = [for (image in LevelsFormat.images(LevelsFormat.items(doc.get('tilesets'))[0])) image.get('image') + ' ' + image.get('firstId')].join(', ');
        check('override: its images ($firsts)', firsts == 'a1.png 0, a2.png 10000, b1.png 20000, c1.png 30000');
        final tilesOf = (level:Int, layer:Int) -> [for (tile in LevelsFormat.items(LevelsFormat.items(levels[level].get('layers'))[layer].get('tiles'))) '' + tile.get('t')].join(',');
        check('override: tiles of the tileset of their layer (${tilesOf(0, 3)})', tilesOf(0, 3) == '30001');
        check('override: tiles of the tileset their level named (${tilesOf(1, 3)})', tilesOf(1, 3) == '2,3');
        check('override: the rules that cannot follow are told (${leftOut.join(' / ')})', leftOut.length == 2 && leftOut[1].indexOf('layer LB of level Two') != -1);

    }

    /** A tile that names a tileset whose tiles have another size than the ones of its layer: the file is still read, the tile is left out and told. */
    static function otherSize():Void {

        final doc:LevelsJsonObject = LevelsJson.parse(HAND);
        final levels = LevelsFormat.items(LevelsFormat.items(doc.get('worlds'))[0].get('levels'));
        final tiles = LevelsFormat.items(LevelsFormat.items(levels[0].get('layers'))[1].get('tiles'));
        tiles[1].set('tileset', 'big');
        final leftOut:Array<String> = [];
        var failed:String = null;
        try LevelsFormat.withoutNamedTilesets(doc, leftOut) catch (e:Dynamic) failed = Std.string(e);
        check('other size: the file is read ($failed)', failed == null);
        check('other size: the tilesets stay as they were', LevelsFormat.items(doc.get('tilesets')).length == 4 && !LevelsFormat.namesTilesets(doc));
        check('other size: the tile is left out', flat(LevelsFormat.items(levels[0].get('layers'))[1].get('tiles')) == '[{"x":0,"y":0,"t":5}]');
        check('other size: and told (${leftOut.join(' / ')})', leftOut.length == 1 && leftOut[0].indexOf('1 tiles of layer LA of level One') != -1);

    }

    /** The tiles of an image that goes are taken out of everything that names them. */
    static function takenOut():Void {

        final doc:LevelsJsonObject = LevelsJson.parse(HAND);
        final text = LevelsJson.print(doc);
        final gone = (tile:Int) -> tile >= 10000 ? -1 : tile;
        final counted = LevelsFormat.renumberTiles(doc, 'a', gone, false);
        check('taken out: counting changes nothing', LevelsJson.print(doc) == text);
        check('taken out: what is counted (${counted.tiles} tiles in ${counted.levels} levels, ${counted.rules} rules, ${counted.entries} entries)',
            counted.tiles == 1 && counted.levels == 1 && counted.rules == 0 && counted.entries == 1);
        final done = LevelsFormat.renumberTiles(doc, 'a', gone);
        check('taken out: the same is done', done.tiles == counted.tiles && done.levels == counted.levels && done.entries == counted.entries);
        final levels = LevelsFormat.items(LevelsFormat.items(doc.get('worlds'))[0].get('levels'));
        check('taken out: the tile is not in the level anymore', flat(LevelsFormat.items(levels[0].get('layers'))[1].get('tiles')) == '[{"x":0,"y":0,"t":5}]');
        check('taken out: nor in the tags', flat(LevelsFormat.items(doc.get('tilesets'))[0].get('tags')) == '[{"enumValueId":"Low","tileIds":[1]}]');
        // The tiles of a rule, and the data of a tile
        final b = LevelsFormat.renumberTiles(doc, 'b', tile -> tile == 2 || tile == 3 ? -1 : tile);
        final rule = LevelsFormat.items(LevelsFormat.items(LevelsFormat.items(doc.get('layers'))[2].get('ruleGroups'))[0].get('rules'))[0];
        check('taken out: a tile of a rule (${flat(rule.get('tiles'))}, ${b.rules} rule)', flat(rule.get('tiles')) == '[[10003]]' && b.rules == 1);
        check('taken out: the data of a tile (${b.entries})', b.entries == 1 && LevelsFormat.items(LevelsFormat.items(doc.get('tilesets'))[1].get('customData')).length == 0);

    }

    /** A type of entity that says no color is exported with the one a new type gets. */
    static function noColor():Void {

        final doc:LevelsJsonObject = LevelsJson.parse(HAND);
        var failed:String = null;
        var ldtk:LevelsJsonObject = null;
        try ldtk = LevelsFormat.toLdtk(doc) catch (e:Dynamic) failed = Std.string(e);
        check('no color: the export does not fail ($failed)', failed == null);
        if (ldtk == null) return;
        final defs:LevelsJsonObject = ldtk.get('defs');
        final type = LevelsFormat.items(defs.get('entities'))[0];
        check('no color: the type has the color of a new type (${type.get('color')})', type.get('color') == LevelsFormat.DEFAULT_ENTITY_COLOR);
        final level = LevelsFormat.items(ldtk.get('levels'))[0];
        var entity:LevelsJsonObject = null;
        for (layer in LevelsFormat.items(level.get('layerInstances'))) {
            for (item in LevelsFormat.items(layer.get('entityInstances'))) entity = item;
        }
        check('no color: and so has its entity (${entity != null ? entity.get('__smartColor') : null})', entity != null && entity.get('__smartColor') == LevelsFormat.DEFAULT_ENTITY_COLOR);

    }

}

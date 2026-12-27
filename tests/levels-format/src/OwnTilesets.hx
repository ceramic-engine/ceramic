package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks a `.levels` file where tiles and groups of rules name a tileset
 * of their own, as a file could before a tileset had several images
 * (mixed.levels of tests/levels):
 *
 *     OwnTilesets <mixed.levels> <without.levels> <images.levels>
 *
 * It is written back the same, and so is `without.levels`, a file that
 * has none of this. An export to LDtk leaves out what names another
 * tileset than the one of its layer, and does not change the document.
 *
 * Then a file whose tileset has two images (images.levels): what the
 * format says of the images of a tileset, the numbers of its tiles given
 * again, and its export to LDtk, one tileset per image.
 */
class OwnTilesets {

    static var checks = 0;

    static var failures = 0;

    static function check(name:String, ok:Bool):Void {

        checks++;
        if (!ok) {
            failures++;
            Sys.println('levels-format: own tilesets: FAILED $name');
        }

    }

    static function main() {

        final args = Sys.args();
        final text = sys.io.File.getContent(args[0]);
        final doc:LevelsJsonObject = LevelsJson.parse(text);
        check('a file with own tilesets is written back the same', LevelsJson.print(LevelsFormat.layout(doc)) == text);

        final plainText = sys.io.File.getContent(args[1]);
        final plain:LevelsJsonObject = LevelsJson.parse(plainText);
        check('a file without own tilesets is written back the same', LevelsJson.print(LevelsFormat.layout(plain)) == plainText);
        check('a file without own tilesets is exported as it is', LevelsFormat.withOneImagePerTileset(plain) == plain);

        // What an export is made from
        final leftOut:Array<String> = [];
        final single = LevelsFormat.withOneImagePerTileset(doc, leftOut);
        check('the document given is not changed', LevelsJson.print(doc) == text);
        check('another document is given', single != doc);
        check('what is left out is told (${leftOut.length} lines)', leftOut.length == 4);
        final singleText = LevelsJson.print(single);
        check('no tile and no group names a tileset anymore', singleText.indexOf('"tileset": "furniture" }') == -1 && singleText.indexOf('"tileset": "ground" }') == -1);
        check('twice gives the same', LevelsJson.print(LevelsFormat.withOneImagePerTileset(single)) == singleText);
        final groups = LevelsFormat.items(LevelsFormat.items(single.get('layers'))[1].get('ruleGroups'));
        check('groups: the ones of the tileset of the layer are kept (${[for (group in groups) group.get('id')]})',
            [for (group in groups) group.get('id')].join(',') == 'g-plain,g-same');
        check('groups: the one that names the tileset of its layer lost the key', !groups[1].exists('tileset') && groups[1].keys.join(',') == 'id,name,rules');

        // The export itself
        final ldtk = LevelsFormat.toLdtk(doc);
        check('export: the document given is not changed', LevelsJson.print(doc) == text);
        final defs:LevelsJsonObject = ldtk.get('defs');
        final walls = LevelsFormat.items(defs.get('layers'))[1];
        final ldtkGroups = LevelsFormat.items(walls.get('autoRuleGroups'));
        check('export: two groups of rules', ldtkGroups.length == 2 && ldtkGroups[0].get('name') == 'Plain' && ldtkGroups[1].get('name') == 'Same');
        check('export: a group has no key LDtk does not know', !ldtkGroups[1].exists('tileset'));
        final tilesetUids = [for (tileset in LevelsFormat.items(defs.get('tilesets'))) (tileset.get('identifier') : String) => (tileset.get('uid') : Int)];

        final levels = LevelsFormat.items(ldtk.get('levels'));
        check('export: two levels', levels.length == 2);
        final tilesOf = (level:Int, layer:Int) -> LevelsFormat.items(LevelsFormat.items(levels[level].get('layerInstances'))[layer].get('gridTiles'));
        final seen = (tiles:Array<LevelsJsonObject>) -> [for (tile in tiles) LevelsJson.print(tile.get('px')).split('\n')[0] + ' ' + tile.get('t') + ' ' + LevelsJson.print(tile.get('src')).split('\n')[0] + ' ' + tile.get('f')].join(' | ');

        // Level A: the layer draws with ground
        final a = tilesOf(0, 0);
        check('export: tiles of the tileset of the layer (${seen(a)})', seen(a) == '[0,16] 0 [0,0] 0 | [32,16] 2 [32,0] 1 | [48,16] 5 [16,16] 0');
        check('export: the layer has its tileset', LevelsFormat.items(levels[0].get('layerInstances'))[0].get('__tilesetDefUid') == tilesetUids.get('ground'));

        // Level B: its layer draws with furniture, three columns wide
        final b = tilesOf(1, 0);
        check('export: tiles of the tileset a level gives its layer (${seen(b)})', seen(b) == '[0,0] 1 [16,0] 0 | [48,0] 3 [0,16] 0');
        final wallsB = LevelsFormat.items(levels[1].get('layerInstances'))[1];
        check('export: the level does not turn on a group that was left out', (wallsB.get('optionalRules') : Array<Any>).length == 0);

        // Nothing of LDtk comes back with a tileset of its own: the two tilesets level B mixed in a layer are one
        var count = 0;
        final back = LevelsFormat.fromLdtk(ldtk, () -> 'def-' + (++count));
        final backText = LevelsJson.print(LevelsFormat.layout(back));
        check('import: only the two layers name a tileset', backText.split('"tileset"').length - 1 == 2 && !LevelsFormat.namesTilesets(back));
        final backTilesets = LevelsFormat.items(back.get('tilesets'));
        check('import: one tileset of two images', backTilesets.length == 1 && LevelsFormat.images(backTilesets[0]).length == 2);
        final backB = LevelsFormat.items(LevelsFormat.items(LevelsFormat.items(back.get('worlds'))[0].get('levels'))[1].get('layers'))[0];
        final backTiles = [for (tile in LevelsFormat.items(backB.get('tiles'))) '' + tile.get('t')].join(',');
        check('import: the tiles of the level are in the second image ($backTiles)', backTiles == '10001,10003');

        if (args.length > 2) images(sys.io.File.getContent(args[2]), plainText);

        Sys.println('levels-format: own tilesets: $checks checks, $failures failed');
        if (failures > 0) Sys.exit(1);

    }

    /** The checks of a tileset of several images. `plainText` is a file written before a tileset had a list of images. */
    static function images(text:String, plainText:String):Void {

        final doc:LevelsJsonObject = LevelsJson.parse(text);
        check('images: a file with a tileset of two images is written back the same', LevelsJson.print(LevelsFormat.layout(doc)) == text);
        final set = LevelsFormat.items(doc.get('tilesets'))[0];
        final list = LevelsFormat.images(set);

        // What a tileset says of its images
        check('images: two images', list.length == 2 && LevelsFormat.imageFirstId(list[0]) == 0 && LevelsFormat.imageFirstId(list[1]) == 10000);
        check('images: columns, rows and tiles of each', LevelsFormat.imageCols(list[0], 16) == 4 && LevelsFormat.imageRows(list[0], 16) == 2
            && LevelsFormat.imageCols(list[1], 16) == 3 && LevelsFormat.imageTileCount(list[1], 16) == 6);
        check('images: image of a tile', LevelsFormat.imageIndexOfTile(list, 7) == 0 && LevelsFormat.imageIndexOfTile(list, 10000) == 1
            && LevelsFormat.imageIndexOfTile(list, 10005) == 1 && LevelsFormat.imageIndexOfTile(list, -1) == -1);
        check('images: image of a file', LevelsFormat.imageIndexOfFile(list, 'mixed/furniture.png') == 1 && LevelsFormat.imageIndexOfFile(list, 'nothing.png') == -1);
        check('images: first number of an image added (${LevelsFormat.nextFirstId(set)})', LevelsFormat.nextFirstId(set) == 20000);
        final wide:LevelsJsonObject = LevelsJson.parse('{ "id": "wide", "tileSize": 8, "images": [{ "image": "wide.png", "firstId": 0, "pxWid": 1024, "pxHei": 800 }] }');
        check('images: an image with more tiles than a range takes two (${LevelsFormat.nextFirstId(wide)})', LevelsFormat.nextFirstId(wide) == 20000);
        check('images: a tileset without image starts at 0', LevelsFormat.nextFirstId(LevelsJson.parse('{ "id": "none", "tileSize": 8 }')) == 0);

        // A file of before: one image, at the root of its tileset
        final plain:LevelsJsonObject = LevelsJson.parse(plainText);
        final old = LevelsFormat.items(plain.get('tilesets'))[0];
        final oldImages = LevelsFormat.images(old);
        check('images: a tileset of before has one image that starts at 0', oldImages.length == 1 && LevelsFormat.imageFirstId(oldImages[0]) == 0
            && oldImages[0].get('image') == old.get('image') && oldImages[0].get('pxWid') == old.get('pxWid'));
        check('images: and is not changed by the question', LevelsJson.print(LevelsFormat.layout(plain)) == plainText && !old.exists('images'));
        check('images: its next image starts at 10000', LevelsFormat.nextFirstId(old) == 10000);
        LevelsFormat.toImages(plain);
        final listed = LevelsFormat.items(old.get('images'));
        check('images: a tileset of before given its list (${old.keys.join(',')})', listed.length == 1 && !old.exists('image') && !old.exists('pxWid') && !old.exists('pxHei')
            && listed[0].get('image') == oldImages[0].get('image') && listed[0].get('firstId') == 0 && listed[0].get('pxWid') == oldImages[0].get('pxWid')
            && old.keys.slice(0, 4).join(',') == 'id,name,tileSize,images');
        final listedText = LevelsJson.print(LevelsFormat.layout(plain));
        check('images: twice gives the same', LevelsJson.print(LevelsFormat.layout(LevelsFormat.toImages(plain))) == listedText);
        check('images: the list is read back and written the same', LevelsJson.print(LevelsFormat.layout(LevelsJson.parse(listedText))) == listedText);
        // (what LDtk gets is the same from both)
        check('images: the same export with the list as without',
            LevelsJson.print(LevelsFormat.toLdtk(plain)) == LevelsJson.print(LevelsFormat.toLdtk(LevelsJson.parse(plainText))));

        // The numbers of the tiles of a tileset given again: the second image moved to 20000
        final moved:LevelsJsonObject = LevelsJson.parse(text);
        final to = (tile:Int) -> tile >= 10000 ? tile + 10000 : tile;
        final counted = LevelsFormat.renumberTiles(moved, 'set', to, false);
        check('renumber: counted only (${counted.tiles} tiles, ${counted.levels} levels, ${counted.rules} rules, ${counted.entries} entries)',
            counted.tiles == 2 && counted.levels == 1 && counted.rules == 4 && counted.entries == 0 && LevelsJson.print(LevelsFormat.layout(moved)) == text);
        final done = LevelsFormat.renumberTiles(moved, 'set', to);
        final movedText = LevelsJson.print(LevelsFormat.layout(moved));
        check('renumber: applied', done.tiles == 2 && done.rules == 4 && movedText != text
            && movedText.indexOf('"t": 20004') != -1 && movedText.indexOf('"t": 10004') == -1 && movedText.indexOf('[[20002,20003]]') != -1 && movedText.indexOf('[[1]]') != -1);
        final none = LevelsFormat.renumberTiles(moved, 'nothing', to, false);
        check('renumber: nothing for another tileset', none.tiles == 0 && none.rules == 0);
        LevelsFormat.renumberTiles(moved, 'set', tile -> tile >= 20000 ? tile - 10000 : tile);
        check('renumber: and back', LevelsJson.print(LevelsFormat.layout(moved)) == text);

        // What an export is made from: one tileset per image, each with its image at its root
        final leftOut:Array<String> = [];
        final single = LevelsFormat.withOneImagePerTileset(doc, leftOut);
        check('split: the document given is not changed', LevelsJson.print(doc) == text);
        final tilesets = LevelsFormat.items(single.get('tilesets'));
        check('split: one tileset per image (${[for (tileset in tilesets) tileset.get('id') + ' ' + tileset.get('name') + ' ' + tileset.get('image')]})',
            [for (tileset in tilesets) tileset.get('id') + ' ' + tileset.get('name') + ' ' + tileset.get('image') + ' ' + tileset.get('pxWid') + ' ' + tileset.exists('images')].join(', ')
                == 'set set_ground mixed/ground.png 64 false, set-furniture set_furniture mixed/furniture.png 48 false');
        final layers = LevelsFormat.items(single.get('layers'));
        // (the layer of tiles has three tiles of the first image and two of the second, the rules five tiles of the second and two of the first)
        check('split: each layer draws with the image it uses the most (${layers[1].get('tileset')}, ${layers[2].get('tileset')})',
            layers[1].get('tileset') == 'set' && layers[2].get('tileset') == 'set-furniture');
        final groups = LevelsFormat.items(layers[2].get('ruleGroups'));
        check('split: the groups of rules that are left (${[for (group in groups) group.get('id')]})', [for (group in groups) group.get('id')].join(',') == 'g-second,g-extra');
        final rules = LevelsJson.print(LevelsFormat.layout(single));
        check('split: the tiles of rules are numbered in their image', rules.indexOf('"tiles": [[4]]') != -1 && rules.indexOf('"tiles": [[2,3]]') != -1 && rules.indexOf('"tiles": [[5]]') != -1
            && rules.indexOf('100') == -1);
        final placed = LevelsFormat.items(LevelsFormat.items(LevelsFormat.items(LevelsFormat.items(single.get('worlds'))[0].get('levels'))[0].get('layers'))[1].get('tiles'));
        check('split: the tiles of a layer that are in its image (${[for (tile in placed) tile.get('t')]})', [for (tile in placed) Std.string(tile.get('t'))].join(',') == '0,2,5');
        check('split: a rectangle names the tileset of its image', rules.indexOf('"tile": { "tileset": "set-furniture", "x": 16, "y": 16, "w": 16, "h": 16 }') != -1
            && rules.indexOf('"image": "mixed/furniture.png", "x"') == -1);
        check('split: what is left out is told (${leftOut.length} lines)', leftOut.length == 4
            && leftOut.join('\n').indexOf('2 tiles of layer Decor of level A') != -1 && leftOut.join('\n').indexOf('group of rules Plain') != -1
            && leftOut.join('\n').indexOf('group of rules First') != -1 && leftOut.join('\n').indexOf('field sign') != -1);
        check('split: twice gives the same', LevelsFormat.withOneImagePerTileset(single) == single);

        // The export itself
        final ldtk = LevelsFormat.toLdtk(doc);
        final defs:LevelsJsonObject = ldtk.get('defs');
        final ldtkTilesets = LevelsFormat.items(defs.get('tilesets'));
        check('export: one LDtk tileset per image', ldtkTilesets.length == 2 && ldtkTilesets[0].get('identifier') == 'set_ground' && ldtkTilesets[1].get('identifier') == 'set_furniture'
            && ldtkTilesets[1].get('relPath') == 'mixed/furniture.png' && ldtkTilesets[1].get('__cWid') == 3 && ldtkTilesets[0].get('uid') != ldtkTilesets[1].get('uid'));
        final ldtkLayers = LevelsFormat.items(defs.get('layers'));
        check('export: each layer has the tileset of its image', ldtkLayers[1].get('tilesetDefUid') == ldtkTilesets[0].get('uid') && ldtkLayers[2].get('tilesetDefUid') == ldtkTilesets[1].get('uid'));
        final levels = LevelsFormat.items(ldtk.get('levels'));
        final tiles = LevelsFormat.items(LevelsFormat.items(levels[0].get('layerInstances'))[1].get('gridTiles'));
        check('export: tiles numbered in their image', [for (tile in tiles) Std.string(tile.get('t'))].join(',') == '0,2,5');

        // And back: the two tilesets of LDtk are two tilesets of one image each, written as lists
        var count = 0;
        final back = LevelsFormat.fromLdtk(ldtk, () -> 'def-' + (++count));
        final backTilesets = LevelsFormat.items(back.get('tilesets'));
        check('import: a tileset of LDtk lists its one image', backTilesets.length == 2 && LevelsFormat.items(backTilesets[1].get('images')).length == 1
            && LevelsFormat.items(backTilesets[1].get('images'))[0].get('image') == 'mixed/furniture.png' && LevelsFormat.items(backTilesets[1].get('images'))[0].get('firstId') == 0
            && !backTilesets[1].exists('image'));

    }

}

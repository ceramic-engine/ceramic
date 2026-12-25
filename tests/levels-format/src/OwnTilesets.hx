package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Checks a `.levels` file where tiles and groups of rules name a tileset
 * of their own (mixed.levels of tests/levels):
 *
 *     OwnTilesets <mixed.levels> <without.levels>
 *
 * It is written back the same, and so is `without.levels`, a file that
 * has none of this. An export to LDtk leaves out what names another
 * tileset than the one of its layer, and does not change the document.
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
        check('a file without own tilesets is exported as it is', LevelsFormat.withoutOwnTilesets(plain) == plain);

        // What an export is made from
        final leftOut:Array<String> = [];
        final single = LevelsFormat.withoutOwnTilesets(doc, leftOut);
        check('the document given is not changed', LevelsJson.print(doc) == text);
        check('another document is given', single != doc);
        check('what is left out is told (${leftOut.length} lines)', leftOut.length == 4);
        final singleText = LevelsJson.print(single);
        check('no tile and no group names a tileset anymore', singleText.indexOf('"tileset": "furniture" }') == -1 && singleText.indexOf('"tileset": "ground" }') == -1);
        check('twice gives the same', LevelsJson.print(LevelsFormat.withoutOwnTilesets(single)) == singleText);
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

        // Nothing of LDtk comes back with a tileset of its own
        var count = 0;
        final back = LevelsFormat.fromLdtk(ldtk, () -> 'def-' + (++count));
        final backText = LevelsJson.print(LevelsFormat.layout(back));
        check('import: unchanged', backText.split('"tileset"').length - 1 == 3);

        Sys.println('levels-format: own tilesets: $checks checks, $failures failed');
        if (failures > 0) Sys.exit(1);

    }

}

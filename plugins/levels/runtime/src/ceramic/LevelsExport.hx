package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;

/**
 * Writes the LDtk project of a `.levels` document, complete: `LevelsFormat`
 * gives everything but the tiles of auto layers, which a `.levels` file
 * does not store. The rule engine computes them here.
 */
class LevelsExport {

    /**
     * The LDtk project of a document that holds all its levels.
     *
     * A rule can stop at an opaque tile, and only the pixels of a tileset
     * tell which tiles are opaque: `source` is the loaded data of the same
     * document (the `levels` of its asset), which knows them. Without it,
     * no tile is taken as opaque.
     *
     * `leftOut` receives a line for each thing LDtk has no place for (see
     * `LevelsFormat.withOneImagePerTileset`).
     */
    public static function toLdtk(doc:LevelsJsonObject, ?source:Levels, ?leftOut:Array<String>):LevelsJsonObject {

        // What LDtk has no place for is left out here too: the rules run on what is exported,
        // where each image of a tileset is a tileset
        doc = LevelsFormat.withOneImagePerTileset(doc, leftOut);
        final json = LevelsFormat.toLdtk(doc);
        // The levels of the same document, to run its rules: they are in the order the project is written in
        final levels = new Levels(doc);

        if (source != null && source.defs != null && source.defs.tilesets != null) {
            // What is known of the pixels of each image, by its file
            final known = new Map<String,LevelTilesetImage>();
            for (tileset in source.defs.tilesets) {
                for (image in tileset.images) {
                    if (image.relPath != null && !known.exists(image.relPath)) known.set(image.relPath, image);
                }
            }
            for (tileset in levels.defs.tilesets) {
                for (image in tileset.images) {
                    final from = image.relPath != null ? known.get(image.relPath) : null;
                    if (from == null || from.cWid != image.cWid || from.cHei != image.cHei) continue;
                    image.opaqueTiles = from.opaqueTiles;
                    image.opaqueTilesFromPixels = from.opaqueTilesFromPixels;
                }
            }
        }

        final rawWorlds:Array<Dynamic> = json.get('worlds');
        final multipleWorlds = rawWorlds != null && rawWorlds.length > 0;

        for (w in 0...levels.worlds.length) {
            final world = levels.worlds[w];
            final rawLevels:Array<Dynamic> = multipleWorlds ? (rawWorlds[w] : LevelsJsonObject).get('levels') : json.get('levels');
            for (l in 0...world.levels.length) {
                final level = world.levels[l];
                final rawLayers:Array<Dynamic> = (rawLevels[l] : LevelsJsonObject).get('layerInstances');
                if (level.layerInstances == null || rawLayers == null) continue;
                for (i in 0...level.layerInstances.length) {
                    final layer = level.layerInstances[i];
                    if (!LevelRuleRunner.canRun(layer)) continue;
                    final runner = LevelRuleRunner.get(layer);
                    runner.compute();
                    final tiles:Array<Dynamic> = [];
                    runner.eachTileInFileOrder((ruleUid, coordId, tileId, flips, x, y, srcX, srcY, alpha) -> {
                        final tile = new LevelsJsonObject();
                        tile.set('px', [x, y]);
                        tile.set('src', [srcX, srcY]);
                        tile.set('f', flips);
                        tile.set('t', tileId);
                        tile.set('d', [ruleUid, coordId]);
                        tile.set('a', alpha == Math.ffloor(alpha) ? (Std.int(alpha) : Dynamic) : (alpha : Dynamic));
                        tile.inlined = true;
                        tiles.push(tile);
                    });
                    (rawLayers[i] : LevelsJsonObject).set('autoLayerTiles', tiles);
                }
            }
        }

        return json;

    }

}

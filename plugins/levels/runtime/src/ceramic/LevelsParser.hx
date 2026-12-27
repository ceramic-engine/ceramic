package ceramic;

import ceramic.LevelLayer;
import ceramic.Level;
import ceramic.LevelTileset;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
import haxe.Json;

using ceramic.Extensions;

/**
 * Parser that converts LDtk level data into Ceramic tilemap data structures.
 *
 * This class handles:
 * - Parsing raw LDtk JSON data
 * - Converting LDtk tilesets to Ceramic tilesets with proper GID mapping
 * - Converting LDtk layers (Tiles, IntGrid, AutoLayer, Entities) to tilemap layers
 * - Loading external level data for multi-file projects
 * - Optimizing tile stacking for rendering performance
 *
 * The parser maintains compatibility between LDtk's tile ID system and
 * Ceramic's global tile ID (GID) system.
 *
 * @see Levels
 * @see Tilemap
 */
@:noCompletion
class LevelsParser {

    /**
     * When `true` (default), tiles whose pixels are all fully transparent are not
     * converted at all: they render nothing, so dropping them saves geometry and keeps
     * them from taking a stacking slot. Requires tileset pixels to have been read
     * (see `computeTilesetsPixelData()`), otherwise no tile is considered empty.
     * Set to `false` if a project relies on invisible tiles as data markers.
     */
    public var skipEmptyTiles:Bool = true;

    public function new() {

    }

    /**
     * Reads the text of a `.levels` file as a document (see `LevelsFormat`).
     * @return The document, or null when the text is not a `.levels` file
     */
    public function readDocument(rawLevelsData:String):LevelsJson.LevelsJsonObject {

        try {
            final doc:Dynamic = LevelsJson.parse(rawLevelsData);
            if (!LevelsFormat.isLevels(doc)) {
                log.error('Not a levels file: an LDtk project is converted to a .levels file before it is loaded');
                return null;
            }
            return doc;
        }
        catch (e:Dynamic) {
            log.error('Failed to read levels data: ' + e + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
            return null;
        }

    }

    /**
     * The paths of the levels a document keeps in a file of their own,
     * relative to the folder of the document.
     */
    public function levelFiles(doc:LevelsJson.LevelsJsonObject):Array<String> {

        final result:Array<String> = [];
        for (world in LevelsFormat.items(doc.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                if (level.exists('file')) result.push(level.get('file'));
            }
        }
        return result;

    }

    /**
     * Creates the data of a document that holds all its levels: the values
     * a `.levels` file leaves out are computed again. The tiles of auto
     * layers are not there yet: the rule engine gives them once the pixels
     * of the tilesets are known (see `LevelRuleRunner.computeAll()`).
     * @return The Levels object, or null if the document is not valid
     */
    public function levelsOfDocument(doc:LevelsJson.LevelsJsonObject):Levels {

        try {
            return new Levels(doc, loadLevelTilemap);
        }
        catch (e:Dynamic) {
            log.error('Failed to read levels data: ' + e + haxe.CallStack.toString(haxe.CallStack.exceptionStack()));
            return null;
        }

    }

    /**
     * Loads and converts all tilesets and tilemaps from LDtk data.
     *
     * This method:
     * - Converts LDtk tilesets to Ceramic tilesets with proper GID assignment
     * - Loads tileset textures through the provided callback
     * - Creates tilemap data for all levels (if not using external levels)
     *
     * @param levelsData The parsed LDtk data
     * @param loadTexture Optional callback to load tileset textures
     * @param skip Array of texture paths to skip loading
     */
    public function loadTilemaps(levelsData:Levels, ?loadTexture:(source:String, configureAsset:(asset:ImageAsset)->Void, done:(texture:Texture)->Void)->Void, skip:Array<String>):Void {

        if (levelsData.externalLevels) {
            log.info('This LDtk project uses external levels');
        }

        // Parse tilesets
        var nextFirstGid = 1;
        if (levelsData.defs.tilesets != null && levelsData.defs.tilesets.length > 0) {
            var tilesetDefs = levelsData.defs.tilesets;
            for (i in 0...tilesetDefs.length) {
                var levelTileset = tilesetDefs[i];

                // LDtk doesn't have this notion of global tile id (gid)
                // and tileset "first gid", so we'll have to convert the
                // data to be compatible because that's what Ceramic needs.
                // Each image of a tileset is a tileset for Ceramic: the gid of
                // a tile is its number in the tileset plus `nextFirstGid`
                for (j in 0...levelTileset.images.length) {
                    var levelImage = levelTileset.images[j];
                    var tileset = new Tileset();

                    tileset.firstGid = nextFirstGid + levelImage.firstId;

                    tileset.name = levelTileset.name;
                    tileset.tileWidth = levelTileset.tileGridSize;
                    tileset.tileHeight = levelTileset.tileGridSize;
                    tileset.spacing = levelImage.spacing;
                    tileset.margin = levelImage.padding;
                    tileset.tileCount = levelImage.cWid * levelImage.cHei;
                    tileset.columns = levelImage.cWid;

                    if (levelImage.relPath != null) {
                        var image = new TilesetImage();

                        // Need to cleanup images when destroying related tileset
                        tileset.onDestroy(image, function(_) image.destroy());

                        image.width = levelImage.pxWid;
                        image.height = levelImage.pxHei;
                        image.source = levelImage.relPath;

                        // A texture that is deliberately not loaded must not be reported
                        // as a failure when reading pixels back later
                        levelImage.textureSkipped = loadTexture == null || (skip != null && skip.contains(levelImage.relPath));

                        if (loadTexture != null) {
                            if (skip == null || !skip.contains(levelImage.relPath)) {
                                (function(image:TilesetImage, levelImage:LevelTilesetImage) {
                                    loadTexture(levelImage.relPath, function(asset:ImageAsset) {
                                        #if plugin_ase
                                        @:privateAccess asset.aseTexWidth = levelImage.pxWid;
                                        @:privateAccess asset.aseTexHeight = levelImage.pxHei;
                                        @:privateAccess asset.asePadding = levelImage.padding;
                                        @:privateAccess asset.aseSpacing = levelImage.spacing;
                                        #end
                                    }, function(texture:Texture) {
                                        image.texture = texture;
                                    });
                                })(image, levelImage);
                            }
                        }

                        tileset.image = image;
                    }

                    levelImage.ceramicTileset = tileset;
                    tileset.levelTileset = levelTileset;
                }

                // The collision shapes and the tags of its tiles
                levelTileset.applyToTilesets();

                nextFirstGid += levelTileset.endOfTiles();
            }
        }
        else {
            log.warning('LDtk data has no tileset');
        }

    }

    /**
     * Builds the tilemap data of every level.
     *
     * Meant to run once tileset textures are loaded and `computeTilesetsPixelData()`
     * has succeeded, so that tile filtering can rely on actual pixels.
     *
     * @param levelsData The parsed LDtk data
     */
    public function loadLevelTilemaps(levelsData:Levels):Void {

        if (!levelsData.externalLevels && levelsData.worlds != null && levelsData.worlds.length > 0) {
            for (i in 0...levelsData.worlds.length) {
                var world = levelsData.worlds[i];

                for (j in 0...world.levels.length) {
                    var level = world.levels[j];

                    loadLevelTilemap(level);
                }

            }
        }
        else {
            log.warning('LDtk data has no world');
        }

    }

    /**
     * Reads back each tileset texture once and records, per tile, whether it is fully
     * transparent or fully opaque. Results are cached on `LevelTileset`, which
     * survives level unload/reload, so this runs once per asset load.
     *
     * The cache is refreshed when a tileset texture is hot reloaded, so later conversions
     * see the new image. Already converted levels keep their tiles until they are converted
     * again: unloading them here would destroy tilemap data a displayed `Tilemap` may still use.
     *
     * Tilesets without a texture (skipped, or no image) are left unknown. When the backend
     * can't read pixels back, nothing is computed and no tile gets filtered. Otherwise a
     * failed read is a failed asset load.
     *
     * @param levelsData The parsed LDtk data, with tileset textures loaded
     * @return `false` if a texture that should be readable could not be read
     */
    public function computeTilesetsPixelData(levelsData:Levels):Bool {

        if (!app.backend.textures.supportsFetchTexturePixels()) {
            log.info('Backend cannot read texture pixels: LDtk empty tiles will not be filtered');
            return true;
        }

        var defs = levelsData.defs.tilesets;
        if (defs == null) return true;

        for (t in 0...defs.length) {
            var levelTileset = defs[t];
            for (j in 0...levelTileset.images.length) {
                if (!computeImagePixelData(levelsData, levelTileset, levelTileset.images[j]))
                    return false;
            }
        }

        return true;

    }

    function computeImagePixelData(levelsData:Levels, levelTileset:LevelTileset, levelImage:LevelTilesetImage):Bool {

        if (levelImage.textureSkipped || levelImage.relPath == null) return true;

        var tileset = levelImage.ceramicTileset;
        var texture:Texture = (tileset != null && tileset.image != null) ? tileset.image.texture : null;
        if (texture == null || texture.destroyed) {
            log.error('LDtk tileset ${levelTileset.name} has no loaded texture');
            return false;
        }

        if (!readTilesetPixelData(levelImage, texture)) {
            return false;
        }

        // Keep the cache in sync with hot reloaded textures. Bound to the tileset, so the
        // subscription goes away with it when the LDtk data is rebuilt.
        if (texture.asset != null) {
            texture.asset.onReplaceTexture(tileset, function(newTexture:Texture, prevTexture:Texture) {
                var prevEmpty = levelImage.emptyTiles;
                var prevOpaque = levelImage.opaqueTilesFromPixels;
                if (newTexture == null || !readTilesetPixelData(levelImage, newTexture)) {
                    // Can't fail the asset anymore: fall back to "unknown", which filters nothing
                    levelImage.emptyTiles = null;
                    levelImage.opaqueTilesFromPixels = null;
                    log.error('Failed to refresh pixel data of LDtk tileset ${levelTileset.name} after texture reload');
                }
                // Levels converted with the previous data are now stale: let listeners rebuild them
                if (!sameTileFlags(prevEmpty, levelImage.emptyTiles) || !sameTileFlags(prevOpaque, levelImage.opaqueTilesFromPixels)) {
                    log.debug('LDtk tileset ${levelTileset.name}: pixel data changed, notifying');
                    levelsData.notifyTilesetsPixelDataChange();
                }
            });
        }

        return true;

    }

    static function sameTileFlags(a:haxe.ds.Vector<Bool>, b:haxe.ds.Vector<Bool>):Bool {

        if (a == b) return true;
        if (a == null || b == null || a.length != b.length) return false;
        for (i in 0...a.length) {
            if (a[i] != b[i]) return false;
        }
        return true;

    }

    /**
     * Reads the pixels of the texture of one image of a tileset and fills its
     * `emptyTiles` and `opaqueTilesFromPixels`.
     *
     * @param levelImage The image of a tileset to fill
     * @param texture Its loaded texture
     * @return `false` if pixels could not be read
     */
    function readTilesetPixelData(levelImage:LevelTilesetImage, texture:Texture):Bool {

        var levelTileset = levelImage.tileset;

        var pixels:ceramic.UInt8Array = null;
        try {
            pixels = texture.fetchPixels();
        }
        catch (e:Dynamic) {
            log.error('Failed to read pixels of LDtk tileset ${levelTileset.name}: $e');
            return false;
        }

        var texW = texture.nativeWidth;
        var texH = texture.nativeHeight;
        if (pixels == null || pixels.length < texW * texH * 4) {
            log.error('Failed to read pixels of LDtk tileset ${levelTileset.name}');
            return false;
        }

        var density = texture.density;
        var grid = levelTileset.tileGridSize;
        var count = levelImage.cWid * levelImage.cHei;
        var stride = grid + levelImage.spacing;
        var fw = Math.round(grid * density);
        var fh = Math.round(grid * density);
        var empty = new haxe.ds.Vector<Bool>(count);
        var opaque = new haxe.ds.Vector<Bool>(count);
        var numEmpty = 0;
        var numOpaque = 0;

        for (i in 0...count) {
            var fx = Math.round(((i % levelImage.cWid) * stride + levelImage.padding) * density);
            var fy = Math.round((Std.int(i / levelImage.cWid) * stride + levelImage.padding) * density);

            // A tile outside the texture is neither empty nor opaque: unchanged behavior
            if (fx < 0 || fy < 0 || fx + fw > texW || fy + fh > texH) {
                empty[i] = false;
                opaque[i] = false;
                continue;
            }

            var allZero = true;
            var allFull = true;
            var y = fy;
            while ((allZero || allFull) && y < fy + fh) {
                // Only the alpha byte matters: pixels are premultiplied, so alpha 0
                // means no contribution whatever the blending
                var p = (y * texW + fx) * 4 + 3;
                var end = p + fw * 4;
                while (p < end) {
                    var a = pixels[p];
                    if (a != 0) allZero = false;
                    if (a != 255) allFull = false;
                    if (!allZero && !allFull) break;
                    p += 4;
                }
                y++;
            }
            empty[i] = allZero;
            opaque[i] = allFull;
            if (allZero) numEmpty++;
            if (allFull) numOpaque++;
        }

        levelImage.emptyTiles = empty;
        levelImage.opaqueTilesFromPixels = opaque;
        log.debug('LDtk tileset ${levelTileset.name}: $numEmpty empty and $numOpaque opaque tiles out of $count');

        return true;

    }

    /**
     * Converts an LDtk level into Ceramic tilemap data.
     *
     * This method:
     * - Creates TilemapData with level properties
     * - Converts each layer instance to TilemapLayerData
     * - Handles different layer types (Tiles, IntGrid, AutoLayer, Entities)
     * - Optimizes tile stacking and alpha blending
     *
     * The resulting tilemap data is stored in level.ceramicTilemap.
     *
     * @param level The LDtk level to convert
     */
    public function loadLevelTilemap(level:Level):Void {

        var tilemapData = new TilemapData();
        var usedTilesets:Array<Tileset> = [];

        tilemapData.backgroundColor = level.bgColor.toAlphaColor();
        tilemapData.renderOrder = RIGHT_DOWN;
        tilemapData.name = level.name;
        tilemapData.width = level.pxWid;
        tilemapData.height = level.pxHei;

        // TODO bgPos + bgRelPath?

        var tilemapLayers = [];
        var k = level.layerInstances.length - 1;
        while (k >= 0) {
            var layerInstance = level.layerInstances[k];

            var tilemapLayerData = new TilemapLayerData();

            tilemapLayerData.name = layerInstance.def.name;
            tilemapLayerData.tileWidth = layerInstance.def.gridSize;
            tilemapLayerData.tileHeight = layerInstance.def.gridSize;
            tilemapLayerData.opacity = layerInstance.opacity;
            tilemapLayerData.extraOpacity = layerInstance.opacity;
            tilemapLayerData.offsetX = layerInstance.pxTotalOffsetX;
            tilemapLayerData.offsetY = layerInstance.pxTotalOffsetY;
            tilemapLayerData.visible = layerInstance.visible;
            tilemapLayerData.columns = layerInstance.cWid;
            tilemapLayerData.rows = layerInstance.cHei;

            tilemapLayerData.shouldRenderTiles = (layerInstance.tileset != null);

            // The first image of its tileset, then the images its tiles are in
            if (layerInstance.tileset != null && layerInstance.tileset.images.length > 0)
                useTileset(usedTilesets, layerInstance.tileset.images[0]);
            useTilesetsOfTiles(usedTilesets, layerInstance);

            switch layerInstance.def.type {
                case Tiles:
                    fillTileLayerData(layerInstance, tilemapLayerData, skipEmptyTiles);

                case IntGrid | AutoLayer:
                    if (layerInstance.def.autoSourceLayerDefUid != -1 && resolveAutoSourceLayer(level, layerInstance) == null) {
                        log.warning('Failed to resolve auto source layer for: ' + layerInstance.def.name);
                    }
                    fillAutoLayerData(level, layerInstance, tilemapLayerData, skipEmptyTiles);
                case Entities:
                    // Do not assign tiles
            }

            if (layerInstance.def.collides) {
                tilemapLayerData.collisionSource = switch layerInstance.def.type {
                    case Tiles | AutoLayer: TILES;
                    // The cells of a grid that draws nothing are the shapes themselves
                    case IntGrid: hasRules(layerInstance.def) ? TILES : VALUES;
                    case Entities: NONE;
                }
            }

            tilemapLayers.push(tilemapLayerData);
            layerInstance.ceramicLayer = tilemapLayerData;
            tilemapLayerData.levelLayer = layerInstance;

            k--;
        }

        // Tilesets must be ordered by first gid
        usedTilesets.sort((a, b) -> {
            return a.firstGid - b.firstGid;
        });

        tilemapData.tilesets = usedTilesets;
        tilemapData.layers = tilemapLayers;

        level.ceramicTilemap = tilemapData;
        tilemapData.level = level;

    }

    /** Whether a layer has a rule that can draw a tile. */
    static function hasRules(def:LevelLayerDef):Bool {

        if (def.autoRuleGroups == null) return false;
        for (i in 0...def.autoRuleGroups.length) {
            final rules = def.autoRuleGroups[i].rules;
            if (rules != null && rules.length > 0) return true;
        }
        return false;

    }

    /** Adds the Ceramic tileset of an image of a tileset to a list, at its place by first gid, when it is not there yet. */
    static function useTileset(usedTilesets:Array<Tileset>, image:LevelTilesetImage):Void {

        if (image == null || image.ceramicTileset == null)
            return;
        var used = image.ceramicTileset;
        var at = usedTilesets.length;
        for (i in 0...usedTilesets.length) {
            var other = usedTilesets[i];
            if (other == used)
                return;
            if (other.firstGid > used.firstGid && i < at)
                at = i;
        }
        usedTilesets.insert(at, used);

    }

    /**
     * Adds the Ceramic tilesets of the images the tiles of a layer are in: those of
     * the tiles put down by hand, and those of the tiles its rules gave.
     */
    static function useTilesetsOfTiles(usedTilesets:Array<Tileset>, layerInstance:LevelLayer):Void {

        var tileset = layerInstance.tileset;
        if (tileset == null)
            return;
        useTilesetsOfTileList(usedTilesets, tileset, layerInstance.gridTiles);
        useTilesetsOfTileList(usedTilesets, tileset, layerInstance.autoLayerTiles);

    }

    static function useTilesetsOfTileList(usedTilesets:Array<Tileset>, tileset:LevelTileset, levelTiles:Array<Int>):Void {

        if (levelTiles == null)
            return;
        var last:LevelTilesetImage = null;
        var i = 0;
        var end = levelTiles.length - 5;
        while (i < end) {
            var image = tileset.imageOfTile(levelTiles[i]);
            if (image != last) {
                useTileset(usedTilesets, image);
                last = image;
            }
            i += 7;
        }

    }

    static function resolveAutoSourceLayer(level:Level, layerInstance:LevelLayer):LevelLayer {

        if (layerInstance.def.autoSourceLayerDefUid == -1)
            return layerInstance;
        for (l in 0...level.layerInstances.length) {
            var aLayer = level.layerInstances[l];
            if (aLayer.def.uid == layerInstance.def.autoSourceLayerDefUid) {
                return aLayer;
            }
        }
        return null;

    }

    /**
     * Fills the tiles of a tile layer's `TilemapLayerData` from its current `gridTiles`.
     */
    static function fillTileLayerData(layerInstance:LevelLayer, tilemapLayerData:TilemapLayerData, skipEmptyTiles:Bool):Void {

        var tilesAlpha:Array<Float> = [];
        var tilesOffsetX:Array<Int> = [];
        var tilesOffsetY:Array<Int> = [];
        tilemapLayerData.tiles = convertLevelTiles(layerInstance.gridTiles, layerInstance.tileset, layerInstance.cWid, layerInstance.cHei, layerInstance.def.gridSize, tilesAlpha, tilesOffsetX, tilesOffsetY, skipEmptyTiles);
        tilemapLayerData.tilesAlpha = !allEqual(tilesAlpha, 1.0) ? tilesAlpha : null;
        tilemapLayerData.tilesOffsetX = !allEqual(tilesOffsetX, 0) ? tilesOffsetX : null;
        tilemapLayerData.tilesOffsetY = !allEqual(tilesOffsetY, 0) ? tilesOffsetY : null;

    }

    /**
     * Rebuilds the `TilemapLayerData` of a tile layer after its `gridTiles` changed.
     * Visuals displaying this data must then be marked dirty (`TilemapLayer.contentDirty`).
     */
    public static function refreshTileLayerData(layerInstance:LevelLayer, skipEmptyTiles:Bool = true):Void {

        if (layerInstance.ceramicLayer == null)
            return;
        // A tile may be in an image the tilemap of the level did not use yet
        if (layerInstance.level != null && layerInstance.level.ceramicTilemap != null)
            useTilesetsOfTiles(layerInstance.level.ceramicTilemap.tilesets, layerInstance);
        fillTileLayerData(layerInstance, layerInstance.ceramicLayer, skipEmptyTiles);

    }

    /**
     * Fills the tiles of an auto layer's `TilemapLayerData` from the IntGrid of its source layer
     * and from its current `autoLayerTiles`.
     */
    static function fillAutoLayerData(level:Level, layerInstance:LevelLayer, tilemapLayerData:TilemapLayerData, skipEmptyTiles:Bool):Void {

        var sourceLayer = resolveAutoSourceLayer(level, layerInstance);
        tilemapLayerData.tiles = sourceLayer != null && sourceLayer.intGrid != null ? [].concat(sourceLayer.intGrid) : null;

        var tilesAlpha:Array<Float> = [];
        var tilesOffsetX:Array<Int> = [];
        var tilesOffsetY:Array<Int> = [];
        tilemapLayerData.computedTiles = convertLevelTiles(layerInstance.autoLayerTiles, layerInstance.tileset, layerInstance.cWid, layerInstance.cHei, layerInstance.def.gridSize, tilesAlpha, tilesOffsetX, tilesOffsetY, skipEmptyTiles);
        tilemapLayerData.shouldRenderTiles = (tilemapLayerData.computedTiles != null);
        tilemapLayerData.computedTilesAlpha = !allEqual(tilesAlpha, 1.0) ? tilesAlpha : null;
        tilemapLayerData.computedTilesOffsetX = !allEqual(tilesOffsetX, 0) ? tilesOffsetX : null;
        tilemapLayerData.computedTilesOffsetY = !allEqual(tilesOffsetY, 0) ? tilesOffsetY : null;

    }

    /**
     * Rebuilds the `TilemapLayerData` of an auto layer after its `autoLayerTiles` or IntGrid changed
     * (see `LevelRuleRunner`). Visuals displaying this data must then be marked dirty.
     */
    public static function refreshAutoLayerData(layerInstance:LevelLayer, skipEmptyTiles:Bool = true):Void {

        if (layerInstance.ceramicLayer == null || layerInstance.level == null)
            return;
        // A rule may give a tile of an image the tilemap of the level did not use yet
        if (layerInstance.level.ceramicTilemap != null)
            useTilesetsOfTiles(layerInstance.level.ceramicTilemap.tilesets, layerInstance);
        fillAutoLayerData(layerInstance.level, layerInstance, layerInstance.ceramicLayer, skipEmptyTiles);

    }

    /**
     * Converts LDtk tile data to Ceramic tilemap tiles.
     *
     * LDtk stores tiles as flat arrays with [tileId, flipBits, x, y, srcX, srcY, alpha]
     * for each tile. This method converts that to Ceramic's TilemapTile format.
     *
     * Special handling:
     * - Stacks multiple tiles at the same position
     * - Optimizes opaque tiles by removing hidden tiles beneath
     * - Preserves tile offsets and alpha values
     *
     * @param levelTiles Raw tile data from LDtk (7 integers per tile)
     * @param tileset The tileset definition for GID mapping: a tile is a number of this
     *                tileset, and the image it is in gives its gid
     * @param cols Number of columns in the layer
     * @param rows Number of rows in the layer
     * @param gridSize The grid cell size in pixels
     * @param tilesAlpha Output array for tile alpha values
     * @param tilesOffsetX Output array for tile X offsets
     * @param tilesOffsetY Output array for tile Y offsets
     * @return Array of TilemapTile objects, or null if no tiles
     */
    static function convertLevelTiles(levelTiles:Array<Int>, tileset:LevelTileset, cols:Int, rows:Int, gridSize:Int, tilesAlpha:Array<Float>, tilesOffsetX:Array<Int>, tilesOffsetY:Array<Int>, skipEmptyTiles:Bool):Array<TilemapTile> {

        if (levelTiles == null || levelTiles.length == 0)
            return null;

        var result:Array<TilemapTile> = [];
        var i:Int = 0;
        var end:Int = levelTiles.length - 5;
        var numTiles:Int = cols * rows;
        var needsCleanup:Bool = false;

        // A tile that has a collision shape is kept whatever it draws: it collides
        var hasShapes:Bool = tileset != null && tileset.hasCollisions;

        for (n in 0...numTiles) {
            result[n] = 0;
            tilesAlpha[n] = 1.0;
            tilesOffsetX[n] = 0;
            tilesOffsetY[n] = 0;
        }

        while (i < end) {

            var tileId:Int = levelTiles[i];
            var flipBits:Int = levelTiles[i + 1];
            var col:Int = Math.round(levelTiles[i + 2] * 1.0 / gridSize);
            var row:Int = Math.round(levelTiles[i + 3] * 1.0 / gridSize);
            var offsetX:Int = levelTiles[i + 2] - col * gridSize;
            var offsetY:Int = levelTiles[i + 3] - row * gridSize;
            var alpha:Float = levelTiles[i + 6] * 1.0 / 4096.0;

            // The image the tile is in gives its gid: a tile that is in none draws nothing
            var image:LevelTilesetImage = tileset != null ? tileset.imageOfTile(tileId) : null;
            var tileInImage:Int = image != null ? tileset.tileInImage(tileId) : tileId;
            var firstGid:Int = image != null && image.ceramicTileset != null ? image.ceramicTileset.firstGid : 0;

            if (col >= 0 && col < cols && row >= 0 && row < rows) {
                // Some tiles generated by LDtk could be out of bounds,
                // that is why we check that the computed col & row
                // is within those bounds before proceeding

                var tile:TilemapTile = 0;
                tile.gid = (firstGid + tileInImage);
                tile.horizontalFlip = (flipBits & 1 != 0);
                tile.verticalFlip = (flipBits & 2 != 0);

                // A tile with no visible pixel renders nothing: don't store it, so it takes no
                // stacking slot and doesn't keep an opaque tile placed later from discarding what's behind
                // (so does a tile that is in no image of the tileset)
                var isEmpty = image == null || (skipEmptyTiles && (alpha <= 0 || image.isTileEmpty(tileInImage))
                    && !(hasShapes && tileset.collisionOfTile(tileId) != TileCollision.NONE));

                if (!isEmpty) {
                    var isOpaque = alpha == 1.0 && offsetX == 0 && offsetY == 0 && image.isTileOpaque(tileInImage);

                    var index = row * cols + col;
                    if (isOpaque) {
                        // Stacking opaque tile, so we can discard any tile behind that doesn't have offsets
                        while (result[index] != 0) {
                            if (tilesOffsetX[index] == 0 && tilesOffsetY[index] == 0
                                && !(hasShapes && tileset.collisionOfTile(tileset.tileOfGid(result[index].gid)) != TileCollision.NONE)) {
                                // Found tile without offsets, discard it and shift all tiles above it downwards
                                needsCleanup = true;
                                var indexTarget = index;
                                var indexSource = index + numTiles;
                                while (indexSource < result.length) {
                                    result[indexTarget] = result[indexSource];
                                    tilesOffsetX[indexTarget] = tilesOffsetX[indexSource];
                                    tilesOffsetY[indexTarget] = tilesOffsetY[indexSource];

                                    indexTarget = indexSource;
                                    indexSource += numTiles;
                                }
                                result[indexTarget] = 0;
                                tilesOffsetX[indexTarget] = 0;
                                tilesOffsetY[indexTarget] = 0;
                            } else {
                                // Found tile with offsets (or with a collision shape), leave it in and stack on top
                                index += numTiles;
                                if (index >= result.length) {
                                    var start:Int = result.length;
                                    var end:Int = start + numTiles;
                                    for (n in start...end) {
                                        result[n] = 0;
                                    }
                                }
                            }
                        }
                    }
                    else {
                        // Stacking translucent tile
                        while (result[index] != 0) {
                            index += numTiles;
                            if (index >= result.length) {
                                var start:Int = result.length;
                                var end:Int = start + numTiles;
                                for (n in start...end) {
                                    result[n] = 0;
                                }
                            }
                        }
                    }

                    result[index] = tile;
                    tilesAlpha[index] = alpha;
                    tilesOffsetX[index] = offsetX;
                    tilesOffsetY[index] = offsetY;
                }
            }

            i += 7;
        }

        // In case we stacked opaque tiles, we might need to remove unused space in array
        if (needsCleanup) {
            i = result.length - 1;
            var steps:Int = 0;

            while (i >= numTiles) {
                if (result[i] != 0) {
                    break;
                }
                steps++;
                if (steps == numTiles) {
                    steps = 0;
                    result.setArrayLength(i);
                }
                i--;
            }
        }

        return result;

    }

}

/**
 * Checks if all elements in an array are equal to a given value.
 * Used to optimize tilemap data by avoiding storing default values.
 * @param array The array to check
 * @param value The value to compare against
 * @return True if all elements equal the value
 */
@generic
function allEqual<T>(array:Array<T>, value:T): Bool {
    for (i in 0...array.length) {
        if (array[i] != value) {
            return false;
        }
    }
    return true;
}
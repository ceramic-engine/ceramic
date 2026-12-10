package ceramic;

import ceramic.Asset;
import ceramic.AssetOptions;
import ceramic.Assets;
import ceramic.ImageAsset;
import ceramic.ReadOnlyMap;
import ceramic.Shortcuts.*;
import ceramic.TextAsset;

using StringTools;

/**
 * Asset that loads a `.levels` file: the worlds and levels of a project,
 * with the tilemap data of each level and the textures of its tilesets.
 *
 * ```haxe
 * assets.add(Levels.WORLD_MAP);
 * assets.onceComplete(this, success -> {
 *     var levels = assets.levels(Levels.WORLD_MAP);
 *     var level = levels.worlds[0].levels[0];
 *     tilemap.tilemapData = level.ceramicTilemap;
 * });
 * ```
 *
 * The file is watched when hot reload is available: it is loaded again when it,
 * or one of its external level files, changes.
 */
class LevelsAsset extends Asset {

    /**
     * Fired when the pixel data of one or more tilesets changed.
     */
    @event function tilesetsPixelDataChange();

    function relayTilesetsPixelDataChange():Void {
        emitTilesetsPixelDataChange();
    }

    /**
     * The loaded data: worlds, levels, definitions.
     * `null` until the asset is loaded.
     */
    @observe public var levels:Levels = null;

    /**
     * External level files that were loaded with the main file,
     * tracked to load everything again when one of them changes.
     */
    var externalSources:Array<String> = null;

    /**
     * Shared by every levels asset: it holds no state between two files.
     */
    static var parser:LevelsParser = null;

/// Lifecycle

    override public function new(name:String, ?variant:String, ?options:AssetOptions) {

        super('levels', name, variant, options);
        handleTexturesDensityChange = false;

        assets = new Assets();

    }

    override public function load() {

        if (owner != null) {
            assets.inheritRuntimeAssetsFromAssets(owner);
            assets.loadMethod = owner.loadMethod;
            assets.scheduleMethod = owner.scheduleMethod;
            assets.delayBetweenXAssets = owner.delayBetweenXAssets;
        }

        status = LOADING;
        ceramic.App.app.logger.info('Load levels $path');

        // Use runtime assets if provided
        assets.runtimeAssets = runtimeAssets;

        if (parser == null) {
            parser = new LevelsParser();
        }

        loadLevels();

    }

    /**
     * Loads a texture from a source path, used by tileset loading.
     *
     * This method:
     * - Checks if the texture is already loaded
     * - Creates an ImageAsset if needed
     * - Configures the asset (e.g., for filtering)
     * - Shares loaded textures with the owner Assets instance
     * - Sets NEAREST filter by default (pixel-perfect for tilemaps)
     * 
     * @param source The relative path to the image file
     * @param configureAsset Optional callback to configure the ImageAsset
     * @param done Callback that receives the loaded texture (or null on failure)
     */
    function loadTextureFromSource(source:String, configureAsset:(asset:ImageAsset)->Void, done:(texture:Texture)->Void):Void {

        if (source != null) {
            var pathInfo = Assets.decodePath(Path.join([Path.directory(this.path), source]));

            // Check if asset is already available
            var texture = owner.texture(pathInfo.name);

            if (texture == null) {

                var asset = owner.imageAsset(pathInfo.name);

                if (asset != null) {

                    switch asset.status {
                        case NONE | LOADING:
                            asset.onceComplete(this, function(isSuccess) {
                                if (isSuccess) {
                                    var texture = owner.texture(asset.name);
                                    done(texture);
                                }
                                else {
                                    done(null);
                                }
                            });
                        case READY | BROKEN:
                            done(null);
                    }

                }
                else {

                    // Texture not already loaded, load it!

                    var asset = new ImageAsset(pathInfo.name);
                    if (configureAsset != null) {
                        configureAsset(asset);
                    }
                    asset.handleTexturesDensityChange = true;
                    asset.onDestroy(this, function(_) {
                        // Should we do some cleanup here?
                    });
                    assets.addAsset(asset);
                    assets.onceComplete(this, function(isSuccess) {
                        if (isSuccess) {
                            var texture = assets.texture(asset.name);

                            // NEAREST is usually preferred for tilemaps so use that by default,
                            // although it is still possible to set it to LINEAR manually after
                            texture.filter = NEAREST;

                            // Share this texture with owner `Assets` instance
                            // so that it can be reused later
                            owner.addAsset(asset);

                            done(texture);
                        }
                    });
                }
            }
            else {

                // Texture already loaded, use it :)
                done(texture);
            }
        }
        else {
            log.warning('Cannot load texture for source: $source');
        }

    }


/// levels

    /**
     * Loads the `.levels` file.
     * 
     * Handles:
     * 1. Loading the main .ldtk JSON file
     * 2. Loading external level files if the project uses them
     * 3. Parsing the levels data structure
     * 4. Loading tileset textures for all levels
     * 5. Generating TilemapData for each level
     * 
     * The `skip` option in AssetOptions can exclude specific levels from loading.
     */
    function loadLevels() {

        // Load ldtk asset
        //
        var textAsset = new TextAsset(path);
        var prevAsset = assets.addAsset(textAsset);
        textAsset.computePath(['levels'], false, runtimeAssets);

        // Remove previous json asset if different
        if (prevAsset != null) prevAsset.destroy();

        assets.onceComplete(this, function(success) {

            var rawLevelsData = textAsset.text;
            textAsset.destroy();

            if (rawLevelsData != null && rawLevelsData.length > 0) {

                var prevLevels = levels;
                levels = parser.parseLevels(rawLevelsData, loadExternalLevelData);

                if (levels == null) {
                    status = BROKEN;
                    ceramic.App.app.logger.error('Failed to load because of invalid levels data');
                    emitComplete(false);
                    return;
                }

                try {

                    var skip:Array<String> = null;
                    if (options != null && options.skip != null && options.skip is Array) {
                        skip = options.skip;
                    }

                    parser.loadTilemaps(levels, loadTextureFromSource, skip);

                    // Link the ldtk data to this asset so that
                    // destroying one will destroy the other
                    levels.asset = this;

                    // Relay tileset pixel data changes as an asset-level event. The previous
                    // data isn't destroyed on reload, so stop listening to it explicitly.
                    if (prevLevels != null) {
                        prevLevels.offTilesetsPixelDataChange(relayTilesetsPixelDataChange);
                    }
                    levels.onTilesetsPixelDataChange(this, relayTilesetsPixelDataChange);

                    // Run load of assets again to load textures
                    assets.onceComplete(this, function(isSuccess) {

                        if (isSuccess) {

                            // Textures are loaded: read them back once, then build level
                            // tilemaps so that tile filtering relies on actual pixels
                            if (!parser.computeTilesetsPixelData(levels)) {
                                status = BROKEN;
                                ceramic.App.app.logger.error('Failed to read tileset pixels of levels at path: $path');
                                emitComplete(false);
                                return;
                            }
                            parser.loadLevelTilemaps(levels);

                            // Success
                            status = READY;
                            emitComplete(true);
                            if (handleTexturesDensityChange) {
                                checkTexturesDensity();
                            }
                        }
                        else {
                            status = BROKEN;
                            ceramic.App.app.logger.error('Failed to load tileset textures at path: $path');
                            emitComplete(false);
                        }

                    });

                    assets.load(false);

                }
                catch (e:Dynamic) {
                    status = BROKEN;
                    ceramic.App.app.logger.error('Error when loading levelss: ' + e);
                    ceramic.App.app.logger.error('Failed to load levels data at path: $path');
                    emitComplete(false);
                }

            }
            else {
                status = BROKEN;
                ceramic.App.app.logger.error('Failed to load raw levels data at path: $path');
                emitComplete(false);
            }

        });

        assets.load();

    }

    /**
     * Loads an external levels level file (.ldtkl).
     * Used when levels projects are configured to save levels in separate files.
     * 
     * @param source The path to the external level file
     * @param callback Receives the raw level JSON data, or null on failure
     */
    function loadExternalLevelData(source:String, callback:(rawLevelData:String)->Void):Void {

        log.info('Load external levels level $source');

        // Load ldtk external level asset
        //
        var textAsset = new TextAsset(source);
        var prevAsset = assets.addAsset(textAsset);
        textAsset.computePath(['level'], false, runtimeAssets);

        if (externalSources == null)
            externalSources = [];
        if (!externalSources.contains(textAsset.path)) {
            externalSources.push(textAsset.path);
        }

        // Remove previous json asset if different
        if (prevAsset != null) prevAsset.destroy();

        assets.onceComplete(this, function(success) {

            var rawLevelsData = textAsset.text;
            textAsset.destroy();

            if (rawLevelsData != null && rawLevelsData.length > 0) {
                try {
                    callback(rawLevelsData);
                }
                catch (e:Dynamic) {
                    ceramic.App.app.logger.error('Error when loading external levels level: ' + e);
                    callback(null);
                }
            }
            else {
                ceramic.App.app.logger.error('Failed to load raw external levels level at path: $source');
                callback(null);
            }

        });

        assets.load();

    }



    /**
     * Handles texture density changes for responsive asset loading.
     * Called when the screen density changes (e.g., moving between displays).
     * 
     * @param newDensity The new texture density multiplier
     * @param prevDensity The previous texture density multiplier
     */
    override function texturesDensityDidChange(newDensity:Float, prevDensity:Float):Void {

        if (status == READY) {
            // Only check if the asset is already loaded.
            // If it is currently loading, it will check
            // at load end anyway.
            checkTexturesDensity();
        }

    }

    /**
     * Checks and updates textures for the current screen density.
     * Currently a no-op as tileset textures handle density changes themselves,
     * but kept for potential future use.
     */
    function checkTexturesDensity():Void {

        // This is called, but we don't need to do anything so far,
        // as tileset textures are already updating themselfes as needed

    }

    /**
     * Handles file change notifications for hot-reloading.
     * Automatically loads the levels again when:
     * - The main file changes
     * - Any external level files change (levels)
     * - Any referenced tileset files change
     * 
     * @param newFiles Map of current file paths to modification times
     * @param previousFiles Map of previous file paths to modification times
     */
    override function assetFilesDidChange(newFiles:ReadOnlyMap<String, Float>, previousFiles:ReadOnlyMap<String, Float>):Void {

        if (!app.backend.texts.supportsHotReloadPath() && !app.backend.textures.supportsHotReloadPath())
            return;

        var previousTime:Float = -1;
        if (previousFiles.exists(path)) {
            previousTime = previousFiles.get(path);
        }
        var newTime:Float = -1;
        if (newFiles.exists(path)) {
            newTime = newFiles.get(path);
        }

        if (newTime != previousTime) {
            log.info('Reload levels (file has changed)');
            externalSources = null;
            load();
        }
        else {

            if (externalSources != null) {
                for (i in 0...externalSources.length) {
                    var source = externalSources[i];

                    var previousTime:Float = -1;
                    if (previousFiles.exists(source)) {
                        previousTime = previousFiles.get(source);
                    }
                    var newTime:Float = -1;
                    if (newFiles.exists(source)) {
                        newTime = newFiles.get(source);
                    }

                    if (newTime != previousTime) {
                        log.info('Reload levels (external file has changed)');
                        externalSources = null;
                        load();
                        return;
                    }
                }
            }
        }

    }

    /**
     * Destroys the asset with its data, the objects created from it and its textures.
     */
    override function destroy():Void {

        super.destroy();

        if (levels != null) {
            levels.destroy();
            levels = null;
        }

    }

}

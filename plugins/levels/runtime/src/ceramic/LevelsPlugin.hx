package ceramic;

import ceramic.App;
import ceramic.AssetId;
import ceramic.AssetOptions;
import ceramic.Assets;
import ceramic.Either;
import ceramic.Shortcuts.*;

using StringTools;

/**
 * Plugin that loads `.levels` files: the worlds and levels of a project.
 *
 * It registers the `levels` asset kind, and adds its loading functions to
 * `Assets`:
 *
 * ```haxe
 * assets.addLevels('worldMap');
 * assets.onceComplete(this, success -> {
 *     var levels = assets.levels('worldMap');
 * });
 * ```
 */
@:access(ceramic.App)
class LevelsPlugin {

    /**
     * Called by the plugin system at startup: registers the `levels` asset kind.
     */
    static function pluginInit() {

        App.oncePreInit(function() {

            log.info('Init levels plugin');

            Assets.addAssetKind('levels', _addLevels, ['levels'], false, ['ceramic.Levels']);

        });

    }

/// Asset extensions

    private static function _addLevels(assets:Assets, name:String, variant:String, options:AssetOptions):Void {
        addLevels(assets, name, variant, options);
    }

    /**
     * Adds a levels asset to load, from the `.levels` file with the given name.
     * @param assets The assets manager
     * @param name The name of the file, without its extension
     * @param variant Optional variant suffix for the file
     * @param options Optional loading options. `skip` (an array of level
     *                identifiers) leaves some levels out.
     */
    public static function addLevels(assets:Assets, name:String, ?variant:String, ?options:AssetOptions):Void {

        if (name.startsWith('levels:')) name = name.substr(7);

        assets.addAsset(new LevelsAsset(name, variant, options));

    }

    /**
     * Makes sure a levels asset is loaded, loading it if needed.
     * @param done Receives the loaded asset, or `null` if loading failed
     */
    public static function ensureLevels(assets:Assets, name:Either<String,AssetId<String>>, ?variant:String, ?options:AssetOptions, done:LevelsAsset->Void):Void {

        if (!name.startsWith('levels:')) name = 'levels:' + name;

        assets.ensure(cast name, variant, options, function(asset) {
            done(Std.isOfType(asset, LevelsAsset) ? cast asset : null);
        });

    }

    /**
     * The data of a loaded levels asset: its worlds, its levels, its definitions.
     * `null` if the asset is not found or not loaded.
     */
    public static function levels(assets:Assets, name:Either<String,AssetId<String>>, ?variant:String):Levels {

        var asset = levelsAsset(assets, name, variant);
        if (asset == null) return null;
        return asset.levels;

    }

    /**
     * The levels asset with the given name, looked for in this assets
     * manager then in its parents. `null` if there is none.
     */
    @:access(ceramic.Assets)
    public static function levelsAsset(assets:Assets, name:Either<String,AssetId<String>>, ?variant:String):LevelsAsset {

        var nameStr:String = cast name;
        if (nameStr.startsWith('levels:')) nameStr = nameStr.substr(7);
        if (variant != null) nameStr += ':' + variant;

        if (!assets.assetsByKindAndName.exists('levels')) return assets.parent != null ? levelsAsset(assets.parent, name, variant) : null;
        var asset:LevelsAsset = cast assets.assetsByKindAndName.get('levels').get(nameStr);
        if (asset == null) return assets.parent != null ? levelsAsset(assets.parent, name, variant) : null;
        return asset;

    }

}

package ceramic;

import ceramic.Shortcuts.*;
import haxe.Json;

using StringTools;

/**
 * Asset type for loading the audio mixer of a project (a `.mixer` file).
 *
 * Once loaded, the mixer sets up the busses, their filters, the parameters
 * and the snapshots on `audio`. Destroying the asset removes them.
 *
 * ```haxe
 * assets.add(Mixers.MAIN);
 * assets.onceComplete(this, success -> {
 *     audio.snapshot(Snapshots.PAUSED).apply();
 * });
 * assets.load();
 * ```
 *
 * With hot reload (see `Assets.watchDirectory()`), the file is read again
 * when it changes on disk and what is playing follows at once.
 *
 * @see AudioMixer
 */
class AudioMixerAsset extends Asset {

    /**
     * The loaded mixer. `null` until the asset is ready. The same mixer is
     * kept when the file is loaded again: watch `mixer.revision` to react
     * to a change of its content.
     */
    @observe public var mixer:AudioMixer = null;

    override public function new(name:String, ?variant:String, ?options:AssetOptions #if ceramic_debug_entity_allocs , ?pos:haxe.PosInfos #end) {

        super('mixer', name, variant, options #if ceramic_debug_entity_allocs , pos #end);

    }

    override public function load() {

        status = LOADING;

        if (path == null) {
            log.warning('Cannot load audio mixer asset if path is undefined.');
            status = BROKEN;
            emitComplete(false);
            return;
        }

        // Add reload count if any
        var backendPath = path;
        var realPath = Assets.realAssetPath(backendPath, runtimeAssets);
        var assetReloadedCount = Assets.getReloadCount(realPath);
        if (app.backend.texts.supportsHotReloadPath() && assetReloadedCount > 0) {
            realPath += '?hot=' + assetReloadedCount;
            backendPath += '?hot=' + assetReloadedCount;
        }

        var loadOptions:AssetOptions = {};
        if (owner != null) {
            loadOptions.immediate = owner.immediate;
            loadOptions.loadMethod = owner.loadMethod;
        }

        log.info('Load audio mixer $backendPath');
        app.backend.texts.load(realPath, loadOptions, function(text) {

            if (destroyed) return;

            if (text == null) {
                status = BROKEN;
                log.error('Failed to load audio mixer at path: $path');
                emitComplete(false);
                return;
            }

            var data:Dynamic = null;
            try {
                data = Json.parse(text);
            }
            catch (e:Dynamic) {
                status = BROKEN;
                log.error('Failed to parse audio mixer at path: $path');
                emitComplete(false);
                return;
            }

            var loadedMixer = this.mixer;
            final isNew = loadedMixer == null;
            if (isNew) {
                loadedMixer = new AudioMixer(name);
                loadedMixer.asset = this;
            }

            loadedMixer.apply(data);

            if (isNew) this.mixer = loadedMixer;

            status = READY;
            emitComplete(true);

        });

    }

    override function assetFilesDidChange(newFiles:ReadOnlyMap<String, Float>, previousFiles:ReadOnlyMap<String, Float>):Void {

        if (!app.backend.texts.supportsHotReloadPath())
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
            log.info('Reload audio mixer (file has changed)');
            load();
        }

    }

    override function destroy():Void {

        super.destroy();

        if (mixer != null) {
            final toDestroy = mixer;
            mixer = null;
            toDestroy.asset = null;
            toDestroy.destroy();
        }

    }

}

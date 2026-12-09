package ceramic;

import ceramic.Shortcuts.*;
import haxe.Json;

using StringTools;

/**
 * Asset type for loading a bank of audio events (a `.audio` file).
 *
 * Loading the asset loads the file, then every sound its events can play.
 * The sounds are always loaded in memory, never streamed: an event may need
 * to start several of them together or to loop on a part of one. Destroying
 * the asset frees the bank and its sounds.
 *
 * ```haxe
 * assets.add(Banks.PLAYER);
 * assets.onceComplete(this, success -> {
 *     audio.play(Banks.PLAYER.FOOTSTEP);
 * });
 * assets.load();
 * ```
 *
 * With hot reload (see `Assets.watchDirectory()`), the file is read again
 * when it changes on disk: events keep their identity and take their new
 * settings, and sounds that play take the new volume, pitch and pan.
 *
 * @see AudioBank
 * @see AudioEvent
 */
class AudioBankAsset extends Asset {

    /**
     * The loaded bank. `null` until the asset is ready. The same bank is
     * kept when the file is loaded again: watch `bank.revision` to react to
     * a change of its content.
     */
    @observe public var bank:AudioBank = null;

    override public function new(name:String, ?variant:String, ?options:AssetOptions #if ceramic_debug_entity_allocs , ?pos:haxe.PosInfos #end) {

        super('bank', name, variant, options #if ceramic_debug_entity_allocs , pos #end);

        // The sounds of the bank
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

        if (path == null) {
            log.warning('Cannot load audio bank asset if path is undefined.');
            status = BROKEN;
            emitComplete(false);
            return;
        }

        assets.runtimeAssets = runtimeAssets;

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

        log.info('Load audio bank $backendPath');
        app.backend.texts.load(realPath, loadOptions, function(text) {

            if (destroyed) return;

            if (text == null) {
                status = BROKEN;
                log.error('Failed to load audio bank at path: $path');
                emitComplete(false);
                return;
            }

            var data:Dynamic = null;
            try {
                data = Json.parse(text);
            }
            catch (e:Dynamic) {
                status = BROKEN;
                log.error('Failed to parse audio bank at path: $path');
                emitComplete(false);
                return;
            }

            var loadedBank = this.bank;
            final isNew = loadedBank == null;
            if (isNew) {
                loadedBank = new AudioBank(name);
                loadedBank.asset = this;
                loadedBank.assets = assets;
            }

            // The sounds of the new content are loaded before the events change,
            // so an event never refers to a sound that is not there yet
            final wanted = AudioBank.soundNamesOfData(data);

            final wantedByName = new Map<String, Bool>();
            for (i in 0...wanted.length) {
                final soundName = wanted[i];
                wantedByName.set(soundName, true);
                if (assets.soundAsset(soundName) == null) {
                    assets.addSound(soundName, null, { stream: false });
                }
            }

            assets.onceComplete(this, function(success) {

                if (destroyed) return;

                loadedBank.apply(data);

                // Sounds no event plays anymore
                var unused:Array<Asset> = null;
                for (asset in assets) {
                    if (asset.kind == 'sound' && !wantedByName.exists(asset.name)) {
                        if (unused == null) unused = [];
                        unused.push(asset);
                    }
                }
                if (unused != null) {
                    for (i in 0...unused.length) unused[i].destroy();
                }

                if (isNew) this.bank = loadedBank;

                if (!success) {
                    log.warning('Audio bank $path: some of its sounds could not be loaded');
                }

                status = READY;
                emitComplete(true);

            });

            assets.load(false);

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
            log.info('Reload audio bank (file has changed)');
            load();
        }

        // The sounds of the bank are not watched by themselves: the change is passed on
        if (assets != null) {
            for (asset in assets) {
                @:privateAccess asset.assetFilesDidChange(newFiles, previousFiles);
            }
        }

    }

    override function destroy():Void {

        super.destroy();

        if (bank != null) {
            final toDestroy = bank;
            bank = null;
            toDestroy.asset = null;
            toDestroy.destroy();
        }

    }

}

package ceramic;

import ceramic.Path;
import ceramic.Shortcuts.*;
import loreline.Loreline;
import loreline.Node;

using StringTools;

/**
 * Asset class for loading and managing Loreline script files.
 *
 * Loreline is a scripting language for narrative content, dialogue trees,
 * and interactive storytelling. This asset type handles:
 * - Loading Loreline script files (.lor, .loreline)
 * - Parsing scripts with import resolution
 * - Hot-reloading when script files change
 * - Managing script dependencies
 * - Loading the translations of a script
 *
 * Example usage:
 * ```haxe
 * assets.add('loreline:dialogue/intro');
 * assets.onceComplete(this, success -> {
 *     var script = assets.loreline('dialogue/intro');
 *     // Use the parsed Loreline script
 * });
 * ```
 *
 * The option `locale` also loads the translations of the script in that language, from the
 * files Loreline expects next to it (`intro.fr.lor` for `intro.lor`, and the same for each
 * script it imports). With a variant, several languages can be loaded side by side:
 * ```haxe
 * assets.add('loreline:dialogue/intro');
 * assets.add('loreline:dialogue/intro', 'fr', { locale: 'fr' });
 * assets.onceComplete(this, success -> {
 *     var asset = assets.lorelineAsset('dialogue/intro', 'fr');
 *     Loreline.play(asset.lorelineScript, say, choose, finish, null, { translations: asset.translations });
 * });
 * ```
 *
 * @see loreline.Loreline
 */
class LorelineAsset extends Asset {

/// Properties

    /**
     * The parsed Loreline script object.
     * Contains the dialogue nodes, conditions, and flow logic.
     * Observable to track when the script is loaded or reloaded.
     */
    @observe public var lorelineScript:loreline.Script = null;

    /**
     * The translations of the script in the language of the option `locale`, to give to the
     * interpreter (`options.translations`). It is `null` without that option.
     * Observable to track when they are loaded or reloaded.
     */
    @observe public var translations:Map<String, NStringLiteral> = null;

    /**
     * List of file paths used by this script: the ones it imports, and its translations.
     * Used for hot-reload detection of dependencies.
     */
    var importedFiles:Array<String> = null;

/// Lifecycle

    override public function new(name:String, ?variant:String, ?options:AssetOptions #if ceramic_debug_entity_allocs , ?pos:haxe.PosInfos #end) {

        super('loreline', name, variant, options #if ceramic_debug_entity_allocs , pos #end);
        handleTexturesDensityChange = false; // Not relevant

        assets = new Assets();

    }

    override public function load() {

        if (owner != null) {
            assets.inheritRuntimeAssetsFromAssets(owner);
            assets.loadMethod = owner.loadMethod;
            assets.scheduleMethod = owner.scheduleMethod;
            assets.delayBetweenXAssets = owner.delayBetweenXAssets;
        }

        // Reset imported file list
        importedFiles = [];

        // Create array of assets to destroy after load
        var toDestroy:Array<Asset> = [];
        for (asset in assets) {
            toDestroy.push(asset);
        }

        // Load loreline data
        status = LOADING;

        if (path == null) {
            log.warning('Cannot load loreline asset if path is undefined.');
            status = BROKEN;
            emitComplete(false);
            return;
        }

        // Here, actual path is just path
        var actualPath = path;

        log.info('Load loreline $actualPath');

        // Use runtime assets if provided
        assets.runtimeAssets = runtimeAssets;

        var asset = new TextAsset(name);
        asset.handleTexturesDensityChange = false;
        assets.addAsset(asset);

        // Must be assigned after addAsset(), otherwise
        // it will fail when hot reload/runtime assets is used
        asset.path = actualPath;

        assets.onceComplete(this, function(success) {

            var text = asset.text;
            var relativeLorelinePath = Path.directory(actualPath);
            if (relativeLorelinePath == '') relativeLorelinePath = '.';

            if (text != null) {

                try {

                    Loreline.parse(
                        text, actualPath,
                        (importPath, importCallback) -> {
                            loadImported(assets, importPath, importCallback);
                        },
                        script -> {

                            if (script != null) {
                                loadTranslations(script, (success, translations) -> {

                                    // Text asset not needed anymore
                                    toDestroy.push(asset);

                                    // Destroy unused assets
                                    for (asset in toDestroy) {
                                        asset.destroy();
                                    }

                                    if (success) {
                                        // Assign script
                                        this.translations = translations;
                                        this.lorelineScript = script;
                                        status = READY;
                                    }
                                    else {
                                        status = BROKEN;
                                    }
                                    emitComplete(success);

                                });
                            }
                            else {
                                // With a callback, parse() reports its errors here
                                // and keeps them in Loreline.lastError()
                                status = BROKEN;
                                log.error('Failed to decode loreline data at path: $path' + errorDetails(Loreline.lastError()));
                                emitComplete(false);
                            }
                        }
                    );

                } catch (e:Dynamic) {
                    status = BROKEN;
                    log.error('Failed to decode loreline data at path: $path' + errorDetails(e));
                    emitComplete(false);
                }
            }
            else {
                status = BROKEN;
                log.error('Failed to load loreline data at path: $path');
                emitComplete(false);
            }
        });

        assets.load();

    }

    /**
     * Loads the translations of the script, if the option `locale` asks for them.
     * @param script The parsed script
     * @param done Called with the translations, or `null` when there is no `locale`
     */
    function loadTranslations(script:loreline.Script, done:(success:Bool, translations:Map<String, NStringLiteral>)->Void):Void {

        final locale:String = options != null ? options.locale : null;
        if (locale == null) {
            done(true, null);
            return;
        }

        final asked:Array<String> = [];
        var found = false;

        Loreline.loadLocale(locale, script, path, (translationPath, translationCallback) -> {
            asked.push(translationPath);
            if (fileExists(translationPath)) {
                found = true;
                loadImported(assets, translationPath, translationCallback);
            }
            else {
                // Not a failure: a script may import files that have nothing to translate.
                // It is still watched, to be loaded once it is there
                importedFiles.push(translationPath);
                translationCallback(null);
            }
        }, translations -> {
            if (translations == null) {
                log.error('Failed to load the translations ($locale) of loreline script: $path' + errorDetails(Loreline.lastError()));
                done(false, null);
                return;
            }
            if (!found) {
                log.warning('No translation ($locale) found for loreline script: $path (looked for: ' + asked.join(', ') + ')');
            }
            done(true, translations);
        });

    }

    /**
     * Whether a file is among the assets, to not ask for one that is missing.
     */
    function fileExists(path:String):Bool {

        if (Path.isAbsolute(path)) {
            #if (sys || node || nodejs || hxnodejs)
            return Files.exists(path);
            #else
            return true;
            #end
        }

        final all = runtimeAssets != null ? runtimeAssets.getLists().all : Assets.all;
        return all.contains(path);

    }

    /**
     * Loads an imported Loreline file referenced by the main script.
     * @param assets The assets instance to use for loading
     * @param importPath Path to the imported file
     * @param importCallback Callback with the loaded text content
     */
    function loadImported(assets:Assets, importPath:String, importCallback:(data:String)->Void) {

        importedFiles.push(importPath);

        final asset = new TextAsset(importPath);
        asset.path = importPath;
        assets.addAsset(asset);
        asset.onceComplete(this, success -> {
            try {
                if (success) {
                    importCallback(asset.text);
                }
                else {
                    importCallback(null);
                }
            }
            catch (e:Dynamic) {
                status = BROKEN;
                log.error('Failed to import loreline file: $importPath' + errorDetails(e));
                emitComplete(false);
            }
            asset.destroy();
        });
        assets.load();

    }

    /**
     * Formats a Loreline error (message, file and position) to append to a log message.
     * @param error A `loreline.Error`, any other thrown value, or null
     * @return The details, prefixed with ` (`, or an empty string if there is no error
     */
    static function errorDetails(error:Dynamic):String {

        if (error == null)
            return '';

        if (Std.isOfType(error, loreline.Error)) {
            var lorelineError:loreline.Error = error;
            var details = lorelineError.toString();
            if (lorelineError.filePath != null)
                details = lorelineError.filePath + ': ' + details;
            return ' (' + details + ')';
        }

        return ' (' + Std.string(error) + ')';

    }

    /**
     * Handles file change detection for hot-reloading.
     * Monitors the main script file, any imported files and the translations.
     * Triggers a reload when any monitored file changes.
     */
    override function assetFilesDidChange(newFiles:ReadOnlyMap<String, Float>, previousFiles:ReadOnlyMap<String, Float>):Void {

        if (!app.backend.texts.supportsHotReloadPath())
            return;

        var toCheck = [path].concat(importedFiles != null ? importedFiles : []);
        var shouldReload = false;

        for (filePath in toCheck) {

            var previousTime:Float = -1;
            if (previousFiles.exists(filePath)) {
                previousTime = previousFiles.get(filePath);
            }

            var newTime:Float = -1;
            if (newFiles.exists(filePath)) {
                newTime = newFiles.get(filePath);
            }

            if (newTime != previousTime) {
                shouldReload = true;
                break;
            }
        }

        if (shouldReload) {
            log.info('Reload loreline (file has changed)');
            load();
        }

    }

    override function destroy():Void {

        super.destroy();

        if (lorelineScript != null) {
            lorelineScript = null;
        }

        translations = null;

    }

}

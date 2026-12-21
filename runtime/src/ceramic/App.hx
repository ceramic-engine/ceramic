package ceramic;

import backend.Backend;
import ceramic.Assets;
import ceramic.BitmapFont;
import ceramic.CollectionEntry;
import ceramic.ConvertField;
import ceramic.Platform;
import ceramic.Settings;
import ceramic.Shortcuts.*;
import ceramic.Texture;
import haxe.CallStack;
import tracker.Tracker;

using ceramic.Extensions;
#if hxtelemetry
import hxtelemetry.HxTelemetry;
#end

#if clay_sdl
import clay.sdl.SDL;
#end

#if (web && clay)
import backend.ElectronRunner;
#end

#if (!ceramic_cppia_host && !ceramic_no_bind_assets)
import assets.AllAssets;
#end


/**
 * `App` class is the root instance of any ceramic app.
 *
 * App serves as the main entry point and lifecycle manager for Ceramic applications.
 * It handles initialization, update loops, rendering, and provides global access to
 * core systems and settings.
 *
 * Key responsibilities:
 * - Application lifecycle management (ready, update, draw)
 * - Default asset loading and management
 * - Screen and audio system initialization
 * - Settings and persistent data management
 * - Error handling and crash reporting
 * - Background/foreground state transitions
 *
 * The App instance is a singleton accessible via `app` static property or
 * through the `ceramic.Shortcuts.app` convenience reference.
 *
 * @see Screen
 * @see Audio
 * @see Settings
 * @see Scene
 */
#if !macro
@:build(ceramic.macros.AppMacro.build())
#end
@:allow(ceramic.Visual)
@:allow(ceramic.Screen)
@:allow(ceramic.Window)
@:allow(ceramic.Entity)
@:allow(ceramic.Timer)
#if lua
@dynamicEvents
@:dce
#end
class App extends Entity {

/// Shared instances

    /**
     * Shared `App` instance singleton.
     */
    public static var app(get,null):App;
    static inline function get_app():App { return app; }

/// Events

    /**
     * Fired when the app is ready
     * and the game logic can be started.
     */
    @event function ready();

    /**
     * Fired as many times as there are frames per seconds.
     * It is in sync with screen FPS but used for everything that needs
     * to get updated depending on time (ceramic.Timer relies on it).
     * Use this event to update your contents before they get drawn again.
     * @param delta The elapsed delta time since last frame
     */
    @event function update(delta:Float);

    /**
     * Fired right before update event and
     * can be used when you want to run garantee your code
     * will be run before regular update event.
     * @param delta The elapsed delta time since last frame
     */
    @event function preUpdate(delta:Float);

    /**
     * Fired right after update event and
     * can be used when you want to run garantee your code
     * will be run after regular update event.
     * @param delta The elapsed delta time since last frame
     */
    @event function postUpdate(delta:Float);

    /**
     * Fired right before default assets are being loaded.
     * @param assets
     *      The `Assets` instance used to load default assets.
     *      If you add custom assets to this instance, they will be loaded as well.
     */
    @event function defaultAssetsLoad(assets:Assets);

    /**
     * Fired when the app hits an critical (uncaught) error.
     * Can be used to perform custom crash reporting.
     * If this even is handled, app exit should be performed by the event handler.
     * @param error The error
     * @param stack The stack trace of the error
     */
    @event function criticalError(error:Dynamic, stack:Array<StackItem>);

    /**
     * Fired when the app will enter background state.
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function beginEnterBackground();

    /**
     * Fired when the app did finish entering background state.
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function finishEnterBackground();

    /**
     * Fired when the app will enter foreground state.
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function beginEnterForeground();

    /**
     * Fired when the app did finish entering foreground state.
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function finishEnterForeground();

    /**
     * Fired right before sorting all visuals.
     * Visual are sorted at each frame depending on their properties:
     * depth, texture, blending, shader...
     */
    @event function beginSortVisuals();

    /**
     * Fired right after all visuals have been sort.
     */
    @event function finishSortVisuals();

    /**
     * Fired right before drawing phase of visuals.
     */
    @event function beginDraw();

    /**
     * Fired right after drawing phase of visuals.
     */
    @event function finishDraw();

    /**
     * Fired when visual rendering begins inside the Renderer.
     * This fires after beginRender() but before visuals are processed.
     */
    @event function beginRenderVisuals();

    /**
     * Fired when visual rendering ends but before endRender() submits to GPU.
     * Use this for low-level rendering that must be included in the current frame
     * but should appear on top of all ceramic visuals.
     */
    @event function endRenderVisuals();

    /**
     * Fired if the app is running low on memory.
     * (not be implemented by all platforms/targets).
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function lowMemory();

    /**
     * Fired when the app terminates.
     *
     * CAUTION: Can execute outside main thread!
     */
    @event @synchronized function terminate();

    /**
     * Files were dropped on a window of the app, or handed to the app by the
     * system: on macOS, a file or a folder opened with the app from the
     * Finder ("Open With"), dropped on its Dock icon or given with
     * `open -a App path`, when the app starts or while it runs.
     *
     * Desktop only (Windows, Mac, Linux), and on the web inside Electron for
     * what is dropped on a window. What the system hands over before the app
     * is ready is told right after `ready`.
     *
     * Where files dropped on a window were dropped is told just before by
     * `filesDroppedAt`, and their drag over the window by `filesDragEnter`,
     * `filesDragMove` and `filesDragLeave`.
     *
     * @param paths The absolute paths of the files and folders
     * @param window The window opened with `createWindow()` they were dropped
     *               on, `null` when it is the main window or no window at all
     */
    @event function filesDropped(paths:Array<String>, window:Window);

    /**
     * Files dragged from outside the app entered a window. Then
     * `filesDragMove` while they move over it, and either `filesDragLeave`,
     * or `filesDroppedAt` then `filesDropped` when they are dropped on it.
     *
     * Desktop only (Windows, Mac, Linux), and on the web inside Electron.
     *
     * @param x The pointer, in the coordinates of the pointer of that window:
     *          those of the screen (`screen.pointerX`) for the main window,
     *          those of its mouse events for a window opened with `createWindow()`
     * @param y The pointer (see `x`)
     * @param count How many files are dragged, or -1 when it is only known
     *              at the drop (native builds, and browsers that do not tell it)
     * @param window The window opened with `createWindow()`, `null` for the main window
     */
    @event function filesDragEnter(x:Float, y:Float, count:Int, window:Window);

    /**
     * Files dragged over a window moved (see `filesDragEnter`).
     *
     * @param x The pointer, in the coordinates of the pointer of that window
     * @param y The pointer
     * @param window The window opened with `createWindow()`, `null` for the main window
     */
    @event function filesDragMove(x:Float, y:Float, window:Window);

    /**
     * Files dragged over a window left it, or their drag was cancelled,
     * without being dropped on it (see `filesDragEnter`).
     *
     * @param window The window opened with `createWindow()`, `null` for the main window
     */
    @event function filesDragLeave(window:Window);

    /**
     * Files were dropped on a window at a position: emitted right before
     * `filesDropped`, which gets the same files. Ends the drag that
     * `filesDragEnter` started. Not emitted for files the system hands over
     * with no window (those only have `filesDropped`).
     *
     * @param paths The absolute paths of the files and folders
     * @param x Where they were dropped, in the coordinates of the pointer of that window (see `filesDragEnter`)
     * @param y Where they were dropped
     * @param window The window opened with `createWindow()`, `null` for the main window
     */
    @event function filesDroppedAt(paths:Array<String>, x:Float, y:Float, window:Window);

/// Immediate update system

    /**
     * Array of callbacks to be executed immediately before the next frame.
     * These callbacks are guaranteed to run before visual updates and rendering.
     */
    var immediateCallbacks:Array<Void->Void> = [];

    /**
     * Current capacity of immediate callbacks array to optimize array operations
     */
    var immediateCallbacksCapacity:Int = 0;

    /**
     * Current number of pending immediate callbacks
     */
    var immediateCallbacksLen:Int = 0;

    /**
     * Array of callbacks to be executed after all immediate callbacks are done
     */
    var postFlushImmediateCallbacks:Array<Void->Void> = [];

    /**
     * Current capacity of post flush immediate callbacks array
     */
    var postFlushImmediateCallbacksCapacity:Int = 0;

    /**
     * Current number of pending post flush immediate callbacks
     */
    var postFlushImmediateCallbacksLen:Int = 0;

#if ceramic_use_component_initializers
    /**
     * Map of component initializers used to create components from serialized data
     */
    public var componentInitializers:Map<String,Array<Dynamic>->Component> = new Map();
#end

#if hxtelemetry
    var hxt:HxTelemetry;
#end

    @:noCompletion public var loaders:Array<(done:()->Void)->Void> = [];

    /**
     * Schedule immediate callback that is garanteed to be executed before the next time frame
     * (before elements are drawn onto screen)
     * @param owner Owner of this callback, allowing to cancel callback if owner is destroyed
     * @param handleImmediate The callback to execute
     */
    extern inline overload public function onceImmediate(owner:tracker.Owner, handleImmediate:Void->Void #if ceramic_debug_immediate , ?pos:haxe.PosInfos #end):Void {

        _onceImmediateWithOwner(owner, handleImmediate #if ceramic_debug_immediate , pos #end);

    }

    /**
     * Schedule immediate callback that is garanteed to be executed before the next time frame
     * (before elements are drawn onto screen)
     * @param handleImmediate The callback to execute
     */
    extern inline overload public function onceImmediate(handleImmediate:Void->Void #if ceramic_debug_immediate , ?pos:haxe.PosInfos #end):Void {

        _onceImmediate(handleImmediate #if ceramic_debug_immediate , pos #end);

    }

    function _onceImmediateWithOwner(owner:tracker.Owner, handleImmediate:Void->Void #if ceramic_debug_immediate , ?pos:haxe.PosInfos #end):Void {

        // Same as scheduling `() -> if (owner == null || !owner.destroyed) handleImmediate()`,
        // without allocating a closure on every call
        _onceImmediate(ImmediateCall.get(owner, handleImmediate).callDyn #if ceramic_debug_immediate , pos #end);

    }

    function _onceImmediate(handleImmediate:Void->Void #if ceramic_debug_immediate , ?pos:haxe.PosInfos #end):Void {

        if (handleImmediate == null) {
            throw 'Immediate callback should not be null!';
        }

        #if ceramic_debug_immediate
        immediateCallbacks[immediateCallbacksLen++] = function() {
            haxe.Log.trace('immediate flush', pos);
            handleImmediate();
        };
        #else
        if (immediateCallbacksLen < immediateCallbacksCapacity) {
            immediateCallbacks.unsafeSet(immediateCallbacksLen, handleImmediate);
            immediateCallbacksLen++;
        }
        else {
            immediateCallbacks[immediateCallbacksLen++] = handleImmediate;
            immediateCallbacksCapacity++;
        }
        #end

    }

    /**
     * Schedule callback that is garanteed to be executed when no immediate callback are pending anymore.
     * @param owner Owner of this callback, allowing to cancel callback if owner is destroyed
     * @param handlePostFlushImmediate The callback to execute
     * @param defer if `true` (default), will box this call into an immediate callback
     */
    extern inline overload public function oncePostFlushImmediate(owner:tracker.Owner, handlePostFlushImmediate:Void->Void, defer:Bool = true):Void {

        _oncePostFlushImmediateWithOwner(owner, handlePostFlushImmediate, defer);

    }

    /**
     * Schedule callback that is garanteed to be executed when no immediate callback are pending anymore.
     * @param handlePostFlushImmediate The callback to execute
     * @param defer if `true` (default), will box this call into an immediate callback
     */
    extern inline overload public function oncePostFlushImmediate(handlePostFlushImmediate:Void->Void, defer:Bool = true):Void {

        _oncePostFlushImmediate(handlePostFlushImmediate, defer);

    }

    function _oncePostFlushImmediateWithOwner(owner:tracker.Owner, handlePostFlushImmediate:Void->Void, defer:Bool):Void {

        // Same as `_oncePostFlushImmediate(() -> if (owner == null || !owner.destroyed) handlePostFlushImmediate(), defer)`,
        // without allocating a closure on every call
        var call = ImmediateCall.get(owner, handlePostFlushImmediate);
        if (defer) {
            app.onceImmediate(call.deferDyn);
        }
        else {
            _oncePostFlushImmediate(call.callDyn, false);
        }

    }

    /**
     * Schedule callback that is garanteed to be executed when no immediate callback are pending anymore.
     * @param handlePostFlushImmediate The callback to execute
     * @param defer if `true` (default), will box this call into an immediate callback
     */
    function _oncePostFlushImmediate(handlePostFlushImmediate:Void->Void, defer:Bool):Void {

        if (!defer) {
            if (immediateCallbacksLen == 0) {
                handlePostFlushImmediate();
            }
            else {

                if (postFlushImmediateCallbacksLen < postFlushImmediateCallbacksCapacity) {
                    postFlushImmediateCallbacks.unsafeSet(postFlushImmediateCallbacksLen, handlePostFlushImmediate);
                    postFlushImmediateCallbacksLen++;
                }
                else {
                    postFlushImmediateCallbacks[postFlushImmediateCallbacksLen++] = handlePostFlushImmediate;
                    postFlushImmediateCallbacksCapacity++;
                }
            }
        }
        else {
            // Same as scheduling `() -> oncePostFlushImmediate(handlePostFlushImmediate, false)`
            // as an immediate callback, without allocating a closure on every call
            app.onceImmediate(ImmediateCall.get(null, handlePostFlushImmediate).deferDyn);
        }

    }

    /**
     * Execute and flush every awaiting immediate callback, including the ones that
     * could have been added with `onceImmediate()` after executing the existing callbacks.
     * @return `true` if anything was flushed
     */
    public function flushImmediate():Bool {

        var didFlush = false;

        // Immediate callbacks
        while (immediateCallbacksLen > 0) {

            didFlush = true;

            var pool = ArrayPool.pool(immediateCallbacksLen);
            var callbacks = pool.get();
            var len = immediateCallbacksLen;
            immediateCallbacksLen = 0;

            for (i in 0...len) {
                callbacks.set(i, immediateCallbacks.unsafeGet(i));
                immediateCallbacks.unsafeSet(i, null);
            }

            for (i in 0...len) {
                var cb:Dynamic = callbacks.get(i);
                cb();
            }

            pool.release(callbacks);

        }

        // Post flush immediate callbacks
        if (postFlushImmediateCallbacksLen > 0) {

            var pool = ArrayPool.pool(postFlushImmediateCallbacksLen);
            var callbacks = pool.get();
            var len = postFlushImmediateCallbacksLen;
            postFlushImmediateCallbacksLen = 0;

            for (i in 0...len) {
                callbacks.set(i, postFlushImmediateCallbacks.unsafeGet(i));
                postFlushImmediateCallbacks.unsafeSet(i, null);
            }

            for (i in 0...len) {
                var cb:Dynamic = callbacks.get(i);
                cb();
            }

            pool.release(callbacks);

        }

        return didFlush;

    }

    /**
     * Extended updates system that allows scheduling callbacks after X update frames.
     * Provides a pooled handler system to efficiently manage delayed callbacks.
     */
    var _xUpdatesHandlersPool:Pool<AppXUpdatesHandler> = new Pool<AppXUpdatesHandler>();

    /**
     * Active handlers for the extended updates system
     */
    var _xUpdatesHandlers:Array<AppXUpdatesHandler> = [];

    /**
     * Temporary array to store callbacks that need to be called immediately
     */
    var _xUpdatesToCallNow:Array<Void->Void> = [];

    /**
     * Schedule a callback to be executed after a specific number of update frames.
     * @param owner The owner of this callback (the callback is skipped if the owner is destroyed)
     * @param numUpdates Number of update frames to wait before executing the callback
     * @param callback The function to execute after numUpdates frames
     */
    public function onceXUpdates(owner:tracker.Owner, numUpdates:Int, callback:Void->Void):Void {

        var handler = _xUpdatesHandlersPool.get();
        if (handler == null)
            handler = new AppXUpdatesHandler();
        handler.owner = owner;
        handler.numUpdates = numUpdates;
        handler.callback = callback;
        var didAdd = false;
        for (i in 0..._xUpdatesHandlers.length) {
            var existing = _xUpdatesHandlers.unsafeGet(i);
            if (existing == null) {
                _xUpdatesHandlers.unsafeSet(i, handler);
                didAdd = true;
                break;
            }
        }
        if (!didAdd) {
            _xUpdatesHandlers.push(handler);
        }

    }

    /**
     * Remove a previously scheduled extended update callback
     * @param callback The callback to remove
     */
    public function offXUpdates(callback:Void->Void):Void {

        var needsClean = false;
        for (i in 0..._xUpdatesHandlers.length) {
            var handler = _xUpdatesHandlers.unsafeGet(i);
            if (Utils.functionEquals(handler.callback, callback)) {
                handler.reset();
                _xUpdatesHandlersPool.recycle(handler);
                _xUpdatesHandlers.unsafeSet(i, null);
                needsClean = true;
            }
        }

        if (needsClean) {
            cleanXUpdatesNullValues();
        }

    }

    /**
     * Internal method to handle execution of extended update callbacks
     */
    function tickOnceXUpdates():Void {

        var numToCall = 0;
        var needsClean = false;
        for (i in 0..._xUpdatesHandlers.length) {
            var handler = _xUpdatesHandlers.unsafeGet(i);
            if (handler != null) {
                handler.numUpdates--;
                if (handler.numUpdates <= 0) {
                    var owner = handler.owner;
                    if (owner == null || !owner.destroyed) {
                        _xUpdatesToCallNow[numToCall] = handler.callback;
                        numToCall++;
                    }
                    _xUpdatesHandlers.unsafeSet(i, null);
                    needsClean = true;
                }
            }
        }

        if (numToCall > 0) {
            // Like a timer (render on demand)
            requestCallbackRender();
            for (i in 0...numToCall) {
                var callback = _xUpdatesToCallNow.unsafeGet(i);
                _xUpdatesToCallNow.unsafeSet(i, null);
                callback();
            }
        }

        if (needsClean) {
            cleanXUpdatesNullValues();
        }

    }

    function cleanXUpdatesNullValues():Void {

        var i = 0;
        var gap = 0;
        var len = _xUpdatesHandlers.length;
        while (i < len) {

            do {

                var handler = _xUpdatesHandlers.unsafeGet(i);
                if (handler == null) {
                    i++;
                    gap++;
                }
                else {
                    break;
                }

            }
            while (i < len);

            if (gap != 0 && i < len) {
                var key = i - gap;
                _xUpdatesHandlers.unsafeSet(key, _xUpdatesHandlers.unsafeGet(i));
            }

            i++;
        }

        // Reduce array size
        _xUpdatesHandlers.setArrayLength(len - gap);

    }

    /**
     * `true` if the app is currently running its update phase.
     */
    public var inUpdate(default,null):Bool = false;

/// Static pre-init code (used to add plugins)

    static var preInitCallbacks:Array<Void->Void>;
    static function oncePreInit(handle:Void->Void):Void {
        if (preInitCallbacks == null) preInitCallbacks = [];
        preInitCallbacks.push(handle);
    }

/// Properties

    /**
     * Preferred locales of the user, as BCP 47 language tags (`fr-FR`,
     * `en`), most wanted first: the list of the system on native builds
     * (`SDL_GetPreferredLocales`), `navigator.languages` on the web. Empty
     * where the platform does not tell (headless, Unity for now). Read from
     * the system at each call: available once the backend is ready.
     */
    public var systemLocales(get,never):Array<String>;
    function get_systemLocales():Array<String> {
        return backend.info.systemLocales();
    }

    /**
     * Computed fps of the app. Read only.
     * Value is automatically computed from last second of frame updates.
     */
    public var computedFps(get,never):Int;
    inline function get_computedFps():Int {
        return _computeFps.fps;
    }
    var _computeFps = new ComputeFps();

    /**
     * Current frame number
     */
    public var frame(default,null):Int = 0;

    /**
     * Current frame delta time (never above `settings.maxDelta`)
     */
    public var delta(default,null):Float;

    /**
     * Current frame real delta time (the actual elapsed time since last frame update)
     */
    public var realDelta(default,null):Float;

    /**
     * Backend instance
     */
    public var backend(default,null):Backend;

    /**
     * Screen instance
     */
    public var screen(default,null):Screen;

    #if plugin_audio
    /**
     * Audio instance
     */
    public var audio(default,null):Audio;
    #end

    /**
     * App settings
     */
    public var settings(default,null):Settings;

    /**
     * Systems are objects to structure app work/phases and update cycle
     */
    public var systems(default,null):Systems;

    /**
     * Logger. Used by log shortcut
     */
    public var logger(default,null):Logger = new Logger();

    /**
     * Visuals (ordered)
     * The list of **mounted** visuals: the ones being updated, rendered and hit-tested
     * (see `Visual.mounted`). This list is ordered and updated at every frame.
     * In between, it could contain destroyed or unmounted visuals as they
     * are removed only at the end of the frame for performance reasons.
     */
    public var visuals(default,null):Array<Visual> = [];

    /**
     * Every existing visual, mounted or not. Only meant for tooling that must reach
     * visuals kept aside (asset hot-reload, debugging); the app itself works on `visuals`.
     */
    public var allVisuals(default,null):Array<Visual> = [];

    /**
     * Pending visuals: visuals that have been mounted this frame
     * but were not added to the `visuals` list yet
     */
    public var pendingVisuals(default,null):Array<Visual> = [];

    /**
     * Visuals that have been unmounted or destroyed this frame
     * but were not removed from the `visuals` list yet
     */
    public var destroyedVisuals(default,null):Array<Visual> = [];

    /**
     * `true` when a visual was destroyed this frame and `allVisuals` needs compaction.
     */
    var allVisualsDirty:Bool = false;

    /**
     * All groups of entities in this app
     */
    public var groups(default,null):Array<Group<Entity>> = [];

    /**
     * Shared instance of `Input`
     */
    public var input(default,null):Input;

    /**
     * All active render textures in this app
     */
    public var renderTextures(default,null):Array<RenderTexture> = [];

    /**
     * App level assets. Used to load default assets (font, texture, shader)
     * required to make ceramic work properly.
     */
    public var assets(default,null):Assets;

    /**
     * Default textured shader.
     * This is the shader used for any visual (quad or mesh) that don't have a custom shader assigned.
     */
    public var defaultTexturedShader(default,null):Shader = null;

    /**
     * Default white texture.
     * When a quad or mesh doesn't have a texture assigned, it will use the default white texture
     * instead to render as plain flat coloured object. This means that the same default shader
     * is used and everything can be batched together (textured & non-textured in the same batch).
     */
    public var defaultWhiteTexture(default,null):Texture = null;

    /**
     * Default font used by `Text` instances.
     */
    public var defaultFont(default,null):BitmapFont = null;

    /**
     * Project directory. May be null depending on the platform.
     */
    public var projectDir:String = null;

    /**
     * App level persistent data.
     * This is a simple key-value store ready to be used.
     * Don't forget to call `persistent.save()` to apply changes permanently.
     */
    public var persistent(default,null):PersistentData = null;

    /**
     * Shared text input manager. Usually not used directly as is.
     * You might want to use `EditText` component instead.
     */
    public var textInput(default,null):TextInput = null;

/// Field converters

    /**
     * Converters are used to transform field data in `Fragment` instances.
     * This map is matching a type (as string, like `"Array<Float>"`) with an instance
     * of a `ConvertField` subclass.
     */
    public var converters:Map<String,ConvertField<Dynamic,Dynamic>> = new Map();

    /**
     * Converters a field asks for by name, whatever its type, with
     * `@field({ convert: 'spine-slots' })`. Registered under that name by
     * what provides them (a plugin, the project). A field that names one
     * is given its value by it instead of by the converter of its type.
     */
    public var namedConverters:Map<String,ConvertField<Dynamic,Dynamic>> = new Map();

    /**
     * All active timelines in this app.
     */
    public var timelines:Timelines = new Timelines();

#if plugin_arcade

    /**
     * Shared arcade system.
     * (arcade plugin)
     */
    @:plugin('arcade')
    public var arcade:ArcadeSystem = null;

#end

#if plugin_nape

    /**
     * Shared nape system.
     * (nape plugin)
     */
    @:plugin('nape')
    public var nape:NapeSystem = null;

#end

    /**
     * Shared scene system.
     */
    @lazy public var scenes:SceneSystem = SceneSystem.shared;

/// Internal

    var hierarchyDirty:Bool = false;

    var visualsContentDirty:Bool = false;

    #if sys
    /** Event loop of the main thread, and the arrays it uses to run due events, kept between frames */
    var threadEvents:sys.thread.EventLoop = null;
    var threadEventsRegular:Array<Dynamic> = [];
    var threadEventsOneTime:Array<Dynamic> = [];

    /**
     * Runs the due events of the main thread event loop (`sys.thread.Thread.current().events`),
     * like `EventLoop.progress()`, which allocates two arrays and a result object on every call.
     * The arrays are emptied by the event loop after use.
     */
    inline function progressThreadEvents():Void {
        if (threadEvents == null)
            threadEvents = sys.thread.Thread.current().events;
        @:privateAccess threadEvents.__progress(Sys.time(), cast threadEventsRegular, cast threadEventsOneTime);
    }
    #end

    /**
     * List of functions that will be called and purged when update iteration begins.
     * Useful to run some specific code once exactly before update event is sent.
     */
    var beginUpdateCallbacks:Array<Void->Void> = [];

    /**
     * How many of the `beginUpdateCallbacks` request a render themselves if they need
     * one, with `settings.renderOnDemand` (the flush of the due timers): any other
     * callback requests one.
     */
    var quietBeginUpdateCallbacks:Int = 0;

    var disposedEntities:Array<Entity> = [];

/// Render on demand

    /**
     * Whether a render was requested since the last drawn frame (see `requestRender()`).
     * Only decides anything when `settings.renderOnDemand` is `true`.
     */
    @:noCompletion public var renderRequested:Bool = true;

    /**
     * `true` if the last frame was not drawn: `settings.renderOnDemand` is `true` and
     * nothing requested a render. Backends read it to know that nothing must be presented.
     */
    public var renderSkipped(default,null):Bool = false;

    /**
     * The entities holding a continuous render request (see `requestContinuousRender()`).
     */
    var continuousRenderOwners:Array<Entity> = [];

    #if ceramic_verify_render_on_demand
    /**
     * Debug check of the skipped frames (define `ceramic_verify_render_on_demand`).
     */
    @:noCompletion public var renderOnDemandVerifier:RenderOnDemandVerifier = new RenderOnDemandVerifier();
    #end

#if (cppia || ceramic_cppia_host)
    @:noCompletion public var initSettings:InitSettings;
#end

    @:noCompletion public var numBlockingDefaultScroll:Int = 0;

/// Public initializer

    @:noCompletion
    public static function init():InitSettings {

#if cpp
        untyped __global__.__hxcpp_set_critical_error_handler(function(message:String) throw message);
#end

#if clay_sdl
        SDL.setLCNumericCLocale();
#end

#if (!ceramic_cppia_host && !ceramic_no_bind_assets)
        AllAssets.bind();
#end

        new App();
        var initSettings = new InitSettings(app.settings);
#if ceramic_cppia_host
        app.initSettings = initSettings;
#end
        return initSettings;

    }

/// Lifecycle

    function new() {

        super();

        app = this;

#if hxtelemetry
        var cfg = new hxtelemetry.HxTelemetry.Config();
        cfg.allocations = true;
        hxt = new HxTelemetry(cfg);
#end

        // Initialize plugins
        // (resolved from `plugin_*` defines)
        ceramic.macros.PluginsMacro.initPlugins();

        Runner.init();

        Tracker.backend = new TrackerBackend();

        // Models saved with `tracker.SaveModel.autoSaveAsKey` write their last state
        // when the app terminates
        onTerminate(this, flushTrackerSaves);

        settings = new Settings();

        // Default the window title to the app display name from ceramic.yml
        // when provided (the project can still override `settings.title`)
        var infoDisplayName:String = Reflect.field(info, 'displayName');
        if (infoDisplayName != null && infoDisplayName.length > 0) {
            settings.title = infoDisplayName;
        }

        screen = new Screen();
        #if plugin_audio
        audio = new Audio();
        #end
        input = new Input();
        systems = new Systems();

        assets = new Assets();

        backend = new Backend();
        backend.onceReady(this, backendReady);
        backend.init(this);

    }

    /**
     * Writes the last state of the auto saved tracker models when the app
     * terminates. The terminate event can come from another thread on some
     * platforms: models are only read from the main thread, so nothing is
     * done there.
     */
    function flushTrackerSaves():Void {

        if (!Runner.currentIsMainThread()) return;

        try {
            if (!Tracker.backend.flushSaves()) {
                log.warning('Some tracker saves were still being written when the app terminated');
            }
        }
        catch (e:Dynamic) {
            log.error('Failed to save tracker models on terminate: ' + e);
        }

    }

/// Windows

    /**
     * The windows opened with `createWindow()` and not closed yet, in the
     * order they were opened. The main window is not one of them: it is
     * handled by `screen` and `settings`, as in an app that has no other
     * window.
     */
    public var windows(get, never):ReadOnlyArray<Window>;
    inline function get_windows():ReadOnlyArray<Window> {
        return _windows;
    }

    var _windows:Array<Window> = [];

    /**
     * Whether backend events of windows are listened to (done when the first
     * window is created).
     */
    var windowEventsBound:Bool = false;

    /**
     * Whether the app can open more windows than the main one (see
     * `createWindow()`): `true` on desktop (Windows, Mac, Linux) and on the
     * web inside Electron, `false` in a browser, on mobile, with the headless
     * backend and in Unity.
     */
    public var supportsMultipleWindows(get, never):Bool;
    function get_supportsMultipleWindows():Bool {
        return backend != null && backend.windows.supportsMultipleWindows();
    }

    /**
     * The window opened with `createWindow()` that has the keyboard focus of
     * the system, or `null` when the main window has it, or no window of the
     * app. Keyboard and text input are global to the app (`app.input`,
     * `app.textInput`): this tells which window the keys are typed in, and
     * the text input of the system (IME, composition) follows that window.
     * Updated at the start of a frame, right before `window.focusChange`.
     */
    public var focusedWindow(default, null):Window = null;

    /**
     * Whether a request of the user to close the main window quits the app
     * (the default). When `false`, the request is only told with
     * `screen.onWindowCloseRequest()` and the app decides: hide the main
     * window (`screen.hideWindow()`), quit (`app.quit()`), or ignore it.
     *
     * For apps whose windows are equals. On native desktop builds this only
     * holds while another window is open: closing the only window of an app
     * always quits it. On the web, closing the page ends the app whatever
     * this says.
     */
    public var quitOnMainWindowClose(default, set):Bool = true;
    function set_quitOnMainWindowClose(quitOnMainWindowClose:Bool):Bool {
        if (this.quitOnMainWindowClose == quitOnMainWindowClose) return quitOnMainWindowClose;
        this.quitOnMainWindowClose = quitOnMainWindowClose;
        if (backendIsReady) {
            backend.windows.setQuitOnMainWindowClose(quitOnMainWindowClose);
        }
        return quitOnMainWindowClose;
    }

    var backendIsReady:Bool = false;

    /** The files dropped before `ready` was emitted (`null` once it was). */
    var filesDroppedBeforeReady:Array<{windowId:Int, paths:Array<String>}> = [];

    /**
     * Makes this app a single instance: while it runs, launching it again
     * does not start another one. The new process hands its arguments to
     * the running instance and quits, and the running instance is told with
     * `onLaunch`.
     *
     * ```haxe
     * // In the constructor of the project, before any window exists
     * if (!app.singleInstance((args, cwd) -> openProjects(args, cwd))) {
     *     // Another instance runs and got the arguments of this one
     *     #if sys Sys.exit(0); #end
     * }
     * ```
     *
     * On native desktop builds (Windows, Mac, Linux) the instance is the one
     * of the storage directory of the app. It can be called as soon as the
     * project is created (its constructor): the sooner the better, since a
     * second process lives until then (once the app is ready, quit with
     * `app.quit()`).
     *
     * On the web inside Electron (Ceramic runner), the runner is asked to be
     * a single instance and remembers it: from the next launch on, a second
     * process quits before it opens any window, so this never answers
     * `false` there, except the very first time, when another instance was
     * started before the runner knew.
     *
     * Elsewhere (mobile, a page in a browser, headless, Unity) nothing is
     * done and `true` is returned.
     *
     * @param onLaunch Called on the main thread when the app is launched
     *                 again while it runs, with the arguments of that launch
     *                 and the working directory it was started from. Calling
     *                 `singleInstance()` again replaces it.
     * @return `false` when another instance is running: it was handed the
     *         arguments of this process, which should quit
     */
    public function singleInstance(onLaunch:(args:Array<String>, cwd:String)->Void):Bool {

        #if (cpp && (mac || windows || linux) && !(ios || tvos || android))

        var directory:String = null;
        #if clay_sdl
        // (the same folder as `backend.info.storageDirectory()`, which cannot tell before the backend is ready)
        final clayApp = clay.Clay.app;
        if (clayApp != null) {
            directory = SDL.getPrefPath(
                clay.StorageNames.prefOrg(clayApp.appId, clayApp.appStorageName),
                clay.StorageNames.prefApp(clayApp.appId, clayApp.appStorageName)
            );
        }
        #else
        if (backendIsReady) directory = backend.info.storageDirectory();
        #end
        if (directory == null) {
            log.warning('app.singleInstance(): no storage directory, the app runs without it');
            return true;
        }

        var cwd:String = null;
        #if clay_sdl
        cwd = clay.sdl.SDLRuntime.launchCwd;
        #end
        if (cwd == null) cwd = Sys.getCwd();

        return SingleInstance.acquire(directory, Sys.args(), cwd, function(args, cwd) {
            // (called from the thread that listens to the launches)
            Runner.runInMain(function() {
                onLaunch(args, cwd);
            });
        });

        #elseif (web && clay)

        final runner:Dynamic = ElectronRunner.electronRunner;
        if (runner == null || runner.setSingleInstance == null || runner.onLaunchArguments == null)
            return true;

        runner.onLaunchArguments(function(args:Array<String>, cwd:String) {
            final copy:Array<String> = [];
            if (args != null) {
                for (i in 0...args.length) copy.push(Std.string(args[i]));
            }
            Runner.runInMain(function() {
                onLaunch(copy, cwd != null ? cwd : '');
            });
        });
        return runner.setSingleInstance(true) != false;

        #else

        return true;

        #end

    }

    /**
     * Opens a window of the system, besides the main one.
     *
     * ```haxe
     * var window = app.createWindow({ title: 'Tools', width: 320, height: 240 });
     * if (window != null) {
     *     window.add(someVisual);
     * }
     * ```
     *
     * @param options How the window is created (see `WindowOptions`)
     * @return The window, or `null` where windows cannot be opened (see
     *         `supportsMultipleWindows`) or if the system refused to open it.
     *         Always `null` before the app is ready.
     */
    public function createWindow(options:WindowOptions):Window {

        if (!backendIsReady || !backend.windows.supportsMultipleWindows())
            return null;

        if (options == null) options = {};

        final id = backend.windows.create(options);
        if (id == -1)
            return null;

        bindBackendWindowEvents();

        final window = new Window(id, options);
        _windows.push(window);
        requestRender();

        return window;

    }

    /**
     * Where the pointer is on the desktop, in desktop coordinates (the unit
     * of `settings.windowX` and of `window.x`), whatever window it is over.
     *
     * @param result A point to fill and return (a new one when not given)
     * @return The position, or `null` where the system does not tell
     *         (Wayland, web in a browser, mobile, headless)
     */
    public function globalMousePosition(?result:Point):Point {

        if (backend.windows.getGlobalMousePosition(_globalMouseValues)) {
            if (result == null) result = new Point();
            result.x = _globalMouseValues[0];
            result.y = _globalMouseValues[1];
            return result;
        }
        return null;

    }

    var _globalMouseValues:Array<Float> = [0, 0];

    /**
     * Keeps the mouse events coming to the window that has the pointer down
     * while the pointer is outside of every window of the app (a drag that
     * leaves its window). Call it with `true` when the drag starts and with
     * `false` when it ends.
     *
     * @return `false` where the system cannot
     */
    public function captureMouse(enabled:Bool):Bool {

        return backend.windows.captureMouse(enabled);

    }

    /**
     * The window of the app that is under a point of the desktop (desktop
     * coordinates, as `globalMousePosition()`), the one in front when several
     * are: `screen` for the main window, a `Window` for another one, `null`
     * when no window of the app is there (or where the system does not tell
     * where the windows are).
     *
     * ```haxe
     * var target = app.windowAtGlobalPoint(point.x, point.y);
     * if (target == screen) {
     *     // The main window
     * }
     * else if (target != null) {
     *     var window:Window = cast target;
     * }
     * ```
     */
    public function windowAtGlobalPoint(x:Float, y:Float):RenderTarget {

        final id = backend.windows.windowAtGlobalPoint(x, y);
        if (id == -1) return null;
        if (id == backend.windows.mainWindowId()) return screen;
        return windowById(id);

    }

    /**
     * The displays of the desktop, each with the area an app can use on it
     * (desktop coordinates) and its scale. Empty where the system does not
     * tell (web in a browser, mobile, headless).
     */
    public function displays():Array<DisplayInfo> {

        final values:Array<Float> = [];
        final count = backend.windows.getDisplays(values);
        final result:Array<DisplayInfo> = [];
        for (i in 0...count) {
            final n = i * 5;
            if (n + 4 >= values.length) break;
            result.push({
                x: values[n],
                y: values[n + 1],
                width: values[n + 2],
                height: values[n + 3],
                scale: values[n + 4]
            });
        }
        return result;

    }

    /**
     * The window with the given backend id, if any.
     */
    /** A position of files dragged over a window (in its logical points) in the coordinates of its pointer: those of the screen for the main window. */
    inline function dragX(window:Window, x:Float, y:Float):Float {
        return window == null ? screen.screenXOf(x, y) : x;
    }

    inline function dragY(window:Window, x:Float, y:Float):Float {
        return window == null ? screen.screenYOf(x, y) : y;
    }

    function windowById(id:Int):Window {

        for (i in 0..._windows.length) {
            final window = _windows.unsafeGet(i);
            if (window.windowId == id) return window;
        }
        return null;

    }

    /**
     * Called by a window that is being destroyed.
     */
    function windowDestroyed(window:Window):Void {

        _windows.remove(window);
        if (focusedWindow == window) focusedWindow = null;
        if (Screen.eventWindow == window) Screen.eventWindow = null;
        requestRender();

    }

    /**
     * Listens to the events of the windows from the backend. Size changes
     * are handled at once, the rest is queued and replayed at the next
     * update, in order with the input events.
     */
    function bindBackendWindowEvents():Void {

        if (windowEventsBound) return;
        windowEventsBound = true;

        final windows = backend.windows;

        windows.onResize(this, function(windowId) {
            final window = windowById(windowId);
            if (window != null) window.syncSize(true);
        });
        windows.onMove(this, function(windowId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.syncPosition(true);
            });
        });
        windows.onStateChange(this, function(windowId) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) {
                    window.syncState(true);
                    window.syncSize(true);
                }
            });
        });
        windows.onFocusChange(this, function(windowId, focused) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) {
                    if (focused) {
                        focusedWindow = window;
                    }
                    else if (focusedWindow == window) {
                        focusedWindow = null;
                    }
                    window.backendFocusChange(focused);
                }
            });
        });
        windows.onCloseRequest(this, function(windowId) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendCloseRequest();
            });
        });
        windows.onMouseDown(this, function(windowId, buttonId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseDown(buttonId, x, y);
            });
        });
        windows.onMouseUp(this, function(windowId, buttonId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseUp(buttonId, x, y);
            });
        });
        windows.onMouseMove(this, function(windowId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseMove(x, y);
            });
        });
        windows.onMouseWheel(this, function(windowId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseWheel(x, y);
            });
        });
        windows.onMouseScroll(this, function(windowId, deltaX, deltaY, unit, phase) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseScroll(deltaX, deltaY, unit, phase);
            });
        });
        windows.onMouseLeave(this, function(windowId) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                if (window != null) window.backendMouseLeave();
            });
        });

    }

    /**
     * Called at every update while windows are open: follows their size and
     * density (an event can be missed, and the density changes with no event
     * on some systems) and the pointer over state of their visuals.
     */
    function updateWindows():Void {

        // (an event of a window that threw may have left it set)
        Screen.eventWindow = null;

        var i = 0;
        while (i < _windows.length) {
            final window = _windows.unsafeGet(i);
            window.syncSize(true);
            if (!window.destroyed) window.updatePointerOverState();
            i++;
        }

    }

    /**
     * Called after the visuals of a frame were drawn, while windows are
     * open: each window that is on the desktop gets its texture drawn.
     */
    function presentWindows():Void {

        final backendWindows = backend.windows;
        var presented = false;
        for (i in 0..._windows.length) {
            final window = _windows.unsafeGet(i);
            if (window.presentable()) {
                var texture:RenderTexture = window.content;
                if (texture == null || texture.destroyed) {
                    // Its own texture, if something was rendered into it during this
                    // frame: a texture no visual is drawn into keeps what it had
                    texture = window._renderTexture;
                    if (texture != null && !texture._usedInRendering) texture = null;
                }
                backendWindows.present(window.windowId, texture, window.background, window.transparent);
                presented = true;
            }
        }
        if (presented) backendWindows.endPresent();

    }

    /**
     * Quit the application.
     * Works on desktop (windows, mac, linux), unity.
     * Can also work on web by closing the window if **electron** plugin is enabled
     * and the app is running via electron instead of a regular browser.
     */
    public function quit() {

        Platform.quit();

    }

    /**
     * When backend is ready, initialize core systems and load default assets.
     * Steps:
     * 1. Initialize persistent data and text input
     * 2. Bind settings
     * 3. Run pre-init callbacks
     * 4. Initialize field converters and collections
     * 5. Load default shaders, fonts and textures
     */
    function backendReady():Void {

        backend.onUpdate(this, updatePreReady);

#if clay_sdl
        SDL.setLCNumericCLocale();
#end

        // Init persistent data (that relies on backend)
        persistent = new PersistentData('app');

        // Init text input manager
        textInput = new TextInput();

        // Bind settings
        bindSettings();

        // Notify screen
        screen.backendReady();

        #if plugin_audio
        // Notify audio
        audio.backendReady();
        #end

        // Main window close requests (only told when `quitOnMainWindowClose` is false)
        backendIsReady = true;
        if (!quitOnMainWindowClose) {
            backend.windows.setQuitOnMainWindowClose(false);
        }
        backend.windows.onMainCloseRequest(this, function() {
            // (nothing at all is queued for an app that quits when its main window closes)
            if (quitOnMainWindowClose) return;
            beginUpdateCallbacks.push(function() {
                if (!quitOnMainWindowClose) screen.emitWindowCloseRequest();
            });
        });

        #if (clay && (web || ((mac || windows || linux) && !(ios || tvos || android))))
        // Files dropped on a window or handed over by the system
        backend.windows.onFilesDropped(this, function(windowId, paths) {
            if (filesDroppedBeforeReady != null) {
                // (the app could not listen yet: told after `ready`)
                filesDroppedBeforeReady.push({ windowId: windowId, paths: paths });
                return;
            }
            beginUpdateCallbacks.push(function() {
                emitFilesDropped(paths, windowById(windowId));
            });
        });
        // Files dragged over a window, and where they are dropped
        backend.windows.onFilesDragEnter(this, function(windowId, x, y, count) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                emitFilesDragEnter(dragX(window, x, y), dragY(window, x, y), count, window);
            });
        });
        backend.windows.onFilesDragMove(this, function(windowId, x, y) {
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                emitFilesDragMove(dragX(window, x, y), dragY(window, x, y), window);
            });
        });
        backend.windows.onFilesDragLeave(this, function(windowId) {
            beginUpdateCallbacks.push(function() {
                emitFilesDragLeave(windowById(windowId));
            });
        });
        backend.windows.onFilesDroppedAt(this, function(windowId, paths, x, y) {
            if (filesDroppedBeforeReady != null) return;
            beginUpdateCallbacks.push(function() {
                final window = windowById(windowId);
                emitFilesDroppedAt(paths, dragX(window, x, y), dragY(window, x, y), window);
            });
        });
        #end

        // Listen to the backend's keyboard and gamepad events from now on: the backend may
        // emit some before the app is ready (a gamepad connected at startup is reported on
        // the first update), and they must not be lost. Each one is queued and replayed
        // at the next update, as before.
        bindBackendInputEvents();

        // Run pre-init callbacks
        if (preInitCallbacks != null) {
            for (callback in [].concat(preInitCallbacks)) {
                callback();
            }
            preInitCallbacks = null;
        }

        // Init field converters
        initFieldConverters();

        // Init collections
        if (settings.collections != null) {
            initCollections(settings.collections(), settings.appInfo);
        }

#if plugin_arcade
        arcade = new ArcadeSystem();
#end

#if plugin_nape
        nape = new NapeSystem();
#end

        // Load default assets
        //

        // Default shaders (need to load these first because font loading needs MSDF shader)
        assets.add(settings.defaultShader);
        assets.add(shaders.Msdf);

#if unity
        assets.add('shader:stencil');
#end

#if !ceramic_no_pixel_art_shader
        // Pixel art shader
        assets.add(shaders.PixelArt);
#end

        assets.onceComplete(this, function(success) {
            // Default font
            assets.add(settings.defaultFont);

            // Default textures
            assets.add('image:white');

            assets.onceComplete(this, function(success) {

                if (success) {

                    // Get default asset instances now that they are loaded
                    defaultFont = assets.font(settings.defaultFont);
                    defaultWhiteTexture = assets.texture('image:white');
                    defaultTexturedShader = assets.shader(settings.defaultShader);

                    logger.success('Default assets loaded.');
                    assetsLoaded();
                } else {
                    log.error('Failed to load default assets.');
                }

            });

            // Allow to load more default assets
            emitDefaultAssetsLoad(assets);

            assets.load();
            assets.immediate.flush();
            flushImmediate();

        });

        assets.load();
        assets.immediate.flush();
        flushImmediate();

    }

    /**
     * Bind app settings to their corresponding backend implementations.
     * Currently handles FPS target synchronization.
     */
    function bindSettings():Void {

        settings.onTargetFpsChange(this, function(targetFps, prevTargetFps) {
            #if debug log.info('Setting targetFps=$targetFps'); #end
            app.backend.setTargetFps(targetFps);
        });

        app.backend.setTargetFps(settings.targetFps);

    }

    /**
     * Initialize all field converters used to transform field data in Fragment instances.
     * Registers default converters for common types like:
     * - Textures, Fonts, Colors
     * - Maps and Arrays
     */
    function initFieldConverters():Void {

        converters.set('ceramic.Texture', new ConvertTexture());
        converters.set('ceramic.BitmapFont', new ConvertFont());
        converters.set('ceramic.FragmentData', new ConvertFragmentData());
        converters.set('ceramic.Color', new ConvertColor());
        converters.set('ceramic.Blending', new ConvertBlending());
        converters.set('Map<String,String>', new ConvertMap<String>());
        converters.set('Map<String,Bool>', new ConvertMap<Bool>());
        converters.set('ceramic.ReadOnlyMap<String,String>', new ConvertMap<String>());
        converters.set('ceramic.ReadOnlyMap<String,Bool>', new ConvertMap<Bool>());
        converters.set('Array<Float>', new ConvertArray<Float>());
        converters.set('Array<Int>', new ConvertArray<Int>());
        converters.set('Array<String>', new ConvertArray<String>());
        converters.set('ceramic.ReadOnlyArray<Float>', new ConvertArray<Float>());
        converters.set('ceramic.ReadOnlyArray<Int>', new ConvertArray<Int>());
        converters.set('ceramic.ReadOnlyArray<String>', new ConvertArray<String>());
        converters.set('ceramic.IntBoolMap', new ConvertIntBoolMap());
        converters.set('ceramic.IntIntMap', new ConvertIntIntMap());
        converters.set('ceramic.IntFloatMap', new ConvertIntFloatMap());
        converters.set('ceramic.IntMap<String>', new ConvertIntMap<String>());
        converters.set('ceramic.IntMap<Bool>', new ConvertIntMap<Bool>());
        converters.set('ceramic.IntMap<Int>', new ConvertIntMap<Int>());
        converters.set('ceramic.IntMap<Float>', new ConvertIntMap<Float>());

    }

    /**
     * The collections of the project: the object `settings.collections`
     * created, with one field per collection. Null when the project has
     * none.
     */
    public var collections(default, null):AutoCollections = null;

    /**
     * Initialize collections from app info configuration.
     * Loads collection data from assets and instantiates collection entries.
     * @param collections The collections container
     * @param info Optional info object containing collection definitions
     */
    function initCollections(collections:AutoCollections, ?info:Dynamic):Void {

        this.collections = collections;

        if (info == null)
            info = this.info;

        var addedAssets = new Map<String,Bool>();
        var numAdded = 0;

        // Compute databases to load
        //
        for (key in Reflect.fields(info.collections)) {
            for (collectionName in Reflect.fields(Reflect.field(info.collections, key))) {
                var collectionInfo:Dynamic = Reflect.field(Reflect.field(info.collections, key), collectionName);
                if (!Std.isOfType(collectionInfo, String)) {
                    var dataName = collectionInfo.data;
                    if (dataName != null) {
                        if (!addedAssets.exists(dataName)) {
                            addedAssets.set(dataName, true);
                            assets.addDatabase(dataName);
                            numAdded++;
                        }
                    }
                }
            }
        }

        if (numAdded > 0) {

            assets.onceComplete(this, function(success) {

                // Fill collections with loaded data
                //
                for (key in Reflect.fields(info.collections)) {
                    for (collectionName in Reflect.fields(Reflect.field(info.collections, key))) {
                        var collectionInfo:Dynamic = Reflect.field(Reflect.field(info.collections, key), collectionName);
                        if (!Std.isOfType(collectionInfo, String)) {
                            var dataName = collectionInfo.data;
                            if (dataName != null) {

                                var data = assets.database(dataName);
                                var collection:Collection<CollectionEntry> = Reflect.field(collections, collectionName);

                                var entryClass = Type.resolveClass(collectionInfo.type);

                                for (item in data) {
                                    var instance:CollectionEntry = Type.createInstance(entryClass, [null, null]);
                                    instance.setRawData(item);
                                    collection.push(instance);
                                }

                                collection.synchronize();

                            }
                        }
                    }
                }

                // Every collection is filled: a row that points to a row of another collection gets it now
                for (key in Reflect.fields(info.collections)) {
                    for (collectionName in Reflect.fields(Reflect.field(info.collections, key))) {
                        var filled:Collection<CollectionEntry> = Reflect.field(collections, collectionName);
                        if (filled == null) continue;
                        for (entry in filled) entry.resolveRows();
                    }
                }

            });

        }

    }

    /**
     * Called when all default assets are loaded.
     * Proceeds with running any pending loaders.
     */
    function assetsLoaded():Void {

        runNextLoader();

    }

    /**
     * Run pending loaders sequentially until none remain,
     * then trigger app ready state.
     */
    function runNextLoader():Void {

        if (loaders.length > 0) {
            var loader = loaders.shift();
            loader(runNextLoader);
        }
        else {
            loaders = null;
            runReady();
        }

    }

    #if ceramic_debug_num_entities
    static var _entities:Array<Entity> = [];
    #end

    /**
     * Initialize app ready state:
     * - Run platform specific initialization
     * - Setup debug entity tracking if enabled
     * - Configure screen
     * - Setup update/render pipeline
     * - Configure input handling
     */
    function runReady():Void {

        // Platform specific code (which is not in backend code)
        Platform.postAppInit();

        emitReady();

        // Files handed over by the system while the app was starting
        final heldFiles = filesDroppedBeforeReady;
        filesDroppedBeforeReady = null;
        if (heldFiles != null && heldFiles.length > 0) {
            beginUpdateCallbacks.push(function() {
                for (held in heldFiles) {
                    emitFilesDropped(held.paths, windowById(held.windowId));
                }
            });
        }

        #if ceramic_log_fps
        Timer.interval(this, 1.0, function() {
            log.info('FPS: ' + computedFps);
        });
        #end

        #if (ceramic_debug_unmounted_visuals || (debug && !ceramic_no_debug_unmounted_visuals))
        // Migration aid, on by default in debug builds: list the visuals that exist but
        // are not mounted (thus never updated, rendered or hit-tested), grouped by their
        // chain of parents up to the root and that root's render target. A visual that
        // was expected on screen shows up here with a root whose target is `null`.
        // Inactive visuals are skipped: a visual kept aside on purpose (pools, recycling)
        // is `active = false`, a forgotten one is still active.
        // To stay readable: a visual is only reported once it has been seen unmounted on
        // two consecutive ticks (grace period of one interval), a chain is only logged
        // again when its count changes, and the number of chains per tick is capped.
        var unmountedSeenBefore = new Map<Visual,Bool>();
        var reportedChainCounts = new Map<String,Int>();
        var lastReportedTotal = -1;
        final maxChainsPerTick = 20;
        Timer.interval(this, 5.0, function() {
            var seenNow = new Map<Visual,Bool>();
            var countByChain = new Map<String,Int>();
            var chains:Array<String> = [];
            var total = 0;
            for (i in 0...allVisuals.length) {
                var visual = allVisuals.unsafeGet(i);
                if (visual.destroyed || visual.mounted || !visual.active) continue;
                seenNow.set(visual, true);
                // Grace period: only report visuals already unmounted at the previous tick
                if (!unmountedSeenBefore.exists(visual)) continue;
                total++;
                var chain = Type.getClassName(Type.getClass(visual));
                var root = visual;
                while (root.parent != null) {
                    root = root.parent;
                    chain += ' <- ' + Type.getClassName(Type.getClass(root));
                }
                var target = root.renderTarget;
                chain += ' [root target: ' + (target == null ? 'null' : (target == screen ? 'screen' : 'renderTexture')) + ']';
                #if ceramic_debug_entity_allocs
                // Creation site of the unmounted visual: the most useful hint to fix it
                var pos = visual.posInfos;
                if (pos != null) chain += ' created at ' + pos.fileName + ':' + pos.lineNumber;
                #end
                if (countByChain.exists(chain)) countByChain.set(chain, countByChain.get(chain) + 1);
                else { chains.push(chain); countByChain.set(chain, 1); }
            }
            unmountedSeenBefore = seenNow;

            // Only log chains whose count changed since they were last reported
            var changedChains:Array<String> = [];
            var unchangedChains = 0;
            for (chain in chains) {
                var count = countByChain.get(chain);
                if (reportedChainCounts.exists(chain) && reportedChainCounts.get(chain) == count) {
                    unchangedChains++;
                }
                else {
                    reportedChainCounts.set(chain, count);
                    changedChains.push(chain);
                }
            }
            // Forget chains that disappeared so that they get reported again if they come back
            for (chain in reportedChainCounts.keys()) {
                if (!countByChain.exists(chain)) reportedChainCounts.remove(chain);
            }

            if (changedChains.length > 0) {
                log.warning('Active but unmounted visuals, never displayed (' + total + ' unmounted, ' + allVisuals.length + ' total, ' + visuals.length + ' mounted). Add them to `screen` or a render texture, or make them inactive:');
                var numLogged = 0;
                for (chain in changedChains) {
                    if (numLogged >= maxChainsPerTick) {
                        log.warning('   ... and ' + (changedChains.length - numLogged) + ' more');
                        break;
                    }
                    log.warning('   ' + countByChain.get(chain) + ' x ' + chain);
                    numLogged++;
                }
                if (unchangedChains > 0) {
                    log.warning('   (' + unchangedChains + ' unchanged chain' + (unchangedChains > 1 ? 's' : '') + ' not repeated)');
                }
            }
            else if (total != lastReportedTotal && lastReportedTotal != -1 && total > 0) {
                log.warning('Active but unmounted visuals: ' + total + ' (' + unchangedChains + ' unchanged chain' + (unchangedChains > 1 ? 's' : '') + ' not repeated)');
            }
            lastReportedTotal = total;
        });
        #end

        #if (ceramic_debug_num_entities || ceramic_debug_num_visuals)
        Timer.interval(this, 5.0, function() {
            #if ceramic_debug_num_visuals
            // Roots per render target, with their mounted state
            inline function logRoots(name:String, roots:Array<Visual>) {
                var parts = [];
                for (i in 0...roots.length) {
                    var v = roots.unsafeGet(i);
                    parts.push(Type.getClassName(Type.getClass(v)) + (v.mounted ? '' : '(UNMOUNTED)'));
                }
                log.success(' - roots of ' + name + ' (' + roots.length + '): ' + parts.join(', '));
            }
            logRoots('screen', screen.rootVisuals);
            for (i in 0...renderTextures.length) {
                logRoots('renderTexture#' + i, renderTextures.unsafeGet(i).rootVisuals);
            }
            log.success(' - allVisuals: ' + allVisuals.length + ' / pending: ' + pendingVisuals.length);
            #end
            var numEntitiesByClass = new Map<String,Int>();
            var usedClasses:Array<String> = [];
            var entities = #if ceramic_debug_num_entities _entities #else visuals #end;
            #if ceramic_debug_entity_allocs
            var allocDetailedData = new Map<String, {
                pos:haxe.PosInfos,
                count:Int
            }>();
            var allocDetailedDataList = [];
            #end
            for (i in 0...entities.length) {
                var entity = entities[i];
                var clazz = Type.getClassName(Type.getClass(entity));
                if (numEntitiesByClass.exists(clazz)) {
                    numEntitiesByClass.set(clazz, numEntitiesByClass.get(clazz) + 1);
                }
                else {
                    usedClasses.push(clazz);
                    numEntitiesByClass.set(clazz, 1);
                }
                #if ceramic_debug_entity_allocs
                if (clazz == ceramic.macros.DefinesMacro.getDefine('ceramic_debug_entity_allocs')) {
                    var pos = entity.posInfos;
                    if (pos != null) {
                        var posStr = ''+pos;
                        var data = allocDetailedData.get(posStr);
                        if (data == null) {
                            data = {
                                pos: pos,
                                count: 1
                            };
                            allocDetailedData.set(posStr, data);
                            allocDetailedDataList.push(data);
                        }
                        else {
                            data.count++;
                        }
                    }
                }
                #end
            }
            usedClasses.sort(function(a, b) {
                return numEntitiesByClass.get(a) - numEntitiesByClass.get(b);
            });
            #if ceramic_debug_num_entities
            log.success(' - num entities: ${entities.length} - ');
            #else
            log.success(' - num visuals: ${entities.length} - ');
            #end
            for (clazz in usedClasses) {
                log.success('    $clazz / ${numEntitiesByClass.get(clazz)}');
            }
            #if ceramic_debug_entity_allocs
            if (allocDetailedDataList.length > 0) {
                log.info(' - detailed allocs for class: ' + ceramic.macros.DefinesMacro.getDefine('ceramic_debug_entity_allocs'));
                allocDetailedDataList.sort(function(a, b) {
                    return a.count - b.count;
                });
                for (data in allocDetailedDataList) {
                    log.info('    ${data.count}', data.pos);
                }
            }
            #end
        });
        #end

        screen.resize();

        backend.offUpdate(updatePreReady);
        backend.onUpdate(this, update);
        backend.onRender(this, render);

    }

    /**
     * Update method called before the app is fully ready.
     * Handles basic asset and immediate callback processing.
     */
    /**
     * Forward the backend's keyboard and gamepad events to `input`, queued so that they
     * are processed at the beginning of the next update.
     */
    function bindBackendInputEvents():Void {

        // Forward key events
        //
        backend.input.onKeyDown(this, function(key) {
            beginUpdateCallbacks.push(function() {
                input.emitKeyDown(key);
            });
        });
        backend.input.onKeyUp(this, function(key) {
            beginUpdateCallbacks.push(function() input.emitKeyUp(key));
        });

        // Forward text editing events (same queue as key events, to keep their order)
        backend.input.onTextCommit(this, function(text) {
            beginUpdateCallbacks.push(function() input.emitTextCommit(text));
        });
        backend.input.onTextComposition(this, function(text, start, length) {
            beginUpdateCallbacks.push(function() input.emitTextComposition(text, start, length));
        });

        // Forward gamepad events
        backend.input.onGamepadEnable(this, function(gamepadId, name) {
            beginUpdateCallbacks.push(function() input.emitGamepadEnable(gamepadId, name));
        });
        backend.input.onGamepadDisable(this, function(gamepadId) {
            beginUpdateCallbacks.push(function() input.emitGamepadDisable(gamepadId));
        });
        backend.input.onGamepadDown(this, function(gamepadId, buttonId) {
            beginUpdateCallbacks.push(function() input.emitGamepadDown(gamepadId, buttonId));
        });
        backend.input.onGamepadUp(this, function(gamepadId, buttonId) {
            beginUpdateCallbacks.push(function() input.emitGamepadUp(gamepadId, buttonId));
        });
        backend.input.onGamepadGyro(this, function(gamepadId, dx, dy, dz) {
            beginUpdateCallbacks.push(function() input.emitGamepadGyro(gamepadId, dx, dy, dz));
        });
        backend.input.onGamepadAxis(this, function(gamepadId, axisId, value) {
            beginUpdateCallbacks.push(function() input.emitGamepadAxis(gamepadId, axisId, value));
        });

    }

/// Render on demand

    /**
     * Requests the next frame to be drawn. Only needed when `settings.renderOnDemand`
     * is `true`, after a change that Ceramic cannot detect by itself (see
     * `Settings.renderOnDemand`). Cheap, can be called any number of times.
     */
    inline public function requestRender():Void {

        renderRequested = true;

    }

    /**
     * Requests the next frame because app code ran from a timer, a main thread callback
     * or an input event: only when `settings.renderAfterTimersAndInput` is `true`.
     */
    @:noCompletion inline public function requestCallbackRender():Void {

        if (settings.renderAfterTimersAndInput) renderRequested = true;

    }

    /**
     * Requests every frame to be drawn for as long as `owner` holds the request:
     * until `releaseContinuousRender(owner)` is called or `owner` is destroyed.
     * Only has an effect when `settings.renderOnDemand` is `true`. Use it while
     * something animates without raising a dirty flag (see `Settings.renderOnDemand`).
     * An owner holds one request at most.
     */
    public function requestContinuousRender(owner:Entity):Void {

        if (owner == null || owner.destroyed)
            return;

        if (continuousRenderOwners.indexOf(owner) == -1) {
            continuousRenderOwners.push(owner);
            owner.onDestroy(this, continuousRenderOwnerDestroyed);
        }

        renderRequested = true;

    }

    /**
     * Releases the continuous render request held by `owner`, if any
     * (see `requestContinuousRender()`). One more frame is drawn.
     */
    public function releaseContinuousRender(owner:Entity):Void {

        if (owner != null && continuousRenderOwners.remove(owner)) {
            if (!owner.destroyed) {
                owner.offDestroy(continuousRenderOwnerDestroyed);
            }
            renderRequested = true;
        }

    }

    /**
     * Whether `owner` holds a continuous render request.
     */
    public function hasContinuousRender(owner:Entity):Bool {

        return continuousRenderOwners.indexOf(owner) != -1;

    }

    function continuousRenderOwnerDestroyed(owner:tracker.Owner):Void {

        if (continuousRenderOwners.remove(cast owner)) {
            renderRequested = true;
        }

    }

    /**
     * Whether continuous rendering is going on: every frame is drawn, or expected to be.
     * `true` unless `settings.renderOnDemand` is `true`, no owner holds a continuous
     * render request (see `requestContinuousRender()`) and no tween is active. Unlike
     * `renderSkipped`, it stays `false` right after a frame drawn once. Backends read it
     * to know that a discrete input event can be handled at once
     * (see `Settings.earlyTickOnInput`).
     */
    public var renderContinuous(get,never):Bool;
    function get_renderContinuous():Bool {

        return !settings.renderOnDemand
            || continuousRenderOwners.length > 0
            || Tween.hasActiveTweens();

    }

    /**
     * Seconds until the next timer callback is due (see `Timer`), -1 when none or when
     * the delta is fixed (`settings.overrideDelta`). Backends read it after each update to
     * know how long a throttled loop may wait (see `Settings.idleUpdateRate`).
     */
    @:noCompletion public function nextTimerDelay():Float {

        if (settings.overrideDelta >= 0) return -1;
        return Timer.nextDelay();

    }

    /**
     * Whether something already asks for the next frame to be drawn: always without
     * `settings.renderOnDemand`, otherwise a render request, a continuous render owner,
     * a listener waiting for a draw or a render texture to render.
     */
    @:noCompletion public function renderPending():Bool {

        return !settings.renderOnDemand || hasRenderRequest();

    }

    function hasRenderRequest():Bool {

        if (renderRequested || continuousRenderOwners.length > 0)
            return true;

        // A listener registered with `onceBeginDraw()` or `onceFinishDraw()` waits for
        // a frame to be drawn (a screenshot, a pixel read, a stamp, a filter render)
        // (the events macro does not create these fields for completion)
        #if (!display && !completion)
        if ((this.__cbOnceBeginDraw != null && this.__cbOnceBeginDraw.length > 0)
            || (this.__cbOnceFinishDraw != null && this.__cbOnceFinishDraw.length > 0))
            return true;
        #end

        // A render texture marked to be rendered (`renderDirty`, `stamp()`, `Filter.render()`)
        for (i in 0...renderTextures.length) {
            if (renderTextures.unsafeGet(i).renderDirty)
                return true;
        }

        return false;

    }

    /**
     * Whether the frame must be drawn, with `settings.renderOnDemand`.
     */
    function shouldRenderOnDemand():Bool {

        if (hasRenderRequest())
            return true;

        #if ceramic_verify_render_on_demand
        // Nothing requested this frame: nothing the check sees may have changed
        if (renderOnDemandVerifier.check(visuals))
            return true;
        #end

        return false;

    }

    function updatePreReady(delta:Float):Void {

        #if sys
        progressThreadEvents();
        #end

        Assets.flushAllInstancesImmediate();
        flushImmediate();

    }

    #if ceramic_pending_finish_draw
    var _pendingFinishDraw:Bool = false;
    #end

    /**
     * Main update method called every frame once the app is ready.
     * Handles:
     * - Frame timing and FPS management
     * - System updates
     * - Input processing
     * - Visual hierarchy updates
     * - Entity lifecycle
     * @param realDelta Actual time elapsed since last frame
     */
    function update(realDelta:Float):Void {

        #if ceramic_pending_finish_draw
        if (_pendingFinishDraw) {
            _pendingFinishDraw = false;
            emitFinishDraw();
        }
        #end

        if (++frame > 999999999)
            frame -= 999999999;

        var delta = realDelta;

        // Never allow an update delta above maxDelta
        if (delta > settings.maxDelta) {
            delta = settings.maxDelta;
        }

        // Override delta?
        if (settings.overrideDelta >= 0) {
            delta = settings.overrideDelta;
        }

        // Update computed fps
        _computeFps.addFrame(delta);

        // Update frame delta time
        this.delta = delta;
        this.realDelta = realDelta;

#if clay_sdl
        SDL.setLCNumericCLocale();
#end

#if hxtelemetry
        hxt.advance_frame();
#end

        Timer.update(delta, realDelta);

        Runner.tick();

        #if sys
        progressThreadEvents();
        #end

        // Screen pointer over/out events detection
        screen.updatePointerOverState(delta);

        // Same for the other windows, if any, with their size
        if (_windows.length > 0) updateWindows();

        inUpdate = true;

        // Reset screen deltas
        screen.resetDeltas();

        // Reset input deltas
        input.resetDeltas();

        // Run 'begin update' callbacks, like touch/mouse/key events etc...
        if (beginUpdateCallbacks.length > 0) {
            // Input, menu and backend events: what they run may change anything on
            // screen (render on demand, see `Settings.renderAfterTimersAndInput`). Window
            // and screen events request their render themselves. Due timers request it
            // when a callback runs.
            if (beginUpdateCallbacks.length > quietBeginUpdateCallbacks) {
                requestCallbackRender();
            }
            quietBeginUpdateCallbacks = 0;
            var callbacks = beginUpdateCallbacks;
            beginUpdateCallbacks = [];
            for (callback in callbacks) {
                callback();
            }
        }

        // Trigger pre-update event
        emitPreUpdate(delta);

        // Run systems early update
        systems.earlyUpdate(delta);

        // Flush assets immediate callbacks
        Assets.flushAllInstancesImmediate();

        // Flush immediate callbacks
        flushImmediate();

        // An active tween changes values at every frame (render on demand)
        if (Tween.hasActiveTweens()) {
            renderRequested = true;
        }

        if (delta > 0) {

            // Update tweens
            Tween.tick(delta);

            // Flush immediate callbacks
            flushImmediate();
        }

        // Then update
        emitUpdate(delta);

        // Flush after x udpates
        tickOnceXUpdates();

        // Flush immediate callbacks
        flushImmediate();

        // Run systems late update
        systems.lateUpdate(delta);

        // Emit post-update event
        emitPostUpdate(delta);

        // Flush immediate callbacks
        flushImmediate();

        // Destroy disposed entities
        while (disposedEntities.length > 0) {
            var toDestroy = disposedEntities.shift();
            toDestroy.destroy();
        }

        // Sync pending and destroyed visuals
        syncPendingVisuals();

        // Update visuals
        updateVisuals(visuals);

        // Update hierarchy from depth
        computeHierarchy();

        // Compute render textures priority
        computeRenderTexturesPriority(renderTextures);

        // Sync destroyed visuals again, if needed, before sorting
        syncDestroyedVisuals();

        // Sort visuals depending on their settings
        sortVisuals(visuals);

        // Update finished
        inUpdate = false;

    }

    /**
     * Main render method called every frame.
     * Handles the complete rendering pipeline:
     * - Begins draw phase
     * - Renders all visible visuals
     * - Ends draw phase
     * - Handles display buffer swapping
     */
    function render():Void {

        // On Unity, the engine renders by itself: the frame is only skipped when Unity
        // can be told not to render it (see `backend.Draw.skipFrame()`)
        if (settings.renderOnDemand && !shouldRenderOnDemand() #if unity && backend.draw.skipFrame() #end) {

            // Nothing asked for this frame: no draw event, nothing drawn or presented
            renderSkipped = true;

            // Tween end frame
            Tween.endFrame();

            return;
        }

        // Requests made from now on (by a draw event listener, for instance) are for the next frame
        renderSkipped = false;
        renderRequested = false;

        // Begin draw
        emitBeginDraw();

        // Draw (clears anything drawn before)
        backend.draw.draw(visuals);

        // Show the other windows what was drawn for them
        if (_windows.length > 0) presentWindows();

        // End draw
        #if ceramic_pending_finish_draw
        _pendingFinishDraw = true;
        #else
        emitFinishDraw();
        #end

        // Tween end frame
        Tween.endFrame();

        #if ceramic_verify_render_on_demand
        if (settings.renderOnDemand) {
            renderOnDemandVerifier.capture(visuals);
        }
        #end

        // Swap display (if backends needs to)
        backend.draw.swap();

    }

    /**
     * Add a visual to be managed by the app.
     * Visual will be added to the update/render pipeline at the
     * end of the update step of current frame, before rendering.
     */
    @:noCompletion
    inline public function addVisual(visual:Visual):Void {

        if (!visual.inVisualsList) {
            visual.inVisualsList = true;
            pendingVisuals.push(visual);
        }

    }

    /**
     * Remove a visual from app management.
     * Visual will be removed from update/render pipeline at the
     * end of the update step of current frame, before rendering.
     */
    @:noCompletion
    inline public function removeVisual(visual:Visual):Void {

        destroyedVisuals.push(visual);

    }

    /**
     * Called when a visual is destroyed, so that `allVisuals` gets compacted
     * at the end of the update step of current frame.
     */
    @:noCompletion
    inline public function destroyVisual(visual:Visual):Void {

        allVisualsDirty = true;

    }

    /**
     * Synchronize pending visuals into the main visuals list.
     * @return True if any visuals were synchronized
     */
    function syncPendingVisuals():Bool {

        if (pendingVisuals.length > 0) {

            // Add pending visuals (skipping the ones unmounted again before being synced)
            while (pendingVisuals.length > 0) {
                var visual = pendingVisuals.pop();
                if (visual.mounted) {
                    visuals.push(visual);
                }
                else {
                    visual.inVisualsList = false;
                }
            }

            hierarchyDirty = true;
            renderRequested = true;

            return true;

        }

        return false;

    }

    /**
     * Remove destroyed visuals from the main visuals list.
     * Uses an efficient gap-closing algorithm to maintain array density.
     */
    function syncDestroyedVisuals():Void {

        if (destroyedVisuals.length > 0) {

            // Remove destroyed and unmounted visuals
            var i = 0;
            var gap = 0;
            var len = visuals.length;
            while (i < len) {

                do {

                    var visual = visuals.unsafeGet(i);
                    if (visual.destroyed || !visual.mounted) {
                        visual.inVisualsList = false;
                        i++;
                        gap++;
                    }
                    else {
                        break;
                    }

                }
                while (i < len);

                if (gap != 0 && i < len) {
                    var key = i - gap;
                    visuals.unsafeSet(key, visuals.unsafeGet(i));
                }

                i++;
            }

            // Reduce array size
            destroyedVisuals.setArrayLength(0);
            visuals.setArrayLength(len - gap);

            hierarchyDirty = true;
            renderRequested = true;

        }

        if (allVisualsDirty) {
            allVisualsDirty = false;

            // Remove destroyed visuals from `allVisuals` (same gap-closing compaction)
            var i = 0;
            var gap = 0;
            var len = allVisuals.length;
            while (i < len) {
                while (i < len && allVisuals.unsafeGet(i).destroyed) {
                    i++;
                    gap++;
                }
                if (gap != 0 && i < len) {
                    allVisuals.unsafeSet(i - gap, allVisuals.unsafeGet(i));
                }
                i++;
            }
            allVisuals.setArrayLength(len - gap);
        }

    }

    /**
     * Update all managed visuals, handling:
     * - Touch state
     * - Content updates
     * - Transform changes
     * - Render target dependencies
     * - Visibility state
     */
    @:noCompletion
    #if (!debug && !ceramic_debug_perf) inline #end public function updateVisuals(visuals:Array<Visual>) {

        var numIterations = 0;
        var didFlush = false;
        var didSyncVisuals = false;

        do {
            visualsContentDirty = false;

            // Notify if screen matrix has changed
            screen.matrix.computeChanged();
            if (screen.matrix.changed) {
                renderRequested = true;
                screen.matrix.emitChange();
            }

            for (i in 0...visuals.length) {

                var visual = visuals.unsafeGet(i);
                if (!visual.destroyed) {

                    // Compute touchable state
                    if (visual.touchableDirty) {
                        visual.computeTouchable();
                    }

                    // Compute displayed content
                    if (visual.contentDirty) {

                        // Compute content only if visual is currently visible
                        //
                        if (visual.visibilityDirty) {
                            visual.computeVisibility();
                        }

                        if (visual.computedVisible) {
                            renderRequested = true;
                            visual.computeContent();
                        }
                    }
                }
            }

            // Dispatch visual transforms changes
            for (i in 0...visuals.length) {

                var visual = visuals.unsafeGet(i);
                if (!visual.destroyed && visual.transform != null) {
                    visual.transform.computeChanged();
                    if (visual.transform.changed) {
                        renderRequested = true;
                        visual.transform.emitChange();
                    }
                }

            }

            if (numIterations++ > 9999) {
                if (didFlush && visualsContentDirty) {
                    throw 'Failed to update visuals because flushImmediate() is being called continuously and visuals content stays dirty.';
                }
                else if (didFlush) {
                    throw 'Failed to update visuals because flushImmediate() is being called continuously.';
                }
                else {
                    for (i in 0...visuals.length) {
                        var visual = visuals.unsafeGet(i);
                        if (!visual.destroyed && visual.contentDirty) {
                            throw 'Failed to update visuals because visuals content stays dirty. ($visual)';
                        }
                    }
                }
            }

            didFlush = flushImmediate();

            didSyncVisuals = syncPendingVisuals();
        }
        while (didFlush || visualsContentDirty || didSyncVisuals);

        // Reset render texture dependencies to recompute them
        for (i in 0...renderTextures.length) {
            var renderTexture = renderTextures.unsafeGet(i);
            renderTexture.resetDependingTextureCounts();
        }

        // Update visuals render target, matrix and visibility
        for (i in 0...visuals.length) {

            var visual = visuals.unsafeGet(i);
            if (!visual.destroyed) {

                // Each dirty flag found here requests a render (render on demand)

                if (visual.renderTargetDirty) {
                    renderRequested = true;
                    visual.computeRenderTarget();
                }

                if (visual.matrixDirty) {
                    renderRequested = true;
                    visual.computeMatrix();
                }

                if (visual.visibilityDirty) {
                    renderRequested = true;
                    visual.computeVisibility();
                }

                if (visual.computedVisible) {
                    if (visual.clipDirty) {
                        renderRequested = true;
                        visual.computeClip();
                    }

                    if (visual.computedRenderTargetTexture != null) {
                        if (visual.asQuad != null) {
                            if (visual.asQuad.texture != null) {
                                visual.computedRenderTargetTexture.incrementDependingTextureCount(visual.asQuad.texture);
                            }
                            if (visual.shader != null && visual.shader.usedTextures != null) {
                                final usedTextures = visual.shader.usedTextures;
                                for (t in 0...usedTextures.length) {
                                    visual.computedRenderTargetTexture.incrementDependingTextureCount(usedTextures.unsafeGet(t));
                                }
                            }
                        }
                        else if (visual.asMesh != null) {
                            if (visual.asMesh.texture != null) {
                                visual.computedRenderTargetTexture.incrementDependingTextureCount(visual.asMesh.texture);
                            }
                            if (visual.shader != null && visual.shader.usedTextures != null) {
                                final usedTextures = visual.shader.usedTextures;
                                for (t in 0...usedTextures.length) {
                                    visual.computedRenderTargetTexture.incrementDependingTextureCount(usedTextures.unsafeGet(t));
                                }
                            }
                        }
                        else if (visual.rendering == RENDERABLE) {
                            var renderable: Renderable = cast visual;
                            if (renderable.usedTexturesDirty) {
                                renderable.computeUsedTextures();
                                renderable.usedTexturesDirty = false;
                            }
                            final arr = renderable.usedTextures.original;
                            for (i in 0...arr.length) {
                                var tex = arr.unsafeGet(i);
                                if (tex != null && tex.isRenderTexture) {
                                    visual.computedRenderTargetTexture.incrementDependingTextureCount(tex);
                                }
                            }
                        }
                    }
                }
            }

        }

    }

    /**
     * Recompute visual hierarchy when depth values have changed.
     * Updates computed depth values for all visuals and their children.
     */
    @:noCompletion
    public function computeHierarchy() {

        if (hierarchyDirty) {

            renderRequested = true;

            // Compute visuals depth, starting from the visuals directly added to each render target
            computeRootsDepth(screen.rootVisuals);
            for (i in 0...renderTextures.length) {
                computeRootsDepth(renderTextures.unsafeGet(i).rootVisuals);
            }
            for (i in 0..._windows.length) {
                computeRootsDepth(_windows.unsafeGet(i).rootVisuals);
            }

            hierarchyDirty = false;
        }

    }

    inline function computeRootsDepth(roots:Array<Visual>):Void {

        for (i in 0...roots.length) {
            var visual = roots.unsafeGet(i);
            if (!visual.destroyed) {
                visual.computedDepth = visual.depth * Visual.DEPTH_FACTOR;
                if (visual.children != null) {
                    Visual.computeChildrenDepth(visual);
                }
            }
        }

    }

    /**
     * An array queue used to sort render textures based on their priority before computing them.
     * Not meant to be accessed directly.
     */
    @:noCompletion private var _computeRenderTexturesPriorityQueue:Array<RenderTexture> = [];

    #if ceramic_new_texture_priority_sort
    /**
     * Compute render texture priorities to handle proper rendering order
     * when textures depend on each other.
     * Uses Kahn's algorithm for topological sorting.
     * @param renderTextures Array of render textures to process
     */
    @:noCompletion
    #if (!debug && !ceramic_debug_perf) inline #end
    public function computeRenderTexturesPriority(renderTextures:Array<RenderTexture>) {

        final len = renderTextures.length;

        if (len == 0)
            return;

        // Reset priorities and incoming edges
        for (i in 0...len) {
            var renderTexture = renderTextures.unsafeGet(i);
            renderTexture.priority = 0;
            renderTexture.incomingEdges = 0;
        }

        // Count dependencies - REVERSED from before
        for (i in 0...len) {
            var a = renderTextures.unsafeGet(i);
            for (j in 0...len) {
                var b = renderTextures.unsafeGet(j);
                // When A depends on B, increment B's incoming edges
                if (a.dependsOnTexture(b)) {
                    b.incomingEdges++;
                }
            }
        }

        // Start with nodes that have no dependencies
        var queueLength = 0;
        for (i in 0...len) {
            var texture = renderTextures.unsafeGet(i);
            if (texture.incomingEdges == 0) {
                _computeRenderTexturesPriorityQueue[queueLength++] = texture;
            }
        }

        // Process queue
        var currentPriority = 0;
        var queueIndex = 0;
        while (queueIndex < queueLength) {
            var current = _computeRenderTexturesPriorityQueue[queueIndex++];
            current.priority = currentPriority++;

            // Look for textures that this one depends on
            for (i in 0...len) {
                var texture = renderTextures.unsafeGet(i);
                // When current depends on texture, decrement texture's edges
                if (current.dependsOnTexture(texture)) {
                    var edges = texture.incomingEdges - 1;
                    texture.incomingEdges = edges;
                    if (edges == 0) {
                        _computeRenderTexturesPriorityQueue[queueLength++] = texture;
                    }
                }
            }
        }

        // Handle remaining cyclic dependencies
        for (i in 0...len) {
            var texture = renderTextures.unsafeGet(i);
            if (texture.incomingEdges > 0) {
                texture.priority = currentPriority++;
            }
        }

        // Clear queue array references
        for (i in 0...queueLength) {
            _computeRenderTexturesPriorityQueue[i] = null;
        }
    }

    #else

    @:noCompletion
    #if (!debug && !ceramic_debug_perf) inline #end public function computeRenderTexturesPriority(renderTextures:Array<RenderTexture>) {

        if (renderTextures.length == 0)
            return;

        // Not so sure about the robustness of this in some edge cases,
        // but this 2-pass walk to update priorities works better than stable sort
        var len = renderTextures.length;
        for (i in 0...len) {
            var renderTexture = renderTextures.unsafeGet(i);
            renderTexture.priority = 0;
        }
        for (n in 0...2) {
            for (i in 0...len) {
                var a = renderTextures.unsafeGet(i);
                for (j in 0...len) {
                    var b = renderTextures.unsafeGet(j);
                    if (a.dependsOnTexture(b) && b.priority <= a.priority) {
                        b.priority = a.priority + 1;
                    }
                }
            }
        }

    }

    #end

    /**
     * Sort visuals based on their computed depth and other properties.
     * Emits events before and after sorting to allow custom sorting tweaks.
     * @param visuals Array of visuals to sort
     */
    @:noCompletion
    #if (!debug && !ceramic_debug_perf) inline #end
    public function sortVisuals(visuals:Array<Visual>) {

        // Emit event before sorting visuals (last moment we can tweak visuals sorting)
        emitBeginSortVisuals();

        // Sort visuals by (computed) depth
        SortVisuals.sort(visuals);

        // Emit event after sorting visuals (if we want to reverse any tweak)
        emitFinishSortVisuals();

    }

/// Groups

    /**
     * Get a group with the given id.
     * @param id The id of the group
     * @param createIfNeeded `true` (default) to create a group if not created already for this id
     * @return the group or null if no group was found and none created.
     */
    public function group(id:String, createIfNeeded:Bool = true):Group<Entity> {

        for (i in 0...groups.length) {
            var group = groups.unsafeGet(i);
            if (group.id == id)
                return group;
        }

        if (createIfNeeded) {
            return new Group<Entity>(id);
        }

        return null;

    }

}

/**
 * A reusable immediate callback, used instead of a closure for the calls of `onceImmediate()`
 * with an owner and of `oncePostFlushImmediate()` that need one. It goes back to the pool
 * before calling the handler, so it can be reused by the handler itself.
 */
@:allow(ceramic.App)
private class ImmediateCall {

    static var pool:Array<ImmediateCall> = [];

    static function get(owner:tracker.Owner, handle:Void->Void):ImmediateCall {
        var call = pool.length > 0 ? pool.pop() : new ImmediateCall();
        call.owner = owner;
        call.handle = handle;
        return call;
    }

    var owner:tracker.Owner = null;

    var handle:Void->Void = null;

    /** The `call` method as a function value, made once (taking it would allocate a closure each time) */
    var callDyn:Void->Void;

    /** The `defer` method as a function value, made once */
    var deferDyn:Void->Void;

    function new() {
        callDyn = call;
        deferDyn = defer;
    }

    /** Calls the handler, unless the owner is destroyed */
    function call():Void {
        var owner = this.owner;
        var handle = this.handle;
        release();
        if (owner == null || !owner.destroyed) {
            handle();
        }
    }

    /** Run as an immediate callback: registers the call as a post flush immediate callback */
    function defer():Void {
        if (owner == null) {
            var handle = this.handle;
            release();
            App.app.oncePostFlushImmediate(handle, false);
        }
        else {
            @:privateAccess App.app._oncePostFlushImmediate(callDyn, false);
        }
    }

    inline function release():Void {
        owner = null;
        handle = null;
        pool.push(this);
    }

}

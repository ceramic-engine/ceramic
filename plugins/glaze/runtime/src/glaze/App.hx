// Ported from gpui-pre 0.3.10: src/app.rs
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze;

import glaze.Menu.OwnedMenu;
import haxe.ds.IntMap;
import tracker.Autorun;

/**
 * Contains the state of the full application, and passed as a reference to a
 * variety of callbacks. Other contexts such as `Context<T>` give access to it.
 *
 * There is one `App` per Ceramic app (`Glaze.app`), but more can be created
 * (tests give each one its own `TestDispatcher`).
 *
 * Every callback run by the app (observers, event subscribers, release
 * observers, deferred functions, global observers) runs with tracker capture
 * disabled, so a handler never subscribes the view being rendered.
 */
class App {

    static final typeIds:Map<String, Int> = new Map();

    static var nextTypeId:Int = 1;

    /**
     * A small integer identifying a class (Rust: `TypeId`), used as key for
     * globals and new entity observers.
     */
    public static function typeIdOf(type:Class<Dynamic>):Int {
        #if cs
        // On C#, `Type.getClassName` allocates (about 18 bytes a call on
        // average, measured with the new C# target), and this runs many times
        // a frame through `globalCell`: keep the id of each class object
        final key:{} = cast type;
        var id = typeIdsByClass.get(key);
        if (id == null) {
            id = typeIdOfName(Type.getClassName(type));
            typeIdsByClass.set(key, id);
        }
        return id;
        #else
        return typeIdOfName(Type.getClassName(type));
        #end
    }

    #if cs
    static final typeIdsByClass:haxe.ds.ObjectMap<{}, Int> = new haxe.ds.ObjectMap();
    #end

    static function typeIdOfName(name:String):Int {
        var id = typeIds.get(name);
        if (id == null) {
            id = nextTypeId++;
            typeIds.set(name, id);
        }
        return id;
    }

    /**
     * The dispatcher scheduling the work of both executors.
     */
    public final dispatcher:PlatformDispatcher;

    final _backgroundExecutor:BackgroundExecutor;

    final _foregroundExecutor:ForegroundExecutor;

    var nextEntityId:Int = 1;

    var pendingEffects:Array<Effect> = [];

    var pendingEffectsHead:Int = 0;

    final pendingNotifications:IntMap<Bool> = new IntMap();

    final pendingGlobalNotifications:IntMap<Bool> = new IntMap();

    var pendingUpdates:Int = 0;

    var pendingReleases:Array<Model> = [];

    @:allow(glaze)
    final observers:SubscriberSet<(App) -> Bool> = new SubscriberSet();

    @:allow(glaze)
    final eventListeners:SubscriberSet<EventListener> = new SubscriberSet();

    @:allow(glaze)
    final releaseListeners:SubscriberSet<(Model, App) -> Void> = new SubscriberSet();

    @:allow(glaze)
    final globalObservers:SubscriberSet<(App) -> Bool> = new SubscriberSet();

    @:allow(glaze)
    final newEntityObservers:SubscriberSet<(Model, App) -> Void> = new SubscriberSet();

    final globalsByType:IntMap<GlobalCell> = new IntMap();

    final windowInvalidatorsByEntity:IntMap<EntityInvalidators> = new IntMap();

    /**
     * Called when a `RefreshWindows` effect is applied. Plugged by windows (step 7).
     */
    public var onRefreshWindows:Null<(App) -> Void> = null;

    /**
     * Called each time `flushEffects` has emptied the effect queue. Windows (step 7)
     * use it to schedule a frame when they are dirty.
     */
    public var onEffectsFlushed:Null<(App) -> Void> = null;

/// Text, assets and SVG

    static var _defaultTextSystem:Null<TextSystem> = null;

    static var _defaultAssetSource:Null<CeramicAssetSource> = null;

    /**
     * The text system shared by apps that don't set their own: a
     * `CeramicTextSystem` where `.SystemUIFont` is Inter. The glaze plugin
     * adds its bundled fonts (Inter and JetBrains Mono) to it once the
     * default assets are loaded (unless `glaze_no_default_fonts` is defined).
     * On native desktop targets, characters missing from every added font
     * are taken from the fonts of the operating system
     * (`glaze.platform.SystemFontFallback`, loaded on first use; define
     * `glaze_no_system_fonts` to skip), and families that no added font
     * provides are loaded from the installed fonts by name
     * (`glaze.platform.SystemFontFamilies`, macOS and Windows; inside Electron
     * too when `glaze_electron_system_fonts` is defined). In browsers (clay web, Electron),
     * graphemes missing from the added fonts are drawn by the browser,
     * emoji and CJK text included (`CanvasFontFallback.EmojiAndCjk`; change it with
     * `CeramicTextSystem.canvasFontFallback`, define
     * `glaze_no_canvas_fallback` to skip).
     */
    public static function defaultTextSystem():TextSystem {
        if (_defaultTextSystem == null) {
            final platform = new glaze.platform.CeramicTextSystem('Inter');
            #if (sys && !glaze_no_system_fonts && !ios && !android && !tvos)
            platform.systemFallback = new glaze.platform.SystemFontFallback();
            platform.systemFamilies = new glaze.platform.SystemFontFamilies();
            #elseif (web && ceramic_use_electron && glaze_electron_system_fonts && !glaze_no_system_fonts)
            // Opt-in inside Electron: installed families by name, read
            // through node like a native build reads them
            platform.systemFamilies = new glaze.platform.SystemFontFamilies();
            #end
            #if (js && !glaze_no_canvas_fallback)
            if (glaze.platform.CanvasText.BrowserCanvasText.available())
                platform.canvasText = new glaze.platform.CanvasText.BrowserCanvasText();
            #end
            _defaultTextSystem = new TextSystem(platform);
        }
        return _defaultTextSystem;
    }

    /**
     * The asset source shared by apps that don't set their own.
     */
    public static function defaultAssetSource():CeramicAssetSource {
        if (_defaultAssetSource == null) {
            _defaultAssetSource = new CeramicAssetSource();
        }
        return _defaultAssetSource;
    }

    var _textSystem:Null<TextSystem> = null;

    var _assetSource:Null<AssetSource> = null;

    var _svgRenderer:Null<SvgRenderer> = null;

    #if glaze_inspector
    @:allow(glaze)
    var inspectorRenderer:Null<Inspector.InspectorRenderer> = null;

    @:allow(glaze)
    final inspectorElementRegistry:Inspector.InspectorElementRegistry = new Inspector.InspectorElementRegistry();

    /**
     * Sets the renderer for the inspector.
     */
    public function setInspectorRenderer(f:Inspector.InspectorRenderer):Void {
        inspectorRenderer = f;
    }

    /**
     * Registers a renderer specific to an inspector state (states of type
     * `type`, such as `DivInspectorState`).
     */
    public function registerInspectorElement<T>(type:Class<T>, factory:(Window, App) -> ((InspectorElementId, T, Window, App) -> IntoElement)):Void {
        inspectorElementRegistry.register(type, factory);
    }

    #end

    /**
     * The active window of this app (Rust `active_window`): the most
     * recently opened window of this app that is active.
     */
    public function activeWindow():Null<Window> {
        return Window.activeWindowOf(this);
    }

    /**
     * The open windows of this app, in the order they were opened (Rust
     * `windows`): those shown in the Ceramic screen and those with an OS
     * window of their own alike.
     */
    public function windows():Array<Window> {
        return Window.windowsOf(this);
    }

    /**
     * The open windows of this app from the one activated last to the one
     * activated first (Rust `window_stack`, front to back): a window comes
     * to the front when it becomes active, which for a window with an OS
     * window of its own is when the system gives it the keyboard focus.
     * `activeWindow()` is the first one that is active.
     */
    public function windowStack():Array<Window> {
        return Window.windowStackOf(this);
    }

    /**
     * Whether windows can be opened in an OS window of their own
     * (`WindowOptions.nativeWindow`): on desktop, and on the web inside
     * Electron. Elsewhere (mobile, a browser, headless) opening such a
     * window throws. Port addition: every GPUI window is an OS window.
     */
    public function supportsNativeWindows():Bool {
        return glaze.platform.CeramicPlatformWindow.supported();
    }

    /**
     * The displays of the desktop (Rust `displays`), empty where the
     * platform does not tell.
     */
    public function displays():Array<PlatformDisplay> {
        return platformOperations.displays();
    }

    /** The first display (Rust `primary_display`), null where the platform does not tell. */
    public function primaryDisplay():Null<PlatformDisplay> {
        final all = displays();
        return all.length > 0 ? all[0] : null;
    }

    final windowClosedObservers:SubscriberSet<(App) -> Bool> = new SubscriberSet();

    final lastWindowClosedObservers:SubscriberSet<(App) -> Bool> = new SubscriberSet();

    /**
     * Register a callback to be invoked when a window of this app is closed
     * (Rust `on_window_closed`). The window is no longer in `windows()`.
     */
    public function onWindowClosed(onClosed:(App) -> Void):Subscription {
        final subscriber = windowClosedObservers.insert(0, cx -> {
            onClosed(cx);
            return true;
        });
        subscriber.activate();
        return subscriber.subscription;
    }

    /**
     * Register a callback to be invoked when the last window of this app is
     * closed: the app decides whether it quits (`cx.quit()`) or stays (a
     * tray app, a macOS app that stays in the dock). Port addition: GPUI
     * apps test `cx.windows().is_empty()` in `on_window_closed`.
     */
    public function onLastWindowClosed(onClosed:(App) -> Void):Subscription {
        final subscriber = lastWindowClosedObservers.insert(0, cx -> {
            onClosed(cx);
            return true;
        });
        subscriber.activate();
        return subscriber.subscription;
    }

    /**
     * Called by a window of this app that was just closed (Rust: the
     * `window_closed_observers` run when a window is removed).
     */
    @:allow(glaze)
    function windowClosed(window:Window):Void {
        if (!windowClosedObservers.hasSubscribers(0) && !lastWindowClosedObservers.hasSubscribers(0))
            return;
        update(cx -> {
            windowClosedObservers.retain(0, callback -> callback(cx));
            if (lastWindowClosedObservers.hasSubscribers(0) && Window.windowsOf(this).length == 0)
                lastWindowClosedObservers.retain(0, callback -> callback(cx));
        });
    }

    /**
     * The text system of this app (Rust `cx.text_system()`). Add fonts with
     * `cx.textSystem().addFonts([bytes])`.
     */
    public function textSystem():TextSystem {
        if (_textSystem == null) {
            _textSystem = defaultTextSystem();
        }
        return _textSystem;
    }

    /**
     * Replaces the text system of this app (before opening windows).
     */
    public function setTextSystem(textSystem:TextSystem):Void {
        _textSystem = textSystem;
    }

    /**
     * The asset source of this app (Rust `cx.asset_source()`), used by
     * `svg()` and `img()` paths.
     */
    public function assetSource():AssetSource {
        if (_assetSource == null) {
            _assetSource = defaultAssetSource();
        }
        return _assetSource;
    }

    /**
     * Replaces the asset source of this app (Rust `Application::with_assets`).
     */
    public function setAssetSource(assetSource:AssetSource):Void {
        _assetSource = assetSource;
        _svgRenderer = null;
    }

    var _httpClient:Null<HttpClient> = null;

    /**
     * The HTTP client of this app (Rust `cx.http_client()`), used by `img()`
     * to load `Resource.Uri` images.
     *
     * By default, an app of the Ceramic platform (`CeramicDispatcher`) built
     * with Ceramic's `http` plugin gets a `CeramicHttpClient`, like a GPUI web
     * app gets `FetchHttpClient` from `gpui_platform::application()`. Other
     * apps (test dispatchers, or no `http` plugin) get GPUI's default
     * `NullHttpClient`, whose requests fail.
     */
    public function httpClient():HttpClient {
        if (_httpClient == null) {
            _httpClient = defaultHttpClient();
        }
        return _httpClient;
    }

    /**
     * Replaces the HTTP client of this app (Rust `set_http_client`,
     * `Application::with_http_client`).
     */
    public function setHttpClient(httpClient:HttpClient):Void {
        _httpClient = httpClient;
    }

    function defaultHttpClient():HttpClient {
        #if plugin_http
        if (Std.isOfType(dispatcher, CeramicDispatcher))
            return new CeramicHttpClient();
        #end
        return new HttpClient.NullHttpClient();
    }

    /**
     * The SVG renderer of this app.
     */
    public function svgRenderer():SvgRenderer {
        if (_svgRenderer == null) {
            _svgRenderer = new SvgRenderer(assetSource(), textSystem());
        }
        return _svgRenderer;
    }

    public function new(?dispatcher:PlatformDispatcher) {
        invokeHandlerCallback = invokeHandler;
        this.dispatcher = dispatcher != null ? dispatcher : new CeramicDispatcher();
        _backgroundExecutor = new BackgroundExecutor(this.dispatcher);
        _foregroundExecutor = new ForegroundExecutor(this.dispatcher);
        syncedAnimationEpoch = _backgroundExecutor.now();
        platformOperations = new glaze.platform.CeramicPlatformOperations();
        Glaze.app = this;
    }

/// Updates and effects

    /**
     * Runs `update` with effects batched: effects pushed during the update (and
     * nested updates) are flushed when the outermost update finishes.
     */
    public function update<R>(update:(App) -> R):R {
        startUpdate();
        var result:R;
        try {
            result = update(this);
        }
        catch (e:haxe.Exception) {
            pendingUpdates--;
            throw glaze.util.Exceptions.rethrow(e);
        }
        finishUpdate();
        return result;
    }

    @:allow(glaze)
    inline function startUpdate():Void {
        pendingUpdates++;
    }

    @:allow(glaze)
    function finishUpdate():Void {
        if (pendingUpdates == 1) {
            try {
                flushEffects();
            }
            catch (e:haxe.Exception) {
                pendingUpdates--;
                throw glaze.util.Exceptions.rethrow(e);
            }
        }
        pendingUpdates--;
    }

    /**
     * `true` while inside `update` (or while effects are flushed).
     */
    public inline function isUpdating():Bool {
        return pendingUpdates > 0;
    }

    @:allow(glaze)
    function pushEffect(effect:Effect):Void {
        switch effect {
            case Notify(emitter):
                if (pendingNotifications.exists(emitter))
                    return;
                pendingNotifications.set(emitter, true);
            case NotifyGlobalObservers(globalType):
                if (pendingGlobalNotifications.exists(globalType))
                    return;
                pendingGlobalNotifications.set(globalType, true);
            case _:
        }

        pendingEffects.push(effect);

        // Outside of any update (a timer, a tracker reaction...): flush right away
        if (pendingUpdates == 0) {
            startUpdate();
            finishUpdate();
        }
    }

    /**
     * Called at the end of `update` to complete any side effects such as
     * notifying observers, emitting events, etc. Effects can themselves cause
     * effects, so we continue looping until all effects are processed.
     */
    function flushEffects():Void {
        while (true) {
            releaseDroppedEntities();
            if (pendingEffectsHead < pendingEffects.length) {
                final effect = pendingEffects[pendingEffectsHead];
                pendingEffects[pendingEffectsHead] = null;
                pendingEffectsHead++;
                switch effect {
                    case Notify(emitter):
                        applyNotifyEffect(emitter);
                    case Emit(emitter, event):
                        applyEmitEffect(emitter, event);
                    case RefreshWindows:
                        applyRefreshEffect();
                    case NotifyGlobalObservers(globalType):
                        applyNotifyGlobalObserversEffect(globalType);
                    case Defer(callback):
                        applyDeferEffect(callback);
                    case EntityCreated(entity, typeId):
                        applyEntityCreatedEffect(entity, typeId);
                }
            }
            else {
                pendingEffects.resize(0);
                pendingEffectsHead = 0;
                if (onEffectsFlushed != null) {
                    runUnobserved(onEffectsFlushed);
                }
                if (pendingEffects.length == 0 && pendingReleases.length == 0) {
                    break;
                }
            }
        }
    }

    /**
     * Called at the start of each iteration of `flushEffects` to release
     * destroyed entities. We invoke any release observers, then dispose what
     * each entity owns (which may release child entities in turn).
     */
    function releaseDroppedEntities():Void {
        while (pendingReleases.length > 0) {
            final dropped = pendingReleases;
            pendingReleases = [];
            for (entity in dropped) {
                final slot = entity._slot;
                final entityId = slot.id;
                observers.remove(entityId);
                eventListeners.remove(entityId);
                windowInvalidatorsByEntity.remove(entityId);
                for (releaseCallback in releaseListeners.remove(entityId)) {
                    Autorun.unobserve();
                    try {
                        releaseCallback(entity, this);
                    }
                    catch (e:haxe.Exception) {
                        Autorun.reobserve();
                        throw glaze.util.Exceptions.rethrow(e);
                    }
                    Autorun.reobserve();
                }
                slot.releaseOwned();
                if (slot.parent != null) {
                    slot.parent.removeOwnedEntity(entity);
                    slot.parent = null;
                }
            }
        }
    }

    function applyNotifyEffect(emitter:Int):Void {
        pendingNotifications.remove(emitter);
        observers.retain(emitter, invokeHandlerCallback);
    }

    function applyEmitEffect(emitter:Int, event:Dynamic):Void {
        eventListeners.retain(emitter, listener -> {
            if (listener.eventType.matches(event)) {
                Autorun.unobserve();
                var keep = false;
                try {
                    keep = listener.handler(event, this);
                }
                catch (e:haxe.Exception) {
                    Autorun.reobserve();
                    throw glaze.util.Exceptions.rethrow(e);
                }
                Autorun.reobserve();
                return keep;
            }
            return true;
        });
    }

    function applyRefreshEffect():Void {
        if (onRefreshWindows != null) {
            runUnobserved(onRefreshWindows);
        }
    }

    function applyNotifyGlobalObserversEffect(globalType:Int):Void {
        pendingGlobalNotifications.remove(globalType);
        globalObservers.retain(globalType, invokeHandlerCallback);
    }

    function applyDeferEffect(callback:(App) -> Void):Void {
        runUnobserved(callback);
    }

    function applyEntityCreatedEffect(entity:Model, typeId:Int):Void {
        newEntityObservers.retain(typeId, observer -> {
            if (entity.destroyed)
                return true;
            Autorun.unobserve();
            try {
                observer(entity, this);
            }
            catch (e:haxe.Exception) {
                Autorun.reobserve();
                throw glaze.util.Exceptions.rethrow(e);
            }
            Autorun.reobserve();
            return true;
        });
    }

    /** `invokeHandler` as a callback, bound once (a bound method allocates a closure each time it is taken) */
    final invokeHandlerCallback:((App) -> Bool)->Bool;

    function invokeHandler(handler:(App) -> Bool):Bool {
        Autorun.unobserve();
        var keep = false;
        try {
            keep = handler(this);
        }
        catch (e:haxe.Exception) {
            Autorun.reobserve();
            throw glaze.util.Exceptions.rethrow(e);
        }
        Autorun.reobserve();
        return keep;
    }

    function runUnobserved(callback:(App) -> Void):Void {
        Autorun.unobserve();
        try {
            callback(this);
        }
        catch (e:haxe.Exception) {
            Autorun.reobserve();
            throw glaze.util.Exceptions.rethrow(e);
        }
        Autorun.reobserve();
    }

    /**
     * Schedules all windows in the application to be redrawn. This can be called
     * multiple times in an update cycle and still result in a single redraw.
     */
    public function refreshWindows():Void {
        pushEffect(RefreshWindows);
    }

    /**
     * Schedules the given function to be run at the end of the current effect cycle,
     * allowing entities that are currently on the stack to be returned to the app.
     */
    public function defer(f:(App) -> Void):Void {
        pushEffect(Defer(f));
    }

    /**
     * Tell GPUI that an entity has changed and observers of it should be notified.
     * Windows displaying the entity mark its view dirty.
     *
     * Like GPUI (`App::notify`, `WindowInvalidator::invalidate_view`), an
     * entity accessed during the last draw of a window (a view it rendered,
     * an entity read or updated while it drew) is invalidated in that window,
     * and the `Notify` effect is pushed only by a window that is not drawing:
     * a notify sent while that window draws reaches no observer (the view is
     * rendered again on the next frame, whatever causes it). An entity no
     * window accessed only pushes the effect.
     */
    public function notify(entityId:Int):Void {
        final invalidators = windowInvalidatorsByEntity.get(entityId);
        var live = false;
        var effect = false;
        if (invalidators != null) {
            // By index (a map iteration copies its values into an array on hxcpp)
            final list = invalidators.invalidators;
            for (i in 0...list.length) {
                live = true;
                if (list[i].invalidateView(entityId, this)) {
                    effect = true;
                }
            }
        }
        if (effect || !live) {
            pushEffect(Notify(entityId));
        }
        if (!live) {
            // Accessed by no window's last draw, but maybe by the draw in
            // progress (the first frame showing it): that window renders the
            // views that read it in its next frame, like GPUI renders its
            // uncached views on every frame
            final window = @:privateAccess Window.accessRecorder;
            if (window != null) {
                window.entityNotifiedWhileDrawing(entityId);
            }
        }
    }

/// Window invalidators

    /**
     * Registers the invalidator of a window displaying the given entity
     * (GPUI's `window_invalidators_by_entity`).
     */
    public function addWindowInvalidator(entityId:Int, windowId:Int, invalidator:WindowInvalidator):Void {
        var invalidators = windowInvalidatorsByEntity.get(entityId);
        if (invalidators == null) {
            invalidators = new EntityInvalidators();
            windowInvalidatorsByEntity.set(entityId, invalidators);
        }
        invalidators.set(windowId, invalidator);
    }

    /**
     * Unregisters the invalidator of a window for the given entity.
     */
    public function removeWindowInvalidator(entityId:Int, windowId:Int):Void {
        final invalidators = windowInvalidatorsByEntity.get(entityId);
        if (invalidators != null) {
            invalidators.remove(windowId);
        }
    }

/// Entities

    /**
     * Builds an entity that is owned by the application (Rust: `cx.new(|cx| ...)`).
     * The given function is invoked with the `Context` of the new entity.
     */
    public function newEntity<T:Model>(build:(Context<T>) -> T):Entity<T> {
        return newEntityIn(build, null);
    }

    @:allow(glaze)
    function newEntityIn<T:Model>(build:(Context<T>) -> T, parent:Null<EntitySlot>):Entity<T> {
        startUpdate();
        final cx = new Context<T>(this, nextEntityId++);
        var entity:T = null;
        try {
            entity = build(cx);
            attach(entity, cx, parent);
            Window.recordCreation(cx.id);
        }
        catch (e:haxe.Exception) {
            pendingUpdates--;
            throw glaze.util.Exceptions.rethrow(e);
        }
        final typeId = typeIdOf(Type.getClass(entity));
        if (newEntityObservers.hasSubscribers(typeId)) {
            pushEffect(EntityCreated(entity, typeId));
        }
        finishUpdate();
        return entity;
    }

    /**
     * Attaches a model constructed directly (without `newEntity`) to this app.
     */
    @:allow(glaze)
    function attachEntity(model:Model):Void {
        if (model._slot != null)
            return;
        attach(model, new Context<Model>(this, nextEntityId++), null);
    }

    function attach(model:Model, slot:EntitySlot, parent:Null<EntitySlot>):Void {
        if (model == null) {
            throw 'Entity build function returned null';
        }
        if (model._slot != null) {
            throw 'This model is already an entity (id ${model._slot.id})';
        }
        model._slot = slot;
        slot.model = model;
        if (parent != null) {
            slot.parent = parent;
            parent.ownEntity(model);
        }
    }

    /**
     * Updates the given entity. The function is passed the entity along with its
     * `Context`, inside an update (effects are batched).
     */
    public function updateEntity<T:Model, R>(entity:T, update:(T, Context<T>) -> R):R {
        final cx:Context<T> = cast entity.slot();
        Window.recordAccess(cx.id);
        startUpdate();
        var result:R;
        try {
            result = update(entity, cx);
        }
        catch (e:haxe.Exception) {
            pendingUpdates--;
            throw glaze.util.Exceptions.rethrow(e);
        }
        finishUpdate();
        return result;
    }

    @:allow(glaze)
    function releaseEntity(entity:Model):Void {
        pendingReleases.push(entity);
        if (pendingUpdates == 0) {
            startUpdate();
            finishUpdate();
        }
    }

/// Observers and subscribers

    /**
     * Arrange a callback to be invoked when the given entity calls `notify` on its
     * respective context.
     */
    public function observe<W:Model>(entity:Entity<W>, onNotify:(Entity<W>, App) -> Void):Subscription {
        return observeInternal(entity, (entity, cx) -> {
            onNotify(entity, cx);
            return true;
        });
    }

    @:allow(glaze)
    function newObserver(key:Int, value:(App) -> Bool):Subscription {
        final subscriber = observers.insert(key, value);
        defer(_ -> subscriber.activate());
        return subscriber.subscription;
    }

    @:allow(glaze)
    function observeInternal<W:Model>(entity:Entity<W>, onNotify:(Entity<W>, App) -> Bool):Subscription {
        final handle = entity.downgrade();
        return newObserver(entity.entityId(), cx -> {
            final entity = handle.upgrade();
            if (entity != null) {
                return onNotify(entity, cx);
            }
            return false;
        });
    }

    /**
     * Arrange for the given callback to be invoked whenever the given entity emits
     * an event of the given type.
     */
    public function subscribe<T:Model, E>(entity:Entity<T>, eventType:EventType<E>, onEvent:(Entity<T>, E, App) -> Void):Subscription {
        return subscribeInternal(entity, eventType, (entity, event, cx) -> {
            onEvent(entity, event, cx);
            return true;
        });
    }

    @:allow(glaze)
    function newSubscription(key:Int, value:EventListener):Subscription {
        final subscriber = eventListeners.insert(key, value);
        defer(_ -> subscriber.activate());
        return subscriber.subscription;
    }

    @:allow(glaze)
    function subscribeInternal<T:Model, E>(entity:Entity<T>, eventType:EventType<E>, onEvent:(Entity<T>, E, App) -> Bool):Subscription {
        final handle = entity.downgrade();
        return newSubscription(entity.entityId(), new EventListener(cast eventType, (event, cx) -> {
            final entity = handle.upgrade();
            if (entity != null) {
                return onEvent(entity, event, cx);
            }
            return false;
        }));
    }

    /**
     * Observe the release of an entity. The callback is invoked when the entity is
     * destroyed, before what it owns is disposed.
     */
    public function observeRelease<T:Model>(entity:Entity<T>, onRelease:(T, App) -> Void):Subscription {
        final subscriber = releaseListeners.insert(entity.entityId(), (entity, cx) -> onRelease(cast entity, cx));
        subscriber.activate();
        return subscriber.subscription;
    }

    /**
     * Arrange for the given function to be invoked whenever an entity of the
     * specified class is created (exact class, subclasses are not included).
     */
    public function observeNew<T:Model>(type:Class<T>, onNew:(T, Context<T>) -> Void):Subscription {
        final subscriber = newEntityObservers.insert(typeIdOf(type), (entity, cx) -> {
            cx.updateEntity((cast entity : T), onNew);
        });
        subscriber.activate();
        return subscriber.subscription;
    }

/// Executors

    /**
     * Returns the background executor.
     */
    public inline function backgroundExecutor():BackgroundExecutor {
        return _backgroundExecutor;
    }

    /**
     * Returns the foreground executor.
     */
    public inline function foregroundExecutor():ForegroundExecutor {
        return _foregroundExecutor;
    }

    /**
     * Spawns an async block on the main thread. The closure is invoked with the
     * app (`AsyncApp`) and returns the task it ends with
     * (see `ForegroundExecutor.spawn`).
     */
    public function spawn<R>(f:(AsyncApp) -> Task<R>):Task<R> {
        return _foregroundExecutor.spawn(() -> f(this));
    }

    /**
     * Whether the app runs on a `TestDispatcher`.
     */
    public inline function isTest():Bool {
        return _backgroundExecutor.isTest();
    }

/// Globals

    function globalCell(type:Class<Dynamic>):GlobalCell {
        return globalCellById(typeIdOf(type));
    }

    function globalCellById(typeId:Int):GlobalCell {
        var cell = globalsByType.get(typeId);
        if (cell == null) {
            cell = new GlobalCell();
            globalsByType.set(typeId, cell);
        }
        return cell;
    }

    /**
     * Check whether a global of the given type has been assigned.
     * Inside a tracker capture, the view reacts when it is set or removed.
     */
    public function hasGlobal<G>(type:Class<G>):Bool {
        return globalCell(type).value != null;
    }

    /**
     * Access the global of the given type. Throws if a global for that type has
     * not been assigned. Inside a tracker capture (render), the view reacts to
     * `setGlobal`, `updateGlobal` and `globalMut` on this type.
     */
    public function global<G>(type:Class<G>):G {
        final value:G = globalCell(type).value;
        if (value == null) {
            throw 'no state of type ${Type.getClassName(type)} exists';
        }
        return value;
    }

    /**
     * Access the global of the given type if a value has been assigned.
     */
    public function tryGlobal<G>(type:Class<G>):Null<G> {
        return globalCell(type).value;
    }

    /**
     * Read the global of the given type with the given function.
     */
    public function readGlobal<G, R>(type:Class<G>, read:(G, App) -> R):R {
        return read(global(type), this);
    }

    /**
     * Access the global of the given type mutably. Global observers and views
     * reading it are notified (the reaction happens later, after the mutation).
     */
    public function globalMut<G>(type:Class<G>):G {
        final typeId = typeIdOf(type);
        final cell = globalCellById(typeId);
        final value:G = @:privateAccess cell.unobservedValue;
        if (value == null) {
            throw 'no state of type ${Type.getClassName(type)} exists';
        }
        pushEffect(NotifyGlobalObservers(typeId));
        cell.invalidateValue();
        return value;
    }

    /**
     * Access the global of the given type mutably, creating it with its default
     * constructor if it has not been assigned yet.
     */
    public function defaultGlobal<G>(type:Class<G>):G {
        final typeId = typeIdOf(type);
        final cell = globalCellById(typeId);
        var value:G = @:privateAccess cell.unobservedValue;
        pushEffect(NotifyGlobalObservers(typeId));
        if (value == null) {
            value = Type.createInstance(type, []);
            cell.value = value;
        }
        else {
            cell.invalidateValue();
        }
        return value;
    }

    /**
     * Sets the value of the global of the given type (by default the class of `global`).
     */
    public function setGlobal<G>(global:G, ?type:Class<G>):Void {
        if (type == null) {
            type = Type.getClass(global);
        }
        final typeId = typeIdOf(type);
        final cell = globalCellById(typeId);
        pushEffect(NotifyGlobalObservers(typeId));
        if (@:privateAccess cell.unobservedValue == global) {
            cell.invalidateValue();
        }
        else {
            cell.value = global;
        }
    }

    /**
     * Remove the global of the given type from the app context and return it.
     */
    public function removeGlobal<G>(type:Class<G>):G {
        final typeId = typeIdOf(type);
        final cell = globalCellById(typeId);
        final value:G = @:privateAccess cell.unobservedValue;
        if (value == null) {
            throw 'no global added for ${Type.getClassName(type)}';
        }
        pushEffect(NotifyGlobalObservers(typeId));
        cell.value = null;
        return value;
    }

    /**
     * Updates the global of the given type in place. Global observers and views
     * reading it are notified.
     */
    public function updateGlobal<G, R>(type:Class<G>, update:(G, App) -> R):R {
        final typeId = typeIdOf(type);
        final cell = globalCellById(typeId);
        final value:G = @:privateAccess cell.unobservedValue;
        if (value == null) {
            throw 'no global registered of type ${Type.getClassName(type)}';
        }
        startUpdate();
        var result:R;
        try {
            result = update(value, this);
        }
        catch (e:haxe.Exception) {
            pendingUpdates--;
            throw glaze.util.Exceptions.rethrow(e);
        }
        pushEffect(NotifyGlobalObservers(typeId));
        cell.invalidateValue();
        finishUpdate();
        return result;
    }

    /**
     * Register a callback to be invoked when a global of the given type is updated.
     */
    public function observeGlobal<G>(type:Class<G>, f:(App) -> Void):Subscription {
        final subscriber = globalObservers.insert(typeIdOf(type), cx -> {
            f(cx);
            return true;
        });
        defer(_ -> subscriber.activate());
        return subscriber.subscription;
    }

/// Key bindings and actions (step 9)

    /**
     * The key bindings of the app (Rust: `Rc<RefCell<Keymap>>`), shared with
     * the windows' dispatch trees.
     */
    @:allow(glaze)
    final keymap:Keymap = new Keymap();

    var _actions:Null<ActionRegistry> = null;

    /**
     * The registry building actions by name, created on first use from every
     * registered action.
     */
    public var actions(get, never):ActionRegistry;
    function get_actions():ActionRegistry {
        if (_actions == null) {
            _actions = new ActionRegistry();
        }
        return _actions;
    }

    /**
     * Maps keybinding keystrokes to the platform keyboard layout.
     */
    public var keyboardMapper:PlatformKeyboardMapper = DummyKeyboardMapper.instance;

    /**
     * Register key bindings.
     */
    public function bindKeys(bindings:Array<KeyBinding>):Void {
        keymap.addBindings(bindings);
        pushEffect(RefreshWindows);
    }

    /**
     * Clear all key bindings in the app.
     */
    public function clearKeyBindings():Void {
        keymap.clear();
        pushEffect(RefreshWindows);
    }

    /**
     * Get all key bindings in the app.
     */
    public inline function keyBindings():Keymap {
        return keymap;
    }

    /**
     * Build an action from some arbitrary data, typically a keymap entry
     * (`data` is a value parsed by `haxe.Json.parse`). Throws `ActionBuildError`.
     */
    public function buildAction(name:String, ?data:Dynamic):Action {
        return actions.buildAction(name, data);
    }

    /**
     * Get all action names that have been registered. Note that registration
     * only allows for actions to be built dynamically, and is unrelated to
     * binding actions in the element tree.
     */
    public function allActionNames():Array<String> {
        return actions.allActionNames();
    }

    /**
     * Returns key bindings that match the given input, without checking
     * context, in precedence order.
     */
    public function allBindingsForInput(input:Array<Keystroke>):Array<KeyBinding> {
        return keymap.allBindingsForInput(input);
    }


/// Input and focus (steps 8 and 9)

    /**
     * Whether the event being dispatched should keep propagating
     * (Rust `propagate_event`). See `stopPropagation` and `propagate`.
     */
    public var propagateEvent:Bool = true;

    /**
     * The active drag, if something is being dragged (Rust `active_drag`).
     */
    public var activeDrag(default, set):Null<AnyDrag> = null;

    function set_activeDrag(drag:Null<AnyDrag>):Null<AnyDrag> {
        final previous = activeDrag;
        activeDrag = drag;
        if (previous != drag && !swappingDrag) {
            if (previous != null) dragEnding(previous);
            if (drag != null && drag.mayLeaveWindow) WindowDrag.started(drag, this);
        }
        return drag;
    }

    var swappingDrag:Bool = false;

    /**
     * Sets `activeDrag` for the time of a call that must not see it (GPUI
     * takes it out while the view of the drag is laid out and while a drop
     * predicate is asked), or puts it back: the drag neither starts nor ends.
     */
    @:allow(glaze)
    function swapActiveDrag(drag:Null<AnyDrag>):Void {
        swappingDrag = true;
        activeDrag = drag;
        swappingDrag = false;
    }

    /**
     * What a drag that may leave its window asks the desktop (port addition,
     * ADD-021): `glaze.platform.CeramicPlatformDesktop` unless another one is
     * given (an embedder, a test).
     */
    public var platformDesktop(get, set):PlatformDesktop;

    var _platformDesktop:Null<PlatformDesktop> = null;

    function get_platformDesktop():PlatformDesktop {
        if (_platformDesktop == null) _platformDesktop = new glaze.platform.CeramicPlatformDesktop(this);
        return _platformDesktop;
    }

    function set_platformDesktop(desktop:PlatformDesktop):PlatformDesktop {
        return _platformDesktop = desktop;
    }

    final dragEndedObservers:SubscriberSet<(AnyDrag, App) -> Bool> = new SubscriberSet();

    final endedDrags:Array<AnyDrag> = [];

    /**
     * Register a callback to be invoked when a drag is over (port addition,
     * ADD-021): dropped (`AnyDrag.dropped`), released over nothing that
     * takes it, or stopped (`AnyDrag.cancelled`). `AnyDrag.endWindow` and
     * `endPosition` say where the pointer was, `desktopPosition` too for a
     * drag that may leave its window. Called once the event that ended the
     * drag was dispatched, so after the drop listeners.
     */
    public function onDragEnded(onEnded:(AnyDrag, App) -> Void):Subscription {
        final subscriber = dragEndedObservers.insert(0, (drag, cx) -> {
            onEnded(drag, cx);
            return true;
        });
        subscriber.activate();
        return subscriber.subscription;
    }

    function dragEnding(drag:AnyDrag):Void {
        if (drag.ended)
            return;
        drag.ended = true;
        final window = drag.sourceWindow != null ? drag.window : null;
        drag.endWindow = window;
        final positionWindow = window != null ? window : drag.sourceWindow;
        if (positionWindow != null && !positionWindow.isDestroyed()) drag.endPosition = @:privateAccess positionWindow._mousePosition;
        if (drag.mayLeaveWindow) WindowDrag.ended(drag, this);
        if (!dragEndedObservers.hasSubscribers(0))
            return;
        endedDrags.push(drag);
        // (once the drop listeners ran: they are called after the drag is cleared)
        defer(cx -> {
            while (endedDrags.length > 0) {
                final ended = endedDrags.shift();
                dragEndedObservers.retain(0, callback -> callback(ended, cx));
            }
        });
        if (!isUpdating()) update(_ -> null);
    }

    var _reduceMotion:Bool = false;

    /**
     * The clock origin of synced animations (`Animation.repeatSynced()`), in seconds.
     */
    public var syncedAnimationEpoch(default, null):Float = 0;

    /**
     * Whether animations should be reduced: animation elements render a single
     * static frame (end state for oneshot animations, start state for repeating ones).
     */
    public inline function reduceMotion():Bool {
        return _reduceMotion;
    }

    /**
     * Sets whether animations should be reduced, and redraws the windows.
     */
    public function setReduceMotion(reduceMotion:Bool):Void {
        if (_reduceMotion != reduceMotion) {
            _reduceMotion = reduceMotion;
            refreshWindows();
        }
    }

    var _pendingInputTimeout:Float = Window.PENDING_INPUT_TIMEOUT;

    /**
     * How long a pending key sequence waits for its next keystroke before
     * the keys typed so far are replayed, in seconds (after the first key of
     * a chord like `cmd-k cmd-s`). 1 second by default, GPUI's
     * `PENDING_INPUT_TIMEOUT`.
     */
    public inline function pendingInputTimeout():Float {
        return _pendingInputTimeout;
    }

    /**
     * Sets `pendingInputTimeout()` for the key sequences that start or
     * advance from now on, in every window of the app (a countdown already
     * running keeps its duration). Port addition without GPUI equivalent,
     * where the duration is a constant.
     */
    public function setPendingInputTimeout(seconds:Float):Void {
        if (!(seconds > 0) || !Math.isFinite(seconds))
            throw 'The pending input timeout must be a positive number of seconds, got $seconds';
        _pendingInputTimeout = seconds;
    }

    var _pendingInputAlwaysTimesOut:Bool = false;

    /** See `setPendingInputAlwaysTimesOut`. */
    public inline function pendingInputAlwaysTimesOut():Bool {
        return _pendingInputAlwaysTimesOut;
    }

    /**
     * GPUI's rule (the default, `false`): the first keys of a key sequence
     * wait for the next key during `pendingInputTimeout()` only when they
     * have a binding of their own (`cmd-k` bound next to `cmd-k cmd-s`) or
     * when a text input would take the key as text; otherwise they wait
     * with no limit, until another key or a focus change. With `true`,
     * every unfinished sequence times out: after the delay the keys typed
     * so far are replayed as if no sequence had started, and the sequence is
     * forgotten. Applies to the sequences that start or advance from now on,
     * in every window of the app. Port addition without GPUI equivalent
     * (ADD-011).
     */
    public function setPendingInputAlwaysTimesOut(always:Bool):Void {
        _pendingInputAlwaysTimesOut = always;
    }

    /**
     * Group hitboxes of the elements being painted (Rust global `GroupHitboxes`).
     */
    @:allow(glaze)
    final groupHitboxes:Map<String, Array<Int>> = new Map();

    final globalActionListeners:Map<String, Array<(Action, DispatchPhase, App) -> Void>> = new Map();

    final keystrokeObservers:SubscriberSet<(KeystrokeEvent, Window, App) -> Bool> = new SubscriberSet();

    final keystrokeInterceptors:SubscriberSet<(KeystrokeEvent, Window, App) -> Bool> = new SubscriberSet();

    /**
     * Event handlers propagate events by default. Call this method to stop dispatching to
     * event handlers with a lower z-index (mouse) or higher in the tree (keyboard). This is
     * the opposite of `propagate`.
     */
    public inline function stopPropagation():Void {
        propagateEvent = false;
    }

    /**
     * Action handlers stop propagation by default during the bubble phase of action dispatch
     * dispatching to action handlers higher in the element tree. This is the opposite of
     * `stopPropagation`.
     */
    public inline function propagate():Void {
        propagateEvent = true;
    }

    /**
     * Is there currently something being dragged?
     */
    public inline function hasActiveDrag():Bool {
        return activeDrag != null;
    }

    /**
     * Gets the cursor style of the currently active drag operation.
     */
    public function activeDragCursorStyle():Null<CursorStyle> {
        return activeDrag != null ? activeDrag.cursorStyle : null;
    }

    /**
     * Stops active drag and clears any related effects.
     */
    public function stopActiveDrag(window:Window):Bool {
        final drag = activeDrag;
        if (drag != null) {
            drag.cancelled = true;
            activeDrag = null;
            window.refresh();
            // (the window that paints it is not always the one that stops it)
            if (drag.window != null && drag.window != window && !drag.window.isDestroyed()) drag.window.refresh();
            if (drag.sourceWindow != null && drag.sourceWindow != window && !drag.sourceWindow.isDestroyed()) drag.sourceWindow.refresh();
            return true;
        }
        return false;
    }

    /**
     * Obtain a new `FocusHandle`, which allows you to track and manipulate the keyboard focus
     * for elements rendered within this window.
     */
    public function focusHandle():FocusHandle {
        return new FocusHandle();
    }

    /**
     * The system clipboard used by `readFromClipboard` / `writeToClipboard`
     * (Rust: the platform). `CeramicClipboard` by default, a `TestClipboard`
     * for tests.
     */
    public var platformClipboard:PlatformClipboard = new CeramicClipboard();

    /**
     * Reads data from the platform clipboard.
     */
    public function readFromClipboard():Null<ClipboardItem> {
        return platformClipboard.readFromClipboard();
    }

    /**
     * Writes data to the platform clipboard.
     */
    public function writeToClipboard(item:ClipboardItem):Void {
        platformClipboard.writeToClipboard(item);
    }

    /**
     * Opens URLs for `openUrl` (Rust: the platform). By default, the Ceramic
     * backend's `openUrl` (the system's handler, a new tab on the web).
     */
    public var platformOpenUrl:(String) -> Void = defaultOpenUrl;

    /**
     * Opens the given URL in the system's default handler (browser).
     */
    public function openUrl(url:String):Void {
        platformOpenUrl(url);
    }

    static function defaultOpenUrl(url:String):Void {
        ceramic.App.app.backend.openUrl(url);
    }

    /**
     * The application operations of the platform (Rust: the `Platform`
     * trait): quitting, activating, path prompts and menus.
     * `CeramicPlatformOperations` by default, a `TestPlatformOperations` for
     * tests. Setting it registers `shutdown` as its quit callback, like
     * `Application::run` does with `on_quit`.
     */
    public var platformOperations(default, set):PlatformOperations;
    function set_platformOperations(operations:PlatformOperations):PlatformOperations {
        platformOperations = operations;
        if (operations != null) {
            operations.onQuit(() -> shutdown());
            initAppMenus(operations);
        }
        return operations;
    }

    /**
     * Rust `init_app_menus` (src/platform/app_menu.rs), run by `App::new`
     * on its platform: opening an application menu clears the pending
     * keystrokes, a menu item is enabled when its action is available, and
     * choosing it dispatches its action.
     */
    function initAppMenus(operations:PlatformOperations):Void {
        operations.onWillOpenAppMenu(() -> update(cx -> cx.clearPendingKeystrokes()));
        operations.onValidateAppMenuCommand(action -> update(cx -> cx.isActionAvailable(action)));
        operations.onAppMenuAction(action -> update(cx -> cx.dispatchAction(action)));
    }

    /**
     * Clears the pending keystrokes of every window of this app (Rust
     * `clear_pending_keystrokes`).
     */
    @:allow(glaze)
    function clearPendingKeystrokes():Void {
        for (window in Window.windows.copy()) {
            if (window.app == this && !window.isDestroyed()) {
                window.clearPendingKeystrokes(this);
            }
        }
    }

    /**
     * Checks if the given action is bound in the current context, as defined
     * by the app's current focus, the bindings in the element tree, and any
     * global action listeners (Rust `is_action_available`).
     */
    public function isActionAvailable(action:Action):Bool {
        var actionAvailable = false;
        final window = activeWindow();
        if (window != null) {
            actionAvailable = window.isActionAvailable(action, this);
        }
        return actionAvailable || globalActionListeners.exists(Type.getClassName(Type.getClass(action)));
    }

    /**
     * Dispatch an action to the currently active window or global action
     * handler (Rust `dispatch_action`).
     */
    public function dispatchAction(action:Action):Void {
        final window = activeWindow();
        if (window != null) {
            window.dispatchAction(action.boxedClone(), this);
        }
        else {
            dispatchGlobalAction(action);
        }
    }

    function dispatchGlobalAction(action:Action):Void {
        propagateEvent = true;

        final captureListeners = globalActionListenersFor(Type.getClass(action));
        if (captureListeners != null) {
            for (listener in captureListeners) {
                listener(action, Capture, this);
                if (!propagateEvent) {
                    break;
                }
            }
        }

        if (propagateEvent) {
            final bubbleListeners = globalActionListenersFor(Type.getClass(action));
            if (bubbleListeners != null) {
                var i = bubbleListeners.length - 1;
                while (i >= 0) {
                    bubbleListeners[i](action, Bubble, this);
                    i--;
                    if (!propagateEvent) {
                        break;
                    }
                }
            }
        }
    }

    final quitObservers:SubscriberSet<(App) -> Null<AnyTask>> = new SubscriberSet();

    var _quitting:Bool = false;

    /**
     * Gracefully quit the application via the platform's standard routine
     * (Rust `quit`). Where the platform quits, `shutdown` runs first.
     */
    public function quit():Void {
        platformOperations.quit();
    }

    /**
     * Whether `shutdown` has run (Rust: the `quitting` flag).
     */
    public inline function isQuitting():Bool {
        return _quitting;
    }

    /**
     * Register a callback to be invoked when the application is about to
     * quit (Rust `on_app_quit`). It is not possible to cancel the quit event
     * at this point. The callback may return a task: the platform quits once
     * every returned task completes, or after `SHUTDOWN_TIMEOUT` (Rust blocks
     * up to that long; the port cannot block, the quit waits instead).
     */
    public function onAppQuit(onQuit:(App) -> Null<AnyTask>):Subscription {
        final subscriber = quitObservers.insert(0, onQuit);
        subscriber.activate();
        return subscriber.subscription;
    }

    /** Rust `SHUTDOWN_TIMEOUT`, in seconds. */
    public static inline final SHUTDOWN_TIMEOUT:Float = 0.1;

    /**
     * Runs the quit observers and flushes the effects (Rust `shutdown`,
     * called by the platform when it quits). Returns a task that completes
     * once every observer task completed, or `SHUTDOWN_TIMEOUT` passed.
     * Windows stay open: the process ends right after.
     */
    public function shutdown():Task<Unit> {
        final tasks:Array<AnyTask> = [];
        for (observer in quitObservers.remove(0)) {
            final task = observer(this);
            if (task != null)
                tasks.push(task);
        }
        flushEffects();
        _quitting = true;
        final done = new Task<Unit>();
        var remaining = tasks.length;
        if (remaining == 0) {
            done.resolve(Unit.unit);
            return done;
        }
        final timeout = _backgroundExecutor.timer(SHUTDOWN_TIMEOUT);
        timeout.then(_ -> {
            trace('timed out waiting on app_will_quit');
            done.resolve(Unit.unit);
        });
        for (task in tasks) {
            task.onComplete(() -> {
                remaining--;
                if (remaining == 0) {
                    timeout.cancel();
                    done.resolve(Unit.unit);
                }
            });
        }
        return done;
    }

    /**
     * Instructs the platform to activate the application by bringing it to
     * the foreground (Rust `activate`).
     */
    public function activate(ignoringOtherApps:Bool):Void {
        platformOperations.activate(ignoringOtherApps);
    }

    /**
     * Displays a platform modal for selecting paths (Rust `prompt_for_paths`).
     * When one or more paths are selected, the task resolves with them; when
     * cancelled, with `null`. The task fails where the platform cannot show
     * the modal (the web, or a Ceramic app without the `dialogs` plugin).
     */
    public function promptForPaths(options:PathPromptOptions):Task<Null<Array<String>>> {
        return platformOperations.promptForPaths(options);
    }

    /**
     * Displays a platform modal for selecting a new path where a file can be
     * saved (Rust `prompt_for_new_path`). The provided directory is the
     * initial location. When a path is selected, the task resolves with it;
     * when cancelled, with `null`. The task fails where the platform cannot
     * show the modal.
     */
    public function promptForNewPath(directory:String, ?suggestedName:String):Task<Null<String>> {
        return platformOperations.promptForNewPath(directory, suggestedName);
    }

    /**
     * Returns `true` if the platform file picker supports selecting a mix of
     * files and directories (Rust `can_select_mixed_files_and_dirs`).
     */
    public function canSelectMixedFilesAndDirs():Bool {
        return platformOperations.canSelectMixedFilesAndDirs();
    }

    /**
     * Sets the menu bar for this application (Rust `set_menus`). This will
     * replace any existing menu bar.
     */
    public function setMenus(menus:Array<Menu>):Void {
        platformOperations.setMenus(menus, keymap);
    }

    /**
     * Gets the menu bar for this application (Rust `get_menus`).
     */
    public function getMenus():Null<Array<OwnedMenu>> {
        return platformOperations.getMenus();
    }

    /**
     * Sets the right click menu for the app icon in the dock (Rust
     * `set_dock_menu`). Its items dispatch their action like the menu bar
     * items.
     */
    public function setDockMenu(menus:Array<Menu.MenuItem>):Void {
        platformOperations.setDockMenu(menus, keymap);
    }

    /**
     * Performs the action associated with the given dock menu item, only
     * used on Windows for now (Rust `perform_dock_menu_action`).
     */
    public function performDockMenuAction(action:Int):Void {
        platformOperations.performDockMenuAction(action);
    }

    /**
     * Returns the appearance of the application's windows (Rust
     * `window_appearance`).
     */
    public function windowAppearance():WindowAppearance {
        return platformOperations.windowAppearance();
    }

    /**
     * Returns whether the user has configured scrollbars to auto-hide at the
     * platform level (Rust `should_auto_hide_scrollbars`).
     */
    public function shouldAutoHideScrollbars():Bool {
        return platformOperations.shouldAutoHideScrollbars();
    }

    /**
     * Sets the application's process-wide identity and user-visible name
     * (Rust `set_app_identity`). The identifier is used for platform identity
     * mechanisms such as the Windows AppUserModelID. The name is used
     * wherever the operating system presents the application to the user.
     * Call this once, early in startup, before opening windows or posting
     * notifications.
     */
    public function setAppIdentity(identifier:String, name:String):Void {
        platformOperations.setAppIdentity(identifier, name);
    }

    /**
     * Posts a notification to the operating system's notification center
     * (Rust `show_system_notification`). Posting a notification whose tag
     * matches an earlier one replaces that notification where the platform
     * supports it. No-op on platforms without notification support, or when
     * delivery is unavailable (e.g. authorization was denied).
     */
    public function showSystemNotification(notification:SystemNotification):Void {
        platformOperations.showSystemNotification(notification);
    }

    /**
     * Removes the delivered or pending notification with this tag (Rust
     * `dismiss_system_notification`). Best-effort: some platforms cannot
     * retract a notification once shown, in which case it ages out of the
     * notification center on its own.
     */
    public function dismissSystemNotification(tag:String):Void {
        platformOperations.dismissSystemNotification(tag);
    }

    /**
     * Registers the handler invoked when the user activates a system
     * notification, either by clicking its body or one of its action
     * buttons (Rust `on_system_notification_response`). Subsequent
     * registrations replace the handler.
     */
    public function onSystemNotificationResponse(callback:(SystemNotificationResponse, App) -> Void):Void {
        platformOperations.onSystemNotificationResponse(response -> callback(response, this));
    }

    /**
     * Register a global listener for actions of exactly the given class, invoked in the
     * bubble phase after the window's element listeners.
     */
    public function onAction<A:Action>(actionType:Class<A>, listener:(A, App) -> Void):Void {
        final name = Type.getClassName(actionType);
        var listeners = globalActionListeners.get(name);
        if (listeners == null) {
            listeners = [];
            globalActionListeners.set(name, listeners);
        }
        listeners.push((action, phase, cx) -> {
            if (phase == Bubble) {
                listener(cast action, cx);
            }
        });
    }

    @:allow(glaze)
    function globalActionListenersFor(actionType:Class<Dynamic>):Null<Array<(Action, DispatchPhase, App) -> Void>> {
        final listeners = globalActionListeners.get(Type.getClassName(actionType));
        return listeners != null ? listeners.copy() : null;
    }

    /**
     * Register a callback to be invoked when a keystroke is received by the application
     * in any window. Note that this fires after all other action and event mechanisms have resolved
     * and that this API will not be invoked if the event's propagation is stopped.
     */
    public function observeKeystrokes(f:(KeystrokeEvent, Window, App) -> Void):Subscription {
        final subscriber = keystrokeObservers.insert(0, (event, window, cx) -> {
            f(event, window, cx);
            return true;
        });
        subscriber.activate();
        return subscriber.subscription;
    }

    /**
     * Register a callback to be invoked when a keystroke is received by the application
     * in any window, before any other mechanism: calling `stopPropagation` stops the keystroke.
     */
    public function interceptKeystrokes(f:(KeystrokeEvent, Window, App) -> Void):Subscription {
        final subscriber = keystrokeInterceptors.insert(0, (event, window, cx) -> {
            f(event, window, cx);
            return true;
        });
        subscriber.activate();
        return subscriber.subscription;
    }

    @:allow(glaze)
    function dispatchKeystrokeObservers(keystroke:Keystroke, inputPreference:InputPreference, action:Null<Action>, contextStack:Array<KeyContext>, window:Window):Void {
        final event = new KeystrokeEvent(keystroke, inputPreference, action, contextStack);
        keystrokeObservers.retain(0, callback -> callback(event, window, this));
    }

    @:allow(glaze)
    function dispatchKeystrokeInterceptors(keystroke:Keystroke, inputPreference:InputPreference, contextStack:Array<KeyContext>, window:Window):Void {
        final event = new KeystrokeEvent(keystroke, inputPreference, null, contextStack);
        keystrokeInterceptors.retain(0, callback -> callback(event, window, this));
    }

}

/**
 * The window invalidators of an entity by window id (the map they were in,
 * as two arrays: few windows, iterated on every notify without allocating).
 */
private class EntityInvalidators {

    public final windowIds:Array<Int> = [];

    public final invalidators:Array<WindowInvalidator> = [];

    public function new() {}

    public function set(windowId:Int, invalidator:WindowInvalidator):Void {
        final index = windowIds.indexOf(windowId);
        if (index != -1) {
            invalidators[index] = invalidator;
        }
        else {
            windowIds.push(windowId);
            invalidators.push(invalidator);
        }
    }

    public function remove(windowId:Int):Bool {
        final index = windowIds.indexOf(windowId);
        if (index == -1)
            return false;
        windowIds.splice(index, 1);
        invalidators.splice(index, 1);
        return true;
    }

}

// New code for the Haxe port of GPUI: GPUI's `PlatformWindow` (gpui-pre
// 0.3.10, src/platform.rs, Zed Industries, Apache-2.0) on an OS window
// opened by Ceramic (`ceramic.Window`). See NOTICE.md.
package glaze.platform;

/**
 * The `PlatformWindow` of a Glaze window shown in an OS window of its own, a
 * `ceramic.Window`: created from `WindowOptions.nativeWindow` (the Glaze
 * window owns it and closes it), or an existing one given as
 * `WindowOptions.ceramicWindow` (left open when the Glaze window closes).
 *
 * - The render texture of the Glaze window is the `content` of the
 *   `ceramic.Window`: Ceramic draws it to the window as it is, with no copy
 *   (`SceneRenderable.presentExternally`). A window that is not rendered to
 *   a texture has its renderable mounted in the `ceramic.Window` instead.
 * - The size and the density of the `ceramic.Window` are the size and the
 *   scale factor of the Glaze window (`resize` event).
 * - Its mouse events go to the Glaze window through `GlazeInput`, in the
 *   coordinates of the window. Keys and text go to the Glaze window of the
 *   OS window that has the keyboard focus (`ceramic.App.focusedWindow`).
 * - Its focus is the active state of the Glaze window, its close request
 *   asks the Glaze window (`Window.onWindowShouldClose`).
 */
class CeramicPlatformWindow implements PlatformWindow {

    /** The Glaze windows that have a `ceramic.Window`, to find the one of a given `ceramic.Window` */
    static final bound:Array<CeramicPlatformWindow> = [];

    /**
     * Whether the app can open OS windows (`ceramic.App.supportsMultipleWindows`:
     * desktop, and the web inside Electron).
     */
    public static function supported():Bool {
        final app = ceramic.App.app;
        return app != null && app.supportsMultipleWindows;
    }

    /**
     * The Glaze window shown in `ceramicWindow`, or null.
     */
    public static function glazeWindowOf(ceramicWindow:ceramic.Window):Null<Window> {
        if (ceramicWindow == null)
            return null;
        for (i in 0...bound.length) {
            final platformWindow = bound[i];
            if (platformWindow.ceramicWindow == ceramicWindow)
                return platformWindow.window;
        }
        return null;
    }

    /**
     * Opens an OS window for a Glaze window with these options. Throws when
     * the app cannot open windows (`supported()`) or when the system refuses.
     */
    public static function open(options:glaze.Window.WindowOptions):CeramicPlatformWindow {
        final native = options.nativeWindow;
        if (!supported())
            throw 'Glaze: this platform cannot open OS windows (WindowOptions.nativeWindow), check App.supportsNativeWindows() first';
        var parent:ceramic.RenderTarget = null;
        if (native.parent != null) {
            final parentPlatform = Std.downcast(native.parent.platformWindow, CeramicPlatformWindow);
            parent = parentPlatform != null ? parentPlatform.ceramicWindow : ceramic.App.app.screen;
        }
        final width = native.width != null ? native.width : options.width;
        final height = native.height != null ? native.height : options.height;
        final position = native.trafficLightPosition;
        final ceramicOptions:ceramic.WindowOptions = {
            title: native.title,
            x: native.x != null ? native.x : ceramic.Settings.WINDOW_POSITION_UNDEFINED,
            y: native.y != null ? native.y : ceramic.Settings.WINDOW_POSITION_UNDEFINED,
            width: Math.round(width),
            height: Math.round(height),
            minWidth: Math.round(native.minWidth),
            minHeight: Math.round(native.minHeight),
            resizable: native.resizable != null ? native.resizable : options.isResizable,
            borderless: native.borderless,
            borderlessShadow: native.borderlessShadow,
            hidden: native.hidden,
            titleBarStyle: native.titleBarStyle,
            trafficLightX: position != null ? position.x : -1,
            trafficLightY: position != null ? position.y : -1,
            utility: native.utility,
            alwaysOnTop: native.alwaysOnTop,
            focusable: native.focusable,
            transparent: native.transparent,
            parent: parent
        };
        final ceramicWindow = ceramic.App.app.createWindow(ceramicOptions);
        if (ceramicWindow == null)
            throw 'Glaze: the OS window could not be opened';
        if (native.ignoresMouse) ceramicWindow.setIgnoresMouse(true);
        final platformWindow = new CeramicPlatformWindow(ceramicWindow, true);
        platformWindow.titleBarStyle = native.titleBarStyle;
        platformWindow.trafficLightX = ceramicOptions.trafficLightX;
        platformWindow.trafficLightY = ceramicOptions.trafficLightY;
        return platformWindow;
    }

    /** The OS window. */
    public final ceramicWindow:ceramic.Window;

    /** Whether the Glaze window closes the OS window when it closes. */
    public final owned:Bool;

    /** The Glaze window shown in the OS window (null before `attach` and after `close`). */
    public var window(default, null):Null<Window> = null;

    /** Owner of the listeners on the `ceramic.Window`: destroyed by `close()` */
    var listeners:Null<ceramic.Entity> = null;

    var renderable:Null<SceneRenderable> = null;

    var closed:Bool = false;

    final rect = new ceramic.Rect();

    /**
     * macOS: the style of the title bar the window was opened with, and
     * where its window buttons are (negative: the place the system gives).
     * `DEFAULT` for a `ceramic.Window` opened elsewhere.
     */
    public var titleBarStyle(default, null):ceramic.TitleBarStyle = ceramic.TitleBarStyle.DEFAULT;

    public var trafficLightX(default, null):Float = -1;

    public var trafficLightY(default, null):Float = -1;

    /**
     * @param ceramicWindow The OS window
     * @param owned Whether `close()` closes it
     */
    public function new(ceramicWindow:ceramic.Window, owned:Bool) {
        if (ceramicWindow == null || ceramicWindow.destroyed)
            throw 'Glaze: the ceramic.Window of a window is closed';
        if (glazeWindowOf(ceramicWindow) != null)
            throw 'Glaze: this ceramic.Window already shows a Glaze window';
        this.ceramicWindow = ceramicWindow;
        this.owned = owned;
    }

    public function attach(window:Window):Void {
        this.window = window;
        bound.push(this);
        final listeners = new ceramic.Entity();
        this.listeners = listeners;
        final ceramicWindow = this.ceramicWindow;
        ceramicWindow.onResize(listeners, () -> {
            if (!window.isDestroyed()) window.platformWindowResized();
        });
        ceramicWindow.onMove(listeners, () -> {
            if (!window.isDestroyed()) window.platformWindowMoved();
        });
        ceramicWindow.onFocusChange(listeners, focused -> {
            if (!window.isDestroyed()) window.platformWindowActiveChanged(focused);
        });
        ceramicWindow.onVisibleChange(listeners, _ -> {
            // Shown again (or restored): maximized and minimized states may have changed
            if (!window.isDestroyed()) window.refresh();
        });
        // (a `ceramic.Window` nobody listens to the close requests of closes itself)
        ceramicWindow.onCloseRequest(listeners, () -> {
            if (!window.isDestroyed()) window.platformWindowCloseRequested();
        });
        ceramicWindow.onMouseDown(listeners, (buttonId, x, y) -> GlazeInput.windowMouseDown(window, buttonId, x, y));
        ceramicWindow.onMouseUp(listeners, (buttonId, x, y) -> GlazeInput.windowMouseUp(window, buttonId, x, y));
        ceramicWindow.onMouseMove(listeners, (x, y) -> GlazeInput.windowMouseMove(window, x, y));
        ceramicWindow.onMouseScroll(listeners, (deltaX, deltaY, unit) -> {
            GlazeInput.windowMouseScroll(window, ceramicWindow.mouseX, ceramicWindow.mouseY, deltaX, deltaY, unit, ceramicWindow.mouseScrollPhase);
        });
        ceramicWindow.onMouseLeave(listeners, () -> GlazeInput.windowMouseLeave(window));
        // Closed by someone else (its owner, a parent window that closes):
        // the Glaze window goes with it
        ceramicWindow.onDestroy(listeners, _ -> {
            if (!closed) {
                closed = true;
                release();
                if (!window.isDestroyed()) window.platformWindowClosed();
            }
        });
    }

    public function present(renderable:SceneRenderable):Void {
        this.renderable = renderable;
        renderable.presentExternally(ceramicWindow, texture -> {
            // The texture the scene is drawn into is what the window shows;
            // without one, the renderable draws into the window's own texture
            if (!ceramicWindow.destroyed) ceramicWindow.content = texture;
        });
    }

    public inline function contentWidth():Float {
        return ceramicWindow.width;
    }

    public inline function contentHeight():Float {
        return ceramicWindow.height;
    }

    public inline function scaleFactor():Float {
        return ceramicWindow.density;
    }

    public function bounds():Bounds {
        return new Bounds(new Point(ceramicWindow.x, ceramicWindow.y), new Size(ceramicWindow.width, ceramicWindow.height));
    }

    public function setBounds(bounds:Bounds):Void {
        if (ceramicWindow.destroyed)
            return;
        final x = Math.round(bounds.origin.x);
        final y = Math.round(bounds.origin.y);
        if (x != ceramicWindow.x || y != ceramicWindow.y) ceramicWindow.setPosition(x, y);
        final width = Math.round(bounds.size.width);
        final height = Math.round(bounds.size.height);
        if (width != ceramicWindow.width || height != ceramicWindow.height) ceramicWindow.setSize(width, height);
    }

    public function displayBounds():Null<Bounds> {
        ceramicWindow.displayBounds(rect);
        if (rect.width <= 0 || rect.height <= 0)
            return null;
        return new Bounds(new Point(rect.x, rect.y), new Size(rect.width, rect.height));
    }

    public inline function isActive():Bool {
        return ceramicWindow.focused;
    }

    public inline function isVisible():Bool {
        return ceramicWindow.visible;
    }

    public inline function isMinimized():Bool {
        return ceramicWindow.minimized;
    }

    public inline function isMaximized():Bool {
        return ceramicWindow.maximized;
    }

    public inline function isFullscreen():Bool {
        return ceramicWindow.fullscreen;
    }

    public function activate():Void {
        ceramicWindow.activate();
    }

    public function minimize():Void {
        ceramicWindow.minimize();
    }

    public function maximize():Void {
        ceramicWindow.maximize();
    }

    public function restore():Void {
        ceramicWindow.restore();
    }

    public function setFullscreen(fullscreen:Bool):Void {
        ceramicWindow.fullscreen = fullscreen;
    }

    public function show():Void {
        ceramicWindow.show();
    }

    public function hide():Void {
        ceramicWindow.hide();
    }

    public inline function title():Null<String> {
        return ceramicWindow.title;
    }

    public function setTitle(title:String):Void {
        ceramicWindow.title = title;
    }

    public function showWindowMenu(x:Float, y:Float):Void {
        ceramicWindow.showWindowMenu(x, y);
    }

    public function setHitRegions(regions:Array<Float>):Void {
        ceramicWindow.setHitRegions(regions);
    }

    public function close():Void {
        if (closed)
            return;
        closed = true;
        release();
        if (!ceramicWindow.destroyed) {
            ceramicWindow.content = null;
            if (owned) {
                ceramicWindow.close();
            }
            else {
                // Left to its owner, as it was before the Glaze window
                ceramicWindow.setHitRegions([]);
            }
        }
    }

    /** Stops listening to the OS window. */
    function release():Void {
        bound.remove(this);
        if (listeners != null) {
            listeners.destroy();
            listeners = null;
        }
    }

}

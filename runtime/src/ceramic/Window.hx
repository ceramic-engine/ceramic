package ceramic;

import ceramic.ReadOnlyArray;
import ceramic.Shortcuts.*;
import tracker.Observable;

using ceramic.Extensions;

/**
 * A window of the system opened by the app, besides its main window.
 *
 * The main window is still handled by `screen` and `settings`: a `Window` is
 * another one, created with `app.createWindow()` where the platform can open
 * more windows (`app.supportsMultipleWindows`: desktop, and the web inside
 * Electron).
 *
 * A window is a `RenderTarget`: visuals are mounted in it like on screen, and
 * their coordinates are the logical units of the window, from its top left
 * corner.
 *
 * ```haxe
 * var window = app.createWindow({ title: 'Tools', width: 320, height: 240 });
 * if (window != null) {
 *     var quad = new Quad();
 *     quad.size(100, 100);
 *     quad.color = Color.RED;
 *     window.add(quad); // same as: quad.renderTarget = window
 *
 *     quad.onPointerDown(this, info -> trace('down at ${info.x}, ${info.y}'));
 *     window.onResize(this, () -> trace('now ${window.width} x ${window.height}'));
 *     window.onCloseRequest(this, () -> window.close());
 * }
 * ```
 *
 * The visuals of a window are rendered into a texture the window owns
 * (`renderTexture`), which is then drawn to the window once per rendered
 * frame. Pointer events of these visuals (`onPointerDown()`, `onPointerOver()`...)
 * work as on screen, and the window has its own mouse and pointer events.
 * Keyboard and text input stay global to the app (`app.input`, `app.textInput`):
 * `app.focusedWindow` tells which window the keys are typed in.
 *
 * @see App#createWindow
 * @see WindowOptions
 */
@:allow(ceramic.App)
@:allow(ceramic.Visual)
@:allow(ceramic.Screen)
#if lua
@dynamicEvents
@:dce
#end
class Window extends Entity implements Observable implements RenderTarget {

    /**
     * `true` once a window was created: lets `Visual` skip any check about
     * windows in an app that never opens one.
     */
    @:noCompletion public static var everCreated(default, null):Bool = false;

/// Render target

    /**
     * Visuals added directly to this window (via `window.add()` or `visual.renderTarget = window`).
     * Like a visual's `children`, this lists direct additions only, not their descendants.
     */
    public var visuals(get, never):ReadOnlyArray<Visual>;
    inline function get_visuals():ReadOnlyArray<Visual> {
        return rootVisuals;
    }

    var rootVisuals:Array<Visual> = [];

    /**
     * Add a visual to this window so that it gets mounted and rendered in it
     * (same as `visual.renderTarget = window`). If the visual has a parent, it is removed from it first.
     */
    public function add(visual:Visual):Void {
        if (destroyed) return;
        if (visual.parent != null) visual.parent.remove(visual);
        visual.renderTarget = this;
    }

    /**
     * Remove a visual previously added to this window, which unmounts it (same as `visual.renderTarget = null`).
     */
    public function remove(visual:Visual):Void {
        if (visual.parent == null && visual.renderTarget == this) visual.renderTarget = null;
    }

/// Events

    /**
     * The size or the density of the window changed: `width`, `height` and
     * `density` are up to date, and `renderTexture` is a new texture.
     */
    @event function resize();

    /**
     * The window moved on the desktop: `x` and `y` are up to date.
     * Emitted at the start of a frame.
     */
    @event function move();

    /**
     * The window got or lost the keyboard focus of the system.
     * Emitted at the start of a frame, in order with the input events.
     * See `focused` and `app.focusedWindow`.
     */
    @event function focusChange(focused:Bool);

    /**
     * The window became visible, or stopped being visible (hidden or
     * minimized). Emitted at the start of a frame. See `visible`.
     */
    @event function visibleChange(visible:Bool);

    /**
     * The user asked to close the window (its close button, a shortcut of
     * the system). The app decides what happens: `close()` destroys the
     * window. A window nobody listens to this event of is closed.
     */
    @event function closeRequest();

    /**
     * A mouse button was pressed in the window. Coordinates are in the
     * logical units of the window.
     */
    @event function mouseDown(buttonId:Int, x:Float, y:Float);

    /**
     * A mouse button was released. Coordinates are in the logical units of
     * the window.
     */
    @event function mouseUp(buttonId:Int, x:Float, y:Float);

    /**
     * The mouse moved over the window (or while a button pressed in it is
     * held). Coordinates are in the logical units of the window.
     */
    @event function mouseMove(x:Float, y:Float);

    /**
     * The mouse wheel was used over the window (see `Screen.mouseWheel`).
     */
    @event function mouseWheel(x:Float, y:Float);

    /**
     * Scrolling over the window with the deltas as the device reports them
     * (see `Screen.mouseScroll`). `mouseScrollPhase` gives the phase of the
     * gesture while the event is emitted.
     */
    @event function mouseScroll(deltaX:Float, deltaY:Float, unit:ScrollUnit);

    /**
     * The mouse left the window. No mouse move comes after it until the
     * mouse is back.
     */
    @event function mouseLeave();

    /**
     * The first mouse button was pressed in the window (other buttons being
     * up), as `Screen.pointerDown`.
     */
    @event function pointerDown(info:TouchInfo);

    /**
     * The last pressed mouse button was released, as `Screen.pointerUp`.
     */
    @event function pointerUp(info:TouchInfo);

    /**
     * The mouse moved, as `Screen.pointerMove`.
     */
    @event function pointerMove(info:TouchInfo);

/// Properties

    /**
     * Identifier of the window for the backend (the main window has one too:
     * ids do not start at a given value). -1 once the window is destroyed.
     * (`id` is the string identifier every `Entity` has.)
     */
    public var windowId(default, null):Int = -1;

    /**
     * Title of the window.
     */
    public var title(default, set):String = null;
    function set_title(title:String):String {
        if (this.title == title) return title;
        this.title = title;
        if (!destroyed) app.backend.windows.setTitle(windowId, title != null ? title : '');
        return title;
    }

    /**
     * Horizontal position of the window on the desktop, in desktop
     * coordinates (the unit of `settings.windowX`). See `setPosition()`.
     */
    public var x(default, null):Int = 0;

    /**
     * Vertical position of the window on the desktop. See `x`.
     */
    public var y(default, null):Int = 0;

    /**
     * Width of the content of the window, in logical units: the space its
     * visuals are laid out in. See `setSize()`.
     */
    public var width(default, null):Float = 0;

    /**
     * Height of the content of the window, in logical units. See `width`.
     */
    public var height(default, null):Float = 0;

    /**
     * How many pixels the window shows for one of its logical units. Depends
     * on the display the window is on.
     */
    public var density(default, null):Float = 1.0;

    /**
     * How many units of the desktop (the unit of `x`, `y` and
     * `setPosition()`) the window has for one of its logical units: 1 where
     * the desktop counts in points (macOS, Wayland, Electron), the scale of
     * the display of the window where it counts in pixels (Windows, X11).
     * A point of the window is at `x + localX * desktopScale` on the desktop.
     */
    public var desktopScale(get, never):Float;
    function get_desktopScale():Float {
        return destroyed ? 1.0 : app.backend.windows.getDesktopScale(windowId);
    }

    /**
     * Width of the content of the window, in pixels.
     */
    public var pixelWidth(default, null):Int = 0;

    /**
     * Height of the content of the window, in pixels.
     */
    public var pixelHeight(default, null):Int = 0;

    /**
     * Whether the window is shown: not hidden and not minimized.
     * See `show()` and `hide()`.
     */
    public var visible(default, null):Bool = false;

    /**
     * Whether the window is minimized. See `minimize()` and `restore()`.
     */
    public var minimized(default, null):Bool = false;

    /**
     * Whether the window is maximized. See `maximize()` and `restore()`.
     */
    public var maximized(default, null):Bool = false;

    /**
     * Whether the window has the keyboard focus of the system.
     * See `app.focusedWindow` and `activate()`.
     */
    public var focused(default, null):Bool = false;

    /**
     * Whether the window is fullscreen. Can be assigned.
     */
    public var fullscreen(default, set):Bool = false;
    function set_fullscreen(fullscreen:Bool):Bool {
        if (this.fullscreen == fullscreen) return fullscreen;
        if (!destroyed && app.backend.windows.setFullscreen(windowId, fullscreen)) {
            this.fullscreen = fullscreen;
            app.requestRender();
        }
        return this.fullscreen;
    }

    /**
     * Color drawn behind the visuals of the window (as `settings.background`
     * for the main window). Not drawn by a `transparent` window.
     */
    public var background(default, set):Color = Color.BLACK;
    function set_background(background:Color):Color {
        if (this.background == background) return background;
        this.background = background;
        app.requestRender();
        return background;
    }

    /**
     * Whether the window shows what is behind it where nothing opaque is
     * drawn (see `WindowOptions.transparent`).
     */
    public var transparent(default, null):Bool = false;

    /**
     * The texture the visuals of this window are rendered into: it has the
     * logical size and the density of the window. It is created when first
     * needed, and replaced by a new one each time the window is resized or
     * changes density (read it again after `resize`).
     */
    public var renderTexture(get, never):RenderTexture;
    function get_renderTexture():RenderTexture {
        if (_renderTexture == null && !destroyed) createRenderTexture();
        return _renderTexture;
    }

    var _renderTexture:RenderTexture = null;

    /**
     * A texture to show in the window instead of `renderTexture` (`null` by
     * default). For code that already renders what a window shows into a
     * render texture of its own: the texture is drawn over the whole window,
     * so it should have the logical size and the density of the window.
     * Visuals rendered into that texture get the pointer events of the
     * window, like those mounted in the window itself.
     */
    public var content(default, set):RenderTexture = null;
    function set_content(content:RenderTexture):RenderTexture {
        if (this.content == content) return content;
        // A visual mounted in the texture a window shows is in that window (`Visual.window`)
        var prevContent = this.content;
        if (prevContent != null && prevContent.contentWindow == this) prevContent.contentWindow = null;
        this.content = content;
        if (content != null) content.contentWindow = this;
        app.requestRender();
        return content;
    }

    /**
     * Horizontal position of the mouse in the window, in logical units (the
     * last one known once the mouse left the window).
     */
    public var mouseX(default, null):Float = 0;

    /**
     * Vertical position of the mouse in the window. See `mouseX`.
     */
    public var mouseY(default, null):Float = 0;

    /**
     * Horizontal position of the pointer in the window: same as `mouseX`.
     */
    public var pointerX(get, never):Float;
    inline function get_pointerX():Float return mouseX;

    /**
     * Vertical position of the pointer in the window: same as `mouseY`.
     */
    public var pointerY(get, never):Float;
    inline function get_pointerY():Float return mouseY;

    /**
     * Whether the mouse is over the window (or dragging from it).
     */
    public var mouseInside(default, null):Bool = false;

    /**
     * Whether the window is between a `pointerDown` and a `pointerUp` event.
     */
    public var isPointerDown(get, never):Bool;
    inline function get_isPointerDown():Bool return _numPointerDown > 0;

    var _numPointerDown:Int = 0;

    /**
     * The phase of the scroll gesture, while a `mouseScroll` event of this
     * window is emitted (see `Screen.mouseScrollPhase`).
     */
    public var mouseScrollPhase(default, null):ScrollPhase = ScrollPhase.NONE;

    var antialiasing:Int = 0;

    var pressedMouseButtons:Array<Int> = [];

    var matchedDownListeners:Map<Int,Visual> = new Map();

    var matchedOverListeners:Map<Int,Visual> = new Map();

    var hasOverListener:Bool = false;

    var positionValues:Array<Int> = [0, 0];

    var displayBoundsValues:Array<Int> = [0, 0, 0, 0];

/// Lifecycle

    /**
     * Windows are created with `app.createWindow()`.
     */
    function new(windowId:Int, options:WindowOptions) {

        super();

        everCreated = true;

        this.windowId = windowId;
        @:bypassAccessor this.title = options.title;
        this.transparent = options.transparent;
        this.antialiasing = options.antialiasing;
        @:bypassAccessor this.background = options.background != null ? options.background : settings.background;

        final windows = app.backend.windows;
        syncSize(false);
        syncState(false);
        focused = windows.isFocused(windowId);

    }

    override function destroy() {

        super.destroy();

        final windowId = this.windowId;

        // Unmount what was mounted in this window, and whatever still targets it
        var all = app.allVisuals;
        var targeting:Array<Visual> = null;
        for (i in 0...all.length) {
            var visual = all.unsafeGet(i);
            if (visual != null && !visual.destroyed && visual.renderTarget == this) {
                if (targeting == null) targeting = [];
                targeting.push(visual);
            }
        }
        if (targeting != null) {
            for (i in 0...targeting.length) {
                targeting.unsafeGet(i).renderTarget = null;
            }
        }

        if (_renderTexture != null) {
            _renderTexture.window = null;
            _renderTexture.destroy();
            _renderTexture = null;
        }
        content = null;

        app.windowDestroyed(this);

        if (windowId != -1) {
            app.backend.windows.destroy(windowId);
        }
        this.windowId = -1;
        visible = false;
        focused = false;

    }

/// Public API

    /**
     * Closes the window: same as `destroy()`. The visuals mounted in it are
     * unmounted (not destroyed).
     */
    public function close():Void {

        destroy();

    }

    /**
     * Shows the window, if it was hidden.
     */
    public function show():Void {

        if (destroyed) return;
        app.backend.windows.show(windowId);
        syncState(true);
        app.requestRender();

    }

    /**
     * Hides the window. It still exists, and can be shown again.
     */
    public function hide():Void {

        if (destroyed) return;
        app.backend.windows.hide(windowId);
        syncState(true);

    }

    /**
     * Minimizes the window.
     */
    public function minimize():Void {

        if (destroyed) return;
        app.backend.windows.minimize(windowId);
        syncState(true);

    }

    /**
     * Maximizes the window.
     */
    public function maximize():Void {

        if (destroyed) return;
        app.backend.windows.maximize(windowId);
        syncState(true);

    }

    /**
     * Brings the window back to its regular size, from minimized or maximized.
     */
    public function restore():Void {

        if (destroyed) return;
        app.backend.windows.restore(windowId);
        syncState(true);
        app.requestRender();

    }

    /**
     * Brings the window to the front and gives it the keyboard focus.
     */
    public function activate():Void {

        if (destroyed) return;
        app.backend.windows.activate(windowId);

    }

    /**
     * Moves the window on the desktop, in desktop coordinates (the unit of
     * `settings.windowX`, see `app.displays()`).
     * @return `false` when the window could not be moved
     */
    public function setPosition(x:Int, y:Int):Bool {

        if (destroyed) return false;
        if (app.backend.windows.setPosition(windowId, x, y)) {
            syncPosition(true);
            return true;
        }
        return false;

    }

    /**
     * Whether the mouse goes through the window to what is under it: the
     * window then gets no mouse event (the image that follows a drag under
     * the pointer). Only where the system can (the web inside Electron);
     * elsewhere the window keeps getting the events of the mouse over it.
     */
    public function setIgnoresMouse(ignores:Bool):Void {

        if (destroyed) return;
        app.backend.windows.setIgnoresMouse(windowId, ignores);

    }

    /**
     * Sets the size of the content of the window, in logical units.
     * `width`, `height` and `renderTexture` follow, with a `resize` event.
     * @return `false` when the window could not be resized
     */
    public function setSize(width:Int, height:Int):Bool {

        if (destroyed) return false;
        if (app.backend.windows.setSize(windowId, width, height)) {
            syncSize(true);
            app.requestRender();
            return true;
        }
        return false;

    }

    /**
     * Sets the smallest size the user can give to the window, in logical
     * units (0: no minimum).
     */
    public function setMinSize(minWidth:Int, minHeight:Int):Void {

        if (destroyed) return;
        app.backend.windows.setMinSize(windowId, minWidth, minHeight);

    }

    /**
     * Removes or restores the frame of the system around the window.
     */
    public function setBorderless(borderless:Bool):Void {

        if (destroyed) return;
        app.backend.windows.setBorderless(windowId, borderless);
        app.requestRender();

    }

    /**
     * Sets the regions of the window that move or resize it when the pointer
     * drags them, for a window that draws its own title bar and borders: a
     * flat list of `x, y, width, height, kind` in the logical units of the
     * window (`kind` is a `WindowHitKind`), the last matching region wins.
     * An empty list removes them. See `Screen.setWindowHitRegions()`.
     */
    public function setHitRegions(regions:Array<Float>):Void {

        if (destroyed) return;
        app.backend.windows.setHitRegions(windowId, regions);

    }

    /**
     * Sets the style of the title bar of the window on macOS (see
     * `settings.titleBarStyle`).
     * @param style The style of the title bar
     * @param trafficLightX Distance from the left edge of the window to the left of the close button (negative: the place the system gives)
     * @param trafficLightY Distance from the top edge of the window to the top of the window buttons (negative: the place the system gives)
     */
    public function setTitleBarStyle(style:TitleBarStyle, trafficLightX:Float = -1, trafficLightY:Float = -1):Void {

        if (destroyed) return;
        app.backend.windows.setTitleBarStyle(windowId, style, trafficLightX, trafficLightY);
        app.requestRender();

    }

    /**
     * Opens the menu of the system for the window (move, size, minimize,
     * close...) at the given position in the logical units of the window,
     * where the platform has one.
     */
    public function showWindowMenu(x:Float, y:Float):Void {

        if (destroyed) return;
        app.backend.windows.showWindowMenu(windowId, x, y);

    }

    /**
     * The area of the desktop the window can use on the display it is on
     * (without the menu bar, the dock, the task bar), in desktop coordinates.
     *
     * @param result A rect to fill and return (a new one when not given)
     * @return The bounds, with a width and a height of 0 where the platform does not tell
     */
    public function displayBounds(?result:Rect):Rect {

        if (result == null) result = new Rect();
        if (!destroyed && app.backend.windows.getDisplayBounds(windowId, displayBoundsValues)) {
            result.x = displayBoundsValues[0];
            result.y = displayBoundsValues[1];
            result.width = displayBoundsValues[2];
            result.height = displayBoundsValues[3];
        }
        else {
            result.x = 0;
            result.y = 0;
            result.width = 0;
            result.height = 0;
        }
        return result;

    }

    /**
     * Whether the given mouse button is pressed in this window.
     */
    public function mousePressed(buttonId:Int):Bool {

        return pressedMouseButtons.indexOf(buttonId) != -1;

    }

/// Internal: size, state and texture

    /**
     * Whether the window is to be drawn: it exists and is on the desktop.
     */
    inline function presentable():Bool {

        return visible && !destroyed;

    }

    /**
     * Reads the size and the density of the window from the backend.
     * @return `true` if something changed
     */
    function syncSize(emit:Bool):Bool {

        if (destroyed) return false;

        final windows = app.backend.windows;
        final newPixelWidth = windows.getPixelWidth(windowId);
        final newPixelHeight = windows.getPixelHeight(windowId);
        var newDensity = windows.getDensity(windowId);
        if (newDensity <= 0) newDensity = 1.0;

        // A window without any pixel (minimized on some systems) keeps its last size
        if (newPixelWidth <= 0 || newPixelHeight <= 0) return false;

        if (newPixelWidth == pixelWidth && newPixelHeight == pixelHeight && newDensity == density)
            return false;

        pixelWidth = newPixelWidth;
        pixelHeight = newPixelHeight;
        density = newDensity;
        width = newPixelWidth / newDensity;
        height = newPixelHeight / newDensity;

        if (_renderTexture != null) {
            createRenderTexture();
        }

        app.requestRender();

        if (emit) emitResize();

        return true;

    }

    /**
     * Reads the position of the window from the backend.
     */
    function syncPosition(emit:Bool):Void {

        if (destroyed) return;

        if (app.backend.windows.getPosition(windowId, positionValues)) {
            final newX = positionValues[0];
            final newY = positionValues[1];
            if (newX != x || newY != y) {
                x = newX;
                y = newY;
                if (emit) emitMove();
            }
        }

    }

    /**
     * Reads whether the window is shown, minimized, maximized or fullscreen,
     * and where it is, from the backend.
     */
    function syncState(emit:Bool):Void {

        if (destroyed) return;

        final windows = app.backend.windows;
        minimized = windows.isMinimized(windowId);
        maximized = windows.isMaximized(windowId);
        @:bypassAccessor fullscreen = windows.isFullscreen(windowId);

        final newVisible = windows.isVisible(windowId) && !minimized;
        if (newVisible != visible) {
            visible = newVisible;
            if (_renderTexture != null) {
                // Nothing is rendered for a window that is not on the desktop
                _renderTexture.autoRender = newVisible;
            }
            if (newVisible) app.requestRender();
            if (emit) emitVisibleChange(newVisible);
        }

        syncPosition(emit);

    }

    /**
     * Creates the texture the visuals of the window are rendered into, in
     * place of the previous one if any.
     */
    function createRenderTexture():Void {

        final prevTexture = _renderTexture;

        var texture = new RenderTexture(
            width > 0 ? width : 1, height > 0 ? height : 1, density,
            settings.windowDepthBuffer, settings.windowStencilBuffer, antialiasing
        );
        texture.id = 'window:' + windowId;
        texture.window = this;
        texture.autoRender = visible;
        _renderTexture = texture;

        if (prevTexture != null) {
            // Every visual rendered into the previous texture goes to the new one
            var all = app.allVisuals;
            for (i in 0...all.length) {
                var visual = all.unsafeGet(i);
                if (visual != null && !visual.destroyed && visual.renderTarget == this) {
                    visual.renderTargetDirty = true;
                }
            }
            prevTexture.window = null;
            prevTexture.destroy();
        }

        app.requestRender();

    }

/// Internal: events from the backend

    function backendCloseRequest():Void {

        if (destroyed) return;

        if (!app.backend.windows.exists(windowId)) {
            // The window is gone whatever the app would say
            destroy();
        }
        else if (listensCloseRequest()) {
            emitCloseRequest();
        }
        else {
            close();
        }

    }

    function backendFocusChange(focused:Bool):Void {

        if (destroyed || this.focused == focused) return;
        this.focused = focused;
        emitFocusChange(focused);

    }

    function backendMouseDown(buttonId:Int, x:Float, y:Float):Void {

        if (destroyed) return;
        app.flushImmediate();

        mouseX = x;
        mouseY = y;
        mouseInside = true;
        if (pressedMouseButtons.indexOf(buttonId) == -1) pressedMouseButtons.push(buttonId);

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;

        emitMouseDown(buttonId, x, y);
        if (!destroyed) {
            screen.visualsPointerDown(matchedDownListeners, 10000 + buttonId, x, y, -1, buttonId);
            _numPointerDown++;
            if (_numPointerDown == 1 && !destroyed) {
                emitPointerDown({
                    touchIndex: -1,
                    buttonId: buttonId,
                    x: x,
                    y: y,
                    hits: x >= 0 && x <= width && y >= 0 && y <= height
                });
            }
        }

        Screen.eventWindow = prevEventWindow;

    }

    function backendMouseUp(buttonId:Int, x:Float, y:Float):Void {

        if (destroyed) return;
        app.flushImmediate();

        mouseX = x;
        mouseY = y;
        pressedMouseButtons.remove(buttonId);

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;

        emitMouseUp(buttonId, x, y);
        if (!destroyed) {
            screen.visualsPointerUp(matchedDownListeners, 10000 + buttonId, x, y, -1, buttonId);
            if (_numPointerDown > 0) _numPointerDown--;
            if (_numPointerDown == 0 && !destroyed) {
                emitPointerUp({
                    touchIndex: -1,
                    buttonId: buttonId,
                    x: x,
                    y: y,
                    hits: x >= 0 && x <= width && y >= 0 && y <= height
                });
            }
        }

        Screen.eventWindow = prevEventWindow;

    }

    function backendMouseMove(x:Float, y:Float):Void {

        if (destroyed) return;
        app.flushImmediate();

        mouseX = x;
        mouseY = y;
        mouseInside = true;

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;

        emitMouseMove(x, y);
        if (!destroyed) {
            emitPointerMove({
                touchIndex: -1,
                buttonId: MouseButton.NONE,
                x: x,
                y: y,
                hits: x >= 0 && x <= width && y >= 0 && y <= height
            });
        }

        Screen.eventWindow = prevEventWindow;

    }

    function backendMouseWheel(x:Float, y:Float):Void {

        if (destroyed) return;

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;
        emitMouseWheel(x, y);
        Screen.eventWindow = prevEventWindow;

    }

    function backendMouseScroll(deltaX:Float, deltaY:Float, unit:ScrollUnit, phase:ScrollPhase):Void {

        if (destroyed) return;

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;
        mouseScrollPhase = phase;
        emitMouseScroll(deltaX, deltaY, unit);
        mouseScrollPhase = ScrollPhase.NONE;
        Screen.eventWindow = prevEventWindow;

    }

    function backendMouseLeave():Void {

        if (destroyed) return;
        mouseInside = false;
        emitMouseLeave();

    }

    /**
     * Called at every frame: pointer over and out events of the visuals of
     * this window.
     */
    function updatePointerOverState():Void {

        if (!mouseInside && !hasOverListener) return;

        final prevEventWindow = Screen.eventWindow;
        Screen.eventWindow = this;
        hasOverListener = screen.visualsPointerOver(matchedOverListeners, 10000, mouseX, mouseY, mouseInside && visible);
        Screen.eventWindow = prevEventWindow;

    }

/// Print

    override function toString():String {

        return 'Window($windowId' + (title != null ? ' "$title"' : '') + ' $width $height $density)';

    }

}

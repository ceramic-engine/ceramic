package backend;

import clay.Clay;

/**
 * Clay backend implementation of the windows an app opens besides its main
 * one (see `ceramic.Window`).
 *
 * The clay runtime opens them natively on desktop (Windows, Mac, Linux) and,
 * on the web, inside Electron. Everywhere else `supportsMultipleWindows()`
 * answers `false` and nothing is ever opened.
 *
 * Every window is drawn by the one graphics context of the app: what a
 * window shows is a texture drawn to it by `backend.Draw.presentWindow()`.
 *
 * The events of the clay runtime that carry the id of such a window are
 * routed here by `ClayEvents`, and emitted as the events of this class
 * with mouse coordinates in the logical units of that window.
 */
@:allow(backend.ClayEvents)
@:allow(backend.TextInput)
class Windows implements tracker.Events #if !completion implements spec.Windows #end {

    /**
     * Creates the windows backend service.
     */
    public function new() {}

/// Events

    /**
     * The size in pixels or the density of a window changed.
     * @param windowId The id of the window
     */
    @event function resize(windowId:Int);

    /**
     * A window moved on the desktop.
     * @param windowId The id of the window
     * @param x Horizontal position of the window in desktop coordinates
     * @param y Vertical position of the window in desktop coordinates
     */
    @event function move(windowId:Int, x:Int, y:Int);

    /**
     * A window got or lost the keyboard focus of the system.
     * @param windowId The id of the window
     * @param focused Whether the window now has the focus
     */
    @event function focusChange(windowId:Int, focused:Bool);

    /**
     * A window was shown, hidden, minimized, maximized, restored, or changed
     * its fullscreen state: what `isVisible()`, `isMinimized()`,
     * `isMaximized()` and `isFullscreen()` answer may have changed.
     * @param windowId The id of the window
     */
    @event function stateChange(windowId:Int);

    /**
     * The user asked to close a window. Where the system closes it whatever
     * the app says, `exists()` already answers `false`.
     * @param windowId The id of the window
     */
    @event function closeRequest(windowId:Int);

    /**
     * A mouse button was pressed in a window.
     * @param windowId The id of the window
     * @param buttonId Mouse button ID (0=left, 1=middle, 2=right)
     * @param x X coordinate in the logical units of the window
     * @param y Y coordinate in the logical units of the window
     */
    @event function mouseDown(windowId:Int, buttonId:Int, x:Float, y:Float);

    /**
     * A mouse button was released in a window.
     * @param windowId The id of the window
     * @param buttonId Mouse button ID (0=left, 1=middle, 2=right)
     * @param x X coordinate in the logical units of the window
     * @param y Y coordinate in the logical units of the window
     */
    @event function mouseUp(windowId:Int, buttonId:Int, x:Float, y:Float);

    /**
     * The mouse moved in a window.
     * @param windowId The id of the window
     * @param x X coordinate in the logical units of the window
     * @param y Y coordinate in the logical units of the window
     */
    @event function mouseMove(windowId:Int, x:Float, y:Float);

    /**
     * The mouse wheel was used over a window.
     * @param windowId The id of the window
     * @param x Horizontal wheel delta
     * @param y Vertical wheel delta
     */
    @event function mouseWheel(windowId:Int, x:Float, y:Float);

    /**
     * Scrolling over a window with the deltas as the device reports them
     * (see `ceramic.Screen.mouseScroll`).
     * @param windowId The id of the window
     * @param deltaX Horizontal delta
     * @param deltaY Vertical delta
     * @param unit Unit of the deltas
     * @param phase Phase of the scroll gesture
     */
    @event function mouseScroll(windowId:Int, deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit, phase:ceramic.ScrollPhase);

    /**
     * The mouse left a window.
     * @param windowId The id of the window
     */
    @event function mouseLeave(windowId:Int);

    /**
     * The user asked to close the main window (native desktop builds).
     * Whether the app quits is decided by `setQuitOnMainWindowClose()`.
     */
    @event function mainCloseRequest();

    /**
     * Files were dropped on a window (`windowId`: a window opened with
     * `create()`, or the main one), or handed to the app by the system with
     * no window (`windowId` is 0 then, see `ceramic.App.filesDropped`).
     */
    @event function filesDropped(windowId:Int, paths:Array<String>);

    /**
     * Files dragged from outside the app entered a window, the pointer at
     * `x`, `y` in logical points of that window. `count`: how many files,
     * -1 when only known at the drop (see `ceramic.App.filesDragEnter`).
     */
    @event function filesDragEnter(windowId:Int, x:Float, y:Float, count:Int);

    /** Files dragged over a window moved, the pointer at `x`, `y` in logical points of that window. */
    @event function filesDragMove(windowId:Int, x:Float, y:Float);

    /** Files dragged over a window left it without being dropped on it. */
    @event function filesDragLeave(windowId:Int);

    /** Files were dropped on a window at `x`, `y` in logical points of that window, told right before `filesDropped`. */
    @event function filesDroppedAt(windowId:Int, paths:Array<String>, x:Float, y:Float);

/// State

    /**
     * `true` from the first window opened: the events of the runtime can
     * then carry ids that are not the one of the main window. Stays `true`
     * once every other window is closed, as events of a window that was
     * closed can still arrive.
     */
    public var used(default, null):Bool = false;

    /**
     * The id of the window opened with `create()` that has the keyboard
     * focus, -1 when the main window has it or no window of the app.
     */
    public var focusedWindowId(default, null):Int = -1;

    /** The ids of the windows opened with `create()` that are still open. */
    var openIds:Array<Int> = [];

    /** The ids of the open windows that are fullscreen. */
    var fullscreenIds:Array<Int> = [];

    /** The mouse buttons that are down in each window: one entry per `windowId * 32 + buttonId`. */
    var mouseDownButtons:Array<Int> = [];

/// Public API

    public function supportsMultipleWindows():Bool {

        #if (ios || tvos || android)
        return false;
        #else
        return Clay.app != null && Clay.app.runtime != null && Clay.app.runtime.supportsMultipleWindows();
        #end

    }

    public function mainWindowId():Int {

        return Clay.app.runtime.mainWindowId();

    }

    public function create(options:ceramic.WindowOptions):Int {

        if (!supportsMultipleWindows()) return -1;

        final runtime = Clay.app.runtime;

        var parentWindowId = -1;
        final parent = options.parent;
        if (parent != null) {
            if (parent == ceramic.App.app.screen) {
                parentWindowId = runtime.mainWindowId();
            }
            else if (Std.isOfType(parent, ceramic.Window)) {
                final parentWindow:ceramic.Window = cast parent;
                parentWindowId = parentWindow.windowId;
            }
        }

        // The system places the window unless both coordinates are given
        var x = 0;
        var y = 0;
        if (options.x != ceramic.Settings.WINDOW_POSITION_UNDEFINED && options.y != ceramic.Settings.WINDOW_POSITION_UNDEFINED) {
            x = options.x;
            y = options.y;
        }

        final config:clay.Config.WindowConfig = {
            x: x,
            y: y,
            width: options.width,
            height: options.height,
            title: options.title != null ? options.title : '',
            resizable: options.resizable,
            borderless: options.borderless,
            borderlessShadow: options.borderlessShadow,
            minWidth: options.minWidth,
            minHeight: options.minHeight,
            startsHidden: options.hidden,
            titleBarStyle: (options.titleBarStyle:Int),
            titleBarButtonsX: options.trafficLightX,
            titleBarButtonsY: options.trafficLightY,
            utility: options.utility,
            alwaysOnTop: options.alwaysOnTop,
            focusable: options.focusable,
            transparent: options.transparent,
            parentWindowId: parentWindowId
        };

        final id = runtime.createWindow(config);
        if (id == -1) return -1;

        used = true;
        openIds.push(id);

        return id;

    }

    public function destroy(windowId:Int):Void {

        if (!openIds.remove(windowId)) return;

        fullscreenIds.remove(windowId);
        clearMouseButtons(windowId);

        // The text input of the system leaves the window before it goes
        @:privateAccess ceramic.App.app.backend.textInput.windowClosing(windowId);
        if (focusedWindowId == windowId) focusedWindowId = -1;

        final runtime = Clay.app.runtime;
        if (windowId != runtime.mainWindowId() && runtime.windowExists(windowId)) {
            runtime.destroyWindow(windowId);
        }

        ceramic.App.app.requestRender();

    }

    public function exists(windowId:Int):Bool {

        return openIds.indexOf(windowId) != -1 && Clay.app.runtime.windowExists(windowId);

    }

    public function getPixelWidth(windowId:Int):Int {

        return Clay.app.runtime.windowWidthOf(windowId);

    }

    public function getPixelHeight(windowId:Int):Int {

        return Clay.app.runtime.windowHeightOf(windowId);

    }

    public function getDensity(windowId:Int):Float {

        return Clay.app.runtime.windowDevicePixelRatioOf(windowId);

    }

    public function getDesktopScale(windowId:Int):Float {

        return Clay.app.runtime.windowDesktopScaleOf(windowId);

    }

    public function setIgnoresMouse(windowId:Int, ignores:Bool):Void {

        Clay.app.runtime.setWindowIgnoresMouseOf(windowId, ignores);

    }

    public function getPosition(windowId:Int, result:Array<Int>):Bool {

        return Clay.app.runtime.windowPositionOf(windowId, result);

    }

    public function setPosition(windowId:Int, x:Int, y:Int):Bool {

        return Clay.app.runtime.setWindowPositionOf(windowId, x, y);

    }

    public function setSize(windowId:Int, width:Int, height:Int):Bool {

        return Clay.app.runtime.setWindowSizeOf(windowId, width, height);

    }

    public function setMinSize(windowId:Int, width:Int, height:Int):Void {

        Clay.app.runtime.setWindowMinimumSizeOf(windowId, width, height);

    }

    public function setTitle(windowId:Int, title:String):Void {

        Clay.app.runtime.setWindowTitleOf(windowId, title);

    }

    public function show(windowId:Int):Void {

        Clay.app.runtime.showWindowOf(windowId);
        ceramic.App.app.requestRender();

    }

    public function hide(windowId:Int):Void {

        Clay.app.runtime.hideWindowOf(windowId);

    }

    public function isVisible(windowId:Int):Bool {

        return Clay.app.runtime.isWindowVisibleOf(windowId);

    }

    public function minimize(windowId:Int):Void {

        Clay.app.runtime.minimizeWindowOf(windowId);

    }

    public function maximize(windowId:Int):Void {

        Clay.app.runtime.maximizeWindowOf(windowId);

    }

    public function restore(windowId:Int):Void {

        Clay.app.runtime.restoreWindowOf(windowId);

    }

    public function isMinimized(windowId:Int):Bool {

        return Clay.app.runtime.isWindowMinimizedOf(windowId);

    }

    public function isMaximized(windowId:Int):Bool {

        return Clay.app.runtime.isWindowMaximizedOf(windowId);

    }

    public function isFocused(windowId:Int):Bool {

        return Clay.app.runtime.isWindowFocusedOf(windowId);

    }

    public function activate(windowId:Int):Void {

        Clay.app.runtime.activateWindowOf(windowId);

    }

    public function setFullscreen(windowId:Int, fullscreen:Bool):Bool {

        if (Clay.app.runtime.setWindowFullscreenOf(windowId, fullscreen)) {
            setFullscreenState(windowId, fullscreen);
            return true;
        }
        return false;

    }

    public function isFullscreen(windowId:Int):Bool {

        return fullscreenIds.indexOf(windowId) != -1;

    }

    public function setBorderless(windowId:Int, borderless:Bool):Void {

        Clay.app.runtime.setWindowBorderlessOf(windowId, borderless);

    }

    public function setTitleBarStyle(windowId:Int, style:ceramic.TitleBarStyle, buttonsX:Float, buttonsY:Float):Void {

        Clay.app.runtime.setWindowTitleBarStyleOf(windowId, (style:Int), buttonsX, buttonsY);

    }

    public function setHitRegions(windowId:Int, regions:Array<Float>):Void {

        Clay.app.runtime.setWindowHitRegionsOf(windowId, regions);

    }

    public function showWindowMenu(windowId:Int, x:Float, y:Float):Void {

        Clay.app.runtime.showWindowMenuOf(windowId, x, y);

    }

    public function getDisplayBounds(windowId:Int, result:Array<Int>):Bool {

        return Clay.app.runtime.windowDisplayUsableBoundsOf(windowId, result);

    }

    public function present(windowId:Int, texture:ceramic.Texture, background:ceramic.Color, transparent:Bool):Void {

        if (openIds.indexOf(windowId) == -1) return;

        ceramic.App.app.backend.draw.presentWindow(windowId, texture, background, transparent);

    }

    public function endPresent():Void {

        ceramic.App.app.backend.draw.endPresentWindows();

    }

    public function getGlobalMousePosition(result:Array<Float>):Bool {

        return Clay.app.runtime.globalMousePosition(result);

    }

    public function captureMouse(enabled:Bool):Bool {

        return Clay.app.runtime.captureMouse(enabled);

    }

    public function windowAtGlobalPoint(x:Float, y:Float):Int {

        return Clay.app.runtime.windowIdAtGlobalPoint(x, y);

    }

    public function getDisplays(result:Array<Float>):Int {

        return Clay.app.runtime.displays(result);

    }

    public function setQuitOnMainWindowClose(quit:Bool):Void {

        #if (clay_sdl && (mac || windows || linux) && !(ios || tvos || android))
        Clay.app.runtime.quitOnMainWindowClose = quit;
        #end

    }

/// Internal: events of the runtime, routed by `ClayEvents`

    /**
     * Whether an event that carries this window id is for a window opened
     * with `create()` (or for one that was, and is closed now) and not for
     * the main window.
     */
    inline function isOtherWindow(windowId:Int):Bool {

        return used && windowId != Clay.app.runtime.mainWindowId();

    }

    inline function isOpen(windowId:Int):Bool {

        return openIds.indexOf(windowId) != -1;

    }

    function setFullscreenState(windowId:Int, fullscreen:Bool):Void {

        if (fullscreen) {
            if (fullscreenIds.indexOf(windowId) == -1) fullscreenIds.push(windowId);
        }
        else {
            fullscreenIds.remove(windowId);
        }

    }

    function clearMouseButtons(windowId:Int):Void {

        var i = mouseDownButtons.length - 1;
        while (i >= 0) {
            if ((mouseDownButtons[i] >> 5) == windowId) mouseDownButtons.splice(i, 1);
            i--;
        }

    }

    /** Converts a coordinate in pixels of a window to its logical units. */
    /** A pixel coordinate of a window in logical points: the density of the main window is the one of the screen. */
    @:allow(backend.ClayEvents)
    function pointsOf(windowId:Int, value:Int):Float {

        if (!isOtherWindow(windowId)) return value / Clay.app.screenDensity;
        return toLogical(windowId, value);

    }

    inline function toLogical(windowId:Int, value:Float):Float {

        final density = Clay.app.runtime.windowDevicePixelRatioOf(windowId);
        return density > 0 ? value / density : value;

    }

    function handleMouseDown(windowId:Int, x:Int, y:Int, button:Int):Void {

        if (!isOpen(windowId)) return;

        final key = (windowId << 5) | (button & 31);
        if (mouseDownButtons.indexOf(key) != -1) {
            // Pressed twice with no release in between: release it first
            handleMouseUp(windowId, x, y, button);
        }
        mouseDownButtons.push(key);

        #if (web && !no_resume_audio_context)
        // As a click in the main window does
        @:privateAccess ceramic.App.app.backend.screen.tryResumeAudioContextIfNeeded();
        #end

        emitMouseDown(windowId, button, toLogical(windowId, x), toLogical(windowId, y));

    }

    function handleMouseUp(windowId:Int, x:Int, y:Int, button:Int):Void {

        if (!isOpen(windowId)) return;

        final key = (windowId << 5) | (button & 31);
        if (!mouseDownButtons.remove(key)) return;

        emitMouseUp(windowId, button, toLogical(windowId, x), toLogical(windowId, y));

    }

    function handleMouseMove(windowId:Int, x:Int, y:Int):Void {

        if (!isOpen(windowId)) return;

        emitMouseMove(windowId, toLogical(windowId, x), toLogical(windowId, y));

    }

    function handleMouseWheel(windowId:Int, x:Float, y:Float):Void {

        if (!isOpen(windowId)) return;

        emitMouseWheel(windowId, x, y);

    }

    function handleMouseScroll(windowId:Int, deltaX:Float, deltaY:Float, unit:Int):Void {

        if (!isOpen(windowId)) return;

        final phase:ceramic.ScrollPhase = Clay.app.input.mouseScrollPhase;
        emitMouseScroll(windowId, deltaX, deltaY, unit, phase);

    }

    /**
     * A window event of the runtime for another window than the main one.
     */
    function handleWindowEvent(type:clay.Types.WindowEventType, windowId:Int, x:Int, y:Int):Void {

        if (!isOpen(windowId)) return;

        switch type {
            case RESIZED | SIZE_CHANGED:
                emitResize(windowId);
            case MOVED:
                emitMove(windowId, x, y);
            case SHOWN | HIDDEN | OCCLUDED | EXPOSED | MINIMIZED:
                emitStateChange(windowId);
            case MAXIMIZED | RESTORED:
                emitStateChange(windowId);
                emitResize(windowId);
            case ENTER_FULLSCREEN:
                setFullscreenState(windowId, true);
                emitStateChange(windowId);
                emitResize(windowId);
            case EXIT_FULLSCREEN:
                setFullscreenState(windowId, false);
                emitStateChange(windowId);
                emitResize(windowId);
            case LEAVE:
                emitMouseLeave(windowId);
            case FOCUS_GAINED:
                focusedWindowId = windowId;
                @:privateAccess ceramic.App.app.backend.textInput.focusedWindowChanged();
                emitFocusChange(windowId, true);
            case FOCUS_LOST:
                if (focusedWindowId == windowId) focusedWindowId = -1;
                emitFocusChange(windowId, false);
            case CLOSE:
                if (!Clay.app.runtime.windowExists(windowId)) {
                    // Closed by the system whatever the app says
                    @:privateAccess ceramic.App.app.backend.textInput.windowClosing(windowId);
                    if (focusedWindowId == windowId) focusedWindowId = -1;
                    clearMouseButtons(windowId);
                }
                emitCloseRequest(windowId);
            case _:
        }

    }

    /**
     * The main window got the keyboard focus: no other window has it.
     */
    function handleMainFocusGained():Void {

        if (focusedWindowId != -1) {
            focusedWindowId = -1;
        }
        @:privateAccess ceramic.App.app.backend.textInput.focusedWindowChanged();

    }

}

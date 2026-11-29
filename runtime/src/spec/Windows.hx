package spec;

/**
 * Backend interface for the OS windows an app opens besides its main one
 * (see `ceramic.Window`).
 *
 * The main window stays the business of `spec.Screen`. Everything here takes
 * the id of a window, as given by `create()`. A few functions also accept the
 * id of the main window (`mainWindowId()`): `show()`, `hide()`, `isVisible()`.
 *
 * Every window is drawn by the one graphics context of the app: a texture is
 * valid in all of them. A window shows what `present()` draws to it.
 *
 * A backend that cannot open more windows answers `false` to
 * `supportsMultipleWindows()` and `-1` to `create()`: nothing else is called
 * then, except the functions about the desktop and the main window.
 *
 * Implementations also provide these events (the backend classes implement
 * `tracker.Events`), all of them about a window opened with `create()` except
 * the last one:
 *
 * ```haxe
 * @event function resize(windowId:Int);
 * @event function move(windowId:Int, x:Int, y:Int);
 * @event function focusChange(windowId:Int, focused:Bool);
 * @event function stateChange(windowId:Int);
 * @event function closeRequest(windowId:Int);
 * @event function mouseDown(windowId:Int, buttonId:Int, x:Float, y:Float);
 * @event function mouseUp(windowId:Int, buttonId:Int, x:Float, y:Float);
 * @event function mouseMove(windowId:Int, x:Float, y:Float);
 * @event function mouseWheel(windowId:Int, x:Float, y:Float);
 * @event function mouseScroll(windowId:Int, deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit, phase:ceramic.ScrollPhase);
 * @event function mouseLeave(windowId:Int);
 * @event function mainCloseRequest();
 * @event function filesDropped(windowId:Int, paths:Array<String>);
 * ```
 *
 * Mouse coordinates are in the logical units of the window (pixels divided
 * by the density of that window), from its top left corner.
 */
interface Windows {

    /**
     * Whether this backend can open more windows than the main one.
     */
    function supportsMultipleWindows():Bool;

    /**
     * The id of the main window, for the functions that accept it and to
     * read the answer of `windowAtGlobalPoint()`.
     */
    function mainWindowId():Int;

    /**
     * Opens a window.
     * @param options How the window is created
     * @return The id of the window, or -1 when it could not be opened
     */
    function create(options:ceramic.WindowOptions):Int;

    /**
     * Closes a window opened with `create()`.
     */
    function destroy(windowId:Int):Void;

    /**
     * Whether a window opened with `create()` is still open. A window can go
     * away without `destroy()` where the system closes it whatever the app
     * says: its `closeRequest` event is then emitted once it is gone.
     */
    function exists(windowId:Int):Bool;

    /**
     * Width of the drawable of a window, in pixels.
     */
    function getPixelWidth(windowId:Int):Int;

    /**
     * Height of the drawable of a window, in pixels.
     */
    function getPixelHeight(windowId:Int):Int;

    /**
     * How many pixels a window has for one of its logical units.
     */
    function getDensity(windowId:Int):Float;

    /**
     * Whether the mouse goes through a window to what is under it: the
     * window then gets no mouse event. Does nothing where the system cannot.
     */
    function setIgnoresMouse(windowId:Int, ignores:Bool):Void;

    /**
     * How many units of the desktop (the unit of `getPosition`) a window has
     * for one of its logical units: 1 where the desktop counts in points, the
     * scale of the display of the window where it counts in pixels.
     */
    function getDesktopScale(windowId:Int):Float;

    /**
     * Position of a window on the desktop, in desktop coordinates:
     * `result[0]` and `result[1]`.
     * @return `false` when the position is unknown
     */
    function getPosition(windowId:Int, result:Array<Int>):Bool;

    /**
     * Moves a window on the desktop.
     * @return `false` when the window cannot be moved
     */
    function setPosition(windowId:Int, x:Int, y:Int):Bool;

    /**
     * Sets the size of a window, in logical units.
     * @return `false` when the window cannot be resized
     */
    function setSize(windowId:Int, width:Int, height:Int):Bool;

    /**
     * Sets the smallest size the user can give to a window, in logical units
     * (0: no minimum).
     */
    function setMinSize(windowId:Int, width:Int, height:Int):Void;

    /**
     * Sets the title of a window.
     */
    function setTitle(windowId:Int, title:String):Void;

    /**
     * Shows a window (accepts the main window).
     */
    function show(windowId:Int):Void;

    /**
     * Hides a window (accepts the main window).
     */
    function hide(windowId:Int):Void;

    /**
     * Whether a window is shown: not hidden and not minimized (accepts the
     * main window).
     */
    function isVisible(windowId:Int):Bool;

    /**
     * Minimizes a window.
     */
    function minimize(windowId:Int):Void;

    /**
     * Maximizes a window.
     */
    function maximize(windowId:Int):Void;

    /**
     * Brings a minimized or maximized window back to its regular size.
     */
    function restore(windowId:Int):Void;

    /**
     * Whether a window is minimized.
     */
    function isMinimized(windowId:Int):Bool;

    /**
     * Whether a window is maximized.
     */
    function isMaximized(windowId:Int):Bool;

    /**
     * Whether a window has the keyboard focus of the system.
     */
    function isFocused(windowId:Int):Bool;

    /**
     * Brings a window to the front and gives it the keyboard.
     */
    function activate(windowId:Int):Void;

    /**
     * Makes a window fullscreen, or brings it back.
     * @return `false` when the window cannot change
     */
    function setFullscreen(windowId:Int, fullscreen:Bool):Bool;

    /**
     * Whether a window is fullscreen.
     */
    function isFullscreen(windowId:Int):Bool;

    /**
     * Removes or restores the frame of the system around a window.
     */
    function setBorderless(windowId:Int, borderless:Bool):Void;

    /**
     * Sets the style of the title bar of a window (macOS), see
     * `spec.Screen.setWindowTitleBarStyle()`.
     */
    function setTitleBarStyle(windowId:Int, style:ceramic.TitleBarStyle, buttonsX:Float, buttonsY:Float):Void;

    /**
     * Sets the regions of a window the system handles itself (moving the
     * window, its edges): a flat list of `x, y, width, height, kind` in the
     * logical units of the window.
     */
    function setHitRegions(windowId:Int, regions:Array<Float>):Void;

    /**
     * Opens the menu of the system for a window, at a point of that window
     * in its logical units.
     */
    function showWindowMenu(windowId:Int, x:Float, y:Float):Void;

    /**
     * The area of the desktop a window can use on its display: `x`, `y`,
     * `width`, `height` in desktop coordinates, written to `result`.
     * @return `false` when unknown
     */
    function getDisplayBounds(windowId:Int, result:Array<Int>):Bool;

    /**
     * Draws a texture to a window, over the whole of it, on top of
     * `background` (or of nothing at all when `transparent` is `true`). With
     * a `null` texture only the background is drawn. The window shows the
     * result once the frame is over. Called after the visuals of the frame
     * were drawn, any number of times, then `endPresent()` once.
     */
    function present(windowId:Int, texture:ceramic.Texture, background:ceramic.Color, transparent:Bool):Void;

    /**
     * Called once after the `present()` calls of a frame: what is drawn
     * next goes to the main window again.
     */
    function endPresent():Void;

    /**
     * Where the pointer is on the desktop, in desktop coordinates:
     * `result[0]` and `result[1]`.
     * @return `false` when the system does not tell
     */
    function getGlobalMousePosition(result:Array<Float>):Bool;

    /**
     * Keeps the mouse events coming to the window that has the pointer down
     * while the pointer is outside of every window of the app.
     * @return `false` when the system cannot
     */
    function captureMouse(enabled:Bool):Bool;

    /**
     * The id of the window of the app that is under a point of the desktop
     * (the one in front), `mainWindowId()` for the main window, -1 when none
     * is or when the system does not tell.
     */
    function windowAtGlobalPoint(x:Float, y:Float):Int;

    /**
     * The displays of the desktop: for each one, `x`, `y`, `width`, `height`
     * of the area an app can use, then its scale, flat in `result`.
     * @return How many displays there are
     */
    function getDisplays(result:Array<Float>):Int;

    /**
     * Whether a request to close the main window quits the app while other
     * windows are open (the default), or is only told with the
     * `mainCloseRequest` event.
     */
    function setQuitOnMainWindowClose(quit:Bool):Void;

}

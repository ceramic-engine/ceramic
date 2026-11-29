// New code for the Haxe port of GPUI: the part of GPUI's `PlatformWindow`
// (gpui-pre 0.3.10, src/platform.rs, Zed Industries, Apache-2.0) that an OS
// window opened by Ceramic can back. See NOTICE.md.
package glaze;

import glaze.platform.SceneRenderable;

/**
 * The OS window of a Glaze window (GPUI's `PlatformWindow`).
 *
 * A Glaze window is shown in the Ceramic screen by default, with other
 * visuals and possibly other Glaze windows: it then has no platform window
 * (`Window.platformWindow` is null). A window opened with
 * `WindowOptions.nativeWindow` (or bound to a `ceramic.Window` with
 * `WindowOptions.ceramicWindow`) has one, `glaze.platform.CeramicPlatformWindow`
 * by default, and follows it: its size, its scale factor, its focus, its
 * mouse events and its close requests.
 *
 * The platform window reports what happens to it by calling the Glaze window
 * it was attached to (GPUI's `on_resize`, `on_moved`,
 * `on_active_status_change`, `on_should_close`, `on_close` and `on_input`
 * callbacks):
 *
 * - `window.platformWindowResized()` when its size or scale factor changed;
 * - `window.platformWindowMoved()` when it moved on the desktop;
 * - `window.platformWindowActiveChanged(active)` when it got or lost the keyboard focus;
 * - `window.platformWindowCloseRequested()` when the user asks to close it;
 * - `window.platformWindowClosed()` when it is gone without the Glaze window having closed it;
 * - `GlazeInput.windowMouseDown(window, ...)` and the other `GlazeInput.windowMouse*`
 *   functions for its mouse events, in its own coordinates.
 *
 * Tests give a window a platform window of their own
 * (`WindowOptions.platformWindow`) and call the same functions.
 */
interface PlatformWindow {

    /**
     * Called once by the Glaze window that takes this platform window,
     * before anything else: from now on the platform window reports to it.
     */
    function attach(window:Window):Void;

    /**
     * Shows what `renderable` draws in the window. Called once, when the
     * Glaze window is created.
     */
    function present(renderable:SceneRenderable):Void;

    /** Width of the content of the window, in Ceramic units (logical pixels of a window without zoom). */
    function contentWidth():Float;

    /** Height of the content of the window, in Ceramic units. */
    function contentHeight():Float;

    /** Device pixels per Ceramic unit, on the display the window is on (`PlatformWindow::scale_factor`). */
    function scaleFactor():Float;

    /** The bounds of the content of the window on the desktop (`PlatformWindow::bounds`). */
    function bounds():Bounds;

    /** Moves and resizes the window on the desktop. */
    function setBounds(bounds:Bounds):Void;

    /** The area of the desktop the window can use on its display, or null when the platform does not tell. */
    function displayBounds():Null<Bounds>;

    /** Whether the window has the keyboard focus of the system (`PlatformWindow::is_active`). */
    function isActive():Bool;

    /** Whether the window is on the desktop: not hidden and not minimized. */
    function isVisible():Bool;

    function isMinimized():Bool;

    /** `PlatformWindow::is_maximized` */
    function isMaximized():Bool;

    /** `PlatformWindow::is_fullscreen` */
    function isFullscreen():Bool;

    /** Brings the window to the front and gives it the keyboard focus (`PlatformWindow::activate`). */
    function activate():Void;

    /** `PlatformWindow::minimize` */
    function minimize():Void;

    function maximize():Void;

    /** Back to its regular size, from minimized or maximized. */
    function restore():Void;

    function setFullscreen(fullscreen:Bool):Void;

    function show():Void;

    function hide():Void;

    function title():Null<String>;

    /** `PlatformWindow::set_title` */
    function setTitle(title:String):Void;

    /** Opens the window menu of the system at this position of the content, in Ceramic units (`PlatformWindow::show_window_menu`). */
    function showWindowMenu(x:Float, y:Float):Void;

    /**
     * The regions of the content that move or resize the window, flat as
     * `x, y, width, height, kind` in Ceramic units (`ceramic.WindowHitKind`),
     * the last matching region wins.
     */
    function setHitRegions(regions:Array<Float>):Void;

    /**
     * The Glaze window is closed: the platform window stops reporting to it
     * and closes the OS window if it owns it.
     */
    function close():Void;

}

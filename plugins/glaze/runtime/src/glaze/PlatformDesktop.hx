// New code for the Haxe port of GPUI (no GPUI origin): a port addition,
// ADD-021 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze;

/**
 * What a drag that leaves its window needs to know of the desktop (port
 * addition, ADD-021): where a point of a window is on it, which window of
 * the app is in front at one of its points, and keeping the mouse events
 * coming while the pointer is outside every window. `App.platformDesktop`
 * is `glaze.platform.CeramicPlatformDesktop` by default; tests give a
 * desktop of their own, whose windows are where they say.
 *
 * Desktop coordinates are the ones of `Window.bounds()` for a window with an
 * OS window: points on macOS and in Electron, pixels on Windows and X11.
 */
interface PlatformDesktop {

    /**
     * Whether the platform tells where the windows and the pointer are on
     * the desktop, and lets windows be placed. False on Wayland, in a
     * browser, on mobile and headless: a drag then stays in its window.
     */
    function supportsPositions():Bool;

    /**
     * Where `position`, in the coordinates of `window`, is on the desktop,
     * or null when it cannot be told.
     */
    function toDesktop(window:Window, position:Point):Null<Point>;

    /** Where `position` of the desktop is in the coordinates of `window`, or null. */
    function fromDesktop(window:Window, position:Point):Null<Point>;

    /**
     * The Glaze window of the app in front at `position` of the desktop,
     * or null: no window of the app is there, or one that shows no Glaze
     * window at that point. Never the window that shows a drag
     * (`NativeWindowOptions.utility` and not `focusable`).
     */
    function windowAt(position:Point):Null<Window>;

    /**
     * Keep the mouse events coming to the window the button went down in
     * while the pointer is outside of every window of the app, or stop.
     */
    function captureMouse(enabled:Bool):Void;

    /**
     * The options of the small OS window that shows a drag while its
     * pointer is over no window of the app, for a view of `bounds.size`
     * placed at `bounds.origin` of the desktop: without a frame, never
     * focused, above the others, out of the task bar, transparent where the
     * platform can. Null when no such window can be opened: the drag then
     * shows nothing while it is outside.
     */
    function dragWindowOptions(bounds:Bounds):Null<glaze.Window.WindowOptions>;

    /** Desktop units per unit of `window` (1 where the desktop counts in points). */
    function desktopScale(window:Window):Float;

}

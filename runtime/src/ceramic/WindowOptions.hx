package ceramic;

/**
 * How a `Window` is created (see `app.createWindow()`).
 *
 * ```haxe
 * var window = app.createWindow({
 *     title: 'Inspector',
 *     width: 320,
 *     height: 480
 * });
 * ```
 */
@:structInit
class WindowOptions {

    /**
     * Title of the window.
     */
    public var title:String = null;

    /**
     * Horizontal position of the window on the desktop, in desktop
     * coordinates (the unit of `settings.windowX`). Left to
     * `Settings.WINDOW_POSITION_UNDEFINED`, as `y`, the system places the
     * window.
     */
    public var x:Int = Settings.WINDOW_POSITION_UNDEFINED;

    /**
     * Vertical position of the window on the desktop. See `x`.
     */
    public var y:Int = Settings.WINDOW_POSITION_UNDEFINED;

    /**
     * Width of the content of the window, in logical units.
     */
    public var width:Int = 640;

    /**
     * Height of the content of the window, in logical units.
     */
    public var height:Int = 480;

    /**
     * Smallest width the user can give to the window, in logical units
     * (0: no minimum).
     */
    public var minWidth:Int = 0;

    /**
     * Smallest height the user can give to the window, in logical units
     * (0: no minimum).
     */
    public var minHeight:Int = 0;

    /**
     * Whether the user can resize the window.
     */
    public var resizable:Bool = true;

    /**
     * Creates the window without the frame of the system.
     */
    public var borderless:Bool = false;

    /**
     * A borderless window keeps the shadow of the system (Windows only,
     * ignored elsewhere).
     */
    public var borderlessShadow:Bool = false;

    /**
     * Creates the window hidden: it is shown with `window.show()`.
     */
    public var hidden:Bool = false;

    /**
     * Style of the title bar of the window on macOS.
     */
    public var titleBarStyle:TitleBarStyle = TitleBarStyle.DEFAULT;

    /**
     * With the overlay title bar on macOS: distance from the left edge of
     * the window to the left of the close button (negative: the place the
     * system gives).
     */
    public var trafficLightX:Float = -1;

    /**
     * With the overlay title bar on macOS: distance from the top edge of
     * the window to the top of the window buttons (negative: the place the
     * system gives).
     */
    public var trafficLightY:Float = -1;

    /**
     * A window that is a tool of another one: not in the task bar, not in
     * the list of windows of the app.
     */
    public var utility:Bool = false;

    /**
     * A window that stays above the others.
     */
    public var alwaysOnTop:Bool = false;

    /**
     * Whether the window takes the keyboard when it is clicked or shown
     * (`false`: it never does, as the image that follows a drag).
     */
    public var focusable:Bool = true;

    /**
     * A window that shows what is behind it where nothing opaque is drawn:
     * its `background` is then not drawn.
     */
    public var transparent:Bool = false;

    /**
     * The window this one belongs to (it stays above it): `screen` for the
     * main window, another `Window`, or `null` for none.
     */
    public var parent:RenderTarget = null;

    /**
     * Color drawn behind the visuals of the window. When not given, the one
     * of the main window is used (`settings.background`).
     */
    public var background:Null<Color> = null;

    /**
     * Antialiasing (multisampling) of the texture the visuals of the window
     * are rendered into: 0 for none, or a number of samples (2, 4, 8).
     */
    public var antialiasing:Int = 0;

}

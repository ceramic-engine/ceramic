// New code for the Haxe port of GPUI (GPUI opens an OS window for every
// window and has no such options object; the fields follow GPUI's
// `WindowOptions` and `TitlebarOptions` where they have one). See NOTICE.md.
package glaze;

/**
 * How the OS window of a Glaze window is created
 * (`WindowOptions.nativeWindow`), on the platforms where an app can open
 * more windows than its main one (`App.supportsNativeWindows()`: desktop,
 * and the web inside Electron).
 */
@:structInit
class NativeWindowOptions {

    /** Title of the window (GPUI `TitlebarOptions::title`) */
    public var title:Null<String> = null;

    /** Width of the content, in logical pixels. The `width` of the `WindowOptions` when not set. */
    public var width:Null<Float> = null;

    /** Height of the content, in logical pixels. The `height` of the `WindowOptions` when not set. */
    public var height:Null<Float> = null;

    /** Horizontal position on the desktop, in desktop coordinates (see `App.displays()`). Chosen by the system when not set. */
    public var x:Null<Int> = null;

    /** Vertical position on the desktop. Chosen by the system when not set. */
    public var y:Null<Int> = null;

    /** Smallest width the user can give to the window, 0 for none (GPUI `window_min_size`) */
    public var minWidth:Float = 0;

    /** Smallest height the user can give to the window, 0 for none */
    public var minHeight:Float = 0;

    /** Whether the user can resize the window. `WindowOptions.isResizable` when not set. */
    public var resizable:Null<Bool> = null;

    /** No frame of the system around the window: it draws its own title bar and borders (see the kit's `TitleBar` and `WindowBorder`) */
    public var borderless:Bool = false;

    /** Windows: the shadow and the rounded corners of the system around a borderless window */
    public var borderlessShadow:Bool = false;

    /**
     * macOS: the style of the title bar. `OVERLAY` keeps the window buttons
     * and lets the content use the whole window (GPUI
     * `TitlebarOptions::appears_transparent`).
     */
    public var titleBarStyle:ceramic.TitleBarStyle = ceramic.TitleBarStyle.DEFAULT;

    /**
     * macOS: where the window buttons are, from the top left corner of the
     * window (GPUI `TitlebarOptions::traffic_light_position`). The place the
     * system gives when not set.
     */
    public var trafficLightPosition:Null<Point> = null;

    /** The window is created hidden: show it with `window.showWindow()` (GPUI `WindowOptions::show`, inverted) */
    public var hidden:Bool = false;

    /** A tool window: no entry in the task bar or the window switcher (GPUI `WindowKind::PopUp`, `Floating`) */
    public var utility:Bool = false;

    /** The window stays above the other windows */
    public var alwaysOnTop:Bool = false;

    /** Whether the window can take the keyboard focus (GPUI `WindowOptions::focus`, for a window that never takes it) */
    public var focusable:Bool = true;

    /**
     * The mouse goes through the window to what is under it, where the
     * platform can (`ceramic.Window.setIgnoresMouse`): the window that shows
     * a drag under the pointer (port addition, ADD-021)
     */
    public var ignoresMouse:Bool = false;

    /** The window shows what is behind it where nothing opaque is drawn (GPUI `WindowBackgroundAppearance::Transparent`) */
    public var transparent:Bool = false;

    /**
     * The Glaze window this one belongs to: it stays above it and is
     * minimized and closed with it. A parent shown in the Ceramic screen
     * stands for the main window of the app.
     */
    public var parent:Null<Window> = null;

}

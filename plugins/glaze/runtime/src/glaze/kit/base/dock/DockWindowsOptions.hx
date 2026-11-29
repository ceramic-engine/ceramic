// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-063 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.AnyView;
import glaze.App;
import glaze.Bounds;
import glaze.Entity;
import glaze.PlatformDisplay;
import glaze.Window;

/**
 * What the user closing a window of the family does with its panels.
 */
enum DockWindowClose {
    /** The panels go back to the main window. */
    MoveToMain;

    /** The panels are closed, as from their tabs. */
    ClosePanels;
}

/**
 * Why `DockWindows` opens a window, handed to `DockWindowsOptions.windowOptions`.
 */
class DockWindowRequest {

    /** The panel the window opens for, or null for a window `load` opens again. */
    public final panel:Null<PanelView>;

    /**
     * Where the window goes on the desktop, or null when the caller did not
     * say. `DockWindows` writes it into `WindowOptions.nativeWindow` itself;
     * it is here for an application that gives the window another platform
     * window.
     */
    public final bounds:Null<Bounds>;

    /** The window is one `load` opens again. */
    public final restored:Bool;

    @:allow(glaze.kit.base.dock, tests)
    function new(panel:Null<PanelView>, bounds:Null<Bounds>, restored:Bool) {
        this.panel = panel;
        this.bounds = bounds;
        this.restored = restored;
    }

}

/**
 * How a family of dock areas opens and closes its windows (port addition,
 * KIT-063). Everything has a default: the application gives what it wants
 * its own.
 *
 * ```haxe
 * final windows = skin.dockWindows(area, window, {
 *     windowOptions: (request, cx) -> {nativeWindow: {titleBarStyle: OVERLAY, minWidth: 240, minHeight: 160}},
 *     buildRoot: (dockWindow, window, cx) -> cx.newEntity(_ -> new ToolWindow(dockWindow))
 * }, cx);
 * ```
 */
@:structInit
class DockWindowsOptions {

    /**
     * The options of the OS window of a new window of the family: its
     * frame, its title bar, its smallest size, the window it belongs to.
     * `DockWindows` then sets the title, and the position and the size
     * when it knows them. By default a regular window of the system.
     */
    public var windowOptions:Null<(request:DockWindowRequest, cx:App) -> glaze.Window.WindowOptions> = null;

    /**
     * The root view of a new window: what the application draws around the
     * area (`dockWindow.area`), its title bar first. The kit imposes none.
     * By default the area alone, filling the window.
     */
    public var buildRoot:Null<(dockWindow:DockWindow, window:Window, cx:App) -> AnyView> = null;

    /**
     * Builds the area of a new window. `DockSkin.dockWindows` gives one
     * that draws as the main area does, with its settings. By default a
     * bare `DockArea`.
     */
    public var buildArea:Null<(id:String, version:Null<Int>, window:Window, cx:App) -> Entity<DockArea>> = null;

    /**
     * Called for each new window once its area exists and before it holds
     * a panel: the place to give the area a drop policy, or another close
     * handler than the one of the main area.
     */
    public var configure:Null<(dockWindow:DockWindow, cx:App) -> Void> = null;

    /** The title of a window whose active panel is `panel` (null for none). By default the name of the panel. */
    public var title:Null<(panel:Null<PanelView>, cx:App) -> String> = null;

    /** What the user closing a window does with its panels. */
    public var userClose:DockWindowClose = MoveToMain;

    /**
     * Where a panel goes in the main area when it comes back and the group
     * it left is gone, or null for the default: the first group of the
     * region it left, then of the centre.
     */
    public var returnTarget:Null<(panel:PanelView, main:DockArea, cx:App) -> Null<InsertTarget>> = null;

    /** The size of a window opened without bounds, when `windowOptions` gives none. */
    public var defaultWidth:Float = 640;

    public var defaultHeight:Float = 480;

    /**
     * Whether windows can be opened. By default `App.supportsNativeWindows()`.
     * For an application whose windows have another platform window.
     */
    public var supported:Null<(cx:App) -> Bool> = null;

    /**
     * Whether a tab can be dragged out of its window (port addition,
     * KIT-066): over another window of the family it is dropped as in its
     * own, and released over no window of the application it gets a window
     * of its own at the pointer. Where the platform does not tell where
     * windows are (Wayland, a browser), tabs stay in their window whatever
     * this says. Read when an area joins the family.
     */
    public var dragOut:Bool = true;

    /**
     * Whether `panel`, released over no window, gets a window of its own
     * (KIT-066). By default every panel does. A panel that is refused
     * stays where it was; it can still be dropped in another window of the
     * family.
     */
    public var canDragOut:Null<(panel:PanelView, cx:App) -> Bool> = null;

    /**
     * Where the first tab of a new window is drawn in its content, for a
     * root (`buildRoot`) that draws something above or beside the area: the
     * window of a tab released over no window is placed so that its tab is
     * under the pointer (KIT-066). By default the top left corner. In
     * units of the interface: the new window is taken to have the zoom
     * (`WindowOptions.zoom`) of the window the tab comes from.
     */
    public var dragOutTabOrigin:glaze.Point = new glaze.Point(0, 0);

    /**
     * The size of the window `panel` gets when it is released over no
     * window (KIT-066), or null for `defaultWidth` and `defaultHeight`.
     */
    public var dragOutSize:Null<(panel:PanelView, cx:App) -> Null<glaze.Size>> = null;

    /** The displays windows are kept on when a layout is loaded. By default `App.displays()`. */
    public var displays:Null<(cx:App) -> Array<PlatformDisplay>> = null;

}

// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-063 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.Entity;
import glaze.Point;
import glaze.Window;

/**
 * What a family of dock areas reports (port addition, KIT-063). Subscribe
 * with `cx.subscribe(windows, DockWindowsEvent, ...)`.
 */
enum DockWindowsEvent {
    /**
     * The layout of the family changed: the layout of one of its areas, a
     * window opened, closed, moved or resized. Subscribe to persist
     * `DockWindows.dump`; it fires often, so debounce.
     */
    LayoutChanged;

    /** A window was opened, by a move or by `load`. */
    WindowOpened(window:DockWindow);

    /** A window left the family: its OS window is closing or closed. */
    WindowClosed(window:DockWindow);

    /** The title of a window changed: its active panel did. */
    TitleChanged(window:DockWindow);

    /** Another area of the family became the active one. */
    ActiveChanged;

    /**
     * The drag of a panel of `area` ended over nothing that takes panels
     * (KIT-064). `position` is in the coordinates of `window`, the window
     * of that area.
     */
    DragEnded(panel:PanelId, area:Entity<DockArea>, window:Window, position:Point);
}

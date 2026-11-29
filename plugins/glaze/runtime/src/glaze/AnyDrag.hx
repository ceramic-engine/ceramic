// Ported from gpui-pre 0.3.10: src/app.rs
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze;

/**
 * Contains state associated with an active drag operation, started by dragging an element
 * within the window or by dragging into the app from the underlying platform.
 */
class AnyDrag {

    /** The view used to render this drag */
    public var view:AnyView;

    /** The value of the dragged item, to be dropped */
    public var value:Dynamic;

    /**
     * This is used to render the dragged item in the same place
     * on the original element that the drag was initiated
     */
    public var cursorOffset:Point;

    /** The cursor style to use while dragging */
    public var cursorStyle:Null<CursorStyle>;

    /**
     * Whether the drag may leave its window (port addition, ADD-021): over
     * another window of the app, that window gets its moves and its drop;
     * over none, its view follows the pointer in a small OS window. Set when
     * the drag starts, from `dragAcrossWindows()` on the dragged element or
     * from a dragged value that is a `WindowLeavingDrag`.
     */
    public var mayLeaveWindow:Bool = false;

    /**
     * The window the drag started in (port addition, ADD-021). Null for a
     * drag that was not started by an element (`cx.activeDrag = ...`): every
     * window that draws then paints it, as GPUI does.
     */
    public var sourceWindow:Null<Window> = null;

    /**
     * The window the pointer of the drag is over, the only one that paints
     * its view: `sourceWindow` unless the drag left it (`mayLeaveWindow`),
     * null over no window of the app.
     */
    public var window:Null<Window> = null;

    /** Where the pointer is on the desktop, when the drag may leave its window and the platform tells. */
    public var desktopPosition:Null<Point> = null;

    /** The size its view was laid out at when it was last painted in a window, null before. */
    public var viewSize:Null<Size> = null;

    /** A drop listener took the value (set before the listener is called). */
    public var dropped:Bool = false;

    /** The drag was stopped before the release (`App.stopActiveDrag`). */
    public var cancelled:Bool = false;

    /** The drag is over: it is not `App.activeDrag` any more. */
    public var ended:Bool = false;

    /**
     * Once ended: the window the pointer was over (null: none of the app)
     * and where the pointer was, in the coordinates of that window, or of
     * `sourceWindow` when it was over none.
     */
    public var endWindow:Null<Window> = null;

    public var endPosition:Null<Point> = null;

    /** What follows the drag across the windows, while it may leave its window. */
    @:allow(glaze)
    var session:Null<WindowDrag> = null;

    /** Whether `window` paints the view of the drag. */
    public inline function paintsIn(window:Window):Bool {
        return sourceWindow == null || this.window == window;
    }

    public function new(view:AnyView, value:Dynamic, cursorOffset:Point, ?cursorStyle:CursorStyle) {
        this.view = view;
        this.value = value;
        this.cursorOffset = cursorOffset;
        this.cursorStyle = cursorStyle;
    }

    /**
     * Whether the dragged value is an instance of exactly the given class
     * (Rust compares the `TypeId` of the value).
     */
    public inline function valueIs(type:Class<Dynamic>):Bool {
        return Type.getClass(value) == type;
    }

}

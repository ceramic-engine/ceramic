// New code for the Haxe port of GPUI (no GPUI origin): a port addition,
// ADD-021 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze;

import glaze.Window.WindowOptions;

/**
 * A drag that leaves its window (port addition, ADD-021; GPUI has no such
 * thing: a drag started in a window stays in it, and a drag between windows
 * goes through the drag and drop of the system).
 *
 * While the button is down, the system keeps giving the mouse events to the
 * window it went down in. The platform bridge (`GlazeInput`) hands the moves
 * and the release of that window here while the active drag of the app may
 * leave its window (`AnyDrag.mayLeaveWindow`). The pointer is placed on the
 * desktop (`App.platformDesktop`) and the window of the app in front there
 * is found:
 *
 * - over the window the drag started in, nothing changes;
 * - over another window, that window gets the moves as if the mouse were in
 *   it (its `onDragMove` listeners and its drag over styles run), it paints
 *   the view of the drag, and the release is dispatched to it first, so a
 *   drop listener under the pointer takes the value;
 * - over no window (or over the frame of one, outside of what it draws), the
 *   view is shown by a small OS window that follows the
 *   pointer (`PlatformDesktop.dragWindowOptions`), opened the first time
 *   the pointer is there, hidden while it is over a window and closed when
 *   the drag ends.
 *
 * The window the drag started in gets every move and the release as before,
 * with a position outside of it while the pointer is elsewhere: it shows no
 * hover for the drag there.
 */
@:allow(glaze)
class WindowDrag {

    /** How far outside of a window the pointer is told to be when another window covers that window at the pointer. */
    static inline final OUTSIDE:Float = 1.0;

    /** The size of the OS window of a drag whose view was never laid out. */
    static inline final DEFAULT_WIDTH:Float = 160;

    static inline final DEFAULT_HEIGHT:Float = 32;

    final app:App;

    final drag:AnyDrag;

    final desktop:PlatformDesktop;

    /** The OS window that shows the drag over no window of the app. */
    var dragWindow:Null<Window> = null;

    var dragWindowVisible:Bool = false;

    /** No OS window could be opened for the drag: not tried again. */
    var dragWindowRefused:Bool = false;

    var finished:Bool = false;

    function new(app:App, drag:AnyDrag, desktop:PlatformDesktop) {
        this.app = app;
        this.drag = drag;
        this.desktop = desktop;
    }

    /** The drag became the active one of `cx`. */
    static function started(drag:AnyDrag, cx:App):Void {
        if (drag.session != null || drag.sourceWindow == null)
            return;
        final desktop = cx.platformDesktop;
        if (!desktop.supportsPositions())
            return;
        drag.session = new WindowDrag(cx, drag, desktop);
        desktop.captureMouse(true);
    }

    /** The drag is not the active one any more. */
    static function ended(drag:AnyDrag, cx:App):Void {
        final session = drag.session;
        if (session != null) session.finish();
    }

    /**
     * Whether the moves and the release `window` gets from the system are
     * to be handed to `mouseMove` and `mouseUp`: a drag that may leave its
     * window is active.
     */
    public static inline function isActive(window:Window):Bool {
        final drag = window.app.activeDrag;
        return drag != null && drag.session != null;
    }

    /**
     * The system reports a move to `window`, at `position` in its
     * coordinates, while a drag that may leave its window is active.
     * Dispatches it to the windows concerned. Returns false, with nothing
     * dispatched, when no such drag is active or the desktop does not tell
     * where the pointer is: the caller dispatches the event to `window`.
     */
    public static function mouseMove(window:Window, position:Point, ?pressedButton:MouseButton, ?modifiers:Modifiers):Bool {
        final drag = window.app.activeDrag;
        final session = drag != null ? drag.session : null;
        return session != null && session.route(window, position, false, pressedButton, modifiers, 1);
    }

    /** The system reports the release of `button` to `window`: see `mouseMove`. */
    public static function mouseUp(window:Window, button:MouseButton, position:Point, ?modifiers:Modifiers, clickCount:Int = 1):Bool {
        final drag = window.app.activeDrag;
        final session = drag != null ? drag.session : null;
        return session != null && session.route(window, position, true, button, modifiers, clickCount);
    }

    function route(from:Window, position:Point, release:Bool, button:Null<MouseButton>, modifiers:Null<Modifiers>, clickCount:Int):Bool {
        final drag = this.drag;
        final source = drag.sourceWindow;
        if (finished || source == null || source.isDestroyed())
            return false;
        final point = desktop.toDesktop(from, position);
        if (point == null)
            return false;
        drag.desktopPosition = point;

        var target = desktop.windowAt(point);
        if (target != null && (target.isDestroyed() || target == dragWindow)) target = null;
        // (the window the event comes from keeps the position it was given)
        final local = target == from ? position : (target != null ? desktop.fromDesktop(target, point) : null);
        if (local == null) target = null;

        // The window the pointer left: told that the pointer is outside of it
        final previous = drag.window;
        if (previous != target) {
            drag.window = target;
            if (previous != null && previous != source && !previous.isDestroyed()) {
                previous.dispatchEvent(new MouseMoveEvent(outsideOf(previous, point), button, modifiers));
                previous.dispatchEvent(new MouseExitEvent(outsideOf(previous, point), button, modifiers));
                previous.refresh();
            }
            source.refresh();
        }

        // Shown by its own window where no window of the app paints it: over none,
        // and over the frame of one (its title bar), outside of what it draws
        if (!release && (target == null || !contains(target, local))) showDragWindow(point);
        else hideDragWindow();

        if (release) {
            // The window under the pointer first: a drop listener takes the
            // value while the drag is still the active one
            if (target != null && target != source) {
                target.dispatchEvent(new MouseUpEvent(button, local, modifiers, clickCount));
            }
            if (!source.isDestroyed()) {
                final sourcePosition = target == source ? local : outsideOf(source, point);
                source.dispatchEvent(new MouseUpEvent(button, sourcePosition, modifiers, clickCount));
            }
            // (no window ended it: the source window is gone)
            if (app.activeDrag == drag) app.activeDrag = null;
        }
        else {
            final sourcePosition = target == source ? local : outsideOf(source, point);
            source.dispatchEvent(new MouseMoveEvent(sourcePosition, button, modifiers));
            if (target != null && target != source && app.activeDrag == drag && !target.isDestroyed()) {
                target.dispatchEvent(new MouseMoveEvent(local, button, modifiers));
            }
        }
        return true;
    }

    static function contains(window:Window, position:Point):Bool {
        final width:Float = @:privateAccess window._viewportSize.width;
        final height:Float = @:privateAccess window._viewportSize.height;
        return position.x >= 0 && position.y >= 0 && position.x < width && position.y < height;
    }

    /**
     * Where a pointer at `point` of the desktop is in `window`, for a
     * window the pointer is not over: its real position, or the nearest
     * one outside when another window covers `window` there.
     */
    function outsideOf(window:Window, point:Point):Point {
        final local = desktop.fromDesktop(window, point);
        final width:Float = @:privateAccess window._viewportSize.width;
        final height:Float = @:privateAccess window._viewportSize.height;
        if (local == null)
            return new Point(-OUTSIDE, -OUTSIDE);
        final x:Float = local.x;
        final y:Float = local.y;
        if (x < 0 || y < 0 || x >= width || y >= height)
            return local;
        final left = x;
        final right = width - x;
        final top = y;
        final bottom = height - y;
        final least = Math.min(Math.min(left, right), Math.min(top, bottom));
        return if (least == left) new Point(-OUTSIDE, y);
        else if (least == right) new Point(width + OUTSIDE, y);
        else if (least == top) new Point(x, -OUTSIDE);
        else new Point(x, height + OUTSIDE);
    }

/// The OS window of the drag

    /** Where the OS window of the drag goes for a pointer at `point` of the desktop. */
    function dragWindowBounds(point:Point):Bounds {
        final source = drag.sourceWindow;
        final scale = source != null && !source.isDestroyed() ? desktop.desktopScale(source) : 1.0;
        // The view is laid out in the units of a zoomed window (the window of the drag has the zoom of
        // the window the drag started in), its OS window is counted without the zoom
        final zoom = sourceZoom();
        final size = drag.viewSize;
        final width = size != null ? Math.fceil(size.width * zoom) : DEFAULT_WIDTH;
        final height = size != null ? Math.fceil(size.height * zoom) : DEFAULT_HEIGHT;
        return new Bounds(
            new Point(Math.fround(point.x - drag.cursorOffset.x * zoom * scale), Math.fround(point.y - drag.cursorOffset.y * zoom * scale)),
            new Size(Math.max(1, width), Math.max(1, height)));
    }

    /** The zoom of the window the drag started in (`Window.setZoom`), 1 once that window is gone. */
    function sourceZoom():Float {
        final source = drag.sourceWindow;
        return source != null && !source.isDestroyed() ? source.zoom() : 1.0;
    }

    /**
     * Runs `f` in the scope of the window the drag started in
     * (`Window.setScope`): the view of the drag was made there, and the
     * OS window that shows it is a window of nobody.
     */
    function inSourceScope(f:() -> Void):Void {
        final source = drag.sourceWindow;
        if (source != null && !source.isDestroyed()) {
            source.inScope(() -> {
                f();
                return true;
            });
        }
        else f();
    }

    function showDragWindow(point:Point):Void {
        if (dragWindowRefused)
            return;
        final bounds = dragWindowBounds(point);
        var window = dragWindow;
        if (window != null && window.isDestroyed()) {
            dragWindow = null;
            window = null;
        }
        if (window == null) {
            final options = desktop.dragWindowOptions(bounds);
            if (options == null) {
                dragWindowRefused = true;
                return;
            }
            // What the view shows is as large as in the window it comes from
            final zoom = sourceZoom();
            if (zoom != 1.0) options.zoom = zoom;
            final session = this;
            try {
                window = Window.open(app, options, (window:Window, cx:App) -> {
                    final root:AnyView = cx.newEntity((_:Context<DragWindowView>) -> new DragWindowView(session));
                    return root;
                });
            }
            catch (e:haxe.Exception) {
                ceramic.Shortcuts.log.warning('Glaze: the window of a drag could not be opened (${e.message})');
                dragWindowRefused = true;
                return;
            }
            dragWindow = window;
            dragWindowVisible = true;
            return;
        }
        final current = window.bounds();
        if (current.origin.x != bounds.origin.x || current.origin.y != bounds.origin.y
            || current.size.width != bounds.size.width || current.size.height != bounds.size.height) {
            window.setBounds(bounds);
        }
        if (!dragWindowVisible) {
            dragWindowVisible = true;
            final platformWindow = window.platformWindow;
            if (platformWindow != null) platformWindow.show();
            window.refresh();
        }
    }

    function hideDragWindow():Void {
        final window = dragWindow;
        if (window == null || !dragWindowVisible)
            return;
        dragWindowVisible = false;
        if (!window.isDestroyed()) {
            final platformWindow = window.platformWindow;
            if (platformWindow != null) platformWindow.hide();
        }
    }

    /** The view of the drag was laid out at `size` in its OS window. */
    function dragWindowMeasured(size:Size):Void {
        final previous = drag.viewSize;
        if (previous != null && previous.width == size.width && previous.height == size.height)
            return;
        drag.viewSize = size;
        final window = dragWindow;
        if (finished || window == null || window.isDestroyed() || drag.desktopPosition == null)
            return;
        final bounds = dragWindowBounds(drag.desktopPosition);
        app.defer(_ -> {
            if (!finished && !window.isDestroyed()) window.setBounds(bounds);
        });
    }

    function finish():Void {
        if (finished)
            return;
        finished = true;
        desktop.captureMouse(false);
        final drag = this.drag;
        final source = drag.sourceWindow;
        // The window the pointer was over stops showing the drag
        final over = drag.window;
        if (over != null && over != source && !over.isDestroyed()) {
            if (drag.cancelled && drag.desktopPosition != null) {
                final outside = outsideOf(over, drag.desktopPosition);
                over.dispatchEvent(new MouseMoveEvent(outside));
                over.dispatchEvent(new MouseExitEvent(outside));
            }
            over.refresh();
        }
        if (source != null && !source.isDestroyed()) source.refresh();
        final window = dragWindow;
        dragWindow = null;
        dragWindowVisible = false;
        if (window != null && !window.isDestroyed()) window.removeWindow();
    }

}

/**
 * The root of the OS window of a drag: the view of the drag, laid out as a
 * window lays it out under the pointer.
 */
@:allow(glaze)
private class DragWindowView extends Model implements Render {

    final session:WindowDrag;

    public function new(session:WindowDrag) {
        super();
        this.session = session;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return new DragWindowElement(session);
    }

}

@:allow(glaze)
private class DragWindowElement extends Element {

    final session:WindowDrag;

    var element:Null<AnyElement> = null;

    public function new(session:WindowDrag) {
        this.session = session;
    }

    public function requestLayout(id:Null<GlobalElementId>, window:Window, cx:App):LayoutId {
        return window.requestLayout(@:privateAccess glaze.Style.sharedDefaultStyle(), null, cx);
    }

    public function prepaint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        final session = this.session;
        if (@:privateAccess session.finished)
            return;
        final drag = @:privateAccess session.drag;
        final space = new SizeOf<AvailableSpace>(AvailableSpace.MinContent, AvailableSpace.MinContent);
        @:privateAccess session.inSourceScope(() -> {
            final element = drag.view.intoAnyElement();
            final size = element.layoutAsRoot(space, window, cx);
            element.prepaintAsRoot(new Point(0, 0), space, window, cx);
            this.element = element;
            @:privateAccess session.dragWindowMeasured(size);
        });
    }

    public function paint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        final element = this.element;
        if (element != null) @:privateAccess session.inSourceScope(() -> element.paint(window, cx));
    }

}

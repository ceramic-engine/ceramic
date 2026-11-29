// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-064 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.App;
import glaze.Bounds;
import glaze.Element;
import glaze.GlobalElementId;
import glaze.LayoutId;
import glaze.MouseUpEvent;
import glaze.WeakEntity;
import glaze.Window;

/**
 * Tells the area a panel was dragged out of when the drag ends over nothing
 * that takes panels (port addition, KIT-064).
 *
 * It paints nothing. A skin puts it in the preview it draws under the
 * pointer while a panel is dragged: the preview is drawn as long as the drag
 * lasts, and an element is the only thing that can listen to the mouse of
 * the window. The release of the button is seen here before the tab groups
 * see it, so the answer is read once they all did.
 */
class DragEndTracker extends Element {

    final drag:DragPanel;

    final area:WeakEntity<DockArea>;

    public function new(drag:DragPanel, area:WeakEntity<DockArea>) {
        this.drag = drag;
        this.area = area;
    }

    public function requestLayout(id:Null<GlobalElementId>, window:Window, cx:App):LayoutId {
        return window.requestLayout(@:privateAccess glaze.Style.sharedDefaultStyle(), null, cx);
    }

    public function prepaint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {}

    public function paint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        final drag = this.drag;
        final area = this.area;
        window.onMouseEvent(MouseUp, (event, phase, window, cx) -> {
            if (!phase.bubble()) return;
            final position = (cast event : MouseUpEvent).position;
            window.defer(cx, (_, cx) -> {
                if (drag.wasDropped() || drag.endReported()) return;
                drag.markEndReported();
                area.tryUpdate(cx, (area, acx) -> area.reportDragEnded(drag, position, acx));
            });
        });
    }

}

// New code for the Haxe port of gpui-kit (no gpui-kit origin): a port addition
// to the dock of crates/base/src/dock (Longbridge, Apache-2.0), KIT-064 in
// docs/DEVIATIONS.md. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.Point;

/**
 * The drag of a panel ended over nothing that takes panels (port addition,
 * KIT-064): the button was released outside every tab group, and the panel
 * stays where it was.
 *
 * The `DockArea` the panel was dragged out of emits it. Nothing listens by
 * default. An application that lets a tab be torn off into a window of its
 * own subscribes with `cx.subscribe(area, PanelDragEnded, ...)`.
 */
class PanelDragEnded {

    final panelValue:PanelId;

    final sourceValue:NodeId;

    final positionValue:Point;

    @:allow(glaze.kit.base.dock, tests)
    function new(panel:PanelId, source:NodeId, position:Point) {
        this.panelValue = panel;
        this.sourceValue = source;
        this.positionValue = position;
    }

    /** The panel that was dragged. */
    public inline function panel():PanelId {
        return panelValue;
    }

    /** The tab group it was dragged out of, and still is in. */
    public inline function source():NodeId {
        return sourceValue;
    }

    /** Where the pointer was when the button was released, in the coordinates of the window of the area. */
    public inline function position():Point {
        return positionValue;
    }

    public function toString():String {
        return 'PanelDragEnded($panelValue, ${positionValue.x}, ${positionValue.y})';
    }

}

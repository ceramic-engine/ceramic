// Ported from gpui-kit 0.8.1: crates/base/src/dock/drag.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.Point;
import glaze.Size;

/**
 * A panel being dragged out of a tab group.
 *
 * The panel is carried as a `PanelId` rather than a view handle: the layout
 * algebra already addresses panels this way. A consumer resolves the id back
 * to a view through the dock area's panel map.
 *
 * Rust `Clone` shares the drag offset and the preview size cells
 * (`Rc<Cell<..>>`); `clone()` does the same. Rust also renders the value
 * itself as the drag view; here `DragPanelView` is that view.
 */
class DragPanel implements glaze.WindowLeavingDrag {

    static var NEXT_DRAG_SESSION_ID:Int = 1;

    final panelValue:PanelId;

    final sourceValue:NodeId;

    final cells:DragPanelCells;

    final dragSessionIdValue:Int;

    public function new(panel:PanelId, source:NodeId, ?shared:DragPanel) {
        this.panelValue = panel;
        this.sourceValue = source;
        this.cells = shared != null ? shared.cells : new DragPanelCells();
        this.dragSessionIdValue = shared != null ? shared.dragSessionIdValue : NEXT_DRAG_SESSION_ID++;
    }

    public function clone():DragPanel {
        return new DragPanel(panelValue, sourceValue, this);
    }

    public inline function panel():PanelId {
        return panelValue;
    }

    /**
     * The tab group this panel was dragged out of.
     */
    public inline function source():NodeId {
        return sourceValue;
    }

    public inline function dragOffset():Point {
        return cells.dragOffset;
    }

    /**
     * Records where inside the panel the drag started, so a preview can be
     * positioned relative to the cursor.
     */
    public inline function setDragOffset(offset:Point):Void {
        cells.dragOffset = offset;
    }

    /**
     * How large the drag preview is on screen.
     *
     * The dock reads it to decide where a drop placeholder flies in from,
     * which is hit geometry rather than styling; the skin that draws the
     * preview reports it here. Defaults to zero, which degrades to a
     * placeholder that grows out of the cursor rather than out of the preview.
     */
    public inline function previewSize():Size {
        return cells.previewSize;
    }

    public inline function setPreviewSize(size:Size):Void {
        cells.previewSize = size;
    }

    public inline function dragSessionId():Int {
        return dragSessionIdValue;
    }

    /**
     * Whether something that takes panels got this one when the button was
     * released (port addition, KIT-064). A tab group marks it, whether or
     * not the drop moved the panel. Shared by the clones, like the offset.
     */
    /**
     * Addition: whether the group the pointer was last over keeps the panel
     * out. The preview of the drag is dimmed while it does.
     */
    public inline function isRefused():Bool {
        return cells.refused;
    }

    /**
     * `by` names what keeps the panel out (the entity id of a group, or of
     * an area for its empty centre): the one that refused is the one that
     * takes the mark back when the pointer leaves it (`refusedBy`).
     */
    @:allow(glaze.kit.base.dock, tests)
    inline function setRefused(refused:Bool, by:Int = 0):Void {
        cells.refused = refused;
        cells.refusedBy = refused ? by : 0;
    }

    /** What marked the drag as refused (see `setRefused`), or 0. */
    @:allow(glaze.kit.base.dock, tests)
    inline function refusedBy():Int {
        return cells.refusedBy;
    }

    public inline function wasDropped():Bool {
        return cells.dropped;
    }

    /**
     * Say the drag ended on something that takes panels (KIT-064). For a
     * drop target of the application's own, outside the dock.
     */
    public inline function markDropped():Void {
        cells.dropped = true;
    }

    /**
     * The entity id of the dock area the panel was dragged out of, or 0
     * when it is not known (port addition, KIT-066): a `NodeId` names a
     * group within one area only, and a drag may go to another area.
     */
    public inline function sourceArea():Int {
        return cells.sourceArea;
    }

    /**
     * Whether the drag may leave its window (port addition, KIT-066): the
     * area the panel is dragged out of is one of a family of windows
     * (`DockWindows`). `glaze.WindowLeavingDrag`.
     */
    public function dragMayLeaveWindow():Bool {
        return cells.leavesWindow;
    }

    /** Says where the drag comes from (KIT-066). Called by the group that makes the drag. */
    @:allow(glaze.kit.base.dock, tests)
    inline function setOrigin(sourceArea:Int, leavesWindow:Bool):Void {
        cells.sourceArea = sourceArea;
        cells.leavesWindow = leavesWindow;
    }

    @:allow(glaze.kit.base.dock)
    inline function endReported():Bool {
        return cells.endReported;
    }

    @:allow(glaze.kit.base.dock)
    inline function markEndReported():Void {
        cells.endReported = true;
    }

}

private class DragPanelCells {

    public var dragOffset:Point = new Point(0, 0);

    public var previewSize:Size = new Size(0, 0);

    public var refused:Bool = false;

    public var refusedBy:Int = 0;

    public var dropped:Bool = false;

    public var endReported:Bool = false;

    public var sourceArea:Int = 0;

    public var leavesWindow:Bool = false;

    public function new() {}

}

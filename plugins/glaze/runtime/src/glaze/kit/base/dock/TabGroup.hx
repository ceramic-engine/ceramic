// Ported from gpui-kit 0.8.1: crates/base/src/dock/tab_group.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.base.dock;

import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.DragMoveEvent;
import glaze.FocusHandle;
import glaze.IntoElement;
import glaze.Model;
import glaze.Point;
import glaze.Render;
import glaze.SpringMath;
import glaze.WeakEntity;
import glaze.Window;
import glaze.kit.base.Geometry.Placement;

import glaze.Prelude.*;

using glaze.kit.base.ElementExt;
using glaze.kit.base.Observe;

/**
 * A tab group's behavior, with no appearance of its own.
 *
 * It owns the panel list mirrored from the layout tree, the displayed index,
 * the focus handle, drag and drop hit state, and the zoom flag. Everything
 * visible is produced by the `TabGroupRenderer` the host installs.
 *
 * The group holds no handle on its container. What the container knows (the
 * facts in `TabGroupConstraints`) is pushed in, and what the group needs done
 * is emitted as a `TabGroupEvent`. That keeps a group constructible, and
 * testable, on its own.
 */
class TabGroup extends Model implements Render {

    final nodeValue:NodeId;

    /**
     * Handed to the callbacks in `TabGroupContext`, which are built from a
     * plain `App` and so cannot ask for it.
     */
    final self:WeakEntity<TabGroup>;

    var panelsValue:Array<PanelView> = [];

    var activeIxValue:Int = 0;

    var zoomed:Bool = false;

    var constraints:TabGroupConstraints;

    final ownFocusHandle:FocusHandle;

    @:allow(glaze.kit.base.dock, tests)
    final active:ActiveTracker = new ActiveTracker();

    @:allow(glaze.kit.base.dock, tests)
    var dropIndicator:Null<DropIndicator> = null;

    var renderer:TabGroupRenderer;

    /**
     * Only a container builds groups: a group is the entity mirror of one
     * `Tabs` node, and it is created when that node first appears in the
     * tree. `DockArea` is the only caller outside tests.
     */
    @:allow(glaze.kit.base.dock, tests)
    function new(node:NodeId, window:Window, cx:Context<TabGroup>) {
        super();
        this.nodeValue = node;
        this.self = cx.weakEntity();
        // A group that no container has placed yet can do nothing.
        this.constraints = TabGroupConstraints.sealed();
        this.ownFocusHandle = cx.focusHandle();
        this.renderer = new BareTabGroup();
    }

    public function withRenderer(renderer:TabGroupRenderer):TabGroup {
        this.renderer = renderer;
        return this;
    }

    /**
     * Whether a dragged panel may land in this group, asked while it is over
     * the group and when it is dropped (port addition, KIT-050). The
     * container supplies it: only the container knows where the group is.
     * `null`, the default, accepts every panel.
     */
    var accepts:Null<(PanelId, App) -> Bool> = null;

    @:allow(glaze.kit.base.dock, tests)
    function withAcceptance(accepts:Null<(PanelId, App) -> Bool>):TabGroup {
        this.accepts = accepts;
        return this;
    }

    /** The entity id of the area that holds the group, 0 when not told (KIT-066) */
    var areaKey:Int = 0;

    /** Whether the area takes this panel of another area, and whether its tabs may leave their window (KIT-066) */
    var takesForeign:Null<(PanelId, App) -> Bool> = null;

    var dragsLeaveWindow:Null<() -> Bool> = null;

    /**
     * What the container says of itself, for a drag that goes from an area
     * to another (port addition, KIT-066): its entity id, whether it takes
     * a panel that another area holds, and whether a tab dragged out of the
     * group may leave its window.
     */
    @:allow(glaze.kit.base.dock, tests)
    function withArea(areaKey:Int, takesForeign:Null<(PanelId, App) -> Bool>, dragsLeaveWindow:Null<() -> Bool>):TabGroup {
        this.areaKey = areaKey;
        this.takesForeign = takesForeign;
        this.dragsLeaveWindow = dragsLeaveWindow;
        return this;
    }

    /** Whether the drag comes from a group of another area (KIT-066). */
    inline function isForeign(drag:DragPanel):Bool {
        return areaKey != 0 && drag.sourceArea() != 0 && drag.sourceArea() != areaKey;
    }

    /**
     * Whether the dragged panel may land in this group: the container lets
     * it (KIT-050), and a panel of another area is one this area takes
     * (KIT-066).
     */
    function takes(drag:DragPanel, cx:App):Bool {
        if (isForeign(drag) && (takesForeign == null || !takesForeign(drag.panel(), cx))) return false;
        return acceptsPanel(drag.panel(), cx);
    }

    /** Whether `panel` may be dropped here (KIT-050). */
    public function acceptsPanel(panel:PanelId, cx:App):Bool {
        return accepts == null || accepts(panel, cx);
    }

    /**
     * The `Tabs` node this group mirrors.
     */
    public inline function node():NodeId {
        return nodeValue;
    }

    public inline function panels():Array<PanelView> {
        return panelsValue;
    }

    public inline function activeIx():Int {
        return activeIxValue;
    }

    /**
     * The panel currently on screen, which is the displayed tab unless it has
     * gone invisible, in which case rendering falls back to the first visible
     * panel.
     */
    public function activePanel(cx:App):Null<PanelView> {
        if (activeIxValue >= panelsValue.length) return null;
        final panel = panelsValue[activeIxValue];
        if (panel.visible(cx)) return panel;
        final visible = visiblePanels(cx);
        return visible.length > 0 ? visible[0] : null;
    }

    public inline function isZoomed():Bool {
        return zoomed;
    }

    public inline function isCollapsed():Bool {
        return constraints.isCollapsed();
    }

    /**
     * Whether closing this group's displayed panel is allowed at all: the
     * container must permit it, the group must have somewhere to go, and the
     * displayed panel must itself be closable.
     */
    public function isClosable(cx:App):Bool {
        if (!constraints.isClosable() || !draggable(cx)) return false;
        final panel = activePanel(cx);
        return panel != null && panel.closable(cx);
    }

    /**
     * Display `ix`, if it names a tab that is not already displayed.
     */
    public function selectTab(ix:Int, window:Window, cx:Context<TabGroup>):Void {
        if (ix >= panelsValue.length || ix == activeIxValue) return;

        activeIxValue = ix;
        focusActivePanel(window, cx);
        scheduleActiveSync(window, cx);
        cx.emit(TabGroupEvent.ActiveChanged(ix));
        cx.notify();
    }

    /**
     * Ask the container to close `panel`. Nothing happens for a panel that is
     * not in this group, or when either the group or the panel refuses.
     */
    public function closePanel(panel:PanelId, cx:Context<TabGroup>):Void {
        if (!constraints.isClosable()) return;
        // A dock's last group has nowhere to go and must stay.
        if (!draggable(cx.app)) return;

        var closable = false;
        for (candidate in panelsValue) {
            if (candidate.panelId(cx.app) == panel && candidate.closable(cx.app)) {
                closable = true;
                break;
            }
        }
        if (!closable) return;

        cx.emit(TabGroupEvent.ClosePanel(panel));
        cx.notify();
    }

    public function toggleZoom(window:Window, cx:Context<TabGroup>):Void {
        setZoomed(!zoomed, window, cx);
    }

    /**
     * A snapshot of everything a skin needs to draw this group.
     */
    public function context(cx:App):TabGroupContext {
        final group = self;
        final context = new TabGroupContext(
            nodeValue,
            panelsValue.copy(),
            activePanel(cx),
            activeIxValue,
            zoomed,
            constraints,
            draggable(cx),
            droppable(),
            isClosable(cx),
            // A stale indicator would otherwise outlive a drag that was
            // cancelled while hovering this group.
            cx.hasActiveDrag() ? dropIndicator : null,
            (ix, window, cx) -> group.tryUpdate(cx, (group, cx) -> group.selectTab(ix, window, cx)),
            (panel, _, cx) -> group.tryUpdate(cx, (group, cx) -> group.closePanel(panel, cx)),
            (window, cx) -> group.tryUpdate(cx, (group, cx) -> group.toggleZoom(window, cx)),
            (drag, ix, activate, _, cx) -> group.tryUpdate(cx, (group, cx) -> group.onDrop(drag, ix, activate, cx)),
            (item, placement, _, cx) -> group.tryUpdate(cx, (group, cx) -> group.emitDragDrop(item, placement, cx))
        );
        context.areaKey = areaKey;
        context.dragsLeaveWindow = dragsLeaveWindow != null && dragsLeaveWindow();
        return context;
    }

/// What the container pushes into a group, and reads back out of it.

    /**
     * Mirror one `Tabs` node's membership and displayed index into this
     * group. `onAddedTo` fires for arrivals; departures are silent here
     * because only the container can tell a move from a removal.
     */
    @:allow(glaze.kit.base.dock, tests)
    function syncFromTree(panels:Array<PanelView>, activeIx:Int, window:Window, cx:Context<TabGroup>):Void {
        final group = cx.weakEntity();
        final existing = [for (panel in panelsValue) panel.panelId(cx.app)];
        for (panel in panels) {
            if (!existing.contains(panel.panelId(cx.app))) {
                panel.onAddedTo(group, window, cx.app);
            }
        }

        panelsValue = panels;
        final last = panelsValue.length > 0 ? panelsValue.length - 1 : 0;
        activeIxValue = activeIx < last ? activeIx : last;
        scheduleActiveSync(window, cx);
        cx.notify();
    }

    /**
     * Replace everything the container knows about this group's place in the
     * dock, in one call.
     */
    @:allow(glaze.kit.base.dock, tests)
    function setConstraints(constraints:TabGroupConstraints, window:Window, cx:Context<TabGroup>):Void {
        if (this.constraints.equals(constraints)) return;

        // Collapsing takes the displayed panel off screen, which the
        // active-state contract counts as no panel being displayed.
        final collapseChanged = this.constraints.isCollapsed() != constraints.isCollapsed();
        this.constraints = constraints;
        if (collapseChanged) {
            scheduleActiveSync(window, cx);
        }
        cx.notify();
    }

    /**
     * Zoom this group in or out, in full: the flag flips, the displayed
     * panel is told, and the container is asked to install or clear the
     * zoomed view.
     *
     * Zooming in is refused, leaving the flag alone, when there is no
     * displayed panel or that panel is not zoomable. Zooming out is never
     * refused: a group that became unzoomable while zoomed still has to be
     * able to give the dock back.
     */
    @:allow(glaze.kit.base.dock, tests)
    function setZoomed(zoomed:Bool, window:Window, cx:Context<TabGroup>):Void {
        if (this.zoomed == zoomed) return;
        final panel = activePanel(cx.app);
        if (zoomed && !(panel != null && panel.zoomable(cx.app))) return;

        this.zoomed = zoomed;
        cx.emit(zoomed ? TabGroupEvent.ZoomIn : TabGroupEvent.ZoomOut);

        // Delivered outside this update so a `setZoomed` handler may call
        // back into the group. The old `TabPanel` sent this to itself, where
        // `Panel::set_zoomed` defaulted to a no-op, so no panel ever heard it.
        if (panel != null) {
            cx.spawn((_, acx) -> {
                if (!window.isDestroyed()) {
                    acx.update(cx -> panel.setZoomed(zoomed, window, cx));
                }
                return null;
            });
        }
        cx.notify();
    }

    /**
     * What this group last told `panel` about being active, for handing to
     * `seedActive` on the group it is moving to.
     */
    @:allow(glaze.kit.base.dock, tests)
    function lastNotifiedActive(panel:PanelId):Null<Bool> {
        return active.lastNotified(panel);
    }

    /**
     * Record what an arriving panel already believes, so a move between
     * groups does not read as a fresh activation.
     */
    @:allow(glaze.kit.base.dock, tests)
    function seedActive(panel:PanelId, active:Bool):Void {
        this.active.seed(panel, active);
    }

/// Internals

    /**
     * Every visible panel, in tab order.
     */
    function visiblePanels(cx:App):Array<PanelView> {
        return [for (panel in panelsValue) if (panel.visible(cx)) panel];
    }

    /**
     * A locked group cannot be rearranged. Zooming locks it too: a zoomed
     * group is the only thing on screen, so there is nowhere to drop.
     */
    function isLocked():Bool {
        return constraints.isLocked() || zoomed;
    }

    /**
     * True when this group holds the last visible panel that anything could
     * be rearranged around. Only visible panels count, so a hidden panel does
     * not keep the last visible one draggable and leave the dock empty.
     */
    function isLastPanel(cx:App):Bool {
        return constraints.isAlone() && visiblePanels(cx).length <= 1;
    }

    function draggable(cx:App):Bool {
        return !isLocked() && !isLastPanel(cx);
    }

    function droppable():Bool {
        return !isLocked();
    }

    function focusActivePanel(window:Window, cx:Context<TabGroup>):Void {
        final panel = activePanel(cx.app);
        if (panel != null) {
            panel.focusHandle(cx.app).focus(window, cx.app);
        }
    }

    /**
     * Queue one reconcile per frame that notifies panels of their frame-end
     * net active state. A spawned task, not `defer`, so it runs after every
     * same-frame mutation including a deferred collapse.
     */
    function scheduleActiveSync(window:Window, cx:Context<TabGroup>):Void {
        if (!active.scheduleSync()) return;

        cx.spawn((group, acx) -> {
            if (window.isDestroyed()) return null;
            acx.update(cx -> {
                var changes:Null<Array<{panel:PanelView, active:Bool}>> = null;
                if (!group.tryUpdate(cx, (group, cx) -> changes = group.reconcileActive(cx.app))) return;
                // Dispatched outside the group's update so a `setActive`
                // handler may call back into it.
                for (change in changes) {
                    change.panel.setActive(change.active, window, cx);
                }
            });
            return null;
        });
    }

    /**
     * The deliveries this frame owes, deactivations first. The displayed slot
     * is `activeIx` even when the panel there is invisible: rendering falls
     * back to another panel, but the active-state contract does not.
     */
    function reconcileActive(cx:App):Array<{panel:PanelView, active:Bool}> {
        active.syncFinished();

        final ids = [for (panel in panelsValue) panel.panelId(cx)];
        final displayed:Null<PanelId> = constraints.isCollapsed() ? null : (activeIxValue < ids.length ? ids[activeIxValue] : null);

        final result:Array<{panel:PanelView, active:Bool}> = [];
        for (change in active.reconcile(ids, displayed)) {
            final ix = ids.indexOf(change.panel);
            if (ix >= 0) result.push({panel: panelsValue[ix], active: change.active});
        }
        return result;
    }

    /**
     * Where a dragged panel would land, tracked while it moves over the
     * group's content.
     */
    @:allow(glaze.kit.base.dock, tests)
    function onPanelDragMove(drag:DragMoveEvent<DragPanel>, window:Window, cx:Context<TabGroup>):Void {
        final bounds = drag.bounds;
        final dragged = drag.drag(cx.app);
        final mine = cx.entityId();
        if (!bounds.contains(drag.event.position)) {
            // Addition: the pointer left the group that kept the panel out, and the preview is
            // no longer dimmed (KIT-079), wherever the pointer went
            if (dragged.isRefused() && dragged.refusedBy() == mine) {
                dragged.setRefused(false);
                window.refresh();
            }
            clearDropIndicator(cx);
            return;
        }

        // A panel the container keeps out of this region shows no place to land (KIT-050),
        // nor does the panel of an area this one takes nothing from (KIT-066)
        if (!takes(dragged, cx.app)) {
            // Addition: the preview of the drag tells that this place does not take the panel
            if (!dragged.isRefused() || dragged.refusedBy() != mine) {
                dragged.setRefused(true, mine);
                window.refresh();
            }
            clearDropIndicator(cx);
            return;
        }
        if (dragged.isRefused()) {
            dragged.setRefused(false);
            window.refresh();
        }
        final placement = dropPlacementAt(bounds, drag.event.position, cx.app);
        // The placeholder flies in from wherever the preview currently is.
        final position = drag.event.position;
        final offset = dragged.dragOffset();
        final source = new DropPlaceholderBounds(
            new Point(SpringMath.f32(SpringMath.f32(position.x - offset.x) - bounds.origin.x),
                SpringMath.f32(SpringMath.f32(position.y - offset.y) - bounds.origin.y)),
            dragged.previewSize());

        syncDropPlaceholder(bounds, placement, dragged.dragSessionId(), source, cx);
    }

    /**
     * Same as `onPanelDragMove`, for a host-owned drag item.
     *
     * A drag item has no dragged tab to fly the placeholder in from, so it
     * starts at its resting position and only animates between placements.
     */
    @:allow(glaze.kit.base.dock, tests)
    function onItemDragMove(drag:DragMoveEvent<AnyDrag>, window:Window, cx:Context<TabGroup>):Void {
        final bounds = drag.bounds;
        if (!bounds.contains(drag.event.position)) {
            clearDropIndicator(cx);
            return;
        }

        final placement = dropPlacementAt(bounds, drag.event.position, cx.app);
        final source = DropPlaceholderBounds.forPlacement(bounds, placement);

        syncDropPlaceholder(bounds, placement, Drag.ITEM_DRAG_SESSION_ID, source, cx);
    }

    @:allow(glaze.kit.base.dock, tests)
    function syncDropPlaceholder(bounds:Bounds, placement:Null<Placement>, dragSessionId:Int, source:DropPlaceholderBounds,
            cx:Context<TabGroup>):Void {
        final to = DropPlaceholderBounds.forPlacement(bounds, placement);
        final indicator = dropIndicator;

        final restart = indicator == null || indicator.dragSessionId() != dragSessionId || indicator.placement() != placement;

        var from:DropPlaceholderBounds;
        var epoch:Int;
        if (!restart && indicator != null) {
            from = indicator.from();
            epoch = indicator.epoch();
        }
        else if (indicator != null) {
            from = indicator.dragSessionId() == dragSessionId ? indicator.to() : source;
            epoch = indicator.epoch() + 1;
        }
        else {
            from = source;
            epoch = 0;
        }

        dropIndicator = new DropIndicator(bounds, placement, from, to, dragSessionId, epoch);
        cx.notify();
    }

    @:allow(glaze.kit.base.dock)
    function clearDropIndicator(cx:Context<TabGroup>):Void {
        if (dropIndicator != null) {
            dropIndicator = null;
            cx.notify();
        }
    }

    /**
     * Report a host-owned drag landing on this group. `placement` is `null`
     * to merge into the tab group instead of splitting.
     */
    @:allow(glaze.kit.base.dock, tests)
    function emitDragDrop(item:AnyDrag, placement:Null<Placement>, cx:Context<TabGroup>):Void {
        dropIndicator = null;
        cx.emit(TabGroupEvent.DragDrop(item.clone(), new DropTarget(nodeValue, placement)));
        cx.notify();
    }

    /**
     * Resolve where a dropped panel lands and report it as one move.
     *
     * `ix` names a tab slot, which the tab bar supplies and the content area
     * does not; a slot always merges, so it overrides any split the hovering
     * drag had resolved. `activate` decides whether the arriving panel
     * becomes the displayed tab.
     */
    @:allow(glaze.kit.base.dock, tests)
    function onDrop(drag:DragPanel, ix:Null<Int>, activate:Bool, cx:Context<TabGroup>):Void {
        // The panel of an area this one takes nothing from: as if the group were not there (KIT-066)
        if (isForeign(drag) && (takesForeign == null || !takesForeign(drag.panel(), cx.app))) {
            clearDropIndicator(cx);
            return;
        }
        // The drag ended on a group, whatever the group does with it (KIT-064)
        drag.markDropped();
        final indicator = dropIndicator;
        dropIndicator = null;
        if (!acceptsPanel(drag.panel(), cx.app)) {
            cx.notify();
            return;
        }
        final placement:Null<Placement> = ix != null ? null : (indicator != null ? indicator.placement() : null);

        // Dropping a panel back onto its own group is a move only when it
        // splits out of a group holding more than itself, or when it lands on
        // a specific tab slot.
        // (a group of another area may have the same node id, KIT-066)
        if (drag.source() == nodeValue && !isForeign(drag) && ix == null && (placement == null || panelsValue.length == 1)) {
            cx.notify();
            return;
        }

        final target = placement != null
            ? InsertTarget.Split(nodeValue, placement, null)
            : InsertTarget.Tabs(nodeValue, ix, activate);

        cx.emit(TabGroupEvent.Drop(drag.panel(), drag.source(), target));
        cx.notify();
    }

    /**
     * Rust `Focusable::focus_handle`: the displayed panel's handle, or the
     * group's own when it displays nothing.
     */
    public function focusHandle(cx:App):FocusHandle {
        final panel = activePanel(cx);
        return panel != null ? panel.focusHandle(cx) : ownFocusHandle;
    }

    /** Where the group was drawn last, in its window, or null before it was (KIT-064). */
    var frameBounds:Null<Bounds> = null;

    /** Where the part of the group under its tab bar was drawn last (KIT-064). */
    var contentBounds:Null<Bounds> = null;

    /**
     * The edge of `bounds` a panel dropped at `position` splits the group
     * on, or null for its centre. A group without a panel (an emptied dock
     * shown again during a drag, KIT-085) has nothing to split beside: all
     * of it takes the panel (port addition, KIT-100).
     */
    function dropPlacementAt(bounds:Bounds, position:Point, cx:Null<App>):Null<Placement> {
        final empty = cx != null ? visiblePanels(cx).length == 0 : panelsValue.length == 0;
        return empty ? null : Drag.splitPlacementAt(bounds, position);
    }

    /**
     * Where a panel released at `position` would land in this group, or
     * null when the position is outside it or the group takes no panel
     * (port addition, KIT-064). What a drag over the group resolves, from a
     * position alone: the edges of the content split the group, its middle
     * and its tab bar add a tab. `position` is in the coordinates of the
     * window the group is drawn in.
     */
    public function insertTargetAt(position:Point, ?cx:App):Null<InsertTarget> {
        if (!droppable() || constraints.isCollapsed()) return null;
        final content = contentBounds;
        if (content != null && content.contains(position)) {
            final placement = dropPlacementAt(content, position, cx);
            return placement != null ? InsertTarget.Split(nodeValue, placement, null) : InsertTarget.Tabs(nodeValue, null, true);
        }
        final frame = frameBounds;
        return frame != null && frame.contains(position) ? InsertTarget.Tabs(nodeValue, null, true) : null;
    }

    /** A drop was taken by the layer over the panel since the group was last drawn (KIT-056). */
    var dropTaken:Bool = false;

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        dropTaken = false;
        final context = this.context(cx.app);
        final renderer = this.renderer;
        final focusHandle = this.focusHandle(cx.app);
        final droppable = context.isDroppable();
        final indicator = context.dropIndicator();
        final groupCx:Context<TabGroup> = cast cx;

        // Structure, applied around whatever the renderer returns.
        //
        // A column, and not a block: in block layout a child's `flexGrow` is
        // ignored, and the content region below the tab bar resolves to zero
        // height. The hooks run in the original's order: frame, tab bar,
        // content frame, then the panel (or the empty state) and the drop
        // indicator.
        final frame = renderer.frame(context, window, cx.app)
            .testSupport()
            .flex()
            .flexCol()
            .sizeFull()
            .overflowHidden()
            .trackFocus(focusHandle)
            .tabGroup()
            // Where the group is, for a drop resolved from a position (KIT-064)
            .onPrepaint((bounds, _, _) -> frameBounds = bounds);
        frame.child(renderer.renderTabBar(context, window, cx.app));

        final content = renderer.contentFrame(context, window, cx.app)
            .testSupport()
            .flex()
            .flexCol()
            // The region below the tab bar takes the rest of the group, except
            // in a collapsed one, which is a strip of tabs with no content and
            // must claim no space at all.
            .when(!context.isCollapsed(), el -> el.flex1())
            // A flex item's `min-height` is `auto`; flooring it at zero lets
            // the region win over the height its content wants.
            .minH(px(0.))
            .overflowHidden()
            .onPrepaint((bounds, _, _) -> contentBounds = bounds)
            // Both drag kinds hang off `droppable` alone.
            .when(droppable, el -> el
                .onDragMove(DragPanel, groupCx.listener((group:TabGroup, drag:DragMoveEvent<DragPanel>, window, cx) -> group.onPanelDragMove(drag, window, cx)))
                .onDrop(DragPanel, groupCx.listener((group:TabGroup, drag:DragPanel, _, cx) -> {
                    // Already taken by the layer over the panel (KIT-056)
                    if (group.dropTaken) return;
                    group.onDrop(drag, null, true, cx);
                }))
                .onDragMove(AnyDrag, groupCx.listener((group:TabGroup, drag:DragMoveEvent<AnyDrag>, window, cx) -> group.onItemDragMove(drag, window, cx)))
                .onDrop(AnyDrag, groupCx.listener((group:TabGroup, item:AnyDrag, _, cx) -> {
                    if (group.dropTaken) return;
                    final placement = group.dropIndicator != null ? group.dropIndicator.placement() : null;
                    group.emitDragDrop(item, placement, cx);
                })));

        final activePanel = context.activePanel();
        if (activePanel != null) {
            content.child(renderer.renderActivePanel(activePanel.view(), context, window, cx.app));
        }
        else {
            final empty = renderer.renderEmpty(context, window, cx.app);
            if (empty != null) content.child(empty);
        }
        if (indicator != null) {
            final drawn = renderer.renderDropIndicator(indicator, window, cx.app);
            if (drawn != null) content.child(drawn);
            // While a drag is over the group, a layer over the panel takes the drop (port addition,
            // KIT-056): a panel whose content takes the pointer itself, a native view for one, would
            // otherwise keep the release from the listeners above, which sit behind it.
            if (droppable) {
                final group = self;
                content.child(div()
                    .testSupport()
                    .absolute()
                    .top0()
                    .left0()
                    .sizeFull()
                    .onDrop(DragPanel, (drag:DragPanel, _, cx) -> {
                        cx.stopPropagation();
                        group.tryUpdate(cx, (group, gcx) -> {
                            group.dropTaken = true;
                            group.onDrop(drag, null, true, gcx);
                        });
                    })
                    .onDrop(AnyDrag, (item:AnyDrag, _, cx) -> {
                        cx.stopPropagation();
                        group.tryUpdate(cx, (group, gcx) -> {
                            group.dropTaken = true;
                            final placement = group.dropIndicator != null ? group.dropIndicator.placement() : null;
                            group.emitDragDrop(item, placement, gcx);
                        });
                    }));
            }
        }

        return frame.child(content);
    }

}

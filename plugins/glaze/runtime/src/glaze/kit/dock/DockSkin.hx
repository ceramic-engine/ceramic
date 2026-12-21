// Ported from gpui-kit 0.8.1: crates/component/src/dock/mod.rs, crates/component/src/dock/dock.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.dock;

import glaze.AnyElement;
import glaze.AnyView;
import glaze.App;
import glaze.Axis;
import glaze.Bounds;
import glaze.Context;
import glaze.Div;
import glaze.ElementId;
import glaze.Element;
import glaze.Entity;
import glaze.GlobalElementId;
import glaze.IntoElement;
import glaze.LayoutId;
import glaze.Model;
import glaze.MouseMoveEvent;
import glaze.Render;
import glaze.Style;
import glaze.Window;
import glaze.kit.base.dock.DockArea;
import glaze.kit.base.dock.DockAreaRendererBase;
import glaze.kit.base.dock.DockContext;
import glaze.kit.base.dock.DockEvent;
import glaze.kit.base.dock.DockPlacement;
import glaze.kit.base.dock.NodeId;
import glaze.kit.base.dock.PanelRegistry;
import glaze.kit.base.dock.PanelState;
import glaze.kit.base.dock.TabGroupRenderer;
import glaze.kit.base.resizable.ResizeHandle.HandleEdge;
import glaze.kit.base.resizable.ResizeHandle.ResizeHandleContext;
import glaze.kit.resizable.Resizable;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;

/**
 * The gpui-component appearance for a `DockArea`, and the handle its
 * settings are changed through.
 *
 * The layout tree, the persisted schema, the drag geometry, the
 * active-panel state machine and the container entities all live in
 * `glaze.kit.base.dock`. This is the skin over them: the outer frame, the split
 * frames, one dock's chrome (its resize handle) and, through `TabGroupSkin`,
 * every tab group's tab bar, toolbar, menu and drop placeholder.
 *
 * Install it at construction, where the area's own weak handle is available:
 *
 * ```haxe
 * final skin = new DockSkin(cx);
 * new DockArea('main', null, window, cx).withRenderer(skin);
 * ```
 *
 * or build both at once with `DockSkin.dockArea`. Keep the skin to change a
 * setting later. A `DockArea` built without it still docks, drags and
 * persists; it simply draws no chrome at all.
 */
class DockSkin extends DockAreaRendererBase {

    final shared:SkinShared;

    /**
     * Rust `DockSkin::new(cx)`, inside the area's constructor.
     */
    public function new(cx:Context<DockArea>) {
        super();
        this.shared = new SkinShared(cx.weakEntity());
    }

    /**
     * Build a `DockArea` wearing this appearance, together with the handle
     * its settings are changed through.
     *
     * The skin needs the area's own weak handle, so it can only be built
     * while the area is being constructed; this is that dance done once.
     */
    public static function dockArea(id:String, version:Null<Int>, window:Window, cx:App):{area:Entity<DockArea>, skin:DockSkin} {
        var skin:Null<DockSkin> = null;
        final area = cx.newEntity((acx:Context<DockArea>) -> {
            final created = new DockSkin(acx);
            skin = created;
            new DockArea(id, version, window, acx).withRenderer(created);
        });
        // The closure above runs before `newEntity` returns.
        return {area: area, skin: skin};
    }

/// Port additions: the areas of the other windows of a family (KIT-063)

    /**
     * Build a `DockArea` that draws as the one of this skin does, now and
     * after each setting changed on this skin: close buttons, the menu of
     * the tabs, the middle button, the accent and the rest (port addition,
     * KIT-063). For the area of another window of the same application.
     * What belongs to one area stays its own: which group has the focus.
     */
    public function linkedArea(id:String, version:Null<Int>, window:Window, cx:App):{area:Entity<DockArea>, skin:DockSkin} {
        final created = dockArea(id, version, window, cx);
        created.skin.shared.takeSettings(shared);
        shared.followers.push(created.skin.shared);
        return created;
    }

    /**
     * Give the area of this skin a family of windows its panels can go to
     * (port addition, KIT-063, see `glaze.kit.base.dock.DockWindows`):
     * `area` is the area this skin draws, `window` the window it is in.
     * The areas of the windows draw as this one (`linkedArea`), a window is
     * titled after its active panel (`Panel.tabName`, else its name), and
     * the groups answer the actions `MoveToNewWindow` and
     * `MoveToMainWindow` (KIT-065). `options` gives the rest: the options
     * of the OS windows and what is drawn around their area.
     */
    public function dockWindows(area:Entity<DockArea>, window:Window, ?options:glaze.kit.base.dock.DockWindowsOptions, cx:App):Entity<glaze.kit.base.dock.DockWindows> {
        final options:glaze.kit.base.dock.DockWindowsOptions = options != null ? options : {};
        if (options.buildArea == null) {
            options.buildArea = (id, version, window, cx) -> linkedArea(id, version, window, cx).area;
        }
        if (options.title == null) {
            options.title = (panel, cx) -> {
                final handle = PanelHandle.of(panel);
                final name = handle != null ? handle.tabName(cx) : null;
                return name != null ? name : (panel != null ? panel.panelName(cx) : '');
            };
        }
        final windows = glaze.kit.base.dock.DockWindows.create(area, window, options, cx);
        shared.windows = windows.downgrade();
        shared.notify(cx);
        return windows;
    }

    /** The family of windows of the area of this skin, or null when it has none (KIT-063). */
    public function windows():Null<Entity<glaze.kit.base.dock.DockWindows>> {
        return shared.windows != null ? shared.windows.upgrade() : null;
    }

    /**
     * Rust `dock::init`, run by `glaze.kit.Kit.init`.
     *
     * `PanelRegistry.init` is base's own, but the global it installs is not:
     * `DockArea`'s constructor and `PanelRegistry.registerPanel` both create
     * it on demand, and this keeps the guarantee that it exists as soon as
     * the component layer is initialized.
     */
    public static function init(cx:App):Void {
        if (cx.tryGlobal(PanelRegistry) == null) {
            cx.setGlobal(new PanelRegistry());
        }
    }

    @:allow(glaze.kit.dock)
    function sharedState():SkinShared {
        return shared;
    }

    /**
     * Whether a single-panel tab group draws a plain title or a full tab bar.
     */
    public function panelStyle():PanelStyle {
        return shared.panelStyle();
    }

    public function setPanelStyle(style:PanelStyle, cx:App):Void {
        shared.panelStyleValue = style;
        shared.notify(cx);
    }

    /**
     * Whether tab bars offer the affordance that collapses a neighbouring
     * dock.
     */
    public function isToggleButtonVisible():Bool {
        return shared.isToggleButtonVisible();
    }

    public function setToggleButtonVisible(visible:Bool, cx:App):Void {
        shared.toggleButtonVisible = visible;
        shared.notify(cx);
    }

    /**
     * Show close buttons on closable tabs. Hidden by default; a panel's own
     * close constraints still decide whether its button appears.
     */
    public function setCloseButtonVisible(visible:Bool, cx:App):Void {
        shared.closeButtonVisible = visible;
        shared.notify(cx);
    }

    /**
     * Rounds the two top corners of the tabs of every group, by `radius`
     * pixels. 0, the default, keeps them square. Port addition (KIT-068).
     */
    public function setTabTopRadius(radius:Float, cx:App):Void {
        if (radius < 0.) radius = 0.;
        if (shared.tabTopRadius == radius) return;
        shared.tabTopRadius = radius;
        shared.notify(cx);
    }

    /** The radius of the top corners of the tabs (see `setTabTopRadius`). */
    public function tabTopRadius():Float {
        return shared.tabTopRadius;
    }

    /**
     * Marks the active tab of every group with a line of `color` at its top,
     * for an application that shows an accent of its own (the color of a
     * mode). `null`, the default, draws no line. Port addition.
     */
    public function setActiveTabAccent(color:Null<glaze.Hsla>, cx:App, width:Float = 2.):Void {
        final current = shared.activeTabAccent;
        final same = current == color || (current != null && color != null && current.equals(color));
        if (same && shared.activeTabAccentWidth == width) return;
        shared.activeTabAccent = color;
        shared.activeTabAccentWidth = width;
        shared.notify(cx);
    }

    /**
     * With close buttons shown, keeps the one of a tab that is not the
     * active one hidden until the pointer is over the tab (addition,
     * KIT-047). Its room is kept, so the tabs do not move. Off by default.
     */
    public function setCloseButtonOnHover(onHover:Bool, cx:App):Void {
        if (shared.closeButtonOnHover == onHover) return;
        shared.closeButtonOnHover = onHover;
        shared.notify(cx);
    }

    /**
     * With `setCloseButtonOnHover`, whether a hidden close button keeps its
     * room in its tab (addition, KIT-086). `true`, the default: the tabs
     * never move, and each inactive tab has an empty slot after its name.
     * `false`: an inactive tab is its name between two equal paddings, and
     * it grows by the width of the button while the pointer is over it.
     */
    public function setHiddenCloseButtonKeepsRoom(keeps:Bool, cx:App):Void {
        if (shared.hiddenCloseButtonKeepsRoom == keeps) return;
        shared.hiddenCloseButtonKeepsRoom = keeps;
        shared.notify(cx);
    }

    /**
     * Tells which tabs are busy (addition, KIT-087). `provider` is asked
     * for each tab that is drawn, with the id of its panel. A busy tab
     * draws a small spinner in the slot of its close button, and the
     * button comes back while the pointer is over the tab: the width of
     * the tab does not change when the work starts or ends. A tab that has
     * no close button gets the slot for its spinner. A tab whose hidden
     * button keeps no room (`setHiddenCloseButtonKeepsRoom(false)`) draws
     * no spinner. `null`, the default: no tab is busy.
     *
     * The provider is called while the tabs are rendered: what it reads
     * from observed models renders the tabs again when it changes.
     */
    public function setTabBusy(provider:Null<(panel:glaze.kit.base.dock.PanelId, cx:App) -> Bool>, cx:App):Void {
        shared.tabBusy = provider;
        shared.notify(cx);
    }

    /**
     * The tooltip of a tab, given by the application (port addition,
     * KIT-103): the provider answers the builder of the tooltip of the tab
     * of `panel`, or null for none. A collapsed strip has no tooltip.
     * `null`, the default: tabs have no tooltip, as in the original.
     *
     * The provider is called while the tabs are rendered: what it reads
     * from observed models renders the tabs again when it changes.
     */
    public function setTabTooltip(provider:Null<(panel:glaze.kit.base.dock.PanelId, cx:App) -> Null<(Window, App) -> glaze.AnyView>>, cx:App):Void {
        shared.tabTooltip = provider;
        shared.notify(cx);
    }

    /**
     * How far below and to the right of the pointer the preview of a
     * dragged tab hangs, in pixels (port addition, KIT-104). The original
     * keeps the preview where the tab was grabbed, which covers the line
     * that tells where the tab goes. 12 by default; null keeps the preview
     * where it was grabbed, as in the original.
     */
    public function setDragPreviewShift(shift:Null<Float>, cx:App):Void {
        if (shared.dragPreviewShift == shift) return;
        shared.dragPreviewShift = shift;
        shared.notify(cx);
    }

/// Port additions for documents shown side by side in the centre

    /**
     * Always draws the groups of the centre with tabs, even when they hold
     * one panel (port addition, KIT-054). Elsewhere `PanelStyle.Auto` keeps
     * drawing a lone panel by its title. Off by default.
     */
    public function setCenterTabsAlways(always:Bool, cx:App):Void {
        if (shared.centerTabsAlways == always) return;
        shared.centerTabsAlways = always;
        shared.notify(cx);
    }

    /**
     * The group of the centre that has the focus: the last one whose panel
     * held it, which stays the one when the focus goes to a side dock, or the
     * first group when none did yet. Null for an empty centre (port addition,
     * KIT-053). Observable: an `autorun` that reads it runs again when the
     * focus goes to another group.
     */
    public function focusedCenterGroup():Null<NodeId> {
        return shared.focusedCenterGroup();
    }

    /** The panel displayed by the group of the centre that has the focus, or null (KIT-053). */
    public function focusedCenterPanel(cx:App):Null<glaze.kit.base.dock.PanelView> {
        final node = shared.focusedCenterGroup();
        final area = shared.liveArea();
        return node != null && area != null ? area.activePanelOf(node, cx) : null;
    }

    /** Make the group at `node` the focused one of the centre, without moving the keyboard focus (KIT-053). */
    public function setFocusedCenterGroup(node:NodeId, cx:App):Void {
        if (shared.focusedCenterNode == node.asU64()) return;
        shared.focusedCenterNode = node.asU64();
        shared.notify(cx);
    }

    /**
     * Draws the label of the active tab of the groups of the centre that do
     * not have the focus in `color`, when the centre shows several groups
     * (port addition, KIT-053). `null`, the default, draws every active tab
     * alike.
     */
    public function setUnfocusedTabForeground(color:Null<glaze.Hsla>, cx:App):Void {
        final current = shared.unfocusedTabForeground;
        if (current == color || (current != null && color != null && current.equals(color))) return;
        shared.unfocusedTabForeground = color;
        shared.notify(cx);
    }

    /**
     * Starts the lines between side by side groups, and between the side
     * docks and the centre, `inset` pixels under their top: under the strips
     * of tabs, which then read as one band (port addition, KIT-055). The line
     * under the strips is carried across the gap. 0, the default, draws the
     * lines over their whole height.
     */
    public function setDividerTopInset(inset:Float, cx:App):Void {
        if (shared.dividerTopInset == inset) return;
        shared.dividerTopInset = inset;
        shared.notify(cx);
    }

    /**
     * With close buttons shown, hides the one of a tab that is alone in its
     * group, outside the centre (port addition, KIT-058): a lone panel of a
     * dock drawn as a tab (`PanelStyle.TabBar`) then reads as the title it
     * replaces, and is still closed from its menu. On by default: every
     * closable tab shows its button.
     */
    public function setCloseButtonOnLoneTab(shown:Bool, cx:App):Void {
        if (shared.closeButtonOnLoneTab == shown) return;
        shared.closeButtonOnLoneTab = shown;
        shared.notify(cx);
    }

    /**
     * Makes the tab bars of the dock scroll a clicked tab into view only
     * when it is cut, by the least distance that shows it whole (port
     * addition, KIT-075, with the `Nearest` reveal of KIT-033). Off by
     * default, as in gpui-kit: a click on the last tab scrolls the strip to
     * its end, the empty space where a panel can be dropped included, which
     * hides the first tabs of a bar that has just enough room for its tabs.
     */
    public function setTabRevealNearest(nearest:Bool, cx:App):Void {
        if (shared.tabRevealNearest == nearest) return;
        shared.tabRevealNearest = nearest;
        shared.notify(cx);
    }

    /**
     * Shows or hides the line on the left of the controls at the end of a
     * tab bar (port addition, KIT-059). When the tabs do not reach these
     * controls the line stands alone in the empty part of the bar: an
     * application whose bars are mostly empty turns it off. On by default,
     * as gpui-kit draws it.
     */
    public function setToolbarSeparator(shown:Bool, cx:App):Void {
        if (shared.toolbarSeparator == shown) return;
        shared.toolbarSeparator = shown;
        shared.notify(cx);
    }

    /**
     * Shows or hides the line on the right of the buttons at the start of a
     * tab bar, the ones that open and close the docks (port addition,
     * KIT-073). It is the counterpart of `setToolbarSeparator()` at the other
     * end of the bar. On by default, as gpui-kit draws it.
     */
    public function setLeadingSeparator(shown:Bool, cx:App):Void {
        if (shared.leadingSeparator == shown) return;
        shared.leadingSeparator = shown;
        shared.notify(cx);
    }

    /**
     * Gives the tabs a menu on a right click (port addition, KIT-061).
     * `provider` is asked for each tab that is drawn, with the id of its
     * panel: it answers the builder of the menu of that tab, or null for a
     * tab that has none. gpui-kit has no menu on a tab: a panel only adds
     * entries to the menu of its bar. An application whose tabs are
     * documents gives them the menu documents have everywhere (Close, Close
     * Others, Close to the Right). `null`, the default: no menu.
     */
    public function setTabMenu(provider:Null<(panel:glaze.kit.base.dock.PanelId, cx:App) -> Null<glaze.kit.menu.ContextMenu.MenuBuilder>>, cx:App):Void {
        shared.tabMenu = provider;
        shared.notify(cx);
    }

    /**
     * Opens the menu of a tab (`setTabMenu`) under the tab, lined up with
     * its left edge and `gap` pixels below it, instead of at the pointer
     * (port addition, KIT-084): the name of the tab stays in view next to
     * its menu. `null`, the default: at the pointer.
     */
    public function setTabMenuBelow(gap:Null<Float>, cx:App):Void {
        if (shared.tabMenuGap == gap) return;
        shared.tabMenuGap = gap;
        shared.notify(cx);
    }

    /**
     * Draws a single line in the menu of the « ... » button of a group,
     * before Close (port addition, KIT-095): Zoom In joins the entries the
     * panel adds, instead of standing alone between two lines. Off by
     * default, as in gpui-kit: a line before Zoom In and one before Close.
     */
    public function setMenuLineBeforeCloseOnly(only:Bool, cx:App):Void {
        if (shared.menuLineBeforeCloseOnly == only) return;
        shared.menuLineBeforeCloseOnly = only;
        shared.notify(cx);
    }

    /**
     * Makes the tab bars of the dock, and the title bar of a lone panel,
     * bands that tooltips keep clear of (port addition, KIT-096, see
     * `glaze.kit.base.ClearBands`): the tooltip of a button just under a
     * tab bar opens below the button instead of over the tabs. Off by
     * default: tooltips are placed as before.
     */
    public function setTabBarsKeptClear(kept:Bool, cx:App):Void {
        if (shared.tabBarsKeptClear == kept) return;
        shared.tabBarsKeptClear = kept;
        shared.notify(cx);
    }

    /**
     * Lets a click of the middle button on a tab close its panel, when the
     * panel can be closed (port addition, KIT-061): the same as a click on
     * its cross, cross shown or not. Off by default, as in gpui-kit.
     */
    public function setCloseOnMiddleClick(closes:Bool, cx:App):Void {
        if (shared.closeOnMiddleClick == closes) return;
        shared.closeOnMiddleClick = closes;
        shared.notify(cx);
    }

    /**
     * What an empty centre shows, when the area lets its centre be emptied
     * (`DockArea.setCenterEmptiable`, port addition, KIT-051). `null`, the
     * default, shows nothing.
     */
    public function setEmptyCenter(render:Null<(Window, App) -> IntoElement>, cx:App):Void {
        shared.emptyCenter = render;
        shared.notify(cx);
    }

    override public function renderEmptyCenter(window:Window, cx:App):Null<AnyElement> {
        final render = shared.emptyCenter;
        return render != null ? render(window, cx).intoAnyElement() : null;
    }

    /** A vertical line that starts under the strips of tabs (KIT-055). */
    function insetLine(handle:ResizeHandleContext, window:Window, cx:App):AnyElement {
        final line = @:privateAccess Resizable.renderResizeHandle(handle, window, cx);
        final inset = shared.dividerTopInset;
        if (inset <= 0. || handle.axis() != Axis.Horizontal) return line;
        final theme = Theme.global(cx);
        return div()
            .flexNone()
            .flex()
            .flexCol()
            .hFull()
            .w(handle.size())
            // The gap shows the ground of the strips, with their bottom line carried across
            .child(div().flexNone().wFull().h(px(inset)).borderB1().borderColor(theme.border))
            .child(div().flex().flex1().minH(px(0.)).child(line))
            .intoAnyElement();
    }

/// User toggles (Rust `toggle_dock_by_user` / `report_user_toggle`)

    /**
     * Toggle a dock on the user's behalf and report it with
     * `DockToggleEvent`. A dock that refuses to close emits nothing.
     */
    @:allow(glaze.kit.dock, tests)
    static function toggleDockByUser(area:DockArea, placement:DockPlacement, window:Window, cx:Context<DockArea>):Void {
        final wasOpen = area.isDockOpen(placement);
        area.toggleDock(placement, window, cx);
        reportUserToggle(area, placement, wasOpen, cx);
    }

    /**
     * Emit `DockToggleEvent` if a user action moved the dock away from
     * `wasOpen`.
     */
    @:allow(glaze.kit.dock)
    static function reportUserToggle(area:DockArea, placement:DockPlacement, wasOpen:Bool, cx:Context<DockArea>):Void {
        final open = area.isDockOpen(placement);
        if (open != wasOpen) {
            cx.emit(new DockToggleEvent(placement, open));
        }
    }

/// DockAreaRenderer (dock.rs)

    // The row, the fill and the clip are base's, applied around whatever these
    // return, so a skin that has no appearance to add returns a bare frame and
    // still gets a dock area the right shape.

    override public function frame(window:Window, cx:App):Div {
        return div().id('dock-area');
    }

    override public function centerFrame(window:Window, cx:App):Div {
        return div().id('dock-area-center');
    }

    override public function renderSplitHandle(handle:ResizeHandleContext, window:Window, cx:App):Null<AnyElement> {
        return insetLine(handle, window, cx);
    }

    override public function splitFrame(node:NodeId, axis:Axis, window:Window, cx:App):Div {
        // The size is base's; the background is this skin's, and is the only
        // reason this hook is implemented at all.
        return div()
            .id(ElementId.NamedInteger('dock-split-frame', node.asU64()))
            .bg(Theme.global(cx).tokens.tabBar.background);
    }

    override public function renderDock(dock:DockContext, content:AnyElement, window:Window, cx:App):AnyElement {
        // No box here. A dock's extent is structural, so `DockArea.renderDock`
        // applies it around whatever this returns, which also means a renderer
        // that draws no chrome still gets a dock the right shape. This adds the
        // edge you drag and nothing else.
        return div()
            .flex()
            .sizeFull()
            .relative()
            .child(content)
            .child(renderResizeHandle(dock, window, cx))
            .child(new DockResizeTracker(dock, shared))
            .intoAnyElement();
    }

    /**
     * The "unknown panel" message the old `InvalidPanel` drew.
     *
     * It answers `dump` with the state it was handed, so a layout written by
     * a build that knows the panel survives a load and save here.
     */
    override public function buildPlaceholder(state:PanelState, window:Window, cx:App):Null<glaze.kit.base.dock.PanelView> {
        final state = state.clone();
        return PanelHandle.panelHandle(cx.newEntity((pcx:Context<InvalidPanel>) -> new InvalidPanel(state, pcx)));
    }

    public function tabGroupRenderer():TabGroupRenderer {
        return new TabGroupSkin(shared);
    }

    function renderResizeHandle(dock:DockContext, window:Window, cx:App):IntoElement {
        final placement = dock.placement();
        final open = dock.isOpen();
        final shared = this.shared;

        // One id per placement: the docks all render under the same stateful
        // ancestor, so a shared literal would collapse the handles into one
        // global element id and share their element state: a press on the left
        // handle then starts the right handle's drag.
        final id = switch placement {
            case Left: 'resize-handle-left';
            case Right: 'resize-handle-right';
            case Bottom: 'resize-handle-bottom';
            case Center: 'resize-handle-center';
        }

        // Every dock's handle lives inside the dock, because the dock frame
        // clips to the dock's box. The left dock hugs its trailing edge; the
        // right and bottom docks hug their leading one.
        final edge:HandleEdge = switch placement {
            case Left: Trailing;
            case _: Leading;
        }

        final handle = Resizable.resizeHandle(id, placement.axis()).inside(edge);
        // The line of a side dock starts under the strips too (KIT-055)
        if (shared.dividerTopInset > 0. && placement != DockPlacement.Bottom) {
            handle.withAppearance((context, window, cx) -> insetLine(context, window, cx));
        }
        return handle.onDrag(new ResizePanel(), (info:ResizePanel, _, _, cx:App) -> {
            cx.stopPropagation();
            shared.resizingDock = placement;
            shared.resizeStartedOpen = open;
            return (cx.newEntity((_:Context<ResizePanel>) -> info.clone()) : AnyView);
        });
    }

}

/**
 * The payload a dock's resize handle drags. It draws nothing: the handle
 * itself is the affordance.
 */
private class ResizePanel extends Model implements Render {

    public function new() {
        super();
    }

    public function clone():ResizePanel {
        return new ResizePanel();
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return new glaze.Empty();
    }

}

/**
 * Turns the window's mouse stream into dock resizing.
 *
 * A resize is driven by pointer moves that land anywhere in the window, not
 * only on the handle, so it cannot be expressed as a listener on the handle
 * itself. This element paints nothing and exists for its `paint` hook, which
 * is the only place a window-level mouse listener can be registered.
 */
private class DockResizeTracker extends Element {

    final dock:DockContext;

    final shared:SkinShared;

    public function new(dock:DockContext, shared:SkinShared) {
        this.dock = dock;
        this.shared = shared;
    }

    public function requestLayout(id:Null<GlobalElementId>, window:Window, cx:App):LayoutId {
        return window.requestLayout(@:privateAccess glaze.Style.sharedDefaultStyle(), null, cx);
    }

    public function prepaint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {}

    public function paint(id:Null<GlobalElementId>, bounds:Bounds, window:Window, cx:App):Void {
        final placement = dock.placement();
        final dock = this.dock;
        final shared = this.shared;

        window.onMouseEvent(MouseMove, (event, phase, window, cx) -> {
            if (!phase.bubble() || shared.resizingDock != placement) return;
            // Base opens, closes and sizes the dock from the pointer, so a drag
            // that started on a closed dock reopens it too.
            dock.resizeTo((cast event : MouseMoveEvent).position, window, cx);
        });

        window.onMouseEvent(MouseUp, (_, phase, window, cx) -> {
            if (!phase.bubble() || shared.resizingDock != placement) return;
            shared.resizingDock = null;
            dock.endResize(window, cx);
            final wasOpen = shared.resizeStartedOpen;
            // The size lives on the dock, not in the layout tree, so nothing
            // else tells a subscriber to persist it.
            shared.area().tryUpdate(cx, (area, acx) -> {
                acx.emit(DockEvent.LayoutChanged);
                DockSkin.reportUserToggle(area, placement, wasOpen, acx);
            });
        });
    }

}

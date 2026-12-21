// Ported from gpui-kit 0.8.1: crates/component/src/dock/tab_panel.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.dock;

import glaze.Anchor;
import glaze.Bounds;
import glaze.AnyElement;
import glaze.AnyView;
import glaze.App;
import glaze.Context;
import glaze.Div;
import glaze.ElementId;
import glaze.Empty;
import glaze.IntoElement;
import glaze.Point;
import glaze.ScrollHandle;
import glaze.Size;
import glaze.StyleBuilder;
import glaze.Window;
import glaze.kit.base.dock.AnyDrag;
import glaze.kit.base.dock.DockPlacement;
import glaze.kit.base.dock.DragPanel;
import glaze.kit.base.dock.DropIndicator;
import glaze.kit.base.dock.NodeId;
import glaze.kit.base.dock.PaneNode;
import glaze.kit.base.dock.TabGroupContext;
import glaze.kit.base.dock.TabGroupRendererBase;
import glaze.kit.base.motion.Motion;
import glaze.kit.base.motion.TransitionId;
import glaze.kit.I18n;
import glaze.kit.IconName;
import glaze.kit.button.Button;
import glaze.kit.button.Button.ButtonCustomVariant;
import glaze.kit.dock.DockDebugBounds.DebugSelectorTab;
import glaze.kit.tab.Tab;
import glaze.kit.tab.TabBar;
import glaze.kit.theme.Theme;

import glaze.Prelude.*;
import glaze.kit.base.Prelude.*;

using glaze.kit.menu.DropdownMenu;

/**
 * One tab group's appearance.
 *
 * `glaze.kit.base.dock.TabGroup` owns the behavior (membership, the displayed
 * tab, drag hit-testing, the zoom flag) and draws none of it. Everything
 * visible is here: the tab bar, the toolbar, the ellipsis menu, the dock
 * collapse affordances, the drop placeholder, and the styled drag preview.
 *
 * Built per group (`DockAreaRenderer.tabGroupRenderer` is called once per
 * container), so the tab bar's scroll position belongs to the group whose
 * tabs it scrolls.
 */
@:allow(glaze.kit.dock, tests)
class TabGroupSkin extends TabGroupRendererBase {

    /**
     * Names the tab bar's zoom button in the debug-bounds map, so a test can
     * ask a really-drawn frame whether the control was offered.
     */
    static inline final ZOOM_CONTROL_SELECTOR = 'dock-tab-bar-zoom-control';

    /**
     * Debug-bounds selector for a tab's close (X) button, for tests.
     */
    static inline final CLOSE_BUTTON_SELECTOR = 'dock-tab-close-button';

    /**
     * Debug-bounds selector prefix for a tab, suffixed with its panel index.
     */
    static inline final TAB_SELECTOR = 'dock-tab';

    /**
     * Debug-bounds selector prefix for a dock's collapse button, suffixed
     * with its placement.
     */
    static inline final DOCK_TOGGLE_SELECTOR = 'dock-toggle';

    /**
     * The size the styled drag preview occupies, reported to base so a drop
     * placeholder knows where to fly in from.
     */
    static final DRAG_PREVIEW_SIZE:Size = new Size(96., 30.);

    final shared:SkinShared;

    final scrollHandle:ScrollHandle = new ScrollHandle();

    /**
     * The displayed tab the last frame drew, so a change scrolls the new tab
     * into view. The group owns selection, so the skin notices instead of
     * being told. Rust `Rc<Cell<Option<usize>>>`.
     */
    final lastActiveIx:{value:Null<Int>} = {value: null};

    /**
     * The tab the pointer is over, when a hidden close button takes its
     * room only then (KIT-086): the button is laid out for that tab alone.
     */
    final hoveredIx:{value:Null<Int>} = {value: null};

    /** Debug-bounds selector for the spinner of a busy tab (KIT-087), for tests. */
    static inline final BUSY_SELECTOR = 'dock-tab-busy';

    function new(shared:SkinShared) {
        super();
        this.shared = shared;
    }

/// Free functions of tab_panel.rs

    /**
     * Where the zoom affordance goes for the group's displayed panel, or
     * `null` when there is none to offer.
     *
     * Two questions, and both have to be asked. `Panel.zoomControl` says
     * where the control appears; `glaze.kit.base.dock.Panel.zoomable` says
     * whether zooming happens at all, and base refuses a zoom that fails it.
     * A panel answering `zoomable() == false` with `zoomControl() == Toolbar`
     * would otherwise draw a button that does nothing.
     */
    static function zoomControl(group:TabGroupContext, cx:App):Null<PanelControl> {
        final panel = group.activePanel();
        if (panel == null || !panel.zoomable(cx)) return null;
        final handle = PanelHandle.of(panel);
        return handle != null ? handle.zoomControl(cx) : null;
    }

    /**
     * The payload for dragging the tab at `ix` out of its group, or `null`
     * when this group must not be rearranged.
     *
     * The guard is the skin's. `TabGroupContext.dragPanel` answers for any
     * tab in range whether or not the group may be rearranged, so a tab bar
     * that forgets to ask `TabGroupContext.isDraggable` makes a group that
     * has nowhere to go (a dock's last group, a locked dock) draggable anyway.
     */
    static function tabDrag(group:TabGroupContext, ix:Int, cx:App):Null<DragPanel> {
        return group.isDraggable() ? group.dragPanel(ix, cx) : null;
    }

    /**
     * The left-most, top-most tab group in a container, where a left dock's
     * collapse affordance goes.
     */
    static function leftTopGroup(node:PaneNode):Null<NodeId> {
        return switch node.kind() {
            case Tabs(_, _): node.id();
            case Split(_, children, _): children.length > 0 ? leftTopGroup(children[0]) : null;
        }
    }

    /**
     * The right-most, top-most tab group. A vertical split stacks its
     * children, so its first child is the top one; a horizontal split's last
     * child is the right-most.
     */
    static function rightTopGroup(node:PaneNode):Null<NodeId> {
        return switch node.kind() {
            case Tabs(_, _): node.id();
            case Split(axis, children, _):
                if (children.length == 0) null;
                else rightTopGroup(switch axis {
                    case Vertical: children[0];
                    case Horizontal: children[children.length - 1];
                });
        }
    }

    /**
     * The visible panels' indices, in tab order.
     */
    static function visibleIndices(group:TabGroupContext, cx:App):Array<Int> {
        final panels = group.panels();
        return [for (ix in 0...panels.length) if (panels[ix].visible(cx)) ix];
    }

/// Parts

    /**
     * Whether a dock's collapse affordance belongs in this group's tab bar,
     * and which way it points. `null` means this group draws none.
     */
    function dockToggleButton(placement:DockPlacement, group:TabGroupContext, cx:App):Null<IntoElement> {
        if (group.isZoomed() || !shared.isToggleButtonVisible()) return null;

        final areaEntity = shared.area().upgrade();
        if (areaEntity == null) return null;
        final area = areaEntity.read(cx);
        // A dock that does not exist is not collapsible, so this covers the
        // old `left_dock.is_some()` test too.
        if (!area.isDockCollapsible(placement)) return null;
        // A dock that is left out of the frame for having nothing to show has no button either (KIT-085)
        if (area.isDockHidden(placement, cx)) return null;

        final designated:Null<NodeId> = switch placement {
            case Left:
                final tree = area.layout(DockPlacement.Center);
                tree != null ? leftTopGroup(tree.root()) : null;
            case Right:
                final tree = area.layout(DockPlacement.Center);
                tree != null ? rightTopGroup(tree.root()) : null;
            case Bottom:
                final tree = area.layout(DockPlacement.Bottom);
                tree != null ? leftTopGroup(tree.root()) : null;
            case Center: null;
        }
        if (designated == null || designated != group.node()) return null;

        final isOpen = area.isDockOpen(placement);
        final icon:IconName = switch [placement, isOpen] {
            case [Left, true]: IconName.PanelLeft;
            case [Left, false]: IconName.PanelLeftOpen;
            case [Right, true]: IconName.PanelRight;
            case [Right, false]: IconName.PanelRightOpen;
            case [Bottom, true]: IconName.PanelBottom;
            case [Bottom, false]: IconName.PanelBottomOpen;
            case [Center, _]: return null;
        }

        final area = shared.area();
        return DockDebugBounds.wrap(() -> '$DOCK_TOGGLE_SELECTOR-$placement', Button.component('toggle-dock:$placement')
            .icon(icon)
            .xsmall()
            .ghost()
            .tabStop(false)
            .tooltip(isOpen ? I18n.t('Dock.Collapse') : I18n.t('Dock.Expand'))
            .onClick((_, window, cx) -> {
                area.tryUpdate(cx, (area, acx) -> DockSkin.toggleDockByUser(area, placement, window, acx));
            }));
    }

    /**
     * The trailing controls: the panel's own buttons, the zoom affordance,
     * and the ellipsis menu.
     */
    function renderToolbar(group:TabGroupContext, window:Window, cx:App):IntoElement {
        if (group.isCollapsed()) return div();

        final zoomed = group.isZoomed();
        final handle = PanelHandle.of(group.activePanel());
        final control = zoomControl(group, cx);
        final toolbarZoom = control != null && control.toolbarVisible();
        final menuZoom = control != null && control.menuVisible();
        final closable = group.isClosable();
        final buttons = handle != null ? handle.toolbarButtons(window, cx) : null;
        final panel:Null<PanelView> = handle != null ? handle.panel() : null;

        final toolbar = hFlex()
            .gap1()
            .occlude();
        if (buttons != null) {
            toolbar.children([for (button in buttons) (button.xsmall().ghost().tabStop(false) : IntoElement)]);
        }
        final zoom:Null<{id:String, icon:IconName, tooltip:String}> = if (zoomed) {
            {id: 'zoom-out', icon: IconName.Minimize, tooltip: I18n.t('Dock.Zoom Out')};
        } else if (toolbarZoom) {
            {id: 'zoom-in', icon: IconName.Maximize, tooltip: I18n.t('Dock.Zoom In')};
        } else null;
        if (zoom != null) {
            toolbar.child(DockDebugBounds.wrap(() -> ZOOM_CONTROL_SELECTOR, Button.component(zoom.id)
                .icon(zoom.icon)
                .xsmall()
                .ghost()
                .tabStop(false)
                .tooltipWithAction(zoom.tooltip, new ToggleZoom(), null)
                .selected(zoomed)
                .onClick((_, window, cx) -> group.toggleZoom(window, cx))));
        }
        return toolbar.child(Button.component('menu')
            .icon(IconName.Ellipsis)
            .xsmall()
            .ghost()
            .tabStop(false)
            .dropdownMenu((menu, window, mcx) -> {
                var menu = menu;
                if (panel != null) menu = panel.dropdownMenu(menu, window, mcx.app);
                // KIT-095: Zoom In may join the entries of the panel
                if (!shared.menuLineBeforeCloseOnly) menu = menu.separator();
                menu = menu.menuWithDisabled(zoomed ? I18n.t('Dock.Zoom Out') : I18n.t('Dock.Zoom In'), new ToggleZoom(), !menuZoom);
                if (closable) {
                    menu = menu.separator().menu(I18n.t('Dock.Close'), new ClosePanel());
                }
                return menu;
            })
            .anchor(TopRight));
    }

    /**
     * Where the preview of a dragged tab hangs from the pointer: below and
     * to its right, so that the line that tells where the tab goes shows
     * (KIT-104), or null where the tab was grabbed.
     */
    function previewShift():Null<Point> {
        final shift = shared.dragPreviewShift;
        return shift != null ? new Point(shift, shift) : null;
    }

    /**
     * The drag listener of a tab or of the one-panel title: the styled
     * preview, and the offset and size base reads for the placeholder.
     */
    static function dragPreview(panel:glaze.kit.base.dock.PanelView, ?area:glaze.WeakEntity<glaze.kit.base.dock.DockArea>):(DragPanel, Point, Window, App) -> AnyView {
        return (drag, offset, _, cx) -> {
            cx.stopPropagation();
            drag.setDragOffset(offset);
            drag.setPreviewSize(DRAG_PREVIEW_SIZE);
            return (cx.newEntity((_:Context<DragPanelPreview>) -> new DragPanelPreview(panel, drag, area)) : AnyView);
        };
    }

    /**
     * The one-panel title bar: no tabs, just the title and the controls.
     */
    function renderTitle(group:TabGroupContext, ix:Int, window:Window, cx:App):AnyElement {
        final panel = group.panels()[ix];
        final leftButton = dockToggleButton(DockPlacement.Left, group, cx);
        final bottomButton = dockToggleButton(DockPlacement.Bottom, group, cx);
        final rightButton = dockToggleButton(DockPlacement.Right, group, cx);
        final hasLeading = leftButton != null || bottomButton != null;
        final handle = PanelHandle.of(panel);
        final titleStyle = handle != null ? handle.titleStyle(cx) : null;
        final drag = tabDrag(group, ix, cx);

        final bar = hFlex()
            .justifyBetween()
            .h(px(30.))
            .py2()
            .pl3()
            .pr2()
            .when(leftButton != null, el -> el.pl2())
            .when(rightButton != null, el -> el.pr2())
            .whenSome(titleStyle, (el, style) -> el.bg(style.background).textColor(style.foreground));
        if (hasLeading) {
            final leading = hFlex()
                .flexShrink0()
                .mr1()
                .gap1();
            if (leftButton != null) leading.child(leftButton);
            if (bottomButton != null) leading.child(bottomButton);
            bar.child(leading);
        }
        final title = div()
            .id('tab')
            .flex1()
            .minW16()
            .overflowHidden()
            .textEllipsis()
            .whitespaceNowrap()
            .child(DragPanelPreview.panelTitle(panel, window, cx));
        if (drag != null) title.onDrag(drag, dragPreview(panel, shared.area())).dragPreviewAt(previewShift());
        bar.child(title);
        final suffix = handle != null ? handle.titleSuffix(window, cx) : null;
        if (suffix != null) bar.child(suffix);
        final trailing = hFlex()
            .flexShrink0()
            .ml1()
            .gap1()
            .child(renderToolbar(group, window, cx));
        if (rightButton != null) trailing.child(rightButton);
        bar.child(trailing);
        // KIT-039: a panel shown by its title has the line the active tab of a group has
        final accent = shared.activeTabAccent;
        if (accent != null) bar.relative().child(div().absolute().top0().left0().right0().h(px(shared.activeTabAccentWidth)).bg(accent));
        return bar.intoAnyElement();
    }

    /**
     * The full tab bar.
     */
    /**
     * Where a panel dragged over the tabs would land: the slot before the
     * first visible tab whose middle is right of `x`, or the one after the
     * last tab. `0` to the number of visible tabs, or `-1` before the strip
     * was laid out. The tabs are the children of the strip that
     * `scrollHandle` tracks, laid out without the scroll offset.
     */
    function insertionSlotAt(x:Float, visibleCount:Int):Int {
        final scrolled = scrollHandle.offset().x;
        for (slot in 0...visibleCount) {
            final bounds = scrollHandle.boundsForItem(slot);
            if (bounds == null) return -1;
            if (x <= bounds.left() + scrolled + bounds.size.width / 2) return slot;
        }
        return visibleCount;
    }

    /**
     * The x of the line of slot `slot` in the window: the left of its tab, or
     * the right of the last tab.
     */
    function insertionLineX(slot:Int, visibleCount:Int):Null<Float> {
        final scrolled = scrollHandle.offset().x;
        if (slot < visibleCount) {
            final bounds = scrollHandle.boundsForItem(slot);
            return bounds != null ? bounds.left() + scrolled : null;
        }
        final last = scrollHandle.boundsForItem(visibleCount - 1);
        return last != null ? last.right() + scrolled : null;
    }

    /**
     * The index a panel dropped in `slot` is given in the group, once taken
     * out of where it was. A panel of this group dropped right before or
     * right after its own tab stays where it is.
     */
    static function insertionIndex(group:TabGroupContext, visible:Array<Int>, drag:DragPanel, slot:Int, cx:App):Int {
        final panels = group.panels();
        var at = slot < visible.length ? visible[slot] : panels.length;
        if (drag.source() == group.node()) {
            final dragged = drag.panel();
            for (ix in 0...panels.length) {
                if (panels[ix].panelId(cx) == dragged) {
                    if (ix < at) at--;
                    break;
                }
            }
        }
        return at;
    }

    /**
     * Drops a dragged panel on the tabs, in the slot under the pointer. A
     * panel of another group dropped after the last tab is added without
     * being shown, as gpui-kit does with the space after the tabs.
     */
    function dropAtPointer(group:TabGroupContext, visible:Array<Int>, drag:DragPanel, window:Window, cx:App):Void {
        final slot = insertionSlotAt(window.mousePosition().x, visible.length);
        if (slot < 0) return;
        final ownGroup = drag.source() == group.node() && Lambda.exists(group.panels(), panel -> panel.panelId(cx) == drag.panel());
        if (slot == visible.length && !ownGroup) {
            group.dropPanel(drag.clone(), null, false, window, cx);
            return;
        }
        group.dropPanel(drag.clone(), insertionIndex(group, visible, drag, slot, cx), true, window, cx);
    }

    /**
     * The line between two tabs where a dragged panel would land, as in VS Code (KIT-074): it follows the
     * pointer over the strip, from before the first tab to after the last one. Drawn over the tabs
     * (it is in the space after them, the last child of the strip), in the strip's clip.
     */
    function insertionLine(group:TabGroupContext, visible:Array<Int>):IntoElement {
        final count = visible.length;
        return canvas((_, window, _) -> {
            // Where the pointer counts: the strip of tabs, as far as it shows
            return window.insertHitbox(scrollHandle.bounds(), glaze.HitboxBehavior.Normal);
        }, (_, hitbox, window, cx) -> {
            final active:Null<glaze.AnyDrag> = cx.activeDrag;
            if (active == null || !Std.isOfType(active.value, DragPanel) || count == 0) return;
            if (!hitbox.isHovered(window)) return;
            final slot = insertionSlotAt(window.mousePosition().x, count);
            if (slot < 0) return;
            final x = insertionLineX(slot, count);
            final first = scrollHandle.boundsForItem(0);
            if (x == null || first == null) return;
            final width = INSERTION_LINE_WIDTH;
            // Centred on the edge between two tabs, inside the strip at its ends
            final strip = scrollHandle.bounds();
            var left = x - width / 2;
            if (left < strip.left()) left = strip.left();
            if (left + width > strip.right()) left = strip.right() - width;
            // Modified for Glaze (KIT-101): the whole height of the strip, not that of a tab,
            // so that the line still shows beside the preview that hangs on the pointer
            window.paintQuad(fill(new Bounds(new Point(left, strip.top()), new Size(width, strip.size.height)), Theme.global(cx).dragBorder));
        }).absolute().inset0();
    }

    /**
     * The spinner of a busy tab (KIT-087), over the slot of the close
     * button: the button is 20 pixels wide and starts 8 pixels before its
     * slot (see its margins).
     */
    static function busySpinner(theme:Theme):Div {
        return div()
            .absolute().top0().bottom0().left(-px(8.)).w(px(20.))
            .flex().itemsCenter().justifyCenter()
            .child(DockDebugBounds.wrap(() -> BUSY_SELECTOR,
                glaze.kit.spinner.Spinner.component().withSize(glaze.kit.Size.XSmall).color(theme.mutedForeground)));
    }

    /** The width of the line where a dragged tab would land, in pixels */
    static inline final INSERTION_LINE_WIDTH:Float = 2.;

    function renderTabs(group:TabGroupContext, window:Window, cx:App):AnyElement {
        final theme = Theme.global(cx);
        final leftButton = dockToggleButton(DockPlacement.Left, group, cx);
        final bottomButton = dockToggleButton(DockPlacement.Bottom, group, cx);
        final rightButton = dockToggleButton(DockPlacement.Right, group, cx);
        final hasLeading = leftButton != null || bottomButton != null;
        final isBottomDock = bottomButton != null;
        final collapsed = group.isCollapsed();

        final droppable = group.isDroppable();
        final activeIx = group.activeIx();
        final active = group.activePanel();
        final displayed = active != null ? active.panelId(cx) : null;
        final visible = visibleIndices(group, cx);
        var displayedIx:Null<Int> = null;
        if (displayed != null) {
            final panels = group.panels();
            for (ix in 0...panels.length) {
                if (panels[ix].panelId(cx) == displayed) {
                    displayedIx = ix;
                    break;
                }
            }
        }

        // Bring a newly displayed tab into view. The group owns selection, so
        // the skin notices the change rather than being told about it.
        final previous = lastActiveIx.value;
        lastActiveIx.value = activeIx;
        if (previous != activeIx) {
            final visibleIx = visible.indexOf(activeIx);
            if (visibleIx != -1) scrollHandle.scrollToItem(visibleIx);
        }

        // Told apart only when the centre shows several groups (KIT-053)
        var unfocused = false;
        if (shared.unfocusedTabForeground != null && shared.isCenterNode(group.node())) {
            final area = shared.liveArea();
            final focused = shared.focusedCenterGroup();
            unfocused = area != null && focused != null && focused != group.node() && area.groupNodes(DockPlacement.Center).length > 1;
        }

        final placement = shared.placementOfNode(group.node());
        // A tab alone in a group of a dock may go without its close button (KIT-058)
        final loneWithoutClose = !shared.closeButtonOnLoneTab && visible.length == 1 && placement != null && placement != DockPlacement.Center;
        // When the lines between groups start under the strips (KIT-055), the first tab of a group
        // draws its own left border, which the line under it meets. Not in the left dock: its
        // first tab is against the edge of the area.
        final firstKeepsLeft = shared.dividerTopInset > 0. && placement != DockPlacement.Left;

        final bar = TabBar.component('tab-bar').trackScroll(scrollHandle);
        // KIT-075: a clicked tab is scrolled only when it is cut
        if (shared.tabRevealNearest) bar.revealMode(glaze.kit.tab.TabBar.TabRevealMode.Nearest);
        if (hasLeading) {
            final prefix = hFlex()
                .itemsCenter()
                .top0()
                // Right -1 for avoid border overlap with the first tab
                .right(-px(1.))
                .borderB1()
                .hFull()
                .borderColor(theme.border)
                .bg(theme.tokens.tabBar.background)
                .px2();
            // KIT-073: the line between these buttons and the first tab may be left out
            if (shared.leadingSeparator) prefix.borderR1();
            if (leftButton != null) prefix.child(leftButton);
            if (bottomButton != null) prefix.child(bottomButton);
            bar.prefix(prefix);
        }

        final tabs:Array<Tab> = [];
        for (ix in visible) {
            final panel = group.panels()[ix];
            final handle = PanelHandle.of(panel);
            final drag = tabDrag(group, ix, cx);

            final tab:Tab = DockDebugBounds.enabled ? new DebugSelectorTab(() -> '$TAB_SELECTOR-$ix') : Tab.component();
            tab.withIx(ix).tabBarPrefix(hasLeading).firstKeepsLeftBorder(firstKeepsLeft);
            final tabName = handle != null ? handle.tabName(cx) : null;
            tab.child(tabName != null ? (tabName : IntoElement) : DragPanelPreview.panelTitle(panel, window, cx));
            // KIT-061: the menu the application gives the tab, and the middle button that closes it
            final menuOf = shared.tabMenu;
            if (menuOf != null && !collapsed) {
                final builder = menuOf(panel.panelId(cx), cx);
                if (builder != null) tab.contextMenu(builder).contextMenuBelow(shared.tabMenuGap);
            }
            // KIT-103: the tooltip the application gives the tab, anchored to it (KIT-106)
            final tipOf = shared.tabTooltip;
            if (tipOf != null && !collapsed) {
                final tip = tipOf(panel.panelId(cx), cx);
                if (tip != null) tab.anchoredTooltip(tip);
            }
            if (shared.closeOnMiddleClick && !collapsed && group.isPanelClosable(panel.panelId(cx), cx)) {
                final closedId = panel.panelId(cx);
                tab.onMouseDown(glaze.MouseButton.Middle, (_, window, cx) -> {
                    cx.stopPropagation();
                    group.close(closedId, window, cx);
                });
            }
            // Per-tab close (X) button. The gate mirrors `TabGroup.closePanel`,
            // plus `!collapsed`, since a collapsed strip is a way back in, not a
            // place to close. Stops propagation so the click closes by id
            // without also selecting the tab.
            // KIT-087: whether the application tells this tab is busy
            final busyOf = shared.tabBusy;
            final busy = busyOf != null && !collapsed && busyOf(panel.panelId(cx), cx);
            if (!collapsed && shared.closeButtonVisible && !loneWithoutClose && group.isPanelClosable(panel.panelId(cx), cx)) {
                final panelId = panel.panelId(cx);
                final close = Button.component(ElementId.NamedInteger('close-tab', ix))
                    .icon(IconName.Close)
                    .xsmall()
                    // The regular ghost hover matches the inactive tab bar
                    // background in the default theme. Use a stronger theme
                    // surface while keeping a transparent idle background and
                    // no border.
                    .custom(new ButtonCustomVariant(cx)
                        .foreground(theme.secondaryForeground)
                        .hover(theme.tokens.secondaryHover.color)
                        .active(theme.tokens.secondaryActive.color))
                    // The 20px XS button has a 12px icon: 4px inside plus 8px
                    // outside matches the label's 12px leading padding. Offset
                    // the label's own 12px right padding and the tab's 4px gap
                    // so the text-to-icon distance is also 12px.
                    .ml(-px(8.))
                    .mr2()
                    .tabStop(false)
                    .onClick((_, window, cx) -> {
                        cx.stopPropagation();
                        group.close(panelId, window, cx);
                    });
                final shownClose:IntoElement = DockDebugBounds.wrap(() -> CLOSE_BUTTON_SELECTOR, close);
                final hoverGroup = 'dock-tab-hover-$ix';
                final hiddenUntilHover = shared.closeButtonOnHover && ix != displayedIx;
                if (hiddenUntilHover && !shared.hiddenCloseButtonKeepsRoom) {
                    // KIT-086: no room for the button until the pointer is over the tab, which then
                    // grows by it. The tab is rendered again when the pointer enters or leaves it,
                    // as the button changes its layout.
                    final hoveredIx = this.hoveredIx;
                    final view = window.currentView();
                    tab.onHover((hovered, _, cx) -> {
                        if (hovered) hoveredIx.value = ix;
                        else if (hoveredIx.value == ix) hoveredIx.value = null;
                        cx.notify(view);
                    });
                    if (hoveredIx.value == ix) tab.suffix(shownClose);
                } else if (busy) {
                    // KIT-087: the spinner in the slot of the button, which is back under the pointer
                    tab.group(hoverGroup);
                    tab.suffix(div().relative()
                        .child(div().opacity(0.).groupHover(hoverGroup, s -> s.opacity(1.)).child(shownClose))
                        .child(busySpinner(theme).groupHover(hoverGroup, s -> s.opacity(0.))));
                } else if (hiddenUntilHover) {
                    // KIT-047: there, but shown while the pointer is over its tab only
                    tab.group(hoverGroup);
                    tab.suffix(div().opacity(0.).groupHover(hoverGroup, s -> s.opacity(1.)).child(shownClose));
                } else {
                    tab.suffix(shownClose);
                }
            } else if (busy) {
                // KIT-087: a tab without a close button gets the same slot for its spinner
                tab.suffix(div().relative().w(px(20.)).h(px(20.)).ml(-px(8.)).mr2().child(busySpinner(theme).left0()));
            }
            // A collapsed group shows no tab as active: the strip is a way back
            // in, not a selection. The comparison is against the panel on
            // screen, not the stored index: a hidden displayed tab falls back
            // to the first visible one.
            tab.selected(!collapsed && ix == displayedIx);
            // The active tab of a group of the centre that does not have the focus (KIT-053)
            if (unfocused) tab.selectedForeground(shared.unfocusedTabForeground);
            // A panel that tells the ground of what it shows gives it to its tab (KIT-057)
            final ownStyle = handle != null ? handle.titleStyle(cx) : null;
            if (ownStyle != null) tab.selectedBackground(ownStyle.background);
            // The application's accent, as a line along the top of the active tab (KIT-039)
            tab.topAccent(shared.activeTabAccent, shared.activeTabAccentWidth);
            // Rounded top corners, when the application asks for them (KIT-068)
            if (shared.tabTopRadius > 0.) tab.topRadius(shared.tabTopRadius);
            final area = shared.area();
            final lastActiveIx = this.lastActiveIx;
            tab.onClick((_, window, cx) -> {
                // The tab bar reveals a clicked tab itself, so the change must
                // not snap it into view.
                lastActiveIx.value = ix;
                group.selectTab(ix, window, cx);

                // Clicking the strip of a collapsed bottom dock is how it is
                // opened again.
                if (isBottomDock && collapsed) {
                    area.tryUpdate(cx, (area, acx) -> DockSkin.toggleDockByUser(area, DockPlacement.Bottom, window, acx));
                }
            });
            // A collapsed group is a strip of tabs with no content, so there is
            // nothing to rearrange in it.
            if (!collapsed) {
                if (drag != null) tab.onDrag(drag, dragPreview(panel, shared.area())).dragPreviewAt(previewShift());
                if (droppable) {
                    // A dragged panel lands in the slot under the pointer, drawn by the line of
                    // `insertionLine`, not at this tab (KIT-074)
                    tab.onDrop(DragPanel, (drag:DragPanel, window, cx) -> dropAtPointer(group, visible, drag, window, cx))
                        .dragOver(AnyDrag, (style, _, _, cx) -> style
                            .roundedLNone()
                            .borderL2()
                            .borderR0()
                            .borderColor(Theme.global(cx).dragBorder))
                        .onDrop(AnyDrag, (item:AnyDrag, window, cx) -> group.dropItem(item.clone(), null, window, cx));
                }
            }
            tabs.push(tab);
        }
        bar.children(tabs);

        // Empty space so a panel can be moved past the last tab.
        final emptySpace = div()
            .id('tab-bar-empty-space')
            .hFull()
            .flexGrow(1.)
            .minW16();
        if (droppable) {
            emptySpace.onDrop(DragPanel, (drag:DragPanel, window, cx) -> dropAtPointer(group, visible, drag, window, cx))
                .child(insertionLine(group, visible))
                .dragOver(AnyDrag, (style, _, _, cx) -> style.bg(Theme.global(cx).tokens.dropTarget.background))
                .onDrop(AnyDrag, (item:AnyDrag, window, cx) -> group.dropItem(item.clone(), null, window, cx));
        }
        // gpui-kit's rule (next to the suffix only), not KIT-011's
        bar.lastEmptySpaceNextToSuffix(emptySpace);

        if (!collapsed) {
            final suffix = hFlex()
                .itemsCenter()
                .top0()
                .right0()
                .borderB1()
                .hFull()
                .borderColor(theme.border)
                .bg(theme.tokens.tabBar.background)
                .px2()
                .gap1();
            if (shared.toolbarSeparator) suffix.borderL1();
            final activeHandle = PanelHandle.of(group.activePanel());
            final titleSuffix = activeHandle != null ? activeHandle.titleSuffix(window, cx) : null;
            if (titleSuffix != null) suffix.child(titleSuffix);
            suffix.child(renderToolbar(group, window, cx));
            if (rightButton != null) suffix.child(rightButton);
            bar.suffix(suffix);
        }
        return (bar : IntoElement).intoAnyElement();
    }

/// TabGroupRenderer

    override public function frame(group:TabGroupContext, window:Window, cx:App):Div {
        final control = zoomControl(group, cx);

        // The group of the centre whose panel holds the focus becomes the focused one (KIT-053). Read
        // here because a change of focus draws the groups again, and written after the frame.
        final shown = group.activePanel();
        final key = group.node().asU64();
        final focusId = window.focusId();
        // Once for each move of the keyboard focus: a group the application made the focused one
        // (`setFocusedCenterGroup`) stays it while the keyboard focus stays where it was
        if (shown != null && focusId != shared.seenFocusId && shared.isCenterNode(group.node())
            && shown.focusHandle(cx).containsFocused(window, cx)) {
            shared.seenFocusId = focusId;
            if (shared.focusedCenterNode != key) {
                final shared = this.shared;
                window.defer(cx, (_, cx) -> {
                    shared.focusedCenterNode = key;
                    shared.notify(cx);
                });
            }
        }

        // The actions that move the displayed panel between the windows of a family (KIT-065),
        // answered only where they would do something
        final windows = shared.windows;
        final family = shared.liveWindows();
        final shownId = shown != null ? shown.panelId(cx) : null;
        final toNewWindow = family != null && shownId != null && !group.isCollapsed() && group.isDraggable() && family.canMoveToNewWindow(shownId, cx);
        final toMainWindow = family != null && shownId != null && family.canMoveToMainWindow(shownId, cx);

        // The column, the fill and the clip are base's, applied around this.
        // What is left is the background and the actions.
        return div()
            .id('tab-panel')
            .bg(Theme.global(cx).tokens.background.background)
            // A collapsed group is a strip of tabs with no content, and the
            // actions act on content.
            .when(!group.isCollapsed(), el -> el
                .onAction(ToggleZoom, (_, window, cx) -> {
                    // The affordance decides the control, so a panel that
                    // offers none is not zoomed in by the keybinding either.
                    // Zooming out is never refused: a panel that stopped
                    // offering the control while zoomed would otherwise strand
                    // the user with no way back.
                    if (!group.isZoomed() && control == null) return;
                    group.toggleZoom(window, cx);
                })
                .onAction(ClosePanel, (_, window, cx) -> {
                    final panel = group.activePanel();
                    if (panel == null) return;
                    group.close(panel.panelId(cx), window, cx);
                }))
            // Once the action is dispatched: the move opens or closes a window
            .when(toNewWindow, el -> el.onAction(MoveToNewWindow, (_, window, cx) -> {
                window.defer(cx, (_, cx) -> windows.tryUpdate(cx, (windows, wcx) -> windows.moveToNewWindow(shownId, null, wcx)));
            }))
            .when(toMainWindow, el -> el.onAction(MoveToMainWindow, (_, window, cx) -> {
                window.defer(cx, (_, cx) -> windows.tryUpdate(cx, (windows, wcx) -> windows.moveToMainWindow(shownId, wcx)));
            }));
    }

    override public function contentFrame(group:TabGroupContext, window:Window, cx:App):Div {
        final handle = PanelHandle.of(group.activePanel());
        final padded = group.panels().length > 1 && (group.activePanel() == null || handle == null || handle.innerPadding(cx));

        // The fill and the collapsed-group exception are base's; the padding
        // is this skin's, and is the only reason this hook is implemented.
        return div().id('active-panel').when(padded, el -> el.pt2());
    }

    public function renderTabBar(group:TabGroupContext, window:Window, cx:App):AnyElement {
        final bar = renderBar(group, window, cx);
        // KIT-096: the bar is a band tooltips keep clear of
        if (!shared.tabBarsKeptClear || Std.isOfType(bar.element, Empty)) return bar;
        // (a column, as the group the bar was a child of: what fills the height of the bar, the boxes of its
        // buttons and their line under them, still measures it)
        return glaze.kit.base.ClearBands.mark(div().flexShrink0().flex().flexCol().child(bar), 'glaze-dock-tab-bar').intoAnyElement();
    }

    /** The tab bar of a group, the title bar of a lone panel, or nothing. */
    function renderBar(group:TabGroupContext, window:Window, cx:App):AnyElement {
        final visible = visibleIndices(group, cx);

        if (visible.length == 0) return new Empty().intoAnyElement();
        // A lone panel of the centre keeps its tab when the application asked for it (KIT-054)
        final alwaysTabs = shared.centerTabsAlways && shared.isCenterNode(group.node());
        if (visible.length == 1 && shared.panelStyle() == PanelStyle.Auto && !alwaysTabs) {
            // A panel that draws its own chrome declines the title bar.
            final ix = visible[0];
            final handle = PanelHandle.of(group.panels()[ix]);
            if (handle != null && !handle.titleBar(cx)) return new Empty().intoAnyElement();
            return renderTitle(group, ix, window, cx);
        }
        return renderTabs(group, window, cx);
    }

    override public function renderActivePanel(panel:AnyView, group:TabGroupContext, window:Window, cx:App):AnyElement {
        if (group.isCollapsed()) return new Empty().intoAnyElement();

        return div()
            .id('tab-content')
            .overflowYScroll()
            .overflowXHidden()
            .flex1()
            .child(panel.cached(StyleBuilder.build(s -> s.absolute().sizeFull())))
            .intoAnyElement();
    }

    override public function renderDropIndicator(indicator:DropIndicator, window:Window, cx:App):Null<AnyElement> {
        final to = indicator.to();
        final theme = Theme.global(cx);
        // The placeholder chases the drop it would land in: the springs carry
        // it through crossing several drop zones in one drag.
        final id = 'drop-placeholder';
        final placeholderSpring = theme.motionTokens().springMove.withEpsilon(0.5);
        final left = Motion.spring(TransitionId.named(id, 'left'), to.origin().x, placeholderSpring, window, cx);
        final top = Motion.spring(TransitionId.named(id, 'top'), to.origin().y, placeholderSpring, window, cx);
        final width = Motion.spring(TransitionId.named(id, 'width'), to.size().width, placeholderSpring, window, cx);
        final height = Motion.spring(TransitionId.named(id, 'height'), to.size().height, placeholderSpring, window, cx);

        return div()
            .absolute()
            .bg(theme.tokens.dropTarget.background)
            .left(px(left))
            .top(px(top))
            .w(px(width))
            .h(px(height))
            .intoAnyElement();
    }

}

// Ported from gpui-kit 0.8.1: crates/component/src/dock/mod.rs
// Original code Copyright 2024-2026 Longbridge, licensed under Apache-2.0.
// Modified: translated from Rust to Haxe for Ceramic. See NOTICE.md.
package glaze.kit.dock;

import glaze.App;
import glaze.WeakEntity;
import glaze.kit.base.dock.DockArea;
import glaze.kit.base.dock.DockPlacement;

/**
 * What every part of the skin reads, and the dock area it belongs to.
 *
 * The renderer is the only skin-owned object in the picture, so the settings
 * the old `DockArea` carried (the panel style, whether dock collapse
 * affordances are offered at all) live here. It is shared by reference with
 * the per-container renderers, which are built once each and outlive any one
 * frame.
 *
 * The settings are observable (tracker), so the tab groups that read them
 * render again when one changes: the port caches every view by default, and
 * notifying the area alone would leave the groups' cached frames in place.
 */
@:allow(glaze.kit.dock)
class SkinShared extends ceramic.Entity implements tracker.Observable {

    final areaValue:WeakEntity<DockArea>;

    @observe var panelStyleValue:PanelStyle = PanelStyle.defaultValue();

    @observe var toggleButtonVisible:Bool = true;

    @observe var closeButtonVisible:Bool = false;

    /** The color of the line drawn at the top of the active tab, or null for none. */
    @observe var activeTabAccent:Null<glaze.Hsla> = null;

    /** How thick that line is, in pixels. */
    @observe var activeTabAccentWidth:Float = 2.;

    /** The radius of the two top corners of a tab, in pixels. 0 for square tabs. */
    @observe var tabTopRadius:Float = 0.;

    /** The close button of a tab that is not the active one shows while the pointer is over the tab only. */
    @observe var closeButtonOnHover:Bool = false;

    /** A close button hidden until the pointer is over its tab keeps its room in the tab (KIT-086). */
    @observe var hiddenCloseButtonKeepsRoom:Bool = true;

    /** Tells which tabs are busy: such a tab draws a spinner where its close button is (KIT-087). */
    var tabBusy:Null<(panel:glaze.kit.base.dock.PanelId, cx:glaze.App) -> Bool> = null;

    /** KIT-103: the tooltip of a tab, given by the application, or null for none. */
    var tabTooltip:Null<(panel:glaze.kit.base.dock.PanelId, cx:glaze.App) -> Null<(glaze.Window, glaze.App) -> glaze.AnyView>> = null;

    /** KIT-104: how far below and to the right of the pointer the preview of a dragged tab hangs, or null where it was grabbed. */
    @observe var dragPreviewShift:Null<Float> = 12.;

    /** The groups of the centre always draw tabs, even for one panel (KIT-054). */
    @observe var centerTabsAlways:Bool = false;

    /**
     * The group of the centre that last held the focus, by the key of its
     * node, or -1 before any did (KIT-053).
     */
    @observe var focusedCenterNode:Int = -1;

    /** The focused handle the groups of the centre last answered to, so each move of the focus counts once (KIT-053). */
    var seenFocusId:Int = -1;

    /** The color of the active tab's label in a group of the centre that is not the focused one, or null (KIT-053). */
    @observe var unfocusedTabForeground:Null<glaze.Hsla> = null;

    /** How far from their top the lines between side by side groups start, in pixels (KIT-055). */
    @observe var dividerTopInset:Float = 0.;

    /** A tab alone in its group, outside the centre, shows its close button like any other (KIT-058). */
    @observe var closeButtonOnLoneTab:Bool = true;

    /** The controls at the end of a tab bar are set apart from the tabs by a line on their left (KIT-059). */
    @observe var toolbarSeparator:Bool = true;

    /** A clicked tab is scrolled into view only when it is cut, with `TabRevealMode.Nearest` (KIT-075). */
    @observe var tabRevealNearest:Bool = false;

    /** The buttons at the start of a tab bar are set apart from the tabs by a line on their right (KIT-073). */
    @observe var leadingSeparator:Bool = true;

    /** What a right click on the tab of a panel offers: the builder of its menu, or null for no menu (KIT-061). */
    var tabMenu:Null<(panel:glaze.kit.base.dock.PanelId, cx:glaze.App) -> Null<glaze.kit.menu.ContextMenu.MenuBuilder>> = null;

    /** The gap under a tab its menu opens at, or null for a menu at the pointer (KIT-084). */
    var tabMenuGap:Null<Float> = null;

    /** The menu of a group sets apart only Close, Zoom In joining the entries of the panel (KIT-095). */
    @observe var menuLineBeforeCloseOnly:Bool = false;

    /** The tab bars of the dock are bands tooltips keep clear of (KIT-096). */
    @observe var tabBarsKeptClear:Bool = false;

    /** A click of the middle button on the tab of a panel that can be closed closes it (KIT-061). */
    @observe var closeOnMiddleClick:Bool = false;

    /**
     * The shared states that take the settings of this one: those of the
     * areas of the other windows of the family (KIT-063).
     */
    final followers:Array<SkinShared> = [];

    /** The family of windows the area belongs to, or null (KIT-063). */
    var windows:Null<WeakEntity<glaze.kit.base.dock.DockWindows>> = null;

    /**
     * Take the settings of `other`: everything an application sets through
     * `DockSkin`, and nothing of what belongs to one area (which group has
     * the focus, which dock is being resized). A setting added to the skin
     * is added here.
     */
    function takeSettings(other:SkinShared):Void {
        panelStyleValue = other.panelStyleValue;
        toggleButtonVisible = other.toggleButtonVisible;
        closeButtonVisible = other.closeButtonVisible;
        activeTabAccent = other.activeTabAccent;
        activeTabAccentWidth = other.activeTabAccentWidth;
        tabTopRadius = other.tabTopRadius;
        closeButtonOnHover = other.closeButtonOnHover;
        hiddenCloseButtonKeepsRoom = other.hiddenCloseButtonKeepsRoom;
        tabBusy = other.tabBusy;
        tabTooltip = other.tabTooltip;
        dragPreviewShift = other.dragPreviewShift;
        centerTabsAlways = other.centerTabsAlways;
        unfocusedTabForeground = other.unfocusedTabForeground;
        dividerTopInset = other.dividerTopInset;
        closeButtonOnLoneTab = other.closeButtonOnLoneTab;
        toolbarSeparator = other.toolbarSeparator;
        tabRevealNearest = other.tabRevealNearest;
        leadingSeparator = other.leadingSeparator;
        tabMenu = other.tabMenu;
        tabMenuGap = other.tabMenuGap;
        closeOnMiddleClick = other.closeOnMiddleClick;
        menuLineBeforeCloseOnly = other.menuLineBeforeCloseOnly;
        tabBarsKeptClear = other.tabBarsKeptClear;
        emptyCenter = other.emptyCenter;
        windows = other.windows;
    }

    /** The live family of windows, or null. */
    function liveWindows():Null<glaze.kit.base.dock.DockWindows> {
        if (windows == null) return null;
        final upgraded = windows.upgrade();
        if (upgraded == null) return null;
        final live:glaze.kit.base.dock.DockWindows = upgraded;
        return live;
    }

    /** The region the group at `node` is in, or null. */
    function placementOfNode(node:glaze.kit.base.dock.NodeId):Null<DockPlacement> {
        final area = liveArea();
        if (area == null) return null;
        for (placement in [DockPlacement.Center, DockPlacement.Left, DockPlacement.Right, DockPlacement.Bottom]) {
            final tree = area.layout(placement);
            if (tree != null && tree.findNode(node) != null) return placement;
        }
        return null;
    }

    /** What an empty centre shows, or null (KIT-051). */
    var emptyCenter:Null<(glaze.Window, App) -> glaze.IntoElement> = null;

    /** The live area, or null once it is gone. */
    function liveArea():Null<DockArea> {
        final upgraded = areaValue.upgrade();
        if (upgraded == null) return null;
        final live:DockArea = upgraded;
        return live;
    }

    /** Whether the group at `node` is in the centre. */
    function isCenterNode(node:glaze.kit.base.dock.NodeId):Bool {
        final area = liveArea();
        if (area == null) return false;
        final tree = area.layout(DockPlacement.Center);
        return tree != null && tree.findNode(node) != null;
    }

    /**
     * The group of the centre that has the focus: the last one that held it
     * if it is still there, the first group otherwise, null for an empty
     * centre (KIT-053).
     */
    function focusedCenterGroup():Null<glaze.kit.base.dock.NodeId> {
        final area = liveArea();
        if (area == null) return null;
        final nodes = area.groupNodes(DockPlacement.Center);
        if (nodes.length == 0) return null;
        final key = focusedCenterNode;
        for (node in nodes) if (node.asU64() == key) return node;
        return nodes[0];
    }

    /**
     * The dock whose resize handle is being dragged, if any. Only one can be.
     */
    var resizingDock:Null<DockPlacement> = null;

    /**
     * Whether that dock was open when the drag began, so the release can
     * tell whether the drag opened or closed it.
     */
    var resizeStartedOpen:Bool = false;

    function new(area:WeakEntity<DockArea>) {
        super();
        this.areaValue = area;
    }

    public inline function area():WeakEntity<DockArea> {
        return areaValue;
    }

    public inline function panelStyle():PanelStyle {
        return panelStyleValue;
    }

    public inline function isToggleButtonVisible():Bool {
        return toggleButtonVisible;
    }

    /**
     * Redraw the area after a setting changed. The skin is not an entity, so
     * nothing else would notice.
     */
    function notify(cx:App):Void {
        areaValue.tryUpdate(cx, (_, cx) -> cx.notify());
        // The areas of the other windows of the family draw as this one (KIT-063)
        var ix = followers.length - 1;
        while (ix >= 0) {
            final follower = followers[ix];
            if (follower.areaValue.upgrade() == null) followers.splice(ix, 1);
            else {
                follower.takeSettings(this);
                follower.notify(cx);
            }
            ix--;
        }
    }

}

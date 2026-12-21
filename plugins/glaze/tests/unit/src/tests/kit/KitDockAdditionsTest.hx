// New tests for the Haxe port of gpui-kit (no gpui-kit origin): the kit additions without upstream
// equivalent (KIT-nnn in docs/DEVIATIONS.md). See NOTICE.md.
package tests.kit;

import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.Entity;
import glaze.FocusHandle;
import glaze.Hsla;
import glaze.IntoElement;
import glaze.Model;
import glaze.Render;
import glaze.Window;
import glaze.kit.base.dock.DockArea;
import glaze.kit.base.dock.DockLayout;
import glaze.kit.base.dock.DockPlacement;
import glaze.kit.base.dock.InsertTarget;
import glaze.kit.base.dock.NodeId;
import glaze.kit.base.dock.PanelId;
import glaze.kit.theme.Theme;
import glaze.kit.dock.DockDebugBounds;
import glaze.kit.dock.DockSkin;
import glaze.kit.dock.PanelBase;
import glaze.kit.dock.PanelHandle;
import glaze.kit.dock.PanelStyle;
import glaze.kit.dock.TabGroupSkin;
import testing.VisualTestContext;

import glaze.Prelude.*;

/**
 * The dock additions without upstream equivalent: an accent on the active
 * tab (KIT-039), the close button of a tab on hover (KIT-047, KIT-086), the
 * spinner of a busy tab (KIT-087), and what
 * documents shown side by side in the centre need (KIT-050 to KIT-055).
 */
@:access(glaze.kit.dock.TabGroupSkin)
@:access(glaze.kit.base.dock.DockArea)
@:access(glaze.kit.base.dock.TabGroup)
class KitDockAdditionsTest extends KitAdditionsTestCase {

    static final ACCENT = hsla(0.9, 0.8, 0.5, 1.);

    override function setup() {
        super.setup();
        DockDebugBounds.enabled = true;
    }

    override function teardown() {
        DockDebugBounds.enabled = false;
        DockDebugBounds.clear();
        super.teardown();
    }

    /** A dock of one group of three tabs, the first one active; `configure` sets its skin. */
    function dock(configure:(DockSkin, App) -> Void):VisualTestContext {
        final opened = VisualTestContext.addWindowView(app, dispatcher, (window, cx:Context<AdditionsDock>) -> {
            final created = DockSkin.dockArea('additions', null, window, cx.app);
            created.skin.setPanelStyle(PanelStyle.TabBar, cx.app);
            created.skin.setCloseButtonVisible(true, cx.app);
            configure(created.skin, cx.app);
            final layout = DockLayout.tabs();
            for (name in ['alpha', 'beta', 'gamma']) layout.panelView(PanelHandle.panelHandle(AdditionsPanel.create(name, cx.app)), cx.app);
            created.area.update(cx.app, (area, acx) -> area.setCenter(layout, window, acx));
            return new AdditionsDock(created.area);
        }, 900, 600);
        opened.cx.window.viewCachingDisabled = true;
        contexts.push(opened.cx);
        draw(opened.cx);
        draw(opened.cx);
        return opened.cx;
    }

    /** How many of the close buttons draw their cross: an icon that is not fully transparent inside their bounds. */
    function crosses(cx:VisualTestContext):Int {
        final buttons = closeButtons(cx);
        return cx.update((window, _) -> {
            final scale = window.scaleFactor();
            var count = 0;
            for (button in buttons) {
                for (sprite in window.renderedScene().monochromeSprites) {
                    final x = (sprite.boundsX + sprite.boundsWidth * 0.5) / scale;
                    final y = (sprite.boundsY + sprite.boundsHeight * 0.5) / scale;
                    if (sprite.colorA > 0.01 && button.contains(new glaze.Point(x, y))) {
                        count++;
                        break;
                    }
                }
            }
            return count;
        });
    }

    /** The close buttons of the tabs, from left to right. */
    function closeButtons(cx:VisualTestContext):Array<Bounds> {
        final all = DockDebugBounds.all(cx.window, TabGroupSkin.CLOSE_BUTTON_SELECTOR);
        all.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        return all;
    }

    var built:Null<{area:Entity<DockArea>, skin:DockSkin, panels:Map<String, Entity<AdditionsPanel>>}> = null;

    /** A dock whose layout `fill` installs: it gets the area, its skin and a way to make a panel by name. */
    function custom(fill:(Entity<DockArea>, DockSkin, String -> glaze.kit.base.dock.PanelView, Window, App) -> Void):VisualTestContext {
        final panels:Map<String, Entity<AdditionsPanel>> = new Map();
        final opened = VisualTestContext.addWindowView(app, dispatcher, (window, cx:Context<AdditionsDock>) -> {
            final created = DockSkin.dockArea('additions', null, window, cx.app);
            final app = cx.app;
            fill(created.area, created.skin, name -> {
                final panel = AdditionsPanel.create(name, app);
                panels.set(name, panel);
                return PanelHandle.panelHandle(panel);
            }, window, app);
            built = {area: created.area, skin: created.skin, panels: panels};
            return new AdditionsDock(created.area);
        }, 900, 600);
        opened.cx.window.viewCachingDisabled = true;
        contexts.push(opened.cx);
        draw(opened.cx);
        draw(opened.cx);
        return opened.cx;
    }

    function panelId(name:String):PanelId {
        return PanelId.fromEntityId(built.panels.get(name).entityId());
    }

    /** Two groups side by side in the centre: alpha and beta, then gamma. */
    function twoGroups(configure:(Entity<DockArea>, DockSkin, Window, App) -> Void):VisualTestContext {
        return custom((area, skin, make, window, cx) -> {
            skin.setPanelStyle(PanelStyle.TabBar, cx);
            configure(area, skin, window, cx);
            final left = DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx);
            final right = DockLayout.tabs().panelView(make('gamma'), cx);
            area.update(cx, (area, acx) -> area.setCenter(DockLayout.hSplit().child(left, null).child(right, null), window, acx));
        });
    }

    function centerGroups():Array<NodeId> {
        final area:DockArea = built.area;
        return area.groupNodes(DockPlacement.Center);
    }

/// KIT-050

    function testAPolicyKeepsAPanelOutOfARegion() {
        final cx = custom((area, skin, make, window, cx) -> {
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
                // What is named side stays out of the centre, the rest stays out of the docks
                area.setDropPolicy((panel, placement, cx) -> (panel.panelName(cx) == 'side') != (placement == DockPlacement.Center));
            });
        });
        final area:DockArea = built.area;
        final center = centerGroups()[0];
        final left = area.groupNodes(DockPlacement.Left)[0];
        assertFalse(area.allowsPanel(panelId('side'), DockPlacement.Center, app));
        assertTrue(area.allowsPanel(panelId('side'), DockPlacement.Left, app));
        assertFalse(area.acceptsPanelAt(panelId('alpha'), left, app));
        assertTrue(area.acceptsPanelAt(panelId('alpha'), center, app));

        // A refused move changes nothing
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.movePanel(panelId('side'), InsertTarget.Tabs(center, null, true), window, acx)));
        assertEquals(DockPlacement.Left, area.placementOf(panelId('side')));
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.movePanel(panelId('alpha'), InsertTarget.Tabs(left, null, true), window, acx)));
        assertEquals(DockPlacement.Center, area.placementOf(panelId('alpha')));

        // The group itself tells a dragged panel it has no place there
        final group = area.groups.get(left.asU64()).entity;
        assertFalse(group.read(app).acceptsPanel(panelId('alpha'), app));
        assertTrue(group.read(app).acceptsPanel(panelId('side'), app));

        // Without a policy, everything moves again
        area.setDropPolicy(null);
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.movePanel(panelId('alpha'), InsertTarget.Tabs(left, null, true), window, acx)));
        assertEquals(DockPlacement.Left, area.placementOf(panelId('alpha')));
    }

/// KIT-079

    function testAGroupThatKeepsAPanelOutMarksItsDragAsRefused() {
        final cx = custom((area, skin, make, window, cx) -> {
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
                area.setDropPolicy((panel, placement, cx) -> (panel.panelName(cx) == 'side') != (placement == DockPlacement.Center));
            });
        });
        final area:DockArea = built.area;
        final center = centerGroups()[0];
        final left = area.groupNodes(DockPlacement.Left)[0];
        final leftGroup = area.groups.get(left.asU64()).entity;
        final centerGroup = area.groups.get(center.asU64()).entity;

        final drag = new glaze.kit.base.dock.DragPanel(panelId('alpha'), center);
        assertFalse(drag.isRefused());
        final over = new Bounds(new glaze.Point(0., 0.), new glaze.Size(px(200.), px(200.)));
        final moved = () -> new glaze.DragMoveEvent<glaze.kit.base.dock.DragPanel>(
            new glaze.MouseMoveEvent(new glaze.Point(100., 100.), glaze.MouseButton.Left, glaze.Modifiers.none()), over, drag);

        // Over the dock that keeps it out: refused, and the preview (a clone of the drag) knows it
        cx.update((window, cx) -> leftGroup.update(cx, (group, gcx) -> group.onPanelDragMove(moved(), window, gcx)));
        assertTrue(drag.isRefused());
        assertTrue(drag.clone().isRefused());

        // Back over a group that takes it
        cx.update((window, cx) -> centerGroup.update(cx, (group, gcx) -> group.onPanelDragMove(moved(), window, gcx)));
        assertFalse(drag.isRefused());

        // Out of the bounds of a group, nothing is told
        final outside = () -> new glaze.DragMoveEvent<glaze.kit.base.dock.DragPanel>(
            new glaze.MouseMoveEvent(new glaze.Point(500., 500.), glaze.MouseButton.Left, glaze.Modifiers.none()), over, drag);
        cx.update((window, cx) -> leftGroup.update(cx, (group, gcx) -> group.onPanelDragMove(outside(), window, gcx)));
        assertFalse(drag.isRefused());

        // The group that keeps the panel out takes its mark back when the pointer leaves it for no group at all,
        // and only that group does: another one the pointer is not over leaves the mark alone
        cx.update((window, cx) -> leftGroup.update(cx, (group, gcx) -> group.onPanelDragMove(moved(), window, gcx)));
        assertTrue(drag.isRefused());
        cx.update((window, cx) -> centerGroup.update(cx, (group, gcx) -> group.onPanelDragMove(outside(), window, gcx)));
        assertTrue(drag.isRefused());
        cx.update((window, cx) -> leftGroup.update(cx, (group, gcx) -> group.onPanelDragMove(outside(), window, gcx)));
        assertFalse(drag.isRefused());
    }

/// KIT-085

    function testTheLastPanelOfADockStaysUnlessTheDocksMayBeEmptied() {
        final cx = custom((area, skin, make, window, cx) -> {
            skin.setPanelStyle(PanelStyle.TabBar, cx);
            skin.setCloseButtonVisible(true, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
                area.setDockSize(DockPlacement.Left, px(200.), window, acx);
            });
        });
        final area:DockArea = built.area;
        final left = area.groupNodes(DockPlacement.Left)[0];
        final group = area.groups.get(left.asU64()).entity;
        final centerLeft = () -> (area.groups.get(centerGroups()[0].asU64()).entity.read(app).frameBounds.origin.x : Float);

        // As in the original: the last panel of a dock can be neither closed nor dragged out, and has no cross
        assertFalse(area.areDocksEmptiable());
        assertFalse(group.read(app).isClosable(app));
        assertFalse(group.read(app).draggable(app));
        assertEquals(0, closeButtons(cx).length);
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('side'), gcx)));
        draw(cx);
        assertFalse(area.isEmpty(DockPlacement.Left, app));
        assertFalse(area.isDockHidden(DockPlacement.Left, app));
        assertEquals(200., centerLeft());

        // Once the docks may be emptied it is a panel like the others
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.setDocksEmptiable(true, window, acx)));
        DockDebugBounds.clear();
        draw(cx);
        assertTrue(group.read(app).isClosable(app));
        assertTrue(group.read(app).draggable(app));
        assertEquals(1, closeButtons(cx).length);
        assertFalse(area.isDockHidden(DockPlacement.Left, app));

        // Closed: the dock has nothing to show, takes no room, and the centre starts at the edge of the area
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('side'), gcx)));
        draw(cx);
        draw(cx);
        assertTrue(area.isEmpty(DockPlacement.Left, app));
        assertTrue(area.isDockHidden(DockPlacement.Left, app));
        assertEquals(0., centerLeft());

        // While a panel is dragged the dock is drawn again, so that the panel can land in it
        final drag = new glaze.kit.base.dock.DragPanel(panelId('alpha'), centerGroups()[0]);
        final shown:glaze.AnyView = built.area;
        final dragging = new glaze.AnyDrag(shown, drag, new glaze.Point(0., 0.));
        app.update(cx -> cx.activeDrag = dragging);
        assertFalse(area.isDockHidden(DockPlacement.Left, app));

        // All of the emptied dock takes the panel, its lower half as its middle: it has nothing to split beside (KIT-100)
        // (drawn with a preview of its own: the area cannot be drawn as its own preview)
        final ghost:glaze.AnyView = AdditionsPanel.create('ghost', app);
        app.update(cx -> cx.activeDrag = new glaze.AnyDrag(ghost, drag, new glaze.Point(0., 0.)));
        draw(cx);
        final shownGroup = area.groups.get(area.groupNodes(DockPlacement.Left)[0].asU64()).entity.read(app);
        final content = shownGroup.contentBounds;
        assertNotNull(content);
        final low = new glaze.Point(content.origin.x + content.size.width * 0.5, content.origin.y + content.size.height * 0.9);
        final near = new glaze.Point(content.origin.x + content.size.width * 0.1, content.origin.y + content.size.height * 0.5);
        for (point in [low, near]) {
            switch shownGroup.insertTargetAt(point, app) {
                case Tabs(_, _, _):
                case other: fail('the emptied dock should take the panel whole, not ' + Std.string(other));
            }
        }

        app.update(cx -> cx.activeDrag = null);
        assertTrue(area.isDockHidden(DockPlacement.Left, app));

        // A panel put back in the dock brings it back, at the size it had
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(PanelHandle.panelHandle(AdditionsPanel.create('again', cx)), cx), window, acx)));
        draw(cx);
        draw(cx);
        assertFalse(area.isDockHidden(DockPlacement.Left, app));
        assertEquals(200., centerLeft());
    }

/// KIT-051

    function testTheLastPanelOfAnEmptiableCentreCloses() {
        final fill = ACCENT;
        final cx = custom((area, skin, make, window, cx) -> {
            skin.setEmptyCenter((_, _) -> div().sizeFull().bg(fill), cx);
            area.update(cx, (area, acx) -> area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx), window, acx));
        });
        final area:DockArea = built.area;
        final node = centerGroups()[0];
        final group = area.groups.get(node.asU64()).entity;
        // As in the original, the last panel of the centre stays
        assertFalse(group.read(app).isClosable(app));
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('alpha'), gcx)));
        draw(cx);
        assertFalse(area.isEmpty(DockPlacement.Center, app));
        assertEquals(0, quadsFilled(cx, fill).length);

        // Once the centre may be emptied, it closes, and the skin fills what is left
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.setCenterEmptiable(true, window, acx)));
        assertTrue(group.read(app).isClosable(app));
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('alpha'), gcx)));
        draw(cx);
        draw(cx);
        assertTrue(area.isEmpty(DockPlacement.Center, app));
        assertEquals(0, centerGroups().length);
        assertEquals(1, quadsFilled(cx, fill).length);

        // A panel added to the empty centre takes it back
        final again = AdditionsPanel.create('again', app);
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.addPanelView(PanelHandle.panelHandle(again), DockPlacement.Center, null, window, acx)));
        draw(cx);
        draw(cx);
        assertFalse(area.isEmpty(DockPlacement.Center, app));
        assertEquals(0, quadsFilled(cx, fill).length);
    }

/// KIT-052

    function testAClosedTabAsksItsHandlerFirst() {
        final cx = twoGroups((_, _, _, _) -> {});
        final area:DockArea = built.area;
        final node = centerGroups()[0];
        final group = area.groups.get(node.asU64()).entity;
        final asked:Array<String> = [];
        area.setCloseHandler((panel, _, cx) -> {
            asked.push(panel.panelName(cx));
            return false;
        });
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('beta'), gcx)));
        draw(cx);
        assertEquals('beta', asked.join(','));
        assertEquals(DockPlacement.Center, area.placementOf(panelId('beta')));

        // The application closes it itself once it knows
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.closePanel(panelId('beta'), window, acx)));
        assertTrue(area.placementOf(panelId('beta')) == null);

        // A handler that agrees lets the dock close
        area.setCloseHandler((_, _, _) -> true);
        cx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(panelId('alpha'), gcx)));
        draw(cx);
        assertTrue(area.placementOf(panelId('alpha')) == null);
    }

/// KIT-053

    function testTheCentreKnowsWhichGroupHasTheFocus() {
        final cx = twoGroups((_, skin, _, cx) -> skin.setUnfocusedTabForeground(ACCENT, cx));
        final area:DockArea = built.area;
        final nodes = centerGroups();
        assertEquals(2, nodes.length);
        // Before anything is focused: the first group
        assertTrue(built.skin.focusedCenterGroup() == nodes[0]);
        assertEquals('alpha', built.skin.focusedCenterPanel(app).panelName(app));
        assertTrue(area.groupOf(panelId('gamma')) == nodes[1]);

        // The focus in a panel of the other group makes it the focused one
        cx.update((window, cx) -> built.panels.get('gamma').read(cx).focusHandle(cx).focus(window, cx));
        draw(cx);
        draw(cx);
        assertTrue(built.skin.focusedCenterGroup() == nodes[1]);
        assertEquals('gamma', built.skin.focusedCenterPanel(app).panelName(app));

        // And back, by the tab shown in the first group
        cx.update((window, cx) -> built.panels.get('alpha').read(cx).focusHandle(cx).focus(window, cx));
        draw(cx);
        draw(cx);
        assertTrue(built.skin.focusedCenterGroup() == nodes[0]);

        // Set by the application, without moving the keyboard focus
        cx.update((_, cx) -> built.skin.setFocusedCenterGroup(nodes[1], cx));
        draw(cx);
        draw(cx);
        assertTrue(built.skin.focusedCenterGroup() == nodes[1]);

        // A focused group that goes away gives its place to the first one left
        cx.update((window, cx) -> built.area.update(cx, (area, acx) -> area.closePanel(panelId('gamma'), window, acx)));
        draw(cx);
        assertEquals(1, centerGroups().length);
        assertTrue(built.skin.focusedCenterGroup() == centerGroups()[0]);
    }

/// KIT-054

    function testALonePanelOfTheCentreKeepsItsTab() {
        final one = (always:Bool) -> custom((area, skin, make, window, cx) -> {
            skin.setCenterTabsAlways(always, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
            });
        });
        // By its title, as in the original
        var cx = one(false);
        assertEquals(0, DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-0').length);
        // With a tab in the centre, and the lone panel of a dock still by its title
        DockDebugBounds.clear();
        cx = one(true);
        final tabs = DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-0');
        assertEquals(1, tabs.length);
        final area:DockArea = built.area;
        assertTrue((tabs[0].origin.x : Float) >= (area.dockSize(DockPlacement.Left) : Float) - 1.);
    }

/// KIT-055

    /** The heights of the vertical lines drawn in the color of the borders, tallest first. */
    function tallLines(cx:VisualTestContext):Array<Float> {
        final border = cx.update((_, cx) -> Theme.global(cx).border);
        final heights = [for (entry in quadsFilled(cx, border)) if ((entry.bounds.size.width : Float) <= 1.5 && (entry.bounds.size.height : Float) > 300.) (entry.bounds.size.height : Float)];
        heights.sort((a, b) -> a > b ? -1 : (a < b ? 1 : 0));
        return heights;
    }

    function testTheLineBetweenTwoGroupsStartsUnderTheTabs() {
        // Over the whole height, as in the original
        var lines = tallLines(twoGroups((_, _, _, _) -> {}));
        assertEquals(1, lines.length);
        assertEquals(600., lines[0]);
        // 30 pixels lower once the skin is told the height of the strips
        lines = tallLines(twoGroups((_, skin, _, cx) -> skin.setDividerTopInset(30., cx)));
        assertEquals(1, lines.length);
        assertEquals(570., lines[0]);
    }

/// KIT-058

    function testALoneTabOfADockGoesWithoutItsCloseButton() {
        final sides = (shown:Bool) -> custom((area, skin, make, window, cx) -> {
            skin.setPanelStyle(PanelStyle.TabBar, cx);
            skin.setCloseButtonVisible(true, cx);
            skin.setCloseButtonOnLoneTab(shown, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
                // Two groups of one panel each on the left: the last panel of a dock cannot be closed
                // anyway, a panel alone in one group of several can
                area.setDock(DockPlacement.Left, DockLayout.vSplit()
                    .child(DockLayout.tabs().panelView(make('side'), cx), null)
                    .child(DockLayout.tabs().panelView(make('under'), cx), null), window, acx);
                area.setDock(DockPlacement.Right, DockLayout.tabs().panelView(make('one'), cx).panelView(make('two'), cx), window, acx);
            });
        });
        // Every closable tab has its button: two in the centre, the two lone ones, two on the right
        assertEquals(6, closeButtons(sides(true)).length);
        // The lone tabs of the left dock lose theirs, nothing else does
        DockDebugBounds.clear();
        assertEquals(4, closeButtons(sides(false)).length);
    }

/// KIT-075

    /**
     * Three tabs in a left dock of `width`: the left edge of the first one
     * once the last one was clicked, from the left edge of the dock.
     */
    function firstTabAfterAClickOnTheLast(width:Float, nearest:Bool):Float {
        app.update(cx -> cx.setReduceMotion(true));
        DockDebugBounds.clear();
        final cx = custom((area, skin, make, window, cx) -> {
            skin.setPanelStyle(PanelStyle.TabBar, cx);
            skin.setCloseButtonVisible(true, cx);
            skin.setTabRevealNearest(nearest, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('centre'), cx), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx).panelView(make('gamma'), cx), window, acx);
                area.setDockSize(DockPlacement.Left, px(width), window, acx);
            });
        });
        final last = DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-2');
        if (last.length == 0) return 0.;
        final at = last[0].center();
        cx.simulateMouseDown(at, Left);
        cx.simulateMouseUp(at, Left);
        for (_ in 0...4) draw(cx);
        DockDebugBounds.clear();
        draw(cx);
        final first = DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-0');
        return first.length > 0 ? (first[0].origin.x : Float) : -1000.;
    }

    function testADockMayRevealOnlyATabThatIsCut() {
        // Since KIT-094 a strip whose tabs fit stays at its start whatever the reveal: wherever the nearest
        // reveal keeps the first tab in view, the default one (the last tab shows the end of the strip, as in
        // gpui-kit) keeps it too, its empty space left out
        var compared = 0;
        var width = 400.;
        while (width >= 150.) {
            final nearest = firstTabAfterAClickOnTheLast(width, true);
            if (nearest > -1.) {
                final peek = firstTabAfterAClickOnTheLast(width, false);
                assertTrue(peek > -1., 'at $width px the first tab is at $peek px by default, $nearest px with the nearest reveal');
                compared++;
            }
            width -= 8.;
        }
        assertTrue(compared > 0, 'a width where the nearest reveal keeps the first tab');
        // Wide enough for everything: nothing moves either way
        assertTrue(firstTabAfterAClickOnTheLast(600., false) > -1.);
    }

/// KIT-095, KIT-096

    function testTheMenuLineAndTheBandsOfTheTabBarsAreOffByDefault() {
        final cx = twoGroups((_, _, _, _) -> {});
        final shared = @:privateAccess built.skin.shared;
        assertFalse(@:privateAccess shared.menuLineBeforeCloseOnly);
        assertFalse(@:privateAccess shared.tabBarsKeptClear);
        assertEquals(null, glaze.kit.base.ClearBands.of(cx.window));
    }

    function testTheTabBarsOfADockAreBandsTooltipsKeepClearOf() {
        final cx = twoGroups((_, skin, _, cx) -> {
            skin.setTabBarsKeptClear(true, cx);
            skin.setMenuLineBeforeCloseOnly(true, cx);
        });
        draw(cx);
        final bands = glaze.kit.base.ClearBands.of(cx.window);
        assertTrue(bands != null);
        // One band per group of the centre, across its top
        assertEquals(2, bands.length);
        for (band in bands) {
            assertTrue(band.size.height > 20. && band.size.height < 40., 'a band ${band.size.height} px high');
            assertTrue(band.size.width > 50.);
        }
        assertTrue(@:privateAccess built.skin.shared.menuLineBeforeCloseOnly);
    }

    function testMarkingTheTabBarsAsBandsChangesNothingThatIsDrawn() {
        // The box of the buttons at the end of a strip fills its height, with its line under it on the
        // line of the strip: the element that marks the band must not take that height away from it
        final plain = twoGroups((_, _, _, _) -> {});
        draw(plain);
        final drawn = sceneSignature(plain);
        final marked = twoGroups((_, skin, _, cx) -> skin.setTabBarsKeptClear(true, cx));
        draw(marked);
        assertTrue(glaze.kit.base.ClearBands.of(marked.window) != null);
        assertEquals(drawn, sceneSignature(marked));
    }

/// KIT-057

    function testTheActiveTabTakesTheGroundOfItsPanel() {
        final ground = ACCENT;
        // No panel tells a ground: none is drawn
        assertEquals(0, quadsFilled(dock((_, _) -> {}), ground).length);
        // The first panel tells one: its tab, the active one, takes it
        AdditionsPanel.ground = ground;
        final cx = dock((_, _) -> {});
        AdditionsPanel.ground = null;
        assertEquals(1, quadsFilled(cx, ground).length);
    }

/// KIT-039

    function testTheActiveTabOfADockHasItsAccent() {
        assertEquals(0, quadsFilled(dock((_, _) -> {}), ACCENT).length);
        // One line, on the active tab: 2 pixels by default
        var lines = quadsFilled(dock((skin, cx) -> skin.setActiveTabAccent(ACCENT, cx)), ACCENT);
        assertEquals(1, lines.length);
        assertEquals(2., (lines[0].bounds.size.height : Float));
        final first = lines[0].bounds;
        // A width of its own
        lines = quadsFilled(dock((skin, cx) -> skin.setActiveTabAccent(ACCENT, cx, 1.)), ACCENT);
        assertEquals(1, lines.length);
        assertEquals(1., (lines[0].bounds.size.height : Float));
        assertEquals((first.size.width : Float), (lines[0].bounds.size.width : Float));
        // Taken away again
        final cx = dock((skin, cx) -> {
            skin.setActiveTabAccent(ACCENT, cx);
            skin.setActiveTabAccent(null, cx);
        });
        assertEquals(0, quadsFilled(cx, ACCENT).length);
    }

/// KIT-047

    function testTheCloseButtonOfAnInactiveTabShowsOnHover() {
        final always = dock((_, _) -> {});
        final onHover = dock((skin, cx) -> skin.setCloseButtonOnHover(true, cx));
        // The buttons keep their room: the tabs do not move
        final shown = closeButtons(always);
        final kept = closeButtons(onHover);
        assertEquals(3, shown.length);
        assertEquals(3, kept.length);
        for (ix in 0...3) assertTrue(near(shown[ix], kept[ix]), 'button $ix');
        // Only the active tab draws its cross
        assertEquals(3, crosses(always));
        assertEquals(1, crosses(onHover));

        // The pointer over an inactive tab brings its cross back, and only that one
        onHover.simulateMouseMove(kept[1].center());
        draw(onHover);
        draw(onHover);
        assertEquals(2, crosses(onHover));
        // Away from the tabs: hidden again
        onHover.simulateMouseMove(new glaze.Point(450., 400.));
        draw(onHover);
        draw(onHover);
        assertEquals(1, crosses(onHover));
    }


/// KIT-086

    /** The bounds of the tabs of the first group, from left to right. */
    function tabBounds(cx:VisualTestContext):Array<Bounds> {
        final all:Array<Bounds> = [];
        for (ix in 0...3) {
            for (bounds in DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-' + ix)) all.push(bounds);
        }
        all.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        return all;
    }

    function testAHiddenCloseButtonMayKeepNoRoom() {
        final kept = dock((skin, cx) -> skin.setCloseButtonOnHover(true, cx));
        final keptTabs = tabBounds(kept);
        DockDebugBounds.clear();
        final tight = dock((skin, cx) -> {
            skin.setCloseButtonOnHover(true, cx);
            skin.setHiddenCloseButtonKeepsRoom(false, cx);
        });
        final tabs = tabBounds(tight);
        assertEquals(3, keptTabs.length);
        assertEquals(3, tabs.length);
        // The active tab is as wide as before, the others lost the room of their button
        assertTrue(Math.abs((tabs[0].size.width : Float) - (keptTabs[0].size.width : Float)) < 0.5, 'active tab');
        final room = (keptTabs[1].size.width : Float) - (tabs[1].size.width : Float);
        assertTrue(room > 10., 'room given back: $room');
        // Only the button of the active tab is laid out
        assertEquals(1, closeButtons(tight).length);

        // The pointer over an inactive tab: its button takes its room, and the tab is as wide as when the room is kept
        tight.simulateMouseMove(tabs[1].center());
        draw(tight);
        draw(tight);
        draw(tight);
        assertEquals(2, closeButtons(tight).length);
        assertEquals(2, crosses(tight));
        final hovered = tabBounds(tight);
        assertTrue(Math.abs((hovered[1].size.width : Float) - (keptTabs[1].size.width : Float)) < 0.5, 'hovered tab');
        // Away from the tabs: back to its name alone
        tight.simulateMouseMove(new glaze.Point(450., 400.));
        draw(tight);
        draw(tight);
        draw(tight);
        assertEquals(1, closeButtons(tight).length);
        assertTrue(Math.abs((tabBounds(tight)[1].size.width : Float) - (tabs[1].size.width : Float)) < 0.5, 'left tab');
    }

/// KIT-087

    function spinners(cx:VisualTestContext):Array<Bounds> {
        return DockDebugBounds.all(cx.window, TabGroupSkin.BUSY_SELECTOR);
    }

    function testABusyTabDrawsASpinnerWhereItsCloseButtonIs() {
        // No tab is busy by default
        final idle = dock((_, _) -> {});
        assertEquals(0, spinners(idle).length);
        final idleTabs = tabBounds(idle);
        DockDebugBounds.clear();

        // Every tab told busy: a spinner over each button, the tabs as wide as before
        final busy = dock((skin, cx) -> skin.setTabBusy((_, _) -> true, cx));
        final wheels = spinners(busy);
        final buttons = closeButtons(busy);
        assertEquals(3, wheels.length);
        assertEquals(3, buttons.length);
        wheels.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        for (ix in 0...3) {
            assertTrue(buttons[ix].contains(wheels[ix].center()), 'spinner $ix in the slot of its button');
            assertTrue(Math.abs((tabBounds(busy)[ix].size.width : Float) - (idleTabs[ix].size.width : Float)) < 0.5, 'tab $ix keeps its width');
        }
        DockDebugBounds.clear();

        // A hidden button that keeps no room: the spinner on the active tab only
        final tight = dock((skin, cx) -> {
            skin.setCloseButtonOnHover(true, cx);
            skin.setHiddenCloseButtonKeepsRoom(false, cx);
            skin.setTabBusy((_, _) -> true, cx);
        });
        assertEquals(1, spinners(tight).length);
        DockDebugBounds.clear();

        // Without close buttons, a busy tab gets the slot for its spinner
        final bare = dock((skin, cx) -> {
            skin.setCloseButtonVisible(false, cx);
            skin.setTabBusy((_, _) -> true, cx);
        });
        assertEquals(3, spinners(bare).length);
        assertEquals(0, closeButtons(bare).length);
    }

/// KIT-103

    function testTheApplicationGivesTheTooltipOfEachTab() {
        final plain = dock((_, _) -> {});
        final signature = sceneSignature(plain);
        DockDebugBounds.clear();
        final asked = new Map<String, Bool>();
        final told = dock((skin, cx) -> skin.setTabTooltip((panel, _) -> {
            asked.set(Std.string(panel), true);
            return (window, cx) -> new glaze.kit.tooltip.Tooltip('A tab').build(window, cx);
        }, cx));
        assertEquals(3, [for (key in asked.keys()) key].length, 'asked for each of the three tabs');
        assertEquals(signature, sceneSignature(told), 'a tooltip changes nothing drawn');
        DockDebugBounds.clear();
        // A provider that answers null gives no tooltip, and breaks nothing
        final none = dock((skin, cx) -> skin.setTabTooltip((_, _) -> null, cx));
        assertEquals(signature, sceneSignature(none));
    }

/// KIT-059

    /** How many quads of the tab bar height have a left border and a bottom one, and none at the top: the controls at the end of a bar. */
    function toolbarLines(cx:VisualTestContext):Int {
        var count = 0;
        for (entry in quads(cx)) {
            final q = entry.quad;
            if (q.borderWidthLeft > 0. && q.borderWidthBottom > 0. && q.borderWidthTop == 0. && q.borderWidthRight == 0. && (entry.bounds.size.height : Float) < 60.) count++;
        }
        return count;
    }

    function testTheControlsOfABarGoWithoutTheLineOnTheirLeft() {
        final bars = (shown:Bool) -> custom((area, skin, make, window, cx) -> {
            skin.setToolbarSeparator(shown, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
            });
        });
        // As in the original: a line on the left of the controls
        assertTrue(toolbarLines(bars(true)) >= 1);
        // Turned off, nothing of a bar has that line anymore
        DockDebugBounds.clear();
        assertEquals(0, toolbarLines(bars(false)));
    }

/// KIT-073

    /** How many quads of the tab bar height have a right border and a bottom one, and none at the top or on the left: the buttons at the start of a bar. */
    function leadingLines(cx:VisualTestContext):Int {
        var count = 0;
        for (entry in quads(cx)) {
            final q = entry.quad;
            if (q.borderWidthRight > 0. && q.borderWidthBottom > 0. && q.borderWidthTop == 0. && q.borderWidthLeft == 0. && (entry.bounds.size.height : Float) < 60.) count++;
        }
        return count;
    }

    function testTheButtonsAtTheStartOfABarGoWithoutTheLineOnTheirRight() {
        final bars = (shown:Bool) -> custom((area, skin, make, window, cx) -> {
            skin.setLeadingSeparator(shown, cx);
            area.update(cx, (area, acx) -> {
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
            });
        });
        // As in the original: a line on the right of the buttons
        final before = leadingLines(bars(true));
        assertTrue(before >= 1);
        // Turned off, that line is gone
        DockDebugBounds.clear();
        assertTrue(leadingLines(bars(false)) < before);
    }

/// KIT-068

    /** How many quads have their two top corners rounded by `radius` and their bottom ones square. */
    function roundedTops(cx:VisualTestContext, radius:Float):Int {
        var count = 0;
        // The radii of a painted quad are in device pixels
        final scale:Float = cx.update((window, _) -> window.scaleFactor());
        for (entry in quads(cx)) {
            final q = entry.quad;
            if (q.cornerRadiusTopLeft == radius * scale && q.cornerRadiusTopRight == radius * scale && q.cornerRadiusBottomLeft == 0. && q.cornerRadiusBottomRight == 0.) count++;
        }
        return count;
    }

    function testTheTabsOfADockCanHaveRoundedTopCorners() {
        final bars = (radius:Float) -> custom((area, skin, make, window, cx) -> {
            skin.setTabTopRadius(radius, cx);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
            });
        });
        // As in the original: square tabs
        assertEquals(0, roundedTops(bars(0.), 6.));
        // Asked for: the tab that shows its ground has its two top corners rounded
        DockDebugBounds.clear();
        assertTrue(roundedTops(bars(6.), 6.) >= 1);

        // The accent of the active tab is a straight bar along the top of a square tab, and part of an
        // outline that follows the corners of a rounded one: no straight bar is left across them
        final red = glaze.Prelude.hsla(0., 1., 0.5, 1.);
        final accented = (radius:Float) -> custom((area, skin, make, window, cx) -> {
            skin.setTabTopRadius(radius, cx);
            skin.setActiveTabAccent(red, cx, 1);
            area.update(cx, (area, acx) -> {
                area.setCenter(DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx), window, acx);
            });
        });
        DockDebugBounds.clear();
        final straight = [for (entry in quadsFilled(accented(0.), red)) if ((entry.bounds.size.height : Float) <= 2.) entry];
        assertTrue(straight.length >= 1);
        DockDebugBounds.clear();
        // A rounded tab is drawn as its outline, with its ground inside: one shape in the color of the accent,
        // as large as the tab and with its corners, and no bar
        final rounded = accented(6.);
        final scale:Float = rounded.update((window, _) -> window.scaleFactor());
        final outlines = quadsFilled(rounded, red);
        assertEquals(1, outlines.length);
        assertTrue((outlines[0].bounds.size.height : Float) > 10.);
        assertEquals(6. * scale, outlines[0].quad.cornerRadiusTopLeft);
        assertEquals(6. * scale, outlines[0].quad.cornerRadiusTopRight);
        // Its ground: inside the outline, one pixel lower and its corners one pixel tighter, and one pixel in on each
        // side that has a border (the first tab of a group has none on its left)
        var grounds = 0;
        for (entry in quads(rounded)) {
            final q = entry.quad;
            if (q.cornerRadiusTopLeft == 5. * scale && q.cornerRadiusTopRight == 5. * scale
                && (entry.bounds.origin.x : Float) >= (outlines[0].bounds.origin.x : Float) - 0.01
                && (entry.bounds.origin.x : Float) <= (outlines[0].bounds.origin.x : Float) + 1.01
                && Math.abs((entry.bounds.origin.y : Float) - ((outlines[0].bounds.origin.y : Float) + 1.)) < 0.01
                && (entry.bounds.size.width : Float) >= (outlines[0].bounds.size.width : Float) - 2.01
                && (entry.bounds.size.width : Float) <= (outlines[0].bounds.size.width : Float) - 0.99
                && Math.abs((entry.bounds.size.height : Float) - ((outlines[0].bounds.size.height : Float) - 1.)) < 0.01) grounds++;
        }
        final seen = [for (entry in quads(rounded)) if (entry.quad.cornerRadiusTopLeft > 0.) '${entry.bounds.origin.x},${entry.bounds.origin.y} ${entry.bounds.size.width}x${entry.bounds.size.height} r${entry.quad.cornerRadiusTopLeft}'];
        assertEquals(1, grounds, 'outline ${outlines[0].bounds}, rounded quads: ' + seen.join(' | '));
    }

/// KIT-061

    function testThePreviewOfADraggedTabHangsBelowThePointer() {
        function grabBeta(shift:Null<Float>, keep:Bool):glaze.AnyDrag {
            DockDebugBounds.clear();
            final cx = twoGroups((_, skin, _, cx) -> if (!keep) skin.setDragPreviewShift(shift, cx));
            final found = DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-1');
            assertEquals(1, found.length);
            final at = found[0].center();
            cx.simulateMouseMove(at);
            cx.simulateMouseDown(at, Left);
            cx.simulateMouseMove(new glaze.Point(at.x + 20, at.y + 30), Left);
            draw(cx);
            final drag = app.activeDrag;
            app.update(cx -> cx.activeDrag = null);
            cx.simulateMouseUp(new glaze.Point(at.x + 20, at.y + 30), Left);
            return drag;
        }
        // By default: 12 pixels below and to the right of the pointer, so that the insertion line shows
        var drag = grabBeta(null, true);
        assertTrue(drag != null);
        assertEquals('-12,-12', drag.cursorOffset.x + ',' + drag.cursorOffset.y);
        // Another distance
        drag = grabBeta(20, false);
        assertEquals('-20,-20', drag.cursorOffset.x + ',' + drag.cursorOffset.y);
        // Null: where the tab was grabbed, as in the original (the pointer is inside the tab)
        drag = grabBeta(null, false);
        assertTrue(drag.cursorOffset.x > 0 && drag.cursorOffset.y > 0);
        // The dock still knows where the tab was grabbed
        final payload:glaze.kit.base.dock.DragPanel = drag.value;
        assertEquals(drag.cursorOffset.x, payload.dragOffset().x);
    }

    function testAMiddleClickClosesATabAndARightClickOpensItsMenu() {
        final asked:Array<Int> = [];
        var built_menus = 0;
        function tabs(middle:Bool, menu:Bool):VisualTestContext {
            DockDebugBounds.clear();
            return twoGroups((_, skin, _, cx) -> {
                skin.setCloseOnMiddleClick(middle, cx);
                skin.setTabMenu(menu ? (panel, _) -> {
                    asked.push(panel.asU64());
                    return (menu, _, _) -> {
                        built_menus++;
                        return menu.menu('Close Others', new glaze.kit.dock.ClosePanel());
                    };
                } : null, cx);
            });
        }
        // The second tab of the first group: beta
        function betaTab(cx:VisualTestContext):Bounds {
            final found = DockDebugBounds.all(cx.window, TabGroupSkin.TAB_SELECTOR + '-1');
            assertEquals(1, found.length);
            return found[0];
        }

        // As in the original: the middle button does nothing, and no tab has a menu
        var cx = tabs(false, false);
        var area:DockArea = built.area;
        cx.simulateMouseDown(betaTab(cx).center(), Middle);
        cx.simulateMouseUp(betaTab(cx).center(), Middle);
        draw(cx);
        assertEquals(DockPlacement.Center, area.placementOf(panelId('beta')));
        cx.simulateMouseDown(betaTab(cx).center(), Right);
        cx.simulateMouseUp(betaTab(cx).center(), Right);
        draw(cx);
        assertEquals(0, built_menus);

        // Turned on: each tab is asked for its menu, a right click builds the one of the tab under it
        cx = tabs(true, true);
        area = built.area;
        for (name in ['alpha', 'beta', 'gamma']) assertTrue(asked.contains(panelId(name).asU64()), name);
        cx.simulateMouseDown(betaTab(cx).center(), Right);
        cx.simulateMouseUp(betaTab(cx).center(), Right);
        draw(cx);
        assertTrue(built_menus > 0);
        // Out of the menu, then the middle button on the tab closes its panel and no other
        cx.simulateKeystrokes('escape');
        draw(cx);
        final onBeta = betaTab(cx).center();
        cx.simulateMouseDown(onBeta, Middle);
        cx.simulateMouseUp(onBeta, Middle);
        draw(cx);
        assertTrue(area.placementOf(panelId('beta')) == null);
        assertEquals(DockPlacement.Center, area.placementOf(panelId('alpha')));
        assertEquals(DockPlacement.Center, area.placementOf(panelId('gamma')));
    }
}

private class AdditionsPanel extends PanelBase {

    final name:String;

    final focus:FocusHandle;

    function new(name:String, cx:Context<AdditionsPanel>) {
        super();
        this.name = name;
        focus = cx.focusHandle();
    }

    public static function create(name:String, cx:App):Entity<AdditionsPanel> {
        return cx.newEntity((pcx:Context<AdditionsPanel>) -> new AdditionsPanel(name, pcx));
    }

    public function panelName():String {
        return name;
    }

    /** The ground the panel named alpha tells, for the test of KIT-057. */
    public static var ground:Null<Hsla> = null;

    final ownGround:Null<Hsla> = ground;

    override public function titleStyle(cx:App):Null<glaze.kit.dock.TitleStyle> {
        return name == 'alpha' && ownGround != null ? new glaze.kit.dock.TitleStyle(ownGround, ownGround) : null;
    }

    override public function title(window:Window, cx:Context<Dynamic>):IntoElement {
        return name;
    }

    public function focusHandle(cx:App):FocusHandle {
        return focus;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return div().id(name).trackFocus(focus).sizeFull();
    }

}

private class AdditionsDock extends Model implements Render {

    final area:Entity<DockArea>;

    public function new(area:Entity<DockArea>) {
        super();
        this.area = area;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return div().sizeFull().child(area);
    }

}

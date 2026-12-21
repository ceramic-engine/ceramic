// New tests for the Haxe port of gpui-kit (no gpui-kit origin): the dock additions that let panels
// live in several OS windows (KIT-062 to KIT-065 in docs/DEVIATIONS.md). See NOTICE.md.
package tests.kit;

import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.Entity;
import glaze.FocusHandle;
import glaze.IntoElement;
import glaze.Model;
import glaze.PlatformDisplay;
import glaze.Point;
import glaze.Render;
import glaze.Size;
import glaze.WeakEntity;
import glaze.Window;
import glaze.kit.base.Geometry.Placement;
import glaze.kit.base.dock.DockArea;
import glaze.kit.base.dock.DockEvent;
import glaze.kit.base.dock.DockLayout;
import glaze.kit.base.dock.DockPlacement;
import glaze.kit.base.dock.DockWindow;
import glaze.kit.base.dock.DockWindows;
import glaze.kit.base.dock.DockWindowsEvent;
import glaze.kit.base.dock.DockWindowsOptions;
import glaze.kit.base.dock.DockWindowsState;
import glaze.kit.base.dock.InsertTarget;
import glaze.kit.base.dock.NodeId;
import glaze.kit.base.dock.PanelDragEnded;
import glaze.kit.base.dock.PanelId;
import glaze.kit.base.dock.PanelRegistry;
import glaze.kit.base.dock.PanelView;
import glaze.kit.base.dock.TabGroup;
import glaze.kit.dock.DockDebugBounds;
import glaze.kit.dock.DockSkin;
import glaze.kit.dock.MoveToMainWindow;
import glaze.kit.dock.MoveToNewWindow;
import glaze.kit.dock.PanelBase;
import glaze.kit.dock.PanelHandle;
import glaze.kit.dock.PanelStyle;
import glaze.kit.dock.TabGroupSkin;
import testing.VisualTestContext;
import tests.PlatformWindowTest.FakePlatformWindow;
import tests.WindowDragTest.FakeDesktop;

import glaze.Prelude.*;

/**
 * Panels that live in several OS windows: a panel moved between the areas
 * of two windows (KIT-062), the family of windows of an area (KIT-063), the
 * drag that ends over nothing (KIT-064), the actions (KIT-065), the tabs
 * dragged from window to window and out of every window (KIT-066) and who
 * is asked when the user closes a window (KIT-067).
 *
 * The headless backend opens no OS window: the windows of the family get a
 * fake platform window, which reports what a real one would. What needs a
 * real OS window is checked by the dock sample on the native and Electron
 * targets.
 */
@:access(glaze.kit.dock.TabGroupSkin)
@:access(glaze.kit.dock.DockSkin)
@:access(glaze.kit.dock.SkinShared)
@:access(glaze.kit.base.dock.DockArea)
@:access(glaze.kit.base.dock.TabGroup)
class KitDockWindowsTest extends KitAdditionsTestCase {

    /** What the panels were told, as `name signal window`. */
    public final log:Array<String> = [];

    /** The live panel of each name: the one built last. */
    public final panels:Map<String, Entity<WindowsPanel>> = new Map();

    /** The name each window goes by in the log. */
    public final labels:Map<Int, String> = new Map();

    final fakes:Array<FakePlatformWindow> = [];

    var supported:Bool = true;

    var displays:Array<PlatformDisplay> = [];

    var mainCx:VisualTestContext;

    var mainArea:Entity<DockArea>;

    var mainSkin:DockSkin;

    var family:Entity<DockWindows>;

    final events:Array<String> = [];

    /** The desktop the windows are on: the main one at 100,100, the others where their bounds say. */
    var desktop:FakeDesktop;

    var dragOut:Bool = true;

    var canDragOut:Null<(PanelView, App) -> Bool> = null;

    override function setup() {
        super.setup();
        desktop = new FakeDesktop();
        app.platformDesktop = desktop;
        dragOut = true;
        canDragOut = null;
        DockDebugBounds.enabled = true;
        log.resize(0);
        panels.clear();
        labels.clear();
        fakes.resize(0);
        events.resize(0);
        supported = true;
        displays = [new PlatformDisplay(0, new Bounds(new Point(0, 0), new Size(1920, 1080)), 1)];
        for (name in ['alpha', 'beta', 'gamma', 'delta', 'side']) {
            PanelRegistry.registerPanel(app, name, (_, _, cx) -> make(name));
        }
    }

    override function teardown() {
        DockDebugBounds.enabled = false;
        DockDebugBounds.clear();
        super.teardown();
        for (window in app.windows()) window.destroy();
        ceramic.App.app.flushImmediate();
    }

    function make(name:String):PanelView {
        final panel = WindowsPanel.create(name, this, app);
        panels.set(name, panel);
        return PanelHandle.panelHandle(panel);
    }

    function id(name:String):PanelId {
        return PanelId.fromEntityId(panels.get(name).entityId());
    }

    function focusOf(name:String):FocusHandle {
        return panels.get(name).read(app).focus;
    }

    /** Everything settles, and every window of the app is drawn. */
    function settle():Void {
        for (_ in 0...3) {
            dispatcher.runUntilParked();
            for (window in app.windows()) app.update(_ -> window.draw());
        }
        dispatcher.runUntilParked();
    }

    function drain():String {
        final result = log.join(', ');
        log.resize(0);
        return result;
    }

    /** A window showing a dock area, with a margin of 40 around it. */
    function areaWindow(label:String, fill:(Entity<DockArea>, DockSkin, Window, App) -> Void):{cx:VisualTestContext, area:Entity<DockArea>, skin:DockSkin} {
        var built:Null<{area:Entity<DockArea>, skin:DockSkin}> = null;
        final opened = VisualTestContext.addWindowView(app, dispatcher, (window, cx:Context<WindowsDock>) -> {
            labels.set(window.id, label);
            final created = DockSkin.dockArea(label, null, window, cx.app);
            created.skin.setPanelStyle(PanelStyle.TabBar, cx.app);
            fill(created.area, created.skin, window, cx.app);
            built = created;
            return new WindowsDock(created.area);
        }, 900, 600, 1);
        contexts.push(opened.cx);
        settle();
        return {cx: opened.cx, area: built.area, skin: built.skin};
    }

    /**
     * The main window: alpha and beta in a group, gamma in another beside
     * it, side in the left dock. And its family, whose windows are fake.
     */
    function openFamily(userClose:DockWindowClose = MoveToMain, ?returnTarget:(PanelView, DockArea, App) -> Null<InsertTarget>):Void {
        final main = areaWindow('main', (area, skin, window, cx) -> {
            skin.setCloseButtonVisible(true, cx);
            area.update(cx, (area, acx) -> {
                final left = DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx);
                final right = DockLayout.tabs().panelView(make('gamma'), cx);
                area.setCenter(DockLayout.hSplit().child(left, null).child(right, null), window, acx);
                area.setDock(DockPlacement.Left, DockLayout.tabs().panelView(make('side'), cx), window, acx);
            });
        });
        mainCx = main.cx;
        mainArea = main.area;
        mainSkin = main.skin;
        desktop.place(mainCx.window, 100, 100);
        family = mainCx.update((window, cx) -> mainSkin.dockWindows(mainArea, window, {
            windowOptions: (request, _) -> {
                final bounds = request.bounds;
                final fake = new FakePlatformWindow(bounds != null ? bounds.size.width : 640, bounds != null ? bounds.size.height : 480, 1);
                if (bounds != null) {
                    fake.x = bounds.origin.x;
                    fake.y = bounds.origin.y;
                }
                fakes.push(fake);
                return {width: 640, height: 480, autoDraw: false, active: false, bindInput: false, platformWindow: fake};
            },
            configure: (dockWindow, _) -> {
                labels.set(dockWindow.window.id, 'w${dockWindow.serial}');
                // (a new window opens in front of the others)
                desktop.order.unshift(dockWindow.window);
            },
            dragOut: dragOut,
            canDragOut: (panel, cx) -> canDragOut == null || canDragOut(panel, cx),
            userClose: userClose,
            returnTarget: returnTarget,
            supported: _ -> supported,
            displays: _ -> displays
        }, cx));
        app.subscribe(family, DockWindowsEvent, (_, event, _) -> events.push(switch event {
            case LayoutChanged: 'layout';
            case WindowOpened(window): 'opened w${window.serial}';
            case WindowClosed(window): 'closed w${window.serial}';
            case TitleChanged(window): 'title w${window.serial} ${window.title()}';
            case ActiveChanged: 'active';
            case DragEnded(panel, _, window, position): 'drag ${nameOf(panel)} ${labels.get(window.id)} ${position.x},${position.y}';
        })).detach();
        settle();
        log.resize(0);
        events.resize(0);
    }

    function nameOf(panel:PanelId):String {
        final view = family.read(app).panel(panel, app);
        return view != null ? view.panelName(app) : '?';
    }

    function drainEvents(?without:String = 'layout'):String {
        final result = [for (event in events) if (event != without) event].join(', ');
        events.resize(0);
        return result;
    }

    function toNewWindow(name:String, ?bounds:Bounds):Null<DockWindow> {
        final window = mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.moveToNewWindow(id(name), bounds, wcx)));
        settle();
        return window;
    }

    function toMain(name:String):Bool {
        final moved = mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.moveToMainWindow(id(name), wcx)));
        settle();
        return moved;
    }

    function toWindow(name:String, window:DockWindow, ?target:InsertTarget):Bool {
        final moved = mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.moveToWindow(id(name), window, target, wcx)));
        settle();
        return moved;
    }

    /** The names of the panels of each group of the centre of `area`, as `alpha beta | gamma`, the displayed one in brackets. */
    function centre(area:Entity<DockArea>):String {
        final live:DockArea = area;
        final parts:Array<String> = [];
        for (node in live.groupNodes(DockPlacement.Center)) {
            final group = live.groups.get(node.asU64()).entity.read(app);
            final shown = group.activePanel(app);
            parts.push([for (panel in group.panels()) panel == shown ? '[${panel.panelName(app)}]' : panel.panelName(app)].join(' '));
        }
        return parts.join(' | ');
    }

    static function rect(x:Float, y:Float, width:Float, height:Float):Bounds {
        return new Bounds(new Point(x, y), new Size(width, height));
    }

    static function show(bounds:Bounds):String {
        return '${bounds.origin.x},${bounds.origin.y} ${bounds.size.width}x${bounds.size.height}';
    }

/// KIT-062

    function testAPanelMovesToTheAreaOfAnotherWindow() {
        final a = areaWindow('A', (area, _, window, cx) -> area.update(cx, (area, acx) -> {
            final left = DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx);
            final right = DockLayout.tabs().panelView(make('gamma'), cx);
            area.setCenter(DockLayout.hSplit().child(left, null).child(right, null), window, acx);
        }));
        final b = areaWindow('B', (area, _, window, cx) -> area.update(cx, (area, acx) -> {
            area.setCenter(DockLayout.tabs().panelView(make('delta'), cx), window, acx);
        }));
        final areaA:DockArea = a.area;
        final areaB:DockArea = b.area;
        var changedA = 0;
        var changedB = 0;
        app.subscribe(a.area, DockEvent, (_, event, _) -> if (event.match(LayoutChanged)) changedA++).detach();
        app.subscribe(b.area, DockEvent, (_, event, _) -> if (event.match(LayoutChanged)) changedB++).detach();

        // Beta is displayed in A and has the focus there
        a.cx.update((window, cx) -> {
            a.area.update(cx, (area, acx) -> area.selectPanel(id('beta'), window, acx));
            focusOf('beta').focus(window, cx);
        });
        settle();
        assertEquals('alpha [beta] | [gamma]', centre(a.area));
        assertTrue(focusOf('beta').isFocused(a.cx.window));
        log.resize(0);
        changedA = 0;
        changedB = 0;

        // To the group of B, as its displayed tab
        final view = areaA.panel(id('beta'));
        final groupB = areaB.groupNodes(DockPlacement.Center)[0];
        var moved = b.cx.update((window, cx) -> b.area.update(cx, (area, acx) ->
            area.takePanelFrom(a.area, a.cx.window, id('beta'), InsertTarget.Tabs(groupB, null, true), window, acx)));
        settle();
        assertTrue(moved);
        // The same view, in the other area only
        assertTrue(areaA.panel(id('beta')) == null);
        assertTrue(areaB.panel(id('beta')) == view);
        assertTrue(areaA.placementOf(id('beta')) == null);
        // The group it left displays its other tab, the one it joined displays it
        assertEquals('[alpha] | [gamma]', centre(a.area));
        assertEquals('delta [beta]', centre(b.area));
        // It was told of its new group with its new window, never that it was removed. Displayed
        // there and displayed here: not activated again. The tabs around it are told, each with
        // the window it is in.
        final told = log.copy();
        told.sort(Reflect.compare);
        assertEquals('alpha active true A, beta added B, delta active false B', told.join(', '));
        log.resize(0);
        // The focus follows it, and the window it left gives its focus to the tab that took its place
        assertTrue(focusOf('beta').isFocused(b.cx.window));
        assertTrue(focusOf('alpha').isFocused(a.cx.window));
        assertFalse(focusOf('beta').isFocused(a.cx.window));
        // Both areas say their layout changed
        assertEquals(1, changedA);
        assertEquals(1, changedB);

        // The last panel of a group, to a split of the other area: its group goes away
        moved = b.cx.update((window, cx) -> b.area.update(cx, (area, acx) ->
            area.takePanelFrom(a.area, a.cx.window, id('gamma'), InsertTarget.Split(groupB, Placement.Right, null), window, acx)));
        settle();
        assertTrue(moved);
        assertEquals('[alpha]', centre(a.area));
        assertEquals(1, areaA.groupNodes(DockPlacement.Center).length);
        assertEquals('delta [beta] | [gamma]', centre(b.area));
        // Gamma was displayed and still is; it did not have the focus and does not take it
        assertEquals('gamma added B', drain());
        assertTrue(focusOf('beta').isFocused(b.cx.window));

        // The drop policy of the area that takes the panel is asked
        final asked:Array<String> = [];
        areaA.setDropPolicy((panel, placement, cx) -> {
            asked.push('${panel.panelName(cx)} $placement');
            return panel.panelName(cx) != 'delta';
        });
        final groupA = areaA.groupNodes(DockPlacement.Center)[0];
        changedA = 0;
        changedB = 0;
        moved = a.cx.update((window, cx) -> a.area.update(cx, (area, acx) ->
            area.takePanelFrom(b.area, b.cx.window, id('delta'), InsertTarget.Tabs(groupA, null, true), window, acx)));
        settle();
        assertFalse(moved);
        assertEquals('delta ${DockPlacement.Center}', asked.join(','));
        assertEquals('delta [beta] | [gamma]', centre(b.area));
        assertEquals('[alpha]', centre(a.area));
        assertEquals(0, changedA + changedB);
        assertEquals('', drain());

        // A target that is not of the area takes nothing, and leaves the other area as it was
        moved = a.cx.update((window, cx) -> a.area.update(cx, (area, acx) ->
            area.takePanelFrom(b.area, b.cx.window, id('gamma'), InsertTarget.Tabs(groupB, null, true), window, acx)));
        assertFalse(moved);
        assertTrue(areaB.panel(id('gamma')) != null);

        // Into a region: a dock that does not exist yet is made for it
        moved = a.cx.update((window, cx) -> a.area.update(cx, (area, acx) ->
            area.takePanelFromInto(b.area, b.cx.window, id('gamma'), DockPlacement.Left, null, window, acx)));
        settle();
        assertTrue(moved);
        assertEquals(DockPlacement.Left, areaA.placementOf(id('gamma')));
        assertEquals('delta [beta]', centre(b.area));
        assertEquals('gamma added A', drain());

        // Back, not displayed: it is told so with the window it arrives in
        moved = a.cx.update((window, cx) -> a.area.update(cx, (area, acx) ->
            area.takePanelFrom(b.area, b.cx.window, id('beta'), InsertTarget.Tabs(groupA, 0, false), window, acx)));
        settle();
        assertTrue(moved);
        assertEquals('beta [alpha]', centre(a.area));
        final back = log.copy();
        back.sort(Reflect.compare);
        assertEquals('beta active false A, beta added A, delta active true B', back.join(', '));
        // Nobody was ever told it was removed
        log.resize(0);
    }

    function testAPanelThatFilledItsAreaDoesNotFillTheOtherOne() {
        final a = areaWindow('A', (area, _, window, cx) -> area.update(cx, (area, acx) -> {
            final left = DockLayout.tabs().panelView(make('alpha'), cx).panelView(make('beta'), cx);
            final right = DockLayout.tabs().panelView(make('gamma'), cx);
            area.setCenter(DockLayout.hSplit().child(left, null).child(right, null), window, acx);
        }));
        final b = areaWindow('B', (area, _, window, cx) -> area.update(cx, (area, acx) -> {
            area.setCenter(DockLayout.tabs().panelView(make('delta'), cx), window, acx);
        }));
        final areaA:DockArea = a.area;
        final areaB:DockArea = b.area;
        // The group of alpha and beta fills A, alpha displayed
        final zoomedGroup = areaA.groupOf(id('alpha'));
        a.cx.update((window, cx) -> a.area.update(cx, (area, acx) -> area.setZoomedIn(zoomedGroup, window, acx)));
        settle();
        assertTrue(areaA.isZoomed());
        assertTrue(log.contains('alpha zoomed true A'));
        log.resize(0);

        final groupB = areaB.groupNodes(DockPlacement.Center)[0];
        final moved = b.cx.update((window, cx) -> b.area.update(cx, (area, acx) ->
            area.takePanelFrom(a.area, a.cx.window, id('alpha'), InsertTarget.Tabs(groupB, null, true), window, acx)));
        settle();
        assertTrue(moved);
        // It is told it fills nothing any more, with the window it arrived in; B is not zoomed
        assertTrue(log.contains('alpha zoomed false B'), log.join(', '));
        assertFalse(areaB.isZoomed());
        // Its group in A still holds beta and still fills the area
        assertTrue(areaA.isZoomed());
        assertEquals('[beta] | [gamma]', centre(a.area));

        // The last panel of the group that fills the area: the group goes away, and the zoom with it
        final again = b.cx.update((window, cx) -> b.area.update(cx, (area, acx) ->
            area.takePanelFrom(a.area, a.cx.window, id('beta'), InsertTarget.Tabs(groupB, null, false), window, acx)));
        settle();
        assertTrue(again);
        assertFalse(areaA.isZoomed());
        assertEquals('[gamma]', centre(a.area));
        assertFalse(log.join(',').indexOf('removed') != -1);
    }

/// KIT-063

    function testAPanelMovesToAWindowOfItsOwnAndBack() {
        openFamily();
        final main:DockArea = mainArea;
        final windows = family.read(app);
        final view = main.panel(id('beta'));
        assertTrue(windows.canMoveToNewWindow(id('beta'), app));
        assertFalse(windows.canMoveToMainWindow(id('beta'), app));

        final window = toNewWindow('beta', rect(100, 80, 500, 300));
        assertTrue(window != null);
        assertEquals(1, fakes.length);
        assertEquals(2, app.windows().length);
        assertEquals(1, windows.windows().length);
        // The window is where it was asked, with the size of its platform window
        assertEquals('100,80 500x300', show(window.window.bounds()));
        assertEquals('500x300', '${window.window.viewportSize().width}x${window.window.viewportSize().height}');
        // The same view, in the area of the window, and told so with that window
        final aux:DockArea = window.area;
        assertTrue(aux.panel(id('beta')) == view);
        assertTrue(main.panel(id('beta')) == null);
        assertEquals('[alpha] | [gamma]', centre(mainArea));
        assertEquals('[beta]', centre(window.area));
        assertTrue(log.contains('beta added w1'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertTrue(windows.windowOf(id('beta'), app) == window.window);
        assertTrue(windows.areaOf(id('beta'), app).entityId() == window.area.entityId());
        assertTrue(windows.dockWindowOf(window.window) == window);
        // Titled after its panel, focus in it
        assertEquals('beta', fakes[0].titleValue);
        assertEquals('beta', window.title());
        assertTrue(focusOf('beta').isFocused(window.window));
        assertEquals('title w1 beta, opened w1', drainEvents());
        // The area of the window draws as the main one: what was set, and what is set later
        final shared = mainSkin.shared.followers[0];
        assertTrue(shared.closeButtonVisible);
        assertEquals(PanelStyle.TabBar, shared.panelStyle());
        assertFalse(shared.closeOnMiddleClick);
        mainCx.update((_, cx) -> {
            mainSkin.setCloseOnMiddleClick(true, cx);
            mainSkin.setTabMenu((_, _) -> null, cx);
        });
        assertTrue(shared.closeOnMiddleClick);
        assertTrue(shared.tabMenu != null);
        // Its last panel can leave it, the main area keeps its own rule
        assertTrue(aux.isCenterEmptiable());
        assertFalse(main.isCenterEmptiable());
        // Alone in its window, it has no other window to go to
        assertFalse(windows.canMoveToNewWindow(id('beta'), app));
        assertTrue(windows.canMoveToMainWindow(id('beta'), app));
        assertTrue(toNewWindow('beta', rect(140, 90, 500, 300)) == window);
        assertEquals('140,90 500x300', show(window.window.bounds()));
        assertEquals(1, fakes.length);

        // The active area of the family is the one of the window that was active last
        assertTrue(windows.activeArea().entityId() == mainArea.entityId());
        assertEquals('alpha', windows.activePanel(app).panelName(app));
        fakes[0].focus();
        settle();
        assertTrue(windows.activeArea().entityId() == window.area.entityId());
        assertTrue(windows.activeWindow() == window.window);
        assertEquals('beta', windows.activePanel(app).panelName(app));
        assertEquals('active', drainEvents());
        fakes[0].blur();
        mainCx.update((window, _) -> window.setActive(true));
        settle();
        assertTrue(windows.activeArea().entityId() == mainArea.entityId());
        assertEquals('active', drainEvents());
        // In the main area, the panel of the group that has the focus
        mainCx.update((window, cx) -> focusOf('gamma').focus(window, cx));
        settle();
        assertEquals('gamma', windows.activePanel(app).panelName(app));
        log.resize(0);

        // Back to the group it left, at the place it had there, and its window closes
        assertTrue(toMain('beta'));
        assertTrue(main.panel(id('beta')) == view);
        assertEquals('alpha [beta] | [gamma]', centre(mainArea));
        assertTrue(log.contains('beta added main'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertEquals(0, windows.windows().length);
        assertEquals(1, app.windows().length);
        assertEquals(1, fakes[0].closeCalls);
        assertFalse(window.isOpen());
        assertEquals('closed w1', drainEvents());
        assertFalse(toMain('beta'));

        // A panel whose group went away with it comes back to the region it left
        final second = toNewWindow('gamma');
        assertEquals('alpha [beta]', centre(mainArea));
        assertEquals('640x480', '${second.window.viewportSize().width}x${second.window.viewportSize().height}');
        assertTrue(toMain('gamma'));
        assertEquals('alpha beta [gamma]', centre(mainArea));
        final third = toNewWindow('side');
        assertTrue(main.placementOf(id('side')) == null);
        assertTrue(toMain('side'));
        assertEquals(DockPlacement.Left, main.placementOf(id('side')));
        assertEquals(1, app.windows().length);
        assertEquals(3, fakes.length);
    }

    function testTheApplicationSaysWhereAPanelComesBack() {
        final asked:Array<String> = [];
        openFamily(MoveToMain, (panel, main, cx) -> {
            asked.push(panel.panelName(cx));
            // Beside the first group of the centre, on its left
            return InsertTarget.Split(main.groupNodes(DockPlacement.Center)[0], Placement.Left, null);
        });
        // Its group is still there: the application is not asked
        toNewWindow('beta');
        assertTrue(toMain('beta'));
        assertEquals('', asked.join(','));
        // Its group went away with it
        toNewWindow('gamma');
        assertTrue(toMain('gamma'));
        assertEquals('gamma', asked.join(','));
        assertEquals('[gamma] | alpha [beta]', centre(mainArea));
    }

    function testAWindowClosesWhenItsLastPanelLeavesOrIsClosed() {
        openFamily();
        final windows = family.read(app);
        final first = toNewWindow('beta', rect(100, 80, 500, 300));
        // A second panel joins it, beside the first
        final aux:DockArea = first.area;
        assertTrue(toWindow('gamma', first, InsertTarget.Split(aux.groupNodes(DockPlacement.Center)[0], Placement.Right, null)));
        assertEquals('[beta] | [gamma]', centre(first.area));
        assertEquals('[alpha]', centre(mainArea));
        assertTrue(log.contains('gamma added w1'));
        drainEvents();

        // One of the two is closed from its tab: the window stays, the panel is told with its window
        final group = aux.groups.get(aux.groupOf(id('gamma')).asU64()).entity;
        mainCx.update((_, cx) -> group.update(cx, (group, gcx) -> group.closePanel(id('gamma'), gcx)));
        settle();
        assertTrue(log.contains('gamma removed w1'));
        assertEquals('[beta]', centre(first.area));
        assertEquals(1, windows.windows().length);
        assertEquals('', drainEvents());
        // The other one too: the window closes by itself
        mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.closePanel(id('beta'), wcx)));
        settle();
        assertTrue(log.contains('beta removed w1'));
        assertEquals(0, windows.windows().length);
        assertEquals(1, app.windows().length);
        assertEquals(1, fakes[0].closeCalls);
        assertEquals('closed w1', drainEvents());
    }

    function testAPanelGoesFromAWindowToAnother() {
        openFamily();
        final windows = family.read(app);
        final first = toNewWindow('beta');
        final second = toNewWindow('gamma');
        assertEquals(2, windows.windows().length);
        drainEvents();
        log.resize(0);
        assertTrue(toWindow('beta', second));
        assertEquals('gamma [beta]', centre(second.area));
        assertEquals('beta added w2', [for (line in log) if (line.indexOf('active') == -1) line].join(', '));
        assertEquals(1, windows.windows().length);
        assertTrue(windows.windows()[0] == second);
        assertEquals(2, app.windows().length);
        assertEquals(1, fakes[0].closeCalls);
        assertEquals(0, fakes[1].closeCalls);
        assertEquals('closed w1, title w2 beta', drainEvents());
        // It still comes back to the group of the main area it left first
        assertTrue(toMain('beta'));
        assertEquals('alpha [beta]', centre(mainArea));
        // `movePanel` goes to any area of the family, a window from the main area included
        final main:DockArea = mainArea;
        final aux:DockArea = second.area;
        final moved = mainCx.update((_, cx) -> family.update(cx, (windows, wcx) ->
            windows.movePanel(id('side'), second.area, InsertTarget.Tabs(aux.groupNodes(DockPlacement.Center)[0], 0, false), wcx)));
        settle();
        assertTrue(moved);
        assertEquals('side [gamma]', centre(second.area));
        assertTrue(toMain('side'));
        assertEquals(DockPlacement.Left, main.placementOf(id('side')));
    }

    function testTheUserClosesAWindowAndItsPanelsComeBack() {
        openFamily();
        final main:DockArea = mainArea;
        final windows = family.read(app);
        final window = toNewWindow('beta');
        toWindow('gamma', window);
        final asked:Array<String> = [];
        var refuse:Null<String> = 'gamma';
        main.setCloseHandler((panel, window, cx) -> {
            asked.push('${panel.panelName(cx)} ${labels.get(window.id)}');
            return panel.panelName(cx) != refuse;
        });
        log.resize(0);
        drainEvents();

        // Its panels go back to the main area, they are not closed: the
        // close handler is not asked, even one that would keep a panel (KIT-067)
        assertTrue(fakes[0].requestClose());
        settle();
        assertEquals('', asked.join(','));
        assertEquals('alpha beta [gamma]', centre(mainArea));
        assertTrue(main.panel(id('beta')) != null && main.panel(id('gamma')) != null);
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertTrue(log.contains('beta added main'));
        assertTrue(log.contains('gamma added main'));
        assertEquals(0, windows.windows().length);
        assertEquals(1, app.windows().length);
        assertEquals('closed w1', drainEvents());
        refuse = null;

        // A window that goes away without asking does not take its panels along
        final gone = toNewWindow('beta');
        log.resize(0);
        gone.window.platformWindowClosed();
        settle();
        assertTrue(main.panel(id('beta')) != null);
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertEquals(0, windows.windows().length);
    }

    function testTheUserClosesAWindowAndItsPanelsCloseWhenTheApplicationSaysSo() {
        openFamily(ClosePanels);
        final main:DockArea = mainArea;
        final windows = family.read(app);
        final window = toNewWindow('beta');
        toWindow('gamma', window);
        var refuse:Null<String> = 'gamma';
        final asked:Array<String> = [];
        main.setCloseHandler((panel, window, cx) -> {
            asked.push('${panel.panelName(cx)} ${labels.get(window.id)}');
            return panel.panelName(cx) != refuse;
        });
        log.resize(0);

        // The panel the handler lets go is closed, the other one keeps the window
        assertFalse(fakes[0].requestClose());
        settle();
        // (panels that are really closing are asked for)
        assertEquals('beta w1,gamma w1', asked.join(','));
        assertTrue(log.contains('beta removed w1'));
        assertEquals('[gamma]', centre(window.area));
        assertEquals(1, windows.windows().length);
        assertTrue(main.panel(id('beta')) == null);

        refuse = null;
        assertTrue(fakes[0].requestClose());
        settle();
        assertTrue(log.contains('gamma removed w1'));
        assertEquals(0, windows.windows().length);
        assertEquals(1, app.windows().length);
        assertEquals('[alpha]', centre(mainArea));
    }

    function testTheWindowsCloseWithTheMainWindow() {
        openFamily();
        toNewWindow('beta');
        toNewWindow('gamma');
        assertEquals(3, app.windows().length);
        mainCx.window.destroy();
        ceramic.App.app.flushImmediate();
        dispatcher.runUntilParked();
        assertEquals(0, app.windows().length);
        assertEquals(1, fakes[0].closeCalls);
        assertEquals(1, fakes[1].closeCalls);
        assertEquals(0, family.read(app).windows().length);
    }

    function testALayoutIsWrittenAndReadWithItsWindows() {
        openFamily();
        final windows = family.read(app);
        final first = toNewWindow('beta', rect(100, 80, 500, 300));
        final aux:DockArea = first.area;
        toWindow('gamma', first, InsertTarget.Split(aux.groupNodes(DockPlacement.Center)[0], Placement.Right, null));
        toNewWindow('side', rect(700, 100, 300, 200));
        assertEquals('[alpha]', centre(mainArea));

        final state = windows.dump(app);
        assertEquals(2, state.windows.length);
        assertEquals('100,80 500x300', show(state.windows[0].bounds));
        assertEquals(0, state.windows[0].display);
        assertEquals('700,100 300x200', show(state.windows[1].bounds));
        assertEquals('center,center', state.windows[0].origins.join(','));
        assertEquals('left', state.windows[1].origins.join(','));
        // Through its JSON and back
        final json = state.toJson();
        final read = DockWindowsState.fromJson(json);
        assertTrue(read.equals(state));
        assertEquals(json, read.toJson());
        // What a lone area wrote is a family with no window
        final lone = DockWindowsState.fromJson(mainArea.read(app).dump(app).toJson());
        assertEquals(0, lone.windows.length);
        assertTrue(lone.main.equals(state.main));

        // Loading closes the windows there were and opens those of the layout again
        final before = [for (name in ['alpha', 'beta', 'gamma', 'side']) id(name).asU64()];
        log.resize(0);
        drainEvents();
        mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.load(read, wcx)));
        settle();
        for (name in ['alpha', 'beta', 'gamma', 'side']) {
            // The panels of the old layout were told, each with the window it was in; new ones were built
            assertTrue(log.contains('$name removed ${name == 'alpha' ? 'main' : (name == 'side' ? 'w2' : 'w1')}'), name);
            assertFalse(before.contains(id(name).asU64()), name);
        }
        assertEquals(4, fakes.length);
        assertEquals(1, fakes[0].closeCalls);
        assertEquals(1, fakes[1].closeCalls);
        assertEquals(3, app.windows().length);
        final opened = windows.windows();
        assertEquals(2, opened.length);
        assertEquals('[alpha]', centre(mainArea));
        assertEquals('[beta] | [gamma]', centre(opened[0].area));
        assertEquals('[side]', centre(opened[1].area));
        assertEquals('100,80 500x300', show(opened[0].window.bounds()));
        assertEquals('700,100 300x200', show(opened[1].window.bounds()));
        assertEquals('beta', fakes[2].titleValue);
        assertEquals('side', fakes[3].titleValue);
        assertTrue(log.contains('beta added w3'));
        assertTrue(log.contains('side added w4'));
        final happened = drainEvents();
        assertTrue(happened.indexOf('closed w1') != -1 && happened.indexOf('closed w2') != -1, happened);
        assertTrue(happened.indexOf('opened w3') != -1 && happened.indexOf('opened w4') != -1, happened);
        // What is written now is what was read
        assertTrue(windows.dump(app).equals(state));
        // A panel of a loaded window still knows the region it came from
        final main:DockArea = mainArea;
        assertTrue(toMain('side'));
        assertEquals(DockPlacement.Left, main.placementOf(id('side')));
        assertEquals(1, windows.windows().length);
    }

    function testAWindowWhoseDisplayIsGoneComesBackOnScreen() {
        final laptop = new PlatformDisplay(0, rect(0, 0, 1280, 800), 2);
        final external = new PlatformDisplay(1, rect(1280, 0, 1920, 1080), 1);
        // On a display: where it was
        assertEquals('100,80 500x300', show(DockWindows.fitToDisplays(rect(100, 80, 500, 300), 0, [laptop, external])));
        assertEquals('1500,200 500x300', show(DockWindows.fitToDisplays(rect(1500, 200, 500, 300), 1, [laptop, external])));
        // Enough of it shows to be caught: where it was
        assertEquals('1100,700 500x300', show(DockWindows.fitToDisplays(rect(1100, 700, 500, 300), 0, [laptop])));
        // Its display is gone: onto the first one, moved by the least that brings it whole inside
        assertEquals('780,200 500x300', show(DockWindows.fitToDisplays(rect(1500, 200, 500, 300), 1, [laptop])));
        assertEquals('780,500 500x300', show(DockWindows.fitToDisplays(rect(2900, 900, 500, 300), 1, [laptop])));
        // Too little of it shows, or its top is above the display
        assertEquals('780,100 500x300', show(DockWindows.fitToDisplays(rect(1200, 100, 500, 300), 0, [laptop])));
        assertEquals('100,0 500x300', show(DockWindows.fitToDisplays(rect(100, -200, 500, 300), 0, [laptop])));
        // Its display is still there by its id: onto that one rather than the first
        assertEquals('2700,780 500x300', show(DockWindows.fitToDisplays(rect(5000, 2000, 500, 300), 1, [laptop, external])));
        // Larger than the display: no larger than it
        assertEquals('0,0 1280x800', show(DockWindows.fitToDisplays(rect(3000, 0, 2000, 1500), 1, [laptop])));
        // The platform tells no display: unchanged
        assertEquals('5000,2000 500x300', show(DockWindows.fitToDisplays(rect(5000, 2000, 500, 300), 1, [])));

        // A layout saved with a window on a second display, loaded with one display only
        openFamily();
        displays = [laptop, external];
        toNewWindow('beta', rect(1500, 200, 500, 300));
        final state = family.read(app).dump(app);
        assertEquals(1, state.windows[0].display);
        displays = [laptop];
        mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.load(state, wcx)));
        settle();
        final opened = family.read(app).windows();
        assertEquals(1, opened.length);
        assertEquals('780,200 500x300', show(opened[0].window.bounds()));
        assertEquals('[beta]', centre(opened[0].area));
    }

    function testALayoutWithWindowsIsReadWhereNoWindowCanBeOpened() {
        openFamily();
        final windows = family.read(app);
        final first = toNewWindow('beta', rect(100, 80, 500, 300));
        toWindow('gamma', first);
        toNewWindow('side', rect(700, 100, 300, 200));
        final state = windows.dump(app);
        assertEquals(2, state.windows.length);

        supported = false;
        assertFalse(windows.canOpenWindows(app));
        mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.load(state, wcx)));
        settle();
        // No window was opened, and no panel is lost: each is in the main area, in the region it came from
        assertEquals(2, fakes.length);
        assertEquals(1, app.windows().length);
        assertEquals(0, windows.windows().length);
        final main:DockArea = mainArea;
        assertEquals('alpha beta [gamma]', centre(mainArea));
        for (name in ['alpha', 'beta', 'gamma']) assertEquals(DockPlacement.Center, main.placementOf(id(name)), name);
        assertEquals(DockPlacement.Left, main.placementOf(id('side')));
        assertEquals(4, main.panelIds().length);
        // And nothing moves to a window
        assertTrue(toNewWindow('beta') == null);
        assertFalse(windows.canMoveToNewWindow(id('beta'), app));
        assertEquals(1, app.windows().length);
    }

/// KIT-066

    /** The bounds of the tab at `ix` of the leftmost group of `window`. */
    function tabIn(window:Window, ix:Int):Bounds {
        final found = DockDebugBounds.all(window, '${TabGroupSkin.TAB_SELECTOR}-$ix');
        found.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        return found[0];
    }

    function groupOf(area:Entity<DockArea>, name:String):TabGroup {
        final live:DockArea = area;
        return live.groups.get(live.groupOf(id(name)).asU64()).entity.read(app);
    }

    /** A move as the system reports it: to the window the button went down in, wherever the pointer is. */
    function systemMove(window:Window, position:Point):Void {
        if (!glaze.WindowDrag.mouseMove(window, position, Left))
            window.dispatchEvent(new glaze.MouseMoveEvent(position, Left, glaze.Modifiers.none()));
    }

    function systemUp(window:Window, position:Point):Void {
        if (!glaze.WindowDrag.mouseUp(window, Left, position))
            window.dispatchEvent(new glaze.MouseUpEvent(Left, position, glaze.Modifiers.none(), 1));
    }

    /**
     * Press at `start` of `from` and drag to `to` of the desktop, in steps.
     * The button stays down without `release`: `releaseAt` ends the drag.
     */
    function dragOnDesktop(from:Window, start:Point, to:Point, release:Bool = true):Void {
        final origin = desktop.originOf(from);
        from.dispatchEvent(new glaze.MouseMoveEvent(start, null, glaze.Modifiers.none()));
        from.dispatchEvent(new glaze.MouseDownEvent(Left, start, glaze.Modifiers.none(), 1, false));
        final fromX = origin.x + start.x;
        final fromY = origin.y + start.y;
        for (step in 1...9) {
            final fraction = step / 8;
            systemMove(from, new Point(fromX + (to.x - fromX) * fraction - origin.x, fromY + (to.y - fromY) * fraction - origin.y));
            settle();
        }
        if (release) releaseAt(from, to);
    }

    function releaseAt(from:Window, to:Point):Void {
        final origin = desktop.originOf(from);
        systemUp(from, new Point(to.x - origin.x, to.y - origin.y));
        settle();
    }

    /** `position` of `window` on the desktop. */
    function onDesktop(window:Window, position:Point):Point {
        final origin = desktop.originOf(window);
        return new Point(origin.x + position.x, origin.y + position.y);
    }

    function testATabIsDraggedFromWindowToWindow() {
        openFamily();
        final windows = family.read(app);
        final w1 = toNewWindow('beta', rect(1100, 100, 500, 300));
        mainCx.window.viewCachingDisabled = true;
        w1.window.viewCachingDisabled = true;
        settle();
        log.resize(0);
        drainEvents();
        assertEquals('[alpha] | [gamma]', centre(mainArea));
        assertEquals('[beta]', centre(w1.area));

        // The tab of gamma, held over the middle of the group of the other window
        final gammaTab = DockDebugBounds.all(mainCx.window, '${TabGroupSkin.TAB_SELECTOR}-0');
        gammaTab.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        final from = gammaTab[gammaTab.length - 1].center();
        final betaGroup = groupOf(w1.area, 'beta');
        dragOnDesktop(mainCx.window, from, onDesktop(w1.window, betaGroup.contentBounds.center()), false);
        final drag = app.activeDrag;
        assertTrue(drag != null && drag.mayLeaveWindow);
        assertTrue(drag.window == w1.window, 'the other window has the drag');
        // It shows where the panel would land, and the window the tab left shows nothing
        assertTrue(groupOf(w1.area, 'beta').dropIndicator != null);
        assertTrue(groupOf(w1.area, 'beta').dropIndicator.placement() == null);
        assertTrue(groupOf(mainArea, 'alpha').dropIndicator == null);
        assertTrue(groupOf(mainArea, 'gamma').dropIndicator == null);
        // (the pointer crossed the desktop between the two windows: the window that showed the drag there is hidden)
        assertEquals(1, desktop.dragWindows.length);
        assertFalse(desktop.dragWindows[0].visible);
        // Released: the panel is a tab of that group, the same view
        final view = panels.get('gamma');
        releaseAt(mainCx.window, onDesktop(w1.window, betaGroup.contentBounds.center()));
        assertFalse(app.hasActiveDrag());
        assertEquals('[alpha]', centre(mainArea));
        assertEquals('beta [gamma]', centre(w1.area));
        assertTrue(panels.get('gamma') == view);
        assertTrue(log.contains('gamma added w1'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertTrue(focusOf('gamma').isFocused(w1.window), 'the dropped panel has the focus of its new window');
        assertEquals(1, windows.windows().length);
        assertEquals('title w1 gamma', drainEvents());
        assertTrue(desktop.dragWindows[0].window.isDestroyed());
        assertTrue(groupOf(w1.area, 'beta').dropIndicator == null);
        log.resize(0);

        // Back to the main window, on the left edge of the group of alpha: a split
        final alphaGroup = groupOf(mainArea, 'alpha');
        final leftEdge = new Point(alphaGroup.contentBounds.left() + 10, alphaGroup.contentBounds.center().y);
        dragOnDesktop(w1.window, tabIn(w1.window, 1).center(), onDesktop(mainCx.window, leftEdge), false);
        assertTrue(app.activeDrag.window == mainCx.window);
        assertTrue(groupOf(mainArea, 'alpha').dropIndicator != null);
        assertTrue(groupOf(mainArea, 'alpha').dropIndicator.placement() == Placement.Left);
        assertTrue(groupOf(w1.area, 'beta').dropIndicator == null);
        releaseAt(w1.window, onDesktop(mainCx.window, leftEdge));
        assertEquals('[gamma] | [alpha]', centre(mainArea));
        assertEquals('[beta]', centre(w1.area));
        assertTrue(log.contains('gamma added main'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        log.resize(0);
        drainEvents();

        // The last tab of the window, dropped on a tab of the main window: it takes its place, and its window closes
        final alphaTab = DockDebugBounds.all(mainCx.window, '${TabGroupSkin.TAB_SELECTOR}-0');
        alphaTab.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        final onAlphaTab = onDesktop(mainCx.window, alphaTab[alphaTab.length - 1].center());
        dragOnDesktop(w1.window, tabIn(w1.window, 0).center(), onAlphaTab);
        assertEquals('[gamma] | [beta] alpha', centre(mainArea));
        assertEquals(0, windows.windows().length);
        assertEquals('closed w1', drainEvents());
        assertTrue(log.contains('beta added main'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertEquals(1, app.windows().length);
    }

    function testATabReleasedOverNoWindowGetsAWindowAtThePointer() {
        openFamily();
        final windows = family.read(app);
        mainCx.window.viewCachingDisabled = true;
        settle();
        final main:DockArea = mainArea;
        drainEvents();
        log.resize(0);

        // The tab of beta, held over the desktop: a small window shows it
        final tabBounds = tab(mainCx, 1);
        final from = tabBounds.center();
        dragOnDesktop(mainCx.window, from, new Point(1200, 500), false);
        final drag = app.activeDrag;
        assertTrue(drag.window == null);
        assertEquals(1, desktop.dragWindows.length);
        assertTrue(desktop.dragWindows[0].visible);
        final payload:glaze.kit.base.dock.DragPanel = drag.value;
        final offset = payload.dragOffset();
        // (the preview hangs below and to the right of the pointer, KIT-104)
        assertEquals('${Math.fround(1200 - drag.cursorOffset.x)},${Math.fround(500 - drag.cursorOffset.y)}', '${desktop.dragWindows[0].x},${desktop.dragWindows[0].y}');
        assertEquals('-12,-12', drag.cursorOffset.x + ',' + drag.cursorOffset.y);
        assertEquals(0, windows.windows().length);

        // Released: a window of the family at the pointer, the tab where it was grabbed
        releaseAt(mainCx.window, new Point(1200, 500));
        assertFalse(app.hasActiveDrag());
        assertTrue(desktop.dragWindows[0].window.isDestroyed());
        assertEquals(1, windows.windows().length);
        final w1 = windows.windows()[0];
        assertEquals('${Math.fround(1200 - offset.x)},${Math.fround(500 - offset.y)} 640x480', show(w1.window.bounds()));
        assertEquals('[beta]', centre(w1.area));
        assertEquals('[alpha] | [gamma]', centre(mainArea));
        assertTrue(log.contains('beta added w1'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        // The area the tab left reported the end of the drag, in the coordinates of its window
        assertEquals('drag beta main 1100,400, title w1 beta, opened w1', drainEvents());
        w1.window.viewCachingDisabled = true;
        settle();

        // Near the corner of the display: the window is kept whole on it
        final gammaTabs = DockDebugBounds.all(mainCx.window, '${TabGroupSkin.TAB_SELECTOR}-0');
        gammaTabs.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        dragOnDesktop(mainCx.window, gammaTabs[gammaTabs.length - 1].center(), new Point(1900, 1000));
        assertEquals(2, windows.windows().length);
        final w2 = windows.windows()[1];
        assertEquals('1280,600 640x480', show(w2.window.bounds()));
        assertEquals('[gamma]', centre(w2.area));
        drainEvents();

        // A tab alone in its window, released over nothing: its window goes to the pointer
        dragOnDesktop(w1.window, tabIn(w1.window, 0).center(), new Point(300, 800), false);
        final aloneOffset = (app.activeDrag.value : glaze.kit.base.dock.DragPanel).dragOffset();
        releaseAt(w1.window, new Point(300, 800));
        assertEquals(2, windows.windows().length);
        assertEquals('[beta]', centre(w1.area));
        assertEquals('${Math.fround(300 - aloneOffset.x)},600 640x480', show(w1.window.bounds()));
    }

    function testATabOfAZoomedWindowReleasedOverNoWindowIsUnderThePointer() {
        openFamily();
        final windows = family.read(app);
        mainCx.window.setZoom(1.25);
        mainCx.window.viewCachingDisabled = true;
        settle();
        drainEvents();

        // Where the tab was grabbed is in the units of its window: a quarter more on the desktop
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), new Point(1200, 700), false);
        final drag = app.activeDrag;
        assertTrue(drag != null && drag.window == null);
        final offset = (drag.value : glaze.kit.base.dock.DragPanel).dragOffset();
        assertTrue(offset.x > 0 && offset.y > 0);
        assertEquals(1, desktop.dragWindows.length);
        assertEquals(1.25, desktop.dragWindows[0].window.zoom());
        final cursor = drag.cursorOffset;
        assertEquals('${Math.fround(1200 - cursor.x * 1.25)},${Math.fround(700 - cursor.y * 1.25)}', '${desktop.dragWindows[0].x},${desktop.dragWindows[0].y}');
        releaseAt(mainCx.window, new Point(1200, 700));
        assertEquals(1, windows.windows().length);
        final w1 = windows.windows()[0];
        assertEquals('${Math.fround(1200 - offset.x * 1.25)},${Math.fround(700 - offset.y * 1.25)} 640x480', show(w1.window.bounds()));
    }

    function testTheApplicationRefusesAWindowForATab() {
        canDragOut = (panel, cx) -> panel.panelName(cx) != 'beta';
        openFamily();
        final windows = family.read(app);
        mainCx.window.viewCachingDisabled = true;
        settle();
        drainEvents();

        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), new Point(1200, 500));
        assertFalse(app.hasActiveDrag());
        assertEquals(0, windows.windows().length);
        assertEquals('[alpha] beta | [gamma]', centre(mainArea));
        // (the end of the drag is still told)
        assertEquals('drag beta main 1100,400', drainEvents());
        assertEquals(1, app.windows().length);

        // It still goes to another window of the family
        final w1 = toNewWindow('gamma', rect(1100, 100, 500, 300));
        w1.window.viewCachingDisabled = true;
        settle();
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), onDesktop(w1.window, groupOf(w1.area, 'gamma').contentBounds.center()));
        assertEquals('gamma [beta]', centre(w1.area));
    }

    function testATabReleasedWhereNothingChangesStaysWhereItWas() {
        openFamily();
        final windows = family.read(app);
        final w1 = toNewWindow('gamma', rect(1100, 100, 500, 300));
        mainCx.window.viewCachingDisabled = true;
        w1.window.viewCachingDisabled = true;
        settle();
        drainEvents();
        log.resize(0);

        // Out of the window and back over its own group
        final from = tab(mainCx, 1).center();
        dragOnDesktop(mainCx.window, from, new Point(1200, 700), false);
        assertTrue(app.activeDrag.window == null);
        assertTrue(desktop.dragWindows[0].visible);
        final home = onDesktop(mainCx.window, groupOf(mainArea, 'alpha').contentBounds.center());
        systemMove(mainCx.window, groupOf(mainArea, 'alpha').contentBounds.center());
        settle();
        assertTrue(app.activeDrag.window == mainCx.window);
        assertFalse(desktop.dragWindows[0].visible, 'the window of the drag is hidden over a window of the app');
        releaseAt(mainCx.window, home);
        assertEquals('[alpha] beta', centre(mainArea));
        assertEquals(1, windows.windows().length);
        assertEquals('', drainEvents());
        assertTrue(desktop.dragWindows[0].window.isDestroyed());

        // Over a window of the family, where nothing takes panels (the margin around the dock of the main window)
        dragOnDesktop(w1.window, tabIn(w1.window, 0).center(), onDesktop(mainCx.window, new Point(450, 15)));
        assertEquals(1, windows.windows().length);
        assertEquals('[gamma]', centre(w1.area));
        assertEquals('[alpha] beta', centre(mainArea));
        assertEquals('', log.join(','));

        // Over a window of the application that is not of the family: as over none
        final strangerFake = new FakePlatformWindow(300, 200, 1);
        strangerFake.x = 200;
        strangerFake.y = 800;
        final stranger = Window.open(app, {width: 300, height: 200, autoDraw: false, active: false, bindInput: false, platformWindow: strangerFake},
            (_, cx:App) -> (cx.newEntity((_:Context<testing.InteractionScript.ScriptView>) -> new testing.InteractionScript.ScriptView((_, _) -> div().sizeFull())) : glaze.AnyView));
        desktop.order.unshift(stranger);
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), new Point(300, 900));
        assertEquals(2, windows.windows().length);
        assertEquals('[beta]', centre(windows.windows()[1].area));
        stranger.destroy();
    }

    function testAStoppedTabDragShowsNoPlaceToLand() {
        openFamily();
        final windows = family.read(app);
        final w1 = toNewWindow('gamma', rect(1100, 100, 500, 300));
        mainCx.window.viewCachingDisabled = true;
        w1.window.viewCachingDisabled = true;
        settle();
        drainEvents();

        final over = onDesktop(w1.window, groupOf(w1.area, 'gamma').contentBounds.center());
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), over, false);
        assertTrue(groupOf(w1.area, 'gamma').dropIndicator != null);
        app.update(cx -> cx.stopActiveDrag(mainCx.window));
        settle();
        assertFalse(app.hasActiveDrag());
        assertTrue(groupOf(w1.area, 'gamma').dropIndicator == null);
        releaseAt(mainCx.window, over);
        assertEquals('[gamma]', centre(w1.area));
        assertEquals('[alpha] beta', centre(mainArea));
        assertEquals(1, windows.windows().length);
        assertEquals('', drainEvents());

        // Stopped over no window: the window of the drag is gone, no window is opened
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), new Point(1200, 700), false);
        final shown = desktop.dragWindows[desktop.dragWindows.length - 1];
        assertTrue(shown.visible && !shown.window.isDestroyed());
        app.update(cx -> cx.stopActiveDrag(mainCx.window));
        settle();
        releaseAt(mainCx.window, new Point(1200, 700));
        assertTrue(shown.window.isDestroyed());
        assertEquals(1, windows.windows().length);
        assertEquals(2, app.windows().length);
        assertEquals('', drainEvents());
    }

    /**
     * Every panel of the centre of the main window is in another window:
     * a tab dragged back over the empty centre lands there.
     */
    function emptyCentreTakesATab(placeholder:Bool):Void {
        openFamily();
        final windows = family.read(app);
        final live:DockArea = mainArea;
        mainCx.update((window, cx) -> {
            if (placeholder) mainSkin.setEmptyCenter((_, _) -> div().sizeFull(), cx);
            mainArea.update(cx, (area, acx) -> area.setCenterEmptiable(true, window, acx));
        });
        final w1 = toNewWindow('alpha', rect(1100, 100, 500, 300));
        assertTrue(toWindow('beta', w1));
        assertTrue(toWindow('gamma', w1));
        mainCx.window.viewCachingDisabled = true;
        w1.window.viewCachingDisabled = true;
        settle();
        log.resize(0);
        drainEvents();
        assertTrue(live.isEmpty(DockPlacement.Center, app));
        assertEquals('', centre(mainArea));
        assertEquals(3, groupOf(w1.area, 'alpha').panels().length);

        // The middle of what the side dock leaves of the main window
        final bounds = live.boundsValue;
        final middle = new Point(bounds.right() - 150, bounds.center().y);
        final over = onDesktop(mainCx.window, middle);

        // A drag that is stopped there leaves nothing behind
        dragOnDesktop(w1.window, tabIn(w1.window, 2).center(), over, false);
        assertTrue(app.activeDrag != null && app.activeDrag.window == mainCx.window, 'the main window has the drag');
        assertTrue(live.emptyCenterIndicator != null, 'the empty centre shows where the panel would land');
        assertTrue(live.emptyCenterIndicator.placement() == null);
        app.update(cx -> cx.stopActiveDrag(w1.window));
        settle();
        assertTrue(live.emptyCenterIndicator == null);
        releaseAt(w1.window, over);
        assertEquals('', centre(mainArea));
        assertEquals('', drainEvents());

        // The panel of the side dock is refused there by the policy, and stays where it is
        live.setDropPolicy((panel, placement, cx) -> (panel.panelName(cx) == 'side') == (placement != DockPlacement.Center));
        final sideTab = DockDebugBounds.all(mainCx.window, '${TabGroupSkin.TAB_SELECTOR}-0');
        sideTab.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        if (sideTab.length > 0) {
            dragOnDesktop(mainCx.window, sideTab[0].center(), over, false);
            assertTrue(live.emptyCenterIndicator == null, 'no place to land for a panel the policy keeps out of the centre');
            releaseAt(mainCx.window, over);
            assertEquals('', centre(mainArea));
            assertTrue(live.isEmpty(DockPlacement.Center, app));
            assertEquals(1, windows.windows().length);
        }
        drainEvents();
        log.resize(0);

        // Released: the panel is in the centre of the main window, the same view, with the focus
        final view = panels.get('gamma');
        dragOnDesktop(w1.window, tabIn(w1.window, 2).center(), over, false);
        assertTrue(live.emptyCenterIndicator != null);
        releaseAt(w1.window, over);
        assertFalse(app.hasActiveDrag());
        assertEquals('[gamma]', centre(mainArea));
        assertFalse(live.isEmpty(DockPlacement.Center, app));
        assertTrue(panels.get('gamma') == view);
        assertTrue(log.contains('gamma added main'));
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertTrue(live.emptyCenterIndicator == null);
        assertEquals(2, groupOf(w1.area, 'alpha').panels().length);
        assertEquals(1, windows.windows().length);
        assertTrue(focusOf('gamma').isFocused(mainCx.window), 'the dropped panel has the focus of the main window');
    }

    function testAnEmptyCentreTakesATabOfAnotherWindow() {
        emptyCentreTakesATab(true);
    }

    function testACentreLeftBareTakesATabOfAnotherWindow() {
        emptyCentreTakesATab(false);
    }

    function testTabsStayInTheirWindowWhenTheFamilySaysSo() {
        dragOut = false;
        openFamily();
        final windows = family.read(app);
        final w1 = toNewWindow('gamma', rect(1100, 100, 500, 300));
        mainCx.window.viewCachingDisabled = true;
        w1.window.viewCachingDisabled = true;
        settle();
        drainEvents();

        final over = onDesktop(w1.window, groupOf(w1.area, 'gamma').contentBounds.center());
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), over, false);
        assertFalse(app.activeDrag.mayLeaveWindow);
        assertTrue(app.activeDrag.window == mainCx.window);
        assertTrue(groupOf(w1.area, 'gamma').dropIndicator == null);
        releaseAt(mainCx.window, over);
        assertEquals('[gamma]', centre(w1.area));
        assertEquals('[alpha] beta', centre(mainArea));
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), new Point(1200, 700));
        assertEquals(0, desktop.dragWindows.length);
        assertEquals(1, windows.windows().length);
        assertEquals('[alpha] beta', centre(mainArea));
    }

    function testWhereTheDesktopTellsNothingATabReleasedOutsideGetsAWindowWhereTheSystemPutsIt() {
        // (Wayland: neither the pointer nor the windows are placed on the desktop)
        desktop.supported = false;
        openFamily();
        final windows = family.read(app);
        mainCx.window.viewCachingDisabled = true;
        settle();
        drainEvents();

        // Released inside the window, over nothing that takes panels: reported, and nothing more
        drag(mainCx, tab(mainCx, 1).center(), new Point(450, 15));
        assertEquals('drag beta main 450,15', drainEvents());
        assertEquals(0, windows.windows().length);

        // Released outside of the window: the system still gave the release to it
        drag(mainCx, tab(mainCx, 1).center(), new Point(450, 700));
        assertEquals(0, desktop.dragWindows.length, 'no window shows the drag outside');
        assertEquals(1, windows.windows().length);
        assertEquals('[beta]', centre(windows.windows()[0].area));
        // (no bounds: the size the family gives its windows, where the system puts it)
        assertEquals('0,0 640x480', show(windows.windows()[0].window.bounds()));
        assertEquals('drag beta main 450,700, title w1 beta, opened w1', drainEvents());

        // A panel the application refuses stays
        canDragOut = (panel, cx) -> panel.panelName(cx) != 'gamma';
        final gammaTabs = DockDebugBounds.all(mainCx.window, '${TabGroupSkin.TAB_SELECTOR}-0');
        gammaTabs.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        drag(mainCx, gammaTabs[gammaTabs.length - 1].center(), new Point(450, 700));
        assertEquals(1, windows.windows().length);
    }

    function testAnAreaOutsideTheFamilyTakesNoTabOfIt() {
        openFamily();
        mainCx.window.viewCachingDisabled = true;
        settle();
        // Another dock of the application, in a window of its own
        final other = areaWindow('other', (area, _, window, cx) -> area.update(cx, (area, acx) -> {
            area.setCenter(DockLayout.tabs().panelView(make('delta'), cx), window, acx);
        }));
        other.cx.window.viewCachingDisabled = true;
        desktop.place(other.cx.window, 1100, 100);
        desktop.order.remove(other.cx.window);
        desktop.order.unshift(other.cx.window);
        settle();
        drainEvents();
        final windows = family.read(app);
        final deltaGroup = groupOf(other.area, 'delta');
        final over = onDesktop(other.cx.window, deltaGroup.contentBounds.center());
        dragOnDesktop(mainCx.window, tab(mainCx, 1).center(), over, false);
        assertTrue(app.activeDrag.window == other.cx.window);
        assertTrue(groupOf(other.area, 'delta').dropIndicator == null, 'no place to land is shown');
        releaseAt(mainCx.window, over);
        // As over no window: the tab gets a window of its own
        assertEquals('[delta]', centre(other.area));
        assertEquals(1, windows.windows().length);
        assertEquals('[beta]', centre(windows.windows()[0].area));
    }

/// KIT-064

    function tab(cx:VisualTestContext, ix:Int):Bounds {
        final found = DockDebugBounds.all(cx.window, '${TabGroupSkin.TAB_SELECTOR}-$ix');
        found.sort((a, b) -> (a.origin.x : Float) < (b.origin.x : Float) ? -1 : 1);
        return found[0];
    }

    function drag(cx:VisualTestContext, from:Point, to:Point):Void {
        cx.simulateMouseMove(from);
        cx.simulateMouseDown(from, Left);
        for (step in 1...9) {
            final fraction = step / 8;
            cx.simulateMouseMove(new Point(from.x + (to.x - from.x) * fraction, from.y + (to.y - from.y) * fraction), Left);
            settle();
        }
        cx.simulateMouseUp(to, Left);
        settle();
    }

    function testADragThatEndsOverNothingIsReported() {
        openFamily();
        // (the bounds of the tabs are recorded by the views that render, see `DockDebugBounds`)
        mainCx.window.viewCachingDisabled = true;
        settle();
        final main:DockArea = mainArea;
        final ended:Array<String> = [];
        app.subscribe(mainArea, PanelDragEnded, (_, event, cx) -> {
            ended.push('${main.panel(event.panel()).panelName(cx)} ${event.position().x},${event.position().y} ${event.source() == main.groupOf(event.panel())}');
        }).detach();

        // The tab of beta, released in the margin around the dock: nothing takes it
        final from = tab(mainCx, 1).center();
        drag(mainCx, from, new Point(450, 15));
        assertEquals('beta 450,15 true', ended.join(' / '));
        assertEquals('drag beta main 450,15', drainEvents());
        // Nothing moved
        assertEquals('[alpha] beta | [gamma]', centre(mainArea));
        ended.resize(0);

        // Released on the other group: a drop, not reported
        final gammaGroup = main.groups.get(main.groupOf(id('gamma')).asU64()).entity.read(app);
        drag(mainCx, tab(mainCx, 1).center(), gammaGroup.contentBounds.center());
        assertEquals('', ended.join(' / '));
        assertEquals('[alpha] | gamma [beta]', centre(mainArea));
        // Released on its own group, which does nothing with it: not reported either
        final alphaGroup = main.groups.get(main.groupOf(id('alpha')).asU64()).entity.read(app);
        drag(mainCx, tab(mainCx, 0).center(), alphaGroup.contentBounds.center());
        assertEquals('', ended.join(' / '));
        assertEquals('', drainEvents());
    }

    function testAPositionResolvesToAPlaceInAnAreaOfTheFamily() {
        openFamily();
        final main:DockArea = mainArea;
        final windows = family.read(app);
        final window = toNewWindow('beta', rect(100, 80, 500, 300));
        final aux:DockArea = window.area;
        final group = aux.groups.get(aux.groupOf(id('beta')).asU64()).entity.read(app);
        final content = group.contentBounds;
        assertTrue(content != null && (content.size.width : Float) > 100);

        // In the window: the middle of the group adds a tab, its edges split it, its tab bar adds a tab
        final node = aux.groupOf(id('beta'));
        function at(x:Float, y:Float):String {
            final found = windows.targetAt(window.window, new Point(x, y), app);
            if (found == null) return 'none';
            assertTrue(found.area.entityId() == window.area.entityId());
            assertTrue(found.window == window.window);
            return switch found.target {
                case Tabs(target, ix, activate): 'tabs ${target == node} $ix $activate';
                case Split(target, placement, _): 'split ${target == node} $placement';
            }
        }
        assertEquals('tabs true null true', at(content.center().x, content.center().y));
        assertEquals('split true ${Placement.Left}', at(content.left() + 10, content.center().y));
        assertEquals('split true ${Placement.Right}', at(content.right() - 10, content.center().y));
        assertEquals('split true ${Placement.Bottom}', at(content.center().x, content.bottom() - 5));
        assertEquals('tabs true null true', at(content.center().x, content.top() - 10));
        assertEquals('none', at(-5, 20));

        // In the main window, whose dock has a margin around it
        assertTrue(windows.targetAt(mainCx.window, new Point(450, 15), app) == null);
        final gammaGroup = main.groups.get(main.groupOf(id('gamma')).asU64()).entity.read(app);
        final onGamma = windows.targetAt(mainCx.window, gammaGroup.contentBounds.center(), app);
        assertTrue(onGamma != null && onGamma.area.entityId() == mainArea.entityId());
        assertTrue(onGamma.target.match(Tabs(_, null, true)));

        // What it answers is a place `movePanel` takes
        final found = windows.targetAt(window.window, new Point(content.right() - 10, content.center().y), app);
        final moved = mainCx.update((_, cx) -> family.update(cx, (windows, wcx) -> windows.movePanel(id('gamma'), found.area, found.target, wcx)));
        settle();
        assertTrue(moved);
        assertEquals('[beta] | [gamma]', centre(window.area));

        // From a position of the desktop: the window under it. The main window of the test has no
        // OS window of its own, so only the window of the family can answer.
        final desktop = windows.targetAtDesktop(new Point(100 + content.left() + 10, 80 + content.center().y), app);
        assertTrue(desktop != null && desktop.window == window.window);
        assertTrue(windows.targetAtDesktop(new Point(50, 50), app) == null);

        // An area that holds nothing takes a panel in its centre
        final empty = areaWindow('empty', (area, _, window, cx) -> area.update(cx, (area, acx) -> area.setCenterEmptiable(true, window, acx)));
        final emptyArea:DockArea = empty.area;
        final inEmpty = emptyArea.insertTargetAt(new Point(450, 300), app);
        assertTrue(inEmpty != null && inEmpty.match(Split(_, _, _)));
        final taken = empty.cx.update((target, cx) -> empty.area.update(cx, (area, acx) ->
            area.takePanelFrom(window.area, window.window, id('gamma'), inEmpty, target, acx)));
        settle();
        assertTrue(taken);
        assertEquals('[gamma]', centre(empty.area));
    }

/// KIT-065

    function testTheActionsMoveTheDisplayedPanel() {
        openFamily();
        final main:DockArea = mainArea;
        final windows = family.read(app);
        // Beta is displayed and has the focus: the action acts on it
        mainCx.update((window, cx) -> {
            mainArea.update(cx, (area, acx) -> area.selectPanel(id('beta'), window, acx));
            focusOf('beta').focus(window, cx);
        });
        settle();
        assertTrue(mainCx.update((window, cx) -> window.isActionAvailable(new MoveToNewWindow(), cx)));
        // Nothing to come back from in the main window
        assertFalse(mainCx.update((window, cx) -> window.isActionAvailable(new MoveToMainWindow(), cx)));
        mainCx.update((window, cx) -> window.dispatchAction(new MoveToNewWindow(), cx));
        settle();
        assertEquals(1, windows.windows().length);
        final window = windows.windows()[0];
        assertEquals('[beta]', centre(window.area));
        assertEquals('[alpha] | [gamma]', centre(mainArea));

        // In its window: back to the main one, and no other window to go to
        final auxWindow = window.window;
        assertTrue(app.update(cx -> auxWindow.isActionAvailable(new MoveToMainWindow(), cx)));
        assertFalse(app.update(cx -> auxWindow.isActionAvailable(new MoveToNewWindow(), cx)));
        app.update(cx -> auxWindow.dispatchAction(new MoveToMainWindow(), cx));
        settle();
        assertEquals(0, windows.windows().length);
        assertEquals('alpha [beta] | [gamma]', centre(mainArea));

        // Where no window can be opened, the action is not answered
        supported = false;
        mainCx.update((window, cx) -> mainArea.update(cx, (_, acx) -> acx.notify()));
        settle();
        assertFalse(mainCx.update((window, cx) -> window.isActionAvailable(new MoveToNewWindow(), cx)));
    }

}

class WindowsPanel extends PanelBase {

    public final name:String;

    public final focus:FocusHandle;

    final test:KitDockWindowsTest;

    function new(name:String, test:KitDockWindowsTest, cx:Context<WindowsPanel>) {
        super();
        this.name = name;
        this.test = test;
        focus = cx.focusHandle();
    }

    public static function create(name:String, test:KitDockWindowsTest, cx:App):Entity<WindowsPanel> {
        return cx.newEntity((pcx:Context<WindowsPanel>) -> new WindowsPanel(name, test, pcx));
    }

    function record(signal:String, window:Window):Void {
        test.log.push('$name $signal ${test.labels.get(window.id)}');
    }

    public function panelName():String {
        return name;
    }

    override public function tabName(cx:App):Null<String> {
        return name;
    }

    override public function title(window:Window, cx:Context<Dynamic>):IntoElement {
        return name;
    }

    override public function setActive(active:Bool, window:Window, cx:Context<Dynamic>):Void {
        record('active $active', window);
    }

    override public function setZoomed(zoomed:Bool, window:Window, cx:Context<Dynamic>):Void {
        record('zoomed $zoomed', window);
    }

    override public function onAddedTo(group:WeakEntity<TabGroup>, window:Window, cx:Context<Dynamic>):Void {
        record('added', window);
    }

    override public function onRemoved(window:Window, cx:Context<Dynamic>):Void {
        record('removed', window);
    }

    public function focusHandle(cx:App):FocusHandle {
        return focus;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return div().id(name).trackFocus(focus).sizeFull();
    }

}

private class WindowsDock extends Model implements Render {

    final area:Entity<DockArea>;

    public function new(area:Entity<DockArea>) {
        super();
        this.area = area;
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        return div().sizeFull().p(px(40.)).child(area);
    }

}

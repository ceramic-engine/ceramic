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

import glaze.Prelude.*;

/**
 * Panels that live in several OS windows: a panel moved between the areas
 * of two windows (KIT-062), the family of windows of an area (KIT-063), the
 * drag that ends over nothing (KIT-064) and the actions (KIT-065).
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

    override function setup() {
        super.setup();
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
            configure: (dockWindow, _) -> labels.set(dockWindow.window.id, 'w${dockWindow.serial}'),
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

        // The handler of the main area keeps one panel: the window stays as it is
        assertFalse(fakes[0].requestClose());
        settle();
        assertEquals('beta w1,gamma w1', asked.join(','));
        assertEquals('beta [gamma]', centre(window.area));
        assertEquals(1, windows.windows().length);
        assertEquals(2, app.windows().length);
        assertEquals('', drain());
        assertEquals('', drainEvents());

        // It lets them go: they are back in the main area, not closed
        refuse = null;
        asked.resize(0);
        assertTrue(fakes[0].requestClose());
        settle();
        assertEquals('beta w1,gamma w1', asked.join(','));
        assertEquals('alpha beta [gamma]', centre(mainArea));
        assertTrue(main.panel(id('beta')) != null && main.panel(id('gamma')) != null);
        assertFalse(log.join(',').indexOf('removed') != -1);
        assertTrue(log.contains('beta added main'));
        assertTrue(log.contains('gamma added main'));
        assertEquals(0, windows.windows().length);
        assertEquals(1, app.windows().length);
        assertEquals('closed w1', drainEvents());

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
        main.setCloseHandler((panel, _, cx) -> panel.panelName(cx) != refuse);
        log.resize(0);

        // The panel the handler lets go is closed, the other one keeps the window
        assertFalse(fakes[0].requestClose());
        settle();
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

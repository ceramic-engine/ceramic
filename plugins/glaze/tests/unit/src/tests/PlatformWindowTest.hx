package tests;

import glaze.AnyView;
import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.FocusHandle;
import glaze.GlazeInput;
import glaze.IntoElement;
import glaze.Model;
import glaze.PlatformWindow;
import glaze.Point;
import glaze.Render;
import glaze.Size;
import glaze.TestDispatcher;
import glaze.TextInputBridge;
import glaze.TextRun;
import glaze.Window;
import glaze.platform.CeramicTextSystem;
import glaze.platform.SceneRenderable;
import testing.InteractionScript.ScriptView;
import testing.TestCase;
import tests.CanvasFallbackTest.TrackedCanvas;

import glaze.Prelude.*;

/**
 * Port addition (GPUI opens an OS window for every window): a Glaze window
 * shown in an OS window of its own (`WindowOptions.nativeWindow`,
 * `PlatformWindow`), next to windows shown in the Ceramic screen.
 *
 * The headless backend cannot open OS windows, so the windows here get a
 * fake platform window (`WindowOptions.platformWindow`) that records what
 * the window asks and reports what a real one would: sizes, scale factors,
 * focus, mouse events, close requests. What needs a real OS window (the
 * texture shown, the events of the system) is checked by the two-window
 * sample on the native and Electron targets.
 */
class PlatformWindowTest extends TestCase {

    var dispatcher:TestDispatcher;

    var app:App;

    final windows:Array<Window> = [];

    override function setup() {
        dispatcher = new TestDispatcher();
        app = new App(dispatcher);
        app.setTextSystem(TextFixtures.textSystem());
        ceramic.App.app.flushImmediate();
    }

    override function teardown() {
        Window.setScope(null, null);
        for (window in windows) {
            if (!window.isDestroyed()) window.destroy();
        }
        windows.resize(0);
        ceramic.App.app.flushImmediate();
    }

    function open(render:(Window, Context<Dynamic>) -> IntoElement, ?platformWindow:PlatformWindow, bindInput:Bool = false, ?scaleFactor:Float):Window {
        final root:AnyView = app.newEntity((_:Context<ScriptView>) -> new ScriptView(render));
        final window = Window.open(app, {width: 300, height: 200, scaleFactor: scaleFactor, autoDraw: false, active: false, bindInput: bindInput, platformWindow: platformWindow},
            (_, _) -> root);
        windows.push(window);
        app.update(_ -> window.draw());
        ceramic.App.app.flushImmediate();
        return window;
    }

    function frame():Void {
        dispatcher.runUntilParked();
        ceramic.App.app.flushImmediate();
        for (window in windows) {
            if (!window.isDestroyed()) app.update(_ -> window.drawIfDirty());
        }
        ceramic.App.app.flushImmediate();
    }

    static function plain(window:Window, _:Context<Dynamic>):IntoElement {
        return div().sizeFull().bg(hsla(0.6, 1, 0.5, 1));
    }

/// Opening

    /**
     * Port addition (ADD-020): an app is told which window the code that
     * runs belongs to, around what each window draws, dispatches, defers
     * and is destroyed with, and the calls nest.
     */
    function testTheScopeOfAWindowIsEnteredAroundWhatItRuns() {
        final entered:Array<Window> = [];
        var current:Null<Window> = null;
        Window.setScope(window -> {
            final previous = current;
            current = window;
            entered.push(window);
            return previous;
        }, (window, previous) -> {
            current = previous;
        });
        final seen:Array<Null<Window>> = [];
        final a = open((window, _) -> {
            seen.push(current);
            return div().size(px(20));
        });
        final b = open((window, _) -> {
            seen.push(current);
            return div().size(px(20)).onMouseDown(glaze.MouseButton.Left, (_, _, _) -> seen.push(current));
        });
        assertTrue(seen[0] == a, 'a window is the scope while it draws');
        assertTrue(seen[1] == b);
        assertNull(current, 'no scope once the draw is over');
        assertTrue(entered.length >= 2);

        // Nested: another window draws while this one runs a callback, and this one is the scope again afterwards
        seen.resize(0);
        app.update(cx -> a.defer(cx, (_, _) -> {
            seen.push(current);
            b.refresh();
            b.draw();
            seen.push(current);
        }));
        assertEquals(3, seen.length);
        assertTrue(seen[0] == a);
        assertTrue(seen[1] == b);
        assertTrue(seen[2] == a, 'the scope that was replaced is restored');
        assertNull(current);

        // An event, and what a window defers
        seen.resize(0);
        b.dispatchEvent(new glaze.MouseDownEvent(glaze.MouseButton.Left, new Point(5, 5), glaze.Modifiers.none(), 1, false), app);
        assertEquals(1, seen.length);
        assertTrue(seen[0] == b);
        app.update(cx -> a.defer(cx, (_, _) -> seen.push(current)));
        assertTrue(seen[1] == a);
        a.onNextFrame((_, _) -> seen.push(current));
        a.runNextFrameCallbacks();
        assertTrue(seen[2] == a);
        assertTrue(a.inScope(() -> current) == a);
        assertNull(current);

        // What throws leaves the scope too
        var raised = false;
        try {
            a.inScope(() -> {
                if (!raised) throw 'failed';
                return null;
            });
        }
        catch (e:Dynamic) {
            raised = true;
        }
        assertTrue(raised);
        assertNull(current);

        // Nothing is called without a scope
        Window.setScope(null, null);
        final count = entered.length;
        a.refresh();
        app.update(_ -> a.draw());
        assertEquals(count, entered.length);
    }

    function testAnOsWindowCannotBeOpenedHere() {
        // The headless backend opens no window: the app can tell before asking
        assertFalse(app.supportsNativeWindows());
        final before = Window.windows.length;
        final root:AnyView = app.newEntity((_:Context<ScriptView>) -> new ScriptView(plain));
        assertRaises(() -> Window.open(app, {width: 300, height: 200, nativeWindow: {title: 'Tools'}}, (_, _) -> root));
        // Nothing of the window exists
        assertEquals(before, Window.windows.length);
        assertEquals(0, app.windows().length);
    }

    function testTheWindowTakesTheSizeAndTheScaleOfItsPlatformWindow() {
        final fake = new FakePlatformWindow(640, 360, 2);
        final window = open(plain, fake);
        assertTrue(window.hasPlatformWindow());
        assertTrue(fake.window == window, 'attached');
        assertTrue(fake.presented == window.renderable, 'given the renderable to show');
        // (not the 300x200 of the options: what the system gave)
        assertEquals('640x360', '${window.viewportSize().width}x${window.viewportSize().height}');
        assertEquals(2.0, window.scaleFactor());
        assertEquals(640.0, window.renderable.width);
        assertEquals(2.0, window.renderable.sceneScale);
        assertEquals('0,0 1280x720', quadOf(window));

        // A window shown in the screen has none and keeps its options
        final screenWindow = open(plain, null, false, 1);
        assertFalse(screenWindow.hasPlatformWindow());
        assertEquals('300x200', '${screenWindow.viewportSize().width}x${screenWindow.viewportSize().height}');
    }

    static function quadOf(window:Window):String {
        for (quad in window.renderedScene().quads) {
            if (quad.backgroundSolidA > 0)
                return '${quad.boundsX},${quad.boundsY} ${quad.boundsWidth}x${quad.boundsHeight}';
        }
        return 'none';
    }

    function testResizeAndScaleFactorOfThePlatformWindow() {
        final fake = new FakePlatformWindow(640, 360, 1);
        final window = open(plain, fake);
        var boundsChanges = 0;
        final observer = @:privateAccess window.newBoundsObserver((_, _) -> {
            boundsChanges++;
            return true;
        });
        observer.activate();
        final subscription = observer.subscription;
        assertEquals('0,0 640x360', quadOf(window));

        // The user resizes the OS window
        fake.width = 500;
        fake.height = 400;
        window.platformWindowResized();
        assertEquals(1, boundsChanges);
        assertEquals('500x400', '${window.viewportSize().width}x${window.viewportSize().height}');
        frame();
        assertEquals('0,0 500x400', quadOf(window));
        assertEquals(500.0, window.renderable.width);

        // The OS window moves to a display of another density: same size, new scale factor
        fake.scale = 2;
        window.platformWindowResized();
        assertEquals(2, boundsChanges);
        assertEquals(2.0, window.scaleFactor());
        frame();
        assertEquals('0,0 1000x800', quadOf(window));
        assertEquals(2.0, window.renderable.sceneScale);

        // Nothing changed: nothing happens
        window.platformWindowResized();
        assertEquals(2, boundsChanges);

        // A move tells the bounds observers, and draws nothing
        fake.x = 40;
        fake.y = 60;
        window.platformWindowMoved();
        assertEquals(3, boundsChanges);
        assertFalse(@:privateAccess window.dirty);
        final bounds = window.bounds();
        assertEquals('40,60 500x400', '${bounds.origin.x},${bounds.origin.y} ${bounds.size.width}x${bounds.size.height}');
        subscription.dispose();

        // With a zoom, the viewport is the size of the OS window divided by it
        window.setZoom(2);
        assertEquals('250x200', '${window.viewportSize().width}x${window.viewportSize().height}');
        assertEquals(4.0, window.scaleFactor());
        fake.width = 600;
        window.platformWindowResized();
        assertEquals('300x200', '${window.viewportSize().width}x${window.viewportSize().height}');
    }

/// Operations

    function testOperationsActOnThePlatformWindow() {
        final fake = new FakePlatformWindow(640, 360, 1);
        final window = open(plain, fake);
        fake.calls.resize(0);

        window.activateWindow();
        window.minimizeWindow();
        assertEquals('activate,minimize', fake.calls.join(','));
        assertTrue(window.isMinimized());
        window.restoreWindow();
        assertFalse(window.isMinimized());
        fake.calls.resize(0);

        // Zoom maximizes, then restores
        assertFalse(window.isMaximized());
        window.zoomWindow();
        assertTrue(window.isMaximized());
        window.zoomWindow();
        assertFalse(window.isMaximized());
        // (the title bar double click of the default operations is a zoom)
        window.titlebarDoubleClick();
        assertTrue(window.isMaximized());
        assertEquals('maximize,restore,maximize', fake.calls.join(','));
        fake.calls.resize(0);

        assertFalse(window.isFullscreen());
        window.toggleFullscreen();
        assertTrue(window.isFullscreen());
        window.toggleFullscreen();
        assertFalse(window.isFullscreen());
        // (the app window is left alone)
        assertFalse(ceramic.App.app.settings.fullscreen);

        window.setWindowTitle('Second');
        assertEquals('Second', window.windowTitle());
        assertEquals('Second', fake.titleValue);

        window.hideWindow();
        assertFalse(window.isWindowVisible());
        window.showWindow();
        assertTrue(window.isWindowVisible());

        // The window menu, in the coordinates of the OS window (the zoom applied)
        fake.calls.resize(0);
        window.showWindowMenu(new Point(30, 12));
        window.setZoom(2);
        window.showWindowMenu(new Point(30, 12));
        window.setZoom(1);
        assertEquals('menu 30 12,menu 60 24', fake.calls.join(','));

        // Bounds: moved and resized, the window follows the new size
        window.setBounds(new Bounds(new Point(100, 50), new Size(400, 300)));
        assertEquals('100,50 400x300', '${fake.x},${fake.y} ${fake.width}x${fake.height}');
        assertEquals('400x300', '${window.viewportSize().width}x${window.viewportSize().height}');
        final display = window.displayBounds();
        assertEquals('0,0 1920x1080', '${display.origin.x},${display.origin.y} ${display.size.width}x${display.size.height}');

        // A window shown in the screen: no title, no display, bounds on the screen, resized only
        final screenWindow = open(plain, null, false, 1);
        screenWindow.setWindowTitle('ignored');
        assertTrue(screenWindow.windowTitle() == null);
        assertTrue(screenWindow.displayBounds() == null);
        assertTrue(screenWindow.isWindowVisible());
        assertFalse(screenWindow.isMinimized());
        screenWindow.setBounds(new Bounds(new Point(100, 50), new Size(320, 240)));
        final bounds = screenWindow.bounds();
        assertEquals('0,0 320x240', '${bounds.origin.x},${bounds.origin.y} ${bounds.size.width}x${bounds.size.height}');
    }

    function testHitRegionsGoToTheOsWindowOfEachWindow() {
        function bar(window:Window, _:Context<Dynamic>):IntoElement {
            return div().sizeFull().child(div().id('bar').w(px(200)).h(px(30)).windowControlArea(Drag));
        }
        final screenRegions = @:privateAccess Window.hitRegionsOwner;
        final first = new FakePlatformWindow(640, 360, 1);
        final second = new FakePlatformWindow(640, 360, 2);
        final a = open(bar, first);
        final b = open(bar, second);
        final draggable:Int = ceramic.WindowHitKind.DRAGGABLE;
        // One list per OS window, in its own coordinates (logical, whatever the scale factor)
        assertEquals('0,0,200,30,$draggable', first.hitRegions.join(','));
        assertEquals('0,0,200,30,$draggable', second.hitRegions.join(','));
        assertEquals(1, first.hitRegionCalls);
        // The app window keeps the regions it had: these windows are not on it
        assertTrue(@:privateAccess Window.hitRegionsOwner == screenRegions);
        // Published again only when they change
        app.update(_ -> a.draw());
        assertEquals(1, first.hitRegionCalls);
        a.setZoom(2);
        frame();
        assertEquals('0,0,400,60,$draggable', first.hitRegions.join(','));
        assertEquals('0,0,200,30,$draggable', second.hitRegions.join(','));
        assertEquals(1, second.hitRegionCalls);
    }

/// Active window and window stack

    function testTheWindowStackFollowsTheFocusOfTheOsWindows() {
        final first = new FakePlatformWindow(640, 360, 1);
        final second = new FakePlatformWindow(640, 360, 1);
        final a = open(plain, first);
        final b = open(plain, second);
        final c = open(plain, null, false, 1);
        // No OS window has the focus (the windows of this suite open inactive)
        assertFalse(a.isWindowActive());
        assertTrue(app.activeWindow() == null);
        assertEquals('${a.id},${b.id},${c.id}', [for (window in app.windows()) window.id].join(','));
        assertEquals('${a.id},${b.id},${c.id}', [for (window in app.windowStack()) window.id].join(','));

        var activations = 0;
        final observer = @:privateAccess b.newActivationObserver((_, _) -> {
            activations++;
            return true;
        });
        observer.activate();
        final subscription = observer.subscription;

        // The system gives the focus to the second OS window
        second.focus();
        assertTrue(b.isWindowActive());
        assertEquals(1, activations);
        assertTrue(app.activeWindow() == b);
        assertEquals('${b.id},${a.id},${c.id}', [for (window in app.windowStack()) window.id].join(','));

        // Then to the first one: the second loses it first, like a real desktop
        second.blur();
        assertTrue(app.activeWindow() == null);
        first.focus();
        assertTrue(app.activeWindow() == a);
        assertFalse(b.isWindowActive());
        assertEquals(2, activations);
        assertEquals('${a.id},${b.id},${c.id}', [for (window in app.windowStack()) window.id].join(','));

        // The window of the screen becomes active (the app window got the focus)
        first.blur();
        c.setActive(true);
        assertTrue(app.activeWindow() == c);
        assertEquals('${c.id},${a.id},${b.id}', [for (window in app.windowStack()) window.id].join(','));

        // A closed window leaves the stack
        c.destroy();
        assertTrue(app.activeWindow() == null);
        assertEquals('${a.id},${b.id}', [for (window in app.windowStack()) window.id].join(','));
        assertEquals('${a.id},${b.id}', [for (window in app.windows()) window.id].join(','));
        subscription.dispose();

        // A platform window that has the focus when the window opens: active at once, first of the stack
        final third = new FakePlatformWindow(640, 360, 1);
        third.active = true;
        final d = open(plain, third);
        assertTrue(d.isWindowActive());
        assertTrue(app.activeWindow() == d);
        assertEquals(d.id, app.windowStack()[0].id);
    }

    function testTheMostRecentlyOpenedActiveWindowOfTheScreenIsTheActiveOne() {
        // As before the stack: windows of the screen that all opened active
        final root:AnyView = app.newEntity((_:Context<ScriptView>) -> new ScriptView(plain));
        final a = Window.open(app, {width: 100, height: 100, scaleFactor: 1, autoDraw: false, bindInput: false}, (_, _) -> root);
        windows.push(a);
        final root2:AnyView = app.newEntity((_:Context<ScriptView>) -> new ScriptView(plain));
        final b = Window.open(app, {width: 100, height: 100, scaleFactor: 1, autoDraw: false, bindInput: false}, (_, _) -> root2);
        windows.push(b);
        assertTrue(app.activeWindow() == b);
        b.setActive(false);
        assertTrue(app.activeWindow() == a);
        b.setActive(true);
        assertTrue(app.activeWindow() == b);
    }

/// Closing

    function testACloseRequestAsksTheWindow() {
        final fake = new FakePlatformWindow(640, 360, 1);
        final window = open(plain, fake);
        final other = open(plain, null, false, 1);
        var asked = 0;
        var allow = false;
        var closed = 0;
        var lastClosed = 0;
        final closedSubscription = app.onWindowClosed(cx -> closed++);
        final lastSubscription = app.onLastWindowClosed(cx -> lastClosed++);
        window.onWindowShouldClose(app, (w, cx) -> {
            asked++;
            assertTrue(w == window);
            return allow;
        });

        // Refused: the window stays, its OS window too
        assertFalse(fake.requestClose());
        assertEquals(1, asked);
        assertFalse(window.isDestroyed());
        assertEquals(0, fake.closeCalls);
        assertEquals(0, closed);

        // Allowed: the window is removed and closes its OS window
        allow = true;
        assertTrue(fake.requestClose());
        assertEquals(2, asked);
        assertTrue(window.isDestroyed());
        assertEquals(1, fake.closeCalls);
        assertEquals(1, closed);
        assertEquals(0, lastClosed, 'another window is still open');
        assertEquals(1, app.windows().length);

        // The last window of the app
        other.destroy();
        assertEquals(2, closed);
        assertEquals(1, lastClosed);
        closedSubscription.dispose();
        lastSubscription.dispose();
    }

    function testAWindowWithoutListenerClosesWhenAsked() {
        final fake = new FakePlatformWindow(640, 360, 1);
        final window = open(plain, fake);
        assertTrue(fake.requestClose());
        assertTrue(window.isDestroyed());
        assertEquals(1, fake.closeCalls);

        // `requestClose()` asks like the system does, `removeWindow()` does not ask
        final fake2 = new FakePlatformWindow(640, 360, 1);
        final window2 = open(plain, fake2);
        window2.onWindowShouldClose(app, (_, _) -> false);
        assertFalse(window2.requestClose());
        assertFalse(window2.isDestroyed());
        app.update(_ -> window2.removeWindow());
        assertTrue(window2.isDestroyed());
        assertEquals(1, fake2.closeCalls);
    }

    function testAPlatformWindowThatIsGoneTakesTheWindowWithIt() {
        final fake = new FakePlatformWindow(640, 360, 1);
        final window = open(plain, fake);
        var closed = 0;
        final subscription = app.onWindowClosed(cx -> closed++);
        // Closed by its owner (a `ceramic.Window` the Glaze window was bound to)
        window.platformWindowClosed();
        assertTrue(window.isDestroyed());
        assertEquals(1, closed);
        assertEquals(0, app.windows().length);
        subscription.dispose();
    }

/// Input

    function testMouseEventsOfAnOsWindowGoToItsWindow() {
        final fake = new FakePlatformWindow(400, 300, 2);
        final view = new CountingView();
        final window = open(view.render, fake, true);
        final screenView = new CountingView();
        final screenWindow = open(screenView.render, null, true, 1);
        frame();

        // Coordinates are those of the OS window, in logical pixels
        GlazeInput.windowMouseMove(window, 50, 50);
        frame();
        assertTrue(window.isWindowHovered());
        assertTrue(view.hovered, 'hovered in its own window');
        assertFalse(screenView.hovered, 'the window of the screen at the same coordinates is not');
        assertFalse(screenWindow.isWindowHovered());

        GlazeInput.windowMouseDown(window, 0, 50, 50);
        GlazeInput.windowMouseUp(window, 0, 50, 50);
        frame();
        assertEquals(1, view.clicks);
        assertEquals(0, screenView.clicks);
        // A press does not make the window active: the focus of its OS window does
        assertFalse(window.isWindowActive());

        // A press keeps its window until the release, even after the mouse left it
        GlazeInput.windowMouseDown(window, 0, 50, 50);
        GlazeInput.windowMouseLeave(window);
        frame();
        assertTrue(view.hovered, 'a held button keeps the hover');
        GlazeInput.windowMouseMove(window, 350, 250);
        assertEquals('350,250', view.lastMove);
        GlazeInput.windowMouseUp(window, 0, 350, 250);
        frame();
        assertFalse(window.isWindowHovered(), 'the hover ends at the release');
        assertFalse(view.hovered);
        assertEquals(1, view.clicks, 'released outside: no click');

        // The mouse leaving the OS window ends its hover
        GlazeInput.windowMouseMove(window, 50, 50);
        frame();
        assertTrue(view.hovered);
        GlazeInput.windowMouseLeave(window);
        frame();
        assertFalse(view.hovered);
        assertFalse(window.isWindowHovered());

        // With a zoom, the coordinates of the OS window are divided by it
        window.setZoom(2);
        frame();
        GlazeInput.windowMouseMove(window, 100, 60);
        assertEquals('50,30', view.lastMove);
        GlazeInput.windowMouseScroll(window, 100, 60, 0, 20, ceramic.ScrollUnit.PIXELS, ceramic.ScrollPhase.NONE);
        assertEquals('50,30 -10', view.lastScroll);
        window.setZoom(1);

        // Click counts do not carry over from one window to another
        GlazeInput.windowMouseDown(window, 0, 120, 120);
        GlazeInput.windowMouseUp(window, 0, 120, 120);
        GlazeInput.windowMouseDown(window, 0, 120, 120);
        GlazeInput.windowMouseUp(window, 0, 120, 120);
        assertEquals(2, view.lastClickCount);
        final fake2 = new FakePlatformWindow(400, 300, 1);
        final view2 = new CountingView();
        final window2 = open(view2.render, fake2, true);
        GlazeInput.windowMouseDown(window2, 0, 120, 120);
        GlazeInput.windowMouseUp(window2, 0, 120, 120);
        assertEquals(1, view2.lastClickCount);

        // A window that is not bound to the input ignores them
        final fake3 = new FakePlatformWindow(400, 300, 1);
        final view3 = new CountingView();
        final window3 = open(view3.render, fake3, false);
        GlazeInput.windowMouseDown(window3, 0, 50, 50);
        GlazeInput.windowMouseUp(window3, 0, 50, 50);
        assertEquals(0, view3.clicks);
    }

    function testKeysGoToTheWindowWhoseOsWindowHasTheFocus() {
        final fake = new FakePlatformWindow(400, 300, 1);
        final view = new CountingView();
        final window = open(view.render, fake, true);
        final screenView = new CountingView();
        final screenWindow = open(screenView.render, null, true, 1);
        app.update(cx -> {
            view.focusHandle = cx.focusHandle();
            screenView.focusHandle = cx.focusHandle();
            window.focus(view.focusHandle, cx);
            screenWindow.focus(screenView.focusHandle, cx);
        });
        window.refresh();
        screenWindow.refresh();
        frame();
        final input:GlazeInput = @:privateAccess GlazeInput.instance;
        @:privateAccess input.activeWindow = screenWindow;
        final ceramicInput = ceramic.App.app.input;
        final keyA = new ceramic.Key(ceramic.KeyCode.KEY_A, ceramic.ScanCode.KEY_A);

        // The app window has the focus: the active window of the screen gets the keys
        assertTrue(input.keyWindow() == screenWindow);
        @:privateAccess ceramicInput.emitKeyDown(keyA);
        @:privateAccess ceramicInput.emitKeyUp(keyA);
        assertEquals('a', screenView.keys.join(','));
        assertEquals('', view.keys.join(','));

        // The OS window of the other one gets it
        fake.focus();
        assertTrue(input.keyWindow() == window);
        assertTrue(GlazeInput.receivesKeys(window));
        assertFalse(GlazeInput.receivesKeys(screenWindow));
        @:privateAccess ceramicInput.emitKeyDown(keyA);
        @:privateAccess ceramicInput.emitKeyUp(keyA);
        assertEquals('a', view.keys.join(','));
        assertEquals('a', screenView.keys.join(','));

        // And loses it
        fake.blur();
        assertTrue(input.keyWindow() == screenWindow);
        @:privateAccess ceramicInput.emitKeyDown(keyA);
        @:privateAccess ceramicInput.emitKeyUp(keyA);
        assertEquals('a,a', screenView.keys.join(','));

        // A closed window gives the keys back
        fake.focus();
        assertTrue(input.keyWindow() == window);
        window.destroy();
        assertTrue(input.keyWindow() == screenWindow);
    }

    function testTheTextInputSessionFollowsTheWindowThatGetsTheKeys() {
        final log:Array<String> = [];
        final fake = new FakePlatformWindow(400, 300, 1);
        final window = open(plain, fake, false);
        final screenWindow = open(plain, null, false, 1);
        final bridge = new SessionBridge(window, 'os', log);
        final screenBridge = new SessionBridge(screenWindow, 'screen', log);
        window.textInputPlatform = bridge;
        screenWindow.textInputPlatform = screenBridge;
        GlazeInput.bind(window);
        GlazeInput.bind(screenWindow);

        // A text input of the screen window is focused: it gets the keys, the session starts
        screenBridge.textInputStateChanged(FocusGained);
        assertEquals('screen start', log.join(','));
        assertTrue(screenBridge.editing && screenBridge.session);

        // A text input of the other window is focused while its OS window has no focus: nothing starts
        bridge.textInputStateChanged(FocusGained);
        assertEquals('screen start', log.join(','));
        assertTrue(bridge.editing);
        assertFalse(bridge.session);

        // Its OS window gets the focus: the session moves to it
        log.resize(0);
        fake.focus();
        assertEquals('screen stop,os start', log.join(','));
        assertTrue(bridge.session);
        assertFalse(screenBridge.session);
        assertTrue(screenBridge.editing, 'its text input is still focused');

        // The text goes to the window that has the keys
        final input:GlazeInput = @:privateAccess GlazeInput.instance;
        assertTrue(input.keyWindow() == window);

        // And back
        log.resize(0);
        fake.blur();
        assertEquals('os stop,screen start', log.join(','));

        // Losing the focused input while another window has the session stops nothing
        log.resize(0);
        bridge.textInputStateChanged(FocusLost);
        assertEquals('', log.join(','));
        screenBridge.textInputStateChanged(FocusLost);
        assertEquals('screen stop', log.join(','));
    }

    function testADragInAnOsWindowStartsMovesAndEnds() {
        final log:Array<String> = [];
        function content(window:Window, _:Context<Dynamic>):IntoElement {
            return div().id('root').relative().sizeFull()
                .child(div().id('source').absolute().left(px(20)).top(px(20)).w(px(60)).h(px(60)).bg(hsla(0.6, 1, 0.5, 1))
                    .onDrag(new DragPayload(7), (value:DragPayload, offset:Point, _, cx:App) -> {
                        log.push('drag ${value.value}');
                        return cx.newEntity(_ -> new ScriptView((_, _) -> div().size(px(20)).bg(hsla(0.1, 1, 0.5, 1))));
                    }))
                .child(div().id('target').absolute().left(px(200)).top(px(20)).w(px(100)).h(px(100))
                    .onDrop(DragPayload, (value, _, _) -> log.push('drop ${value.value}')));
        }
        final window = open(content, new FakePlatformWindow(400, 300, 1), true);
        final other = open(content, new FakePlatformWindow(400, 300, 1), true);
        final screenWindow = open(content, null, true, 1);
        frame();

        // Pressed in the first OS window and moved: the drag of the app starts
        GlazeInput.windowMouseMove(window, 40, 40);
        GlazeInput.windowMouseDown(window, 0, 40, 40);
        GlazeInput.windowMouseMove(window, 41, 40);
        GlazeInput.windowMouseMove(window, 60, 40);
        assertTrue(app.hasActiveDrag());
        assertEquals('drag 7', log.join(','));
        frame();
        // The preview follows the mouse in that window
        final previewAt = function(w:Window):String {
            for (quad in w.renderedScene().quads) {
                if (quad.backgroundSolidA > 0 && Math.abs(quad.backgroundSolidH - 0.1) < 1e-6)
                    return '${quad.boundsX},${quad.boundsY}';
            }
            return 'none';
        };
        final first = previewAt(window);
        assertTrue(first != 'none', 'the preview is drawn in the window of the drag');
        GlazeInput.windowMouseMove(window, 250, 60);
        frame();
        assertTrue(previewAt(window) != first && previewAt(window) != 'none', 'and follows the mouse');
        assertEquals('none', previewAt(other));
        assertEquals('none', previewAt(screenWindow));

        // The mouse leaves the OS window during the drag: the system keeps
        // sending the moves and the release to it
        GlazeInput.windowMouseLeave(window);
        assertTrue(app.hasActiveDrag());
        GlazeInput.windowMouseMove(window, 250, 70);
        GlazeInput.windowMouseUp(window, 0, 250, 70);
        assertFalse(app.hasActiveDrag());
        assertEquals('drag 7,drop 7', log.join(','));
        frame();
        assertEquals('none', previewAt(window));

        // A drag released outside of any target ends too
        GlazeInput.windowMouseMove(window, 40, 40);
        GlazeInput.windowMouseDown(window, 0, 40, 40);
        GlazeInput.windowMouseMove(window, 60, 60);
        assertTrue(app.hasActiveDrag());
        GlazeInput.windowMouseUp(window, 0, 150, 250);
        assertFalse(app.hasActiveDrag());
        assertEquals('drag 7,drop 7,drag 7', log.join(','));
    }

/// Text at two scale factors

    function testTwoWindowsOfDifferentScaleFactorsLayOutTextInTheSameFrame() {
        // The Canvas fallback (the web) measures at the device font size, so
        // its advances depend on the scale factor of the window. This canvas
        // measures 4 px more below 24 px: at 16 px, 16 at scale factor 1
        // (12 + 4) and 12 at scale factor 2 (24 measured at 32 px, halved)
        final platform = new CeramicTextSystem('Inter');
        platform.addFonts([TextFixtures.interBytes(), TextFixtures.monoBytes()]);
        platform.canvasFontFallback = EmojiAndCjk;
        platform.canvasText = new TrackedCanvas();
        final textSystem = new glaze.TextSystem(platform);
        app.setTextSystem(textSystem);

        final widths:Map<Int, Float> = new Map();
        final wrapped:Map<Int, Float> = new Map();
        var renders = 0;
        function content(window:Window, _:Context<Dynamic>):IntoElement {
            renders++;
            final font = glaze.Font.of('Inter');
            final run = new TextRun(3, font, hsla(0, 0, 0, 1));
            widths.set(window.id, window.textSystem().shapeLine('漢', px(16), [run]).width());
            // (a line wrapper measures the same character on its own)
            final wrapper = window.textSystem().lineWrapper(font, px(16));
            wrapped.set(window.id, @:privateAccess wrapper.widthForChar('漢'.code));
            return div().sizeFull().fontFamily('Inter').textSize(px(16)).lineHeight(px(20)).textColor(hsla(0, 0, 0, 1)).child('a漢b');
        }
        final one = open(content, new FakePlatformWindow(300, 200, 1));
        final two = open(content, new FakePlatformWindow(300, 200, 2));
        assertEquals(1.0, one.scaleFactor());
        assertEquals(2.0, two.scaleFactor());
        assertEquals(16.0, widths.get(one.id));
        assertEquals(12.0, widths.get(two.id));
        assertEquals(16.0, wrapped.get(one.id));
        assertEquals(12.0, wrapped.get(two.id));

        // Drawn again in the same frame, in both orders: each one at its own scale
        final generation = textSystem.fontGeneration;
        for (round in 0...3) {
            widths.clear();
            wrapped.clear();
            one.refresh();
            two.refresh();
            if (round == 1) {
                app.update(_ -> two.draw());
                app.update(_ -> one.draw());
            }
            else {
                app.update(_ -> one.draw());
                app.update(_ -> two.draw());
            }
            assertEquals(16.0, widths.get(one.id), 'round $round');
            assertEquals(12.0, widths.get(two.id), 'round $round');
            assertEquals(16.0, wrapped.get(one.id), 'round $round');
            assertEquals(12.0, wrapped.get(two.id), 'round $round');
        }
        // Neither window made the layouts of the other stale
        assertEquals(generation, textSystem.fontGeneration);
        assertFalse(@:privateAccess one.windowTextSystem.fontGenerationChanged());
        assertFalse(@:privateAccess two.windowTextSystem.fontGenerationChanged());

        // The glyphs of each window are rasterized at its scale factor: the
        // same three glyphs, twice as large in device pixels in the second
        final spritesOne = one.renderedScene().monochromeSprites;
        final spritesTwo = two.renderedScene().monochromeSprites;
        assertEquals(spritesOne.length, spritesTwo.length);
        assertTrue(spritesOne.length >= 2);
        final a1 = spritesOne[0];
        final a2 = spritesTwo[0];
        assertTrue(a2.tileHeight > a1.tileHeight * 1.7 && a2.tileHeight < a1.tileHeight * 2.3, 'tile heights ${a1.tileHeight} and ${a2.tileHeight}');
        // "b" comes after the fallback glyph: 16 logical pixels further in
        // the first window, 12 in the second
        final b1 = spritesOne[spritesOne.length - 1];
        final b2 = spritesTwo[spritesTwo.length - 1];
        final gapOne = (b1.boundsX - a1.boundsX) / 1;
        final gapTwo = (b2.boundsX - a2.boundsX) / 2;
        assertTrue(Math.abs((gapOne - gapTwo) - 4) < 0.6, 'gaps $gapOne and $gapTwo');

        // An event of a window measures at the scale of that window too
        var measured = 0.0;
        function measure(window:Window):Float {
            final run = new TextRun(3, glaze.Font.of('Inter'), hsla(0, 0, 0, 1));
            return window.textSystem().shapeLine('語', px(16), [run]).width();
        }
        assertEquals(12.0, measure(two));
        assertEquals(16.0, measure(one));
        assertEquals(12.0, measure(two));

        // A window that changes scale factor lays its own text out again, not the other one
        one.refresh();
        two.refresh();
        app.update(_ -> one.draw());
        app.update(_ -> two.draw());
        renders = 0;
        final fakeTwo:FakePlatformWindow = cast two.platformWindow;
        fakeTwo.scale = 1;
        two.platformWindowResized();
        assertTrue(@:privateAccess two.windowTextSystem.fontGenerationChanged());
        assertFalse(@:privateAccess one.windowTextSystem.fontGenerationChanged());
        assertEquals(generation, textSystem.fontGeneration);
        frame();
        assertEquals(1, renders, 'only the window that changed');
        assertEquals(16.0, widths.get(two.id));
        assertEquals(16.0, widths.get(one.id));
    }

    function testOneWindowKeepsTheFastPath() {
        // Windows of the same scale factor never switch the scale of the text system
        final platform = new SwitchCountingTextSystem('Inter');
        platform.addFonts([TextFixtures.interBytes(), TextFixtures.monoBytes()]);
        platform.canvasFontFallback = EmojiAndCjk;
        platform.canvasText = new TrackedCanvas();
        app.setTextSystem(new glaze.TextSystem(platform));
        function text(window:Window, _:Context<Dynamic>):IntoElement {
            return div().sizeFull().fontFamily('Inter').textSize(px(16)).lineHeight(px(20)).textColor(hsla(0, 0, 0, 1)).child('a漢b');
        }
        final one = open(text, new FakePlatformWindow(300, 200, 2));
        final two = open(text, null, false, 2);
        final switches = platform.scaleCalls;
        for (_ in 0...3) {
            one.refresh();
            two.refresh();
            frame();
        }
        assertEquals(switches, platform.scaleCalls);
    }

/// The texture an OS window shows

    function testTheRenderableIsMountedInTheTextureItIsShownFrom() {
        final fallback = new ceramic.RenderTexture(64, 64);
        final shown:Array<Null<ceramic.RenderTexture>> = [];
        final renderable = new SceneRenderable();
        renderable.renderToTexture = true;
        renderable.sceneScale = 2;
        renderable.size(120, 80);
        renderable.presentExternally(fallback, texture -> shown.push(texture));
        final texture = renderable.targetTexture;
        assertTrue(texture != null);
        assertTrue(shown[shown.length - 1] == texture);
        // The texture has the size and the density of the window
        assertEquals(120.0, texture.width);
        assertEquals(80.0, texture.height);
        assertEquals(2.0, texture.density);
        // The renderable is in it (its children get the pointer events of
        // the window that shows the texture), with no quad showing it
        assertTrue(renderable.renderTarget == texture);
        assertTrue(@:privateAccess renderable.targetQuad == null);
        assertFalse(@:privateAccess renderable.mirrorTarget);

        // What is mounted beside it (the filter of a `visual()` element) follows a new texture
        final filter = new ceramic.Filter();
        filter.renderTarget = texture;
        renderable.size(200, 100);
        renderable.computeContent();
        final resized = renderable.targetTexture;
        assertTrue(resized != texture);
        assertTrue(texture.destroyed);
        assertEquals(200.0, resized.width);
        assertTrue(shown[shown.length - 1] == resized);
        assertTrue(renderable.renderTarget == resized);
        assertTrue(filter.renderTarget == resized);

        // Same size: nothing is replaced
        final count = shown.length;
        renderable.contentDirty = true;
        renderable.computeContent();
        assertTrue(renderable.targetTexture == resized);
        assertTrue(shown[shown.length - 1] == resized);

        // Without a texture, the renderable draws in the fallback
        renderable.renderToTexture = false;
        assertTrue(shown[shown.length - 1] == null);
        assertTrue(renderable.renderTarget == fallback);
        assertTrue(filter.renderTarget == fallback);
        assertTrue(resized.destroyed);

        filter.destroy();
        renderable.destroy();
        fallback.destroy();
    }

}

/**
 * A platform window without OS window: holds the state a real one has and
 * records what the Glaze window asks.
 */
class FakePlatformWindow implements PlatformWindow {

    public var window:Null<Window> = null;

    public var presented:Null<SceneRenderable> = null;

    public var width:Float;

    public var height:Float;

    public var scale:Float;

    public var x:Float = 0;

    public var y:Float = 0;

    public var active:Bool = false;

    public var visible:Bool = true;

    public var minimized:Bool = false;

    public var maximized:Bool = false;

    public var fullscreen:Bool = false;

    public var titleValue:Null<String> = null;

    public final calls:Array<String> = [];

    public var hitRegions:Array<Float> = [];

    public var hitRegionCalls:Int = 0;

    public var closeCalls:Int = 0;

    public function new(width:Float, height:Float, scale:Float) {
        this.width = width;
        this.height = height;
        this.scale = scale;
    }

    /** The system gives the keyboard focus to the window. */
    public function focus():Void {
        active = true;
        window.platformWindowActiveChanged(true);
    }

    public function blur():Void {
        active = false;
        window.platformWindowActiveChanged(false);
    }

    /** The user clicks the close button. */
    public function requestClose():Bool {
        return window.platformWindowCloseRequested();
    }

    public function attach(window:Window):Void {
        this.window = window;
    }

    public function present(renderable:SceneRenderable):Void {
        presented = renderable;
    }

    public function contentWidth():Float {
        return width;
    }

    public function contentHeight():Float {
        return height;
    }

    public function scaleFactor():Float {
        return scale;
    }

    public function bounds():Bounds {
        return new Bounds(new Point(x, y), new Size(width, height));
    }

    public function setBounds(bounds:Bounds):Void {
        x = bounds.origin.x;
        y = bounds.origin.y;
        width = bounds.size.width;
        height = bounds.size.height;
    }

    public function displayBounds():Null<Bounds> {
        return new Bounds(new Point(0, 0), new Size(1920, 1080));
    }

    public function isActive():Bool {
        return active;
    }

    public function isVisible():Bool {
        return visible && !minimized;
    }

    public function isMinimized():Bool {
        return minimized;
    }

    public function isMaximized():Bool {
        return maximized;
    }

    public function isFullscreen():Bool {
        return fullscreen;
    }

    public function activate():Void {
        calls.push('activate');
    }

    public function minimize():Void {
        calls.push('minimize');
        minimized = true;
    }

    public function maximize():Void {
        calls.push('maximize');
        maximized = true;
    }

    public function restore():Void {
        calls.push('restore');
        minimized = false;
        maximized = false;
    }

    public function setFullscreen(fullscreen:Bool):Void {
        this.fullscreen = fullscreen;
    }

    public function show():Void {
        visible = true;
    }

    public function hide():Void {
        visible = false;
    }

    public function title():Null<String> {
        return titleValue;
    }

    public function setTitle(title:String):Void {
        titleValue = title;
    }

    public function showWindowMenu(x:Float, y:Float):Void {
        calls.push('menu $x $y');
    }

    public function setHitRegions(regions:Array<Float>):Void {
        hitRegions = regions.copy();
        hitRegionCalls++;
    }

    public function close():Void {
        closeCalls++;
    }

}

private class DragPayload {

    public final value:Int;

    public function new(value:Int) {
        this.value = value;
    }

}

private class CountingView extends Model {

    public var focusHandle:Null<FocusHandle> = null;

    public var hovered:Bool = false;

    public var clicks:Int = 0;

    public var lastClickCount:Int = 0;

    public var lastMove:String = '';

    public var lastScroll:String = '';

    public final keys:Array<String> = [];

    public function new() {
        super();
    }

    public function render(window:Window, cx:Context<Dynamic>):IntoElement {
        var root = div().relative().sizeFull()
            .onMouseMove((event, _, _) -> lastMove = '${event.position.x},${event.position.y}')
            .onScrollWheel((event, _, _) -> {
                final delta = event.delta.pixelDelta(px(16));
                lastScroll = '${event.position.x},${event.position.y} ${delta.y}';
            })
            .onKeyDown((event, _, _) -> keys.push(event.keystroke.key));
        if (focusHandle != null) root = root.trackFocus(focusHandle);
        return root.child(
            div().id('target').absolute().left(px(20)).top(px(20)).w(px(200)).h(px(200))
                .onHover((over, _, _) -> hovered = over)
                .onClick((event, _, _) -> {
                    clicks++;
                    lastClickCount = event.clickCount();
                })
        );
    }

}

/** A bridge that records when Ceramic's text editing would start and stop. */
private class SessionBridge extends TextInputBridge {

    final name:String;

    final log:Array<String>;

    public function new(window:Window, name:String, log:Array<String>) {
        super(window);
        this.name = name;
        this.log = log;
    }

    override function startEditing(bounds:Bounds):Void {
        log.push('$name start');
    }

    override function stopEditing():Void {
        log.push('$name stop');
    }

    override function setEditingArea(bounds:Bounds):Void {}

    override function scheduleImeUpdate():Void {}

}

/** Counts the changes of the layout scale of the Canvas fallback. */
private class SwitchCountingTextSystem extends CeramicTextSystem {

    public var scaleCalls:Int = 0;

    override public function setCanvasLayoutScale(scale:Float):Bool {
        scaleCalls++;
        return super.setCanvasLayoutScale(scale);
    }

}

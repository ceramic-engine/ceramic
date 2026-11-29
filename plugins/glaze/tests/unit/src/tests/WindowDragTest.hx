// New tests for the Haxe port of GPUI (no GPUI origin): a drag that leaves
// its window (ADD-021 in docs/DEVIATIONS.md). See NOTICE.md.
package tests;

import glaze.AnyDrag;
import glaze.AnyView;
import glaze.App;
import glaze.Bounds;
import glaze.Context;
import glaze.GlazeInput;
import glaze.IntoElement;
import glaze.PlatformDesktop;
import glaze.Point;
import glaze.Size;
import glaze.TestDispatcher;
import glaze.Window;
import glaze.WindowDrag;
import glaze.WindowLeavingDrag;
import testing.InteractionScript.ScriptView;
import testing.TestCase;
import tests.PlatformWindowTest.FakePlatformWindow;

import glaze.Prelude.*;

/**
 * A drag that leaves its window (port addition, ADD-021): the moves and the
 * release the system gives to the window the button went down in go to the
 * window of the app under the pointer, and a small OS window shows the drag
 * over none.
 *
 * The windows have a fake platform window and are placed on a fake desktop
 * (`FakeDesktop`). What needs real OS windows (the events of the system,
 * the window that follows the pointer) is checked by the drag sample on the
 * native and Electron targets.
 */
class WindowDragTest extends TestCase {

    var dispatcher:TestDispatcher;

    var app:App;

    var desktop:FakeDesktop;

    final windows:Array<Window> = [];

    final log:Array<String> = [];

    /** Whether the source element lets its drag leave the window. */
    var across:Bool = true;

    /** The value dragged. */
    var payload:Any = null;

    /** Called each time the view of a drag is rendered. */
    var previewRendered:Null<() -> Void> = null;

    override function setup() {
        dispatcher = new TestDispatcher();
        app = new App(dispatcher);
        app.setTextSystem(TextFixtures.textSystem());
        desktop = new FakeDesktop();
        app.platformDesktop = desktop;
        windows.resize(0);
        log.resize(0);
        across = true;
        payload = new Card(7);
        previewRendered = null;
        ceramic.App.app.flushImmediate();
    }

    override function teardown() {
        Window.setScope(null, null);
        for (window in app.windows()) {
            if (!window.isDestroyed()) window.destroy();
        }
        windows.resize(0);
        ceramic.App.app.flushImmediate();
    }

    /**
     * A window of 300 x 200 at `x`, `y` of the desktop: a source at 20,20
     * (60 x 60) that starts the drag of a card, and a target at 150,20
     * (100 x 100) that takes cards and turns green while one is over it.
     */
    function open(name:String, x:Float, y:Float):Window {
        final fake = new FakePlatformWindow(300, 200, 1);
        fake.x = x;
        fake.y = y;
        final root:AnyView = app.newEntity((_:Context<ScriptView>) -> new ScriptView((window, _) -> {
            final source = div().id('source').absolute().left(px(20)).top(px(20)).w(px(60)).h(px(60)).bg(hsla(0.6, 1, 0.5, 1));
            if (Std.isOfType(payload, Card)) {
                source.onDrag((payload : Card), (value:Card, offset:Point, _, cx:App) -> {
                    log.push('$name drag ${value.value}');
                    return cx.newEntity(_ -> new ScriptView((_, _) -> {
                        if (previewRendered != null) previewRendered();
                        return div().w(px(40)).h(px(20)).bg(hsla(0.1, 1, 0.5, 1));
                    }));
                });
            }
            else {
                source.onDrag((payload : LeavingCard), (value:LeavingCard, offset:Point, _, cx:App) -> {
                    log.push('$name drag leaving');
                    return cx.newEntity(_ -> new ScriptView((_, _) -> div().w(px(40)).h(px(20)).bg(hsla(0.1, 1, 0.5, 1))));
                });
            }
            if (across) source.dragAcrossWindows();
            return div().id('root').relative().sizeFull()
                .onDragMove(Card, (event, _, _) -> log.push('$name move ${event.event.position.x},${event.event.position.y}'))
                .child(source)
                .child(div().id('target').absolute().left(px(150)).top(px(20)).w(px(100)).h(px(100))
                    .bg(hsla(0.9, 1, 0.5, 1))
                    .dragOver(Card, (style, _, _, _) -> style.bg(hsla(0.3, 1, 0.5, 1)))
                    .onDrop(Card, (value, _, _) -> log.push('$name drop ${value.value}'))
                    .onDrop(LeavingCard, (value, _, _) -> log.push('$name drop leaving')));
        }));
        final window = Window.open(app, {width: 300, height: 200, autoDraw: false, active: false, bindInput: true, platformWindow: fake},
            (_, _) -> root);
        windows.push(window);
        desktop.order.push(window);
        app.update(_ -> window.draw());
        ceramic.App.app.flushImmediate();
        return window;
    }

    function frame():Void {
        dispatcher.runUntilParked();
        ceramic.App.app.flushImmediate();
        for (window in app.windows()) {
            if (!window.isDestroyed()) app.update(_ -> window.drawIfDirty());
        }
        ceramic.App.app.flushImmediate();
        dispatcher.runUntilParked();
    }

    /** Where the view of the drag (orange) is painted in `window`, or `none`. */
    function previewAt(window:Window):String {
        for (quad in window.renderedScene().quads) {
            if (quad.backgroundSolidA > 0 && Math.abs(quad.backgroundSolidH - 0.1) < 1e-6)
                return '${quad.boundsX},${quad.boundsY}';
        }
        return 'none';
    }

    /** Whether the target of `window` is drawn as with a card over it (green). */
    function lit(window:Window):Bool {
        for (quad in window.renderedScene().quads) {
            if (quad.backgroundSolidA > 0 && Math.abs(quad.backgroundSolidH - 0.3) < 1e-6)
                return true;
        }
        return false;
    }

    function drain():String {
        final result = log.join(' | ');
        log.resize(0);
        return result;
    }

    /** Press in the source of `window` and move enough to start the drag: the pointer is at 50,45 of the window. */
    function startDrag(window:Window):Void {
        GlazeInput.windowMouseMove(window, 40, 40);
        GlazeInput.windowMouseDown(window, 0, 40, 40);
        GlazeInput.windowMouseMove(window, 41, 40);
        GlazeInput.windowMouseMove(window, 50, 45);
        frame();
    }

/// Over another window

    function testADragEntersAnotherWindowAndIsDroppedThere() {
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        final ended:Array<AnyDrag> = [];
        app.onDragEnded((drag, _) -> ended.push(drag)).detach();

        startDrag(a);
        assertTrue(app.hasActiveDrag());
        final drag = app.activeDrag;
        assertTrue(drag.mayLeaveWindow);
        assertTrue(drag.sourceWindow == a);
        assertTrue(drag.window == a);
        assertEquals('true', desktop.captures.join(','), 'the mouse is captured for the time of the drag');
        assertEquals('a drag 7', drain());
        // The view is painted under the pointer, by the window of the drag only (the pointer is at 30,25 of the source)
        assertEquals('20,20', previewAt(a));
        assertEquals('none', previewAt(b));
        assertEquals(0, desktop.dragWindows.length);

        // The system keeps giving the moves to the window the button went
        // down in: 600,150 of the desktop is 500,50 of a, and 100,50 of b
        GlazeInput.windowMouseMove(a, 500, 50);
        frame();
        assertTrue(drag.window == b);
        assertEquals('600,150', '${drag.desktopPosition.x},${drag.desktopPosition.y}');
        // Both hear the move, each in its own coordinates
        assertEquals('a move 500,50 | b move 100,50', drain());
        // The other window paints the view, the first one does not any more
        assertEquals('70,25', previewAt(b));
        assertEquals('none', previewAt(a));
        assertFalse(lit(a));
        assertFalse(lit(b), 'not over its target yet');
        assertEquals(0, desktop.dragWindows.length, 'no OS window for a drag that goes from window to window');

        // Over the target of the other window: its drag over style shows
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertEquals('a move 580,60 | b move 180,60', drain());
        assertTrue(lit(b));
        assertFalse(lit(a));

        // Released: the drop is the other window's
        GlazeInput.windowMouseUp(a, 0, 580, 60);
        frame();
        assertFalse(app.hasActiveDrag());
        assertEquals('b drop 7', drain());
        assertEquals('none', previewAt(a));
        assertEquals('none', previewAt(b));
        assertFalse(lit(b));
        assertEquals('true,false', desktop.captures.join(','));
        assertEquals(1, ended.length);
        assertTrue(ended[0] == drag);
        assertTrue(drag.dropped);
        assertFalse(drag.cancelled);
        assertTrue(drag.endWindow == b);
        assertEquals('180,60', '${drag.endPosition.x},${drag.endPosition.y}');

        // The first window is not left pressed: its next drag starts as the first one
        startDrag(a);
        assertTrue(app.hasActiveDrag());
        assertEquals('a drag 7', drain());
        GlazeInput.windowMouseUp(a, 0, 50, 45);
        frame();
        assertFalse(app.hasActiveDrag());
    }

    function testTheWindowTheDragLeftShowsNothingOfIt() {
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        startDrag(a);
        drain();
        // Over the target of its own window
        GlazeInput.windowMouseMove(a, 180, 60);
        frame();
        assertTrue(lit(a));
        // Then over b, and back over a, and over b again
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertFalse(lit(a));
        assertTrue(lit(b));
        GlazeInput.windowMouseMove(a, 180, 60);
        frame();
        assertTrue(lit(a));
        assertFalse(lit(b), 'the window the pointer left is told');
        assertEquals('none', previewAt(b));
        assertTrue(app.activeDrag.window == a);
        drain();
        GlazeInput.windowMouseUp(a, 0, 180, 60);
        frame();
        assertEquals('a drop 7', drain());
    }

    function testAWindowInFrontOfTheSourceGetsTheDrag() {
        final a = open('a', 100, 100);
        // b covers the right half of a, in front of it
        final b = open('b', 250, 100);
        desktop.order.remove(b);
        desktop.order.unshift(b);
        startDrag(a);
        drain();
        // 300,160 of the desktop: 200,60 of a, over its target, but b is in front: 50,60 of b
        GlazeInput.windowMouseMove(a, 200, 60);
        frame();
        assertTrue(app.activeDrag.window == b);
        assertFalse(lit(a), 'the window behind does not show the drag over its target');
        assertEquals('none', previewAt(a));
        assertEquals('20,35', previewAt(b));
        // a is told a position outside of it: its nearest edge is the top one
        assertEquals('a move 200,-1 | b move 50,60', drain());
        // Released there: nothing of a takes it
        GlazeInput.windowMouseUp(a, 0, 200, 60);
        frame();
        assertEquals('', drain());
        assertFalse(app.hasActiveDrag());
    }

/// Over no window

    function testTheDragIsShownByAnOsWindowOverNoWindow() {
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        final ended:Array<AnyDrag> = [];
        app.onDragEnded((drag, _) -> ended.push(drag)).detach();
        startDrag(a);
        drain();
        final drag = app.activeDrag;
        assertEquals('40,20', '${drag.viewSize.width},${drag.viewSize.height}');

        // 420,350 of the desktop: over no window
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        assertTrue(drag.window == null);
        assertEquals('none', previewAt(a));
        assertEquals('none', previewAt(b));
        assertEquals(1, desktop.dragWindows.length, 'a window is opened for the drag');
        final fake = desktop.dragWindows[0];
        final dragWindow = fake.window;
        assertTrue(fake.visible);
        // The view is where a window would paint it: the pointer is at 30,25 of the view
        assertEquals('390,325 40x20', show(fake.bounds()));
        assertEquals('0,0', previewAt(dragWindow), 'and the window shows the view');
        // Never the answer to "which window is there"
        assertTrue(desktop.windowAt(new Point(400, 330)) == null);
        assertEquals(3, app.windows().length);

        // It follows the pointer
        GlazeInput.windowMouseMove(a, 330, 260);
        frame();
        assertEquals('400,335 40x20', show(fake.bounds()));
        assertEquals(1, desktop.dragWindows.length);

        // Over a window again: hidden, and the window paints the view
        GlazeInput.windowMouseMove(a, 500, 50);
        frame();
        assertFalse(fake.visible);
        assertEquals('70,25', previewAt(b));
        // Outside again: the same window, shown again
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        assertTrue(fake.visible);
        assertEquals(1, desktop.dragWindows.length);
        assertEquals('390,325 40x20', show(fake.bounds()));
        assertEquals('none', previewAt(b));
        drain();

        // Released over nothing: no drop, and the window of the drag is closed
        GlazeInput.windowMouseUp(a, 0, 320, 250);
        frame();
        assertFalse(app.hasActiveDrag());
        assertEquals('', drain());
        assertTrue(dragWindow.isDestroyed());
        assertEquals(1, fake.closeCalls);
        assertEquals(2, app.windows().length);
        assertEquals(1, ended.length);
        assertFalse(drag.dropped);
        assertFalse(drag.cancelled);
        assertTrue(drag.endWindow == null);
        assertEquals('420,350', '${drag.desktopPosition.x},${drag.desktopPosition.y}');
        // (in the coordinates of the window it started in)
        assertEquals('320,250', '${drag.endPosition.x},${drag.endPosition.y}');
    }

    function testTheWindowOfADragHasTheZoomOfTheWindowItStartedIn() {
        final a = open('a', 100, 100);
        a.setZoom(2);
        frame();
        startDrag(a);
        final drag = app.activeDrag;
        assertTrue(drag != null);
        assertEquals('40,20', '${drag.viewSize.width},${drag.viewSize.height}');
        final offset = drag.cursorOffset;
        assertTrue(offset.x > 0 || offset.y > 0);

        // Far below the window: over no window
        GlazeInput.windowMouseMove(a, 320, 900);
        frame();
        assertTrue(drag.window == null);
        assertEquals(1, desktop.dragWindows.length);
        final fake = desktop.dragWindows[0];
        // The view is as large as the window it comes from shows it: twice its units, and the pointer
        // is as far from its corner as in that window
        assertEquals(2.0, fake.window.zoom());
        final pointer = drag.desktopPosition;
        final x = Math.fround(pointer.x - offset.x * 2);
        final y = Math.fround(pointer.y - offset.y * 2);
        assertEquals('$x,$y 80x40', show(fake.bounds()));
        assertEquals('40,20', '${drag.viewSize.width},${drag.viewSize.height}', 'the view is laid out in the same units');
        assertEquals('0,0', previewAt(fake.window));
        GlazeInput.windowMouseUp(a, 0, 320, 900);
        frame();
    }

    function testTheWindowOfADragDrawsItsViewInTheScopeOfTheWindowItStartedIn() {
        final a = open('a', 100, 100);
        var scope:Null<Window> = null;
        Window.setScope(window -> {
            final previous = scope;
            scope = window;
            return previous;
        }, (_, token) -> scope = token);
        final scopes:Array<Null<Window>> = [];
        startDrag(a);
        previewRendered = () -> scopes.push(scope);
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        assertEquals(1, desktop.dragWindows.length);
        final dragWindow = desktop.dragWindows[0].window;
        assertEquals('0,0', previewAt(dragWindow));
        assertTrue(scopes.length > 0, 'the window of the drag rendered the view');
        for (current in scopes) assertTrue(current == a, 'in the scope of the window the drag started in');
        assertTrue(scope == null, 'and every scope was left');
        previewRendered = null;
        GlazeInput.windowMouseUp(a, 0, 320, 250);
        frame();
    }

    function testOverTheTitleBarOfAWindowTheDragIsShownByItsOwnWindow() {
        desktop.titleBarHeight = 28;
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        startDrag(a);
        drain();
        // 600,90 of the desktop: the title bar of b, above what b draws
        GlazeInput.windowMouseMove(a, 500, -10);
        frame();
        final drag = app.activeDrag;
        assertTrue(drag.window == b, 'the window whose title bar it is has the drag');
        assertEquals('a move 500,-10 | b move 100,-10', drain());
        // It cannot paint the view there: the window of the drag does
        assertEquals('none', previewAt(b));
        assertEquals(1, desktop.dragWindows.length);
        assertTrue(desktop.dragWindows[0].visible);
        assertEquals('570,65 40x20', show(desktop.dragWindows[0].bounds()));
        // Into what b draws: b paints it
        GlazeInput.windowMouseMove(a, 500, 50);
        frame();
        assertFalse(desktop.dragWindows[0].visible);
        assertEquals('70,25', previewAt(b));
        // Released on the title bar: no drop, and the drag ended over that window
        GlazeInput.windowMouseMove(a, 500, -10);
        GlazeInput.windowMouseUp(a, 0, 500, -10);
        frame();
        assertFalse(app.hasActiveDrag());
        assertTrue(drag.endWindow == b);
        assertFalse(drag.dropped);
        assertTrue(desktop.dragWindows[0].window.isDestroyed());
    }

    function testAStoppedDragLeavesNothingBehind() {
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        final ended:Array<AnyDrag> = [];
        app.onDragEnded((drag, _) -> ended.push(drag)).detach();

        // Stopped over no window
        startDrag(a);
        final drag = app.activeDrag;
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        final fake = desktop.dragWindows[0];
        assertTrue(fake.visible);
        app.update(cx -> cx.stopActiveDrag(a));
        frame();
        assertFalse(app.hasActiveDrag());
        assertTrue(fake.window.isDestroyed());
        assertEquals(2, app.windows().length);
        assertEquals('true,false', desktop.captures.join(','));
        assertTrue(drag.cancelled);
        assertEquals(1, ended.length);
        // The button is still down: what follows is not a drag
        drain();
        GlazeInput.windowMouseMove(a, 580, 60);
        GlazeInput.windowMouseUp(a, 0, 580, 60);
        frame();
        assertEquals('', drain());
        assertFalse(lit(b));

        // Stopped over another window, with Escape: that window shows nothing of it any more
        startDrag(a);
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertTrue(lit(b));
        assertEquals('150,35', previewAt(b));
        final escape = new ceramic.Key(ceramic.KeyCode.ESCAPE, ceramic.ScanCode.ESCAPE);
        @:privateAccess ceramic.App.app.input.emitKeyDown(escape);
        @:privateAccess ceramic.App.app.input.emitKeyUp(escape);
        frame();
        assertFalse(app.hasActiveDrag());
        assertFalse(lit(b));
        assertEquals('none', previewAt(b));
        assertEquals('none', previewAt(a));
        assertEquals(2, ended.length);
        assertTrue(ended[1].cancelled);
        GlazeInput.windowMouseUp(a, 0, 580, 60);
        frame();
        drain();
        assertEquals(2, app.windows().length);
    }

/// Without the option

    function testADragWithoutTheOptionStaysInItsWindow() {
        across = false;
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        final ended:Array<AnyDrag> = [];
        app.onDragEnded((drag, _) -> ended.push(drag)).detach();
        startDrag(a);
        final drag = app.activeDrag;
        assertFalse(drag.mayLeaveWindow);
        assertEquals('', desktop.captures.join(','));
        drain();

        // Over b on the desktop: only a hears of it, and it paints the view where its pointer is
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertEquals('a move 580,60', drain());
        assertTrue(drag.window == a);
        assertEquals('none', previewAt(b));
        assertFalse(lit(b));
        // A window that draws again while another one has the drag does not paint it
        b.refresh();
        frame();
        assertEquals('none', previewAt(b));
        // Over nothing: no window is opened
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        assertEquals(0, desktop.dragWindows.length);
        GlazeInput.windowMouseUp(a, 0, 580, 60);
        frame();
        assertEquals('a move 320,250', drain());
        assertFalse(app.hasActiveDrag());
        assertEquals(1, ended.length);
        assertFalse(drag.dropped);
        assertTrue(drag.endWindow == a);
        assertEquals(0, desktop.asked, 'the desktop is not asked anything for it');
    }

    function testWhereTheDesktopTellsNothingTheDragStaysInItsWindow() {
        desktop.supported = false;
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        startDrag(a);
        final drag = app.activeDrag;
        assertTrue(drag.mayLeaveWindow);
        assertEquals('', desktop.captures.join(','));
        drain();
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertEquals('a move 580,60', drain());
        assertEquals('none', previewAt(b));
        GlazeInput.windowMouseMove(a, 320, 250);
        frame();
        assertEquals(0, desktop.dragWindows.length);
        GlazeInput.windowMouseUp(a, 0, 320, 250);
        frame();
        assertFalse(app.hasActiveDrag());
    }

    function testADraggedValueCanSayItLeavesItsWindow() {
        across = false;
        payload = new LeavingCard();
        final a = open('a', 100, 100);
        final b = open('b', 500, 100);
        startDrag(a);
        assertTrue(app.activeDrag.mayLeaveWindow);
        GlazeInput.windowMouseMove(a, 580, 60);
        frame();
        assertTrue(app.activeDrag.window == b);
        drain();
        GlazeInput.windowMouseUp(a, 0, 580, 60);
        frame();
        assertEquals('b drop leaving', drain());
    }

    function testADragWindowThatCannotBeOpenedIsNotAskedAgain() {
        desktop.opensDragWindows = false;
        final a = open('a', 100, 100);
        startDrag(a);
        GlazeInput.windowMouseMove(a, 320, 250);
        GlazeInput.windowMouseMove(a, 330, 250);
        frame();
        assertEquals(1, desktop.dragWindowRequests);
        assertEquals('none', previewAt(a));
        GlazeInput.windowMouseUp(a, 0, 330, 250);
        frame();
        assertFalse(app.hasActiveDrag());
        assertEquals(1, app.windows().length);
    }

    static function show(bounds:Bounds):String {
        return '${bounds.origin.x},${bounds.origin.y} ${bounds.size.width}x${bounds.size.height}';
    }

}

/**
 * A desktop for tests: the windows that have a platform window are where
 * its bounds say, the others where `place` put them, and `order` says which
 * one is in front (the first one).
 */
class FakeDesktop implements PlatformDesktop {

    public var supported:Bool = true;

    /** The windows of the desktop, from the one in front. */
    public final order:Array<Window> = [];

    final origins:Map<Int, Point> = new Map();

    /** What `captureMouse` was called with. */
    public final captures:Array<Bool> = [];

    /** The platform windows of the windows opened for drags. */
    public final dragWindows:Array<FakePlatformWindow> = [];

    public var opensDragWindows:Bool = true;

    public var dragWindowRequests:Int = 0;

    /** How many times the desktop was asked where something is. */
    public var asked:Int = 0;

    /** The height of the title bar the system draws above each window: part of the window, not of what it draws. */
    public var titleBarHeight:Float = 0;

    public function new() {}

    /** Says where a window that has no platform window is on the desktop. */
    public function place(window:Window, x:Float, y:Float):Void {
        origins.set(window.id, new Point(x, y));
        if (!order.contains(window)) order.push(window);
    }

    public function originOf(window:Window):Null<Point> {
        if (window.platformWindow != null)
            return window.platformWindow.bounds().origin;
        return origins.get(window.id);
    }

    public function supportsPositions():Bool {
        return supported;
    }

    public function toDesktop(window:Window, position:Point):Null<Point> {
        asked++;
        final origin = originOf(window);
        return origin != null ? new Point(origin.x + position.x, origin.y + position.y) : null;
    }

    public function fromDesktop(window:Window, position:Point):Null<Point> {
        asked++;
        final origin = originOf(window);
        return origin != null ? new Point(position.x - origin.x, position.y - origin.y) : null;
    }

    public function windowAt(position:Point):Null<Window> {
        asked++;
        for (window in order) {
            if (window.isDestroyed())
                continue;
            final origin = originOf(window);
            if (origin == null)
                continue;
            final size = window.viewportSize();
            // (with the title bar the system draws above it)
            if (new Bounds(new Point(origin.x, origin.y - titleBarHeight), new Size(size.width, size.height + titleBarHeight)).contains(position))
                return window;
        }
        return null;
    }

    public function captureMouse(enabled:Bool):Void {
        captures.push(enabled);
    }

    public function dragWindowOptions(bounds:Bounds):Null<glaze.Window.WindowOptions> {
        dragWindowRequests++;
        if (!opensDragWindows)
            return null;
        final fake = new FakePlatformWindow(bounds.size.width, bounds.size.height, 1);
        fake.x = bounds.origin.x;
        fake.y = bounds.origin.y;
        dragWindows.push(fake);
        return {width: bounds.size.width, height: bounds.size.height, autoDraw: false, active: false, bindInput: false, platformWindow: fake};
    }

    public function desktopScale(window:Window):Float {
        return 1.0;
    }

}

private class Card {

    public final value:Int;

    public function new(value:Int) {
        this.value = value;
    }

}

private class LeavingCard implements WindowLeavingDrag {

    public function new() {}

    public function dragMayLeaveWindow():Bool {
        return true;
    }

}

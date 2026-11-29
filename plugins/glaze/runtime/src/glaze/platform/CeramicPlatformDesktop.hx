// New code for the Haxe port of GPUI (no GPUI origin): a port addition,
// ADD-021 in docs/DEVIATIONS.md. See NOTICE.md.
package glaze.platform;

/**
 * The desktop as Ceramic tells it (`glaze.PlatformDesktop`): the windows of
 * the app are the app window, which shows the Glaze windows of the Ceramic
 * screen, and the `ceramic.Window` of each Glaze window that has one.
 *
 * A window with another platform window (an embedder's, a test's) is placed
 * by its `PlatformWindow.bounds()`, and is found by `windowAt` only when
 * the app has no OS window of its own there.
 */
class CeramicPlatformDesktop implements PlatformDesktop {

    final app:App;

    final point = new ceramic.Point();

    final position:Array<Int> = [0, 0];

    public function new(app:App) {
        this.app = app;
    }

    public function supportsPositions():Bool {
        final ceramicApp = ceramic.App.app;
        if (ceramicApp == null || ceramicApp.backend == null)
            return false;
        // (where the system tells where the pointer is, it tells where the windows are)
        return ceramicApp.supportsMultipleWindows && ceramicApp.globalMousePosition(point) != null;
    }

    /** Where the content of the app window is on the desktop, false when it is not told. */
    function mainWindowOrigin():Bool {
        final windows = ceramic.App.app.backend.windows;
        return windows.getPosition(windows.mainWindowId(), position);
    }

    inline function mainWindowScale():Float {
        final windows = ceramic.App.app.backend.windows;
        return windows.getDesktopScale(windows.mainWindowId());
    }

    public function desktopScale(window:Window):Float {
        final platformWindow = window.platformWindow;
        if (platformWindow == null)
            return ceramic.App.app.backend != null ? mainWindowScale() : 1.0;
        final ceramicPlatform = Std.downcast(platformWindow, CeramicPlatformWindow);
        return ceramicPlatform != null ? ceramicPlatform.ceramicWindow.desktopScale : 1.0;
    }

    public function toDesktop(window:Window, position:Point):Null<Point> {
        if (window.isDestroyed())
            return null;
        // (Ceramic units of the OS window, or of the screen)
        window.windowToScreen(position.x, position.y, point);
        final platformWindow = window.platformWindow;
        if (platformWindow == null) {
            final screen = ceramic.App.app.screen;
            if (ceramic.App.app.backend == null || !mainWindowOrigin())
                return null;
            // Screen coordinates to logical units of the app window
            final matrix = @:privateAccess screen.matrix;
            final density = screen.nativeDensity;
            final x = matrix.transformX(point.x, point.y) / density;
            final y = matrix.transformY(point.x, point.y) / density;
            final scale = mainWindowScale();
            return new Point(this.position[0] + x * scale, this.position[1] + y * scale);
        }
        final ceramicPlatform = Std.downcast(platformWindow, CeramicPlatformWindow);
        if (ceramicPlatform != null) {
            final ceramicWindow = ceramicPlatform.ceramicWindow;
            final scale = ceramicWindow.desktopScale;
            return new Point(ceramicWindow.x + point.x * scale, ceramicWindow.y + point.y * scale);
        }
        final origin = platformWindow.bounds().origin;
        return new Point(origin.x + point.x, origin.y + point.y);
    }

    public function fromDesktop(window:Window, position:Point):Null<Point> {
        if (window.isDestroyed())
            return null;
        final platformWindow = window.platformWindow;
        var x:Float;
        var y:Float;
        if (platformWindow == null) {
            final screen = ceramic.App.app.screen;
            if (ceramic.App.app.backend == null || !mainWindowOrigin())
                return null;
            final scale = mainWindowScale();
            final density = screen.nativeDensity;
            final nativeX = (position.x - this.position[0]) / scale * density;
            final nativeY = (position.y - this.position[1]) / scale * density;
            final reverse = @:privateAccess screen.reverseMatrix;
            x = reverse.transformX(nativeX, nativeY);
            y = reverse.transformY(nativeX, nativeY);
        }
        else {
            final ceramicPlatform = Std.downcast(platformWindow, CeramicPlatformWindow);
            if (ceramicPlatform != null) {
                final ceramicWindow = ceramicPlatform.ceramicWindow;
                final scale = ceramicWindow.desktopScale;
                x = (position.x - ceramicWindow.x) / scale;
                y = (position.y - ceramicWindow.y) / scale;
            }
            else {
                final origin = platformWindow.bounds().origin;
                x = position.x - origin.x;
                y = position.y - origin.y;
            }
        }
        window.screenToWindow(x, y, point);
        return new Point(point.x, point.y);
    }

    public function windowAt(position:Point):Null<Window> {
        final ceramicApp = ceramic.App.app;
        if (ceramicApp == null || ceramicApp.backend == null)
            return null;
        final target = ceramicApp.windowAtGlobalPoint(position.x, position.y);
        if (target == null)
            return null;
        if (target == ceramicApp.screen) {
            // The Glaze window of the screen in front at that point
            if (!mainWindowOrigin())
                return null;
            final screen = ceramicApp.screen;
            final scale = mainWindowScale();
            final density = screen.nativeDensity;
            final nativeX = (position.x - this.position[0]) / scale * density;
            final nativeY = (position.y - this.position[1]) / scale * density;
            final reverse = @:privateAccess screen.reverseMatrix;
            final x = reverse.transformX(nativeX, nativeY);
            final y = reverse.transformY(nativeX, nativeY);
            final windows = app.windows();
            var i = windows.length - 1;
            while (i >= 0) {
                final window = windows[i];
                final renderable = window.renderable;
                // (by its place alone: while an event of another OS window is dispatched, no visual of the screen
                // hits, and the move of a drag comes from the window the button went down in)
                if (!window.isDestroyed() && window.platformWindow == null && renderable.computedVisible && renderable.hits(x, y, true))
                    return window;
                i--;
            }
            // On the frame of the app window (its title bar): the window is still the
            // one under the pointer, which is outside of what the Glaze window shows
            if (x < 0 || y < 0 || x >= screen.width || y >= screen.height) {
                i = windows.length - 1;
                while (i >= 0) {
                    final window = windows[i];
                    if (!window.isDestroyed() && window.platformWindow == null && window.renderable.computedVisible)
                        return window;
                    i--;
                }
            }
            return null;
        }
        final window = CeramicPlatformWindow.glazeWindowOf(cast target);
        return window != null && window.app == app ? window : null;
    }

    public function captureMouse(enabled:Bool):Void {
        final ceramicApp = ceramic.App.app;
        if (ceramicApp != null && ceramicApp.backend != null) ceramicApp.captureMouse(enabled);
    }

    public function dragWindowOptions(bounds:Bounds):Null<glaze.Window.WindowOptions> {
        if (!CeramicPlatformWindow.supported())
            return null;
        return {
            width: bounds.size.width,
            height: bounds.size.height,
            active: false,
            bindInput: false,
            isResizable: false,
            nativeWindow: {
                title: '',
                x: Math.round(bounds.origin.x),
                y: Math.round(bounds.origin.y),
                width: bounds.size.width,
                height: bounds.size.height,
                resizable: false,
                borderless: true,
                utility: true,
                alwaysOnTop: true,
                focusable: false,
                ignoresMouse: true,
                transparent: true
            }
        };
    }

}

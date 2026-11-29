// Ported from gpui-pre-web 0.3.10: src/events.rs (click counting, key names, wheel deltas, modifiers)
// Original code Copyright 2022-2025 Zed Industries, Inc., licensed under Apache-2.0.
// Modified: rewritten in Haxe on top of Ceramic's input events. See NOTICE.md.
package glaze;

import ceramic.Key;
import ceramic.KeyCode;
import ceramic.KeyModifiers;

/**
 * The platform input bridge: converts Ceramic input (screen mouse events,
 * keyboard events, app focus) into GPUI `PlatformInput` and dispatches it
 * to the right `Window`, like a platform window would (GPUI's web
 * `events.rs`, Ceramic's `ImGuiSystem.bindInput()`).
 *
 * - Mouse events go to the topmost window whose renderable is under the
 *   pointer (in reverse creation order), with coordinates converted to the
 *   window space with `Window.screenToWindow()` (visual transform, window
 *   size and zoom: window space is logical pixels, density is handled by the
 *   renderable's `sceneScale`). While a button is pressed, events keep going
 *   to the window it was pressed on. Moving from a window to another sends
 *   `MouseExitEvent` to the previous one.
 * - Click counts follow GPUI's web platform: a press within 400ms and 5px of
 *   the previous one increments the count.
 * - Wheel deltas are pixels; Ceramic's positive y scrolls down, GPUI's
 *   positive y scrolls up, so deltas are negated. The touch phase of a
 *   scroll comes from `screen.mouseScrollPhase` (macOS native builds), like
 *   GPUI's macOS platform; it is `Moved` elsewhere (`touchPhaseOf`).
 * - Touches become raw `TouchEvent`s, like GPUI's web platform turns touch
 *   pointer events into `PlatformInput::Touch` (events.rs:236-600): GPUI's
 *   gesture recognizer in the window makes taps, pans with momentum, long
 *   presses and touch drags of them. Each touch gets an identifier that is
 *   never reused and goes to the window it started on. A cancelled touch
 *   (Ceramic `touchCancel`, followed by its `touchUp`) is `Cancelled`.
 * - Virtual keyboard: Ceramic asks, inside the browser's touch release
 *   handler, whether a tap lands on a text input
 *   (`input.textEditingTapFilter`); the answer comes from the text inputs
 *   painted in the last frame (`Window.textInputRegionAt`), so that the web
 *   backend can focus its hidden field within the gesture, as mobile
 *   browsers require (GPUI web events.rs:357-370, 497-530).
 * - Keyboard events go to the active window: the last window pressed with
 *   the mouse, or the last bound window. Modifier changes are sent as
 *   `ModifiersChangedEvent` first; modifier only keys are not sent as key
 *   events (like the web platform).
 * - The app going to background or its window losing the system focus
 *   (Ceramic `windowFocusChange`) deactivates the windows (focus events
 *   report an empty focus path), coming back reactivates the active one.
 * - Text input: each bound window gets a `TextInputBridge` (its
 *   `textInputPlatform`, unless one is already set) that receives the key
 *   downs and Ceramic's `textCommit` / `textComposition` events, and starts or
 *   stops Ceramic text editing when an input handler gains or loses focus.
 *   Ctrl + alt with a character (AltGr, outside macOS) is dispatched with
 *   `preferCharacterInput`.
 *
 * - A window with an OS window of its own (`Window.platformWindow`, see
 *   `WindowOptions.nativeWindow`) is not on the Ceramic screen: its mouse
 *   events come from its platform window, already in its coordinates
 *   (`windowMouseDown` and the other `windowMouse*` functions), it is hovered
 *   while the mouse is over its OS window, and it is active while its OS
 *   window has the keyboard focus of the system (`windowActiveChanged`).
 *   Keys and text go to the window whose OS window has the focus, or to the
 *   active window of the screen when the app window has it. The text input
 *   session of Ceramic belongs to the window that receives the keys
 *   (`TextInputBridge.keyWindowChanged`).
 *
 * - A drag that may leave its window (`AnyDrag.mayLeaveWindow`, ADD-021):
 *   the moves and the release the system gives to the window the button
 *   went down in are handed to `WindowDrag`, which dispatches them to the
 *   window of the app under the pointer too. Escape stops such a drag.
 *
 * Windows are bound when created with `bindInput: true` (the default).
 */
class GlazeInput extends ceramic.Entity {

    static var instance:Null<GlazeInput> = null;

    static final boundWindows:Array<Window> = [];

    /**
     * Binds the given window to Ceramic input.
     */
    public static function bind(window:Window):Void {
        if (boundWindows.indexOf(window) != -1)
            return;
        boundWindows.push(window);
        if (window.textInputPlatform == null) {
            window.textInputPlatform = new TextInputBridge(window);
        }
        if (instance == null || instance.destroyed) {
            instance = new GlazeInput();
        }
        if (window.platformWindow != null) {
            // Not on the screen: it gets the keys while its OS window has the focus
            if (window.isWindowActive()) instance.setNativeKeyWindow(window);
        }
        else if (instance.activeWindow == null) {
            instance.activeWindow = window;
        }
    }

    /**
     * Unbinds the given window.
     */
    public static function unbind(window:Window):Void {
        boundWindows.remove(window);
        final bridge = bridgeOf(window);
        if (bridge != null) {
            bridge.textInputStateChanged(FocusLost);
        }
        if (instance != null) {
            if (instance.activeWindow == window) instance.activeWindow = lastScreenWindow();
            if (instance.hoveredWindow == window) instance.hoveredWindow = null;
            if (instance.pressedWindow == window) instance.pressedWindow = null;
            if (instance.nativeHoveredWindow == window) instance.nativeHoveredWindow = null;
            if (instance.nativePressedWindow == window) {
                instance.nativePressedWindow = null;
                instance.nativePressedButton = null;
            }
            if (instance.lastClickWindow == window) instance.lastClickWindow = null;
            if (instance.nativeKeyWindow == window) instance.setNativeKeyWindow(null);
        }
    }

    /** The bound window shown in the Ceramic screen that was bound last. */
    static function lastScreenWindow():Null<Window> {
        var i = boundWindows.length - 1;
        while (i >= 0) {
            if (boundWindows[i].platformWindow == null)
                return boundWindows[i];
            i--;
        }
        return null;
    }

    /**
     * Whether the keys and the text typed now go to `window`: its OS window
     * has the keyboard focus, or, for a window shown in the Ceramic screen,
     * no other OS window of a Glaze window has it.
     */
    public static function receivesKeys(window:Window):Bool {
        final input = instance;
        if (input == null || input.destroyed)
            return window.platformWindow == null;
        return window.platformWindow != null ? input.nativeKeyWindow == window : input.nativeKeyWindow == null;
    }

    static inline function boundInput(window:Window):Null<GlazeInput> {
        final input = instance;
        return (input != null && !input.destroyed && !window.isDestroyed() && boundWindows.indexOf(window) != -1) ? input : null;
    }

    /**
     * A mouse button was pressed in the OS window of `window`
     * (`Window.platformWindow`), at `x`, `y` in Ceramic units from the top
     * left corner of its content. Called by the platform window.
     */
    public static function windowMouseDown(window:Window, buttonId:Int, x:Float, y:Float):Void {
        final input = boundInput(window);
        if (input != null) input.handleWindowMouseDown(window, buttonId, x, y);
    }

    /** A mouse button was released, for the OS window of `window` (see `windowMouseDown`). */
    public static function windowMouseUp(window:Window, buttonId:Int, x:Float, y:Float):Void {
        final input = boundInput(window);
        if (input != null) input.handleWindowMouseUp(window, buttonId, x, y);
    }

    /** The mouse moved over the OS window of `window`, or while a button pressed in it is held (see `windowMouseDown`). */
    public static function windowMouseMove(window:Window, x:Float, y:Float):Void {
        final input = boundInput(window);
        if (input != null) input.handleWindowMouseMove(window, x, y);
    }

    /**
     * Scrolling over the OS window of `window`, the mouse being at `x`, `y`
     * (see `windowMouseDown`), with the deltas of Ceramic's `mouseScroll`.
     */
    public static function windowMouseScroll(window:Window, x:Float, y:Float, deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit, phase:ceramic.ScrollPhase):Void {
        final input = boundInput(window);
        if (input != null) input.handleWindowMouseScroll(window, x, y, deltaX, deltaY, unit, phase);
    }

    /** The mouse left the OS window of `window`: its hover ends, unless a button pressed in it is held. */
    public static function windowMouseLeave(window:Window):Void {
        final input = boundInput(window);
        if (input != null) input.handleWindowMouseLeave(window);
    }

    /**
     * The OS window of `window` got or lost the keyboard focus of the
     * system: the window becomes active or inactive, and the keys go to it
     * while it has the focus. Called by `Window.platformWindowActiveChanged`.
     */
    public static function windowActiveChanged(window:Window, active:Bool):Void {
        final input = boundInput(window);
        if (input != null) {
            if (active) {
                input.setNativeKeyWindow(window);
            }
            else if (input.nativeKeyWindow == window) {
                input.heldKeys.clear();
                input.setNativeKeyWindow(null);
            }
        }
        window.setActive(active);
    }

    /**
     * Shows the given cursor style (Ceramic `screen.cursor`).
     */
    public static function setCursor(style:CursorStyle):Void {
        final app = ceramic.App.app;
        if (app == null || app.screen == null)
            return;
        app.screen.cursor = (cast style : Int);
    }

    /**
     * Makes `window` the window receiving keyboard events (when bound) and
     * activates it, unless the app window does not have the system focus:
     * then it becomes active when the app window gains it
     * (`CeramicWindowOperations.activate`).
     */
    public static function activateWindow(window:Window):Void {
        if (window.isDestroyed())
            return;
        if (instance != null && !instance.destroyed && boundWindows.indexOf(window) != -1) {
            final previous = instance.activeWindow;
            if (previous != window) {
                if (previous != null && !previous.isDestroyed()) previous.setActive(false);
                instance.activeWindow = window;
            }
        }
        final app = ceramic.App.app;
        if (app == null || app.screen == null || app.screen.windowFocused)
            window.setActive(true);
    }

    static function bridgeOf(window:Null<Window>):Null<TextInputBridge> {
        if (window == null || window.isDestroyed())
            return null;
        final platform = window.textInputPlatform;
        return Std.isOfType(platform, TextInputBridge) ? cast platform : null;
    }

    /**
     * The window receiving keyboard events.
     */
    public var activeWindow(default, null):Null<Window> = null;

    var hoveredWindow:Null<Window> = null;

    /** Screen position of the last mouse move, for the exit sent when the mouse leaves the app window */
    var lastMouseX:Float = 0;

    var lastMouseY:Float = 0;

    var pressedWindow:Null<Window> = null;

    var pressedButton:Null<MouseButton> = null;

    /** The window with an OS window of its own the mouse is over (see `windowMouseMove`) */
    var nativeHoveredWindow:Null<Window> = null;

    /** Where the mouse was last in `nativeHoveredWindow`, in its OS window */
    var nativeMouseX:Float = 0;

    var nativeMouseY:Float = 0;

    /** The window with an OS window of its own a button is pressed in: the system sends it the moves and the release */
    var nativePressedWindow:Null<Window> = null;

    var nativePressedButton:Null<MouseButton> = null;

    /** The mouse left `nativePressedWindow` while the button was held: its hover ends at the release */
    var nativeLeftWhilePressed:Bool = false;

    /**
     * The window whose OS window (not the app window) has the keyboard
     * focus of the system: it receives the keys and the text. Null when the
     * app window has the focus, or no window of the app.
     */
    public var nativeKeyWindow(default, null):Null<Window> = null;

    /** The window of the last press, for the click count (a press in another window starts at one) */
    var lastClickWindow:Null<Window> = null;

    var lastModifiers:Modifiers = Modifiers.none();

    var lastCapslock:Bool = false;

    final heldKeys:Map<Int, Bool> = new Map();

    // Click state (GPUI web `ClickState`)
    var lastClickX:Float = 0;
    var lastClickY:Float = 0;
    var lastClickTime:Float = -1000;
    var clickCount:Int = 0;

    final point:ceramic.Point = new ceramic.Point();

    /** Next touch identifier (never reused) */
    var nextTouchId:Int = 1;

    /** Active touches: Ceramic touch index to GPUI touch identifier */
    final touchIds:Map<Int, Int> = new Map();

    /** Active touches: Ceramic touch index to the window the touch started on */
    final touchWindows:Map<Int, Window> = new Map();

    function new() {
        super();
        final app = ceramic.App.app;
        final screen = app.screen;
        screen.onMouseMove(this, handleMouseMove);
        screen.onMouseDown(this, handleMouseDown);
        screen.onMouseUp(this, handleMouseUp);
        screen.onMouseScroll(this, handleMouseScroll);
        // Ceramic resamples smooth scrolling on the beat of the frames in Safari by
        // default, and on macOS native when the app asks (ceramic.Settings.wheelResampling). The scroll logic of GPUI is
        // unchanged: it receives the same total distance, in even steps.
        screen.onTouchDown(this, handleTouchDown);
        screen.onTouchMove(this, handleTouchMove);
        screen.onTouchUp(this, handleTouchUp);
        screen.onTouchCancel(this, handleTouchCancel);
        app.input.textEditingTapFilter = textEditingTapFilter;
        app.input.onKeyDown(this, key -> handleKey(key, true));
        app.input.onKeyUp(this, key -> handleKey(key, false));
        app.input.onTextCommit(this, text -> {
            final bridge = bridgeOf(keyWindow());
            if (bridge != null) bridge.textCommit(text);
        });
        app.input.onTextComposition(this, (text, start, length) -> {
            final bridge = bridgeOf(keyWindow());
            if (bridge != null) bridge.textComposition(text, start, length);
        });
        // Input events are emitted before the update: end of the batch
        app.onPreUpdate(this, _ -> {
            for (window in boundWindows) {
                final bridge = bridgeOf(window);
                if (bridge != null) bridge.flush();
            }
        });
        app.onBeginEnterBackground(this, () -> {
            heldKeys.clear();
            for (window in boundWindows) window.setActive(false);
            setNativeKeyWindow(null);
        });
        app.onBeginEnterForeground(this, () -> {
            if (activeWindow != null) activeWindow.setActive(true);
        });
        // The app window losing the system focus deactivates the windows,
        // like a native window resigning key; gaining it back reactivates
        // the active one
        // The mouse leaving the app window: no move comes after it, so the
        // window under it gets its MouseExitEvent now (GPUI's macOS
        // platform sends MouseExited), unless a button is held, in which
        // case the events keep going to the pressed window
        screen.onWindowMouseLeave(this, () -> {
            if (pressedWindow == null && hoveredWindow != null) updateHovered(null, lastMouseX, lastMouseY);
        });
        screen.onWindowFocusChange(this, focused -> {
            if (focused) {
                if (activeWindow != null && !activeWindow.isDestroyed()) activeWindow.setActive(true);
            }
            else {
                heldKeys.clear();
                // (a window with an OS window of its own follows the focus of that one)
                for (window in boundWindows) {
                    if (window.platformWindow == null) window.setActive(false);
                }
            }
        });
    }

/// Windows with an OS window of their own

    /**
     * The window receiving the keys and the text: the one whose OS window
     * has the keyboard focus, else the active window of the screen. Null
     * when the focus is in an OS window that shows no Glaze window.
     */
    public function keyWindow():Null<Window> {
        if (nativeKeyWindow != null)
            return nativeKeyWindow;
        if (ceramic.Window.everCreated && ceramic.App.app.focusedWindow != null)
            return glaze.platform.CeramicPlatformWindow.glazeWindowOf(ceramic.App.app.focusedWindow);
        return activeWindow;
    }

    function setNativeKeyWindow(window:Null<Window>):Void {
        if (nativeKeyWindow == window)
            return;
        nativeKeyWindow = window;
        // The text input session of Ceramic goes to the window that gets the
        // keys now: the others give it up first
        for (bound in boundWindows) {
            final bridge = bridgeOf(bound);
            if (bridge != null && !receivesKeys(bound)) bridge.keyWindowChanged(false);
        }
        for (bound in boundWindows) {
            final bridge = bridgeOf(bound);
            if (bridge != null && receivesKeys(bound)) bridge.keyWindowChanged(true);
        }
    }

    /** The mouse is over the OS window of `window` (null: over none). */
    function setNativeHovered(window:Null<Window>):Void {
        final previous = nativeHoveredWindow;
        if (previous == window)
            return;
        nativeHoveredWindow = window;
        if (previous != null && !previous.isDestroyed()) {
            previous.hovered = false;
            previous.dispatchEvent(new MouseExitEvent(toWindow(previous, nativeMouseX, nativeMouseY), nativePressedWindow == previous ? nativePressedButton : null, currentModifiers()));
        }
        if (window != null) {
            // The app window may not have told that the mouse left it
            if (pressedWindow == null && hoveredWindow != null) updateHovered(null, lastMouseX, lastMouseY);
            window.hovered = true;
            window.resetCursorStyle();
        }
        else if (hoveredWindow == null) {
            setCursor(Arrow);
        }
    }

    function handleWindowMouseMove(window:Window, x:Float, y:Float):Void {
        setNativeHovered(window);
        nativeMouseX = x;
        nativeMouseY = y;
        final button = nativePressedWindow == window ? nativePressedButton : null;
        // A drag that may leave its window goes to the window under the pointer (ADD-021)
        if (WindowDrag.isActive(window) && WindowDrag.mouseMove(window, toWindow(window, x, y), button, currentModifiers()))
            return;
        window.dispatchEvent(new MouseMoveEvent(toWindow(window, x, y), button, currentModifiers()));
    }

    function handleWindowMouseDown(window:Window, buttonId:Int, x:Float, y:Float):Void {
        setNativeHovered(window);
        nativeMouseX = x;
        nativeMouseY = y;
        final button = mouseButton(buttonId);
        nativePressedWindow = window;
        nativePressedButton = button;
        nativeLeftWhilePressed = false;
        // (the window becomes active when the system gives the focus to its
        // OS window, see `windowActiveChanged`)
        final position = toWindow(window, x, y);
        if (lastClickWindow != window) lastClickTime = -1000;
        final count = registerClick(position.x, position.y);
        lastClickWindow = window;
        window.dispatchEvent(new MouseDownEvent(button, position, currentModifiers(), count, false));
    }

    function handleWindowMouseUp(window:Window, buttonId:Int, x:Float, y:Float):Void {
        nativeMouseX = x;
        nativeMouseY = y;
        final left = nativePressedWindow == window && nativeLeftWhilePressed;
        if (nativePressedWindow == window) {
            nativePressedWindow = null;
            nativePressedButton = null;
            nativeLeftWhilePressed = false;
        }
        if (!WindowDrag.isActive(window) || !WindowDrag.mouseUp(window, mouseButton(buttonId), toWindow(window, x, y), currentModifiers(), clickCount))
            window.dispatchEvent(new MouseUpEvent(mouseButton(buttonId), toWindow(window, x, y), currentModifiers(), clickCount));
        if (left && nativeHoveredWindow == window) setNativeHovered(null);
    }

    function handleWindowMouseScroll(window:Window, x:Float, y:Float, deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit, phase:ceramic.ScrollPhase):Void {
        final position = toWindow(window, x, y);
        final zoom = window.zoom();
        if (zoom != 1.0 && unit != ceramic.ScrollUnit.LINES) {
            deltaX /= zoom;
            deltaY /= zoom;
        }
        window.dispatchEvent(new ScrollEvent(position, scrollDeltaOf(deltaX, deltaY, unit), currentModifiers(), touchPhaseOf(phase)));
    }

    function handleWindowMouseLeave(window:Window):Void {
        if (nativeHoveredWindow != window)
            return;
        if (nativePressedWindow == window) {
            // The moves keep coming until the release
            nativeLeftWhilePressed = true;
            return;
        }
        setNativeHovered(null);
    }

/// Mouse

    function windowAt(x:Float, y:Float):Null<Window> {
        var i = boundWindows.length - 1;
        while (i >= 0) {
            final window = boundWindows[i];
            final renderable = window.renderable;
            // (a window with an OS window of its own is not on the screen)
            if (!window.isDestroyed() && window.platformWindow == null && renderable.computedVisible && renderable.hits(x, y)) {
                return window;
            }
            i--;
        }
        return null;
    }

    inline function toWindow(window:Window, x:Float, y:Float):Point {
        window.screenToWindow(x, y, point);
        return new Point(point.x, point.y);
    }

    function currentModifiers():Modifiers {
        final mods:KeyModifiers = ceramic.App.app.input.modifiers;
        return Modifiers.of(mods.ctrl, mods.alt, mods.shift, mods.meta, false);
    }

    function updateHovered(window:Null<Window>, x:Float, y:Float):Void {
        if (window == hoveredWindow)
            return;
        final previous = hoveredWindow;
        hoveredWindow = window;
        if (previous != null && !previous.isDestroyed()) {
            previous.hovered = false;
            previous.dispatchEvent(new MouseExitEvent(toWindow(previous, x, y), pressedButton, currentModifiers()));
        }
        if (window != null) {
            // The mouse is back over the app window: no OS window of a
            // Glaze window has it anymore
            if (nativeHoveredWindow != null && nativePressedWindow == null) setNativeHovered(null);
            window.hovered = true;
            window.resetCursorStyle();
        }
        else if (nativeHoveredWindow == null) {
            setCursor(Arrow);
        }
    }

    function handleMouseMove(x:Float, y:Float):Void {
        lastMouseX = x;
        lastMouseY = y;
        final under = windowAt(x, y);
        updateHovered(under, x, y);
        final target = pressedWindow != null ? pressedWindow : under;
        if (target == null)
            return;
        if (WindowDrag.isActive(target) && WindowDrag.mouseMove(target, toWindow(target, x, y), pressedButton, currentModifiers()))
            return;
        target.dispatchEvent(new MouseMoveEvent(toWindow(target, x, y), pressedButton, currentModifiers()));
    }

    static function mouseButton(buttonId:Int):MouseButton {
        // Ceramic: LEFT = 0, MIDDLE = 1, RIGHT = 2 (like the DOM)
        return switch buttonId {
            case 1: Middle;
            case 2: Right;
            case 3: NavigateBack;
            case 4: NavigateForward;
            case _: Left;
        }
    }

    function registerClick(x:Float, y:Float):Int {
        final time = haxe.Timer.stamp() * 1000.0;
        final dx = x - lastClickX;
        final dy = y - lastClickY;
        final distance = Math.sqrt(dx * dx + dy * dy);
        if (time - lastClickTime < 400.0 && distance < 5.0) {
            clickCount++;
        }
        else {
            clickCount = 1;
        }
        lastClickX = x;
        lastClickY = y;
        lastClickTime = time;
        return clickCount;
    }

    function handleMouseDown(buttonId:Int, x:Float, y:Float):Void {
        final window = windowAt(x, y);
        updateHovered(window, x, y);
        if (window == null)
            return;
        final button = mouseButton(buttonId);
        pressedButton = button;
        pressedWindow = window;
        if (activeWindow != window) {
            if (activeWindow != null && !activeWindow.isDestroyed()) activeWindow.setActive(false);
            activeWindow = window;
        }
        window.setActive(true);
        final position = toWindow(window, x, y);
        final count = registerClick(position.x, position.y);
        lastClickWindow = window;
        window.dispatchEvent(new MouseDownEvent(button, position, currentModifiers(), count, false));
    }

    function handleMouseUp(buttonId:Int, x:Float, y:Float):Void {
        final window = pressedWindow != null ? pressedWindow : windowAt(x, y);
        pressedWindow = null;
        pressedButton = null;
        if (window == null || window.isDestroyed())
            return;
        if (!WindowDrag.isActive(window) || !WindowDrag.mouseUp(window, mouseButton(buttonId), toWindow(window, x, y), currentModifiers(), clickCount))
            window.dispatchEvent(new MouseUpEvent(mouseButton(buttonId), toWindow(window, x, y), currentModifiers(), clickCount));
        updateHovered(windowAt(x, y), x, y);
    }

    /**
     * Ceramic's `mouseScroll` carries the deltas as the device reports them,
     * which is what GPUI's platforms hand to `ScrollWheelEvent`: pixels for
     * a precise device (`ScrollDelta::Pixels`, trackpads, the browser's
     * `deltaMode` 0) and lines for a notched wheel (`ScrollDelta::Lines`,
     * converted with the line height where the scroll is applied). GPUI's
     * deltas are positive when the content moves down or right, the opposite
     * of the browser sign Ceramic uses, hence the negation (like the web
     * platform of GPUI).
     */
    function handleMouseScroll(deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit):Void {
        final screen = ceramic.App.app.screen;
        final window = windowAt(screen.mouseX, screen.mouseY);
        if (window == null)
            return;
        final position = toWindow(window, screen.mouseX, screen.mouseY);
        final zoom = window.zoom();
        if (zoom != 1.0 && unit != ceramic.ScrollUnit.LINES) {
            // A zoomed window (`Window.setZoom`): a distance on the screen is
            // that distance divided by the zoom in the window
            deltaX /= zoom;
            deltaY /= zoom;
        }
        window.dispatchEvent(new ScrollEvent(position, scrollDeltaOf(deltaX, deltaY, unit), currentModifiers(), touchPhaseOf(screen.mouseScrollPhase)));
    }

    /**
     * GPUI's `TouchPhase` for the phase of a Ceramic `mouseScroll`, like
     * GPUI's macOS platform reads `NSEvent.phase` (gpui_macos events.rs
     * 262-267): may begin and began are `Started`, ended is `Ended`,
     * everything else is `Moved`. GPUI ignores `momentumPhase`, so momentum
     * events (whose `phase` is none) are `Moved`, and so is a cancelled
     * gesture. Platforms without phases (`ScrollPhase.NONE`: the web,
     * Windows, Linux, a mouse wheel) give `Moved`, as before.
     */
    public static function touchPhaseOf(phase:ceramic.ScrollPhase):TouchPhase {
        return switch phase {
            case GESTURE_MAY_BEGIN | GESTURE_BEGAN: Started;
            case GESTURE_ENDED: Ended;
            case _: Moved;
        }
    }

    /** GPUI's `ScrollDelta` for a Ceramic `mouseScroll` (see `handleMouseScroll`). */
    public static function scrollDeltaOf(deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit):ScrollDelta {
        return unit == ceramic.ScrollUnit.LINES
            ? ScrollDelta.Lines(new Point(-deltaX, -deltaY))
            : ScrollDelta.Pixels(new Point(-deltaX, -deltaY));
    }

/// Touch

    function handleTouchDown(touchIndex:Int, x:Float, y:Float):Void {
        final window = windowAt(x, y);
        if (window == null)
            return;
        final id = nextTouchId++;
        touchIds.set(touchIndex, id);
        touchWindows.set(touchIndex, window);
        if (activeWindow != window) {
            if (activeWindow != null && !activeWindow.isDestroyed()) activeWindow.setActive(false);
            activeWindow = window;
        }
        window.setActive(true);
        window.dispatchEvent(new TouchEvent(id, Started, toWindow(window, x, y)));
    }

    function handleTouchMove(touchIndex:Int, x:Float, y:Float):Void {
        dispatchTouch(touchIndex, Moved, x, y, false);
    }

    function handleTouchUp(touchIndex:Int, x:Float, y:Float):Void {
        dispatchTouch(touchIndex, Ended, x, y, true);
    }

    function handleTouchCancel(touchIndex:Int, x:Float, y:Float):Void {
        dispatchTouch(touchIndex, Cancelled, x, y, true);
    }

    function dispatchTouch(touchIndex:Int, phase:TouchPhase, x:Float, y:Float, ends:Bool):Void {
        final id = touchIds.get(touchIndex);
        if (id == null)
            return;
        final window = touchWindows.get(touchIndex);
        if (ends) {
            touchIds.remove(touchIndex);
            touchWindows.remove(touchIndex);
        }
        if (window == null || window.isDestroyed())
            return;
        window.dispatchEvent(new TouchEvent(id, phase, toWindow(window, x, y)));
    }

    /**
     * Ceramic's `textEditingTapFilter`: whether a tap at (x, y) (screen
     * coordinates) lands on a text input accepting text in the last frame of
     * the window under it. When it does, that input's text assistance
     * preferences are applied first, so the keyboard opens configured for it.
     */
    function textEditingTapFilter(x:Float, y:Float):Bool {
        final window = windowAt(x, y);
        if (window == null)
            return false;
        final position = toWindow(window, x, y);
        return window.app.update(cx -> {
            final region = window.textInputRegionAt(position, cx);
            if (region == null)
                return false;
            TextInputBridge.applyConfiguration(region.handler.textInputConfiguration(window, cx));
            return true;
        });
    }

/// Keyboard

    /**
     * Escape while a drag that may leave its window is active stops it
     * (ADD-021): nothing is dropped, and the key goes no further.
     */
    function cancelsWindowDrag(key:Key, down:Bool):Bool {
        if (key.keyCode != KeyCode.ESCAPE)
            return false;
        for (window in boundWindows) {
            final drag = window.app.activeDrag;
            if (drag != null && drag.mayLeaveWindow && !window.isDestroyed()) {
                if (down) {
                    final source = drag.sourceWindow != null && !drag.sourceWindow.isDestroyed() ? drag.sourceWindow : window;
                    window.app.update(cx -> cx.stopActiveDrag(source));
                    ceramic.App.app.input.keyDownHandled = true;
                }
                return true;
            }
        }
        return false;
    }

    function handleKey(key:Key, down:Bool):Void {
        if (cancelsWindowDrag(key, down))
            return;
        final window = keyWindow();
        if (window == null || window.isDestroyed())
            return;

        final mods = key.modifiers;
        final modifiers = Modifiers.of(mods.ctrl, mods.alt, mods.shift, mods.meta, false);
        final capslock = mods.capsLock;
        if (modifiers != lastModifiers || capslock != lastCapslock) {
            lastModifiers = modifiers;
            lastCapslock = capslock;
            window.dispatchEvent(new ModifiersChangedEvent(modifiers, capslock));
        }

        final name = gpuiKey(key.keyCode);
        if (name == null || isModifierOnlyKey(name))
            return;

        final keyChar = computeKeyChar(name, key.keyChar, modifiers);
        final keystroke = new Keystroke(modifiers, name, keyChar);
        final code:Int = key.keyCode;
        if (down) {
            final isHeld = heldKeys.exists(code);
            heldKeys.set(code, true);
            // AltGr is reported as control + alt with the composed character
            final preferCharacterInput = keyChar != null && modifiers.control && modifiers.alt && !OperatingSystem.current.isMac();
            final event = new KeyDownEvent(keystroke, isHeld, preferCharacterInput);
            final bridge = bridgeOf(window);
            final result = bridge != null ? bridge.keyDown(event) : window.dispatchEvent(event);
            // Handled (or left to the IME while composing): a native menu
            // item with the same shortcut does not run, like on macOS where
            // the window gets key equivalents before the menu
            // (gpui-pre-macos src/window.rs handle_key_event)
            if (result == null || !result.propagate) {
                ceramic.App.app.input.keyDownHandled = true;
            }
        }
        else {
            heldKeys.remove(code);
            window.dispatchEvent(new KeyUpEvent(keystroke));
        }
    }

    static function isModifierOnlyKey(key:String):Bool {
        return switch key {
            case 'control' | 'alt' | 'shift' | 'platform' | 'capslock' | 'compose' | 'process': true;
            case _: false;
        }
    }

    /**
     * GPUI web `compute_key_char`: no character for command / control
     * combinations (except AltGr, reported as control + alt).
     */
    static function computeKeyChar(key:String, keyChar:Null<String>, modifiers:Modifiers):Null<String> {
        if ((modifiers.platform || modifiers.control) && !(modifiers.control && modifiers.alt)) {
            return null;
        }
        if (key == 'space') {
            return ' ';
        }
        return keyChar;
    }

    /**
     * Converts a Ceramic key code to a GPUI key name (lower case, like
     * `Keystroke.key`), or `null` for keys GPUI has no name for.
     */
    public static function gpuiKey(keyCode:KeyCode):Null<String> {
        return switch keyCode {
            case ENTER | KP_ENTER: 'enter';
            case ESCAPE: 'escape';
            case BACKSPACE: 'backspace';
            case TAB: 'tab';
            case SPACE: 'space';
            case DELETE: 'delete';
            case INSERT: 'insert';
            case HOME: 'home';
            case END: 'end';
            case PAGEUP: 'pageup';
            case PAGEDOWN: 'pagedown';
            case LEFT: 'left';
            case RIGHT: 'right';
            case UP: 'up';
            case DOWN: 'down';
            case LCTRL | RCTRL: 'control';
            case LSHIFT | RSHIFT: 'shift';
            case LALT | RALT: 'alt';
            case LMETA | RMETA: 'platform';
            case CAPSLOCK: 'capslock';
            case F1: 'f1';
            case F2: 'f2';
            case F3: 'f3';
            case F4: 'f4';
            case F5: 'f5';
            case F6: 'f6';
            case F7: 'f7';
            case F8: 'f8';
            case F9: 'f9';
            case F10: 'f10';
            case F11: 'f11';
            case F12: 'f12';
            case F13: 'f13';
            case F14: 'f14';
            case F15: 'f15';
            case F16: 'f16';
            case F17: 'f17';
            case F18: 'f18';
            case F19: 'f19';
            case F20: 'f20';
            case F21: 'f21';
            case F22: 'f22';
            case F23: 'f23';
            case F24: 'f24';
            case KP_0: '0';
            case KP_1: '1';
            case KP_2: '2';
            case KP_3: '3';
            case KP_4: '4';
            case KP_5: '5';
            case KP_6: '6';
            case KP_7: '7';
            case KP_8: '8';
            case KP_9: '9';
            case KP_PERIOD: '.';
            case KP_DIVIDE: '/';
            case KP_MULTIPLY: '*';
            case KP_MINUS: '-';
            case KP_PLUS: '+';
            case KP_EQUALS: '=';
            case _:
                final code:Int = keyCode;
                // Printable keys: SDL key codes are the unshifted character
                if (code >= 32 && code < 127) {
                    String.fromCharCode(code).toLowerCase();
                }
                else {
                    null;
                }
        }
    }

}

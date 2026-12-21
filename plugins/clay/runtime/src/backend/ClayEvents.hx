package backend;

import ceramic.IntBoolMap;
import ceramic.IntFloatMap;
import ceramic.IntIntMap;
import ceramic.IntMap;
import clay.Clay;
import clay.KeyCode;
import clay.ScanCode;
import clay.Types.AppEventType;
import clay.Types.GamepadDeviceEventType;
import clay.Types.ModState;
import clay.Types.TextEventType;
import clay.Types.WindowEventType;

using StringTools;

#if clay_sdl
import clay.sdl.SDL;
#end

/**
 * Event handler for the Clay backend that bridges low-level Clay engine events
 * to high-level Ceramic framework events.
 *
 * This class processes all input events from the Clay engine including:
 * - Mouse events (desktop/web platforms)
 * - Touch events (mobile platforms)
 * - Keyboard events
 * - Gamepad events with button mapping and axis-to-button conversion
 * - Application lifecycle events
 * - Window events
 * - Text input events
 *
 * Platform-specific behavior:
 * - Desktop (Mac/Windows/Linux): Mouse input only, no touch
 * - Mobile (iOS/Android): Touch input only, no mouse
 * - Web: Mouse input with optional gamepad button remapping
 *
 * The class includes gamepad normalization to ensure consistent button
 * mappings across different controller types and platforms.
 */
@:access(backend.Backend)
@:access(backend.Screen)
@:access(backend.Input)
@:access(backend.TextInput)
@:access(backend.Windows)
@:access(ceramic.App)
class ClayEvents extends clay.Events {

    /**
     * Internal value to store gamepad state.
     * Each gamepad can have up to 32 buttons/axes tracked.
     */
    inline static final GAMEPAD_STORAGE_SIZE:Int = 32;

    /** Reference to the main backend instance */
    var backend:backend.Backend;

    /** Cached screen density to detect changes */
    var lastDensity:Float = -1;
    /** Cached screen width to detect changes */
    var lastWidth:Float = -1;
    /** Cached screen height to detect changes */
    var lastHeight:Float = -1;

    // Don't handle touch on desktop, for now
    #if !(mac || windows || linux)
    /** Maps touch IDs to sequential indexes for consistent tracking */
    var touches:IntIntMap = new IntIntMap();
    /** Reverse mapping from indexes to touch IDs */
    var touchIndexes:IntIntMap = new IntIntMap();
    #end

    // Only handle mouse on desktop & web, for now
    #if (mac || windows || linux || web)
    /** Tracks which mouse buttons are currently pressed */
    var mouseDownButtons:IntBoolMap = new IntBoolMap();
    /** Current mouse X position in logical coordinates */
    var mouseX:Float = 0;
    /** Current mouse Y position in logical coordinates */
    var mouseY:Float = 0;
    #end

    /** Tracks currently connected gamepad IDs */
    var activeGamepads:IntBoolMap = new IntBoolMap();
    /** Temporarily tracks removed gamepads to prevent immediate re-detection */
    var removedGamepads:IntBoolMap = new IntBoolMap();

    #if !ceramic_no_ab_swap
    /** Tracks which gamepads need A/B button swapping (Nintendo controllers) */
    var swapAbGamepads:IntBoolMap = new IntBoolMap();
    #end
    #if !ceramic_no_xy_swap
    /** Tracks which gamepads need X/Y button swapping (Nintendo controllers) */
    var swapXyGamepads:IntBoolMap = new IntBoolMap();
    #end

    /** Maps gamepad axis IDs to virtual button IDs (for triggers) */
    var gamepadAxisToButton:IntIntMap = new IntIntMap();
    /** Remaps physical button IDs to standardized button IDs */
    var gamepadButtonMapping:IntIntMap = new IntIntMap();
    /** Stores pressed state for each gamepad button (packed storage) */
    var gamepadPressedValues:IntIntMap = new IntIntMap();

    #if !ceramic_no_axis_round
    /** Cached gamepad axis values for change detection (packed storage) */
    var gamepadAxisValues:IntFloatMap = new IntFloatMap();
    #end

    #if !ceramic_no_gyro_round
    /** Cached gyroscope values for change detection */
    var gamepadGyroValues:IntMap<Array<Float>> = new IntMap();
    #end

    /** Callback invoked when the event system is ready */
    var handleReady:()->Void;

    /** Whether gamepad input processing is enabled */
    var gamepadsEnabled:Bool = true;

    /**
     * Creates a new Clay events handler.
     * @param handleReady Callback invoked when the event system is ready
     */
    function new(handleReady:()->Void) {

        this.handleReady = handleReady;

        #if (ios || ceramic_no_gamepad)
        gamepadsEnabled = false;
        #end

        configureGamepadMapping();

    }

    /**
     * Configures gamepad button mapping to normalize differences between
     * SDL gamepad API and HTML5 gamepad API. This ensures consistent
     * button IDs across platforms.
     */
    function configureGamepadMapping() {

        #if !ceramic_no_remap_gamepad

        #if clay_sdl

        // Tweak a few values to make these match what we got with HTML5 gamepad API
        // This is expected to work on PS4 and Xbox gamepads for now.
        // (better support of more gamepad could be done later if needed though)

        gamepadButtonMapping.set(9, 4);
        gamepadButtonMapping.set(10, 5);
        gamepadAxisToButton.set(4, 6);
        gamepadAxisToButton.set(5, 7);
        gamepadButtonMapping.set(4, 8);
        gamepadButtonMapping.set(6, 9);
        gamepadButtonMapping.set(7, 10);
        gamepadButtonMapping.set(8, 11);
        gamepadButtonMapping.set(11, 12);
        gamepadButtonMapping.set(12, 13);
        gamepadButtonMapping.set(13, 14);
        gamepadButtonMapping.set(14, 15);
        // SDL_GAMEPAD_BUTTON_TOUCHPAD
        gamepadButtonMapping.set(20, 17);

        #end

        #end

    }

    /**
     * Called when the Clay engine is ready.
     * Initializes the backend reference and triggers the ready callback.
     */
    override function ready() {

        backend = ceramic.App.app.backend;

        // Keep screen size and density value to trigger
        // resize events that might be skipped by the engine
        lastDensity = Clay.app.screenDensity;
        lastWidth = Clay.app.screenWidth;
        lastHeight = Clay.app.screenHeight;

        handleReady();

        #if web
        // A restored WebGL context has lost the image of the canvas (render on demand)
        var canvas:Dynamic = (cast Clay.app.runtime:clay.web.WebRuntime).window;
        if (canvas != null) {
            canvas.addEventListener('webglcontextrestored', function(_) {
                ceramic.App.app.requestRender();
            });
        }
        #end

        backend.emitReady();

    }

    /**
     * A sound reached its end, was destroyed...
     */
    override function audioEvent(event:clay.audio.AudioEvent, handle:clay.audio.AudioHandle):Void {

        if (event == clay.audio.AudioEvent.END && backend != null) {
            @:privateAccess backend.audio.handleAudioEnd(handle);
        }

    }

    /**
     * Called every frame update.
     * @param delta Time elapsed since last frame in seconds
     */
    override function tick(delta:Float) {

        triggerResizeIfNeeded();

        backend.emitUpdate(delta);

        // Tells the runtime whether something renders continuously (always, without
        // `settings.renderOnDemand`): see `Settings.earlyTickOnInput`
        Clay.app.renderContinuous = ceramic.App.app.renderContinuous;

        // Throttled update rate at rest (see `Settings.idleUpdateRate`), with render on demand only
        var settings = ceramic.App.app.settings;
        var idleUpdateRate = settings.renderOnDemand ? settings.idleUpdateRate : 0;
        var config = Clay.app.config;
        config.idleUpdateRate = idleUpdateRate;
        if (idleUpdateRate > 0) {
            config.idleDelay = settings.idleDelay;
            Clay.app.nextWorkDelay = ceramic.App.app.nextTimerDelay();
        }
        // Asleep while the window is not visible (see `Settings.hiddenSleepDelay`), native only
        #if web
        config.hiddenSleepDelay = -1;
        #else
        config.hiddenSleepDelay = settings.hiddenSleepDelay;
        #end
        // Audio device stopped at rest (see `Settings.audioIdleStopDelay`), native only
        #if (clay_native && clay_soloud)
        Clay.app.audio.idleStopDelay = settings.audioIdleStopDelay;
        #end

    }

    /**
     * Whether something already asks for the next frame to be drawn.
     */
    override function renderPending():Bool {

        return ceramic.App.app.renderPending();

    }

    /**
     * Called when a frame needs to be rendered.
     */
    /**
     * Frames still to draw after a change of the window's size (see `windowEvent`).
     */
    var framesAfterResize:Int = 0;

    /**
     * Frames are drawn until this time (`haxe.Timer.stamp()`) after a change
     * of the window's size: macOS animates a zoom (the double click on the
     * title bar, the green button) after reporting the final size, at its
     * default pace of 0.2 seconds for each 150 points of height
     * (`NSWindowResizeTime`), and what a frame shows during the animation
     * may not stay: the frames drawn right after the event were the last
     * ones, and the window kept a picture of the former size (bottom left)
     * until a click or a blink of the caret asked for a frame.
     */
    var renderAfterResizeUntil:Float = -1;

    /** The height of the window in points at the last size change, -1 before any. */
    var lastWindowHeight:Float = -1;

    override function render() {

        backend.emitRender();

        // The frames right after a size change: the drawable of the window may only
        // take its new size one frame late (ANGLE over Metal checks the layer when it
        // gets a drawable), and with render on demand the first frame at the new size
        // would be the last one until something else asks for a frame
        if (framesAfterResize > 0) {
            framesAfterResize--;
            ceramic.App.app.requestRender();
        }
        else if (renderAfterResizeUntil > 0) {
            if (haxe.Timer.stamp() < renderAfterResizeUntil) ceramic.App.app.requestRender();
            else renderAfterResizeUntil = -1;
        }

        // Nothing was drawn (`settings.renderOnDemand`): nothing to swap or present
        if (ceramic.App.app.renderSkipped) {
            Clay.app.renderSkipped = true;
        }

    }

    #if clay_sdl

    /**
     * Handles raw SDL events for platform-specific functionality.
     * @param event The SDL event to process
     */
    override function sdlEvent(event:SDLEvent) {

        backend.emitSdlEvent(event);

    }

    #end

/// Internal

    /**
     * Checks if screen dimensions or density have changed and triggers
     * a resize event if needed. This handles cases where the engine
     * might miss resize events.
     */
    function triggerResizeIfNeeded():Void {

        var density = Clay.app.screenDensity;
        var width = Clay.app.screenWidth;
        var height = Clay.app.screenHeight;

        if (lastDensity != density || lastWidth != width || lastHeight != height) {

            lastDensity = density;
            lastWidth = width;
            lastHeight = height;

            backend.screen.emitResize();
        }

    }

    /**
     * Converts a normalized touch X position (0 to 1 across the window)
     * to logical coordinates, from the actual pixel width of the window
     * (the logical screen width is rounded up and may overflow it).
     */
    inline function touchX(x:Float):Float {

        return x * Clay.app.screenPixelWidth / Clay.app.screenDensity;

    }

    /**
     * Converts a normalized touch Y position (0 to 1 across the window)
     * to logical coordinates, from the actual pixel height of the window.
     */
    inline function touchY(y:Float):Float {

        return y * Clay.app.screenPixelHeight / Clay.app.screenDensity;

    }

/// Overrides

    /**
     * Handles application lifecycle events.
     * @param type The type of application event
     */
    override function appEvent(type:AppEventType) {

        switch type {
            case UNKNOWN:
            case TERMINATING:
                ceramic.App.app.emitTerminate();
            case LOW_MEMORY:
                ceramic.App.app.emitLowMemory();
            case WILL_ENTER_BACKGROUND:
                ceramic.App.app.emitBeginEnterBackground();
            case DID_ENTER_BACKGROUND:
                #if (ios || tvos || android)
                backend.mobileInBackground = true;
                #end
                ceramic.App.app.emitFinishEnterBackground();
            case WILL_ENTER_FOREGROUND:
                ceramic.App.app.emitBeginEnterForeground();
                #if (ios || tvos || android)
                backend.mobileInBackground = false;
                #end
            case DID_ENTER_FOREGROUND:
                ceramic.App.app.emitFinishEnterForeground();
        }

    }

    // Only handle mouse on desktop & web, for now
    #if (mac || windows || linux || web)

    /**
     * Handles mouse button press events.
     * Converts physical pixel coordinates to logical coordinates using screen density.
     * Ensures proper handling of multiple presses of the same button by triggering mouseUp first.
     *
     * Platform availability: Desktop (Mac/Windows/Linux) and Web only.
     *
     * @param x Physical X coordinate in pixels
     * @param y Physical Y coordinate in pixels
     * @param button Mouse button ID (0=left, 1=middle, 2=right)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event: an event of another
     *                 window than the main one goes to `backend.windows`, in the
     *                 logical coordinates of that window, and leaves the state kept
     *                 here for the main window alone (same for the other mouse events)
     */
    override function mouseDown(x:Int, y:Int, button:Int, timestamp:Float, windowId:Int) {

        if (backend.windows.isOtherWindow(windowId)) {
            // Another window than the main one (see `ceramic.Window`)
            backend.windows.handleMouseDown(windowId, x, y, button);
            return;
        }

        if (mouseDownButtons.exists(button)) {
            mouseUp(x, y, button, timestamp, windowId);
        }

        mouseX = x / Clay.app.screenDensity;
        mouseY = y / Clay.app.screenDensity;

        mouseDownButtons.set(button, true);
        backend.screen.emitMouseDown(button, mouseX, mouseY);

    }

    /**
     * Handles mouse button release events.
     * Converts physical pixel coordinates to logical coordinates using screen density.
     * Ignores mouse up events for buttons that weren't previously pressed down.
     *
     * Platform availability: Desktop (Mac/Windows/Linux) and Web only.
     *
     * @param x Physical X coordinate in pixels
     * @param y Physical Y coordinate in pixels
     * @param button Mouse button ID (0=left, 1=middle, 2=right)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function mouseUp(x:Int, y:Int, button:Int, timestamp:Float, windowId:Int) {

        if (backend.windows.isOtherWindow(windowId)) {
            backend.windows.handleMouseUp(windowId, x, y, button);
            return;
        }

        if (!mouseDownButtons.exists(button)) {
            return;
        }

        mouseX = x / Clay.app.screenDensity;
        mouseY = y / Clay.app.screenDensity;

        mouseDownButtons.remove(button);
        backend.screen.emitMouseUp(button, mouseX, mouseY);

    }

    /**
     * Handles mouse movement events.
     * Converts physical pixel coordinates to logical coordinates using screen density.
     * Updates internal mouse position tracking and emits movement events.
     *
     * Platform availability: Desktop (Mac/Windows/Linux) and Web only.
     *
     * @param x Physical X coordinate in pixels
     * @param y Physical Y coordinate in pixels
     * @param xrel Relative X movement in pixels (not used)
     * @param yrel Relative Y movement in pixels (not used)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function mouseMove(x:Int, y:Int, xrel:Int, yrel:Int, timestamp:Float, windowId:Int) {

        if (backend.windows.isOtherWindow(windowId)) {
            backend.windows.handleMouseMove(windowId, x, y);
            return;
        }

        mouseX = x / Clay.app.screenDensity;
        mouseY = y / Clay.app.screenDensity;

        backend.screen.emitMouseMove(mouseX, mouseY);

    }

    /**
     * Handles mouse wheel scroll events.
     * Passes through wheel delta values directly without coordinate transformation.
     *
     * Platform availability: Desktop (Mac/Windows/Linux) and Web only.
     *
     * @param x Horizontal scroll delta (positive = right, negative = left)
     * @param y Vertical scroll delta (positive = up, negative = down)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function mouseWheel(x:Float, y:Float, timestamp:Float, windowId:Int) {

        if (backend.windows.isOtherWindow(windowId)) {
            backend.windows.handleMouseWheel(windowId, x, y);
            return;
        }

        backend.screen.emitMouseWheel(x, y);

    }

    /**
     * Handles scroll events with the deltas as the device reports them
     * (see `ceramic.Screen.mouseScroll`).
     */
    override function mouseScroll(deltaX:Float, deltaY:Float, unit:Int, timestamp:Float, windowId:Int) {

        if (backend.windows.isOtherWindow(windowId)) {
            backend.windows.handleMouseScroll(windowId, deltaX, deltaY, unit);
            return;
        }

        // The phase of the gesture (macOS native builds), read by
        // ceramic.Screen through getMouseScrollPhase() while the event is emitted
        @:privateAccess backend.screen.mouseScrollPhase = Clay.app.input.mouseScrollPhase;
        backend.screen.emitMouseScroll(deltaX, deltaY, unit);
        @:privateAccess backend.screen.mouseScrollPhase = ceramic.ScrollPhase.NONE;

    }

    #end

    // Don't handle touch on desktop, for now
    #if !(mac || windows || linux)

    /**
     * Handles touch press events.
     * Maps platform-specific touch IDs to sequential indexes for consistent handling.
     * Converts normalized coordinates (0.0-1.0) to logical pixel coordinates.
     *
     * Platform availability: Mobile (iOS/Android) and other touch-enabled platforms.
     * Not available on desktop platforms.
     *
     * @param x Normalized X coordinate (0.0 to 1.0)
     * @param y Normalized Y coordinate (0.0 to 1.0)
     * @param dx Touch pressure or force (not used)
     * @param dy Touch size or area (not used)
     * @param touchId Platform-specific touch identifier
     * @param timestamp Event timestamp in seconds
     */
    override function touchDown(x:Float, y:Float, dx:Float, dy:Float, touchId:Int, timestamp:Float) {

        var index = 0;
        while (touchIndexes.exists(index)) {
            index++;
        }
        touches.set(touchId, index);
        touchIndexes.set(index, touchId);

        #if web
        // Inside the browser's handler (taps that open the virtual keyboard)
        @:privateAccess backend.textInput.handleWebTouchDown(touchId, touchX(x), touchY(y));
        #end

        backend.screen.emitTouchDown(
            index,
            touchX(x),
            touchY(y)
        );

    }

    /**
     * Handles touch release events.
     * Automatically handles missing touchDown events by calling touchDown first.
     * Converts normalized coordinates to logical pixel coordinates and cleans up touch tracking.
     *
     * Platform availability: Mobile (iOS/Android) and other touch-enabled platforms.
     * Not available on desktop platforms.
     *
     * @param x Normalized X coordinate (0.0 to 1.0)
     * @param y Normalized Y coordinate (0.0 to 1.0)
     * @param dx Touch pressure or force (not used)
     * @param dy Touch size or area (not used)
     * @param touchId Platform-specific touch identifier
     * @param timestamp Event timestamp in seconds
     */
    override function touchUp(x:Float, y:Float, dx:Float, dy:Float, touchId:Int, timestamp:Float) {

        if (!touches.exists(touchId)) {
            touchDown(x, y, dx, dy, touchId, timestamp);
        }
        var index = touches.get(touchId);

        #if web
        // Inside the browser's handler: a tap on an editable area focuses
        // the hidden textarea now, so that the virtual keyboard opens
        @:privateAccess backend.textInput.handleWebTouchUp(touchId, touchX(x), touchY(y));
        #end

        backend.screen.emitTouchUp(
            index,
            touchX(x),
            touchY(y)
        );

        touches.remove(touchId);
        touchIndexes.remove(index);

    }

    /**
     * Handles touch movement events.
     * Automatically handles missing touchDown events by calling touchDown first.
     * Converts normalized coordinates to logical pixel coordinates.
     *
     * Platform availability: Mobile (iOS/Android) and other touch-enabled platforms.
     * Not available on desktop platforms.
     *
     * @param x Normalized X coordinate (0.0 to 1.0)
     * @param y Normalized Y coordinate (0.0 to 1.0)
     * @param dx Touch pressure or force (not used)
     * @param dy Touch size or area (not used)
     * @param touchId Platform-specific touch identifier
     * @param timestamp Event timestamp in seconds
     */
    override function touchMove(x:Float, y:Float, dx:Float, dy:Float, touchId:Int, timestamp:Float) {

        if (!touches.exists(touchId)) {
            touchDown(x, y, dx, dy, touchId, timestamp);
        }
        var index = touches.get(touchId);

        #if web
        @:privateAccess backend.textInput.handleWebTouchMove(touchId, touchX(x), touchY(y));
        #end

        backend.screen.emitTouchMove(
            index,
            touchX(x),
            touchY(y)
        );

    }

    /**
     * Handles touches taken over by the system (native gesture, touch removed):
     * no touch up follows for them. Frees the touch index like `touchUp`.
     *
     * @param x Normalized X coordinate (0.0 to 1.0)
     * @param y Normalized Y coordinate (0.0 to 1.0)
     * @param dx Not used
     * @param dy Not used
     * @param touchId Platform-specific touch identifier
     * @param timestamp Event timestamp in seconds
     */
    override function touchCancel(x:Float, y:Float, dx:Float, dy:Float, touchId:Int, timestamp:Float) {

        if (!touches.exists(touchId)) {
            return;
        }
        var index = touches.get(touchId);

        #if web
        @:privateAccess backend.textInput.handleWebTouchCancel(touchId);
        #end

        backend.screen.emitTouchCancel(
            index,
            touchX(x),
            touchY(y)
        );

        touches.remove(touchId);
        touchIndexes.remove(index);

    }

    #end

    /**
     * Handles keyboard key press events.
     * Emits both input events for game logic and text input events for text editing.
     * Supports key repeating when a key is held down.
     *
     * @param keyCode Virtual key code representing the key's logical meaning
     * @param scanCode Physical scan code representing the key's hardware position
     * @param repeat Whether this is a repeat event from holding the key down
     * @param mod Modifier key state (Shift, Ctrl, Alt, etc.)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function keyDown(keyCode:KeyCode, scanCode:ScanCode, repeat:Bool, mod:ModState, timestamp:Float, windowId:Int) {

        final modifiers = keyModifiers(mod);
        final char = keyChar(scanCode, mod, modifiers);
        backend.input.emitKeyDown({
            keyCode: (keyCode:Int),
            scanCode: (scanCode:Int),
            modifiers: modifiers,
            keyChar: char
        });

        #if web
        if (backend.textInput.textEditing) {
            backend.textInput.handleWebKeyDown(char);
        }
        if (ElectronRunner.electronRunner != null) {
            // The shortcut of an item of Electron's menu bar: after the key
            // down, as on native builds (see Screen.electronMenuKeyDown)
            backend.screen.electronMenuKeyDown((keyCode:Int), (modifiers:Int));
        }
        #end

        backend.textInput.handleKeyDown(keyCode, scanCode);

    }

    /**
     * Handles keyboard key release events.
     * Emits both input events for game logic and text input events for text editing.
     *
     * @param keyCode Virtual key code representing the key's logical meaning
     * @param scanCode Physical scan code representing the key's hardware position
     * @param repeat Should always be false for key up events
     * @param mod Modifier key state (Shift, Ctrl, Alt, etc.)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function keyUp(keyCode:KeyCode, scanCode:ScanCode, repeat:Bool, mod:ModState, timestamp:Float, windowId:Int) {

        final modifiers = keyModifiers(mod);
        backend.input.emitKeyUp({
            keyCode: (keyCode:Int),
            scanCode: (scanCode:Int),
            modifiers: modifiers,
            keyChar: keyChar(scanCode, mod, modifiers)
        });

        backend.textInput.handleKeyUp(keyCode, scanCode);

    }

    /**
     * Converts clay modifier state to ceramic key modifiers.
     * @param mod Modifier key state from clay
     * @return The matching `KeyModifiers` flags
     */
    function keyModifiers(mod:ModState):ceramic.KeyModifiers {

        if (mod == null) return ceramic.KeyModifiers.NONE;

        var result:Int = 0;
        if (mod.shift || mod.lshift || mod.rshift) result |= ceramic.KeyModifiers.SHIFT;
        if (mod.ctrl || mod.lctrl || mod.rctrl) result |= ceramic.KeyModifiers.CTRL;
        if (mod.alt || mod.lalt || mod.ralt) result |= ceramic.KeyModifiers.ALT;
        if (mod.meta || mod.lmeta || mod.rmeta) result |= ceramic.KeyModifiers.META;
        if (mod.caps) result |= ceramic.KeyModifiers.CAPS_LOCK;
        if (mod.num) result |= ceramic.KeyModifiers.NUM_LOCK;
        return result;

    }

    /**
     * Character produced by the given key with the current keyboard layout and
     * modifiers, or `null` if the key doesn't produce any (see `ceramic.Key.keyChar`).
     */
    function keyChar(scanCode:ScanCode, mod:ModState, modifiers:ceramic.KeyModifiers):String {

        // Control and meta shortcuts are not text, except control + alt (AltGr on windows)
        if ((modifiers.meta || modifiers.ctrl) && !(modifiers.ctrl && modifiers.alt)) return null;

        #if web

        final ev = Clay.app.runtime.currentKeyEvent;
        if (ev == null) return null;
        final key:String = ev.key;
        if (key == null || key.length == 0) return null;
        // A single code point (one or two UTF-16 units): a printable character.
        // Named keys ('Enter', 'ArrowLeft', 'Dead'...) are longer.
        final code = key.charCodeAt(0);
        if (key.length == 1 || (key.length == 2 && code >= 0xD800 && code <= 0xDBFF)) {
            return key;
        }
        return null;

        #elseif clay_sdl

        // Rebuild the SDL modifier mask that matters for the produced character
        var sdlMod:Int = 0;
        if (modifiers.shift) sdlMod |= SDL.SDL_KMOD_LSHIFT;
        if (modifiers.alt) sdlMod |= SDL.SDL_KMOD_LALT;
        if (modifiers.ctrl) sdlMod |= SDL.SDL_KMOD_LCTRL;
        if (modifiers.capsLock) sdlMod |= SDL.SDL_KMOD_CAPS;
        if (modifiers.numLock) sdlMod |= SDL.SDL_KMOD_NUM;
        if (mod != null && mod.mode) sdlMod |= SDL.SDL_KMOD_MODE;
        final code:Int = untyped __cpp__('(int)SDL_GetKeyFromScancode((SDL_Scancode){0}, (SDL_Keymod){1}, false)', (scanCode:Int), sdlMod);
        // Non printable keys have SDLK_SCANCODE_MASK (1 << 30) set, or are control characters
        if (code < 0x20 || code == 0x7F || (code & 0x40000000) != 0) return null;
        return String.fromCharCode(code);

        #else

        return null;

        #end

    }

    /**
     * Configures gamepad-specific settings based on controller type.
     * Gamepad buttons are positional (`GamepadButton.A` is the bottom face button), so the
     * gamepads that report their face buttons by label get them swapped back to positions:
     * Retroid Pocket handhelds, and on web the Nintendo gamepads that the browser does not
     * give with the standard (positional) mapping.
     * @param id Gamepad ID
     * @param name Gamepad name/identifier string
     */
    function _configureGamepad(id:Int, name:String) {

        #if !(ceramic_no_ab_swap && ceramic_no_xy_swap)
        if (name != null) {
            var lowerName = name.toLowerCase();
            if (#if web ((lowerName.indexOf(' vendor: 057e ') != -1 || lowerName.startsWith('057e-')) && !hasStandardMapping(id)) || #end lowerName.contains('retroid pocket controller')) {
                // Face buttons reported by label (Nintendo layout), swap A & B buttons and X & Y buttons
                #if !ceramic_no_ab_swap
                swapAbGamepads.set(id, true);
                #end
                #if !ceramic_no_xy_swap
                swapXyGamepads.set(id, true);
                #end
            }
            else {
                #if !ceramic_no_ab_swap
                swapAbGamepads.set(id, false);
                #end
                #if !ceramic_no_xy_swap
                swapXyGamepads.set(id, false);
                #end
            }
        }
        else {
            #if !ceramic_no_ab_swap
            swapAbGamepads.set(id, false);
            #end
            #if !ceramic_no_xy_swap
            swapXyGamepads.set(id, false);
            #end
        }
        #end

    }

    #if web
    /**
     * Whether the browser gives this gamepad with the "standard" mapping, where buttons are
     * positional (W3C Gamepad: button 0 is the bottom button of the right cluster).
     */
    function hasStandardMapping(id:Int):Bool {

        final list = js.Browser.navigator.getGamepads != null ? js.Browser.navigator.getGamepads() : null;
        if (list != null) {
            for (gamepad in list) {
                if (gamepad != null && gamepad.index == id) {
                    return gamepad.mapping == js.html.GamepadMappingType.STANDARD;
                }
            }
        }
        return false;

    }
    #end

    /**
     * Handles gamepad analog stick and trigger movement events.
     * Auto-enables gamepads on first input. Converts triggers to button presses when value >= 0.5.
     * Rounds axis values to reduce noise and only emits events when values change meaningfully.
     *
     * Platform behavior:
     * - Desktop: Full gamepad support with axis-to-button mapping for triggers
     * - Web: Gamepad support with potential button remapping for Nintendo controllers
     * - iOS: Disabled by default
     *
     * @param id Gamepad device ID (0-3 typically)
     * @param axisId Axis identifier (0=left stick X, 1=left stick Y, 2=right stick X, etc.)
     * @param value Axis value from -1.0 to 1.0 (or 0.0 to 1.0 for triggers)
     * @param timestamp Event timestamp in seconds
     */
    override function gamepadAxis(id:Int, axisId:Int, value:Float, timestamp:Float) {

        if (!gamepadsEnabled) return;

        if (!activeGamepads.exists(id) && !removedGamepads.exists(id)) {
            activeGamepads.set(id, true);
            var name = Clay.app.runtime.getGamepadName(id);
            _configureGamepad(id, name);
            backend.input.emitGamepadEnable(id, name);
        }

        if (gamepadAxisToButton.exists(axisId)) {
            var buttonId = gamepadAxisToButton.get(axisId);
            var pressed = value >= 0.5;
            if (pressed) {
                if (gamepadPressedValues.get(id * GAMEPAD_STORAGE_SIZE + buttonId) != 1) {
                    gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + buttonId, 1);
                    backend.input.emitGamepadDown(id, buttonId);
                }
            }
            else {
                if (gamepadPressedValues.get(id * GAMEPAD_STORAGE_SIZE + buttonId) == 1) {
                    gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + buttonId, 0);
                    backend.input.emitGamepadUp(id, buttonId);
                }
            }
        }

        #if !ceramic_no_axis_round
        var prevValue = gamepadAxisValues.get(id * GAMEPAD_STORAGE_SIZE + axisId);
        var newValue = Math.round(value * 100.0) / 100.0;
        if (Math.abs(prevValue - newValue) > 0.01) {
            gamepadAxisValues.set(id * GAMEPAD_STORAGE_SIZE + axisId, newValue);
            backend.input.emitGamepadAxis(id, axisId, newValue);
        }
        #else
        backend.input.emitGamepadAxis(id, axisId, value);
        #end

    }

    /**
     * Handles gamepad button press events.
     * Auto-enables gamepads on first input and applies platform-specific button remapping.
     * Prevents duplicate button press events and handles Nintendo controller button swapping on web.
     *
     * Button mapping:
     * - Standard: 0=A, 1=B, 2=X, 3=Y, 4=LB, 5=RB, etc.
     * - Nintendo on Web: A/B and X/Y positions are swapped to match Nintendo layout
     * - SDL platforms: Uses custom mapping to match HTML5 gamepad API
     *
     * @param id Gamepad device ID (0-3 typically)
     * @param buttonId Physical button identifier from the platform
     * @param value Button pressure (0.0 to 1.0, usually 0.0 or 1.0 for digital buttons)
     * @param timestamp Event timestamp in seconds
     */
    override function gamepadDown(id:Int, buttonId:Int, value:Float, timestamp:Float) {

        if (!gamepadsEnabled) return;

        if (!activeGamepads.exists(id) && !removedGamepads.exists(id)) {
            activeGamepads.set(id, true);
            for (i in 0...GAMEPAD_STORAGE_SIZE) {
                gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + i, 0);
            }
            var name = Clay.app.runtime.getGamepadName(id);
            _configureGamepad(id, name);
            backend.input.emitGamepadEnable(id, name);
        }

        if (gamepadButtonMapping.exists(buttonId)) {
            buttonId = gamepadButtonMapping.get(buttonId);
        }

        #if !ceramic_no_ab_swap
        // Swap A & B button if needed
        if (buttonId == 0 || buttonId == 1) {
            if (swapAbGamepads.get(id)) {
                buttonId = (buttonId == 1) ? 0 : 1;
            }
        }
        #end

        #if !ceramic_no_xy_swap
        // Swap X & Y button if needed
        if (buttonId == 2 || buttonId == 3) {
            if (swapXyGamepads.get(id)) {
                buttonId = (buttonId == 2) ? 3 : 2;
            }
        }
        #end

        if (gamepadPressedValues.get(id * GAMEPAD_STORAGE_SIZE + buttonId) != 1) {
            gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + buttonId, 1);
            backend.input.emitGamepadDown(id, buttonId);
        }

    }

    /**
     * Handles gamepad button release events.
     * Auto-enables gamepads on first input and applies the same button remapping as gamepadDown.
     * Only emits events for buttons that were previously pressed to prevent spurious releases.
     *
     * Uses identical button mapping logic to gamepadDown to ensure consistent behavior.
     *
     * @param id Gamepad device ID (0-3 typically)
     * @param buttonId Physical button identifier from the platform
     * @param value Button pressure (usually 0.0 for button release)
     * @param timestamp Event timestamp in seconds
     */
    override function gamepadUp(id:Int, buttonId:Int, value:Float, timestamp:Float) {

        if (!gamepadsEnabled) return;

        if (!activeGamepads.exists(id) && !removedGamepads.exists(id)) {
            activeGamepads.set(id, true);
            for (i in 0...GAMEPAD_STORAGE_SIZE) {
                gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + i, 0);
            }
            var name = Clay.app.runtime.getGamepadName(id);
            _configureGamepad(id, name);
            backend.input.emitGamepadEnable(id, name);
        }

        if (gamepadButtonMapping.exists(buttonId)) {
            buttonId = gamepadButtonMapping.get(buttonId);
        }

        #if !ceramic_no_ab_swap
        // Swap A & B button if needed
        if (buttonId == 0 || buttonId == 1) {
            if (swapAbGamepads.get(id)) {
                buttonId = (buttonId == 1) ? 0 : 1;
            }
        }
        #end

        #if !ceramic_no_xy_swap
        // Swap X & Y button if needed
        if (buttonId == 2 || buttonId == 3) {
            if (swapXyGamepads.get(id)) {
                buttonId = (buttonId == 2) ? 3 : 2;
            }
        }
        #end

        if (gamepadPressedValues.get(id * GAMEPAD_STORAGE_SIZE + buttonId) == 1) {
            gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + buttonId, 0);
            backend.input.emitGamepadUp(id, buttonId);
        }

    }

    /**
     * Handles gamepad gyroscope/motion sensor events.
     * Auto-enables gamepads on first input and applies scaling to convert raw sensor data
     * to degrees per second. On web with native bridge, this is handled elsewhere.
     *
     * The scaling factor (360.0 / 1550.0) converts platform-specific gyro units
     * to standard degrees per second for consistent cross-platform behavior.
     *
     * Platform availability:
     * - Desktop: Gyro data from supported controllers (PS4, PS5, Switch Pro)
     * - Web: Available unless ceramic_native_bridge is used
     * - Mobile: Depends on controller support
     *
     * @param id Gamepad device ID
     * @param dx Gyro rotation rate around X-axis (raw platform units)
     * @param dy Gyro rotation rate around Y-axis (raw platform units)
     * @param dz Gyro rotation rate around Z-axis (raw platform units)
     * @param timestamp Event timestamp in seconds
     */
    override function gamepadGyro(id:Int, dx:Float, dy:Float, dz:Float, timestamp:Float) {

        #if (web && ceramic_native_bridge)

        // Will use native bridge instead

        #else

        if (!gamepadsEnabled) return;

        if (!activeGamepads.exists(id) && !removedGamepads.exists(id)) {
            activeGamepads.set(id, true);
            for (i in 0...GAMEPAD_STORAGE_SIZE) {
                gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + i, 0);
            }
            var name = Clay.app.runtime.getGamepadName(id);
            _configureGamepad(id, name);
            backend.input.emitGamepadEnable(id, name);
        }

        var scale = 360.0 / 1550.0;
        backend.input.emitGamepadGyro(
            id,
            dx * scale,
            dy * scale,
            dz * scale
        );

        #end

    }

    /**
     * Handles gamepad connection and disconnection events.
     * Manages gamepad lifecycle including proper cleanup of pressed buttons on disconnect
     * and initialization of button state on connect. Uses temporary tracking to prevent
     * immediate re-detection of removed gamepads.
     *
     * When a gamepad is removed:
     * - All pressed buttons are released with gamepadUp events
     * - The gamepad is disabled and marked as temporarily removed
     * - Removal tracking is cleared on the next frame update
     *
     * When a gamepad is added:
     * - Button state is initialized to all unpressed
     * - Gamepad-specific configuration is applied (button swapping, etc.)
     * - The gamepad is enabled and ready for input
     *
     * @param id Gamepad device ID
     * @param name Gamepad name/identifier string for device detection
     * @param type Device event type (DEVICE_ADDED or DEVICE_REMOVED)
     * @param timestamp Event timestamp in seconds
     */
    override function gamepadDevice(id:Int, name:String, type:GamepadDeviceEventType, timestamp:Float) {

        if (!gamepadsEnabled) return;

        if (type == GamepadDeviceEventType.DEVICE_REMOVED) {
            if (activeGamepads.exists(id)) {
                for (i in 0...GAMEPAD_STORAGE_SIZE) {
                    if (gamepadPressedValues.get(id * GAMEPAD_STORAGE_SIZE + i) == 1) {
                        backend.input.emitGamepadUp(id, i);
                        gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + i, 0);
                    }
                }
                backend.input.emitGamepadDisable(id);
                activeGamepads.remove(id);
                removedGamepads.set(id, true);
                ceramic.App.app.onceUpdate(null, function(_) {
                    removedGamepads.remove(id);
                });
            }
        }
        else if (type == GamepadDeviceEventType.DEVICE_ADDED) {
            if (!activeGamepads.exists(id)) {
                activeGamepads.set(id, true);
                for (i in 0...GAMEPAD_STORAGE_SIZE) {
                    gamepadPressedValues.set(id * GAMEPAD_STORAGE_SIZE + i, 0);
                }
                removedGamepads.remove(id);
                var name = Clay.app.runtime.getGamepadName(id);
                _configureGamepad(id, name);
                backend.input.emitGamepadEnable(id, name);
            }
        }

    }

    /**
     * Handles text input events for text editing functionality.
     * Only processes text input when text input mode is active, allowing for
     * proper text editing in text fields while ignoring text when not needed.
     *
     * This is separate from keyboard events and provides the actual character input
     * including support for international keyboards, input methods, and composed text.
     *
     * When text editing is active (`ceramic.Input.startTextEditing()`), these events are
     * also forwarded as `textComposition` (EDIT) and `textCommit` (INPUT) events.
     *
     * @param text The text string that was input (may be multiple characters)
     * @param start Cursor position inside the composed text (EDIT events)
     * @param length Selection length inside the composed text (EDIT events)
     * @param type Type of text event (input, editing, etc.)
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that received the event
     */
    override function text(text:String, start:Int, length:Int, type:TextEventType, timestamp:Float, windowId:Int) {

        if (backend.textInput.inputActive) {
            backend.textInput.handleTextInput(text);
        }

        if (backend.textInput.textEditing) {
            // Composition (EDIT) and committed text (INPUT), kept apart
            backend.textInput.handleTextEditingEvent(text, start, length, type);
        }

    }

    /**
     * Handles window-related events such as focus changes, resize, and fullscreen transitions.
     * Most events are handled automatically by the Clay engine, but fullscreen state changes
     * need to be synchronized with the Ceramic app settings, and focus changes are
     * forwarded to the screen (`windowFocusChange`).
     *
     * Fullscreen events:
     * - ENTER_FULLSCREEN: Updates app settings to reflect fullscreen state
     * - EXIT_FULLSCREEN: Updates app settings to reflect windowed state
     *
     * Other events (SHOWN, HIDDEN, MINIMIZED, etc.) are currently not handled but
     * could be extended for application-specific window management needs.
     *
     * @param type The type of window event that occurred
     * @param timestamp Event timestamp in seconds
     * @param windowId ID of the window that generated the event
     * @param x X coordinate data (usage depends on event type)
     * @param y Y coordinate data (usage depends on event type)
     */
    /**
     * An item of the native menu bar was chosen.
     * @param id The `id` of the `ceramic.MenuItem`
     */
    override function menuAction(id:Int) {

        backend.screen.emitMenuAction(id);

    }

    /**
     * The key down just emitted matches the shortcut of a native menu bar
     * item: the screen runs the item if the app did not handle the key.
     * @param id The `id` of the `ceramic.MenuItem`
     */
    override function menuKeyEquivalent(id:Int) {

        backend.screen.emitMenuKeyEquivalent(id);

    }

    /**
     * Files were dropped on a window of the app, or handed to the app by the
     * system (see `ceramic.App.filesDropped`).
     * @param paths The absolute paths of the files
     * @param windowId The window they were dropped on, 0 when on none
     */
    override function filesDropped(paths:Array<String>, windowId:Int) {

        backend.windows.emitFilesDropped(windowId, paths);

    }

    /** Files dragged from outside the app entered a window (see `ceramic.App.filesDragEnter`). */
    override function filesDragEnter(x:Int, y:Int, count:Int, windowId:Int) {

        final windows = backend.windows;
        windows.emitFilesDragEnter(windowId, windows.pointsOf(windowId, x), windows.pointsOf(windowId, y), count);

    }

    /** Files dragged over a window moved (see `ceramic.App.filesDragMove`). */
    override function filesDragMove(x:Int, y:Int, windowId:Int) {

        final windows = backend.windows;
        windows.emitFilesDragMove(windowId, windows.pointsOf(windowId, x), windows.pointsOf(windowId, y));

    }

    /** Files dragged over a window left it (see `ceramic.App.filesDragLeave`). */
    override function filesDragLeave(windowId:Int) {

        backend.windows.emitFilesDragLeave(windowId);

    }

    /** Files were dropped on a window at a position (see `ceramic.App.filesDroppedAt`). */
    override function filesDroppedAt(paths:Array<String>, x:Int, y:Int, windowId:Int) {

        final windows = backend.windows;
        windows.emitFilesDroppedAt(windowId, paths, windows.pointsOf(windowId, x), windows.pointsOf(windowId, y));

    }

    /**
     * The light or dark theme of the system changed.
     * @param dark Whether the system now uses a dark theme
     */
    override function systemThemeChange(dark:Bool) {

        backend.screen.emitSystemAppearanceChange(dark ? ceramic.SystemAppearance.DARK : ceramic.SystemAppearance.LIGHT);

    }

    /**
     * The user's scrollbar preference changed.
     * @param autoHide Whether scrollbars should only show while scrolling
     */
    override function autoHideScrollbarsChange(autoHide:Bool) {

        backend.screen.emitAutoHideScrollbarsChange(autoHide);

    }

    /**
     * A menu of the native menu bar, or the dock menu, opens.
     */
    override function menuWillOpen() {

        backend.screen.emitMenuWillOpen();

    }

    /**
     * The system validates a native menu bar item (synchronous).
     * @param id The `id` of the `ceramic.MenuItem`
     * @return Whether the item can be chosen
     */
    override function menuItemEnabled(id:Int):Bool {

        return @:privateAccess backend.screen.isMenuItemEnabled(id);

    }

    /** The main window is hidden (tracked from its own events). */
    var mainWindowHidden:Bool = false;

    /** The main window is minimized (tracked from its own events). */
    var mainWindowMinimized:Bool = false;

    /** The main window is fully covered or on another space (tracked from its own events). */
    var mainWindowOccluded:Bool = false;

    override function windowEvent(type:WindowEventType, timestamp:Float, windowId:Int, x:Int, y:Int) {

        // Every window event requests a render (render on demand): shown, exposed,
        // moved to another display, resized (a resized canvas is cleared on web),
        // restored, focus...
        if (ceramic.App.app != null) {
            ceramic.App.app.requestRender();
        }

        if (backend.windows.isOtherWindow(windowId)) {
            // Another window than the main one (see `ceramic.Window`): nothing of the
            // state of the main window (focus, size, fullscreen setting) is touched
            switch type {
                case RESIZED | SIZE_CHANGED | MAXIMIZED | RESTORED | EXPOSED | ENTER_FULLSCREEN | EXIT_FULLSCREEN:
                    // The frames after a size change, as for the main window below
                    framesAfterResize = 2;
                    final until = haxe.Timer.stamp() + 0.25;
                    if (until > renderAfterResizeUntil) renderAfterResizeUntil = until;
                case _:
            }
            backend.windows.handleWindowEvent(type, windowId, x, y);
            return;
        }

        switch type {
            case HIDDEN: mainWindowHidden = true;
            case SHOWN: mainWindowHidden = false;
            case MINIMIZED: mainWindowMinimized = true;
            case RESTORED: mainWindowMinimized = false;
            case OCCLUDED: mainWindowOccluded = true;
            case EXPOSED | FOCUS_GAINED: mainWindowOccluded = false;
            case _:
        }

        switch type {
            case RESIZED | SIZE_CHANGED | MAXIMIZED | RESTORED | EXPOSED | ENTER_FULLSCREEN | EXIT_FULLSCREEN:
                framesAfterResize = 2;
                // As long as the system may animate the change (see renderAfterResizeUntil)
                final density = Clay.app.runtime.windowDevicePixelRatio();
                final height = density > 0 ? Clay.app.runtime.windowHeight() / density : Clay.app.runtime.windowHeight();
                final change = lastWindowHeight >= 0 ? Math.abs(height - lastWindowHeight) : 0.0;
                lastWindowHeight = height;
                var duration = 0.25 + 0.2 * change / 150;
                if (duration > 3.0) duration = 3.0;
                final until = haxe.Timer.stamp() + duration;
                if (until > renderAfterResizeUntil) renderAfterResizeUntil = until;
            case _:
        }

        // Visible or not (hidden, minimized, occluded), as tracked by clay. Once the app
        // opened other windows, clay tells whether any window of the app is visible:
        // the main window is then followed from its own events
        backend.screen.emitWindowVisibleChangeIfNeeded(
            backend.windows.used
                ? (!mainWindowHidden && !mainWindowMinimized && !mainWindowOccluded)
                : Clay.app.windowVisible
        );

        switch type {
            case UNKNOWN:
            case SHOWN:
            case HIDDEN:
            case OCCLUDED:
            case EXPOSED:
            case MOVED:
                #if !web
                // (on the web this event is about the canvas in its page)
                backend.screen.emitWindowMove(x, y);
                #end
            case RESIZED:
            case SIZE_CHANGED:
            case MINIMIZED:
            case MAXIMIZED:
            case RESTORED:
            case ENTER:
            case LEAVE:
                backend.screen.emitWindowMouseLeave();
            case FOCUS_GAINED:
                if (backend.windows.used) backend.windows.handleMainFocusGained();
                backend.screen.emitWindowFocusChange(true);
            case FOCUS_LOST:
                backend.screen.emitWindowFocusChange(false);
            case CLOSE:
                // Whether the app quits is decided by the runtime (see `Windows.setQuitOnMainWindowClose`)
                backend.windows.emitMainCloseRequest();
            case ENTER_FULLSCREEN:
                ceramic.App.app.settings.fullscreen = true;
            case EXIT_FULLSCREEN:
                ceramic.App.app.settings.fullscreen = false;
        }

    }

}

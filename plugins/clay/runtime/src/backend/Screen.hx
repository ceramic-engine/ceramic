package backend;

import ceramic.Files;
import ceramic.Point;
import ceramic.Utils;
import clay.Clay;
import haxe.io.Bytes;

#if clay_sdl
import clay.sdl.SDL;
#end

/**
 * Clay backend screen and window management implementation.
 * 
 * This class handles screen-related operations including:
 * - Window dimensions and display properties
 * - Window title and fullscreen state management
 * - Screenshot capture functionality (texture, PNG, raw pixels)
 * - Mouse and touch input event handling
 * - Audio context resumption on web platforms
 * 
 * Platform-specific features:
 * - Web: HTML5 Canvas and Electron integration for fullscreen
 * - Desktop (SDL): Direct OpenGL framebuffer reading for screenshots
 * - Mobile: Touch input event handling and audio context management
 */
#if clay_sdl
@:cppFileCode('#include <SDL3/SDL.h>')
#end
class Screen implements tracker.Events #if !completion implements spec.Screen #end {

    /**
     * Creates a new Screen backend instance.
     */
    public function new() {}

/// Events

    /**
     * Fired when the screen/window is resized.
     */
    @event function resize();

    /**
     * Fired when a mouse button is pressed down.
     * @param buttonId Mouse button ID (0=left, 1=middle, 2=right)
     * @param x Mouse X coordinate
     * @param y Mouse Y coordinate
     */
    @event function mouseDown(buttonId:Int, x:Float, y:Float);
    
    /**
     * Fired when a mouse button is released.
     * @param buttonId Mouse button ID (0=left, 1=middle, 2=right)
     * @param x Mouse X coordinate
     * @param y Mouse Y coordinate
     */
    @event function mouseUp(buttonId:Int, x:Float, y:Float);
    
    /**
     * Fired when the mouse wheel is scrolled.
     * @param x Horizontal scroll amount
     * @param y Vertical scroll amount
     */
    @event function mouseWheel(x:Float, y:Float);

    /**
     * Fired when the user scrolls, with the deltas as the device reports
     * them: logical pixels (`ceramic.ScrollUnit.PIXELS`, trackpads and smooth
     * scrolling) or lines (`LINES`, notched mouse wheels), positive when the
     * content should move up or left. Nothing is scaled or rounded.
     * @param deltaX Horizontal delta
     * @param deltaY Vertical delta
     * @param unit Unit of the deltas
     */
    @event function mouseScroll(deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit);
    
    /**
     * Fired when the mouse cursor moves.
     * @param x Mouse X coordinate
     * @param y Mouse Y coordinate
     */
    @event function mouseMove(x:Float, y:Float);

    /**
     * Fired when a touch begins on the screen.
     * @param touchIndex Touch point index for multi-touch
     * @param x Touch X coordinate
     * @param y Touch Y coordinate
     */
    @event function touchDown(touchIndex:Int, x:Float, y:Float);
    
    /**
     * Fired when a touch ends.
     * @param touchIndex Touch point index for multi-touch
     * @param x Touch X coordinate
     * @param y Touch Y coordinate
     */
    @event function touchUp(touchIndex:Int, x:Float, y:Float);
    
    /**
     * Fired when a touch point moves.
     * @param touchIndex Touch point index for multi-touch
     * @param x Touch X coordinate
     * @param y Touch Y coordinate
     */
    @event function touchMove(touchIndex:Int, x:Float, y:Float);

    /**
     * Fired when the system takes over a touch (native gesture, touch
     * removed): no `touchUp` follows from the platform for that touch.
     * @param touchIndex Touch point index for multi-touch
     * @param x Touch X coordinate
     * @param y Touch Y coordinate
     */
    @event function touchCancel(touchIndex:Int, x:Float, y:Float);

    /**
     * Fired when the app window gains or loses the keyboard focus of the
     * system (on the web: when the page becomes visible and focused, or
     * stops being so).
     * @param focused Whether the window now has the focus
     */
    @event function windowFocusChange(focused:Bool);

    /** The mouse left the window (see `ceramic.Screen.windowMouseLeave`). */
    @event function windowMouseLeave();

    /**
     * Fired when the app window becomes visible or stops being visible (hidden, minimized,
     * fully covered by other windows, on another space).
     * @param visible Whether the window is now visible
     */
    @event function windowVisibleChange(visible:Bool);

    /**
     * Fired when the window moved (native desktop builds).
     * @param x Horizontal position of the window in desktop coordinates
     * @param y Vertical position of the window in desktop coordinates
     */
    @event function windowMove(x:Int, y:Int);

    /**
     * Fired when an item of the menu bar is chosen (macOS native builds).
     * @param id The `id` of the item
     */
    @event function menuAction(id:Int);

    /**
     * Fired right after the key down of a keystroke that matches the
     * shortcut of a menu bar item (macOS native builds): the menu let the
     * app have the key first.
     * @param id The `id` of the item
     */
    @event function menuKeyEquivalent(id:Int);

    /**
     * Fired when a menu of the menu bar, or the dock menu, opens (macOS
     * native builds).
     */
    @event function menuWillOpen();

    /**
     * Fired when the light or dark appearance of the system changes (SDL's
     * system theme on native builds, `prefers-color-scheme` on the web).
     * @param appearance The new appearance
     */
    @event function systemAppearanceChange(appearance:ceramic.SystemAppearance);

    /**
     * Fired when the user's scrollbar preference changes (macOS native
     * builds: the preferred scroller style).
     * @param autoHide Whether scrollbars should only show while scrolling
     */
    @event function autoHideScrollbarsChange(autoHide:Bool);

#if (web && !no_resume_audio_context)

/// Resume audio context after first click/touch on web

    var didTryResumeAudioContext:Bool = false;

    inline function willEmitMouseDown(buttonId:Int, x:Float, y:Float):Void {
        tryResumeAudioContextIfNeeded();
    }

    inline function willEmitTouchDown(buttonId:Int, x:Float, y:Float):Void {
        tryResumeAudioContextIfNeeded();
    }

    function tryResumeAudioContextIfNeeded():Void {
        if (!didTryResumeAudioContext) {
            didTryResumeAudioContext = true;
            ceramic.App.app.backend.audio.resumeAudioContext(function(resumed:Bool) {
                if (resumed) {
                    ceramic.Shortcuts.log.success('Did resume audio context');
                }
                else {
                    ceramic.Shortcuts.log.error('Failed to resume audio context');
                }
            });
        }
    }

#end

/// Public API

    /**
     * Gets the current screen width in pixels.
     * @return Screen width in pixels
     */
    inline public function getWidth():Int {

        return Clay.app.screenWidth;

    }

    /**
     * Gets the current screen height in pixels.
     * @return Screen height in pixels
     */
    inline public function getHeight():Int {

        return Clay.app.screenHeight;

    }

    /**
     * Gets the current screen pixel density/scale factor.
     * @return Pixel density (1.0 = standard, 2.0 = retina/high-DPI, etc.)
     */
    inline public function getDensity():Float {

        return Clay.app.screenDensity;

    }

    /**
     * Sets the window background color.
     * 
     * Note: This method is currently unused as background clearing
     * is handled directly in the draw loop.
     * 
     * @param background Background color as integer
     */
    public function setBackground(background:Int):Void {

        // Already handled in draw loop, no need to do anything here.

    }

    /**
     * Sets the window title text.
     * @param title New window title
     */
    public function setWindowTitle(title:String):Void {

        Clay.app.runtime.setWindowTitle(title);

    }

    /**
     * Sets the window fullscreen state.
     * 
     * On web platforms, this checks for Electron runner integration
     * and uses native fullscreen if available, otherwise falls back
     * to HTML5 fullscreen API.
     * 
     * @param fullscreen True to enable fullscreen, false to disable
     */
    public function setWindowFullscreen(fullscreen:Bool):Void {

        #if web
        // If using electron runner, use that to handle fullscreen instead of html fullscreen
        if (ElectronRunner.electronRunner != null && ElectronRunner.electronRunner.setFullscreen != null) {
            ElectronRunner.electronRunner.setFullscreen(fullscreen);
            return;
        }
        #end

        if (!Clay.app.runtime.setWindowFullscreen(fullscreen)) {
            // Failed to change fullscreen setting, restore previous setting
            ceramic.App.app.settings.fullscreen = !fullscreen;
        }

    }

    /**
     * Resizes the window to the given logical size.
     *
     * On web platforms, this only works with the Electron runner:
     * a page cannot resize the window of a regular browser.
     *
     * @param width The new window width
     * @param height The new window height
     * @return `true` if the window is changing size
     */
    public function setWindowSize(width:Int, height:Int):Bool {

        #if web
        // If using electron runner, use that to resize the actual window
        if (ElectronRunner.electronRunner != null && ElectronRunner.electronRunner.setWindowSize != null) {
            return ElectronRunner.electronRunner.setWindowSize(width, height) == true;
        }
        #end

        return Clay.app.runtime.setWindowSize(width, height);

    }

    public function getWindowX():Int {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.getWindowPosition != null) {
            final position:Array<Int> = runner.getWindowPosition();
            return position != null ? position[0] : 0;
        }
        #end
        return Clay.app.runtime.windowPositionX();

    }

    public function getWindowY():Int {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.getWindowPosition != null) {
            final position:Array<Int> = runner.getWindowPosition();
            return position != null ? position[1] : 0;
        }
        #end
        return Clay.app.runtime.windowPositionY();

    }

    public function setWindowPosition(x:Int, y:Int):Bool {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.setWindowPosition != null) {
            return runner.setWindowPosition(x, y) == true;
        }
        #end
        return Clay.app.runtime.setWindowPosition(x, y);

    }

    public function getWindowDisplayBounds(result:Array<Int>):Bool {

        return Clay.app.runtime.windowDisplayUsableBounds(result);

    }

    public function getWindowDesktopScale():Float {

        return Clay.app.runtime.windowDesktopScale();

    }

    public function setWindowMinSize(width:Int, height:Int):Void {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.setMinimumSize != null) {
            runner.setMinimumSize(width, height);
            return;
        }
        #end
        Clay.app.runtime.setWindowMinimumSize(width, height);

    }

    /**
     * No system border. With the Electron runner the frame of the window is
     * an option of its creation: the change is kept for the next launch (the
     * runner creates the window with it).
     */
    public function setWindowBorderless(borderless:Bool):Void {

        #if web
        if (ElectronRunner.electronRunner != null) {
            electronWindowOptions().borderless = borderless;
            saveElectronWindowOptions();
            return;
        }
        #end
        Clay.app.runtime.setWindowBorderless(borderless);

    }

    /**
     * Overlay title bar on macOS (`Clay.app.runtime.setWindowTitleBarStyle`,
     * or the Electron runner: `titleBarStyle: 'hidden'`, given when the
     * window is created, and the traffic lights moved at once); nothing
     * elsewhere.
     */
    public function setWindowTitleBarStyle(style:ceramic.TitleBarStyle, buttonsX:Float, buttonsY:Float):Void {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null) {
            final options = electronWindowOptions();
            options.overlay = (style:Int) == 1;
            options.buttonsX = buttonsX;
            options.buttonsY = buttonsY;
            saveElectronWindowOptions();
            if (options.overlay && runner.setTrafficLightPosition != null) {
                runner.setTrafficLightPosition(buttonsX, buttonsY);
            }
            return;
        }
        #end
        Clay.app.runtime.setWindowTitleBarStyle((style:Int), buttonsX, buttonsY);

    }

    public function minimizeWindow():Void {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.minimizeWindow != null) {
            runner.minimizeWindow();
            return;
        }
        #end
        Clay.app.runtime.minimizeWindow();

    }

    public function maximizeWindow():Void {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.maximizeWindow != null) {
            runner.maximizeWindow();
            return;
        }
        #end
        Clay.app.runtime.maximizeWindow();

    }

    public function restoreWindow():Void {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.restoreWindow != null) {
            runner.restoreWindow();
            return;
        }
        #end
        Clay.app.runtime.restoreWindow();

    }

    public function isWindowMaximized():Bool {

        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.isWindowMaximized != null) {
            return runner.isWindowMaximized() == true;
        }
        #end
        return Clay.app.runtime.isWindowMaximized();

    }

    #if web
    /** The options of the Electron window's creation (title bar, frame), from the settings. */
    var electronOptions:Dynamic = null;

    function electronWindowOptions():Dynamic {

        if (electronOptions == null) {
            final settings = ceramic.App.app.settings;
            electronOptions = {
                overlay: (settings.titleBarStyle:Int) == 1,
                buttonsX: settings.trafficLightX,
                buttonsY: settings.trafficLightY,
                borderless: settings.windowBorderless
            };
        }
        return electronOptions;

    }

    function saveElectronWindowOptions():Void {

        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.setCreationOptions != null) {
            runner.setCreationOptions(electronWindowOptions());
        }

    }

    /** The elements of the drag regions over the canvas (Electron: `-webkit-app-region`). */
    var dragRegionsElement:js.html.DivElement = null;

    /**
     * The regions of the window that move it, as elements over the canvas
     * that Electron reads (`-webkit-app-region: drag`, and `no-drag` for the
     * regions that take the clicks, later ones over earlier ones like the
     * native hit test: the last matching region wins). The drags, and the
     * double click that zooms on macOS, are done by Electron. Resize regions
     * are left to the system (a frameless window keeps its resize borders).
     */
    function setElectronDragRegions(regions:Array<Float>):Void {

        final document = js.Browser.document;
        if (dragRegionsElement == null) {
            if (regions.length == 0) return;
            dragRegionsElement = document.createDivElement();
            dragRegionsElement.id = 'ceramic-drag-regions';
            dragRegionsElement.style.position = 'fixed';
            dragRegionsElement.style.left = '0';
            dragRegionsElement.style.top = '0';
            dragRegionsElement.style.width = '0';
            dragRegionsElement.style.height = '0';
            dragRegionsElement.style.pointerEvents = 'none';
            dragRegionsElement.style.zIndex = '10';
            document.body.appendChild(dragRegionsElement);
        }

        // The regions are in the coordinates of the canvas
        var originX = 0.0;
        var originY = 0.0;
        final canvas = document.getElementById('app');
        if (canvas != null) {
            final rect = canvas.getBoundingClientRect();
            originX = rect.left;
            originY = rect.top;
        }

        final children = dragRegionsElement.children;
        var count = 0;
        var i = 0;
        while (i + 4 < regions.length) {
            final kind = Std.int(regions[i + 4]);
            // Draggable, or a region that takes its clicks over a draggable one
            final region = kind == 1 ? 'drag' : 'no-drag';
            var element:js.html.DivElement = count < children.length ? cast children[count] : null;
            if (element == null) {
                element = document.createDivElement();
                element.style.position = 'absolute';
                dragRegionsElement.appendChild(element);
            }
            element.style.left = (originX + regions[i]) + 'px';
            element.style.top = (originY + regions[i + 1]) + 'px';
            element.style.width = regions[i + 2] + 'px';
            element.style.height = regions[i + 3] + 'px';
            // No element takes the mouse in the page: Electron reads the
            // regions from their style, the system moves the window from a
            // draggable one, and elsewhere the canvas gets the events
            element.style.pointerEvents = 'none';
            untyped element.style.webkitAppRegion = region;
            untyped element.style.setProperty('-webkit-app-region', region);
            count++;
            i += 5;
        }
        while (children.length > count) {
            dragRegionsElement.removeChild(children[children.length - 1]);
        }

    }

    /** The shortcuts of the native menu bar: item id, key code and modifiers (Electron). */
    var menuShortcuts:Array<Int> = [];

    /**
     * A key down with the Electron runner: when it is the shortcut of an
     * item of the native menu bar, Ceramic runs the item unless the app
     * handled the key (`menuKeyEquivalent`), as on native builds. Electron's
     * menu ignores the shortcuts of these items (see the runner's
     * `setMenuBar`).
     */
    @:allow(backend.ClayEvents)
    function electronMenuKeyDown(keyCode:Int, modifiers:Int):Void {

        if (menuShortcuts.length == 0) return;
        final mods = modifiers & (ceramic.KeyModifiers.SHIFT | ceramic.KeyModifiers.CTRL | ceramic.KeyModifiers.ALT | ceramic.KeyModifiers.META);
        var i = 0;
        while (i + 2 < menuShortcuts.length) {
            if (menuShortcuts[i + 1] == keyCode && menuShortcuts[i + 2] == mods) {
                emitMenuKeyEquivalent(menuShortcuts[i]);
                return;
            }
            i += 3;
        }

    }

    function collectMenuShortcuts(item:ceramic.MenuItem):Void {

        if (item.items != null) {
            for (child in item.items) collectMenuShortcuts(child);
            return;
        }
        // Items done by the system (hide, minimize, zoom, full screen) are left to Electron
        final role = (item.role:Int);
        if (role >= 8 && role <= 13) return;
        final keyCode = menuKeyCode(item.key);
        if (keyCode == 0) return;
        menuShortcuts.push(item.id);
        menuShortcuts.push(keyCode);
        menuShortcuts.push((item.modifiers:Int) & (ceramic.KeyModifiers.SHIFT | ceramic.KeyModifiers.CTRL | ceramic.KeyModifiers.ALT | ceramic.KeyModifiers.META));

    }

    /** clay's key code of a menu item key (a character or a key name, see `clay.MenuItemSpec`), 0 for none. */
    static function menuKeyCode(key:Null<String>):Int {

        if (key == null || key == '') return 0;
        return switch key {
            case 'space': clay.KeyCode.SPACE;
            case 'backspace': clay.KeyCode.BACKSPACE;
            case 'escape': clay.KeyCode.ESCAPE;
            case 'tab': clay.KeyCode.TAB;
            case 'enter': clay.KeyCode.ENTER;
            case 'up': clay.KeyCode.UP;
            case 'down': clay.KeyCode.DOWN;
            case 'left': clay.KeyCode.LEFT;
            case 'right': clay.KeyCode.RIGHT;
            case 'pageup': clay.KeyCode.PAGEUP;
            case 'pagedown': clay.KeyCode.PAGEDOWN;
            case 'home': clay.KeyCode.HOME;
            case 'end': clay.KeyCode.END;
            case 'delete': clay.KeyCode.DELETE;
            case 'insert': clay.KeyCode.INSERT;
            case _:
                if (key.length > 1 && key.charAt(0) == 'f') {
                    final n = Std.parseInt(key.substr(1));
                    n != null && n >= 1 && n <= 12 ? (clay.KeyCode.F1:Int) + n - 1 : 0;
                }
                else if (key.length == 1) {
                    key.toLowerCase().charCodeAt(0);
                }
                else 0;
        }

    }
    #end

    public function showWindowMenu(x:Float, y:Float):Void {

        Clay.app.runtime.showWindowMenu(x, y);

    }

    public function setWindowHitRegions(regions:Array<Float>):Void {

        #if web
        if (ElectronRunner.electronRunner != null) {
            setElectronDragRegions(regions);
            return;
        }
        #end
        Clay.app.runtime.setWindowHitRegions(regions);

    }

    public function activateWindow():Void {

        Clay.app.runtime.activateWindow();

    }

    public function isWindowFocused():Bool {

        return Clay.app.runtime.isWindowFocused();

    }

    var windowVisible:Bool = true;

    public function isWindowVisible():Bool {

        return windowVisible;

    }

    @:noCompletion public function emitWindowVisibleChangeIfNeeded(visible:Bool):Void {

        if (visible != windowVisible) {
            windowVisible = visible;
            emitWindowVisibleChange(visible);
        }

    }

    var menuItemEnabled:(id:Int)->Bool = null;

    /**
     * Native menu bar on macOS (`Clay.app.runtime.setMenuBar`, an `NSMenu`
     * set as the main menu); nothing on the web, Windows and Linux.
     */
    public function setMenuBar(menus:Array<ceramic.MenuItem>, isEnabled:(id:Int)->Bool):Void {

        menuItemEnabled = isEnabled;
        #if web
        final runner = ElectronRunner.electronRunner;
        if (runner != null && runner.setMenuBar != null) {
            // Electron's application menu (macOS): chosen items come back as
            // `menuAction`, their shortcuts as `menuKeyEquivalent` (see
            // electronMenuKeyDown)
            menuShortcuts = [];
            for (menu in menus) collectMenuShortcuts(menu);
            final specs = [for (menu in menus) toClayMenuItem(menu)];
            final ids:Array<Int> = [];
            for (spec in specs) collectMenuIds(spec, ids);
            runner.setMenuBar(specs, function(id:Int) {
                emitMenuAction(id);
            }, function() {
                // The items enabled now, before the menu shows
                final states:haxe.DynamicAccess<Bool> = {};
                for (id in ids) states.set(Std.string(id), isMenuItemEnabled(id));
                if (runner.setMenuItemsEnabled != null) runner.setMenuItemsEnabled(states);
                emitMenuWillOpen();
            });
            return;
        }
        #end
        Clay.app.runtime.setMenuBar([for (menu in menus) toClayMenuItem(menu)]);

    }

    static function collectMenuIds(spec:clay.MenuItemSpec, ids:Array<Int>):Void {

        if (spec.kind == 0) ids.push(spec.id);
        if (spec.items != null) for (child in spec.items) collectMenuIds(child, ids);

    }

    /**
     * Dock menu on macOS (`Clay.app.runtime.setDockMenu`, an `NSMenu` given
     * by the application delegate); nothing elsewhere.
     */
    public function setDockMenu(items:Array<ceramic.MenuItem>, isEnabled:(id:Int)->Bool):Void {

        dockMenuItemEnabled = isEnabled;
        Clay.app.runtime.setDockMenu([for (item in items) toClayMenuItem(item)]);

    }

    var dockMenuItemEnabled:(id:Int)->Bool = null;

    /** SDL's system theme on native builds, `prefers-color-scheme` on the web. */
    public function getSystemAppearance():ceramic.SystemAppearance {

        return Clay.app.runtime.isSystemThemeDark() ? ceramic.SystemAppearance.DARK : ceramic.SystemAppearance.LIGHT;

    }

    /**
     * macOS native builds: the preferred scroller style is overlay. Web, iOS
     * and Android: true. Windows and Linux: false.
     */
    public function getAutoHideScrollbars():Bool {

        return Clay.app.runtime.autoHideScrollbars();

    }

    /**
     * Phase of the scroll gesture of the `mouseScroll` event being emitted
     * (`NONE` outside of one). macOS native builds report the phases of
     * trackpad and Magic Mouse gestures (clay's `linc_sdl_scroll_mac.mm`).
     * Elsewhere it is always `NONE`: browsers (`WheelEvent`), Windows wheel
     * messages, X11 and Wayland events as SDL gives them do not carry one.
     */
    public function getMouseScrollPhase():ceramic.ScrollPhase {

        return mouseScrollPhase;

    }

    /** Set by `ClayEvents.mouseScroll` around the emission of `mouseScroll`. */
    var mouseScrollPhase:ceramic.ScrollPhase = ceramic.ScrollPhase.NONE;

    static function toClayMenuItem(item:ceramic.MenuItem):clay.MenuItemSpec {

        return {
            id: item.id,
            kind: (item.kind:Int),
            title: item.title,
            key: item.key,
            modifiers: (item.modifiers:Int) & (ceramic.KeyModifiers.SHIFT | ceramic.KeyModifiers.CTRL | ceramic.KeyModifiers.ALT | ceramic.KeyModifiers.META),
            role: (item.role:Int),
            enabled: item.enabled,
            checked: item.checked,
            items: item.items != null ? [for (child in item.items) toClayMenuItem(child)] : null
        };

    }

    /** Asked by the system when it validates a menu bar item. */
    @:allow(backend.ClayEvents)
    function isMenuItemEnabled(id:Int):Bool {

        if (menuItemEnabled != null && menuItemEnabled(id)) return true;
        return dockMenuItemEnabled != null && dockMenuItemEnabled(id);

    }

    public function setCursorVisible(visible:Bool):Void {

        cursorVisible = visible;
        if (cursor == ceramic.MouseCursor.ARROW) {
            // Default shape: unchanged behaviour
            Clay.app.runtime.setCursorVisible(visible);
        }
        else {
            applyCursor();
        }

    }

/// Cursor shape

    /** Visibility requested with `setCursorVisible()` */
    var cursorVisible:Bool = true;

    /** Shape requested with `setCursor()` */
    var cursor:ceramic.MouseCursor = ceramic.MouseCursor.ARROW;

    public function setCursor(cursor:ceramic.MouseCursor):Void {

        if (this.cursor == cursor) return;
        this.cursor = cursor;
        applyCursor();

    }

    function applyCursor():Void {

        final hidden = !cursorVisible || cursor == ceramic.MouseCursor.NONE;

        #if web

        Clay.app.runtime.setCursorVisible(cursorVisible);
        final canvas:js.html.Element = cast Clay.app.runtime.window;
        if (canvas != null) {
            // Empty value when using the default shape, so that the canvas
            // keeps inheriting the visibility set on the document body
            canvas.style.cursor = hidden ? 'none' : (cursor == ceramic.MouseCursor.ARROW ? '' : cursor.toCss());
        }
        // The other windows have a canvas of their own, in their own document: the
        // shape is the one of the app, wherever the pointer is
        final runtime = Clay.app.runtime;
        if (runtime.supportsMultipleWindows()) {
            final mainId = runtime.mainWindowId();
            for (windowId in runtime.windowIds()) {
                if (windowId == mainId) continue;
                final other:js.html.Element = cast runtime.windowCanvasOf(windowId);
                if (other != null) {
                    other.style.cursor = hidden ? 'none' : (cursor == ceramic.MouseCursor.ARROW ? '' : cursor.toCss());
                }
            }
        }

        #elseif clay_sdl

        Clay.app.runtime.setCursorVisible(!hidden);
        if (!hidden) {
            final id:Int = switch cursor {
                case IBEAM: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_TEXT');
                case CROSSHAIR: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_CROSSHAIR');
                case CLOSED_HAND: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_GRABBING');
                case OPEN_HAND: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_GRAB');
                case POINTING_HAND: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_POINTER');
                case RESIZE_LEFT: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_W_RESIZE');
                case RESIZE_RIGHT: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_E_RESIZE');
                case RESIZE_LEFT_RIGHT: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_EW_RESIZE');
                case RESIZE_UP: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_N_RESIZE');
                case RESIZE_DOWN: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_S_RESIZE');
                case RESIZE_UP_DOWN: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_NS_RESIZE');
                case RESIZE_UP_LEFT_DOWN_RIGHT: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_NWSE_RESIZE');
                case RESIZE_UP_RIGHT_DOWN_LEFT: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_NESW_RESIZE');
                case RESIZE_COLUMN: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_COL_RESIZE');
                case RESIZE_ROW: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_ROW_RESIZE');
                case IBEAM_VERTICAL: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_VERTICAL_TEXT');
                case OPERATION_NOT_ALLOWED: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_NOT_ALLOWED');
                case DRAG_LINK: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_ALIAS');
                case DRAG_COPY: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_COPY');
                case CONTEXTUAL_MENU: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_CONTEXT_MENU');
                case _: untyped __cpp__('(int)SDL_SYSTEM_CURSOR_DEFAULT');
            }
            // System cursors are created once, then reused
            untyped __cpp__(
                '{ static SDL_Cursor* ceramicSystemCursors_[SDL_SYSTEM_CURSOR_COUNT] = { NULL }; int id_ = {0}; if (id_ >= 0 && id_ < SDL_SYSTEM_CURSOR_COUNT) { if (ceramicSystemCursors_[id_] == NULL) ceramicSystemCursors_[id_] = SDL_CreateSystemCursor((SDL_SystemCursor)id_); if (ceramicSystemCursors_[id_] == NULL) ceramicSystemCursors_[id_] = SDL_GetDefaultCursor(); if (ceramicSystemCursors_[id_] != NULL) SDL_SetCursor(ceramicSystemCursors_[id_]); } }',
                id
            );
        }

        #end

    }

/// Screenshot

    /**
     * Index counter for generating unique screenshot identifiers.
     */
    var nextScreenshotIndex:Int = 0;

    #if web

    /**
     * The canvas that holds the image of the main window, to read a
     * screenshot from: the canvas of the app, unless other windows are open
     * (see `backend.Windows`). The canvas then also holds what is drawn for
     * them, above the main window which is its bottom left region: that
     * region is copied to a canvas of its own.
     */
    function mainWindowCanvas():js.html.CanvasElement {

        final runtime = clay.Clay.app.runtime;
        final canvas:js.html.CanvasElement = cast runtime.window;
        final width = runtime.windowWidth();
        final height = runtime.windowHeight();
        if (width <= 0 || height <= 0 || (canvas.width == width && canvas.height == height)) {
            return canvas;
        }

        final copy:js.html.CanvasElement = cast js.Browser.document.createElement('canvas');
        copy.width = width;
        copy.height = height;
        final context:js.html.CanvasRenderingContext2D = copy.getContext('2d');
        context.drawImage(canvas, 0, canvas.height - height, width, height, 0, 0, width, height);
        return copy;

    }

    /**
     * Captures a screenshot and converts it to a texture (web platform).
     * 
     * Uses the HTML5 Canvas toBlob API to capture the current frame buffer
     * and converts it to a Clay texture object that can be used for rendering.
     * 
     * @param done Callback function receiving the texture (null if failed)
     */
    public function screenshotToTexture(done:(texture:Texture)->Void):Void {

        var window = mainWindowCanvas();
        window.toBlob(function(blob:Dynamic) {
            blob.arrayBuffer().then(function(buffer:js.lib.ArrayBuffer) {
                var pngBytes = ceramic.UInt8Array.fromBuffer(buffer, 0, buffer.byteLength);
                clay.Clay.app.assets.imageFromBytes(pngBytes, 'png', 4, true, function(image) {
                    if (image != null) {
                        var id = 'screenshot:' + (nextScreenshotIndex++);
                        var texture = clay.graphics.Texture.fromImage(image);
                        texture.id = id;
                        texture.init();
                        done(texture);
                    }
                    else {
                        done(null);
                    }
                });
            });
        }, 'image/png');

    }

    public function screenshotToPng(?path:String, done:(?data:Bytes)->Void):Void {

        var window = mainWindowCanvas();
        window.toBlob(function(blob:Dynamic) {
            blob.arrayBuffer().then(function(buffer:js.lib.ArrayBuffer) {
                var pngBytes = ceramic.UInt8Array.fromBuffer(buffer, 0, buffer.byteLength).toBytes();
                if (path != null) {
                    Files.saveBytes(path, pngBytes);
                    done();
                }
                else {
                    done(pngBytes);
                }
            });
        }, 'image/png');

    }

    public function screenshotToPixels(done:(pixels:ceramic.UInt8Array, width:Int, height:Int)->Void):Void {

        var window = mainWindowCanvas();
        window.toBlob(function(blob:Dynamic) {
            blob.arrayBuffer().then(function(buffer:js.lib.ArrayBuffer) {
                var pngBytes = ceramic.UInt8Array.fromBuffer(buffer, 0, buffer.byteLength);
                clay.Clay.app.assets.imageFromBytes(pngBytes, 'png', 4, false, function(image) {
                    if (image != null) {
                        done(image.pixels, image.width, image.height);
                    }
                    else {
                        done(null, 0, 0);
                    }
                });
            });
        }, 'image/png');

    }

    #elseif clay_sdl

    static var _point = new Point(0, 0);

    function _sdlScreenshot(point:Point):ceramic.UInt8Array {
        var width = Clay.app.runtime.windowWidth();
        var height = Clay.app.runtime.windowHeight();
        var pixels = new clay.buffers.Uint8Array(width * height * 4);
        for (i in 0...pixels.length) {
            pixels[i] = 0;
        }

        // Actual screenshot using cross-platform Graphics API
        Clay.app.graphics.readPixels(0, 0, width, height, pixels);

        _sdlSurfacePixelsToRgbaPixels(pixels, width, height);

        _point.x = width;
        _point.y = height;

        return ceramic.UInt8Array.fromBuffer(pixels.buffer, 0, pixels.length);
    }

    function _sdlSurfacePixelsToRgbaPixels(pixels:clay.buffers.Uint8Array, width:Int, height:Int):Void {
        // Flip the image vertically (OpenGL reads bottom-to-top)
        var halfHeight = Std.int(Math.floor(height / 2));
        var rowSize = width * 4;
        var temp:Int;
        for (y in 0...halfHeight) {
            for (x in 0...rowSize) {
                var i = y * rowSize + x;
                var i2 = (height - y - 1) * rowSize + x;
                temp = pixels[i];
                pixels[i] = pixels[i2];
                pixels[i2] = temp;
            }
        }
    }

    public function screenshotToTexture(done:(texture:Texture)->Void):Void {

        var pixels = _sdlScreenshot(_point);

        done(ceramic.App.app.backend.textures.createTexture(Std.int(_point.x), Std.int(_point.y), pixels));

    }

    public function screenshotToPng(?path:String, done:(?data:Bytes)->Void):Void {

        var pixels = _sdlScreenshot(_point);
        var bytes = pixels.toBytes();

        if (path != null) {
            stb.ImageWrite.write_png(path, Std.int(_point.x), Std.int(_point.y), 4, bytes.getData(), 0, bytes.length, Std.int(_point.x * 4));
            done();
        }
        else {
            // This part could be improved if we exposed stbi_write_png_to_func
            // and skipped the write to disk part, but that will do for now.
            var tmpFile = Utils.uniqueId() + '_screenshot.png';
            var storageDir = ceramic.App.app.backend.info.storageDirectory();
            var tmpPath = ceramic.Path.join([storageDir, tmpFile]);
            stb.ImageWrite.write_png(tmpPath, Std.int(_point.x), Std.int(_point.y), 4, bytes.getData(), 0, bytes.length, Std.int(_point.x * 4));
            var data = Files.getBytes(tmpPath);
            Files.deleteFile(tmpPath);
            done(data);
        }

    }

    public function screenshotToPixels(done:(pixels:ceramic.UInt8Array, width:Int, height:Int)->Void):Void {

        var pixels = _sdlScreenshot(_point);

        done(pixels, Std.int(_point.x), Std.int(_point.y));

    }

    #else

    public function screenshotToTexture(done:(texture:Texture)->Void):Void {

        done(null);

    }

    public function screenshotToPng(?path:String, done:(?data:Bytes)->Void):Void {

        done(null);

    }

    public function screenshotToPixels(done:(pixels:ceramic.UInt8Array, width:Int, height:Int)->Void):Void {

        done(null, 0, 0);

    }

    #end

}

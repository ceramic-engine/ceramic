package backend;

import backend.ClayEvents;
import backend.ElectronRunner;
import ceramic.Path;
import ceramic.ScreenOrientation;
import clay.Clay;
import haxe.ValueException;

using StringTools;

#if clay_sdl
import clay.sdl.SDL;
#end

/**
 * Main entry point for Clay backend applications.
 *
 * This class handles the initial setup and configuration of Clay applications,
 * including platform-specific initialization for web, desktop, and mobile targets.
 * It configures Clay's rendering settings, handles Electron integration,
 * manages window sizing and orientation, and sets up the Ceramic application lifecycle.
 *
 * Key responsibilities:
 * - Clay framework initialization and configuration
 * - Platform-specific setup (web, desktop, mobile)
 * - Electron runner integration for development
 * - Window and viewport management
 * - Orientation handling for mobile devices
 * - Error handling and logging setup
 */
@:access(clay.Clay)
class Main {

    /**
     * The Ceramic project instance.
     */
    #if ceramic_cppia_host
    // Typed as Dynamic: the cpp.cppia.Module extern (hx::CppiaLoadedModule)
    // cannot appear in a generated header, its C++ type only exists where
    // <hx/Scriptable.h> is included. The reference keeps the module alive.
    static var cppiaModule:Dynamic = null;
    #else
    static var project:Project = null;
    #end

    /**
     * Clay events handler instance for managing application lifecycle events.
     */
    static var events:ClayEvents = null;

    /**
     * The main Ceramic application instance.
     */
    static var app:ceramic.App;

    #if web

    /**
     * Timestamp of the last resize event (web only).
     */
    static var lastResizeTime:Float = -1;

    /**
     * Width from the last resize event (web only).
     */
    static var lastNewWidth:Int = -1;

    /**
     * Height from the last resize event (web only).
     */
    static var lastNewHeight:Int = -1;

    /**
     * Flag indicating if the web application is ready to display (web only).
     */
    static var readyToDisplay:Bool = false;

    /**
     * Counter for ongoing resize operations (web only).
     */
    static var resizing:Int = 0;

    /**
     * ID of the HTML container element (web only).
     */
    static var containerElId:String = null;

    /**
     * Current container width in pixels (web only).
     */
    static var containerWidth:Int = 0;

    /**
     * Current container height in pixels (web only).
     */
    static var containerHeight:Int = 0;

    /**
     * Current container pixel ratio (web only).
     */
    static var containerPixelRatio:Float = 0;

    #if ceramic_web_update_in_background

    /**
     * Timestamp (from `performance.now()`) of the most recent `requestAnimationFrame` callback.
     * Used as a heartbeat so the background worker can detect when rAF is being throttled
     * by the browser (hidden tab, unfocused/occluded window, etc.) and drive manual frames
     * to keep the app updating at a low rate.
     */
    static var lastRafTimestamp:Float = 0;

    /**
     * Inline Web Worker that posts heartbeat messages while the page is in the background
     * (main-thread timers are themselves throttled by browsers; worker timers are not).
     */
    static var backgroundWorker:Dynamic = null;

    /** Interval of the throttle after the last tick made by the heartbeat (0: not throttled). */
    static var backgroundThrottleInterval:Float = 0;

    #end

    #end

    /**
     * Main entry point for Clay backend applications.
     *
     * Initializes the Clay framework with custom configuration and event handling.
     * This is called automatically when the application starts.
     */
    public static function main() {

        events = @:privateAccess new ClayEvents(ready);

        @:privateAccess new Clay(configure, events);

    }

    /**
     * Configures Clay framework settings for the Ceramic application.
     *
     * This function handles:
     * - OpenGL/WebGL version configuration
     * - Platform-specific rendering settings
     * - Window configuration (size, fullscreen, resizable)
     * - Electron runner integration and development features
     * - Web-specific container and viewport handling
     * - Mobile platform optimizations
     * - Error handling setup
     *
     * @param config The Clay configuration object to customize
     */
    static function configure(config:clay.Config) {

        // TODO we could probably tidy this file at some point :D

        #if clay_sdl
        config.runtime.autoSwap = true;
        #end
        #if ceramic_disable_background_sleep
        config.window.backgroundSleep = 0;
        #else
        config.window.backgroundSleep = 1.0 / 60;
        #end

        #if (ios || android || gles_angle)
        config.render.opengl.major = 3;
        config.render.opengl.minor = 0;
        #end

        #if web
        config.render.webgl.version = 2;
        var userAgent = js.Browser.navigator.userAgent.toLowerCase();
        if (userAgent.indexOf(' electron/') > -1) {
            try {
                var electronRemote:Dynamic = untyped js.Syntax.code("require('@electron/remote')");
                var electronApp:Dynamic = electronRemote.require('./app.js');
                if (electronApp.isCeramicRunner) {
                    if (electronApp.forWindow != null) {
                        // The functions of the runner bound to the window of this page:
                        // an app can have several windows, each one with its own page
                        var bound:Dynamic = electronApp.forWindow(electronRemote.getCurrentWebContents().id);
                        if (bound != null) electronApp = bound;
                    }
                    ElectronRunner.electronRunner = electronApp;
                }
            } catch (e:Dynamic) {}
        }

        // Are we running from ceramic/electron runner
        if (ElectronRunner.electronRunner != null) {

            // Add css class in html tag to let page change its style as needed
            untyped js.Syntax.code("document.getElementsByTagName('html')[0].className += ' in-electron-runner';");

            // Patch ceramic logger
            @:privateAccess ceramic.Logger._hasElectronRunner = true;

            // Override console.log
            var origConsoleLog:Dynamic = untyped console.log;
            untyped console.log = function(str) {
                ElectronRunner.electronRunner.consoleLog(str);
                origConsoleLog(str);
            };

            // Catch errors
            js.Browser.window.addEventListener('error', function(event:js.html.ErrorEvent) {
                var error = event.error;

                // This seems needed to make exception dumping work as expected in some cases
                if (Std.isOfType(error, ValueException)) {
                    var valueException:ValueException = cast error;
                    var _stack = valueException.stack;
                }

                var stack = error != null ? (''+error.stack).split("\n") : [];
                var len = stack.length;
                var i = len - 1;
                var file = '';
                var line = 0;
                var isWin:Bool = untyped navigator.platform.indexOf('Win') != -1;

                while (i >= 0) {
                    var str = stack[i];
                    str = str.ltrim();

                    // File in haxe project
                    str = str.replace('http://localhost:' + ElectronRunner.electronRunner.serverPort + '/file:' + (isWin ? '/' : ''), '');

                    // File in compiled project
                    str = str.replace('http://localhost:' + ElectronRunner.electronRunner.serverPort + '/', ElectronRunner.electronRunner.appFiles + '/');

                    ElectronRunner.electronRunner.consoleLog('[error] ' + str);

                    i--;
                }
            });
        }
        #end

        var settings = ceramic.App.init();

        // #if mac
        // // Because vsync doesn't seem to work
        // settings.targetFps = 60;
        // #end

        #if ceramic_cppia_host
        // The project code lives in a separate cppia module, compiled apart
        // from this host binary for fast iteration: load it and run its
        // entry point (CPPIAMain), which constructs `Project` with the
        // init settings exposed by `ceramic.App.init()`.
        // Loaded this early (before clay io/assets are ready), the module
        // file is read directly from the platform assets location
        var cppiaPath:String = null;
        #if mac
        cppiaPath = ceramic.Path.join([haxe.io.Path.directory(Sys.programPath()), '..', 'Resources', 'assets', 'app.cppia']);
        #elseif (windows || linux)
        cppiaPath = ceramic.Path.join([haxe.io.Path.directory(Sys.programPath()), 'assets', 'app.cppia']);
        #end
        if (cppiaPath == null || !sys.FileSystem.exists(cppiaPath)) {
            throw 'Failed to locate app.cppia (path: ' + cppiaPath + ')';
        }
        var cppiaBytes = sys.io.File.getBytes(cppiaPath);
        if (cppiaBytes == null) {
            throw 'Failed to load app.cppia from assets';
        }
        var module = cpp.cppia.Module.fromData(cppiaBytes.getData());
        cppiaModule = module;
        module.boot();
        module.run();
        #else
        project = @:privateAccess new Project(settings);
        #end
        app = @:privateAccess ceramic.App.app;

        if (app.settings.windowStartsHidden) {
            // The window is created hidden: show it after the first frame
            // presented once the app is ready (nothing to do on the web)
            app.onceReady(null, function() {
                Clay.app.runtime.showWindowAfterNextFrame();
                app.requestRender();
            });
        }

        #if (web && plugin_bridge)
        ceramic.Bridge.shared.onReceive(null, (event, data) -> {
            switch event {

                case 'gamepadGyro':
                    var parts = data.split(' ');
                    var gamepadId = Std.parseInt(parts[0]);
                    var dx = Std.parseFloat(parts[1]);
                    var dy = Std.parseFloat(parts[2]);
                    var dz = Std.parseFloat(parts[3]);
                    @:privateAccess app.backend.input.emitGamepadGyro(gamepadId, dx, dy, dz);

                default:
            }
        });
        #end

        #if web
        // Blocking scroll depending on settings and scrollers
        config.runtime.preventDefaultMouseWheel = settings.preventDefaultMouseWheel;
        app.settings.onPreventDefaultMouseWheelChange(app, (preventDefaultMouseWheel, _) -> {
            config.runtime.preventDefaultMouseWheel = preventDefaultMouseWheel || app.numBlockingDefaultScroll > 0;
        });
        // Smooth scrolling on the beat of the frames (see Settings.wheelResampling)
        config.runtime.wheelResampling = settings.wheelResampling;
        app.settings.onWheelResamplingChange(app, (wheelResampling, _) -> {
            config.runtime.wheelResampling = wheelResampling;
        });
        // A discrete input event handled at once while idle (see Settings.earlyTickOnInput)
        config.runtime.earlyTickOnInput = settings.earlyTickOnInput;
        config.runtime.preventDefaultTouches = settings.preventDefaultTouches;
        app.settings.onPreventDefaultTouchesChange(app, (preventDefaultTouches, _) -> {
            config.runtime.preventDefaultTouches = preventDefaultTouches || app.numBlockingDefaultScroll > 0;
        });
        #if ceramic_auto_block_default_scroll
        var prevNumBlockingDefaultScroll = app.numBlockingDefaultScroll;
        app.onPostUpdate(app, delta -> {
            var numBlockingDefaultScroll = app.numBlockingDefaultScroll;
            if (prevNumBlockingDefaultScroll != numBlockingDefaultScroll) {
                prevNumBlockingDefaultScroll = numBlockingDefaultScroll;
                config.runtime.preventDefaultTouches = app.settings.preventDefaultTouches || numBlockingDefaultScroll > 0;
                config.runtime.preventDefaultMouseWheel = app.settings.preventDefaultMouseWheel || numBlockingDefaultScroll > 0;
            }
        });
        #end

        if (ElectronRunner.electronRunner == null) {
            // If running on web without electron, disable fullscreen.
            // It needs to be explicitly requested by the user.
            if (app.settings.fullscreen) {
                app.settings.fullscreen = false;
            }
        }
        #end

        #if (ios || tvos || android)
        // Force fullscreen on mobile
        app.settings.fullscreen = true;
        #end

        config.render.antialiasing = app.settings.antialiasing;

        // Native loop: drawables, wait for the drawable first, frame pacing
        config.render.maxDrawables = app.settings.maxDrawables;
        config.render.waitDrawableFirst = app.settings.waitDrawableFirst;
        config.render.waitDrawableFirstSlowFrames = app.settings.waitDrawableFirstSlowFrames;
        config.render.waitDrawableFirstFastFrames = app.settings.waitDrawableFirstFastFrames;
        config.render.waitDrawableFirstBackoffCap = app.settings.waitDrawableFirstBackoffCap;
        config.render.framePacing = app.settings.framePacing;
        config.render.framePacingFloor = app.settings.framePacingFloor;
        config.render.framePacingMultiple = app.settings.framePacingMultiple;
        config.render.framePacingWindow = app.settings.framePacingWindow;
        config.render.framePacingMinWindow = app.settings.framePacingMinWindow;

        if (app.settings.windowWidth > 0)
            config.window.width = app.settings.windowWidth;
        else if (app.settings.targetWidth > 0)
            config.window.width = app.settings.targetWidth;
        if (app.settings.windowHeight > 0)
            config.window.height = app.settings.windowHeight;
        else if (app.settings.targetHeight > 0)
            config.window.height = app.settings.targetHeight;

        if (app.settings.windowX != ceramic.Settings.WINDOW_POSITION_UNDEFINED)
            config.window.x = app.settings.windowX;
        if (app.settings.windowY != ceramic.Settings.WINDOW_POSITION_UNDEFINED)
            config.window.y = app.settings.windowY;
        config.window.minWidth = app.settings.windowMinWidth;
        config.window.minHeight = app.settings.windowMinHeight;
        if (app.settings.windowBorderless)
            config.window.borderless = true;
        config.window.borderlessShadow = app.settings.windowBorderlessShadow;
        config.window.startsHidden = app.settings.windowStartsHidden;
        // Read once, when clay starts its audio
        config.audio = app.settings.audio;
        #if clay_sdl
        // Read when SDL starts (SDL_HINT_MAC_SCROLL_MOMENTUM, macOS)
        config.runtime.scrollMomentum = app.settings.scrollMomentum;
        // Precise scrolling on the beat of the frames (see Settings.wheelResampling)
        config.runtime.wheelResampling = app.settings.wheelResampling;
        app.settings.onWheelResamplingChange(app, (wheelResampling, _) -> {
            config.runtime.wheelResampling = wheelResampling;
        });
        #end
        config.window.titleBarStyle = (app.settings.titleBarStyle:Int);
        config.window.titleBarButtonsX = app.settings.trafficLightX;
        config.window.titleBarButtonsY = app.settings.trafficLightY;

        config.window.fullscreen = app.settings.fullscreen;
        config.window.resizable = app.settings.resizable;
        config.window.title = app.settings.title;
        // Window depth and stencil buffers, both by default
        config.render.stencil = app.settings.windowStencilBuffer ? 2 : 0;
        config.render.depth = app.settings.windowDepthBuffer ? 16 : 0;
        #if web
        // The WebGL context attributes default to true: ask for none explicitly
        if (!app.settings.windowStencilBuffer)
            config.render.webgl.stencil = false;
        if (!app.settings.windowDepthBuffer)
            config.render.webgl.depth = false;
        #end

        #if ios
        // By default, audio is muted by device mute switch
        clay.sdl.SDL.setHint("SDL_AUDIO_CATEGORY", "ambient");
        #end

        configureOrientation();

        #if cpp
        // Uncaught error handler in native
        config.runtime.uncaughtErrorHandler = @:privateAccess ceramic.Errors.handleUncaughtError;
        #end

        #if web
        if (app.settings.backend.webParent != null) {
            config.runtime.windowParent = app.settings.backend.webParent;
        } else {
            config.runtime.windowParent = js.Browser.document.getElementById('ceramic-app');
        }
        config.runtime.mouseUseBrowserWindowEvents = true;
        if (app.settings.backend.allowDefaultKeys) {
            config.runtime.preventDefaultKeys = [];
        }

        containerElId = app.settings.backend.webParent != null ? app.settings.backend.webParent.id : 'ceramic-app';
        //if (app.settings.resizable) {

            containerWidth = 0;
            containerHeight = 0;
            containerPixelRatio = 0;

            js.Browser.document.body.classList.add('ceramic-invisible');
            js.Browser.window.requestAnimationFrame(_updateContainerSizeIfNeeded);

        //}

        // Are we running from ceramic/electron runner
        if (ElectronRunner.electronRunner != null) {

            if (ElectronRunner.electronRunner.ceramicSettings != null) {
                // Configure electron window
                ElectronRunner.electronRunner.ceramicSettings({
                    'trace': function(str:String) {
                        #if debug
                        trace('app.js: ' + str);
                        #end
                    },
                    title: app.settings.title,
                    fullscreen: app.settings.fullscreen,
                    resizable: app.settings.resizable,
                    // Options of the window's creation (the runner creates it
                    // again with them if needed, and keeps them for the next
                    // launch), size and position limits
                    titleBarStyle: (app.settings.titleBarStyle:Int),
                    trafficLightX: app.settings.trafficLightX,
                    trafficLightY: app.settings.trafficLightY,
                    borderless: app.settings.windowBorderless,
                    minWidth: app.settings.windowMinWidth,
                    minHeight: app.settings.windowMinHeight,
                    windowX: app.settings.windowX != ceramic.Settings.WINDOW_POSITION_UNDEFINED ? app.settings.windowX : -1,
                    windowY: app.settings.windowY != ceramic.Settings.WINDOW_POSITION_UNDEFINED ? app.settings.windowY : -1,
                    targetWidth: app.settings.windowWidth > 0 ? app.settings.windowWidth : app.settings.targetWidth,
                    targetHeight: app.settings.windowHeight > 0 ? app.settings.windowHeight : app.settings.targetHeight
                });
            }

            // Bind some events
            if (ElectronRunner.electronRunner.listenMove != null) {
                ElectronRunner.electronRunner.listenMove(function(x:Int, y:Int) {
                    @:privateAccess app.backend.screen.emitWindowMove(x, y);
                });
            }
            if (ElectronRunner.electronRunner.listenFullscreen != null) {
                // Fullscreen events
                ElectronRunner.electronRunner.listenFullscreen(
                    function(e) {
                        ceramic.App.app.settings.fullscreen = true;
                    },
                    function(e) {
                        ceramic.App.app.settings.fullscreen = false;
                    }
                );
            }
        }
        #end

    }

    #if web

    /**
     * Updates the web container size if needed (web only).
     *
     * This function continuously monitors the HTML container size and updates
     * the Canvas element accordingly. It handles:
     * - Device pixel ratio changes
     * - Container resize events
     * - Smooth resize transitions with debouncing
     * - Visibility management during resize operations
     *
     * @param t Frame time (default 0.016 for 60fps)
     */
    static function _updateContainerSizeIfNeeded(t:Float = 0.016) {

        var containerEl = js.Browser.document.getElementById(containerElId);
        var appEl:js.html.CanvasElement = cast js.Browser.document.getElementById('app');

        if (containerEl != null && appEl != null) {
            var width:Int = containerEl.offsetWidth;
            var height:Int = containerEl.offsetHeight;

            var now = (js.Browser.window.performance.now() / 1000.0);

            if (lastResizeTime != -1) {
                if (width != lastNewWidth || height != lastNewHeight) {
                    if (lastNewWidth != -1 || lastNewHeight != -1) {
                        js.Browser.document.body.classList.add('ceramic-invisible');
                    }
                    lastResizeTime = now;
                    lastNewWidth = width;
                    lastNewHeight = height;
                    js.Browser.window.requestAnimationFrame(_updateContainerSizeIfNeeded);
                    return;
                }
            }

            if (lastResizeTime != -1 && now - lastResizeTime < 0.1) {
                js.Browser.window.requestAnimationFrame(_updateContainerSizeIfNeeded);
                return;
            }

            if (width != containerWidth || height != containerHeight || js.Browser.window.devicePixelRatio != containerPixelRatio) {

                containerWidth = width;
                containerHeight = height;
                containerPixelRatio = js.Browser.window.devicePixelRatio;

                // Update canvas size
                appEl.style.width = containerWidth + 'px';
                appEl.style.height = containerHeight + 'px';
                appEl.width = Math.round(containerWidth * js.Browser.window.devicePixelRatio);
                appEl.height = Math.round(containerHeight * js.Browser.window.devicePixelRatio);
                // Resizing a canvas clears it (render on demand)
                ceramic.App.app.requestRender();
                // clay reads the bounds of the canvas only when they may have changed
                (cast Clay.app.runtime:clay.web.WebRuntime).invalidateWindowBounds();

                // Hide weird intermediate state behind a black overlay.
                // That's not the best option but let's get away with this for now.
                resizing++;
                if (lastResizeTime != -1) {
                    js.Browser.document.body.classList.add('ceramic-invisible');
                }
                var fn = null;
                fn = function() {
                    if (resizing == 0 && readyToDisplay) {
                        js.Browser.document.body.classList.remove('ceramic-invisible');
                    }
                };
                js.Browser.window.setTimeout(() -> {
                    resizing--;
                    fn();
                }, 100);

                lastResizeTime = now;
            }
            else if (resizing == 0 && readyToDisplay) {
                // The size moved while we were debouncing (the overlay was added
                // above) but settled back to what is already applied, so there is
                // nothing to resize and no timeout will remove the overlay. Remove
                // it here, otherwise the screen stays hidden until the next real
                // resize. This happens when a window comes back from the
                // background after a transient size change.
                js.Browser.document.body.classList.remove('ceramic-invisible');
            }
        }

        js.Browser.window.requestAnimationFrame(_updateContainerSizeIfNeeded);

    }

    #if ceramic_web_update_in_background

    /**
     * Keeps Ceramic's update loop alive when the browser throttles or pauses
     * `requestAnimationFrame`, tab hidden, window minimized/unfocused/occluded, etc.
     *
     * Detection is signal-agnostic: we stamp `lastRafTimestamp` from our own rAF callback,
     * and a tiny inline Web Worker posts a heartbeat message at the target interval. When
     * the heartbeat notices rAF has been quiet for longer than the stale threshold, it
     * drives a manual tick + render. Web Worker timers are used because main-thread
     * `setInterval` is itself throttled in background tabs.
     *
     * The target interval adapts to the app's configured `updateRate` so the fallback
     * never wakes more often than the app wants. `Clay.app.shouldUpdate()` is still
     * consulted before every manual tick as a final gate.
     */
    static function _setupBackgroundUpdate():Void {

        var configuredRate = Clay.app.config.updateRate;
        var intervalMs:Int = configuredRate > 0 ? Math.ceil(configuredRate * 1000) : 100;
        if (intervalMs < 100) intervalMs = 100;
        var staleThresholdMs:Float = intervalMs * 2 > 200 ? intervalMs * 2 : 200;

        function stampRaf(_:Float) {
            if (Clay.app.hasShutdown || Clay.app.shuttingDown) return;
            lastRafTimestamp = js.Browser.window.performance.now();
            js.Browser.window.requestAnimationFrame(stampRaf);
        }
        stampRaf(0);

        function drainTick(_:Dynamic) {
            if (Clay.app.hasShutdown || Clay.app.shuttingDown) {
                if (backgroundWorker != null) {
                    backgroundWorker.terminate();
                    backgroundWorker = null;
                }
                return;
            }
            var now = js.Browser.window.performance.now();
            if (now - lastRafTimestamp <= staleThresholdMs) return;

            // The clock of the animation frames (`clay.web.WebRuntime.timestamp()`): a tick
            // made here is followed by ticks of animation frames when the page comes back
            var timestamp = clay.web.WebRuntime.timestamp();

            // Throttled (`settings.idleUpdateRate`): not more often than its rate, which
            // replaces the interval of the heartbeat when it is longer
            if (backgroundThrottleInterval > 0 && timestamp - Clay.app.timestamp < backgroundThrottleInterval - 0.005
                && !Clay.app.throttle.activityPending) return;

            if (Clay.app.shouldUpdate(timestamp)) {
                Clay.app.emitTick(timestamp);
            }
            // Same decision as a regular frame: with `settings.renderOnDemand`, the app
            // draws nothing when nothing was requested
            Clay.app.renderSkipped = false;
            Clay.app.emitRender();
            backgroundThrottleInterval = Clay.app.throttleInterval(timestamp, !Clay.app.renderSkipped);
        }

        var workerSrc = 'setInterval(function(){postMessage(0);}, ' + intervalMs + ');';
        var blob = new js.html.Blob([workerSrc], {type: 'application/javascript'});
        var url = js.html.URL.createObjectURL(blob);
        backgroundWorker = new js.html.Worker(url);
        backgroundWorker.onmessage = drainTick;

    }

    #end

    #end

    /**
     * Flag indicating if the display is ready for rendering.
     */
    static var _displayReady:Bool = false;

    /**
     * Callback function waiting for display ready state.
     */
    static var _pendingDisplayReadyDone:Void->Void = null;

    /**
     * Application loader that waits for display ready state.
     *
     * This loader ensures the application doesn't start rendering until
     * the display system is fully initialized and ready.
     *
     * @param done Callback to execute when display is ready
     */
    static function _appLoaderCheckDisplayReady(done:Void->Void) {

        if (_displayReady) {
            done();
        }
        else {
            _pendingDisplayReadyDone = done;
        }

    }

    /**
     * Called when the Clay backend is ready and initialized.
     *
     * This function handles final initialization steps including:
     * - Key-value storage initialization
     * - Web-specific display setup and extension loading
     * - Electron runner communication
     * - Display readiness management
     *
     * This method is called by ClayEvents and should not be called directly.
     */
    @:allow(backend.ClayEvents)
    static function ready():Void {

        app.backend.io.initKeyValueIfNeeded();

        #if web

        _displayReady = false;
        app.loaders.push(_appLoaderCheckDisplayReady);

        // Load platform-specific graphics extensions (e.g., OES_standard_derivatives on WebGL)
        Clay.app.graphics.loadExtensions();

        if (ElectronRunner.electronRunner != null) {
            if (app.settings.windowStartsHidden) {
                // The window of the runner is created hidden and shown when it is told the app
                // is ready. An app that asked for a window that starts hidden gets what it gets
                // on the other targets: the window shows after the first frame drawn once the
                // app is ready, so that what the app does to its window when it is ready (the
                // size and the place it restores) is never seen being done.
                var told = false;
                var tell = function() {
                    if (told) return;
                    told = true;
                    ElectronRunner.electronRunner.ceramicReady();
                };
                app.onceReady(null, function() {
                    app.onceFinishDraw(null, function() {
                        // A size the app gave its window when it got ready reaches the page a
                        // moment later: the window shows with a frame drawn at that size
                        var since = js.Browser.window.performance.now();
                        var check:Void->Void = null;
                        check = function() {
                            var width = app.settings.windowWidth;
                            var height = app.settings.windowHeight;
                            var sized = width <= 0 || height <= 0
                                || (js.Browser.window.innerWidth == width && js.Browser.window.innerHeight == height);
                            if (sized || js.Browser.window.performance.now() - since > 600) {
                                app.onceFinishDraw(null, tell);
                                app.requestRender();
                            }
                            else {
                                js.Browser.window.setTimeout(check, 16);
                            }
                        };
                        check();
                    });
                    app.requestRender();
                });
                // (an app that never gets ready, or never draws, still has a window to tell why)
                js.Browser.window.setTimeout(tell, 4000);
            }
            else {
                ElectronRunner.electronRunner.ceramicReady();
            }
        }

        #if ceramic_web_update_in_background
        _setupBackgroundUpdate();
        #end

        // Remove "ceramic-invisible" class once we are ready to display
        var intervalId:Dynamic = null;
        function checkSizeReady() {
            var containerElId:String = app.settings.backend.webParent != null ? app.settings.backend.webParent.id : 'ceramic-app';
            var containerEl = js.Browser.document.getElementById(containerElId);
            var appEl:js.html.CanvasElement = cast js.Browser.document.getElementById('app');
            if (appEl.offsetWidth == containerEl.offsetWidth) {
                // If container size is different than app size, that means layout
                // is not at a stable state and we should wait more
                readyToDisplay = true;
                js.Browser.window.clearInterval(intervalId);
            }
            if (readyToDisplay) {
                if (resizing == 0) {
                    js.Browser.document.body.classList.remove('ceramic-invisible');
                }
                _displayReady = true;
                if (_pendingDisplayReadyDone != null) {
                    var done = _pendingDisplayReadyDone;
                    _pendingDisplayReadyDone = null;
                    done();
                    done = null;
                }
            }
        }
        intervalId = js.Browser.window.setInterval(checkSizeReady, 500);

        #else

        _displayReady = true;

        #end

    }

/// Internal

    /**
     * Configures screen orientation for mobile devices (SDL platforms only).
     *
     * This function converts Ceramic's orientation settings into SDL hints
     * to control which orientations are allowed on mobile platforms.
     *
     * Supported orientations:
     * - Portrait (upright)
     * - Portrait upside down
     * - Landscape left
     * - Landscape right
     *
     * Multiple orientations can be combined using bitwise OR operations.
     */
    static function configureOrientation() {

        #if clay_sdl
        var app = ceramic.App.app;

        if (app.settings.orientation != NONE) {

            // Tell SDL which orientation(s) to use, if any is provided

            var hint = [];
            if ((app.settings.orientation & ScreenOrientation.PORTRAIT_UPRIGHT) != 0) {
                hint.push('Portrait');
            }
            if ((app.settings.orientation & ScreenOrientation.PORTRAIT_UPSIDE_DOWN) != 0) {
                hint.push('PortraitUpsideDown');
            }
            if ((app.settings.orientation & ScreenOrientation.LANDSCAPE_LEFT) != 0) {
                hint.push('LandscapeLeft');
            }
            if ((app.settings.orientation & ScreenOrientation.LANDSCAPE_RIGHT) != 0) {
                hint.push('LandscapeRight');
            }


            SDL.setHint(SDL.SDL_HINT_ORIENTATIONS, hint.join(' '));

        }
        #end

    }

}

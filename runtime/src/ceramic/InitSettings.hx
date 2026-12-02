package ceramic;

/**
 * Same as Settings, but for app startup (inside Project.new(settings)).
 * Read-only values can still be edited at that stage.
 *
 * InitSettings provides write access to all application settings during
 * the initialization phase. This includes settings that are normally
 * read-only after startup, such as window dimensions, antialiasing,
 * and backend configuration.
 *
 * This class wraps the Settings instance and provides setters for
 * properties that are immutable after initialization. It's only
 * available in the Project constructor.
 *
 * Example usage:
 * ```haxe
 * class Project extends App {
 *     function new(settings:InitSettings) {
 *         settings.targetWidth = 1920;
 *         settings.targetHeight = 1080;
 *         settings.windowWidth = 1280;
 *         settings.windowHeight = 720;
 *         settings.antialiasing = 4;
 *         settings.title = "My Game";
 *
 *         super();
 *     }
 * }
 * ```
 *
 * @see Settings
 * @see App
 */
class InitSettings {

    /**
     * App settings
     */
    private var settings:Settings;

    @:allow(ceramic.App)
    private function new(settings:Settings) {

        this.settings = settings;

    }

    /**
     * Target width. Affects window size at startup
     * and affects screen scaling at any time.
     * Ignored if set to 0 (default)
     */
    public var targetWidth(get,set):Int;
    inline function get_targetWidth():Int {
        return settings.targetWidth;
    }
    inline function set_targetWidth(targetWidth:Int):Int {
        return settings.targetWidth = targetWidth;
    }

    /**
     * Target height. Affects window size at startup
     * and affects screen scaling at any time.
     * Ignored if set to 0 (default)
     */
    public var targetHeight(get,set):Int;
    inline function get_targetHeight():Int {
        return settings.targetHeight;
    }
    inline function set_targetHeight(targetHeight:Int):Int {
        return settings.targetHeight = targetHeight;
    }

    /**
     * Target width and height. Affects window size at startup
     * and affects screen scaling at any time.
     * Ignored if set to 0 (default)
     * @param targetWidth Target width
     * @param targetHeight Target height
     */
    inline public function targetSize(targetWidth:Int, targetHeight:Int):Void {
        settings.targetWidth = targetWidth;
        settings.targetHeight = targetHeight;
    }

    /**
     * Target window width at startup
     * Uses `targetWidth` as fallback if set to 0 (default)
     */
    public var windowWidth(get,set):Int;
    inline function get_windowWidth():Int {
        return settings.windowWidth;
    }
    inline function set_windowWidth(windowWidth:Int):Int {
        return settings.windowWidth = windowWidth;
    }

    /**
     * Target window height at startup
     * Uses `targetHeight` as fallback if set to 0 (default)
     */
    public var windowHeight(get,set):Int;
    inline function get_windowHeight():Int {
        return settings.windowHeight;
    }
    inline function set_windowHeight(windowHeight:Int):Int {
        return settings.windowHeight = windowHeight;
    }

    /**
     * Target window width and height at startup
     * Uses `targetWidth` and `targetHeight` as fallback if set to 0 (default)
     * @param windowWidth Window width
     * @param windowHeight Window height
     */
    inline public function windowSize(windowWidth:Int, windowHeight:Int):Void {
        settings.windowSize(windowWidth, windowHeight);
    }

    /**
     * Target density. Affects the quality of textures
     * being loaded. Changing it at runtime will update
     * texture quality if needed.
     * Ignored if set to 0 (default)
     */
    public var targetDensity(get,set):Int;
    inline function get_targetDensity():Int {
        return settings.targetDensity;
    }
    inline function set_targetDensity(targetDensity:Int):Int {
        return settings.targetDensity = targetDensity;
    }

    /**
     * Background color.
     */
    public var background(get,set):Color;
    inline function get_background():Color {
        return settings.background;
    }
    inline function set_background(background:Color):Color {
        return settings.background = background;
    }

    /**
     * Screen scaling (FIT, FILL, RESIZE, FIT_RESIZE).
     */
    public var scaling(get,set):ScreenScaling;
    inline function get_scaling():ScreenScaling {
        return settings.scaling;
    }
    inline function set_scaling(scaling:ScreenScaling):ScreenScaling {
        return settings.scaling = scaling;
    }

    /**
     * App window title.
     */
    public var title(get,set):String;
    inline function get_title():String {
        return settings.title;
    }
    inline function set_title(title:String):String {
        return settings.title = title;
    }

    /**
     * Fullscreen enabled or not.
     */
    public var fullscreen(get,set):Bool;
    inline function get_fullscreen():Bool {
        return settings.fullscreen;
    }
    inline function set_fullscreen(fullscreen:Bool):Bool {
        return settings.fullscreen = fullscreen;
    }

    /**
     * Mouse cursor shown or hidden while over the app.
     */
    public var cursorVisible(get,set):Bool;
    inline function get_cursorVisible():Bool {
        return settings.cursorVisible;
    }
    inline function set_cursorVisible(cursorVisible:Bool):Bool {
        return settings.cursorVisible = cursorVisible;
    }

    /**
     * Target FPS. Using default FPS if value < 1 or try to match the given value if >= 1.
     */
    public var targetFps(get,set):Int;
    inline function get_targetFps():Int {
        return settings.targetFps;
    }
    inline function set_targetFps(targetFps:Int):Int {
        return settings.targetFps = targetFps;
    }

    /**
     * Maximum app update delta time.
     * During app update (at each frame), `app.delta` will be capped to `maxDelta`
     * if its value is above `maxDelta`.
     * If needed, use `app.realDelta` to get real elapsed time since last frame.
     */
    public var maxDelta(get,set):Float;
    inline function get_maxDelta():Float {
        return settings.maxDelta;
    }
    inline function set_maxDelta(maxDelta:Float):Float {
        return settings.maxDelta = maxDelta;
    }

    /**
     * Override app update delta time.
     * This can be used to ignore completely the actual elapsed time between frames
     * and replace it with an explicit delta time of your choice.
     * This will affect timers, tween, systems update etc...
     * Use with caution.
     */
    public var overrideDelta(get,set):Float;
    inline function get_overrideDelta():Float {
        return settings.overrideDelta;
    }
    inline function set_overrideDelta(overrideDelta:Float):Float {
        return settings.overrideDelta = overrideDelta;
    }

    /**
     * Render on demand (default `false`): when `true`, a frame is drawn only when
     * something requested it. See `Settings.renderOnDemand`.
     */
    public var renderOnDemand(get,set):Bool;
    inline function get_renderOnDemand():Bool {
        return settings.renderOnDemand;
    }
    inline function set_renderOnDemand(renderOnDemand:Bool):Bool {
        return settings.renderOnDemand = renderOnDemand;
    }

    /**
     * With `renderOnDemand`: draw a frame each time a timer, a main thread callback or
     * an input event ran app code (default `true`). See `Settings.renderAfterTimersAndInput`.
     */
    public var renderAfterTimersAndInput(get,set):Bool;
    inline function get_renderAfterTimersAndInput():Bool {
        return settings.renderAfterTimersAndInput;
    }
    inline function set_renderAfterTimersAndInput(renderAfterTimersAndInput:Bool):Bool {
        return settings.renderAfterTimersAndInput = renderAfterTimersAndInput;
    }

    /**
     * With `renderOnDemand`: the most updates per second at rest or in the background
     * (default `0`: no cap). See `Settings.idleUpdateRate`.
     */
    public var idleUpdateRate(get,set):Float;
    inline function get_idleUpdateRate():Float {
        return settings.idleUpdateRate;
    }
    inline function set_idleUpdateRate(idleUpdateRate:Float):Float {
        return settings.idleUpdateRate = idleUpdateRate;
    }

    /**
     * With `idleUpdateRate`: seconds at the normal rate after the last activity (default
     * `0.5`). See `Settings.idleDelay`.
     */
    public var idleDelay(get,set):Float;
    inline function get_idleDelay():Float {
        return settings.idleDelay;
    }
    inline function set_idleDelay(idleDelay:Float):Float {
        return settings.idleDelay = idleDelay;
    }

    /**
     * Seconds after the window stops being visible before the app sleeps (default `-1`:
     * never). See `Settings.hiddenSleepDelay`.
     */
    public var hiddenSleepDelay(get,set):Float;
    inline function get_hiddenSleepDelay():Float {
        return settings.hiddenSleepDelay;
    }
    inline function set_hiddenSleepDelay(hiddenSleepDelay:Float):Float {
        return settings.hiddenSleepDelay = hiddenSleepDelay;
    }

    /**
     * Seconds without any sound playing before the audio device is stopped (default `-1`:
     * never). See `Settings.audioIdleStopDelay`.
     */
    public var audioIdleStopDelay(get,set):Float;
    inline function get_audioIdleStopDelay():Float {
        return settings.audioIdleStopDelay;
    }
    inline function set_audioIdleStopDelay(audioIdleStopDelay:Float):Float {
        return settings.audioIdleStopDelay = audioIdleStopDelay;
    }

    /**
     * With `renderOnDemand`: handle a discrete input event at once while nothing renders
     * continuously (default `true`). Web; the native loop already ticks at once for a
     * discrete event while idle. See `Settings.earlyTickOnInput`.
     */
    public var earlyTickOnInput(get,set):Bool;
    inline function get_earlyTickOnInput():Bool {
        return settings.earlyTickOnInput;
    }
    inline function set_earlyTickOnInput(earlyTickOnInput:Bool):Bool {
        return @:privateAccess settings.earlyTickOnInput = earlyTickOnInput;
    }


    /**
     * If set to `true` (default). Default mouse wheel events
     * will be prevented. This is relevant when running the ceramic
     * app from an `iframe` inside a page that can scroll.
     */
    public var preventDefaultMouseWheel(get,set):Bool;
    inline function get_preventDefaultMouseWheel():Bool {
        return settings.preventDefaultMouseWheel;
    }
    inline function set_preventDefaultMouseWheel(preventDefaultMouseWheel:Bool):Bool {
        return settings.preventDefaultMouseWheel = preventDefaultMouseWheel;
    }

    /**
     * Deliver smooth scrolling on the beat of the frames when the platform dispatches
     * it unevenly (Safari, macOS native). See `Settings.wheelResampling`.
     */
    public var wheelResampling(get,set):Bool;
    inline function get_wheelResampling():Bool {
        return settings.wheelResampling;
    }
    inline function set_wheelResampling(wheelResampling:Bool):Bool {
        return settings.wheelResampling = wheelResampling;
    }

    /**
     * If set to `true` (default). Default touch events
     * will be prevented. This is relevant when running the ceramic
     * app from an `iframe` inside a page that can scroll,
     * on a touchscreen device.
     */
    public var preventDefaultTouches(get,set):Bool;
    inline function get_preventDefaultTouches():Bool {
        return settings.preventDefaultTouches;
    }
    inline function set_preventDefaultTouches(preventDefaultTouches:Bool):Bool {
        return settings.preventDefaultTouches = preventDefaultTouches;
    }

    /**
     * Setup screen orientation. Default is `NONE`,
     * meaning nothing is enforced and project defaults will be used.
     */
    public var orientation(get,set):ScreenOrientation;
    inline function get_orientation():ScreenOrientation {
        return settings.orientation;
    }
    inline function set_orientation(orientation:ScreenOrientation):ScreenOrientation {
        return @:privateAccess settings.orientation = orientation;
    }

    /**
     * Antialiasing value (0 means disabled).
     */
    public var antialiasing(get,set):Int;
    inline function get_antialiasing():Int {
        return settings.antialiasing;
    }
    inline function set_antialiasing(antialiasing:Int):Int {
        return @:privateAccess settings.antialiasing = antialiasing;
    }

    /**
     * Whether the window has a depth buffer (clay backend). Default: true. See `Settings.windowDepthBuffer`.
     */
    public var windowDepthBuffer(get,set):Bool;
    inline function get_windowDepthBuffer():Bool {
        return settings.windowDepthBuffer;
    }
    inline function set_windowDepthBuffer(windowDepthBuffer:Bool):Bool {
        return @:privateAccess settings.windowDepthBuffer = windowDepthBuffer;
    }

    /**
     * Whether the window has a stencil buffer (clay backend). Default: true. See `Settings.windowStencilBuffer`.
     */
    public var windowStencilBuffer(get,set):Bool;
    inline function get_windowStencilBuffer():Bool {
        return settings.windowStencilBuffer;
    }
    inline function set_windowStencilBuffer(windowStencilBuffer:Bool):Bool {
        return @:privateAccess settings.windowStencilBuffer = windowStencilBuffer;
    }

    // Native loop (clay backend, macOS): drawables, wait for the drawable first, frame pacing

    /**
     * Number of drawables of the Metal layer the app renders to (macOS): 2 or 3, 0 to leave it alone. Default: 2. See `Settings.maxDrawables`.
     */
    public var maxDrawables(get,set):Int;
    inline function get_maxDrawables():Int {
        return settings.maxDrawables;
    }
    inline function set_maxDrawables(maxDrawables:Int):Int {
        return @:privateAccess settings.maxDrawables = maxDrawables;
    }

    /**
     * Wait for the drawable at the start of the frame, before input is read (macOS). Default: true. See `Settings.waitDrawableFirst`.
     */
    public var waitDrawableFirst(get,set):Bool;
    inline function get_waitDrawableFirst():Bool {
        return settings.waitDrawableFirst;
    }
    inline function set_waitDrawableFirst(waitDrawableFirst:Bool):Bool {
        return @:privateAccess settings.waitDrawableFirst = waitDrawableFirst;
    }

    /**
     * Frames near the deadline, among the last 120, that stop the wait for the drawable first. Unit: frames. Default: 3. See `Settings.waitDrawableFirstSlowFrames`.
     */
    public var waitDrawableFirstSlowFrames(get,set):Int;
    inline function get_waitDrawableFirstSlowFrames():Int {
        return settings.waitDrawableFirstSlowFrames;
    }
    inline function set_waitDrawableFirstSlowFrames(waitDrawableFirstSlowFrames:Int):Int {
        return @:privateAccess settings.waitDrawableFirstSlowFrames = waitDrawableFirstSlowFrames;
    }

    /**
     * Calm frames in a row that resume the wait for the drawable first. Unit: frames. Default: 60. See `Settings.waitDrawableFirstFastFrames`.
     */
    public var waitDrawableFirstFastFrames(get,set):Int;
    inline function get_waitDrawableFirstFastFrames():Int {
        return settings.waitDrawableFirstFastFrames;
    }
    inline function set_waitDrawableFirstFastFrames(waitDrawableFirstFastFrames:Int):Int {
        return @:privateAccess settings.waitDrawableFirstFastFrames = waitDrawableFirstFastFrames;
    }

    /**
     * Longest run of fast frames needed to resume the wait for the drawable first. Unit: seconds. Default: 2.0. See `Settings.waitDrawableFirstBackoffCap`.
     */
    public var waitDrawableFirstBackoffCap(get,set):Float;
    inline function get_waitDrawableFirstBackoffCap():Float {
        return settings.waitDrawableFirstBackoffCap;
    }
    inline function set_waitDrawableFirstBackoffCap(waitDrawableFirstBackoffCap:Float):Float {
        return @:privateAccess settings.waitDrawableFirstBackoffCap = waitDrawableFirstBackoffCap;
    }

    /**
     * Margin frame pacing (macOS). Default: true. See `Settings.framePacing`.
     */
    public var framePacing(get,set):Bool;
    inline function get_framePacing():Bool {
        return settings.framePacing;
    }
    inline function set_framePacing(framePacing:Bool):Bool {
        return @:privateAccess settings.framePacing = framePacing;
    }

    /**
     * Fixed part of the frame pacing margin. Unit: seconds. Default: 0.004. See `Settings.framePacingFloor`.
     */
    public var framePacingFloor(get,set):Float;
    inline function get_framePacingFloor():Float {
        return settings.framePacingFloor;
    }
    inline function set_framePacingFloor(framePacingFloor:Float):Float {
        return @:privateAccess settings.framePacingFloor = framePacingFloor;
    }

    /**
     * Multiple of the worst recent work in the frame pacing margin. Default: 2.0. See `Settings.framePacingMultiple`.
     */
    public var framePacingMultiple(get,set):Float;
    inline function get_framePacingMultiple():Float {
        return settings.framePacingMultiple;
    }
    inline function set_framePacingMultiple(framePacingMultiple:Float):Float {
        return @:privateAccess settings.framePacingMultiple = framePacingMultiple;
    }

    /**
     * Largest number of frames over which the worst work is taken for the frame pacing margin. Unit: frames. Default: 120. See `Settings.framePacingWindow`.
     */
    public var framePacingWindow(get,set):Int;
    inline function get_framePacingWindow():Int {
        return settings.framePacingWindow;
    }
    inline function set_framePacingWindow(framePacingWindow:Int):Int {
        return @:privateAccess settings.framePacingWindow = framePacingWindow;
    }

    /**
     * Smallest number of frames over which the worst work is taken for the frame pacing margin. Unit: frames. Default: 8. See `Settings.framePacingMinWindow`.
     */
    public var framePacingMinWindow(get,set):Int;
    inline function get_framePacingMinWindow():Int {
        return settings.framePacingMinWindow;
    }
    inline function set_framePacingMinWindow(framePacingMinWindow:Int):Int {
        return @:privateAccess settings.framePacingMinWindow = framePacingMinWindow;
    }

    /**
     * App collections.
     */
    public var collections(get,set):Void->AutoCollections;
    inline function get_collections():Void->AutoCollections {
        return settings.collections;
    }
    inline function set_collections(collections:Void->AutoCollections):Void->AutoCollections {
        return @:privateAccess settings.collections = collections;
    }

    /**
     * App info (useful when dynamically loaded, not needed otherwise).
     */
    public var appInfo(get,set):Dynamic;
    inline function get_appInfo():Dynamic {
        return settings.appInfo;
    }
    inline function set_appInfo(appInfo:Dynamic):Dynamic {
        return @:privateAccess settings.appInfo = appInfo;
    }

    /**
     * Horizontal position of the window at startup, in desktop coordinates
     * (`Settings.WINDOW_POSITION_UNDEFINED`, the default: chosen by the system).
     * @see Settings.windowX
     */
    public var windowX(get,set):Int;
    inline function get_windowX():Int {
        return settings.windowX;
    }
    inline function set_windowX(windowX:Int):Int {
        return settings.windowX = windowX;
    }

    /**
     * Vertical position of the window at startup, in desktop coordinates
     * (`Settings.WINDOW_POSITION_UNDEFINED`, the default: chosen by the system).
     * @see Settings.windowY
     */
    public var windowY(get,set):Int;
    inline function get_windowY():Int {
        return settings.windowY;
    }
    inline function set_windowY(windowY:Int):Int {
        return settings.windowY = windowY;
    }

    /**
     * Window position at startup. Same as assigning `windowX` and `windowY`.
     * @param windowX Horizontal position of the window
     * @param windowY Vertical position of the window
     */
    inline public function windowPosition(windowX:Int, windowY:Int):Void {
        settings.windowPosition(windowX, windowY);
    }

    /**
     * Smallest width the user can give to the window (0: no minimum).
     */
    public var windowMinWidth(get,set):Int;
    inline function get_windowMinWidth():Int {
        return settings.windowMinWidth;
    }
    inline function set_windowMinWidth(windowMinWidth:Int):Int {
        return settings.windowMinWidth = windowMinWidth;
    }

    /**
     * Smallest height the user can give to the window (0: no minimum).
     */
    public var windowMinHeight(get,set):Int;
    inline function get_windowMinHeight():Int {
        return settings.windowMinHeight;
    }
    inline function set_windowMinHeight(windowMinHeight:Int):Int {
        return settings.windowMinHeight = windowMinHeight;
    }

    /**
     * Minimum window width and height. Same as assigning `windowMinWidth`
     * and `windowMinHeight`.
     * @param windowMinWidth Minimum window width
     * @param windowMinHeight Minimum window height
     */
    inline public function windowMinSize(windowMinWidth:Int, windowMinHeight:Int):Void {
        settings.windowMinSize(windowMinWidth, windowMinHeight);
    }

    /**
     * Whether the window has no border and no title bar of the system.
     */
    public var windowBorderless(get,set):Bool;
    inline function get_windowBorderless():Bool {
        return settings.windowBorderless;
    }
    inline function set_windowBorderless(windowBorderless:Bool):Bool {
        return settings.windowBorderless = windowBorderless;
    }

    /**
     * Whether a borderless window keeps the shadow of the system and, from
     * Windows 11, its rounded corners and thin border (Windows native builds).
     */
    public var windowBorderlessShadow(get,set):Bool;
    inline function get_windowBorderlessShadow():Bool {
        return settings.windowBorderlessShadow;
    }
    inline function set_windowBorderlessShadow(windowBorderlessShadow:Bool):Bool {
        return @:privateAccess settings.windowBorderlessShadow = windowBorderlessShadow;
    }

    /**
     * Whether the window is created hidden and shown after the first frame
     * presented once the app is ready.
     */
    public var windowStartsHidden(get,set):Bool;
    inline function get_windowStartsHidden():Bool {
        return settings.windowStartsHidden;
    }
    inline function set_windowStartsHidden(windowStartsHidden:Bool):Bool {
        return @:privateAccess settings.windowStartsHidden = windowStartsHidden;
    }

    /**
     * macOS native builds: whether trackpad and Magic Mouse scrolling keeps
     * its momentum after the fingers leave the surface. Applies at launch.
     */
    public var scrollMomentum(get,set):Bool;
    inline function get_scrollMomentum():Bool {
        return settings.scrollMomentum;
    }
    inline function set_scrollMomentum(scrollMomentum:Bool):Bool {
        return @:privateAccess settings.scrollMomentum = scrollMomentum;
    }

    /**
     * Whether audio is initialized (default true). When false, no audio
     * device, audio thread or web audio context is created and audio calls
     * do nothing. Applies at launch.
     */
    public var audio(get,set):Bool;
    inline function get_audio():Bool {
        return settings.audio;
    }
    inline function set_audio(audio:Bool):Bool {
        return @:privateAccess settings.audio = audio;
    }

    /**
     * How the title bar of the window is shown (macOS native builds).
     */
    public var titleBarStyle(get,set):TitleBarStyle;
    inline function get_titleBarStyle():TitleBarStyle {
        return settings.titleBarStyle;
    }
    inline function set_titleBarStyle(titleBarStyle:TitleBarStyle):TitleBarStyle {
        return settings.titleBarStyle = titleBarStyle;
    }

    /**
     * Left of the close button of an `OVERLAY` title bar from the left edge
     * of the window (negative: the place the system gives).
     */
    public var trafficLightX(get,set):Float;
    inline function get_trafficLightX():Float {
        return settings.trafficLightX;
    }
    inline function set_trafficLightX(trafficLightX:Float):Float {
        return settings.trafficLightX = trafficLightX;
    }

    /**
     * Top of the window buttons of an `OVERLAY` title bar from the top edge
     * of the window (negative: the place the system gives).
     */
    public var trafficLightY(get,set):Float;
    inline function get_trafficLightY():Float {
        return settings.trafficLightY;
    }
    inline function set_trafficLightY(trafficLightY:Float):Float {
        return settings.trafficLightY = trafficLightY;
    }

    /**
     * Position of the window buttons of an `OVERLAY` title bar on macOS.
     * @param trafficLightX Left of the close button from the left edge of the window
     * @param trafficLightY Top of the buttons from the top edge of the window
     */
    inline public function trafficLightPosition(trafficLightX:Float, trafficLightY:Float):Void {
        settings.trafficLightPosition(trafficLightX, trafficLightY);
    }

    /**
     * Whether the window can be resized or not.
     */
    public var resizable(get,set):Bool;
    inline function get_resizable():Bool {
        return settings.resizable;
    }
    inline function set_resizable(resizable:Bool):Bool {
        return @:privateAccess settings.resizable = resizable;
    }

    /**
     * Assets path.
     */
    public var assetsPath(get,set):String;
    inline function get_assetsPath():String {
        return settings.assetsPath;
    }
    inline function set_assetsPath(assetsPath:String):String {
        return @:privateAccess settings.assetsPath = assetsPath;
    }

    /**
     * Settings passed to backend.
     */
    public var backend(get,set):Dynamic;
    inline function get_backend():Dynamic {
        return settings.backend;
    }
    inline function set_backend(backend:Dynamic):Dynamic {
        return @:privateAccess settings.backend = backend;
    }

    /**
     * Default font asset
     */
    public var defaultFont(get,set):AssetId<String>;
    inline function get_defaultFont():AssetId<String> {
        return settings.defaultFont;
    }
    inline function set_defaultFont(defaultFont:AssetId<String>):AssetId<String> {
        return @:privateAccess settings.defaultFont = defaultFont;
    }

    /**
     * Default shader asset
     */
    public var defaultShader(get,set):Class<shade.Shader>;
    inline function get_defaultShader():Class<shade.Shader> {
        return settings.defaultShader;
    }
    inline function set_defaultShader(defaultShader:Class<shade.Shader>):Class<shade.Shader> {
        return @:privateAccess settings.defaultShader = defaultShader;
    }

}

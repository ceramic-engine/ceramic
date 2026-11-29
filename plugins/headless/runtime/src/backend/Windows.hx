package backend;

#if !no_backend_docs
/**
 * Windows implementation for the headless backend: there is no window at all in a headless environment,
 * so every function answers that it is not supported and no event is ever
 * emitted (see `spec.Windows`).
 */
#end
class Windows implements tracker.Events implements spec.Windows {

    public function new() {}

/// Events (never emitted by this backend)

    @event function resize(windowId:Int);

    @event function move(windowId:Int, x:Int, y:Int);

    @event function focusChange(windowId:Int, focused:Bool);

    @event function stateChange(windowId:Int);

    @event function closeRequest(windowId:Int);

    @event function mouseDown(windowId:Int, buttonId:Int, x:Float, y:Float);

    @event function mouseUp(windowId:Int, buttonId:Int, x:Float, y:Float);

    @event function mouseMove(windowId:Int, x:Float, y:Float);

    @event function mouseWheel(windowId:Int, x:Float, y:Float);

    @event function mouseScroll(windowId:Int, deltaX:Float, deltaY:Float, unit:ceramic.ScrollUnit, phase:ceramic.ScrollPhase);

    @event function mouseLeave(windowId:Int);

    @event function mainCloseRequest();

    @event function filesDropped(windowId:Int, paths:Array<String>);

/// Public API

    public function supportsMultipleWindows():Bool {

        return false;

    }

    public function mainWindowId():Int {

        return 0;

    }

    public function create(options:ceramic.WindowOptions):Int {

        return -1;

    }

    public function destroy(windowId:Int):Void {}

    public function exists(windowId:Int):Bool {

        return false;

    }

    public function getPixelWidth(windowId:Int):Int {

        return 0;

    }

    public function getPixelHeight(windowId:Int):Int {

        return 0;

    }

    public function getDensity(windowId:Int):Float {

        return 1.0;

    }

    public function getDesktopScale(windowId:Int):Float {

        return 1.0;

    }

    public function setIgnoresMouse(windowId:Int, ignores:Bool):Void {}

    public function getPosition(windowId:Int, result:Array<Int>):Bool {

        return false;

    }

    public function setPosition(windowId:Int, x:Int, y:Int):Bool {

        return false;

    }

    public function setSize(windowId:Int, width:Int, height:Int):Bool {

        return false;

    }

    public function setMinSize(windowId:Int, width:Int, height:Int):Void {}

    public function setTitle(windowId:Int, title:String):Void {}

    public function show(windowId:Int):Void {}

    public function hide(windowId:Int):Void {}

    public function isVisible(windowId:Int):Bool {

        return false;

    }

    public function minimize(windowId:Int):Void {}

    public function maximize(windowId:Int):Void {}

    public function restore(windowId:Int):Void {}

    public function isMinimized(windowId:Int):Bool {

        return false;

    }

    public function isMaximized(windowId:Int):Bool {

        return false;

    }

    public function isFocused(windowId:Int):Bool {

        return false;

    }

    public function activate(windowId:Int):Void {}

    public function setFullscreen(windowId:Int, fullscreen:Bool):Bool {

        return false;

    }

    public function isFullscreen(windowId:Int):Bool {

        return false;

    }

    public function setBorderless(windowId:Int, borderless:Bool):Void {}

    public function setTitleBarStyle(windowId:Int, style:ceramic.TitleBarStyle, buttonsX:Float, buttonsY:Float):Void {}

    public function setHitRegions(windowId:Int, regions:Array<Float>):Void {}

    public function showWindowMenu(windowId:Int, x:Float, y:Float):Void {}

    public function getDisplayBounds(windowId:Int, result:Array<Int>):Bool {

        return false;

    }

    public function present(windowId:Int, texture:ceramic.Texture, background:ceramic.Color, transparent:Bool):Void {}

    public function endPresent():Void {}

    public function getGlobalMousePosition(result:Array<Float>):Bool {

        return false;

    }

    public function captureMouse(enabled:Bool):Bool {

        return false;

    }

    public function windowAtGlobalPoint(x:Float, y:Float):Int {

        return -1;

    }

    public function getDisplays(result:Array<Float>):Int {

        return 0;

    }

    public function setQuitOnMainWindowClose(quit:Bool):Void {}

}

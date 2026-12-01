package ceramic;

import ceramic.Shortcuts.*;

/**
 * The point of the screen sounds are heard from.
 *
 * A sound that follows a visual (see `AudioEventInstance.follow()`) gets
 * its pan from how far to the left or to the right of the listener the
 * visual is, and its volume from its distance to the listener.
 *
 * By default the listener is the center of the screen. It can follow a
 * visual instead, the character the player controls for instance:
 *
 * ```haxe
 * audio.listener.follow(hero);
 * ```
 */
class AudioListener {

    /**
     * The visual the listener follows, if any.
     */
    public var visual(default, null):Visual = null;

    var fixed:Bool = false;

    var fixedX:Float = 0;

    var fixedY:Float = 0;

    static var _point:Point = new Point();

    @:allow(ceramic.Audio)
    function new() {}

    /**
     * Makes the listener follow a visual: sounds are heard from where its
     * anchor is on screen.
     */
    public function follow(visual:Visual):Void {

        this.visual = visual;
        fixed = false;

    }

    /**
     * Puts the listener at a position of the screen.
     */
    public function pos(x:Float, y:Float):Void {

        visual = null;
        fixed = true;
        fixedX = x;
        fixedY = y;

    }

    /**
     * Puts the listener back at the center of the screen.
     */
    public function reset():Void {

        visual = null;
        fixed = false;

    }

    /**
     * Horizontal position of the listener, in screen coordinates.
     */
    public var x(get, never):Float;
    function get_x():Float {
        if (visual != null && !visual.destroyed) {
            visual.visualToScreen(visual.width * visual.anchorX, visual.height * visual.anchorY, _point);
            return _point.x;
        }
        return fixed ? fixedX : screen.width * 0.5;
    }

    /**
     * Vertical position of the listener, in screen coordinates.
     */
    public var y(get, never):Float;
    function get_y():Float {
        if (visual != null && !visual.destroyed) {
            visual.visualToScreen(visual.width * visual.anchorX, visual.height * visual.anchorY, _point);
            return _point.y;
        }
        return fixed ? fixedY : screen.height * 0.5;
    }

}

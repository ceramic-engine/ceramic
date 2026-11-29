// New code for the Haxe port of GPUI: what GPUI's `PlatformDisplay`
// (gpui-pre 0.3.10, src/platform.rs, Zed Industries, Apache-2.0) tells
// about a display, from Ceramic's `app.displays()`. See NOTICE.md.
package glaze;

/**
 * A display of the desktop (GPUI `PlatformDisplay`), see `App.displays()`.
 */
class PlatformDisplay {

    /** Index of the display in `App.displays()` (GPUI `PlatformDisplay::id`) */
    public final id:Int;

    /** The bounds of the display, in desktop coordinates (GPUI `PlatformDisplay::bounds`) */
    public final bounds:Bounds;

    /** Device pixels per logical pixel on this display */
    public final scaleFactor:Float;

    public function new(id:Int, bounds:Bounds, scaleFactor:Float) {
        this.id = id;
        this.bounds = bounds;
        this.scaleFactor = scaleFactor;
    }

    public function toString():String {
        return 'PlatformDisplay($id ${bounds.origin.x} ${bounds.origin.y} ${bounds.size.width} ${bounds.size.height} scale=$scaleFactor)';
    }

}

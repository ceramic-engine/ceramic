package ceramic;

/**
 * A display of the desktop, as listed by `app.displays()`.
 */
@:structInit
class DisplayInfo {

    /**
     * Left of the area of the display an app can use, in desktop coordinates
     * (the unit of `settings.windowX`).
     */
    public var x(default, null):Float;

    /**
     * Top of the area of the display an app can use, in desktop coordinates.
     */
    public var y(default, null):Float;

    /**
     * Width of the area of the display an app can use, in desktop coordinates.
     */
    public var width(default, null):Float;

    /**
     * Height of the area of the display an app can use, in desktop coordinates.
     */
    public var height(default, null):Float;

    /**
     * Content scale of the display, as the system reports it: the scale
     * the user chose for what is shown on that display where the system
     * counts in pixels (Windows, X11), 1 where it counts in points (macOS).
     * This is not the pixel density of a window on that display: see
     * `Window.density` and `screen.nativeDensity`.
     */
    public var scale(default, null):Float;

/// Print

    function toString():String {

        return 'DisplayInfo($x $y $width $height scale=$scale)';

    }

}

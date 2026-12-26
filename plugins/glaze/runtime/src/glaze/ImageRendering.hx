package glaze;

/**
 * How the pixels of an image are drawn when the image is enlarged.
 * Specific to the Haxe port.
 */
enum abstract ImageRendering(Int) {

    /** The pixels are blended with their neighbours (bilinear), as GPUI draws every image. */
    var Smooth = 0;

    /**
     * An enlarged image keeps its pixels: each one is a flat square, with
     * an edge about one device pixel wide blended between two of them, so
     * that every pixel has the same width at a scale that is not a whole
     * number (the sharp bilinear of `ceramic.PixelArt`, with a sharpness
     * that follows the scale). An image drawn at its size or smaller, on
     * either axis, is drawn as `Smooth`.
     */
    var Pixelated = 1;

}

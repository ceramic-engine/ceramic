package ceramic;

/**
 * Where the big pixels of an image start (see `PixelViewport.snapToPixelGrid()`).
 */
enum abstract PixelGridOrigin(Int) {

    /**
     * From the corner of the image: the big pixels move with it. For what follows
     * something that moves smoothly: a shadow, a glow.
     */
    var VISUAL = 0;

    /**
     * From the world: the big pixels are those of the tiles around. For what stays
     * in place and changes shape: grass that bends.
     */
    var WORLD = 1;

}

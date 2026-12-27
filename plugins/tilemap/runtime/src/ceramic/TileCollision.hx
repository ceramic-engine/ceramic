package ceramic;

/**
 * The part of a tile that collides: a rectangle on a grid of four by four
 * in the tile, so that a shape is the same whatever the size of the tile.
 *
 * A tileset gives a shape to its tiles (`Tileset.collisions`), and a layer
 * says that it collides with the shapes of its tiles
 * (`TilemapLayerData.collisionSource`). A layer can also hold the shapes
 * themselves, as the values of its cells.
 *
 * - `NONE`: the tile does not collide.
 * - `FULL`: the whole tile.
 * - `FREE`: the tile does not collide, and frees what is under it: the
 *   shapes of the layers below do not collide where this tile is drawn.
 * - The others are a part of the tile: halves, a row or a column in the
 *   middle, the nine squares of half a tile placed on a grid of three by
 *   three, thin bands (a quarter of the tile) and wide ones (three quarters).
 *
 * The number of a shape is its place in this list: it is what a file writes
 * as the value of a cell.
 */
enum abstract TileCollision(Int) from Int to Int {

    /** The tile does not collide. */
    var NONE = 0;

    /** The whole tile. */
    var FULL = 1;

    /** Nothing, and what is under the tile does not collide either. */
    var FREE = 2;

    var TOP_HALF = 3;

    var BOTTOM_HALF = 4;

    var LEFT_HALF = 5;

    var RIGHT_HALF = 6;

    /** The two rows in the middle. */
    var MIDDLE_ROW = 7;

    /** The two columns in the middle. */
    var MIDDLE_COLUMN = 8;

    /** A square of half a tile, in the top left corner. */
    var TOP_LEFT = 9;

    var TOP_CENTER = 10;

    var TOP_RIGHT = 11;

    var LEFT_CENTER = 12;

    /** A square of half a tile, in the middle. */
    var CENTER = 13;

    var RIGHT_CENTER = 14;

    var BOTTOM_LEFT = 15;

    var BOTTOM_CENTER = 16;

    var BOTTOM_RIGHT = 17;

    /** A quarter of the tile, along its top. */
    var TOP_THIN = 18;

    var BOTTOM_THIN = 19;

    var LEFT_THIN = 20;

    var RIGHT_THIN = 21;

    /** Three quarters of the tile, from its top. */
    var TOP_WIDE = 22;

    var BOTTOM_WIDE = 23;

    var LEFT_WIDE = 24;

    var RIGHT_WIDE = 25;

    /** How many shapes there are. */
    public static inline final COUNT:Int = 26;

    /** A tile is this many units wide and high for `rectX`, `rectY`, `rectWidth` and `rectHeight`. */
    public static inline final UNITS:Int = 4;

    /** The rectangle of each shape: x, y, width and height, in quarters of a tile. */
    static final RECTS:Array<Int> = [
        0, 0, 0, 0, // NONE
        0, 0, 4, 4, // FULL
        0, 0, 0, 0, // FREE
        0, 0, 4, 2, // TOP_HALF
        0, 2, 4, 2, // BOTTOM_HALF
        0, 0, 2, 4, // LEFT_HALF
        2, 0, 2, 4, // RIGHT_HALF
        0, 1, 4, 2, // MIDDLE_ROW
        1, 0, 2, 4, // MIDDLE_COLUMN
        0, 0, 2, 2, // TOP_LEFT
        1, 0, 2, 2, // TOP_CENTER
        2, 0, 2, 2, // TOP_RIGHT
        0, 1, 2, 2, // LEFT_CENTER
        1, 1, 2, 2, // CENTER
        2, 1, 2, 2, // RIGHT_CENTER
        0, 2, 2, 2, // BOTTOM_LEFT
        1, 2, 2, 2, // BOTTOM_CENTER
        2, 2, 2, 2, // BOTTOM_RIGHT
        0, 0, 4, 1, // TOP_THIN
        0, 3, 4, 1, // BOTTOM_THIN
        0, 0, 1, 4, // LEFT_THIN
        3, 0, 1, 4, // RIGHT_THIN
        0, 0, 4, 3, // TOP_WIDE
        0, 1, 4, 3, // BOTTOM_WIDE
        0, 0, 3, 4, // LEFT_WIDE
        1, 0, 3, 4  // RIGHT_WIDE
    ];

    /** The name of each shape as a file writes it. */
    static final NAMES:Array<String> = [
        'None', 'Full', 'Free', 'TopHalf', 'BottomHalf', 'LeftHalf', 'RightHalf', 'MiddleRow', 'MiddleColumn',
        'TopLeft', 'TopCenter', 'TopRight', 'LeftCenter', 'Center', 'RightCenter', 'BottomLeft', 'BottomCenter', 'BottomRight',
        'TopThin', 'BottomThin', 'LeftThin', 'RightThin', 'TopWide', 'BottomWide', 'LeftWide', 'RightWide'
    ];

    /** Whether this is one of the shapes: a number that is not is read as `FULL` by what collides. */
    public var valid(get, never):Bool;
    inline function get_valid():Bool return this >= 0 && this < COUNT;

    /** Whether something of the tile collides: not `NONE` and not `FREE`. */
    public var solid(get, never):Bool;
    inline function get_solid():Bool return this != NONE && this != FREE;

    /** Left of the rectangle that collides, in quarters of a tile (0 to 4). */
    public var rectX(get, never):Int;
    inline function get_rectX():Int return valid ? RECTS[this * 4] : 0;

    /** Top of the rectangle that collides, in quarters of a tile. */
    public var rectY(get, never):Int;
    inline function get_rectY():Int return valid ? RECTS[this * 4 + 1] : 0;

    /** Width of the rectangle that collides, in quarters of a tile: 0 for `NONE` and `FREE`. */
    public var rectWidth(get, never):Int;
    inline function get_rectWidth():Int return valid ? RECTS[this * 4 + 2] : 4;

    /** Height of the rectangle that collides, in quarters of a tile. */
    public var rectHeight(get, never):Int;
    inline function get_rectHeight():Int return valid ? RECTS[this * 4 + 3] : 4;

    /**
     * The shape of a tile that is drawn flipped, in the order a `TilemapTile` flips:
     * across its diagonal first (left becomes top), then left to right, then top to bottom.
     */
    public function flipped(horizontal:Bool, vertical:Bool, diagonal:Bool = false):TileCollision {

        if (!valid || !solid || this == FULL || (!horizontal && !vertical && !diagonal)) return this;
        var x = RECTS[this * 4];
        var y = RECTS[this * 4 + 1];
        var w = RECTS[this * 4 + 2];
        var h = RECTS[this * 4 + 3];
        if (diagonal) {
            var t = x;
            x = y;
            y = t;
            t = w;
            w = h;
            h = t;
        }
        if (horizontal) x = UNITS - x - w;
        if (vertical) y = UNITS - y - h;
        final found = fromRect(x, y, w, h);
        return found != NONE ? found : this;

    }

    /** The shape of a rectangle given in quarters of a tile, or `NONE` when no shape is this rectangle. */
    public static function fromRect(x:Int, y:Int, width:Int, height:Int):TileCollision {

        if (width <= 0 || height <= 0) return NONE;
        for (i in 0...COUNT) {
            if (RECTS[i * 4] == x && RECTS[i * 4 + 1] == y && RECTS[i * 4 + 2] == width && RECTS[i * 4 + 3] == height) return i;
        }
        return NONE;

    }

    /** The shape a file names (`"TopHalf"`), or `NONE` when the name is not the one of a shape. */
    public static function fromString(name:String):TileCollision {

        final index = NAMES.indexOf(name);
        return index != -1 ? index : NONE;

    }

    /** The name of this shape as a file writes it: `"TopHalf"` for `TOP_HALF`. */
    public function toString():String {

        return valid ? NAMES[this] : 'Full';

    }

}

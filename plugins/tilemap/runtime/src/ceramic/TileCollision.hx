package ceramic;

/**
 * The part of a tile that collides: one rectangle whose edges are on a grid
 * of 64 by 64 in the tile. These are fractions of the tile, never pixels:
 * what collides multiplies them by the real size of the tile, so that a
 * shape is the same whatever the size of the tile.
 *
 * A tileset gives a shape to its tiles (`Tileset.collisions`), and a layer
 * says that it collides with the shapes of its tiles
 * (`TilemapLayerData.collisionSource`). A layer can also hold the shapes
 * themselves, as the values of its cells (see `ofCellValue()`).
 *
 * - `NONE`: the tile does not collide.
 * - `FREE`: the tile does not collide, and frees what is under it: the
 *   shapes of the layers below do not collide where this tile is drawn.
 * - Anything else is a rectangle, made with `rect()`. The shapes that have a
 *   name (`FULL`, `TOP_HALF`, `CENTER`...) are rectangles like the others:
 *   `TOP_HALF` is `rect(0, 0, 64, 32)`. Two tiles that have the same
 *   rectangle have the same value, however it was chosen.
 *
 * A shape is one `Int`:
 *
 *     bits 0 to 5     left of the rectangle, 0 to 63
 *     bits 6 to 11    top of the rectangle, 0 to 63
 *     bits 12 to 17   width of the rectangle minus 1 (1 to 64 is stored 0 to 63)
 *     bits 18 to 23   height of the rectangle minus 1
 *     bit 24          there is a rectangle
 *     bit 25          the tile frees what is under it (`FREE`)
 *     bits 26 to 31   not used, always 0
 *
 * For instance `rect(8, 24, 48, 32)` is `8 | (24 << 6) | (47 << 12) | (31 << 18) | (1 << 24)`,
 * which is `0x17EF608`.
 *
 * A tile frees its whole cell: a value that has both a rectangle and the
 * bit of `FREE` is not supported (no rectangle frees a part of a cell), and
 * what collides reads it as `FREE`.
 *
 * The shapes that have a name are listed here as the values of an enum, so
 * that code can write them without the name of the class where a shape is
 * expected (`shape == FREE`). They are not the only values: a `switch` over a
 * shape needs a default case.
 */
enum abstract TileCollision(Int) from Int to Int {

    /** The tile does not collide. */
    var NONE = 0;

    /** The whole tile: `rect(0, 0, 64, 64)`. */
    var FULL = 0x1FFF000;

    /** Nothing, and what is under the tile does not collide either. */
    var FREE = 0x2000000;

    /** `rect(0, 0, 64, 32)` */
    var TOP_HALF = 0x17FF000;

    /** `rect(0, 32, 64, 32)` */
    var BOTTOM_HALF = 0x17FF800;

    /** `rect(0, 0, 32, 64)` */
    var LEFT_HALF = 0x1FDF000;

    /** `rect(32, 0, 32, 64)` */
    var RIGHT_HALF = 0x1FDF020;

    /** The half of the tile in the middle, over its whole width: `rect(0, 16, 64, 32)`. */
    var MIDDLE_ROW = 0x17FF400;

    /** The half of the tile in the middle, over its whole height: `rect(16, 0, 32, 64)`. */
    var MIDDLE_COLUMN = 0x1FDF010;

    /** A square of half a tile, in the top left corner: `rect(0, 0, 32, 32)`. */
    var TOP_LEFT = 0x17DF000;

    /** `rect(16, 0, 32, 32)` */
    var TOP_CENTER = 0x17DF010;

    /** `rect(32, 0, 32, 32)` */
    var TOP_RIGHT = 0x17DF020;

    /** `rect(0, 16, 32, 32)` */
    var LEFT_CENTER = 0x17DF400;

    /** A square of half a tile, in the middle: `rect(16, 16, 32, 32)`. */
    var CENTER = 0x17DF410;

    /** `rect(32, 16, 32, 32)` */
    var RIGHT_CENTER = 0x17DF420;

    /** `rect(0, 32, 32, 32)` */
    var BOTTOM_LEFT = 0x17DF800;

    /** `rect(16, 32, 32, 32)` */
    var BOTTOM_CENTER = 0x17DF810;

    /** `rect(32, 32, 32, 32)` */
    var BOTTOM_RIGHT = 0x17DF820;

    /** A quarter of the tile, along its top: `rect(0, 0, 64, 16)`. */
    var TOP_THIN = 0x13FF000;

    /** `rect(0, 48, 64, 16)` */
    var BOTTOM_THIN = 0x13FFC00;

    /** `rect(0, 0, 16, 64)` */
    var LEFT_THIN = 0x1FCF000;

    /** `rect(48, 0, 16, 64)` */
    var RIGHT_THIN = 0x1FCF030;

    /** Three quarters of the tile, from its top: `rect(0, 0, 64, 48)`. */
    var TOP_WIDE = 0x1BFF000;

    /** `rect(0, 16, 64, 48)` */
    var BOTTOM_WIDE = 0x1BFF400;

    /** `rect(0, 0, 48, 64)` */
    var LEFT_WIDE = 0x1FEF000;

    /** `rect(16, 0, 48, 64)` */
    var RIGHT_WIDE = 0x1FEF010;

    /** How many shapes have a name: `NONE`, `FULL`, `FREE` and 23 rectangles. */
    public static inline final COUNT:Int = 26;

    /** A tile is this many units wide and high for `rect()`, `rectX`, `rectY`, `rectWidth` and `rectHeight`. */
    public static inline final UNITS:Int = 64;

    static inline final FIELD:Int = 0x3F;

    static inline final TOP_SHIFT:Int = 6;

    static inline final WIDTH_SHIFT:Int = 12;

    static inline final HEIGHT_SHIFT:Int = 18;

    /** The bit that says there is a rectangle. */
    static inline final RECT_BIT:Int = 0x1000000;

    /** The bit of `FREE`. */
    static inline final FREE_BIT:Int = 0x2000000;

    /** Every bit a shape can have. */
    static inline final USED_BITS:Int = 0x3FFFFFF;

    /**
     * The shape a cell of a layer gives by its value, when the cells of the layer are the
     * shapes themselves (`TilemapCollisionSource.VALUES`): the value is the place of the
     * shape in this list, so 0 is `NONE`, 1 is `FULL`, 2 is `FREE`, 3 is `TOP_HALF`. A
     * rectangle that has no name cannot be given this way. See `ofCellValue()`.
     */
    static final CELL_VALUES:Array<TileCollision> = [
        NONE, FULL, FREE, TOP_HALF, BOTTOM_HALF, LEFT_HALF, RIGHT_HALF, MIDDLE_ROW, MIDDLE_COLUMN,
        TOP_LEFT, TOP_CENTER, TOP_RIGHT, LEFT_CENTER, CENTER, RIGHT_CENTER, BOTTOM_LEFT, BOTTOM_CENTER, BOTTOM_RIGHT,
        TOP_THIN, BOTTOM_THIN, LEFT_THIN, RIGHT_THIN, TOP_WIDE, BOTTOM_WIDE, LEFT_WIDE, RIGHT_WIDE
    ];

    /** The name of each shape that has one as a file writes it, in the order of `CELL_VALUES`. */
    static final NAMES:Array<String> = [
        'None', 'Full', 'Free', 'TopHalf', 'BottomHalf', 'LeftHalf', 'RightHalf', 'MiddleRow', 'MiddleColumn',
        'TopLeft', 'TopCenter', 'TopRight', 'LeftCenter', 'Center', 'RightCenter', 'BottomLeft', 'BottomCenter', 'BottomRight',
        'TopThin', 'BottomThin', 'LeftThin', 'RightThin', 'TopWide', 'BottomWide', 'LeftWide', 'RightWide'
    ];

    /**
     * Whether this is a shape: `NONE`, `FREE`, or a rectangle that is in the tile. A number
     * that is not is read as `FULL` by what collides, unless it has the bit of `FREE`.
     */
    public var valid(get, never):Bool;
    function get_valid():Bool {
        if ((this & ~USED_BITS) != 0) return false;
        if ((this & RECT_BIT) == 0) return this == 0 || this == FREE_BIT;
        if ((this & FREE_BIT) != 0) return false;
        return (this & FIELD) + ((this >> WIDTH_SHIFT) & FIELD) < UNITS && ((this >> TOP_SHIFT) & FIELD) + ((this >> HEIGHT_SHIFT) & FIELD) < UNITS;
    }

    /** Whether something of the tile collides: it has a rectangle, and is not `FREE`. */
    public var solid(get, never):Bool;
    inline function get_solid():Bool return (this & (RECT_BIT | FREE_BIT)) == RECT_BIT;

    /** Whether the tile frees what is under it. */
    public var free(get, never):Bool;
    inline function get_free():Bool return (this & FREE_BIT) != 0;

    /** Left of the rectangle that collides, in 64ths of a tile (0 to 63). */
    public var rectX(get, never):Int;
    inline function get_rectX():Int return this & FIELD;

    /** Top of the rectangle that collides, in 64ths of a tile (0 to 63). */
    public var rectY(get, never):Int;
    inline function get_rectY():Int return (this >> TOP_SHIFT) & FIELD;

    /** Width of the rectangle that collides, in 64ths of a tile (1 to 64): 0 for `NONE` and `FREE`. */
    public var rectWidth(get, never):Int;
    inline function get_rectWidth():Int return (this & RECT_BIT) != 0 ? ((this >> WIDTH_SHIFT) & FIELD) + 1 : 0;

    /** Height of the rectangle that collides, in 64ths of a tile (1 to 64): 0 for `NONE` and `FREE`. */
    public var rectHeight(get, never):Int;
    inline function get_rectHeight():Int return (this & RECT_BIT) != 0 ? ((this >> HEIGHT_SHIFT) & FIELD) + 1 : 0;

    /**
     * The shape of a rectangle given in 64ths of a tile: `rect(0, 0, 64, 32)` is `TOP_HALF`.
     * A rectangle that goes out of the tile is cut at its edges, and `NONE` is given when
     * nothing of it is left (see `isRect()` to know before).
     */
    public static function rect(left:Int, top:Int, width:Int, height:Int):TileCollision {

        if (left < 0) {
            width += left;
            left = 0;
        }
        if (top < 0) {
            height += top;
            top = 0;
        }
        if (left + width > UNITS) width = UNITS - left;
        if (top + height > UNITS) height = UNITS - top;
        if (width <= 0 || height <= 0) return NONE;
        return left | (top << TOP_SHIFT) | ((width - 1) << WIDTH_SHIFT) | ((height - 1) << HEIGHT_SHIFT) | RECT_BIT;

    }

    /** Whether a rectangle given in 64ths of a tile is in the tile and has a width and a height. */
    public static inline function isRect(left:Int, top:Int, width:Int, height:Int):Bool {

        return left >= 0 && top >= 0 && width >= 1 && height >= 1 && left + width <= UNITS && top + height <= UNITS;

    }

    /**
     * The shape of a tile that is drawn flipped, in the order a `TilemapTile` flips:
     * across its diagonal first (left becomes top), then left to right, then top to bottom.
     */
    public function flipped(horizontal:Bool, vertical:Bool, diagonal:Bool = false):TileCollision {

        if ((this & (RECT_BIT | FREE_BIT)) != RECT_BIT || (!horizontal && !vertical && !diagonal)) return this;
        var x = this & FIELD;
        var y = (this >> TOP_SHIFT) & FIELD;
        var w = ((this >> WIDTH_SHIFT) & FIELD) + 1;
        var h = ((this >> HEIGHT_SHIFT) & FIELD) + 1;
        if (x + w > UNITS || y + h > UNITS) return this;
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
        return (this & ~0xFFFFFF) | x | (y << TOP_SHIFT) | ((w - 1) << WIDTH_SHIFT) | ((h - 1) << HEIGHT_SHIFT);

    }

    /**
     * The shape a cell gives by its value, in a layer whose cells are the shapes themselves:
     * 0 is `NONE`, 1 is `FULL`, 2 is `FREE`, 3 is `TOP_HALF`, and so on in the order the
     * shapes that have a name are declared, up to 25 for `RIGHT_WIDE`. Any other value is a
     * full cell.
     */
    public static inline function ofCellValue(value:Int):TileCollision {

        return value >= 0 && value < COUNT ? CELL_VALUES[value] : FULL;

    }

    /** The value of a cell that gives this shape (see `ofCellValue()`), or -1 when the shape has no name. */
    public function cellValue():Int {

        return CELL_VALUES.indexOf(this);

    }

    /** Whether this shape has a name: `NONE`, `FULL`, `FREE` or one of the 23 named rectangles. */
    public var named(get, never):Bool;
    inline function get_named():Bool return cellValue() != -1;

    /**
     * The shape a file names: a name (`"TopHalf"`), or a rectangle in 64ths of a tile,
     * `"Rect(left,top,width,height)"`, which is in the tile and has a width and a height.
     * `NONE` when the text is neither.
     */
    public static function fromString(name:String):TileCollision {

        if (name == null) return NONE;
        final index = NAMES.indexOf(name);
        if (index != -1) return CELL_VALUES[index];
        if (name.length < 13 || name.substr(0, 5) != 'Rect(' || name.charAt(name.length - 1) != ')') return NONE;
        final parts = name.substring(5, name.length - 1).split(',');
        if (parts.length != 4) return NONE;
        final left = unitsOf(parts[0]);
        final top = unitsOf(parts[1]);
        final width = unitsOf(parts[2]);
        final height = unitsOf(parts[3]);
        return isRect(left, top, width, height) ? rect(left, top, width, height) : NONE;

    }

    /** A number of 64ths written in digits, spaces around it allowed, or -1. */
    static function unitsOf(text:String):Int {

        text = StringTools.trim(text);
        if (text.length == 0 || text.length > 2) return -1;
        var value = 0;
        for (i in 0...text.length) {
            final code = StringTools.fastCodeAt(text, i);
            if (code < '0'.code || code > '9'.code) return -1;
            value = value * 10 + (code - '0'.code);
        }
        return value;

    }

    /**
     * This shape as a file writes it: its name when it has one (`"TopHalf"` for `TOP_HALF`
     * and for `rect(0, 0, 64, 32)`, which are the same), `"Rect(left,top,width,height)"`
     * in 64ths of a tile otherwise.
     */
    public function toString():String {

        final index = CELL_VALUES.indexOf(this);
        if (index != -1) return NAMES[index];
        if ((this & FREE_BIT) != 0) return 'Free';
        if (!get_valid()) return 'Full';
        return 'Rect(' + (this & FIELD) + ',' + ((this >> TOP_SHIFT) & FIELD) + ',' + (((this >> WIDTH_SHIFT) & FIELD) + 1) + ',' + (((this >> HEIGHT_SHIFT) & FIELD) + 1) + ')';

    }

}

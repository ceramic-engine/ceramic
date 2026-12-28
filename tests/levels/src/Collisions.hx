package;

import ceramic.App;
import ceramic.Assets;
import ceramic.Levels;
import ceramic.TileCollision;
import ceramic.Tilemap;
import ceramic.TilemapData;
import ceramic.TilemapLayerData;
import ceramic.TilemapTile;
import ceramic.Tileset;

using ceramic.LevelsPlugin;

/**
 * Checks of the collision shapes of tiles (see `ceramic.TileCollision`): what each shape
 * is, a body against each of them from its four sides, rectangles that have no name on
 * tiles of several sizes, a tile of shape `FREE` in a layer
 * above, a layer and a tile drawn aside of their cell, tiles one over the other, tags that
 * are left out, the list of the layers that collide, and a layer without shapes that
 * collides by whole cells as before. Then what a `.levels` file says of them
 * (assets/shapes.levels).
 */
class Collisions {

    final check:(name:String, ok:Bool)->Void;

    /**
     * The shapes that have a name, as the page of the mockups lists them (`SHAPES` of
     * site/page.js): name, then left, top, width and height in 64ths of a tile.
     */
    static final SHAPES:Array<Array<Dynamic>> = [
        ['NONE', 0, 0, 0, 0], ['FULL', 0, 0, 64, 64], ['FREE', 0, 0, 0, 0],
        ['TOP_HALF', 0, 0, 64, 32], ['BOTTOM_HALF', 0, 32, 64, 32], ['LEFT_HALF', 0, 0, 32, 64], ['RIGHT_HALF', 32, 0, 32, 64],
        ['MIDDLE_ROW', 0, 16, 64, 32], ['MIDDLE_COLUMN', 16, 0, 32, 64],
        ['TOP_LEFT', 0, 0, 32, 32], ['TOP_CENTER', 16, 0, 32, 32], ['TOP_RIGHT', 32, 0, 32, 32],
        ['LEFT_CENTER', 0, 16, 32, 32], ['CENTER', 16, 16, 32, 32], ['RIGHT_CENTER', 32, 16, 32, 32],
        ['BOTTOM_LEFT', 0, 32, 32, 32], ['BOTTOM_CENTER', 16, 32, 32, 32], ['BOTTOM_RIGHT', 32, 32, 32, 32],
        ['TOP_THIN', 0, 0, 64, 16], ['BOTTOM_THIN', 0, 48, 64, 16], ['LEFT_THIN', 0, 0, 16, 64], ['RIGHT_THIN', 48, 0, 16, 64],
        ['TOP_WIDE', 0, 0, 64, 48], ['BOTTOM_WIDE', 0, 16, 64, 48], ['LEFT_WIDE', 0, 0, 48, 64], ['RIGHT_WIDE', 16, 0, 48, 64]
    ];

    /** The constants of the shapes that have a name, in the order of `SHAPES`. */
    static final NAMED:Array<TileCollision> = [
        TileCollision.NONE, TileCollision.FULL, TileCollision.FREE,
        TileCollision.TOP_HALF, TileCollision.BOTTOM_HALF, TileCollision.LEFT_HALF, TileCollision.RIGHT_HALF,
        TileCollision.MIDDLE_ROW, TileCollision.MIDDLE_COLUMN,
        TileCollision.TOP_LEFT, TileCollision.TOP_CENTER, TileCollision.TOP_RIGHT,
        TileCollision.LEFT_CENTER, TileCollision.CENTER, TileCollision.RIGHT_CENTER,
        TileCollision.BOTTOM_LEFT, TileCollision.BOTTOM_CENTER, TileCollision.BOTTOM_RIGHT,
        TileCollision.TOP_THIN, TileCollision.BOTTOM_THIN, TileCollision.LEFT_THIN, TileCollision.RIGHT_THIN,
        TileCollision.TOP_WIDE, TileCollision.BOTTOM_WIDE, TileCollision.LEFT_WIDE, TileCollision.RIGHT_WIDE
    ];

    /** Rectangles that have no name: left, top, width and height in 64ths of a tile. */
    static final RECTS:Array<Array<Int>> = [
        [8, 24, 48, 32], [5, 7, 13, 50], [1, 1, 62, 62], [20, 0, 11, 64], [0, 40, 64, 9], [36, 34, 28, 30]
    ];

    /** The shape of each tile of `tileset(true)`: the named ones, then those of `RECTS`. */
    static final TILES_SHAPES:Array<TileCollision> = NAMED.concat([for (r in RECTS) TileCollision.rect(r[0], r[1], r[2], r[3])]);

    static inline final TILE = 16;

    static inline final COLUMNS = 6;

    static inline final ROWS = 6;

    var physics:ceramic.ArcadeWorld;

    var body:arcade.Body;

    public function new(check:(name:String, ok:Bool)->Void) {

        this.check = check;

    }

    public function run(assets:Assets):Void {

        physics = App.app.arcade.world;
        body = new arcade.Body(0, 0, 2, 2);
        shapes();
        eachShape();
        freeRects();
        cellValues();
        freeAbove();
        drawnAside();
        oneOverTheOther();
        tags();
        along();
        inside();
        listed();
        wholeCells();
        ofAFile(assets);
        raised(assets);
        body.destroy();

    }

/// What is made here

    /** A tileset of one tile for each shape of `TILES_SHAPES`, the tile `n` having the shape `n` of it when `withShapes`. */
    function tileset(withShapes:Bool, size:Int = TILE):Tileset {

        final tileset = new Tileset();
        tileset.firstGid = 1;
        tileset.name = 'shapes';
        tileset.tileSize(size, size);
        tileset.tileCount = TILES_SHAPES.length;
        tileset.columns = TILES_SHAPES.length;
        if (withShapes) tileset.collisions = TILES_SHAPES.copy();
        return tileset;

    }

    function layer(name:String, source:ceramic.TilemapCollisionSource, size:Int = TILE):TilemapLayerData {

        final layer = new TilemapLayerData();
        layer.name = name;
        layer.grid(COLUMNS, ROWS);
        layer.tileSize(size, size);
        layer.collisionSource = source;
        layer.tiles = [for (_ in 0...COLUMNS * ROWS) (0 : TilemapTile)];
        return layer;

    }

    /** Puts a tile in a cell: the tiles of a layer are given again, a list changed in place is not seen. */
    function put(layer:TilemapLayerData, column:Int, row:Int, tile:TilemapTile):Void {

        final tiles = [for (held in layer.tiles) held];
        tiles[row * COLUMNS + column] = tile;
        layer.tiles = tiles;

    }

    /** The gid of the tile that has a shape in `tileset(true)`. */
    function gid(shape:TileCollision):Int return 1 + TILES_SHAPES.indexOf(shape);

    function tilemap(tileset:Tileset, layers:Array<TilemapLayerData>, size:Int = TILE):Tilemap {

        final data = new TilemapData();
        data.name = 'made';
        data.size(COLUMNS * size, ROWS * size);
        data.tilesets = [tileset];
        data.layers = layers;
        final tilemap = new Tilemap();
        tilemap.tilemapData = data;
        return tilemap;

    }

    function release(tilemap:Tilemap):Void {

        final data = tilemap.tilemapData;
        tilemap.destroy();
        data.destroy();

    }

/// Bodies

    /**
     * Moves the body by `dx`, `dy` at each frame, for some frames, and collides it with
     * tilemaps after each move: with one layer when `single` is given.
     */
    function move(tilemaps:Array<Tilemap>, dx:Float, dy:Float, frames:Int, ignoreTags:Int = 0, ?single:ceramic.TilemapLayer):Void {

        for (_ in 0...frames) {
            body.prevX = body.x;
            body.prevY = body.y;
            body.blockedNone = true;
            body.blockedUp = false;
            body.blockedDown = false;
            body.blockedLeft = false;
            body.blockedRight = false;
            body.x += dx;
            body.y += dy;
            if (single != null) physics.collideBodyVsTilemapLayer(body, single);
            else physics.collideBodyVsTilemaps(body, tilemaps, null, null, null, ignoreTags);
        }

    }

    function place(x:Float, y:Float, width:Float = 2, height:Float = 2):Void {

        body.reset(x, y, width, height);
        body.blockedNone = true;
        body.blockedUp = false;
        body.blockedDown = false;
        body.blockedLeft = false;
        body.blockedRight = false;

    }

/// Checks

    function shapes():Void {

        check('shapes: 26 of them have a name', TileCollision.COUNT == 26 && SHAPES.length == 26 && NAMED.length == 26 && ceramic.LevelsFormat.COLLISIONS.length == 26);
        check('shapes: a tile is 64 units', TileCollision.UNITS == 64 && ceramic.LevelsFormat.COLLISION_UNITS == 64);
        var wrong = '';
        for (i in 0...SHAPES.length) {
            final shape = NAMED[i];
            final expected = SHAPES[i];
            // TOP_HALF is written TopHalf in a file
            final words:Array<String> = (expected[0] : String).split('_');
            final name = [for (word in words) word.charAt(0) + word.substr(1).toLowerCase()].join('');
            final hasRect = (expected[3] : Int) > 0;
            final ofFormat = ceramic.LevelsFormat.collisionRect(name);
            if (shape.toString() != name || ceramic.LevelsFormat.COLLISIONS[i] != name || TileCollision.fromString(name) != shape
                || shape.rectX != expected[1] || shape.rectY != expected[2] || shape.rectWidth != expected[3] || shape.rectHeight != expected[4]
                || !shape.valid || !shape.named || shape.solid != hasRect
                // The constant is the rectangle itself: one encoding
                || (hasRect && shape != TileCollision.rect(expected[1], expected[2], expected[3], expected[4]))
                || (hasRect && TileCollision.fromString('Rect(${expected[1]},${expected[2]},${expected[3]},${expected[4]})') != shape)
                // The format says the same of it
                || (hasRect ? (ofFormat == null || ofFormat.join(',') != '${expected[1]},${expected[2]},${expected[3]},${expected[4]}') : ofFormat != null)
                || (hasRect && ceramic.LevelsFormat.collisionOfRect(expected[1], expected[2], expected[3], expected[4]) != name)) {
                wrong += expected[0] + ' ';
            }
        }
        check('shapes: the names and the rectangles of the mockups, in their order ($wrong)', wrong == '');
        var twice = false;
        for (i in 0...NAMED.length) if (NAMED.indexOf(NAMED[i]) != i) twice = true;
        check('shapes: each one has its own value', !twice);

        // The bits of a shape
        check('shapes: the bits', (TileCollision.NONE : Int) == 0 && (TileCollision.FULL : Int) == 0x1FFF000 && (TileCollision.FREE : Int) == 0x2000000
            && (TileCollision.TOP_HALF : Int) == 0x17FF000 && (TileCollision.rect(8, 24, 48, 32) : Int) == 0x17EF608
            && (TileCollision.rect(63, 63, 1, 1) : Int) == (63 | (63 << 6) | (1 << 24)));
        check('shapes: what collides', !TileCollision.NONE.solid && !TileCollision.FREE.solid && TileCollision.FULL.solid && TileCollision.CENTER.solid
            && TileCollision.rect(8, 24, 48, 32).solid && TileCollision.FREE.free && !TileCollision.FULL.free && !TileCollision.NONE.free);
        check('shapes: a name that is not one', TileCollision.fromString('Nope') == TileCollision.NONE && TileCollision.fromString(null) == TileCollision.NONE);

        // A rectangle that has no name
        var wrongRects = '';
        for (r in RECTS) {
            final shape = TileCollision.rect(r[0], r[1], r[2], r[3]);
            final text = 'Rect(${r[0]},${r[1]},${r[2]},${r[3]})';
            if (shape.rectX != r[0] || shape.rectY != r[1] || shape.rectWidth != r[2] || shape.rectHeight != r[3] || !shape.solid || !shape.valid
                || shape.named || shape.cellValue() != -1 || shape.toString() != text || TileCollision.fromString(text) != shape
                || ceramic.LevelsFormat.collisionOfRect(r[0], r[1], r[2], r[3]) != text || ceramic.LevelsFormat.collisionRect(text).join(',') != r.join(',')
                || ceramic.LevelsFormat.normalizedCollision(text) != text || !ceramic.LevelsFormat.isCollision(text)) wrongRects += text + ' ';
        }
        check('rects: made, read and written ($wrongRects)', wrongRects == '');
        check('rects: the one of a named shape is this shape', TileCollision.rect(0, 0, 64, 32) == TileCollision.TOP_HALF
            && TileCollision.rect(0, 0, 64, 64) == TileCollision.FULL && TileCollision.rect(16, 16, 32, 32).toString() == 'Center'
            && TileCollision.fromString('Rect(48,0,16,64)') == TileCollision.RIGHT_THIN && TileCollision.fromString('Rect(48,0,16,64)').toString() == 'RightThin');
        check('rects: spaces are read', TileCollision.fromString('Rect(8, 24, 48, 32)') == TileCollision.rect(8, 24, 48, 32)
            && TileCollision.fromString('Rect( 8 ,24,48 , 32 )') == TileCollision.rect(8, 24, 48, 32));
        var read = '';
        for (text in ['Rect(0,0,65,64)', 'Rect(1,0,64,64)', 'Rect(0,60,10,5)', 'Rect(64,0,1,1)', 'Rect(0,0,0,10)', 'Rect(0,0,10,0)', 'Rect(-1,0,10,10)',
            'Rect(0,0,10)', 'Rect(0,0,10,10,10)', 'Rect(0,0,1.5,10)', 'Rect(a,0,10,10)', 'Rect(0,0,10,10', 'rect(0,0,10,10)', 'Rect(0,0,10,10) ', 'Rect(,,,)', 'Rect()',
            'Rect(0,0,100,10)', 'Rect(0x1,0,10,10)']) {
            if (TileCollision.fromString(text) != TileCollision.NONE || ceramic.LevelsFormat.collisionRect(text) != null
                || ceramic.LevelsFormat.isCollision(text) || ceramic.LevelsFormat.normalizedCollision(text) != null) read += text + ' ';
        }
        check('rects: one that is not in the tile, or badly written, is refused ($read)', read == '');
        check('rects: the last ones that are in the tile', TileCollision.fromString('Rect(63,63,1,1)').solid && TileCollision.fromString('Rect(0,0,1,1)').rectWidth == 1
            && TileCollision.fromString('Rect(1,1,63,63)').rectHeight == 63);
        // `rect()` cuts what goes out of the tile, `isRect()` tells before
        check('rects: cut at the edges of the tile', TileCollision.rect(60, 0, 10, 10) == TileCollision.rect(60, 0, 4, 10)
            && TileCollision.rect(-4, -6, 10, 10) == TileCollision.rect(0, 0, 6, 4) && TileCollision.rect(0, 0, 100, 100) == TileCollision.FULL
            && TileCollision.rect(64, 0, 5, 5) == TileCollision.NONE && TileCollision.rect(0, 0, 0, 5) == TileCollision.NONE
            && TileCollision.rect(10, 10, -3, 5) == TileCollision.NONE && TileCollision.rect(-10, 0, 10, 10) == TileCollision.NONE);
        check('rects: whether one is in the tile', TileCollision.isRect(0, 0, 64, 64) && TileCollision.isRect(63, 63, 1, 1) && !TileCollision.isRect(60, 0, 10, 10)
            && !TileCollision.isRect(0, 0, 0, 5) && !TileCollision.isRect(-1, 0, 5, 5) && !TileCollision.isRect(0, 64, 1, 1));
        // What is not a shape
        final freeRect:TileCollision = (TileCollision.rect(8, 8, 8, 8) : Int) | (TileCollision.FREE : Int);
        final outOfTile:TileCollision = 60 | (20 << 12) | (1 << 24);
        final highBit:TileCollision = (TileCollision.FULL : Int) | (1 << 26);
        final noRectBit:TileCollision = 5;
        check('rects: a number that is not a shape', !freeRect.valid && freeRect.free && !freeRect.solid && freeRect.toString() == 'Free'
            && !outOfTile.valid && outOfTile.toString() == 'Full' && !highBit.valid && !noRectBit.valid && !noRectBit.solid && noRectBit.rectWidth == 0);

        // A tile drawn flipped has its shape flipped
        check('shapes: flipped left to right', TileCollision.LEFT_THIN.flipped(true, false) == TileCollision.RIGHT_THIN
            && TileCollision.TOP_LEFT.flipped(true, false) == TileCollision.TOP_RIGHT && TileCollision.TOP_HALF.flipped(true, false) == TileCollision.TOP_HALF
            && TileCollision.LEFT_WIDE.flipped(true, false) == TileCollision.RIGHT_WIDE);
        check('shapes: flipped top to bottom', TileCollision.TOP_WIDE.flipped(false, true) == TileCollision.BOTTOM_WIDE
            && TileCollision.TOP_CENTER.flipped(false, true) == TileCollision.BOTTOM_CENTER && TileCollision.MIDDLE_ROW.flipped(false, true) == TileCollision.MIDDLE_ROW);
        check('shapes: flipped across the diagonal', TileCollision.TOP_HALF.flipped(false, false, true) == TileCollision.LEFT_HALF
            && TileCollision.RIGHT_THIN.flipped(false, false, true) == TileCollision.BOTTOM_THIN && TileCollision.TOP_RIGHT.flipped(false, false, true) == TileCollision.BOTTOM_LEFT);
        var closed = true;
        for (shape in TILES_SHAPES) for (flips in 0...8) {
            final flipped = shape.flipped(flips & 1 != 0, flips & 2 != 0, flips & 4 != 0);
            if (flipped.solid != shape.solid || flipped.rectWidth * flipped.rectHeight != shape.rectWidth * shape.rectHeight || !flipped.valid) closed = false;
            if (!shape.solid && flipped != shape) closed = false;
            // A named shape flipped is a named shape
            if (shape.named != flipped.named) closed = false;
        }
        check('shapes: every flip of a shape is a shape of the same size', closed);

        // A rectangle that has no name is flipped by its numbers
        final any = TileCollision.rect(4, 10, 20, 30);
        check('rects: flipped left to right', any.flipped(true, false) == TileCollision.rect(40, 10, 20, 30));
        check('rects: flipped top to bottom', any.flipped(false, true) == TileCollision.rect(4, 24, 20, 30));
        check('rects: flipped across the diagonal', any.flipped(false, false, true) == TileCollision.rect(10, 4, 30, 20));
        check('rects: flipped the three ways, the diagonal first', any.flipped(true, true, true) == TileCollision.rect(24, 40, 30, 20)
            && any.flipped(true, true) == TileCollision.rect(40, 24, 20, 30) && any.flipped(false, false) == any
            && any.flipped(true, false).flipped(true, false) == any);
        check('rects: a rectangle flipped onto a named shape is this shape', TileCollision.rect(0, 0, 64, 32).flipped(false, true) == TileCollision.BOTTOM_HALF);

    }

    /**
     * A tile in the cell 2, 2 with each shape in turn. A body walks to its rectangle from
     * each side and stops against it, and walks through the part of the tile that the
     * shape leaves free.
     */
    function eachShape():Void {

        final set = tileset(true);
        final data = layer('Shapes', TILES);
        final map = tilemap(set, [data]);
        final maps = [map];
        final cellX = 2 * TILE;
        final cellY = 2 * TILE;
        final unit = TILE / 64;

        var stopped = '';
        var through = '';
        var points = '';
        for (i in 0...TILES_SHAPES.length) {
            final shape = TILES_SHAPES[i];
            put(data, 2, 2, gid(shape));
            // One layer asked alone for a shape out of two: the same answer
            final single = i % 2 == 1 ? map.layer('Shapes') : null;
            final left = cellX + shape.rectX * unit;
            final top = cellY + shape.rectY * unit;
            final width = shape.rectWidth * unit;
            final height = shape.rectHeight * unit;
            final name = shape.toString();

            if (!shape.solid) {
                // Nothing stops a body, wherever it crosses the tile
                place(cellX - 20, cellY + 7);
                move(maps, 1.5, 0, 40, 0, single);
                if (body.x != cellX - 20 + 60 || !body.blockedNone) through += '$name:right ';
                place(cellX + 7, cellY + 30);
                move(maps, 0, -1.5, 40, 0, single);
                if (body.y != cellY + 30 - 60 || !body.blockedNone) through += '$name:up ';
                if (map.solidAt(cellX + 8, cellY + 8) || map.solidIn(cellX, cellY, TILE, TILE)) points += '$name ';
                continue;
            }

            // Toward each side of the rectangle, at the middle of that side: two speeds, the
            // faster one makes the body cross more than its own size in a frame
            for (speed in [0.75, 1.5]) {
                place(left - 20, top + height / 2 - 1);
                move(maps, speed, 0, 60, 0, single);
                if (body.x != left - 2 || !body.blockedRight) stopped += '$name:right@$speed(${body.x}) ';
                place(left + width + 20, top + height / 2 - 1);
                move(maps, -speed, 0, 60, 0, single);
                if (body.x != left + width || !body.blockedLeft) stopped += '$name:left@$speed(${body.x}) ';
                place(left + width / 2 - 1, top - 20);
                move(maps, 0, speed, 60, 0, single);
                if (body.y != top - 2 || !body.blockedDown) stopped += '$name:down@$speed(${body.y}) ';
                place(left + width / 2 - 1, top + height + 20);
                move(maps, 0, -speed, 60, 0, single);
                if (body.y != top + height || !body.blockedUp) stopped += '$name:up@$speed(${body.y}) ';
            }

            // Through the tile where the shape is not: above or below it, then left or right of it
            final above = top - cellY;
            final below = cellY + TILE - top - height;
            if (above >= 2.5 || below >= 2.5) {
                final freeY = above >= below ? cellY + 0.25 : top + height + 0.25;
                place(cellX - 20, freeY);
                move(maps, 1.5, 0, 40, 0, single);
                if (body.x != cellX - 20 + 60 || !body.blockedNone) through += '$name:right(${body.x}) ';
                place(cellX + TILE + 20, freeY);
                move(maps, -1.5, 0, 40, 0, single);
                if (body.x != cellX + TILE + 20 - 60 || !body.blockedNone) through += '$name:left(${body.x}) ';
            }
            final before = left - cellX;
            final after = cellX + TILE - left - width;
            if (before >= 2.5 || after >= 2.5) {
                final freeX = before >= after ? cellX + 0.25 : left + width + 0.25;
                place(freeX, cellY - 20);
                move(maps, 0, 1.5, 40, 0, single);
                if (body.y != cellY - 20 + 60 || !body.blockedNone) through += '$name:down(${body.y}) ';
                place(freeX, cellY + TILE + 20);
                move(maps, 0, -1.5, 40, 0, single);
                if (body.y != cellY + TILE + 20 - 60 || !body.blockedNone) through += '$name:up(${body.y}) ';
            }

            // What is asked of a point and of a rectangle: every pixel of the tile
            for (py in 0...TILE) for (px in 0...TILE) {
                final x = cellX + px;
                final y = cellY + py;
                final inShape = x + 0.5 >= left && x + 0.5 < left + width && y + 0.5 >= top && y + 0.5 < top + height;
                if (map.solidAt(x + 0.5, y + 0.5) != inShape) points += '$name:$px,$py ';
                final touched = x + 1 > left + 0.01 && x < left + width - 0.01 && y + 1 > top + 0.01 && y < top + height - 0.01;
                if (map.solidIn(x, y, 1, 1) != touched) points += '$name:$px,$py(in) ';
            }
            // The left and the top of a rectangle are in it, its right and its bottom are not
            if (!map.solidAt(left, top) || map.solidAt(left + width, top) || map.solidAt(left, top + height)) points += '$name:edges ';
            // A rectangle that only touches it does not count
            if (map.solidIn(left - 4, top, 4, height) || map.solidIn(left + width, top, 4, height) || map.solidIn(left, top - 4, width, 4)
                || map.solidIn(left, top + height, width, 4) || !map.solidIn(left - 4, top, 4.125, height)) points += '$name:touching ';
            // An overlap is told without moving the body
            place(left + width / 2 - 1, top + height / 2 - 1);
            final over = physics.overlap(body, map);
            if (!over || body.x != left + width / 2 - 1) points += '$name:overlap ';
        }
        check('each shape: a body stops against each side of its rectangle ($stopped)', stopped == '');
        check('each shape: a body goes through the part of the tile it leaves free ($through)', through == '');
        check('each shape: what is asked of a point, of a rectangle, of an overlap ($points)', points == '');
        check('each shape: the layer is in the list of those that collide (${map.collidableLayers})', map.collidableLayers != null
            && map.collidableLayers.original.join(',') == 'Shapes' && map.computedCollidableLayers.length == 1);

        // A body much faster than a thin shape is wide still stops against it
        put(data, 2, 2, gid(TileCollision.RIGHT_THIN));
        place(cellX - 30, cellY + 7);
        move(maps, 43, 0, 2);
        check('each shape: a fast body does not go through a thin one (${body.x})', body.x == cellX + 12 - 2 && body.blockedRight);
        physics.sweepTilemaps = false;
        place(cellX - 30, cellY + 7);
        move(maps, 43, 0, 2);
        check('each shape: nor when the world does not move it by steps (${body.x})', body.x == cellX + 12 - 2);
        physics.sweepTilemaps = true;

        // A tile drawn flipped collides as it is drawn
        var flipped:TilemapTile = gid(TileCollision.TOP_THIN);
        flipped.verticalFlip = true;
        put(data, 2, 2, flipped);
        check('each shape: a flipped tile collides where it is drawn', !map.solidAt(cellX + 8, cellY + 2) && map.solidAt(cellX + 8, cellY + 14));
        flipped = gid(TileCollision.LEFT_HALF);
        flipped.horizontalFlip = true;
        put(data, 2, 2, flipped);
        place(cellX - 20, cellY + 7);
        move(maps, 1.5, 0, 40);
        check('each shape: and stops a body there (${body.x})', body.x == cellX + 8 - 2);

        // A shape given to a tile afterwards is seen
        put(data, 2, 2, gid(TileCollision.NONE));
        check('each shape: a tile without a shape does not collide', !map.solidIn(cellX, cellY, TILE, TILE));
        set.setCollisionOfTile(0, TileCollision.CENTER);
        check('each shape: a shape given to a tile later', map.solidAt(cellX + 8, cellY + 8) && !map.solidAt(cellX + 2, cellY + 2)
            && set.collisionOfTile(0) == TileCollision.CENTER && set.collisionOfTile(99) == TileCollision.NONE);

        release(map);
        set.destroy();

    }

    /**
     * Rectangles that have no name, on tiles of 16, 24 and 10 pixels: a shape is a part of
     * its tile, whatever the size of the tile. A body stops against each side of the
     * rectangle, a point is in it or not, and a flipped tile collides where it is drawn.
     */
    function freeRects():Void {

        for (size in [16, 24, 10]) {
            final set = tileset(true, size);
            final data = layer('Shapes', TILES, size);
            final map = tilemap(set, [data], size);
            final maps = [map];
            final cellX = 2 * size;
            final cellY = 2 * size;
            var stopped = '';
            var points = '';
            for (r in RECTS) {
                final shape = TileCollision.rect(r[0], r[1], r[2], r[3]);
                final name = shape.toString();
                // Where the rectangle is in pixels: its 64ths of the size of the tile
                final left = cellX + r[0] * size / 64;
                final top = cellY + r[1] * size / 64;
                final width = r[2] * size / 64;
                final height = r[3] * size / 64;
                // A body smaller than the thinnest rectangle, to reach the middle of each side
                final small = 1.0;
                put(data, 2, 2, gid(shape));
                for (speed in [0.75, 1.5]) {
                    place(left - 15, top + height / 2 - small / 2, small, small);
                    move(maps, speed, 0, 60);
                    if (body.x != left - small || !body.blockedRight) stopped += '$name:right@$speed(${body.x}) ';
                    place(left + width + 15, top + height / 2 - small / 2, small, small);
                    move(maps, -speed, 0, 60);
                    if (body.x != left + width || !body.blockedLeft) stopped += '$name:left@$speed(${body.x}) ';
                    place(left + width / 2 - small / 2, top - 15, small, small);
                    move(maps, 0, speed, 60);
                    if (body.y != top - small || !body.blockedDown) stopped += '$name:down@$speed(${body.y}) ';
                    place(left + width / 2 - small / 2, top + height + 15, small, small);
                    move(maps, 0, -speed, 60);
                    if (body.y != top + height || !body.blockedUp) stopped += '$name:up@$speed(${body.y}) ';
                }
                // Every 64th of the tile, at its middle
                final unit = size / 64;
                for (uy in 0...64) for (ux in 0...64) {
                    final inShape = ux >= r[0] && ux < r[0] + r[2] && uy >= r[1] && uy < r[1] + r[3];
                    if (map.solidAt(cellX + (ux + 0.5) * unit, cellY + (uy + 0.5) * unit) != inShape) points += '$name:$ux,$uy ';
                }
                if (!map.solidAt(left, top) || map.solidAt(left + width, top) || map.solidAt(left, top + height)) points += '$name:edges ';
                if (map.solidIn(left - 4, top, 4, height) || map.solidIn(left + width, top, 4, height) || map.solidIn(left, top - 4, width, 4)
                    || map.solidIn(left, top + height, width, 4) || !map.solidIn(left - 4, top, 4.125, height)) points += '$name:touching ';

                // The same tile flipped left to right, then top to bottom: the rectangle is on the other side
                var tile:TilemapTile = gid(shape);
                tile.horizontalFlip = true;
                put(data, 2, 2, tile);
                final flippedLeft = cellX + (64 - r[0] - r[2]) * size / 64;
                if (!map.solidAt(flippedLeft, top) || map.solidAt(flippedLeft + width, top)) points += '$name:flipX ';
                place(flippedLeft - 15, top + height / 2 - small / 2, small, small);
                move(maps, 0.75, 0, 60);
                if (body.x != flippedLeft - small) stopped += '$name:flipX(${body.x}) ';
                tile = gid(shape);
                tile.verticalFlip = true;
                put(data, 2, 2, tile);
                final flippedTop = cellY + (64 - r[1] - r[3]) * size / 64;
                if (!map.solidAt(left, flippedTop) || map.solidAt(left, flippedTop + height)) points += '$name:flipY ';
                place(left + width / 2 - small / 2, flippedTop + height + 15, small, small);
                move(maps, 0, -0.75, 60);
                if (body.y != flippedTop + height) stopped += '$name:flipY(${body.y}) ';
                // Across the diagonal: left becomes top, width becomes height
                tile = gid(shape);
                tile.diagonalFlip = true;
                put(data, 2, 2, tile);
                final turnedLeft = cellX + r[1] * size / 64;
                final turnedTop = cellY + r[0] * size / 64;
                if (!map.solidAt(turnedLeft, turnedTop) || map.solidAt(turnedLeft + height, turnedTop) || map.solidAt(turnedLeft, turnedTop + width)) points += '$name:flipD ';
            }
            check('rects: on a tile of $size pixels, a body stops against each side ($stopped)', stopped == '');
            check('rects: on a tile of $size pixels, what is asked of a point and of a rectangle ($points)', points == '');

            // A tile that frees, over a rectangle of the layer below: the whole cell is free
            final high = layer('High', TILES, size);
            put(data, 2, 2, gid(TileCollision.rect(8, 24, 48, 32)));
            put(data, 3, 2, gid(TileCollision.rect(8, 24, 48, 32)));
            map.tilemapData.layers = [data, high];
            map.contentDirty = true;
            map.collidableLayers = ['Shapes', 'High'];
            put(high, 2, 2, gid(TileCollision.FREE));
            check('rects: on a tile of $size pixels, a tile that frees opens the whole cell', !map.solidIn(cellX, cellY, size, size) && map.solidIn(cellX + size, cellY, size, size));

            release(map);
            set.destroy();
        }

        // A number that is not a shape, given to a tile: a full tile, or a free one when it has the bit of `FREE`
        final set = tileset(true);
        final data = layer('Shapes', TILES);
        final high = layer('High', TILES);
        final map = tilemap(set, [data, high]);
        final list = TILES_SHAPES.copy();
        list[0] = 60 | (20 << 12) | (1 << 24);
        list[3] = (TileCollision.rect(8, 8, 8, 8) : Int) | (TileCollision.FREE : Int);
        set.collisions = list;
        put(data, 2, 2, 1);
        put(data, 4, 2, gid(TileCollision.FULL));
        put(high, 4, 2, 4);
        check('rects: a number that is not a shape is a full tile', map.solidAt(33, 33) && map.solidAt(47, 47) && map.solidAt(40, 40));
        check('rects: a rectangle with the bit of free frees the whole cell', !map.solidIn(64, 32, 16, 16));
        release(map);
        set.destroy();

    }

    /**
     * A layer whose cells are the shapes themselves: the value of a cell is the place of a
     * shape among those that have a name, as before a shape was a rectangle, and any other
     * value is a full cell.
     */
    function cellValues():Void {

        var wrong = '';
        for (i in 0...NAMED.length) {
            if (TileCollision.ofCellValue(i) != NAMED[i] || NAMED[i].cellValue() != i) wrong += '$i ';
        }
        check('values: each value from 0 to 25 is the named shape of this place ($wrong)', wrong == '');
        check('values: the first ones', TileCollision.ofCellValue(0) == TileCollision.NONE && TileCollision.ofCellValue(1) == TileCollision.FULL
            && TileCollision.ofCellValue(2) == TileCollision.FREE && TileCollision.ofCellValue(3) == TileCollision.TOP_HALF
            && TileCollision.ofCellValue(4) == TileCollision.BOTTOM_HALF && TileCollision.ofCellValue(25) == TileCollision.RIGHT_WIDE);
        check('values: any other value is a full cell', TileCollision.ofCellValue(26) == TileCollision.FULL && TileCollision.ofCellValue(99) == TileCollision.FULL
            && TileCollision.ofCellValue(-1) == TileCollision.FULL && TileCollision.ofCellValue(0x17FF000) == TileCollision.FULL);

        // In a layer: the 26 values, then values that are not in the table
        final set = tileset(false);
        final values = layer('Values', VALUES);
        final cells:Array<TilemapTile> = [for (_ in 0...COLUMNS * ROWS) (0 : TilemapTile)];
        for (i in 0...26) cells[i] = i;
        cells[26] = 26;
        cells[27] = 99;
        cells[28] = 0x17FF000;
        values.tiles = cells;
        final map = tilemap(set, [values]);
        final computed = values.collisionShapes(map.tilemapData).shapes;
        var read = '';
        for (i in 0...NAMED.length) if (computed[i] != (NAMED[i] : Int)) read += '$i ';
        check('values: the shapes a layer of values computes ($read)', read == '' && computed[26] == (TileCollision.FULL : Int)
            && computed[27] == (TileCollision.FULL : Int) && computed[28] == (TileCollision.FULL : Int) && computed[29] == 0);
        // The value 3 is the top half of its cell (3, 0), the value 19 the bottom quarter of its cell (1, 3)
        check('values: where they collide', map.solidAt(56, 4) && !map.solidAt(56, 12) && !map.solidAt(24, 58) && map.solidAt(24, 62)
            && map.solidAt(40, 72) && map.solidAt(72, 72) && !map.solidAt(88, 72));
        release(map);
        set.destroy();

    }

    /** A tile of shape `FREE` frees what the layers below it have where it is drawn, not what is above it. */
    function freeAbove():Void {

        final set = tileset(true);
        final low = layer('Low', TILES);
        final high = layer('High', TILES);
        final map = tilemap(set, [low, high]);
        final maps = [map];
        put(low, 2, 2, gid(TileCollision.FULL));
        put(low, 3, 2, gid(TileCollision.FULL));

        place(10, 39);
        move(maps, 1.5, 0, 60);
        check('free: a full tile stops a body (${body.x})', body.x == 30);

        put(high, 2, 2, gid(TileCollision.FREE));
        check('free: a tile of the layer above frees the cell', !map.solidIn(32, 32, 16, 16) && map.solidAt(50, 40));
        place(10, 39);
        move(maps, 1.5, 0, 60);
        check('free: the body goes on to the next tile (${body.x})', body.x == 46 && body.blockedRight);

        // The same two tiles, the other way round: what is above is not freed
        put(high, 2, 2, gid(TileCollision.FULL));
        put(low, 2, 2, gid(TileCollision.FREE));
        check('free: a tile of the layer below frees nothing', map.solidAt(40, 40));
        place(10, 39);
        move(maps, 1.5, 0, 60);
        check('free: the body stops (${body.x})', body.x == 30);

        // A layer that says it is above another one, whatever its place in the list
        low.collisionOrder = 5;
        map.collidableLayersDirty = true;
        check('free: the order a layer gives itself', !map.solidAt(40, 40));
        low.collisionOrder = -1;
        map.collidableLayersDirty = true;
        check('free: the order of the list again', map.solidAt(40, 40));

        // A layer above that is drawn 8 pixels to the right frees half of the tile
        put(high, 2, 2, gid(TileCollision.FREE));
        put(low, 2, 2, gid(TileCollision.FULL));
        high.offset(8, 0);
        check('free: where the tile above is drawn, and only there', map.solidAt(34, 40) && !map.solidAt(44, 40) && !map.solidAt(50, 40) && map.solidAt(58, 40));
        place(70, 39);
        put(low, 3, 2, 0);
        move(maps, -1.5, 0, 60);
        check('free: a body stops against what is left (${body.x})', body.x == 40 && body.blockedLeft);
        // Aside both ways: what is left is an L, two rectangles
        high.offset(8, 8);
        check('free: what is left when the tile above is aside both ways', map.solidAt(34, 34) && map.solidAt(44, 34) && map.solidAt(34, 44) && !map.solidAt(44, 44));
        place(60, 43);
        move(maps, -1.5, 0, 60);
        check('free: a body in the freed corner stops at its end (${body.x})', body.x == 40);
        place(60, 35);
        move(maps, -1.5, 0, 60);
        check('free: and against the other part (${body.x})', body.x == 48);
        high.offset(0, 0);

        // The cells of a layer can be the shapes themselves
        final values = layer('Values', VALUES);
        map.tilemapData.layers = [low, values];
        map.contentDirty = true;
        // A layer that comes after the tilemap got its data is listed by hand
        check('free: a layer added to the data later is not listed (${map.collidableLayers})', map.collidableLayers.original.join(',') == 'Low,High');
        map.collidableLayers = ['Low', 'Values'];
        // (2 is `FREE` and 4 is `BOTTOM_HALF`: the place of the shape among those that have a name)
        put(values, 2, 2, 2);
        put(values, 4, 2, 4);
        put(values, 4, 4, 99);
        check('free: a cell whose value is the shape', !map.solidAt(40, 40) && !map.solidAt(72, 34) && map.solidAt(72, 44));
        check('free: a value that is not a shape is a full cell', map.solidAt(66, 66) && map.solidAt(78, 78));
        place(70, 20);
        move(maps, 0, 1.5, 60);
        check('free: a body on a cell whose value is a shape (${body.y})', body.y == 38);

        release(map);
        set.destroy();

    }

    /** A layer drawn aside of its grid, and a tile drawn aside of its cell: the shape is where the tile is drawn. */
    function drawnAside():Void {

        final set = tileset(true);
        final shelf = layer('Shelf', TILES);
        shelf.offset(0, -8);
        final map = tilemap(set, [shelf]);
        final maps = [map];
        put(shelf, 2, 2, gid(TileCollision.TOP_HALF));
        check('aside: the shape of a layer drawn 8 pixels higher', map.solidAt(40, 24) && map.solidAt(40, 31) && !map.solidAt(40, 23) && !map.solidAt(40, 32));
        place(39, 4);
        move(maps, 0, 1.5, 60);
        check('aside: a body from above (${body.y})', body.y == 22 && body.blockedDown);
        place(39, 60);
        move(maps, 0, -1.5, 60);
        check('aside: a body from below (${body.y})', body.y == 32 && body.blockedUp);
        place(10, 27);
        move(maps, 1.5, 0, 60);
        check('aside: a body from the left (${body.x})', body.x == 30);
        place(10, 33);
        move(maps, 1.5, 0, 60);
        check('aside: nothing where the cell is and the tile is not (${body.x})', body.x == 100);

        // A layer at the edge: a tile of its first row is drawn out of the grid, and collides there
        put(shelf, 2, 2, 0);
        put(shelf, 1, 0, gid(TileCollision.FULL));
        check('aside: a tile drawn out of the grid', map.solidAt(20, -4) && map.solidAt(20, 4) && !map.solidAt(20, 9));

        // A tile of its own offset, in a layer that has none
        shelf.offset(0, 0);
        put(shelf, 1, 0, 0);
        put(shelf, 2, 2, gid(TileCollision.LEFT_HALF));
        final offsetsX = [for (_ in 0...COLUMNS * ROWS) 0];
        final offsetsY = [for (_ in 0...COLUMNS * ROWS) 0];
        offsetsX[2 * COLUMNS + 2] = 20;
        offsetsY[2 * COLUMNS + 2] = -6;
        shelf.tilesOffsetX = offsetsX;
        shelf.tilesOffsetY = offsetsY;
        check('aside: a tile drawn aside of its cell', !map.solidAt(36, 40) && map.solidAt(54, 30) && map.solidAt(59, 41) && !map.solidAt(61, 30) && !map.solidAt(54, 43));
        place(80, 33);
        move(maps, -1.5, 0, 60);
        check('aside: a body against it (${body.x})', body.x == 60);

        release(map);
        set.destroy();

    }

    /** Two tiles in a cell of one layer: the list of tiles is two grids long, the second one is over the first. */
    function oneOverTheOther():Void {

        final set = tileset(true);
        final data = layer('Stack', TILES);
        final cells = COLUMNS * ROWS;
        final tiles:Array<TilemapTile> = [for (_ in 0...cells * 2) (0 : TilemapTile)];
        tiles[2 * COLUMNS + 2] = gid(TileCollision.LEFT_THIN);
        tiles[cells + 2 * COLUMNS + 2] = gid(TileCollision.RIGHT_THIN);
        tiles[2 * COLUMNS + 4] = gid(TileCollision.FULL);
        tiles[cells + 2 * COLUMNS + 4] = gid(TileCollision.FREE);
        tiles[2 * COLUMNS + 0] = gid(TileCollision.FREE);
        tiles[cells + 2 * COLUMNS + 0] = gid(TileCollision.FULL);
        data.tiles = tiles;
        final map = tilemap(set, [data]);
        check('stack: the shapes of both tiles of a cell', map.solidAt(33, 40) && !map.solidAt(40, 40) && map.solidAt(46, 40));
        check('stack: the tile over frees the one under', !map.solidIn(64, 32, 16, 16));
        check('stack: the tile under does not free the one over', map.solidAt(8, 40));
        release(map);
        set.destroy();

    }

    /** A collision can leave out the tiles that have a tag. */
    function tags():Void {

        final set = tileset(true);
        set.setTagsOfTile(gid(TileCollision.FULL) - 1, 1);
        set.setTagsOfTile(gid(TileCollision.TOP_HALF) - 1, 2);
        set.setTagsOfTile(gid(TileCollision.FREE) - 1, 4);
        final low = layer('Low', TILES);
        final high = layer('High', TILES);
        final map = tilemap(set, [low, high]);
        final maps = [map];
        put(low, 2, 2, gid(TileCollision.FULL));
        put(low, 3, 2, gid(TileCollision.TOP_HALF));
        put(low, 4, 2, gid(TileCollision.LEFT_HALF));
        check('tags: of a tile', set.tagsOfTile(1) == 1 && set.tagsOfTile(3) == 2 && set.tagsOfTile(0) == 0 && set.tagsOfTile(99) == 0);
        check('tags: nothing left out', map.solidAt(40, 34) && map.solidAt(56, 34) && map.solidAt(66, 34));
        check('tags: the tiles of a tag left out', !map.solidAt(40, 34, 1) && map.solidAt(56, 34, 1) && map.solidAt(66, 34, 1));
        check('tags: the tiles of two tags left out', !map.solidIn(32, 32, 32, 16, 3) && map.solidIn(32, 32, 48, 16, 3));
        place(10, 33);
        move(maps, 1.5, 0, 80);
        check('tags: a body stopped by the first tile (${body.x})', body.x == 30);
        place(10, 33);
        move(maps, 1.5, 0, 80, 1);
        check('tags: a body that leaves one tag out goes on to the next tile (${body.x})', body.x == 46);
        place(10, 33);
        move(maps, 1.5, 0, 80, 3);
        check('tags: a body that leaves two out goes further (${body.x})', body.x == 62);
        place(10, 33);
        move(maps, 1.5, 0, 80);
        check('tags: what was left out is there again for the next body (${body.x})', body.x == 30);

        // A tile that frees and is left out frees nothing
        put(high, 4, 2, gid(TileCollision.FREE));
        check('tags: a tile that frees', !map.solidAt(66, 34));
        check('tags: is not there when its tag is left out', map.solidAt(66, 34, 4));

        release(map);
        set.destroy();

    }

    /** A body that slides along tiles that are side by side does not catch on the edge between two of them. */
    function along():Void {

        final set = tileset(true);
        final data = layer('Wall', TILES);
        final map = tilemap(set, [data]);
        final maps = [map];
        for (row in 0...5) put(data, 3, row, gid(TileCollision.LEFT_HALF));
        for (column in 0...3) put(data, column, 5, gid(TileCollision.TOP_THIN));

        // Down a wall while pushing into it, across four edges
        place(48 - 6, 2, 6, 6);
        var caught = false;
        for (_ in 0...80) {
            final before = body.y;
            move(maps, 0.7, 1, 1);
            if (body.y != before + 1 && body.y < 74) caught = true;
        }
        check('along: down a wall while pushing into it (${body.x}, ${body.y})', !caught && body.x == 42 && body.y == 74 && body.blockedDown && body.blockedRight);

        // To the left on a floor while pushing into it, across two edges
        var slowed = false;
        for (_ in 0...30) {
            final before = body.x;
            move(maps, -1, 0.7, 1);
            if (body.x != before - 1 && body.x > 0) slowed = true;
        }
        check('along: along a floor while pushing into it (${body.x}, ${body.y})', !slowed && body.y == 74 && body.x == 12);

        // Into a corner: stopped both ways, and the speed it had is lost
        place(30, 60, 6, 6);
        body.velocityX = 50;
        body.velocityY = 50;
        move(maps, 2, 2, 20);
        check('along: into a corner (${body.x}, ${body.y})', body.x == 42 && body.y == 74 && body.blockedRight && body.blockedDown
            && body.velocityX == 0 && body.velocityY == 0);
        // A body that bounces goes back with its speed
        place(30, 20, 6, 6);
        body.bounceX = 0.5;
        body.velocityX = 60;
        move(maps, 2, 0, 20);
        check('along: a body that bounces (${body.velocityX})', body.x == 42 && body.velocityX == -30);
        body.bounceX = 0;
        body.velocityX = 0;

        // What is told: the tile that stopped the body, and a tile that is refused does not stop it
        var told = '';
        place(30, 20, 6, 6);
        for (_ in 0...10) {
            body.prevX = body.x;
            body.prevY = body.y;
            body.x += 2;
            physics.collideBodyVsTilemaps(body, maps, null, (hit, tile) -> told += '${tile.index}:${tile.x},${tile.y},${tile.width},${tile.height} ');
        }
        check('along: the tile that stops a body is told ($told)', StringTools.startsWith(told, '9:48,16,8,16 ') && body.x == 42);
        place(30, 20, 6, 6);
        for (_ in 0...10) {
            body.prevX = body.x;
            body.prevY = body.y;
            body.x += 2;
            physics.collideBodyVsTilemaps(body, maps, null, null, (hit, tile) -> false);
        }
        check('along: a tile that is refused does not stop it (${body.x})', body.x == 50);

        // A layer that only collides from above: a body goes up through it and lands on it
        final layerVisual = map.layer('Wall');
        layerVisual.checkCollision(true, false, false, false);
        place(20, 90, 6, 6);
        move(maps, 0, -2, 12);
        check('along: up through a layer that collides from above only (${body.y})', body.y == 66);
        move(maps, 0, 2, 12);
        check('along: and stopped on it (${body.y})', body.y == 74 && body.blockedDown);
        layerVisual.checkCollision(true, true, true, true);

        // A circle is stopped too
        final ball = new arcade.Body(0, 0, 6, 6);
        ball.setCircle(3);
        ball.reset(30, 20, 6, 6);
        for (_ in 0...20) {
            ball.prevX = ball.x;
            ball.prevY = ball.y;
            ball.x += 1;
            ball.updateCenter();
            physics.collideBodyVsTilemaps(ball, maps);
        }
        check('along: a circle is stopped (${ball.x})', ball.x <= 42 && ball.x >= 41);
        ball.destroy();

        release(map);
        set.destroy();

    }

    /** A body that is in a shape from the start is pushed out through its nearest side that is free. */
    function inside():Void {

        final set = tileset(true);
        final data = layer('Wall', TILES);
        final map = tilemap(set, [data]);
        final maps = [map];
        put(data, 2, 2, gid(TileCollision.FULL));
        put(data, 3, 2, gid(TileCollision.FULL));

        // Three pixels in the left side of the first tile
        place(29, 37, 6, 6);
        move(maps, 0, 0, 1);
        check('inside: pushed out through the nearest side (${body.x}, ${body.y})', body.x == 26 && body.y == 37 && body.blockedRight);
        // In the second tile, near the edge between the two: not into the first tile, out through the top
        place(49, 34, 6, 6);
        move(maps, 0, 0, 1);
        check('inside: not into the tile next to it (${body.x}, ${body.y})', body.x == 49 && body.y == 26);
        // It goes on from there
        move(maps, 1, 0, 5);
        check('inside: and moves on (${body.x})', body.x == 54);
        // Left alone when the world is told so
        physics.escapeFullTiles = false;
        place(29, 37, 6, 6);
        move(maps, 0, 0, 1);
        check('inside: left where it is when the world says so (${body.x})', body.x == 29);
        physics.escapeFullTiles = true;

        release(map);
        set.destroy();

    }

    /**
     * `collidableLayers` is the only list of the layers that collide: a tilemap adds to it
     * the layers of its data that have shapes, a layer taken out of it does not collide
     * anymore, and a list that is assigned replaces it. A listed layer collides by its
     * shapes when it has some, by whole cells otherwise.
     */
    function listed():Void {

        final set = tileset(true);
        final shaped = layer('Shaped', TILES);
        final plain = layer('Plain', NONE);
        put(shaped, 2, 2, gid(TileCollision.TOP_HALF));
        put(plain, 4, 2, gid(TileCollision.TOP_HALF));
        final map = tilemap(set, [shaped, plain]);
        final maps = [map];
        final names = () -> map.collidableLayers != null ? map.collidableLayers.original.join(',') : 'null';
        // Where a body that goes up under the cell 2, 2 then under the cell 4, 2 ends
        final up = (column:Int) -> {
            place(column * TILE + 7, 60);
            move(maps, 0, -1.5, 40);
            return body.y;
        };

        check('listed: the layer that has shapes is in the list, the other is not (${names()})', names() == 'Shaped');
        check('listed: by its shapes', map.solidAt(40, 34) && !map.solidAt(40, 44) && up(2) == 40);
        check('listed: a layer that is not listed does not collide', !map.solidIn(64, 32, 16, 16) && up(4) == 0);

        // One more layer: the list with one more name
        map.collidableLayers = map.collidableLayers.original.concat(['Plain']);
        check('listed: a layer added to the list (${names()})', names() == 'Shaped,Plain');
        check('listed: without shapes, by whole cells', map.solidAt(72, 34) && map.solidAt(72, 44) && up(4) == 48);
        check('listed: with shapes, still by its shapes', map.solidAt(40, 34) && !map.solidAt(40, 44) && up(2) == 40);

        // A list that is assigned replaces the one the data gave
        map.collidableLayers = ['Plain'];
        check('listed: a layer taken out of the list does not collide anymore, shapes or not',
            !map.solidIn(32, 32, 16, 16) && !map.solidAt(40, 34) && up(2) == 0 && !physics.overlap(body, map));
        check('listed: what is left in it collides', map.solidAt(72, 44) && up(4) == 48);
        place(39, 33);
        check('listed: a layer asked alone by name still answers', physics.overlap(body, map.layer('Shaped')));
        map.collidableLayers = null;
        check('listed: no list, nothing collides', !map.solidIn(0, 0, COLUMNS * TILE, ROWS * TILE) && up(2) == 0 && up(4) == 0);
        map.collidableLayers = [];
        check('listed: an empty list, nothing collides', !map.solidIn(0, 0, COLUMNS * TILE, ROWS * TILE) && up(2) == 0);

        // A tile that frees is in a layer that collides, or frees nothing
        final over = layer('Over', TILES);
        put(over, 2, 2, gid(TileCollision.FREE));
        map.tilemapData.layers = [shaped, plain, over];
        map.contentDirty = true;
        map.collidableLayers = ['Shaped', 'Over'];
        check('listed: a tile that frees, in a listed layer', !map.solidAt(40, 34) && up(2) == 0);
        map.collidableLayers = ['Shaped'];
        check('listed: frees nothing once its layer is out of the list', map.solidAt(40, 34) && up(2) == 40);

        // The data given again: its layers that have shapes are added, once each
        final data = map.tilemapData;
        map.collidableLayers = ['Plain', 'Over'];
        map.tilemapData = null;
        check('listed: the list stays when the data goes (${names()})', names() == 'Plain,Over');
        map.tilemapData = data;
        check('listed: the layers of a data are added to the list, once each (${names()})', names() == 'Plain,Over,Shaped');
        check('listed: and collide', map.solidAt(72, 44) && !map.solidAt(40, 34) && map.solidAt(8, 8) == false);

        release(map);
        set.destroy();

    }

    /**
     * A layer without shapes that is listed in `collidableLayers` collides as before, by whole
     * cells: the same walk gives the same places whether the tileset has shapes or not.
     */
    function wholeCells():Void {

        final walk = (withShapes:Bool) -> {
            final set = tileset(withShapes);
            final data = layer('Walls', NONE);
            // A room: walls all around, and two blocks in it. The tiles are those of the shapes
            for (column in 0...COLUMNS) {
                put(data, column, 0, gid(TileCollision.TOP_THIN));
                put(data, column, ROWS - 1, gid(TileCollision.LEFT_HALF));
            }
            for (row in 0...ROWS) {
                put(data, 0, row, gid(TileCollision.CENTER));
                put(data, COLUMNS - 1, row, gid(TileCollision.FREE));
            }
            put(data, 2, 2, gid(TileCollision.NONE));
            put(data, 3, 3, gid(TileCollision.BOTTOM_THIN));
            final map = tilemap(set, [data]);
            map.collidableLayers = ['Walls'];
            final maps = [map];
            var places = '';
            var seed = 7;
            place(20, 20, 6, 6);
            for (_ in 0...400) {
                seed = (seed * 1103515245 + 12345) & 0x7fffffff;
                final dx = ((seed >> 8) % 7 - 3) * 0.75;
                seed = (seed * 1103515245 + 12345) & 0x7fffffff;
                final dy = ((seed >> 8) % 7 - 3) * 0.75;
                move(maps, dx, dy, 1);
                places += '${body.x},${body.y} ';
            }
            final answers = '${map.collidableLayers.original.join(',') == 'Walls'} ${data.collisionShapes(map.tilemapData) == null} ${map.solidAt(40, 40)} ${map.solidAt(56, 52)} '
                + '${map.solidAt(24, 40)} ${map.solidIn(16, 16, 16, 16)} ${map.solidIn(30, 30, 4, 4)} ${map.shouldCollideAtPosition(40, 40)} ${map.shouldCollideAtPosition(24, 24)}';
            // Against one cell: stopped at the edge of the cell, whatever the shape of its tile
            place(20, 37, 6, 6);
            move(maps, 1.5, 0, 30);
            final stop = body.x;
            release(map);
            set.destroy();
            { places: places, answers: answers, stop: stop };
        };
        final plain = walk(false);
        final shaped = walk(true);
        check('whole cells: the same walk with a tileset that has shapes', plain.places == shaped.places && plain.places.length > 2000);
        // The places of this walk before shapes existed
        final walked = haxe.crypto.Md5.encode(plain.places);
        check('whole cells: the same walk as before shapes existed ($walked)', walked == '88cde192ab0b350c7f0f8cccac0a1742');
        check('whole cells: stopped at the edge of the cell (${shaped.stop})', plain.stop == 26 && shaped.stop == 26);
        check('whole cells: only the layer that was listed, no shape is computed, and a cell that is not empty is solid (${shaped.answers})',
            shaped.answers == 'true true true true false false true true false' && plain.answers == shaped.answers);

    }

    /** What a `.levels` file says: the shapes and the tags of a tileset, and the layers that collide. */
    function ofAFile(assets:Assets):Void {

        final levels:Levels = assets.levels('shapes');
        check('file: data', levels != null);
        if (levels == null) return;
        final set = levels.defs.tileset('set');
        check('file: the shape of a tile', set.hasCollisions && set.collisionOfTile(1) == TileCollision.FULL && set.collisionOfTile(2) == TileCollision.FREE
            && set.collisionOfTile(3) == TileCollision.TOP_HALF && set.collisionOfTile(10000) == TileCollision.TOP_HALF
            && set.collisionOfTile(10001) == TileCollision.LEFT_THIN && set.collisionOfTile(0) == TileCollision.NONE && set.collisionOfTile(4) == TileCollision.NONE);
        final first = set.images[0].ceramicTileset;
        final second = set.images[1].ceramicTileset;
        check('file: given to the tileset of each image', first.collisionOfTile(1) == TileCollision.FULL && first.collisionOfTile(5) == TileCollision.BOTTOM_HALF
            && second.collisionOfTile(0) == TileCollision.TOP_HALF && second.collisionOfTile(1) == TileCollision.LEFT_THIN && second.collisionOfTile(2) == TileCollision.NONE);
        // A rectangle written in 64ths of a tile, one that is a named shape, and one that goes out of the tile
        check('file: a rectangle that has no name (${set.collisionOfTile(7)})', set.collisionOfTile(7) == TileCollision.rect(8, 24, 48, 32)
            && first.collisionOfTile(7) == TileCollision.rect(8, 24, 48, 32) && set.collisionOfTile(7).toString() == 'Rect(8,24,48,32)');
        check('file: a rectangle that is a named shape is this shape (${set.collisionOfTile(10003)})', set.collisionOfTile(10003) == TileCollision.TOP_THIN
            && second.collisionOfTile(3) == TileCollision.TOP_THIN);
        check('file: a rectangle that goes out of the tile is refused (${set.collisionOfTile(6)})', set.collisionOfTile(6) == TileCollision.NONE
            && first.collisionOfTile(6) == TileCollision.NONE);

        // The tags: by name, and as bits
        check('file: a tile has a tag', set.hasTag(3, 'Low') && set.hasTag(10000, 'Low') && set.hasTag(10001, 'Flat') && !set.hasTag(10001, 'Low')
            && !set.hasTag(1, 'Low') && !set.hasTag(3, 'High') && !set.hasTag(3, 'Nope'));
        final low = set.tagBit('Low');
        final flat = set.tagBit('Flat');
        check('file: the bit of a tag ($low, $flat)', low != 0 && flat != 0 && low != flat && set.tagBit('High') == 0 && set.tagBit('Nope') == 0);
        check('file: the tags of a tile as bits', set.tagsOfTile(3) == low && set.tagsOfTile(10001) == flat && set.tagsOfTile(1) == 0
            && set.hasTags(5, low) && set.hasTags(5, low | flat) && !set.hasTags(5, flat));
        check('file: the tags of a gid', set.tagsOfGid(set.gidOfTile(10000)) == low && set.tagsOfGid(set.gidOfTile(1)) == 0 && set.tagsOfGid(0) == 0);
        check('file: given to the tileset of each image too', first.tagsOfTile(3) == low && second.tagsOfTile(0) == low && second.tagsOfTile(1) == flat);

        // A tag given later
        set.enumTags[1].tileIds.push(1);
        set.tagsChanged();
        check('file: a tag given later', set.hasTag(1, 'Flat') && set.tagsOfTile(1) == flat);
        set.enumTags[1].tileIds.pop();
        set.tagsChanged();
        check('file: and taken back', !set.hasTag(1, 'Flat') && set.tagsOfTile(1) == 0);

        // The layers
        final defs = levels.defs;
        check('file: the layers that collide', defs.layer('Over').collides && defs.layer('Shelf').collides && defs.layer('Decor').collides
            && defs.layer('Grid').collides && defs.layer('Walls').collides && !defs.layer('Plain').collides);
        final level = levels.worlds[0].levels[0];
        final data = level.ceramicTilemap;
        var sources = '';
        for (layer in data.layers) sources += layer.name + ':' + (layer.collisionSource == TILES ? 'tiles' : (layer.collisionSource == VALUES ? 'values' : 'none')) + ' ';
        check('file: where each layer takes its shapes from ($sources)', sources == 'Plain:none Walls:tiles Grid:values Decor:tiles Shelf:tiles Over:tiles ');

        final map = new Tilemap();
        map.tilemapData = data;
        final listed = () -> map.collidableLayers != null ? map.collidableLayers.original.join(',') : 'null';
        check('file: the layers that say they collide are in the list (${listed()})', listed() == 'Walls,Grid,Decor,Shelf,Over');
        var names = '';
        @:privateAccess map.computeCollidableLayers();
        for (layer in map.computedCollidableLayers) names += layer.layerData.name + ' ';
        check('file: and those alone collide ($names)', names == 'Walls Grid Decor Shelf Over ');

        check('file: a full tile, and a tile without a shape', map.solidAt(8, 8) && !map.solidAt(72, 8));
        check('file: a part of a tile', map.solidAt(24, 4) && !map.solidAt(24, 12) && map.solidAt(49, 8) && !map.solidAt(56, 8));
        check('file: a tile of the second image', map.solidAt(40, 4) && !map.solidAt(40, 12));
        check('file: a tile freed by the layer above', !map.solidIn(80, 0, 16, 16));
        check('file: a flipped tile', !map.solidAt(104, 4) && map.solidAt(104, 12));
        check('file: a layer drawn 8 pixels higher', map.solidAt(136, 9) && map.solidAt(136, 23) && !map.solidAt(136, 28) && !map.solidAt(136, 6));
        check('file: the cells of a grid that are shapes', map.solidAt(24, 40) && map.solidAt(40, 34) && !map.solidAt(40, 44) && !map.solidAt(72, 40));
        check('file: the tiles drawn by rules', map.solidAt(8, 56) && !map.solidAt(24, 50) && map.solidAt(24, 60));
        check('file: a layer that does not say it collides', !map.solidAt(8, 24));
        check('file: the tiles of a tag left out', !map.solidAt(24, 4, low) && !map.solidAt(24, 60, low) && map.solidAt(49, 8, low)
            && !map.solidAt(49, 8, flat) && map.solidAt(8, 8, low | flat));

        // The layer that does not say it collides can still be listed: whole cells, with the others
        final loaded = map.collidableLayers;
        map.collidableLayers = loaded.original.concat(['Plain']);
        check('file: a layer added to the list (${listed()})', listed() == 'Walls,Grid,Decor,Shelf,Over,Plain'
            && map.solidAt(8, 24) && map.solidAt(24, 4) && !map.solidAt(24, 12));

        // A list that is assigned replaces the one of the file
        map.collidableLayers = ['Plain'];
        check('file: a list that is assigned replaces it', map.solidAt(8, 24) && !map.solidAt(8, 8) && !map.solidAt(24, 4)
            && !map.solidAt(136, 9) && !map.solidAt(24, 40) && !map.solidAt(8, 56));
        place(27, 24, 4, 4);
        move([map], 0, -1.5, 40);
        check('file: a body goes through what is not in it anymore (${body.y})', body.y == -36);

        // A layer taken out of the list does not collide anymore, and frees nothing
        map.collidableLayers = ['Walls', 'Grid', 'Decor', 'Over'];
        check('file: a layer taken out of the list', !map.solidAt(136, 9) && !map.solidAt(136, 23) && map.solidAt(8, 8) && map.solidAt(24, 4));
        place(134, 40, 4, 4);
        move([map], 0, -1.5, 40);
        check('file: does not stop a body (${body.y})', body.y == -20);
        map.collidableLayers = ['Walls', 'Grid', 'Decor', 'Shelf'];
        check('file: the layer that frees a tile, out of the list, frees nothing', map.solidIn(80, 0, 16, 16) && map.solidAt(136, 9));
        map.collidableLayers = loaded;
        check('file: the list of the file again', !map.solidIn(80, 0, 16, 16) && map.solidAt(136, 9) && !map.solidAt(8, 24));

        // Bodies: walking, then flying over what is low
        final maps = [map];
        place(27, 24, 4, 4);
        move(maps, 0, -1.5, 40);
        check('file: a body under a part of a tile (${body.y})', body.y == 8 && body.blockedUp);
        place(27, 24, 4, 4);
        move(maps, 0, -1.5, 40, low);
        check('file: goes on when the tag of the tile is left out (${body.y})', body.y == -36);
        place(60, 2, 4, 4);
        move(maps, 1.5, 0, 40);
        check('file: a body through the freed tile, and over the flipped one (${body.x}, ${body.y})', body.x == 120 && body.y == 2);
        place(60, 10, 4, 4);
        move(maps, 1.5, 0, 40);
        check('file: stopped by the flipped tile lower (${body.x})', body.x == 92);
        place(134, 40, 4, 4);
        move(maps, 0, -1.5, 40);
        check('file: under the layer drawn higher (${body.y})', body.y == 24);

        // A tile that gets a shape while the level is shown
        set.setCollisionOfTile(0, TileCollision.FULL);
        check('file: a shape given later is not seen yet', !map.solidAt(72, 8));
        set.applyToTilesets();
        check('file: and is once given to the tilesets', map.solidAt(72, 8));
        set.setCollisionOfTile(0, TileCollision.rect(8, 24, 48, 32));
        set.applyToTilesets();
        check('file: a rectangle given later', map.solidAt(72, 8) && map.solidAt(66, 6) && !map.solidAt(65, 8) && !map.solidAt(72, 5)
            && map.solidAt(77, 13) && !map.solidAt(78, 8) && !map.solidAt(72, 14));
        set.setCollisionOfTile(0, TileCollision.NONE);
        set.applyToTilesets();
        check('file: and taken back', !map.solidAt(72, 8) && set.collisionOfTile(0) == TileCollision.NONE);

        map.tilemapData = null;
        map.destroy();

    }

    /** A raised tile keeps its shape, and a tile is raised from what `keep` says of it when no layer does. */
    function raised(assets:Assets):Void {

        final levels:Levels = assets.levels('shapes');
        if (levels == null) return;
        final level = levels.worlds[0].levels[0];
        final set = levels.defs.tileset('set');
        final low = set.tagBit('Low');

        final viewport = new ceramic.LevelViewport();
        viewport.size(160, 64);
        viewport.level = level;
        final map = viewport.tilemap;
        check('raised: a level shown has its layers that collide in the list (${map.collidableLayers})',
            map.collidableLayers != null && map.collidableLayers.original.join(',') == 'Walls,Grid,Decor,Shelf,Over');
        final before = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2)].join('');
        final beforeLow = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2, low)].join('');
        check('raised: the shapes of a level shown', map.solidAt(8, 8) && map.solidAt(24, 4) && !map.solidIn(80, 0, 16, 16) && map.solidAt(24, 60));

        // The tiles that do not have the tag Low stand: the tag of the tile of the cell decides
        var asked = 0;
        final made = viewport.raiseTiles(['Decor', 'Walls', 'Shelf'], null, (layer, column, row) -> {
            asked++;
            final tiles = layer.computedTiles != null ? layer.computedTiles : layer.tiles;
            final tile:TilemapTile = tiles[row * layer.columns + column];
            return (set.tagsOfGid(tile.gid) & low) == 0;
        });
        var names = '';
        for (layer in map.layers) names += layer.layerData.name + ' ';
        check('raised: layers made ($names)', made.length == 3 && names == 'Plain Walls Grid Decor Shelf Over Walls.raised Decor.raised Shelf.raised ');
        check('raised: asked for each cell that has a tile ($asked)', asked == 7 + 2 + 1);
        final decor = map.layer('Decor').layerData;
        final decorRaised = map.layer('Decor.raised').layerData;
        check('raised: by the tag of the tile', (decorRaised.tiles[0] : Int) != 0 && (decor.tiles[0] : Int) == 0
            && (decorRaised.tiles[1] : Int) == 0 && (decor.tiles[1] : Int) != 0 && (decorRaised.tiles[5] : Int) != 0);
        final wallsRaised = map.layer('Walls.raised').layerData;
        final walls = map.layer('Walls').layerData;
        check('raised: the tiles of rules too', (wallsRaised.tiles[30] : Int) != 0 && (walls.computedTiles[30] : Int) == 0
            && (wallsRaised.tiles[31] : Int) == 0 && (walls.computedTiles[31] : Int) != 0);

        // Everything collides as before: a raised tile where it is drawn, and still under the layer that frees it
        final after = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2)].join('');
        final afterLow = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2, low)].join('');
        check('raised: the same shapes at the same places', after == before && afterLow == beforeLow);
        check('raised: a raised tile is still freed by the layer above its own', !map.solidIn(80, 0, 16, 16));
        var collidable = '';
        @:privateAccess if (map.collidableLayersDirty) map.computeCollidableLayers();
        for (layer in map.computedCollidableLayers) collidable += layer.layerData.name + ' ';
        check('raised: each raised layer is listed after its own ($collidable)', collidable == 'Walls Walls.raised Grid Decor Decor.raised Shelf Shelf.raised Over '
            && map.collidableLayers.original.join(',') == 'Walls,Walls.raised,Grid,Decor,Decor.raised,Shelf,Shelf.raised,Over');
        place(4, 30, 4, 4);
        move(viewport.tilemaps, 0, -1.5, 40);
        check('raised: a body against a raised tile (${body.y})', body.y == 16);
        place(134, 40, 4, 4);
        move(viewport.tilemaps, 0, -1.5, 40);
        check('raised: against a raised tile of a layer drawn higher (${body.y})', body.y == 24);

        // A layer taken out of the list: its raised layer leaves with it
        final full = map.collidableLayers;
        map.collidableLayers = [for (name in full) if (name != 'Decor') name];
        viewport.update(0);
        check('raised: the raised layer of a layer taken out of the list leaves it (${map.collidableLayers})',
            map.collidableLayers.original.join(',') == 'Walls,Walls.raised,Grid,Shelf,Shelf.raised,Over');
        place(4, 30, 4, 4);
        move(viewport.tilemaps, 0, -1.5, 40);
        check('raised: and its raised tile does not collide anymore (${body.y})', body.y == -30 && !map.solidAt(8, 8) && map.solidAt(136, 9));
        // A list assigned by the game, without the raised layers: they follow
        map.collidableLayers = ['Decor', 'Shelf'];
        viewport.update(0);
        check('raised: the raised layers follow a list that is assigned (${map.collidableLayers})',
            map.collidableLayers.original.join(',') == 'Decor,Decor.raised,Shelf,Shelf.raised' && map.solidAt(8, 8) && map.solidAt(136, 9) && !map.solidAt(24, 60));
        map.collidableLayers = ['Walls', 'Grid', 'Decor', 'Shelf', 'Over'];
        viewport.update(0);
        final again = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2)].join('');
        check('raised: the whole list again (${map.collidableLayers})', again == before
            && map.collidableLayers.original.join(',') == 'Walls,Walls.raised,Grid,Decor,Decor.raised,Shelf,Shelf.raised,Over');

        viewport.lowerTiles();
        final lowered = [for (y in 0...16) for (x in 0...40) map.solidAt(x * 4 + 2, y * 4 + 2)].join('');
        check('raised: and once the tiles are put back (${map.collidableLayers})', lowered == before
            && map.collidableLayers.original.join(',') == 'Walls,Grid,Decor,Shelf,Over');
        viewport.destroy();

    }

}

package ceramic;

using ceramic.Extensions;

/**
 * A list of rectangles that collide, taken from the collision shapes of
 * layers of tilemaps (see `TileCollision`): what a body is stopped by, and
 * what `Tilemap.solidAt()` and `Tilemap.solidIn()` look at.
 *
 * A rectangle is where its tile is drawn: the place of its layer, the
 * offset of the layer and the one of the tile count. What a tile of shape
 * `FREE` covers in a layer above is cut out of it, so a tile can give
 * several rectangles.
 *
 * The same list is filled again and again: `clear()` empties it without
 * giving its memory back.
 */
@:access(ceramic.TilemapLayerData)
class TilemapSolids {

    /**
     * Two rectangles whose edges are closer than this do not touch: a body
     * stopped by a rectangle is right against it, not in it.
     */
    public static inline final EDGE:Float = 0.001;

    /** How many rectangles the list has. */
    public var count(default, null):Int = 0;

    /** Left, top, width and height of each rectangle, one after the other. */
    var rects:Array<Float> = [];

    /** The tile of each rectangle: its place in the list of tiles of its layer. */
    var tiles:Array<Int> = [];

    /** The layer of each rectangle. */
    var layers:Array<TilemapLayer> = [];

    public function new() {}

    /** Empties the list. */
    public inline function clear():Void {

        count = 0;

    }

    /** Left of a rectangle of the list. */
    public inline function x(index:Int):Float return rects.unsafeGet(index * 4);

    /** Top of a rectangle of the list. */
    public inline function y(index:Int):Float return rects.unsafeGet(index * 4 + 1);

    public inline function width(index:Int):Float return rects.unsafeGet(index * 4 + 2);

    public inline function height(index:Int):Float return rects.unsafeGet(index * 4 + 3);

    /** The tile a rectangle comes from: its place in the list of tiles of its layer. */
    public inline function tile(index:Int):Int return tiles.unsafeGet(index);

    /** The layer a rectangle comes from. */
    public inline function layer(index:Int):TilemapLayer return layers.unsafeGet(index);

    /** Takes a rectangle out of the list: the last one takes its place. */
    public function remove(index:Int):Void {

        final last = count - 1;
        if (index != last) {
            rects[index * 4] = rects[last * 4];
            rects[index * 4 + 1] = rects[last * 4 + 1];
            rects[index * 4 + 2] = rects[last * 4 + 2];
            rects[index * 4 + 3] = rects[last * 4 + 3];
            tiles[index] = tiles[last];
            layers[index] = layers[last];
        }
        layers[last] = null;
        count = last;

    }

    function push(x:Float, y:Float, width:Float, height:Float, tile:Int, layer:TilemapLayer):Void {

        final at = count * 4;
        rects[at] = x;
        rects[at + 1] = y;
        rects[at + 2] = width;
        rects[at + 3] = height;
        tiles[count] = tile;
        layers[count] = layer;
        count++;

    }

    /**
     * Adds what a layer has that collides in an area, given in the coordinates of its
     * tilemap. Nothing is added for a layer that has no shape (see
     * `TilemapLayerData.collisionSource`).
     *
     * @param ignoreTags The tiles that have one of these tags are left out, as if they
     *                   were not there (see `Tileset.tileTags`)
     * @param point      The area is the point `x`, `y`: a rectangle is taken when the point
     *                   is in it, its left and its top included
     * @param first      Stops at the first tile that gives something
     * @return Whether something was added
     */
    public function add(layer:TilemapLayer, x:Float, y:Float, width:Float, height:Float, ignoreTags:Int = 0, point:Bool = false, first:Bool = false):Bool {

        final data = layer.layerData;
        if (data == null) return false;
        final tilemap = layer.tilemap;
        final shapes = data.collisionShapes(tilemap != null ? tilemap.tilemapData : null);
        if (shapes == null || !shapes.hasSolid) return false;

        final tileWidth:Float = data.unobservedTileWidth;
        final tileHeight:Float = data.unobservedTileHeight;
        if (tileWidth <= 0 || tileHeight <= 0) return false;
        final columns = data.unobservedColumns;
        final rows = data.unobservedRows;
        final cells = shapes.cells;
        final originX = data.unobservedOffsetX + data.unobservedX * tileWidth;
        final originY = data.unobservedOffsetY + data.unobservedY * tileHeight;
        final margin = shapes.margin;

        var minColumn = Math.floor((x - originX - margin) / tileWidth);
        var maxColumn = Math.floor((x + width - originX + margin) / tileWidth);
        var minRow = Math.floor((y - originY - margin) / tileHeight);
        var maxRow = Math.floor((y + height - originY + margin) / tileHeight);
        if (minColumn < 0) minColumn = 0;
        if (maxColumn >= columns) maxColumn = columns - 1;
        if (minRow < 0) minRow = 0;
        if (maxRow >= rows) maxRow = rows - 1;
        if (minColumn > maxColumn || minRow > maxRow) return false;

        final list = shapes.shapes;
        final length = list.length;
        final tags = ignoreTags != 0 ? shapes.tags : null;
        final offsetsX = shapes.offsetsX;
        final offsetsY = shapes.offsetsY;
        final unitX = tileWidth / TileCollision.UNITS;
        final unitY = tileHeight / TileCollision.UNITS;
        final cutFree = tilemap != null;
        var added = false;

        for (level in 0...shapes.levels) {
            final base = level * cells;
            var row = minRow;
            while (row <= maxRow) {
                var column = minColumn;
                while (column <= maxColumn) {
                    final i = base + row * columns + column;
                    column++;
                    if (i >= length) continue;
                    final shape:TileCollision = list.unsafeGet(i);
                    if (shape == TileCollision.NONE || shape == TileCollision.FREE) continue;
                    if (tags != null && (tags.unsafeGet(i) & ignoreTags) != 0) continue;

                    var tileX = originX + (column - 1) * tileWidth;
                    var tileY = originY + row * tileHeight;
                    if (offsetsX != null && i < offsetsX.length) tileX += offsetsX.unsafeGet(i);
                    if (offsetsY != null && i < offsetsY.length) tileY += offsetsY.unsafeGet(i);
                    final rectX = tileX + shape.rectX * unitX;
                    final rectY = tileY + shape.rectY * unitY;
                    final rectWidth = shape.rectWidth * unitX;
                    final rectHeight = shape.rectHeight * unitY;
                    if (!touches(rectX, rectY, rectWidth, rectHeight, x, y, width, height, point)) continue;

                    final start = count;
                    push(rectX, rectY, rectWidth, rectHeight, i, layer);
                    if (cutFree && cutFreed(start, layer, level, tilemap, ignoreTags)) {
                        // What is left of the rectangle may not be in the area anymore
                        var p = count - 1;
                        while (p >= start) {
                            if (!touches(this.x(p), this.y(p), this.width(p), this.height(p), x, y, width, height, point)) remove(p);
                            p--;
                        }
                    }
                    if (count > start) {
                        added = true;
                        if (first) return true;
                    }
                }
                row++;
            }
        }
        return added;

    }

    static inline function touches(rectX:Float, rectY:Float, rectWidth:Float, rectHeight:Float, x:Float, y:Float, width:Float, height:Float, point:Bool):Bool {

        return point
            ? (x >= rectX && x < rectX + rectWidth && y >= rectY && y < rectY + rectHeight)
            : (x + width > rectX + EDGE && x < rectX + rectWidth - EDGE && y + height > rectY + EDGE && y < rectY + rectHeight - EDGE);

    }

    /**
     * Cuts out of the rectangles of the list, from `start` on, what the tiles of shape
     * `FREE` cover above them: the tiles of the layers above `layer` among those that
     * collide in its tilemap (`Tilemap.collidableLayers`), and the tiles put over the one
     * of the rectangles in the same cell of `layer`. Answers whether something was cut.
     */
    function cutFreed(start:Int, layer:TilemapLayer, level:Int, tilemap:Tilemap, ignoreTags:Int):Bool {

        if (tilemap.collidableLayersDirty) tilemap.computeCollidableLayers();
        final above = tilemap.computedCollidableLayers;
        final listed = above != null ? above.length : 0;
        final tilemapData = tilemap.tilemapData;
        final order = layer.collisionOrder;

        // The rectangle that is cut: only one is in the list from `start` when this is called
        final rectX = x(start);
        final rectY = y(start);
        final rectRight = rectX + width(start);
        final rectBottom = rectY + height(start);
        var cut = false;

        // `layer` itself is looked at once: at its place in the list, or after the
        // others when it is asked alone without being listed
        var seen = false;
        for (n in 0...listed + 1) {
            if (n == listed && seen) break;
            final other = n < listed ? above.unsafeGet(n) : layer;
            final same = other == layer;
            if (same) {
                if (seen) continue;
                seen = true;
            }
            else if (other.collisionOrder <= order) continue;
            final data = other.layerData;
            if (data == null) continue;
            final shapes = data.collisionShapes(tilemapData);
            if (shapes == null || !shapes.hasFree) continue;
            final firstLevel = same ? level + 1 : 0;
            if (firstLevel >= shapes.levels) continue;

            final tileWidth:Float = data.unobservedTileWidth;
            final tileHeight:Float = data.unobservedTileHeight;
            if (tileWidth <= 0 || tileHeight <= 0) continue;
            final columns = data.unobservedColumns;
            final rows = data.unobservedRows;
            final cells = shapes.cells;
            final originX = data.unobservedOffsetX + data.unobservedX * tileWidth;
            final originY = data.unobservedOffsetY + data.unobservedY * tileHeight;
            final margin = shapes.margin;

            var minColumn = Math.floor((rectX - originX - margin) / tileWidth);
            var maxColumn = Math.floor((rectRight - originX + margin) / tileWidth);
            var minRow = Math.floor((rectY - originY - margin) / tileHeight);
            var maxRow = Math.floor((rectBottom - originY + margin) / tileHeight);
            if (minColumn < 0) minColumn = 0;
            if (maxColumn >= columns) maxColumn = columns - 1;
            if (minRow < 0) minRow = 0;
            if (maxRow >= rows) maxRow = rows - 1;

            final list = shapes.shapes;
            final length = list.length;
            final tags = ignoreTags != 0 ? shapes.tags : null;
            final offsetsX = shapes.offsetsX;
            final offsetsY = shapes.offsetsY;

            for (otherLevel in firstLevel...shapes.levels) {
                final base = otherLevel * cells;
                var row = minRow;
                while (row <= maxRow) {
                    var column = minColumn;
                    while (column <= maxColumn) {
                        final i = base + row * columns + column;
                        column++;
                        if (i >= length || list.unsafeGet(i) != TileCollision.FREE) continue;
                        if (tags != null && (tags.unsafeGet(i) & ignoreTags) != 0) continue;
                        var tileX = originX + (column - 1) * tileWidth;
                        var tileY = originY + row * tileHeight;
                        if (offsetsX != null && i < offsetsX.length) tileX += offsetsX.unsafeGet(i);
                        if (offsetsY != null && i < offsetsY.length) tileY += offsetsY.unsafeGet(i);
                        if (subtract(start, tileX, tileY, tileWidth, tileHeight)) cut = true;
                        if (count == start) return true;
                    }
                    row++;
                }
            }
        }
        return cut;

    }

    /**
     * Cuts a rectangle out of the rectangles of the list, from `start` on: one that is
     * cut is replaced by what is left of it, up to four rectangles.
     */
    function subtract(start:Int, cutX:Float, cutY:Float, cutWidth:Float, cutHeight:Float):Bool {

        final cutRight = cutX + cutWidth;
        final cutBottom = cutY + cutHeight;
        var cut = false;
        var p = count - 1;
        while (p >= start) {
            final left = x(p);
            final top = y(p);
            final right = left + width(p);
            final bottom = top + height(p);
            if (cutX < right && cutRight > left && cutY < bottom && cutBottom > top) {
                final tile = tiles.unsafeGet(p);
                final layer = layers.unsafeGet(p);
                remove(p);
                cut = true;
                // Above and below what is cut, over the whole width
                if (cutY > top) push(left, top, right - left, cutY - top, tile, layer);
                if (cutBottom < bottom) push(left, cutBottom, right - left, bottom - cutBottom, tile, layer);
                // Then on each side, between the two
                final middleTop = cutY > top ? cutY : top;
                final middleBottom = cutBottom < bottom ? cutBottom : bottom;
                if (cutX > left) push(left, middleTop, cutX - left, middleBottom - middleTop, tile, layer);
                if (cutRight < right) push(cutRight, middleTop, right - cutRight, middleBottom - middleTop, tile, layer);
            }
            p--;
        }
        return cut;

    }

}

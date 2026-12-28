package ceramic;

using ceramic.Extensions;

/**
 * The collision shape of each tile of a layer, as the layer gives them at one
 * time (see `TilemapLayerData.collisionShapes()`): computed once, and again
 * when the tiles of the layer or the shapes of the tilesets change.
 */
@:allow(ceramic.TilemapLayerData)
@:access(ceramic.TilemapLayerData)
@:access(ceramic.TilemapData)
class TilemapLayerShapes {

    /**
     * The shape of each tile, at the place the tile has in the list of tiles of the layer:
     * a list that is several grids long when tiles are one over the other in a cell.
     * A shape is given as its tile is drawn: flipped when the tile is. Each one is `NONE`,
     * `FREE` or a rectangle that is in its tile (see `TileCollision`).
     */
    public var shapes(default, null):Array<Int> = [];

    /** The tags of each tile as bits (see `Tileset.tileTags`), or null when no tile has a tag. */
    public var tags(default, null):Array<Int> = null;

    /** How far each tile is drawn from its cell, in pixels, or null when every tile is on its cell. */
    public var offsetsX(default, null):ReadOnlyArray<Int> = null;

    public var offsetsY(default, null):ReadOnlyArray<Int> = null;

    /** Whether a tile has a shape that collides. */
    public var hasSolid(default, null):Bool = false;

    /** Whether a tile has the shape `FREE`. */
    public var hasFree(default, null):Bool = false;

    /** The farthest a tile that has a shape is drawn from its cell, in pixels. */
    public var margin(default, null):Int = 0;

    /** How many cells the layer has: a grid of `shapes`. */
    public var cells(default, null):Int = 0;

    /** How many grids `shapes` is long. */
    public var levels(default, null):Int = 0;

    // What it was computed from

    var tiles:ReadOnlyArray<TilemapTile> = null;

    var tilesets:Array<Tileset> = null;

    var source:TilemapCollisionSource = NONE;

    var version:Int = -1;

    function new() {}

    function compute(data:TilemapLayerData, tilemapData:TilemapData, source:TilemapCollisionSource, tiles:ReadOnlyArray<TilemapTile>, offsetsX:ReadOnlyArray<Int>, offsetsY:ReadOnlyArray<Int>):Void {

        this.tiles = tiles;
        this.source = source;
        this.tilesets = tilemapData != null ? tilemapData.unobservedTilesets : null;
        this.version = Tileset.collisionsVersion;
        this.offsetsX = source == TILES ? offsetsX : null;
        this.offsetsY = source == TILES ? offsetsY : null;

        hasSolid = false;
        hasFree = false;
        margin = 0;
        tags = null;
        cells = data.unobservedColumns * data.unobservedRows;

        final length = tiles != null ? tiles.length : 0;
        final shapes = this.shapes;
        if (shapes.length != length) shapes.setArrayLength(length);
        levels = cells > 0 ? Math.ceil(length / cells) : 0;

        final tilesets = this.tilesets;
        final numTilesets = tilesets != null ? tilesets.length : 0;
        final offsetsX = this.offsetsX;
        final offsetsY = this.offsetsY;

        for (i in 0...length) {
            final tile:TilemapTile = tiles.unsafeGet(i);
            var shape:Int = 0;
            var bits:Int = 0;
            if (source == VALUES) {
                // The value of the cell is the place of a named shape, anything else is a full cell
                shape = TileCollision.ofCellValue((tile : Int));
            }
            else {
                final gid = tile.gid;
                if (gid > 0) {
                    // The tileset of the tile: the last one that starts at or below its gid
                    var t = numTilesets - 1;
                    while (t >= 0) {
                        final tileset = tilesets.unsafeGet(t);
                        if (gid >= tileset.firstGid) {
                            final index = gid - tileset.firstGid;
                            var collision = tileset.collisionOfTile(index);
                            if (collision != TileCollision.NONE) {
                                // (a tile frees its whole cell, and a number that is not a shape is a full tile)
                                if (collision.free) collision = TileCollision.FREE;
                                else if (!collision.valid) collision = TileCollision.FULL;
                                shape = collision.flipped(tile.horizontalFlip, tile.verticalFlip, tile.diagonalFlip);
                                bits = tileset.tagsOfTile(index);
                            }
                            break;
                        }
                        t--;
                    }
                }
            }
            shapes.unsafeSet(i, shape);
            if (shape != 0) {
                if (shape == TileCollision.FREE) hasFree = true;
                else hasSolid = true;
                if (bits != 0) {
                    if (tags == null) tags = [for (_ in 0...length) 0];
                    tags.unsafeSet(i, bits);
                }
                if (offsetsX != null && i < offsetsX.length) {
                    final offset = offsetsX.unsafeGet(i);
                    if (offset > margin) margin = offset;
                    else if (-offset > margin) margin = -offset;
                }
                if (offsetsY != null && i < offsetsY.length) {
                    final offset = offsetsY.unsafeGet(i);
                    if (offset > margin) margin = offset;
                    else if (-offset > margin) margin = -offset;
                }
            }
        }

    }

}

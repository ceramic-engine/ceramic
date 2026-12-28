package ceramic;

/**
 * Where a layer of a tilemap takes its collision shapes from
 * (see `TilemapLayerData.collisionSource` and `TileCollision`).
 * Whatever the value, a layer collides only when it is listed in
 * `Tilemap.collidableLayers`.
 */
enum abstract TilemapCollisionSource(Int) {

    /**
     * The layer has no shape. If it is listed in `Tilemap.collidableLayers`,
     * each of its cells that is not empty collides as a whole.
     */
    var NONE = 0;

    /**
     * Each tile the layer draws collides with the shape its tileset gives
     * it (`Tileset.collisions`), where the tile is drawn. A tile without a
     * shape does not collide.
     */
    var TILES = 1;

    /**
     * The values of the cells of the layer (`TilemapLayerData.tiles`) are the
     * shapes themselves: 1 is `FULL`, 2 is `FREE`, 3 is `TOP_HALF`... The value is
     * the place of a shape that has a name, see `TileCollision.ofCellValue()`.
     */
    var VALUES = 2;

}

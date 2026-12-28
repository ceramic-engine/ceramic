package ceramic;

using ceramic.Extensions;

/**
 * A visual component that renders tilemap data composed of multiple layers.
 * Tilemaps are grid-based maps commonly used in 2D games for rendering
 * backgrounds, levels, and collision data.
 *
 * Features:
 * - Multi-layer rendering with depth control
 * - Tile clipping for culling optimization
 * - Collision detection support (with arcade plugin)
 * - Automatic layer management from TilemapData
 * - Per-layer and per-tilemap scaling
 *
 * Currently only supports ORTHOGONAL tile orientation. Other orientations
 * like isometric or hexagonal are not implemented.
 *
 * ## Usage Example:
 * ```haxe
 * var tilemap = new Tilemap();
 * tilemap.tilemapData = assets.tilemap("level1").tilemapData;
 * tilemap.pos(0, 0);
 * scene.add(tilemap);
 *
 * // Access specific layer
 * var collisionLayer = tilemap.layer("collision");
 *
 * // Choose the layers that collide
 * tilemap.collidableLayers = ["collision", "walls"];
 * ```
 *
 * @see TilemapData The data structure containing tilemap information
 * @see TilemapLayer Individual layer rendering component
 * @see TilemapAsset Asset type for loading tilemap files
 */
@schema
class Tilemap extends Quad {

    /**
     * Event fired when a layer visual is created for this tilemap.
     * Useful for customizing layer properties immediately after creation.
     *
     * @param tilemap The tilemap creating the layer
     * @param layer The newly created layer visual
     */
    @event function createLayer(tilemap:Tilemap, layer:TilemapLayer);

/// Properties

    /**
     * Controls pixel rounding for tile positioning.
     *
     * Values:
     * - 0: No rounding (tiles can be positioned at sub-pixel positions)
     * - 1: Round to nearest pixel (default, prevents tile seams)
     * - 2+: Round to nearest multiple of this value
     *
     * Pixel rounding helps prevent visual artifacts like gaps between tiles
     * when rendering at non-integer positions or scales.
     */
    public var roundTilesTranslation(default,set):Int = 1;
    function set_roundTilesTranslation(roundTilesTranslation:Int):Int {
        if (this.roundTilesTranslation == roundTilesTranslation) return roundTilesTranslation;
        this.roundTilesTranslation = roundTilesTranslation;
        contentDirty = true;
        for (i in 0...layers.length) {
            var layer = layers.unsafeGet(i);
            layer.contentDirty = true;
        }
        return roundTilesTranslation;
    }

    /**
     * The tilemap data to render. Contains layer information, tilesets,
     * and tile placement data. Setting this property triggers a complete
     * rebuild of the tilemap's visual layers.
     *
     * When null, the tilemap renders nothing and has zero size.
     */
    @field({ editor: { group: 'Tilemap', label: 'Map' } }) public var tilemapData(default,set):TilemapData = null;
    function set_tilemapData(tilemapData:TilemapData):TilemapData {
        if (this.tilemapData == tilemapData) return tilemapData;
        this.tilemapData = tilemapData;
        contentDirty = true;
        collidableLayersDirty = true;
        for (i in 0...layers.length) {
            var layer = layers.unsafeGet(i);
            layer.contentDirty = true;
        }
        if (tilemapData != null) addCollidingLayers(tilemapData);
        return tilemapData;
    }

    /**
     * Global scale factor applied to all tiles in the tilemap.
     * This scales the visual size of tiles without affecting the
     * logical grid dimensions.
     *
     * Special values:
     * - 1.0: Normal size (default)
     * - -1: Disables scale propagation to layers
     *
     * This is useful for implementing zoom or creating tilemaps
     * with different visual scales while maintaining the same data.
     */
    @field({ "default": 1, min: 0, editor: { group: 'Tilemap', step: 0.01 } }) public var tileScale(default,set):Float = 1.0;
    function set_tileScale(tileScale:Float):Float {
        if (this.tileScale == tileScale) return tileScale;
        this.tileScale = tileScale;
        if (tileScale != -1) {
            for (i in 0...layers.length) {
                layers.unsafeGet(i).tileScale = tileScale;
            }
        }
        return tileScale;
    }

    /**
     * X coordinate (in tiles) where tile clipping begins.
     * Tiles outside the clipping rectangle are not rendered.
     *
     * Set to -1 to disable clipping on this axis (default).
     * Used for culling optimization in large tilemaps.
     */
    public var clipTilesX(default,set):Float = -1;
    function set_clipTilesX(clipTilesX:Float):Float {
        if (this.clipTilesX == clipTilesX) return clipTilesX;
        this.clipTilesX = clipTilesX;
        clipLayers();
        return clipTilesX;
    }

    /**
     * Y coordinate (in tiles) where tile clipping begins.
     * Tiles outside the clipping rectangle are not rendered.
     *
     * Set to -1 to disable clipping on this axis (default).
     * Used for culling optimization in large tilemaps.
     */
    public var clipTilesY(default,set):Float = -1;
    function set_clipTilesY(clipTilesY:Float):Float {
        if (this.clipTilesY == clipTilesY) return clipTilesY;
        this.clipTilesY = clipTilesY;
        clipLayers();
        return clipTilesY;
    }

    /**
     * Width (in tiles) of the clipping rectangle.
     * Only tiles within this width from clipTilesX are rendered.
     *
     * Set to -1 to disable width clipping (default).
     * Used for culling optimization in large tilemaps.
     */
    public var clipTilesWidth(default,set):Float = -1;
    function set_clipTilesWidth(clipTilesWidth:Float):Float {
        if (this.clipTilesWidth == clipTilesWidth) return clipTilesWidth;
        this.clipTilesWidth = clipTilesWidth;
        clipLayers();
        return clipTilesWidth;
    }

    /**
     * Height (in tiles) of the clipping rectangle.
     * Only tiles within this height from clipTilesY are rendered.
     *
     * Set to -1 to disable height clipping (default).
     * Used for culling optimization in large tilemaps.
     */
    public var clipTilesHeight(default,set):Float = -1;
    function set_clipTilesHeight(clipTilesHeight:Float):Float {
        if (this.clipTilesHeight == clipTilesHeight) return clipTilesHeight;
        this.clipTilesHeight = clipTilesHeight;
        clipLayers();
        return clipTilesHeight;
    }

    /**
     * Array of TilemapLayer visuals managed by this tilemap.
     * Layers are automatically created, updated, and destroyed
     * based on the tilemapData. Direct manipulation is not recommended.
     *
     * Use the `layer(name)` method to access specific layers by name.
     */
    public var layers:Array<TilemapLayer> = [];

/// Overrides

    override function get_width():Float {
        if (contentDirty) computeContent();
        return super.get_width();
    }

    override function get_height():Float {
        if (contentDirty) computeContent();
        return super.get_height();
    }

/// Lifecycle

    public function new() {

        super();

        transparent = true;

    }

    override function destroy() {

        var layers = this.layers;
        if (layers != null) {
            layers = [].concat(layers);
            for (i in 0...layers.length) {
                var layer = layers.unsafeGet(i);
                layer.destroy();
            }
        }

        super.destroy();

    }

/// Display

    /**
     * Computes the tilemap's visual content based on its data.
     * This method:
     * - Sets the tilemap size from data dimensions
     * - Applies background color if specified
     * - Creates or updates layer visuals
     * - Removes unused layers
     */
    override function computeContent() {

        if (tilemapData == null) {
            width = 0;
            height = 0;
            transparent = true;
            color = Color.WHITE;
            contentDirty = false;
            return;
        }

        // Update size
        size(
            tilemapData.width,
            tilemapData.height
        );

        if (tilemapData.backgroundColor != AlphaColor.NONE && tilemapData.backgroundColor.alpha > 0) {
            transparent = false;
            alpha = tilemapData.backgroundColor.alphaFloat;
            color = tilemapData.backgroundColor.rgb;
        }
        else {
            transparent = true;
            color = Color.WHITE;
        }

        computeLayers();

        contentDirty = false;

    }

    /**
     * Creates, updates, or removes layer visuals to match the tilemap data.
     * Ensures each data layer has a corresponding visual layer and removes
     * any visual layers that no longer have data.
     *
     * Fires the `createLayer` event for newly created layers.
     */
    function computeLayers() {

        var usedLayers = 0;
        var tileScale = this.tileScale;

        for (l in 0...tilemapData.layers.length) {
            var layerData = tilemapData.layers.unsafeGet(l);
            var isNew = false;

            var layer:TilemapLayer = usedLayers < layers.length ? layers[usedLayers] : null;
            if (layer == null) {
                isNew = true;
                layer = new TilemapLayer();
                layer.tilemap = this;
                if (tileScale != -1) layer.tileScale = tileScale;
                layer.depthRange = 1;
                layers.push(layer);
                add(layer);
            }
            usedLayers++;

            if (layerData.explicitDepth != null) {
                layer.depth = layerData.explicitDepth;
            }
            else {
                layer.depth = l + 1;
            }
            layer.layerData = layerData;

            if (isNew)
                emitCreateLayer(this, layer);
        }

        // Remove unused layers
        while (usedLayers < layers.length) {
            var layer = layers.pop();
            layer.destroy();
        }

        // The layers are not the same, or do not have the same data
        collidableLayersDirty = true;

    }

/// Clip

    /**
     * Sets the tile clipping rectangle in a single call.
     * Tiles outside this rectangle are not rendered, improving
     * performance for large tilemaps where only a portion is visible.
     *
     * @param clipTilesX Starting X position in tiles (-1 to disable)
     * @param clipTilesY Starting Y position in tiles (-1 to disable)
     * @param clipTilesWidth Width in tiles (-1 to disable)
     * @param clipTilesHeight Height in tiles (-1 to disable)
     */
    public function clipTiles(clipTilesX, clipTilesY, clipTilesWidth, clipTilesHeight) {

        // The four values first, so that the layers are checked once, against the
        // final clip
        if (this.clipTilesX == clipTilesX && this.clipTilesY == clipTilesY
            && this.clipTilesWidth == clipTilesWidth && this.clipTilesHeight == clipTilesHeight) return;
        @:bypassAccessor this.clipTilesX = clipTilesX;
        @:bypassAccessor this.clipTilesY = clipTilesY;
        @:bypassAccessor this.clipTilesWidth = clipTilesWidth;
        @:bypassAccessor this.clipTilesHeight = clipTilesHeight;
        clipLayers();

    }

    /**
     * Lets each layer know that the clip changed: only the layers whose cells within
     * the clip change are built again.
     */
    function clipLayers():Void {

        for (i in 0...layers.length) {
            layers.unsafeGet(i).clipChanged();
        }

    }

/// Helpers

    /**
     * Retrieves a layer by its name as defined in the tilemap data.
     * Returns null if no layer with the given name exists.
     *
     * @param name The layer name to search for
     * @return The TilemapLayer visual, or null if not found
     */
    public function layer(name:String):TilemapLayer {

        if (contentDirty)
            computeContent();

        for (i in 0...layers.length) {
            var layer = layers.unsafeGet(i);
            var layerData = layer.layerData;
            if (layerData != null && layerData.name == name)
                return layer;
        }

        return null;

    }

/// Collisions

    /**
     * The names of the layers that collide: the only list that says so. A layer that
     * is not in it does not collide, whatever its data says.
     *
     * A listed layer whose data has collision shapes (`TilemapLayerData.collisionSource`)
     * collides by the shapes of its tiles (see `TileCollision`). A listed layer without
     * shapes collides by whole cells: each cell that is not empty.
     *
     * When the tilemap is given its data (`tilemapData`), the layers of that data that
     * have collision shapes are added to this list, in their order: those that say
     * `"collides": true` in a `.levels` file are in it once the level is loaded.
     *
     * Assigning this list replaces it: a game that assigns it decides alone what
     * collides, and the layers that were added from the data do not collide anymore
     * unless they are in the new list. To add a layer, give the list with one more name:
     *
     * ```haxe
     * tilemap.collidableLayers = tilemap.collidableLayers.original.concat(['platforms']);
     * ```
     *
     * Bodies collide with these layers with the arcade plugin. `solidAt()` and
     * `solidIn()` read them with or without it.
     */
    public var collidableLayers(default, set):ReadOnlyArray<String> = null;
    function set_collidableLayers(collidableLayers:ReadOnlyArray<String>):ReadOnlyArray<String> {
        if (this.collidableLayers == collidableLayers) return collidableLayers;
        this.collidableLayers = collidableLayers;
        collidableLayersDirty = true;
        return collidableLayers;
    }

    /**
     * The layers named in `collidableLayers`, in the order of that list. Null when
     * there is none. Computed when needed: see `collidableLayersDirty`.
     */
    public var computedCollidableLayers(default, null):ReadOnlyArray<TilemapLayer> = null;

    /**
     * Set when `computedCollidableLayers` is to be computed again: by the tilemap when
     * `collidableLayers`, its data or its layers change. To set after the
     * `collisionOrder` of a layer this tilemap already shows was changed.
     */
    public var collidableLayersDirty:Bool = false;

    /** Reused by `solidAt()` and `solidIn()`. */
    static var _solids:TilemapSolids = null;

    /** Adds to `collidableLayers` the layers of a data that have collision shapes. */
    function addCollidingLayers(tilemapData:TilemapData):Void {

        var dataLayers = tilemapData.layers;
        if (dataLayers == null) return;
        var names:Array<String> = null;
        for (i in 0...dataLayers.length) {
            var layerData = dataLayers[i];
            if (layerData == null || layerData.collisionSource == NONE) continue;
            var name = layerData.name;
            if (names != null ? names.contains(name) : (collidableLayers != null && collidableLayers.contains(name))) continue;
            if (names == null) names = collidableLayers != null ? collidableLayers.original.copy() : [];
            names.push(name);
        }
        if (names != null) collidableLayers = names;

    }

    /**
     * Finds the layers named in `collidableLayers`, and gives each layer its place
     * among the others for the shapes that are put one over the other
     * (`TilemapLayer.collisionOrder`).
     */
    @:allow(ceramic.ArcadeWorld)
    @:allow(ceramic.TilemapSolids)
    function computeCollidableLayers():Void {

        if (contentDirty)
            computeContent();

        var result:Array<TilemapLayer> = null;
        var len = layers.length;

        for (i in 0...len) {
            var layer = layers.unsafeGet(i);
            var layerData = layer.layerData;
            var order = layerData != null ? layerData.collisionOrder : -1;
            layer.collisionOrder = order >= 0 ? order : i;
        }

        #if plugin_arcade
        // Keep track of layers already collidable if needed
        if (destroyUnusedBodies) {
            for (i in 0...len) {
                var layer = layers.unsafeGet(i);
                if (layer.collidable) {
                    // Layer already collidable, keep it in array so that
                    // we clean it if not collidable anymore afterwards
                    _layers[i] = layer;
                    // Temporary mark layer as non collidable, if will be re-marked as collidable
                    // if still relevant in the next loop
                    layer.collidable = false;
                }
                else {
                    // No need to check this layer after as it was not collidable before
                    _layers[i] = null;
                }
            }
        }
        #end

        if (layers != null && layers.length > 0 && collidableLayers != null && collidableLayers.length > 0) {
            for (i in 0...collidableLayers.length) {
                var name = collidableLayers.unsafeGet(i);
                for (l in 0...layers.length) {
                    var layer = layers.unsafeGet(l);
                    var layerData = layer.layerData;
                    if (layerData != null && layerData.name == name) {
                        #if plugin_arcade
                        // Mark layer as collidable
                        layer.collidable = true;
                        #end
                        if (result == null) {
                            result = [];
                        }
                        result.push(layer);
                    }
                }
            }
        }

        #if plugin_arcade
        // Destroy arcade tiles on layers that are not collidable anymore, if any
        if (destroyUnusedBodies) {
            for (i in 0...len) {
                var layer = _layers.unsafeGet(i);
                if (layer != null && !layer.collidable) {
                    // Layer not collidable anymore, cleanup arcade tiles
                    layer.clearArcadeTiles();
                }
                _layers.unsafeSet(i, null);
            }
        }
        #end

        computedCollidableLayers = result;
        collidableLayersDirty = false;

    }

    /**
     * Whether something collides at a point, given in the coordinates of this tilemap,
     * in one of the layers of `collidableLayers`. In a layer that has collision shapes:
     * the point is in the shape of a tile (see `TileCollision`), and no tile of shape
     * `FREE` is drawn over it in a listed layer above. In a layer without shapes: the
     * point is in a cell that is not empty.
     *
     * @param ignoreTags The tiles that have one of these tags are left out, as if they
     *                   were not there (see `Tileset.tileTags`). Layers without shapes
     *                   have no tag
     */
    public function solidAt(x:Float, y:Float, ignoreTags:Int = 0):Bool {

        return solidInArea(x, y, 0, 0, ignoreTags, true);

    }

    /**
     * Whether something collides in a rectangle, given in the coordinates of this tilemap
     * (see `solidAt()`). What only touches an edge of the rectangle does not count.
     */
    public function solidIn(x:Float, y:Float, width:Float, height:Float, ignoreTags:Int = 0):Bool {

        return solidInArea(x, y, width, height, ignoreTags, false);

    }

    function solidInArea(x:Float, y:Float, width:Float, height:Float, ignoreTags:Int, point:Bool):Bool {

        if (tilemapData == null) return false;
        if (contentDirty) computeContent();
        if (collidableLayersDirty) computeCollidableLayers();

        var listed = this.computedCollidableLayers;
        if (listed == null) return false;

        var edge = point ? 0.0 : TilemapSolids.EDGE;
        for (i in 0...listed.length) {
            var layer = listed.unsafeGet(i);
            var layerData = layer.layerData;
            if (layerData == null) continue;

            if (layerData.collisionSource != NONE) {
                // The shapes of its tiles
                if (_solids == null) _solids = new TilemapSolids();
                var solids = _solids;
                solids.clear();
                var found = solids.add(layer, x, y, width, height, ignoreTags, point, true);
                solids.clear();
                if (found) return true;
                continue;
            }

            // Whole cells
            #if plugin_arcade
            var tiles = layer.checkCollisionWithComputedTiles ? layerData.computedTiles : layerData.tiles;
            var values = layer.checkCollisionValues;
            #else
            var tiles = layerData.tiles;
            var values:Array<Int> = null;
            #end
            if (tiles == null) continue;
            var tileWidth = layerData.tileWidth;
            var tileHeight = layerData.tileHeight;
            if (tileWidth <= 0 || tileHeight <= 0) continue;
            var offsetX = layerData.offsetX + layerData.x * tileWidth;
            var offsetY = layerData.offsetY + layerData.y * tileHeight;
            var minColumn = Math.floor((x + edge - offsetX) / tileWidth);
            var maxColumn = Math.floor((x + width - edge - offsetX) / tileWidth);
            var minRow = Math.floor((y + edge - offsetY) / tileHeight);
            var maxRow = Math.floor((y + height - edge - offsetY) / tileHeight);
            if (minColumn < 0) minColumn = 0;
            if (maxColumn >= layerData.columns) maxColumn = layerData.columns - 1;
            if (minRow < 0) minRow = 0;
            if (maxRow >= layerData.rows) maxRow = layerData.rows - 1;
            for (row in minRow...maxRow + 1) {
                for (column in minColumn...maxColumn + 1) {
                    var gid = tiles.unsafeGet(row * layerData.columns + column).gid;
                    if (values != null ? values.contains(gid) : gid > 0) return true;
                }
            }
        }

        return false;

    }

#if plugin_arcade

/// Arcade physics

    /**
     * Temporary array for tracking layers during collision updates.
     */
    @:plugin('arcade')
    static var _layers:Array<TilemapLayer> = [];

    /**
     * When true, physics bodies are destroyed for tiles that are no longer
     * in collidable layers. This frees memory but has a performance cost.
     *
     * When false, physics bodies are kept even when layers become non-collidable,
     * trading memory for performance.
     */
    @:plugin('arcade')
    public var destroyUnusedBodies(default, set):Bool = false;
    function set_destroyUnusedBodies(destroyUnusedBodies:Bool):Bool {
        if (this.destroyUnusedBodies != destroyUnusedBodies) {
            this.destroyUnusedBodies = destroyUnusedBodies;
            collidableLayersDirty = true;
        }
        return destroyUnusedBodies;
    }

    /**
     * Checks if there is a tile at the given world position.
     *
     * @param x World X coordinate to check
     * @param y World Y coordinate to check
     * @param layerName Optional layer name to check (checks all layers if null)
     * @param checkWithComputedTiles If true, checks computed tiles (after auto-tiling)
     *                               instead of raw tile data
     * @return true if at least one non-empty tile exists at the position
     */
    @:plugin('arcade')
    public function hasTileAtPosition(x:Float, y:Float, ?layerName:String, checkWithComputedTiles:Bool = false):Bool {

        var result:Bool = false;

        var tilemapData = this.tilemapData;
        if (tilemapData != null) {

            var layers = this.layers;
            if (layers != null) {
                for (i in 0...layers.length) {
                    var layer = layers.unsafeGet(i);
                    var layerData = layer.layerData;
                    if (layerData != null && (layerName == null || layerData.name == layerName)) {

                        var tileWidth = layerData.tileWidth;
                        var tileHeight = layerData.tileHeight;

                        var offsetX = layerData.offsetX + layerData.x * tileWidth;
                        var offsetY = layerData.offsetY + layerData.y * tileHeight;

                        var column = Math.floor((x - offsetX) / tileWidth);
                        var row = Math.floor((y - offsetY) / tileHeight);

                        if (column >= 0 && column < layerData.columns && row >= 0 && row < layerData.rows) {
                            var tile = checkWithComputedTiles ? layerData.computedTileByColumnAndRow(column, row) : layerData.tileByColumnAndRow(column, row);
                            var gid = tile.gid;
                            if (gid > 0) {
                                result = true;
                                break;
                            }
                        }
                    }
                }
            }
        }

        return result;

    }

    /**
     * Checks if collision should occur at the given world position.
     * Only checks layers marked as collidable.
     *
     * @param x World X coordinate to check
     * @param y World Y coordinate to check
     * @param direction Direction of movement to check collision for.
     *                  Used to determine which collision edges to check.
     * @param layerName Optional specific layer to check (checks all collidable layers if null)
     * @return true if collision should occur at this position
     */
    @:plugin('arcade')
    public function shouldCollideAtPosition(x:Float, y:Float, direction:arcade.Direction = NONE, ?layerName:String):Bool {

        var result:Bool = false;

        if (collidableLayersDirty)
            computeCollidableLayers();

        var tilemapData = this.tilemapData;
        if (tilemapData != null) {

            var computedCollidableLayers = this.computedCollidableLayers;
            if (computedCollidableLayers != null) {
                for (i in 0...computedCollidableLayers.length) {
                    var layer = computedCollidableLayers.unsafeGet(i);

                    var layerData = layer.layerData;
                    if (layerData != null && layerData.collisionSource != NONE) {
                        // A layer that has collision shapes: the shape of its tile at that point
                        if (layerName == null || layerData.name == layerName) {
                            var checkLayer:Bool = switch direction {
                                case NONE: layer.checkCollisionUp || layer.checkCollisionRight || layer.checkCollisionDown || layer.checkCollisionLeft;
                                case LEFT: layer.checkCollisionRight;
                                case RIGHT: layer.checkCollisionLeft;
                                case UP: layer.checkCollisionDown;
                                case DOWN: layer.checkCollisionUp;
                            }
                            if (checkLayer) {
                                if (_solids == null) _solids = new TilemapSolids();
                                _solids.clear();
                                var found = _solids.add(layer, x, y, 0, 0, 0, true, true);
                                _solids.clear();
                                if (found) {
                                    result = true;
                                    break;
                                }
                            }
                        }
                    }
                    else if (layerData != null && (layerName == null || layerData.name == layerName)) {

                        var tiles = layer.checkCollisionWithComputedTiles ? layerData.computedTiles : layerData.tiles;
                        if (tiles != null) {

                            var tileWidth = layerData.tileWidth;
                            var tileHeight = layerData.tileHeight;

                            var checkLayer:Bool = switch direction {
                                case NONE: layer.checkCollisionUp || layer.checkCollisionRight || layer.checkCollisionDown || layer.checkCollisionLeft;
                                case LEFT: layer.checkCollisionRight;
                                case RIGHT: layer.checkCollisionLeft;
                                case UP: layer.checkCollisionDown;
                                case DOWN: layer.checkCollisionUp;
                            }

                            if (checkLayer) {
                                var offsetX = layerData.offsetX + layerData.x * tileWidth;
                                var offsetY = layerData.offsetY + layerData.y * tileHeight;

                                var column = Math.floor((x - offsetX) / tileWidth);
                                var row = Math.floor((y - offsetY) / tileHeight);

                                if (column >= 0 && column < layerData.columns && row >= 0 && row < layerData.rows) {
                                    var tile = layer.checkCollisionWithComputedTiles ? layerData.computedTileByColumnAndRow(column, row) : layerData.tileByColumnAndRow(column, row);
                                    var gid = tile.gid;
                                    if (layer.checkCollisionValues != null) {
                                        if (layer.checkCollisionValues.contains(gid)) {
                                            result = true;
                                            break;
                                        }
                                    }
                                    else {
                                        if (gid > 0) {
                                            result = true;
                                            break;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        return result;

    }

#end

}

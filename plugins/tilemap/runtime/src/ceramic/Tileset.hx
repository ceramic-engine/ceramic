package ceramic;

import ceramic.Assert.assert;
import tracker.Model;

using ceramic.Extensions;

#if plugin_ldtk
import ceramic.LdtkData;
#end

/**
 * Represents a collection of tiles used by a tilemap.
 * 
 * A tileset contains the image data and metadata for tiles that can be placed in a tilemap.
 * Each tile is identified by a global ID (GID) that's unique across all tilesets in a tilemap.
 * Tilesets support various features including tile spacing, margins, and slope definitions for
 * physics interactions.
 * 
 * ## Features
 * 
 * - **Tile Organization**: Tiles arranged in a grid with configurable spacing and margins
 * - **Global IDs**: Each tile has a unique GID for referencing across layers
 * - **Slope Support**: Define collision slopes for individual tiles
 * - **Grid Orientation**: Support for orthogonal and isometric tile arrangements
 * - **Reactive Properties**: Extends Model for automatic change notifications
 * 
 * ## Usage Example
 * 
 * ```haxe
 * var tileset = new Tileset();
 * tileset.name = "terrain";
 * tileset.firstGid = 1;
 * tileset.tileSize(32, 32);
 * tileset.image = tilesetImage;
 * 
 * // Add a slope for tile index 5
 * tileset.slope(5, {
 *     index: 5,
 *     y0: 0.0,    // Left edge height (0 = bottom, 1 = top)
 *     y1: 0.5,    // Right edge height
 *     rotation: 0 // Optional rotation
 * });
 * ```
 * 
 * @see TilemapData
 * @see TilesetImage
 * @see TileSlope
 */
class Tileset extends Model {

    #if plugin_ldtk

    /**
     * Reference to the source LDtk tileset definition when this tileset was imported from LDtk.
     * Provides access to additional LDtk-specific metadata.
     */
    @:plugin('ldtk')
    @observe public var ldtkTileset:LdtkTilesetDefinition = null;

    #end

    #if plugin_levels

    /**
     * Reference to the tileset of a `.levels` file this tileset was generated from.
     */
    @:plugin('levels')
    @observe public var levelTileset:LevelTileset = null;

    #end

    /**
     * First global id. Maps to the first tile in this tileset.
     */
    @serialize public var firstGid:Int = 0;

    /**
     * The name of this tileset
     */
    @serialize public var name:String = null;

    /**
     * The (maximum) width of tiles in this tileset
     */
    @serialize public var tileWidth:Int = -1;

    /**
     * The (maximum) height of tiles in this tileset
     */
    @serialize public var tileHeight:Int = -1;

    /**
     * The spacing between tiles in this tileset
     */
    @serialize public var spacing:Int = 0;

    /**
     * The margin around the tiles in this tileset
     */
    @serialize public var margin:Int = 0;

    /**
     * The number of tiles in this tileset
     */
    @serialize public var tileCount:Int = 0;

    /**
     * The number of tile columns in this tileset
     */
    @serialize public var columns:Int = 0;

    /**
     * The number of tile rows in this tileset
     */
    @compute public function rows():Int {

        var result:Int = 0;

        var image = this.image;
        if (image != null) {
            var imageHeight = image.height;
            result = Math.floor((imageHeight - margin * 2 + spacing) / (tileHeight + spacing));
        }

        return result;

    }

    /**
     * The image used to display tiles in this tileset
     */
    @serialize public var image(default, set):TilesetImage = null;
    function set_image(image:TilesetImage):TilesetImage {
        if (image != this.image) {
            var prevImage = this.image;
            this.image = image;
            if (implicitImage && prevImage != null) {
                prevImage.destroy();
            }
            implicitImage = false;
        }
        return image;
    }

    /**
     * Orientation of the grid for the tiles in this tileset.
     * Only used in case of isometric orientation,
     * to determine how tile overlays for terrain an collision information are rendered.
     */
    @serialize public var gridOrientation:TilesetGridOrientation = ORTHOGONAL;

    /**
     * Width of a grid cell.
     * Only used in case of isometric orientation,
     * to determine how tile overlays for terrain an collision information are rendered.
     */
    @serialize public var gridCellWidth:Int = 0;

    /**
     * Height of a grid cell.
     * Only used in case of isometric orientation,
     * to determine how tile overlays for terrain an collision information are rendered.
     */
    @serialize public var gridCellHeight:Int = 0;

    /**
     * A mapping to access a given slope by it's tile index
     * without having to walk through the whole slope array
     */
    var slopesMapping:IntIntMap = null;

    /**
     * Internal: `true` if TilesetImage instance was created
     * implicitly from assigning a texture object.
     */
    var implicitImage:Bool = false;

    /**
     * The texture used to display tiles in this tileset.
     * This is a shorthand of `image.texture`
     */
    public var texture(get, set):Texture;
    inline function get_texture():Texture {
        return image != null ? unobservedImage.texture : null;
    }
    function set_texture(texture:Texture):Texture {
        if (texture != null) {
            if (unobservedImage == null || unobservedImage.texture != texture) {
                unobservedImage = new TilesetImage();
                implicitImage = true;
                unobservedImage.texture = texture;
            }
        }
        else {
            unobservedImage = null;
            implicitImage = false;
        }
        return texture;
    }

    /**
     * A shorthand to set `tileWidth` and `tileHeight`
     * @param tileWidth
     * @param tileHeight
     */
    public function tileSize(tileWidth:Int, tileHeight:Int):Void {
        this.tileWidth = tileWidth;
        this.tileHeight = tileHeight;
    }

    /**
     * Get the global id from the given column and row coordinates in the tileset.
     * @param column The column position in the tileset (0-based)
     * @param row The row position in the tileset (0-based)
     * @return The global tile ID at the specified position
     */
    public function gidAtPosition(column:Float, row:Float):Int {

        return Math.floor(firstGid + row * columns + column);

    }

    /**
     * Gets the column position of a tile within this tileset from its global ID.
     * @param gid The global tile ID
     * @return The column position (0-based) within the tileset
     */
    inline public function columnForGid(gid:Int):Int {

        return (gid - firstGid) % columns;

    }

    /**
     * Gets the row position of a tile within this tileset from its global ID.
     * @param gid The global tile ID
     * @return The row position (0-based) within the tileset
     */
    inline public function rowForGid(gid:Int):Int {

        return Math.floor((gid - firstGid) / columns);

    }

/// Slopes

    /**
     * Slopes in this tileset or null if there is no slope.
     */
    @serialize public var slopes(default, set):ReadOnlyArray<TileSlope> = null;
    function set_slopes(slopes:ReadOnlyArray<TileSlope>):ReadOnlyArray<TileSlope> {
        if (this.slopes != slopes) {
            this.slopes = slopes;
            slopesMapping = null; // Slope mapping needs to be rebuilt at next query
        }
        return slopes;
    }

    /**
     * Add a slope to this tileset.
     */
    public extern inline overload function slope(slope:TileSlope):Void {
        _setSlope(slope.index, slope);
    }

    /**
     * Assign a slope to a given tile index.
     */
    public extern inline overload function slope(index:Int, slope:TileSlope):Void {
        if (slope != null)
            _setSlope(index, slope);
        else
            _removeSlope(index);
    }

    /**
     * Get a slope from a tile index or assign a slope to a given tile index.
     */
    public extern inline overload function slope(index:Int):TileSlope {
        return _getSlope(index);
    }

    function _setSlope(index:Int, slope:TileSlope) {

        assert(index >= 0, 'Invalid slope index: $index');

        if (slope.index != index) {
            slope = {
                index: index,
                y0: slope.y0,
                y1: slope.y1,
                rotation: slope.rotation
            };
        }

        var arrayIndex = -1;

        if (slopesMapping == null) {
            _buildSlopesMapping();
        }

        arrayIndex = slopesMapping.get(index) - 1;

        if (arrayIndex == -1) {
            arrayIndex = slopes.length;

            var nPlus1 = arrayIndex + 1;
            slopesMapping.set(index, nPlus1);
        }

        slopes.original[arrayIndex] = slope;
        dirty = true;

    }

    function _buildSlopesMapping() {

        var slopes = this.slopes;

        if (slopes != null) {
            slopesMapping = new IntIntMap();
            for (i in 0...slopes.length) {
                var slope = slopes.unsafeGet(i);
                if (slope != null) {
                    var iPlus1 = i + 1;
                    slopesMapping.set(slope.index, iPlus1);
                }
            }
        }
        else {
            if (slopesMapping != null)
                slopesMapping = null;
        }

    }

    function _removeSlope(index:Int) {

        if (slopesMapping != null) {
            var arrayIndex = slopesMapping.get(index) - 1;
            if (arrayIndex != -1) {
                slopesMapping.remove(index);
                slopes.original.splice(arrayIndex, 1);
                dirty = true;
            }
        }

    }

    function _getSlope(tileIndex:Int):TileSlope {

        if (slopes == null)
            return null;

        if (slopesMapping == null)
            _buildSlopesMapping();

        var arrayIndex = slopesMapping.get(tileIndex) - 1;

        if (arrayIndex != -1) {
            return slopes.unsafeGet(arrayIndex);
        }

        return null;

    }

/// Collision shapes and tags

    /**
     * Changes each time a tileset is given other collision shapes or other tags:
     * what was computed from them is computed again when this number is not the same.
     */
    @:allow(ceramic)
    static var collisionsVersion:Int = 0;

    /**
     * The collision shape of each tile, by tile index (its gid minus `firstGid`), or null
     * when no tile has one. A tile past the end of the list has none.
     *
     * A layer whose `collisionSource` is `TILES` collides with these shapes. Give a new
     * list or call `setCollisionOfTile()` to change a shape: a list changed in place is not seen.
     */
    @serialize public var collisions(default, set):ReadOnlyArray<TileCollision> = null;
    function set_collisions(collisions:ReadOnlyArray<TileCollision>):ReadOnlyArray<TileCollision> {
        this.collisions = collisions;
        collisionsVersion++;
        return collisions;
    }

    /**
     * The tags of each tile, by tile index, as bits: what each bit means is up to what
     * fills this list (the levels plugin gives a bit to each tag of the tileset). Null
     * when no tile has a tag.
     *
     * A collision can leave out the tiles that have some of these bits: see
     * `Tilemap.solidAt()` and `ArcadeWorld.collideBodyVsTilemaps()`.
     */
    @serialize public var tileTags(default, set):ReadOnlyArray<Int> = null;
    function set_tileTags(tileTags:ReadOnlyArray<Int>):ReadOnlyArray<Int> {
        this.tileTags = tileTags;
        collisionsVersion++;
        return tileTags;
    }

    /** The collision shape of a tile, by tile index: `NONE` when it has none. */
    public function collisionOfTile(index:Int):TileCollision {

        final collisions = unobservedCollisions;
        return collisions != null && index >= 0 && index < collisions.length ? collisions.unsafeGet(index) : TileCollision.NONE;

    }

    /** Gives a tile its collision shape, by tile index. */
    public function setCollisionOfTile(index:Int, collision:TileCollision):Void {

        assert(index >= 0, 'Invalid tile index: $index');

        var list:Array<TileCollision> = unobservedCollisions != null ? unobservedCollisions.original : null;
        if (list == null) {
            if (collision == TileCollision.NONE) return;
            list = [];
        }
        while (list.length <= index) list.push(TileCollision.NONE);
        list[index] = collision;
        collisions = list;

    }

    /** The tags of a tile as bits, by tile index: 0 when it has none. */
    public function tagsOfTile(index:Int):Int {

        final tileTags = unobservedTileTags;
        return tileTags != null && index >= 0 && index < tileTags.length ? tileTags.unsafeGet(index) : 0;

    }

    /** Gives a tile its tags as bits, by tile index. */
    public function setTagsOfTile(index:Int, tags:Int):Void {

        assert(index >= 0, 'Invalid tile index: $index');

        var list:Array<Int> = unobservedTileTags != null ? unobservedTileTags.original : null;
        if (list == null) {
            if (tags == 0) return;
            list = [];
        }
        while (list.length <= index) list.push(0);
        list[index] = tags;
        tileTags = list;

    }

/// Lifecycle

    override function destroy() {

        // To unbind tileset image/texture events
        image = null;

        super.destroy();

    }

/// Print

    override function toString():String {

        return '' + {
            firstGid: firstGid,
            name: name,
            tileWidth: tileWidth,
            tileHeight: tileHeight,
            spacing: spacing,
            margin: margin,
            tileCount: tileCount,
            columns: columns,
            rows: rows,
            image: image,
            gridOrientation: gridOrientation,
            gridCellWidth: gridCellWidth,
            gridCellHeight: gridCellHeight,
            slopesMapping: slopesMapping,
            implicitImage: implicitImage,
            texture: texture,
            slopes: slopes,
            #if plugin_ldtk
            ldtkTileset: ldtkTileset,
            #end
            #if plugin_levels
            levelTileset: levelTileset,
            #end
        }

    }

}

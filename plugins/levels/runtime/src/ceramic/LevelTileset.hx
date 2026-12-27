package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * A tileset: a family of images that have the same size of tile (`images`).
 *
 * A tile is one number in its tileset: the image whose `firstId` is the
 * closest below it, and the tile of that image counted from there. Every
 * question about a tile is asked with that number: `imageOfTile()`,
 * `tileSourceX()`, `gidOfTile()`, `isTileOpaque()`.
 *
 * A tile can have a collision shape (`collisionOfTile()`, the `collisions`
 * of the file) and tags, the values of an enum of the project (`hasTag()`,
 * the `tagsEnum` and `tags` of the file). The Ceramic tilesets of the images
 * are given both (`applyToTilesets()`), which is what a tilemap collides with.
 *
 * What is said of the first image is also said here (`relPath`, `pxWid`,
 * `cWid`, `ceramicTileset`...): a tileset of one image is read as before
 * it had a list.
 */
class LevelTileset {

    /**
     * The `LevelDefinitions` object this tileset belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * The images of this tileset, in the order of the file
     */
    public var images:Array<LevelTilesetImage> = [];

    /**
     * The Ceramic tileset generated from the first image of this tileset
     * (each image has its own: see `LevelTilesetImage.ceramicTileset`)
     */
    public var ceramicTileset(get, never):Tileset;
    inline function get_ceramicTileset():Tileset return images.length > 0 ? images[0].ceramicTileset : null;

    /**
     * Grid-based height of the first image
     */
    public var cHei(get, never):Int;
    inline function get_cHei():Int return images.length > 0 ? images[0].cHei : 0;

    /**
     * Grid-based width of the first image
     */
    public var cWid(get, never):Int;
    inline function get_cWid():Int return images.length > 0 ? images[0].cWid : 0;

    /**
     * An array of custom tile metadata
     */
    public var customData:Array<LevelTileCustomData>;

    /**
     * If this value isn't `None`, then it means that this atlas uses an internal LDtk atlas image instead of a loaded one.
     */
    public var embedAtlas:LevelEmbedAtlas;

    /**
     * Tileset tags using Enum values specified by tagsSourceEnumId. This array contains 1 element per Enum value, which contains an array of all Tile IDs that are tagged with it.
     */
    public var enumTags:Array<LevelEnumTag>;

    /**
     * User defined unique name
     */
    public var name:String;

    /**
     * Distance in pixels from the borders of the first image
     */
    public var padding(get, never):Int;
    inline function get_padding():Int return images.length > 0 ? images[0].padding : 0;

    /**
     * Height in pixels of the first image
     */
    public var pxHei(get, never):Int;
    inline function get_pxHei():Int return images.length > 0 ? images[0].pxHei : 0;

    /**
     * Width in pixels of the first image
     */
    public var pxWid(get, never):Int;
    inline function get_pxWid():Int return images.length > 0 ? images[0].pxWid : 0;

    /**
     * Path to the source file of the first image, relative to the levels file.
     * It can be null if no image was provided, or when using an embed atlas.
     */
    public var relPath(get, never):String;
    inline function get_relPath():String return images.length > 0 ? images[0].relPath : null;

    /**
     * Space in pixels between all tiles of the first image
     */
    public var spacing(get, never):Int;
    inline function get_spacing():Int return images.length > 0 ? images[0].spacing : 0;

    /**
     * An array of user-defined tags to organize the Tilesets
     */
    public var tags:Array<String>;

    /**
     * Optional Enum definition UID used for this tileset meta-data
     */
    @:allow(ceramic)
    var tagsSourceEnumUid:Int;

    /**
     * The size of a tile in this tileset: the same in all its images
     */
    public var tileGridSize:Int;

    /**
     * The identifier of the definition in its file (`"def-0001"`): what
     * the levels and the other definitions designate it by.
     */
    public var id:String = null;

    /**
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

    /**
     * Array of colors (with alpha) for the tiles of the first image.
     */
    public var averageColors(get, never):Array<AlphaColor>;
    inline function get_averageColors():Array<AlphaColor> return images.length > 0 ? images[0].averageColors : null;

    /**
     * One char per tile of the first image from LDtk `cachedPixelData.opaqueTiles` (see `LevelTilesetImage.opaqueTiles`).
     */
    public var opaqueTiles(get, never):String;
    inline function get_opaqueTiles():String return images.length > 0 ? images[0].opaqueTiles : null;

    /**
     * Per tile of the first image, `true` when every pixel has alpha 0 (see `LevelTilesetImage.emptyTiles`).
     */
    public var emptyTiles(get, never):haxe.ds.Vector<Bool>;
    inline function get_emptyTiles():haxe.ds.Vector<Bool> return images.length > 0 ? images[0].emptyTiles : null;

    /**
     * Per tile of the first image, `true` when every pixel has alpha 255.
     */
    public var opaqueTilesFromPixels(get, never):haxe.ds.Vector<Bool>;
    inline function get_opaqueTilesFromPixels():haxe.ds.Vector<Bool> return images.length > 0 ? images[0].opaqueTilesFromPixels : null;

    /**
     * Set when the texture of the first image was deliberately not loaded (see `LevelTilesetImage.textureSkipped`).
     */
    public var textureSkipped(get, never):Bool;
    inline function get_textureSkipped():Bool return images.length > 0 ? images[0].textureSkipped : false;

    /**
     * Where the numbers of each image start in this tileset, lowest first, with the image
     * of each beside it: what finds the image of a tile. It holds the images of this tileset
     * and, for a file of before, those of the tilesets it draws with too (see `borrow()`).
     */
    var rangeFirstIds:Array<Int> = [];

    var rangeImages:Array<LevelTilesetImage> = [];

    /** The number the tiles of this tileset start at in the tilesets that draw with it (see `borrow()`). -1: not given yet. */
    var borrowedFirstId:Int = -1;

    /** The tilesets this one draws with (see `borrow()`). */
    var borrowed:Array<LevelTileset> = null;

    /**
     * The collision shape of each tile that has one, by the number of the tile: the
     * `collisions` of the file. Read it with `collisionOfTile()`, change it with
     * `setCollisionOfTile()`.
     */
    var collisions:haxe.ds.IntMap<TileCollision> = new haxe.ds.IntMap();

    var collisionCount:Int = 0;

    /** Whether a tile of this tileset has a collision shape. */
    public var hasCollisions(get, never):Bool;
    inline function get_hasCollisions():Bool return collisionCount > 0;

    /** The tags of each tile that has some, as bits (see `tagBit()`). Null: to compute from `enumTags`. */
    var tagBits:haxe.ds.IntMap<Int> = null;

    public function new(?defs:LevelDefinitions, ?node:LevelsJsonObject, ?reading:LevelsReading) {

        this.defs = defs;

        if (node != null && reading != null) {
            // A key for each shape, with the tiles that have it
            final shapes = reading.object(node.get('collisions'));
            if (shapes != null) {
                for (key in shapes.keys) {
                    final shape = TileCollision.fromString(key);
                    if (shape == TileCollision.NONE) {
                        if (key != 'None') log.warning('Tileset ${node.get('name')}: $key is not a collision shape');
                        continue;
                    }
                    for (tile in LevelsHelpers.toIntArray(shapes.get(key))) setCollisionOfTile(tile, shape);
                }
            }
            customData = [for (item in LevelsFormat.items(node.get('customData'))) new LevelTileCustomData(item)];
            // A picture of the app of LDtk: a levels file has none
            embedAtlas = LevelEmbedAtlas.fromString(null);
            enumTags = [for (item in LevelsFormat.items(node.get('tags'))) new LevelEnumTag(item)];
            name = node.get('name');
            tags = [];
            tagsSourceEnumUid = reading.uidOf('enum', reading.enumUids, node.get('tagsEnum'));
            tileGridSize = Std.int(node.get('tileSize'));
            id = node.get('id');
            uid = reading.tilesetUid(node.get('id'));
            // (a file of before, with its image at the root of the tileset, gives one image that starts at 0)
            for (item in reading.imagesOf(node)) addImage(new LevelTilesetImage(this, item, tileGridSize));
        }

    }

/// Images

    /**
     * Adds an image to this tileset. Its `firstId` says where its tiles start,
     * and must be set before: the next free range of `LevelsFormat.IMAGE_RANGE`
     * numbers is what an editor gives.
     */
    public function addImage(image:LevelTilesetImage):Void {

        image.tileset = this;
        images.push(image);
        addRange(image.firstId, image);

    }

    function addRange(firstId:Int, image:LevelTilesetImage):Void {

        var at = rangeFirstIds.length;
        while (at > 0 && rangeFirstIds[at - 1] > firstId) at--;
        rangeFirstIds.insert(at, firstId);
        rangeImages.insert(at, image);

    }

    /** The image of that file, or null. */
    public function image(relPath:String):LevelTilesetImage {

        for (i in 0...images.length) {
            if (images[i].relPath == relPath) return images[i];
        }
        return null;

    }

    /** The number after the last tile of the images of this tileset. */
    public function endOfTiles():Int {

        var end = 0;
        for (i in 0...images.length) {
            final image = images[i];
            if (image.firstId + image.tileCount > end) end = image.firstId + image.tileCount;
        }
        return end;

    }

    inline function rangeOfTile(tileId:Int):Int {

        var i = rangeFirstIds.length - 1;
        while (i >= 0 && rangeFirstIds[i] > tileId) i--;
        return i;

    }

    /** The image a tile is in, or null when its number is below every image. */
    public function imageOfTile(tileId:Int):LevelTilesetImage {

        final i = rangeOfTile(tileId);
        return i >= 0 ? rangeImages[i] : null;

    }

    /** The number of a tile in its image, counted from the first tile of the image. -1 when it is in none. */
    public function tileInImage(tileId:Int):Int {

        final i = rangeOfTile(tileId);
        return i >= 0 ? tileId - rangeFirstIds[i] : -1;

    }

    /** Where the tiles of an image start in this tileset: its `firstId` for an image of this tileset. -1 when its tiles are not of this tileset. */
    public function firstIdOfImage(image:LevelTilesetImage):Int {

        for (i in 0...rangeImages.length) {
            if (rangeImages[i] == image) return rangeFirstIds[i];
        }
        return -1;

    }

    /** Where a tile is in its image, in pixels. */
    public function tileSourceX(tileId:Int):Int {

        final i = rangeOfTile(tileId);
        return i >= 0 ? rangeImages[i].tileSourceX(tileId - rangeFirstIds[i]) : 0;

    }

    public function tileSourceY(tileId:Int):Int {

        final i = rangeOfTile(tileId);
        return i >= 0 ? rangeImages[i].tileSourceY(tileId - rangeFirstIds[i]) : 0;

    }

    /**
     * The gid of a tile: what a tile of a `Tilemap` holds. 0 (no tile) when the tile is in no
     * image, or before the Ceramic tilesets were made (see `LevelsParser.loadTilemaps()`).
     */
    public function gidOfTile(tileId:Int):Int {

        final i = rangeOfTile(tileId);
        if (i < 0) return 0;
        final tileset = rangeImages[i].ceramicTileset;
        return tileset != null ? tileset.firstGid + tileId - rangeFirstIds[i] : 0;

    }

    /** The tile of a gid, or -1 when the gid is not the one of a tile of an image of this tileset. */
    public function tileOfGid(gid:Int):Int {

        for (i in 0...images.length) {
            final image = images[i];
            final tileset = image.ceramicTileset;
            if (tileset != null && gid >= tileset.firstGid && gid < tileset.firstGid + image.tileCount)
                return image.firstId + gid - tileset.firstGid;
        }
        return -1;

    }

/// Files of before

    /**
     * Lets this tileset draw the tiles of another one, and gives the number they start at
     * here: the tile `n` of `other` is the tile `n` plus this number of this tileset.
     *
     * It is how a file written before a tileset had several images is read: a tile or a
     * group of rules that names another tileset than the one of its layer becomes a number
     * of the tileset of its layer. Nothing of it is written in a file, and the numbers are
     * above the ones of every tileset of the file. A tileset can borrow itself: its tiles
     * are then read at these numbers too.
     */
    public function borrow(other:LevelTileset):Int {

        final first = other.firstIdWhenBorrowed();
        if (borrowed == null) borrowed = [];
        if (borrowed.indexOf(other) == -1) {
            borrowed.push(other);
            for (i in 0...other.images.length) addRange(first + other.images[i].firstId, other.images[i]);
        }
        return first;

    }

    /** The number the tiles of this tileset start at in a tileset that borrows it: the same in all of them. */
    @:allow(ceramic)
    function firstIdWhenBorrowed():Int {

        if (borrowedFirstId >= 0) return borrowedFirstId;
        final range = LevelsFormat.IMAGE_RANGE;
        final own = Math.ceil((endOfTiles() + 1) / range) * range;
        if (defs == null || defs.tilesets == null) {
            // (alone: far above its own tiles)
            borrowedFirstId = own + range * 1000;
            return borrowedFirstId;
        }
        if (defs.nextBorrowedFirstId < 0) {
            var next = 0;
            for (i in 0...defs.tilesets.length) {
                final end = Math.ceil((defs.tilesets[i].endOfTiles() + 1) / range) * range;
                if (end > next) next = end;
            }
            defs.nextBorrowedFirstId = next;
        }
        borrowedFirstId = defs.nextBorrowedFirstId;
        defs.nextBorrowedFirstId += own;
        return borrowedFirstId;

    }

/// Collision shapes

    /** The collision shape of a tile: `NONE` when it has none. */
    public function collisionOfTile(tileId:Int):TileCollision {

        final shape = collisions.get(tileId);
        return shape != null ? shape : TileCollision.NONE;

    }

    /**
     * Gives a tile its collision shape. Call `applyToTilesets()` once the shapes are
     * changed, for the tilemaps of the levels to collide with them.
     */
    public function setCollisionOfTile(tileId:Int, shape:TileCollision):Void {

        if (collisions.exists(tileId)) collisionCount--;
        if (shape == TileCollision.NONE) {
            collisions.remove(tileId);
        }
        else {
            collisions.set(tileId, shape);
            collisionCount++;
        }

    }

/// Tags

    /**
     * Whether a tile has a tag: a value of the enum of the tags of this tileset, by its name.
     *
     * ```haxe
     * if (tileset.hasTag(tile, 'Low')) ...
     * ```
     *
     * Where it is asked for many tiles at each frame, ask for the bit of the tag
     * once (`tagBit()`) then use `hasTags()`.
     */
    public function hasTag(tileId:Int, tag:String):Bool {

        final bit = tagBit(tag);
        if (bit != 0) return (tagsOfTile(tileId) & bit) != 0;
        // A tag that has no bit: past the first 32, or no tile has it
        if (enumTags != null) {
            for (i in 0...enumTags.length) {
                final entry = enumTags[i];
                if (entry.enumValueId == tag) return entry.tileIds != null && entry.tileIds.indexOf(tileId) != -1;
            }
        }
        return false;

    }

    /**
     * The bit of a tag in what `tagsOfTile()` gives, or 0 when no tile has this tag.
     * Bits of several tags can be put together with `|`.
     *
     * The bit of a tag is its place in the `tags` of the file: ask for it by name when
     * the game starts, do not write the number in the code. Only the first 32 tags of a
     * tileset have a bit (`hasTag()` answers for the others too).
     */
    public function tagBit(tag:String):Int {

        if (enumTags != null) {
            final count = enumTags.length < 32 ? enumTags.length : 32;
            for (i in 0...count) {
                if (enumTags[i].enumValueId == tag) return 1 << i;
            }
        }
        return 0;

    }

    /** The tags of a tile, as bits (see `tagBit()`): 0 when it has none. */
    public function tagsOfTile(tileId:Int):Int {

        if (tagBits == null) computeTagBits();
        final bits = tagBits.get(tileId);
        return bits != null ? bits : 0;

    }

    /** Whether a tile has one of the tags given as bits (see `tagBit()`). */
    public inline function hasTags(tileId:Int, bits:Int):Bool {

        return (tagsOfTile(tileId) & bits) != 0;

    }

    /**
     * The tags of the tile of a gid, as bits: a gid is what a tile of a `Tilemap` holds
     * (`TilemapTile.gid`). 0 when the gid is not a tile of this tileset.
     */
    public function tagsOfGid(gid:Int):Int {

        final tileId = tileOfGid(gid);
        return tileId >= 0 ? tagsOfTile(tileId) : 0;

    }

    /**
     * To call after `enumTags` was changed: the tags of the tiles are computed again.
     * Call `applyToTilesets()` too for the tilemaps of the levels to see them.
     */
    public function tagsChanged():Void {

        tagBits = null;

    }

    function computeTagBits():Void {

        tagBits = new haxe.ds.IntMap();
        if (enumTags == null) return;
        final count = enumTags.length < 32 ? enumTags.length : 32;
        for (i in 0...count) {
            final ids = enumTags[i].tileIds;
            if (ids == null) continue;
            final bit = 1 << i;
            for (n in 0...ids.length) {
                final had = tagBits.get(ids[n]);
                tagBits.set(ids[n], had != null ? had | bit : bit);
            }
        }

    }

    /**
     * Gives the Ceramic tileset of each image the collision shapes and the tags of its
     * tiles (`Tileset.collisions`, `Tileset.tileTags`): what the layers of a tilemap
     * collide with. Done when the tilesets are made, and to call again after a shape
     * or a tag was changed.
     */
    public function applyToTilesets():Void {

        if (tagBits == null) computeTagBits();
        for (i in 0...images.length) {
            final image = images[i];
            final tileset = image.ceramicTileset;
            if (tileset == null) continue;
            final first = image.firstId;
            final count = image.tileCount;
            var shapes:Array<TileCollision> = null;
            for (tileId => shape in collisions) {
                if (tileId < first || tileId >= first + count || imageOfTile(tileId) != image) continue;
                if (shapes == null) shapes = [for (_ in 0...count) TileCollision.NONE];
                shapes[tileId - first] = shape;
            }
            var bits:Array<Int> = null;
            for (tileId => tags in tagBits) {
                if (tileId < first || tileId >= first + count || imageOfTile(tileId) != image) continue;
                if (bits == null) bits = [for (_ in 0...count) 0];
                bits[tileId - first] = tags;
            }
            tileset.collisions = shapes;
            tileset.tileTags = bits;
        }

    }

/// Tiles

    public function tileIdByCustomData(data:String):Int {

        if (this.customData != null) {
            for (i in 0...this.customData.length) {
                var aData = this.customData[i];
                if (aData.data == data) {
                    return aData.tileId;
                }
            }
        }

        return -1;

    }

    public function averageColor(tileId:Int):AlphaColor {

        final i = rangeOfTile(tileId);
        return i >= 0 ? rangeImages[i].averageColor(tileId - rangeFirstIds[i]) : AlphaColor.NONE;

    }

    /**
     * `true` when the tile has no visible pixel.
     * Only trusts pixels read from our own texture: LDtk's average color is too coarse
     * for this (a tile with a few faint pixels averages to zero). Unknown means `false`.
     */
    public function isTileEmpty(tileId:Int):Bool {

        final i = rangeOfTile(tileId);
        return i >= 0 && rangeImages[i].isTileEmpty(tileId - rangeFirstIds[i]);

    }

    /**
     * `true` when every pixel of the tile is opaque.
     * Pixels read from our texture first, then LDtk `opaqueTiles`, then the average color
     * as a last resort (its 4-bit alpha can hide a few fully transparent pixels).
     */
    public function isTileOpaque(tileId:Int):Bool {

        final i = rangeOfTile(tileId);
        return i >= 0 && rangeImages[i].isTileOpaque(tileId - rangeFirstIds[i]);

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTileset' + LevelsHelpers.objectToString({
                images: ''+images,
                embedAtlas: ''+embedAtlas,
                enumTags: ''+enumTags,
                name: ''+name,
                tags: ''+tags,
                tagsSourceEnumUid: ''+tagsSourceEnumUid,
                tileGridSize: ''+tileGridSize,
                uid: ''+uid
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

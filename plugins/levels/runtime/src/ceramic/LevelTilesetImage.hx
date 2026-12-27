package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;

/**
 * One of the images of a tileset (see `LevelTileset.images`).
 *
 * The tiles of an image are numbered from its `firstId` in its tileset,
 * row after row: the tile `firstId + 13` is the fourteenth of the image.
 */
class LevelTilesetImage {

    /**
     * The tileset this image is one of
     */
    public var tileset:LevelTileset;

    /**
     * The Ceramic tileset generated from this image: the one that holds its texture.
     * Its `firstGid` is the gid of the first tile of the image.
     */
    public var ceramicTileset:Tileset = null;

    /**
     * Path to the source file, relative to the levels file.
     * It can be null if no image was provided.
     */
    public var relPath:String;

    /**
     * The number of the first tile of the image in its tileset
     */
    public var firstId:Int = 0;

    /**
     * Image width in pixels
     */
    public var pxWid:Int = 0;

    /**
     * Image height in pixels
     */
    public var pxHei:Int = 0;

    /**
     * Space in pixels between all tiles
     */
    public var spacing:Int = 0;

    /**
     * Distance in pixels from image borders
     */
    public var padding:Int = 0;

    /**
     * Grid-based width: how many tiles the image has in a row
     */
    public var cWid:Int = 0;

    /**
     * Grid-based height
     */
    public var cHei:Int = 0;

    /**
     * How many tiles the image has
     */
    public var tileCount(get, never):Int;
    inline function get_tileCount():Int return cWid * cHei;

    /**
     * Array of colors (with alpha) for the tiles of this image.
     * Can be useful to know if a tile is opaque or not.
     */
    public var averageColors:Array<AlphaColor> = null;

    /**
     * One char per tile from LDtk `cachedPixelData.opaqueTiles`: '1' when every pixel is opaque.
     * Exact, unlike `averageColors` whose channels are quantized to 4 bits.
     */
    public var opaqueTiles:String = null;

    /**
     * Per tile, `true` when every pixel has alpha 0, read once from the loaded texture
     * (see `LevelsParser.computeTilesetsPixelData()`). `null` when this image has no
     * texture (skipped, or no file) or when the backend can't read pixels back.
     */
    public var emptyTiles:haxe.ds.Vector<Bool> = null;

    /**
     * Per tile, `true` when every pixel has alpha 255. Same lifecycle as `emptyTiles`.
     */
    public var opaqueTilesFromPixels:haxe.ds.Vector<Bool> = null;

    /**
     * Set when the texture of this image was deliberately not loaded (`skip` option,
     * or no texture loader), so that its absence is not reported as a load failure.
     */
    public var textureSkipped:Bool = false;

    public function new(?tileset:LevelTileset, ?node:LevelsJsonObject, tileSize:Int = 0) {

        this.tileset = tileset;

        if (node != null) {
            relPath = node.get('image');
            firstId = LevelsFormat.imageFirstId(node);
            pxWid = node.get('pxWid') != null ? Std.int(node.get('pxWid')) : 0;
            pxHei = node.get('pxHei') != null ? Std.int(node.get('pxHei')) : 0;
            spacing = node.get('spacing') != null ? Std.int(node.get('spacing')) : 0;
            padding = node.get('padding') != null ? Std.int(node.get('padding')) : 0;
            cWid = LevelsFormat.imageCols(node, tileSize);
            cHei = LevelsFormat.imageRows(node, tileSize);
        }

    }

    /** Where a tile of this image is in it, in pixels: `tile` is counted from the first tile of the image. */
    public function tileSourceX(tile:Int):Int {

        final cx = cWid > 0 ? tile - cWid * Std.int(tile / cWid) : 0;
        return padding + cx * (tileset.tileGridSize + spacing);

    }

    public function tileSourceY(tile:Int):Int {

        final cy = cWid > 0 ? Std.int(tile / cWid) : 0;
        return padding + cy * (tileset.tileGridSize + spacing);

    }

    /**
     * `true` when the tile has no visible pixel (`tile` is counted from the first tile of the image).
     * Only trusts pixels read from our own texture: LDtk's average color is too coarse
     * for this (a tile with a few faint pixels averages to zero). Unknown means `false`.
     */
    inline public function isTileEmpty(tile:Int):Bool {

        final v = emptyTiles;
        return v != null && tile >= 0 && tile < v.length && v[tile];

    }

    /**
     * `true` when every pixel of the tile is opaque.
     * Pixels read from our texture first, then LDtk `opaqueTiles`, then the average color
     * as a last resort (its 4-bit alpha can hide a few fully transparent pixels).
     */
    inline public function isTileOpaque(tile:Int):Bool {

        final v = opaqueTilesFromPixels;
        if (v != null)
            return tile >= 0 && tile < v.length && v[tile];
        if (opaqueTiles != null)
            return tile >= 0 && tile < opaqueTiles.length && opaqueTiles.charCodeAt(tile) == '1'.code;
        final c = averageColor(tile);
        return c != AlphaColor.NONE && c.alpha == 0xFF;

    }

    inline public function averageColor(tile:Int):AlphaColor {

        return averageColors != null && tile >= 0 && averageColors.length > tile ? averageColors[tile] : AlphaColor.NONE;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTilesetImage' + LevelsHelpers.objectToString({
                relPath: ''+relPath,
                firstId: ''+firstId,
                pxWid: ''+pxWid,
                pxHei: ''+pxHei,
                spacing: ''+spacing,
                padding: ''+padding,
                cWid: ''+cWid,
                cHei: ''+cHei
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

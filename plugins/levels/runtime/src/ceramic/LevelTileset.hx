package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelTileset {

    /**
     * The `LevelDefinitions` object this tileset belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * The Ceramic tileset generated from this tileset
     */
    public var ceramicTileset:Tileset = null;

    /**
     * Grid-based height
     */
    public var cHei:Int;

    /**
     * Grid-based width
     */
    public var cWid:Int;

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
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * Distance in pixels from image borders
     */
    public var padding:Int;

    /**
     * Image height in pixels
     */
    public var pxHei:Int;

    /**
     * Image width in pixels
     */
    public var pxWid:Int;

    /**
     * Path to the source file, relative to the current project JSON file
     * It can be null if no image was provided, or when using an embed atlas.
     */
    public var relPath:String;

    /**
     * Space in pixels between all tiles
     */
    public var spacing:Int;

    /**
     * An array of user-defined tags to organize the Tilesets
     */
    public var tags:Array<String>;

    /**
     * Optional Enum definition UID used for this tileset meta-data
     */
    public var tagsSourceEnumUid:Int;

    /**
     * The size of a tile in this tileset
     */
    public var tileGridSize:Int;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * Array of colors (with alpha) for this tileset tiles.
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
     * (see `LevelsParser.computeTilesetsPixelData()`). `null` when this tileset has no
     * texture (skipped, or no image) or when the backend can't read pixels back.
     */
    public var emptyTiles:haxe.ds.Vector<Bool> = null;

    /**
     * Per tile, `true` when every pixel has alpha 255. Same lifecycle as `emptyTiles`.
     */
    public var opaqueTilesFromPixels:haxe.ds.Vector<Bool> = null;

    /**
     * Set when the texture of this tileset was deliberately not loaded (`skip` option,
     * or no texture loader), so that its absence is not reported as a load failure.
     */
    public var textureSkipped:Bool = false;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            cHei = Std.int(json.get('__cHei'));
            cWid = Std.int(json.get('__cWid'));

            var customDataJson:Array<Dynamic> = json.get('customData');
            customData = customDataJson != null ? [for (i in 0...customDataJson.length) {
                new LevelTileCustomData(customDataJson[i]);
            }] : [];

            embedAtlas = LevelEmbedAtlas.fromString(json.get('embedAtlas'));

            var enumTagsJson:Array<Dynamic> = json.get('enumTags');
            enumTags = enumTagsJson != null ? [for (i in 0...enumTagsJson.length) {
                new LevelEnumTag(enumTagsJson[i]);
            }] : [];

            identifier = json.get('identifier');
            padding = Std.int(json.get('padding'));
            pxHei = Std.int(json.get('pxHei'));
            pxWid = Std.int(json.get('pxWid'));
            relPath = json.get('relPath');
            spacing = Std.int(json.get('spacing'));
            tags = LevelsHelpers.toStringArray(json.get('tags'));
            tagsSourceEnumUid = json.get('tagsSourceEnumUid') != null ? Std.int(json.get('tagsSourceEnumUid')) : -1;
            tileGridSize = Std.int(json.get('tileGridSize'));
            uid = Std.int(json.get('uid'));

            if (json.get('cachedPixelData') != null) {
                var cachedPixelDataJson:DynamicAccess<Dynamic> = json.get('cachedPixelData');
                if (cachedPixelDataJson.get('averageColors') != null) {
                    var averageColorsStr:String = cachedPixelDataJson.get('averageColors');
                    var c:Int = 0;
                    var len:Int = averageColorsStr.length;
                    averageColors = [];
                    while (c < len) {

                        var a = LevelsHelpers.colorValueFromCharCode(averageColorsStr.charCodeAt(c));
                        c++;
                        var r = LevelsHelpers.colorValueFromCharCode(averageColorsStr.charCodeAt(c));
                        c++;
                        var g = LevelsHelpers.colorValueFromCharCode(averageColorsStr.charCodeAt(c));
                        c++;
                        var b = LevelsHelpers.colorValueFromCharCode(averageColorsStr.charCodeAt(c));
                        c++;

                        var color = AlphaColor.fromRGBA(r, g, b, a);
                        averageColors.push(color);
                    }
                }
                if (cachedPixelDataJson.get('opaqueTiles') != null) {
                    opaqueTiles = cachedPixelDataJson.get('opaqueTiles');
                }
            }
        }

    }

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

    inline public function averageColor(tileId:Int):AlphaColor {

        return averageColors != null && averageColors.length > tileId ? averageColors[tileId] : AlphaColor.NONE;

    }

    /**
     * `true` when the tile has no visible pixel.
     * Only trusts pixels read from our own texture: LDtk's average color is too coarse
     * for this (a tile with a few faint pixels averages to zero). Unknown means `false`.
     */
    inline public function isTileEmpty(tileId:Int):Bool {

        final v = emptyTiles;
        return v != null && tileId >= 0 && tileId < v.length && v[tileId];

    }

    /**
     * `true` when every pixel of the tile is opaque.
     * Pixels read from our texture first, then LDtk `opaqueTiles`, then the average color
     * as a last resort (its 4-bit alpha can hide a few fully transparent pixels).
     */
    inline public function isTileOpaque(tileId:Int):Bool {

        final v = opaqueTilesFromPixels;
        if (v != null)
            return tileId >= 0 && tileId < v.length && v[tileId];
        if (opaqueTiles != null)
            return tileId >= 0 && tileId < opaqueTiles.length && opaqueTiles.charCodeAt(tileId) == '1'.code;
        final c = averageColor(tileId);
        return c != AlphaColor.NONE && c.alpha == 0xFF;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTileset' + LevelsHelpers.objectToString({
                cHei: ''+cHei,
                cWid: ''+cWid,
                embedAtlas: ''+embedAtlas,
                enumTags: ''+enumTags,
                identifier: ''+identifier,
                padding: ''+padding,
                pxHei: ''+pxHei,
                pxWid: ''+pxWid,
                relPath: ''+relPath,
                spacing: ''+spacing,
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

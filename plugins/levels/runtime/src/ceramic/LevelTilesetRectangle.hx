package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * This object represents a custom sub rectangle in a Tileset image.
 */
class LevelTilesetRectangle {

    /**
     * The related tileset
     */
    public var tileset:LevelTileset = null;

    /**
     * The image of the tileset the rectangle is in: the first one when the rectangle names none
     */
    public var image:LevelTilesetImage = null;

    /**
     * The texture of the image the rectangle is in, or null when it is not loaded
     */
    public var texture(get, never):Texture;
    function get_texture():Texture {
        var ceramicTileset = image != null ? image.ceramicTileset : (tileset != null ? tileset.ceramicTileset : null);
        return ceramicTileset != null ? ceramicTileset.texture : null;
    }

    /**
     * X pixels coordinate of the top-left corner in the Tileset image
     */
    public var x:Int;

    /**
     * Y pixels coordinate of the top-left corner in the Tileset image
     */
    public var y:Int;

    /**
     * Width in pixels
     */
    public var w:Int;

    /**
     * Height in pixels
     */
    public var h:Int;

    /**
     * Get a Ceramic texture tile from this tileset rectangle.
     */
    public var ceramicTile(get, null):TextureTile;
    function get_ceramicTile():TextureTile {
        if (this.ceramicTile == null && tileset != null && (image != null ? image.ceramicTileset : tileset.ceramicTileset) != null) {
            this.ceramicTile = {
                texture: texture,
                frameX: x, frameY: y,
                frameWidth: w, frameHeight: h
            };
        }
        return this.ceramicTile;
    }

    public function new() {}

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTilesetRectangle' + LevelsHelpers.objectToString({
                tileset: ''+tileset,
                image: image != null ? ''+image.relPath : 'null',
                x: ''+x,
                y: ''+y,
                w: ''+w,
                h: ''+h
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }
    }

}

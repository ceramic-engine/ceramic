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
        if (this.ceramicTile == null && tileset != null && tileset.ceramicTileset != null) {
            this.ceramicTile = {
                texture: tileset.ceramicTileset.texture,
                frameX: x, frameY: y,
                frameWidth: w, frameHeight: h
            };
        }
        return this.ceramicTile;
    }

    public function new(?levelsData:Levels, ?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            if (levelsData != null) {
                tileset = levelsData.findTilesetDef(Std.int(json.get('tilesetUid')));
            }
            x = json.get('x');
            y = json.get('y');
            w = json.get('w');
            h = json.get('h');
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTilesetRectangle' + LevelsHelpers.objectToString({
                tileset: ''+tileset,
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

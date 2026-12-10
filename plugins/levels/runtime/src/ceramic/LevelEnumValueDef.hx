package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelEnumValueDef {

    /**
     * The `LevelDefinitions` object this enum value def belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * An array of 4 Int values that refers to the tile in the tileset image: `[ x, y, width, height ]` (can be `null`)
     */
    public var tileSrcRect:Array<Int>;

    /**
     * Optional color
     */
    public var color:Color;

    /**
     * Enum value
     */
    public var id:String;

    /**
     * The optional ID of the tile
     */
    public var tileId:Null<Int>;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            tileSrcRect = json.get('__tileSrcRect') != null ? LevelsHelpers.toIntArray(json.get('__tileSrcRect')) : null;
            color = Std.int(json.get('color'));
            id = json.get('id');
            tileId = json.get('tileId') != null ? json.get('tileId') : -1;
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEnumValueDef' + LevelsHelpers.objectToString({
                tileSrcRect: ''+tileSrcRect,
                color: ''+color,
                id: ''+id,
                tileId: ''+tileId
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

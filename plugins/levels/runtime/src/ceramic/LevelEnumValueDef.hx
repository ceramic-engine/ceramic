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
    public var name:String;

    /**
     * The optional ID of the tile
     */
    public var tileId:Null<Int>;

    public function new(?defs:LevelDefinitions, ?entry:Dynamic, ?reading:LevelsReading) {

        this.defs = defs;

        if (entry != null && reading != null) {
            // A value of an enum of a schema: its name, or an object that has it with what the editor shows it with
            final asObject = reading.object(entry);
            final editor = asObject != null ? reading.object(asObject.get('editor')) : null;
            final given:Null<Int> = editor != null && editor.get('color') != null ? reading.colorToInt(editor.get('color')) : null;
            tileSrcRect = null;
            color = given != null ? given : -1;
            name = asObject != null ? asObject.get('name') : entry;
            tileId = -1;
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEnumValueDef' + LevelsHelpers.objectToString({
                tileSrcRect: ''+tileSrcRect,
                color: ''+color,
                name: ''+name,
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

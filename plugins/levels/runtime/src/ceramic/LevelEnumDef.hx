package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelEnumDef {

    /**
     * The `LevelDefinitions` object this enum def belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * Relative path to the external file providing this Enum (can be `null`)
     */
    public var externalRelPath:String;

    /**
     * Tileset UID if provided
     */
    @:allow(ceramic)
    var iconTilesetUid:Int;

    /**
     * User defined unique name
     */
    public var name:String;

    /**
     * An array of user-defined tags to organize the Enums
     */
    public var tags:Array<String>;

    /**
     * Unique Int name
     */
    @:allow(ceramic)
    var uid:Int;

    /**
     * All possible enum values, with their optional Tile infos.
     */
    public var values:Array<LevelEnumValueDef>;

    public function new(?defs:LevelDefinitions, ?name:String, ?reading:LevelsReading) {

        this.defs = defs;

        if (name != null && reading != null) {
            final node:Dynamic = reading.enumNodes.get(name);
            final editor = (node is LevelsJsonObject) ? reading.object((node : LevelsJsonObject).get('editor')) : null;
            externalRelPath = null;
            iconTilesetUid = reading.tilesetUid(editor != null ? editor.get('tileset') : null);
            this.name = name;
            tags = [];
            uid = reading.enumUids.get(name);
            values = [for (entry in reading.enumEntries(name)) new LevelEnumValueDef(defs, entry, reading)];
        }

    }

    /** The value of that name, or null. */
    public function value(name:String):LevelEnumValueDef {

        if (this.values != null) {
            for (i in 0...this.values.length) {
                var value = this.values[i];
                if (value.name == name) {
                    return value;
                }
            }
        }

        return null;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEnumDef' + LevelsHelpers.objectToString({
                externalRelPath: ''+externalRelPath,
                iconTilesetUid: ''+iconTilesetUid,
                name: ''+name,
                tags: ''+tags,
                uid: ''+uid,
                values: ''+values
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

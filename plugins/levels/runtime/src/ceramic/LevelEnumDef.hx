package ceramic;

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
    public var iconTilesetUid:Int;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * An array of user-defined tags to organize the Enums
     */
    public var tags:Array<String>;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * All possible enum values, with their optional Tile infos.
     */
    public var values:Array<LevelEnumValueDef>;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            externalRelPath = json.get('externalRelPath');
            iconTilesetUid = json.get('iconTilesetUid') != null ? Std.int(json.get('iconTilesetUid')) : -1;
            identifier = json.get('identifier');
            tags = LevelsHelpers.toStringArray(json.get('tags'));
            uid = Std.int(json.get('uid'));

            var valuesJson:Array<Dynamic> = json.get('values');
            values = valuesJson != null ? [for (i in 0...valuesJson.length) {
                new LevelEnumValueDef(defs, valuesJson[i]);
            }] : [];
        }

    }

    public function value(id:String):LevelEnumValueDef {

        if (this.values != null) {
            for (i in 0...this.values.length) {
                var value = this.values[i];
                if (value.id == id) {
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
                identifier: ''+identifier,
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

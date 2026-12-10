package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelFieldDef {

    /**
     * The `LevelDefinitions` object this field def belongs to
     */
    public var defs:LevelDefinitions;

    /**
     * Human readable value type. Possible values: `Int, Float, String, Bool, Color, ExternEnum.XXX, LocalEnum.XXX, Point, FilePath`
     */
    public var type:String;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * Unique Int identifier
     */
    public var uid:Int;

    /**
     * `true` if the value is an array of multiple values
     */
    public var isArray:Bool;

    public function new(?defs:LevelDefinitions, ?json:DynamicAccess<Dynamic>) {

        this.defs = defs;

        if (json != null) {
            type = json.get('__type');
            identifier = json.get('identifier');
            uid = Std.int(json.get('uid'));
            isArray = json.get('isArray');
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelFieldDef' + LevelsHelpers.objectToString({
                type: ''+type,
                identifier: ''+identifier,
                uid: ''+uid,
                isArray: ''+isArray
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

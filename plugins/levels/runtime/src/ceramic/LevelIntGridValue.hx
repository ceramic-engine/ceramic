package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelIntGridValue {

    /**
     * Color
     */
    public var color:Color;

    /**
     * User defined unique identifier
     */
    public var identifier:String;

    /**
     * The IntGrid value itself
     */
    public var value:Int;

    /**
     * Parent group identifier (0 if none)
     */
    public var groupUid:Int = 0;

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            color = Color.fromString(json.get('color'));
            identifier = json.get('identifier');
            value = Std.int(json.get('value'));
            groupUid = json.get('groupUid') != null ? Std.int(json.get('groupUid')) : 0;
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelIntGridValue' + LevelsHelpers.objectToString({
                color: ''+color,
                identifier: ''+identifier,
                value: ''+value,
                groupUid: ''+groupUid
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

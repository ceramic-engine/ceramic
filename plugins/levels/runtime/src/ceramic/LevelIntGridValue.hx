package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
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

    public function new(?node:LevelsJsonObject) {

        if (node != null) {
            color = Color.fromString(node.get('color'));
            identifier = node.get('identifier');
            value = Std.int(node.get('value'));
            groupUid = node.get('groupUid') != null ? Std.int(node.get('groupUid')) : 0;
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

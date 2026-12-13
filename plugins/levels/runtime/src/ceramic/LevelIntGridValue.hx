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
     * User defined unique name
     */
    public var name:String;

    /**
     * The IntGrid value itself
     */
    public var value:Int;

    /**
     * Parent group name (0 if none)
     */
    @:allow(ceramic)
    var groupUid:Int = 0;

    public function new(?node:LevelsJsonObject) {

        if (node != null) {
            color = Color.fromString(node.get('color'));
            name = node.get('name');
            value = Std.int(node.get('value'));
            groupUid = node.get('groupUid') != null ? Std.int(node.get('groupUid')) : 0;
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelIntGridValue' + LevelsHelpers.objectToString({
                color: ''+color,
                name: ''+name,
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

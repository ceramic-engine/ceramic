package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelEnumTag {

    public var enumValueId:String;

    public var tileIds:Array<Int>;

    public function new(?node:LevelsJsonObject) {

        if (node != null) {
            enumValueId = node.get('enumValueId');
            tileIds = LevelsHelpers.toIntArray(node.get('tileIds'));
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelEnumTag' + LevelsHelpers.objectToString({
                enumValueId: ''+enumValueId,
                tileIds: ''+tileIds
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

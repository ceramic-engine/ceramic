package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelTileCustomData {

    public var data:String;

    public var tileId:Int;

    public function new(?node:LevelsJsonObject) {

        if (node != null) {
            data = node.get('data');
            tileId = Std.int(node.get('tileId'));
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelTileCustomData' + LevelsHelpers.objectToString({
                data: ''+data,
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

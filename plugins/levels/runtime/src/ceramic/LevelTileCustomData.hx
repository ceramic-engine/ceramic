package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelTileCustomData {

    public var data:String;

    public var tileId:Int;

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            data = json.get('data');
            tileId = Std.int(json.get('tileId'));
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

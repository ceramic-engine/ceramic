package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

class LevelNeighbour {

    /**
     * The level location (North, South, West, East).
     */
    public var dir:LevelLocation;

    /**
     * Neighbour Instance Identifier
     */
    public var levelIid:String;

    public function new(?json:DynamicAccess<Dynamic>) {

        if (json != null) {
            dir = LevelLocation.fromString(json.get('dir'));
            levelIid = json.get('levelIid');
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelNeighbour' + LevelsHelpers.objectToString({
                dir: ''+dir,
                levelIid: ''+levelIid
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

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
    public var levelId:String;

    public function new(?dir:String, ?levelId:String) {

        if (dir != null) this.dir = LevelLocation.fromString(dir);
        this.levelId = levelId;

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelNeighbour' + LevelsHelpers.objectToString({
                dir: ''+dir,
                levelId: ''+levelId
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

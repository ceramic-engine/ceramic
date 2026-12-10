package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelTileMode(Int) from Int to Int {

    /**
     * Single tile mode - uses only one tile ID from the tileIds array
     */
    var Single = 1;

    /**
     * Stamp mode - uses multiple tile IDs from the tileIds array to create a pattern or group
     */
    var Stamp = 2;

    public static function fromString(str:String):LevelTileMode {

        return switch str {
            case 'Single': Single;
            case 'Stamp': Stamp;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelTileMode = this;
        return 'LevelTileMode.' + switch value {
            case Single: 'Single';
            case Stamp: 'Stamp';
            case _: '_';
        }

    }

}

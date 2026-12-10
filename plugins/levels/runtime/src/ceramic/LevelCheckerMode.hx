package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelCheckerMode(Int) from Int to Int {

    /**
     * No checker pattern applied to auto layer rule tiles
     */
    var None = 0;

    /**
     * Horizontal checker pattern for alternating tiles in auto layer rules
     */
    var Horizontal = 1;

    /**
     * Vertical checker pattern for alternating tiles in auto layer rules
     */
    var Vertical = 2;

    public static function fromString(str:String):LevelCheckerMode {

        return switch str {
            case 'None': None;
            case 'Horizontal': Horizontal;
            case 'Vertical': Vertical;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelCheckerMode = this;
        return 'LevelCheckerMode.' + switch value {
            case None: 'None';
            case Horizontal: 'Horizontal';
            case Vertical: 'Vertical';
            case _: '_';
        }

    }

}

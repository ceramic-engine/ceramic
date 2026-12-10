package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelLocation(Int) from Int to Int {

    /**
     * Level is located to the north (above) of another level
     */
    var North = 1;

    /**
     * Level is located to the west (left) of another level
     */
    var West = 2;

    /**
     * Level is located to the south (below) of another level
     */
    var South = 3;

    /**
     * Level is located to the east (right) of another level
     */
    var East = 4;

    /**
     * Level is located to the northeast (upper-right) of another level
     */
    var NorthEast = 5;

    /**
     * Level is located to the northwest (upper-left) of another level
     */
    var NorthWest = 6;

    /**
     * Level is located to the southeast (lower-right) of another level
     */
    var SouthEast = 7;

    /**
     * Level is located to the southwest (lower-left) of another level
     */
    var SouthWest = 8;

    public static function fromString(str:String):LevelLocation {

        return switch str {
            case 'North' | 'n': North;
            case 'ne': NorthEast;
            case 'nw': NorthWest;
            case 'West' | 'w': West;
            case 'South' | 's': South;
            case 'se': SouthEast;
            case 'sw': SouthWest;
            case 'East' | 'e': East;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelLocation = this;
        return 'LevelLocation.' + switch value {
            case North: 'North';
            case West: 'West';
            case South: 'South';
            case East: 'East';
            case _: '_';
        }

    }

}

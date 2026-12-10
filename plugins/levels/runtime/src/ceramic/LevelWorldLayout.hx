package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelWorldLayout(Int) from Int to Int {

    /**
     * No specific world layout - levels are not arranged in any particular structure
     */
    var None = 0;

    /**
     * Free positioning - levels can be placed freely in 2D space without constraints
     */
    var Free = 1;

    /**
     * Grid-based layout similar to Metroidvania games - levels snap to a grid for interconnected world structure
     */
    var GridVania = 2;

    /**
     * Linear horizontal layout - levels are arranged in a single row from left to right
     */
    var LinearHorizontal = 3;

    /**
     * Linear vertical layout - levels are arranged in a single column from top to bottom
     */
    var LinearVertical = 4;

    public static function fromString(str:String):LevelWorldLayout {

        return switch str {
            case 'None': None;
            case 'Free': Free;
            case 'GridVania': GridVania;
            case 'LinearHorizontal': LinearHorizontal;
            case 'LinearVertical': LinearVertical;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelWorldLayout = this;
        return 'LevelWorldLayout.' + switch value {
            case None: 'None';
            case Free: 'Free';
            case GridVania: 'GridVania';
            case LinearHorizontal: 'LinearHorizontal';
            case LinearVertical: 'LinearVertical';
            case _: '_';
        }

    }

}

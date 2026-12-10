package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelRenderMode(Int) from Int to Int {

    /**
     * Entity is rendered as a filled rectangle
     */
    var Rectangle = 1;

    /**
     * Entity is rendered as a filled ellipse/circle
     */
    var Ellipse = 2;

    /**
     * Entity is rendered using a tile/sprite from a tileset
     */
    var Tile = 3;

    /**
     * Entity is rendered as a cross/plus sign shape for debugging or placeholder purposes
     */
    var Cross = 4;

    public static function fromString(str:String):LevelRenderMode {

        return switch str {
            case 'Rectangle': Rectangle;
            case 'Ellipse': Ellipse;
            case 'Tile': Tile;
            case 'Cross': Cross;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelRenderMode = this;
        return 'LevelTileRenderMode.' + switch value {
            case Rectangle: 'Rectangle';
            case Ellipse: 'Ellipse';
            case Tile: 'Tile';
            case Cross: 'Cross';
            case _: '_';
        }

    }

}

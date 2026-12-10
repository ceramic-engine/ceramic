package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelTileRenderMode(Int) from Int to Int {

    /**
     * Tile is scaled proportionally to cover the entire entity bounds, potentially cropping parts that extend beyond
     */
    var Cover = 1;

    /**
     * Tile is scaled proportionally to fit entirely within the entity bounds, potentially leaving empty space
     */
    var FitInside = 2;

    /**
     * Tile is repeated/tiled to fill the entity bounds at its original size
     */
    var Repeat = 3;

    /**
     * Tile is stretched non-proportionally to exactly fill the entity bounds, potentially distorting the image
     */
    var Stretch = 4;

    /**
     * Tile is displayed at its original size, cropped to fit within the entity bounds
     */
    var FullSizeCropped = 5;

    /**
     * Tile is displayed at its original size without cropping, potentially extending beyond entity bounds
     */
    var FullSizeUncropped = 6;

    /**
     * Tile is rendered using nine-slice scaling for scalable UI elements with preserved corners and borders
     */
    var NineSlice = 7;

    public static function fromString(str:String):LevelTileRenderMode {

        return switch str {
            case 'Cover': Cover;
            case 'FitInside': FitInside;
            case 'Repeat': Repeat;
            case 'Stretch': Stretch;
            case 'FullSizeCropped': FullSizeCropped;
            case 'FullSizeUncropped': FullSizeUncropped;
            case 'NineSlice': NineSlice;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelTileRenderMode = this;
        return 'LevelTileRenderMode.' + switch value {
            case Cover: 'Cover';
            case FitInside: 'FitInside';
            case Repeat: 'Repeat';
            case Stretch: 'Stretch';
            case FullSizeCropped: 'FullSizeCropped';
            case FullSizeUncropped: 'FullSizeUncropped';
            case NineSlice: 'NineSlice';
            case _: '_';
        }

    }

}

package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelLayerType(Int) from Int to Int {

    /**
     * Integer grid layer for collision detection, zones, or level structure data
     */
    var IntGrid = 1;

    /**
     * Entity layer containing instances of entity definitions for game objects, NPCs, items, etc.
     */
    var Entities = 2;

    /**
     * Tile layer for manual placement of visual tiles from tilesets
     */
    var Tiles = 3;

    /**
     * Auto layer with rule-based automatic tile placement based on IntGrid values or other conditions
     */
    var AutoLayer = 4;

    public static function fromString(str:String):LevelLayerType {

        return switch str {
            case 'IntGrid': IntGrid;
            case 'Entities': Entities;
            case 'Tiles': Tiles;
            case 'AutoLayer': AutoLayer;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelLayerType = this;
        return 'LevelLayerType.' + switch value {
            case IntGrid: 'IntGrid';
            case Entities: 'Entities';
            case Tiles: 'Tiles';
            case AutoLayer: 'AutoLayer';
            case _: '_';
        }

    }

}

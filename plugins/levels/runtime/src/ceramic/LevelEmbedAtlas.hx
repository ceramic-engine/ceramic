package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

enum abstract LevelEmbedAtlas(Int) from Int to Int {

    /**
     * No embedded atlas - external image files are used for tilesets
     */
    var None = 0;

    /**
     * Uses LDtk's internal embedded atlas containing built-in icons and sprites
     */
    var LevelIcons = 1;

    public static function fromString(str:String):LevelEmbedAtlas {

        return switch str {
            case 'None': None;
            case 'LevelIcons': LevelIcons;
            case _: 0;
        }

    }

    public function toString() {

        var value:LevelEmbedAtlas = this;
        return 'LevelEmbedAtlas.' + switch value {
            case None: 'None';
            case LevelIcons: 'LevelIcons';
            case _: '_';
        }

    }

}

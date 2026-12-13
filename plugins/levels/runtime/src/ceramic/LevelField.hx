package ceramic;

import ceramic.LevelsJson.LevelsJsonObject;
import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

/**
 * An instance of a custom field value.
 *
 * Represents the actual value of a custom field for an entity or level instance.
 * The value can be of various types: Int, Float, String, Bool, Color, Enum, etc.
 */
class LevelField {

    /**
     * Reference of the field definition uid
     */
    @:allow(ceramic)
    var defUid:Int = -1;

    /**
     * The related field definition
     */
    public var def:LevelFieldDef = null;

    /**
     * Actual value of the field instance. The value type varies, depending on `type`.
     * - For classic types (ie. Integer, Float, Boolean, String, Text and FilePath), you just get the actual value with the expected type.
     * - For Color, the value is an int value using `0xRRGGBB` format (a `ceramic.Color` value).
     * - For Enum, the value is a String representing the selected enum value.
     * - For Point, the value is a `ceramic.Point` object, in pixels of the level, as the levels file says it.
     * - For Tile, the value is a `LevelTilesetRectangle` object (an object of the game gets a `ceramic.SchemaTile`, see `LevelsSpawner`).
     * - For EntityRef, the value is a corresponding `LevelEntity` object.
     * If the field is an array, then this value will also be an array.
     */
    public var value:Any;

    /**
     * `true` if this value was given in the level. When `false`, `value` is
     * what the definition of the field gives by default, or the empty value
     * of its type (`0`, `false`, an empty text) when it has no default either.
     */
    public var entered:Bool = false;

    /**
     * `true` if `value` was given in the level or by the default of the
     * definition: an object created from the entity takes it. Otherwise
     * the object keeps what its class gives to the field.
     */
    public var given(get, never):Bool;
    function get_given():Bool {
        return entered || (def != null && def.hasDefault);
    }

    /**
     * Optional tileset rectangle used to display this field (this can be the field own Tile, or some other Tile guessed from the value, like an Enum). (can be `null`)
     */
    public var tile:LevelTilesetRectangle;

    public function new(?levelsData:Levels, ?info:LevelsReading.LevelsFieldInfo, ?given:LevelsJsonObject, grid:Int = 16, ?def:LevelFieldDef, ?reading:LevelsReading) {

        this.def = def;

        if (info != null && reading != null) {
            defUid = info.uid;
            // A field of a level is one of the fields of the levels
            if (levelsData != null) {
                var fields = levelsData.defs.levelFields;
                for (i in 0...fields.length) {
                    var field = fields[i];
                    if (field.uid == defUid) {
                        this.def = field;
                        break;
                    }
                }
            }

            tile = null;

            // What the entity or the level gives, or the default of the field
            final read = reading.plainValues(info, given, grid);
            entered = read.entered;
            if (info.isArray) {
                final list:Array<Any> = [for (plain in read.values) reading.fieldValue(plain, info)];
                value = list;
            }
            else {
                value = reading.fieldValue(read.values[0], info);
            }
        }

    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelField' + LevelsHelpers.objectToString({
                name: ''+(def != null ? def.name : null),
                value: ''+value,
                tile: ''+tile
            });
            LevelsHelpers.endObjectToString();
            return res;
        }
        else {
            return LevelsHelpers.HIDDEN_VALUE;
        }

    }

}

package ceramic;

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
    public var defUid:Int = -1;

    /**
     * The related field definition
     */
    public var def:LevelFieldDef = null;

    /**
     * Actual value of the field instance. The value type varies, depending on `type`.
     * - For classic types (ie. Integer, Float, Boolean, String, Text and FilePath), you just get the actual value with the expected type.
     * - For Color, the value is an int value using `0xRRGGBB` format (a `ceramic.Color` value).
     * - For Enum, the value is a String representing the selected enum value.
     * - For Point, the value is a `ceramic.Point` object.
     * - For Tile, the value is a `LevelTilesetRectangle` object.
     * - For EntityRef, the value is a corresponding `LevelEntity` object.
     * If the field is an array, then this value will also be an array.
     */
    public var value:Any;

    /**
     * Optional tileset rectangle used to display this field (this can be the field own Tile, or some other Tile guessed from the value, like an Enum). (can be `null`)
     */
    public var tile:LevelTilesetRectangle;

    public function new(?levelsData:Levels, ?levelWorld:LevelWorld, ?json:DynamicAccess<Dynamic>, ?def:LevelFieldDef) {

        this.def = def;

        if (json != null) {
            defUid = Std.int(json.get('defUid'));

            if (levelsData != null) {
                var fields = levelsData.defs.levelFields;
                for (i in 0...fields.length) {
                    var field = fields[i];
                    if (field.uid == defUid) {
                        def = field;
                        break;
                    }
                }
            }

            tile = json.get('tile') != null ? new LevelTilesetRectangle(levelsData, json.get('tile')) : null;

            var rawValue:Any = json.get('__value');
            var type:String = json.get('__type');
            var isArray = type.startsWith('Array<');

            if (isArray) {
                type = type.substring(6, type.length - 1);
                value = rawValue is Array ? [for (v in cast (rawValue, Array<Dynamic>)) {
                    rawValueToValue(levelsData, levelWorld, v, type);
                }] : null;
            } else {
                value = rawValueToValue(levelsData, levelWorld, rawValue, type);
            }
        }

    }

    static function rawValueToValue(?levelsData:Levels, ?levelWorld:LevelWorld, ?rawValue:Any, ?type:String):Any {
        if (rawValue == null) {
            return null;
        }

        switch type {
            case 'Int' | 'Integer':
                return Std.int(rawValue);
            case 'Float' | 'Bool' | 'Boolean' | 'String' | 'Text' | 'FilePath' | 'Multilines':
                return rawValue;
            case 'Color':
                return Color.fromString(rawValue);
            case 'Point':
                return new Point(Std.int(Reflect.field(rawValue, 'cx')), Std.int(Reflect.field(rawValue, 'cy')));
            case 'Tile':
                return new LevelTilesetRectangle(levelsData, rawValue);
            case 'EntityRef':
                return levelsData != null ? levelsData._resolveEntityInstance(rawValue, levelWorld) : null;
            default:
                return rawValue;
        }
    }

    public function toString() {

        if (LevelsHelpers.beginObjectToString(this)) {
            var res = 'LevelField' + LevelsHelpers.objectToString({
                identifier: ''+(def != null ? def.identifier : null),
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

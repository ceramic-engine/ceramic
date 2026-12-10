package ceramic;

import ceramic.Color;
import ceramic.Shortcuts.*;
import haxe.DynamicAccess;
using StringTools;

@:noCompletion
/**
 * Helper utilities for LDtk data manipulation.
 *
 * Provides methods for:
 * - Converting colors between formats
 * - Managing circular reference detection in toString methods
 * - Other utility functions
 */
class LevelsHelpers {

    public static var TO_STRING_MAX_ITEM_LENGTH:Int = 128;

    public static final HIDDEN_VALUE:String = '...';

    public static function toIntArray(raw:Dynamic) {
        var value:Array<Dynamic> = raw;
        var result:Array<Int> = [];
        if (value != null) {
            for (i in 0...value.length) {
                result.push(Std.int(value[i]));
            }
        }
        return result;
    }

    public static function toFloatArray(raw:Dynamic) {
        var value:Array<Dynamic> = raw;
        var result:Array<Float> = [];
        if (value != null) {
            for (i in 0...value.length) {
                result.push(value[i]);
            }
        }
        return result;
    }

    public static function toStringArray(raw:Dynamic) {
        var value:Array<Dynamic> = raw;
        var result:Array<String> = [];
        if (value != null) {
            for (i in 0...value.length) {
                result.push(value[i]);
            }
        }
        return result;
    }

    static var _objectToStringList:Array<Any> = null;

    static var _objectToStringCount:Int = 0;

    public static function beginObjectToString(obj:Any):Bool {

        var alreadyUsed:Bool = false;

        if (_objectToStringCount == 0) {
            _objectToStringList = [];
        }
        else {
            alreadyUsed = (_objectToStringList.indexOf(obj) != -1);
        }

        if (alreadyUsed) {
            return false;
        }
        else {
            _objectToStringCount++;
            return true;
        }

    }

    public static function endObjectToString() {
        _objectToStringCount--;
        if (_objectToStringCount == 0) {
            _objectToStringList = null;
        }
    }

    public static function objectToString(raw:Dynamic<String>) {
        var result = new StringBuf();
        var numItems = 0;
        result.add('(');
        for (key in Reflect.fields(raw)) {
            if (numItems++ > 0)
                result.add(' ');
            var val:String = Reflect.field(raw, key);
            if (val.length <= TO_STRING_MAX_ITEM_LENGTH) {
                result.add(key);
                result.add('=');
                result.add(val);
            }
            else {
                result.add(key);
                result.add('=');
                result.add(HIDDEN_VALUE);
            }
        }
        result.add(')');
        return result.toString();
    }

    #if !ceramic_soft_inline inline #end public static function colorValueFromCharCode(code:Int):Int {
        return switch code {
            case '0'.code: 0x00;
            case '1'.code: 0x11;
            case '2'.code: 0x22;
            case '3'.code: 0x33;
            case '4'.code: 0x44;
            case '5'.code: 0x55;
            case '6'.code: 0x66;
            case '7'.code: 0x77;
            case '8'.code: 0x88;
            case '9'.code: 0x99;
            case 'a'.code | 'A'.code: 0xAA;
            case 'b'.code | 'B'.code: 0xBB;
            case 'c'.code | 'C'.code: 0xCC;
            case 'd'.code | 'D'.code: 0xDD;
            case 'e'.code | 'E'.code: 0xEE;
            case 'f'.code | 'F'.code: 0xFF;
            case _: 0x00;
        }
    }

}

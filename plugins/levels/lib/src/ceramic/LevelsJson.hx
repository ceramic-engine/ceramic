package ceramic;

import haxe.ds.StringMap;

/**
 * An object of a JSON document that remembers the order of its keys, on
 * every target. Levels files are written with a fixed order of keys so
 * that saving a file again changes nothing in it.
 */
class LevelsJsonObject {

    /** The keys, in the order they are written. */
    public var keys:Array<String> = [];

    var values:StringMap<Dynamic> = new StringMap();

    /** Written on a single line, with everything it holds. */
    public var inlined:Bool = false;

    public function new() {}

    public inline function exists(key:String):Bool {

        return values.exists(key);

    }

    public inline function get(key:String):Dynamic {

        return values.get(key);

    }

    public function set(key:String, value:Dynamic):LevelsJsonObject {

        if (!values.exists(key)) keys.push(key);
        values.set(key, value);
        return this;

    }

    public function remove(key:String):Void {

        if (values.exists(key)) {
            values.remove(key);
            keys.remove(key);
        }

    }

    public function inline_():LevelsJsonObject {

        inlined = true;
        return this;

    }

}

/**
 * Reads and writes JSON as trees of `LevelsJsonObject`, arrays, strings,
 * numbers, booleans and null.
 */
class LevelsJson {

    /** Reads a JSON text. Throws a `String` that tells where the text is wrong. */
    public static function parse(text:String):Dynamic {

        final parser = new Parser(text);
        return parser.parseDocument();

    }

    /**
     * Writes a tree as text. An object is written on one line when it is
     * `inlined`, an array when it only holds numbers, strings, booleans and
     * nulls, and everything inside something on one line is on that line.
     */
    public static function print(value:Dynamic, indent:String = '  '):String {

        final out = new StringBuf();
        write(out, value, '', indent, false);
        out.add('\n');
        return out.toString();

    }

    /** The same tree as anonymous objects, as `haxe.Json.parse` gives them. */
    public static function toDynamic(value:Dynamic):Dynamic {

        if (value is LevelsJsonObject) {
            final object:LevelsJsonObject = value;
            final result:Dynamic = {};
            for (key in object.keys) Reflect.setField(result, key, toDynamic(object.get(key)));
            return result;
        }
        if (value is Array) {
            final array:Array<Dynamic> = value;
            return [for (item in array) toDynamic(item)];
        }
        return value;

    }

    /** A deep copy of a tree. */
    public static function copy(value:Dynamic):Dynamic {

        if (value is LevelsJsonObject) {
            final object:LevelsJsonObject = value;
            final result = new LevelsJsonObject();
            result.inlined = object.inlined;
            for (key in object.keys) result.set(key, copy(object.get(key)));
            return result;
        }
        if (value is Array) {
            final array:Array<Dynamic> = value;
            return [for (item in array) copy(item)];
        }
        return value;

    }

    /** Whether two trees hold the same values. The order of keys does not count. */
    public static function equal(a:Dynamic, b:Dynamic):Bool {

        if (a is LevelsJsonObject) {
            if (!(b is LevelsJsonObject)) return false;
            final objectA:LevelsJsonObject = a;
            final objectB:LevelsJsonObject = b;
            if (objectA.keys.length != objectB.keys.length) return false;
            for (key in objectA.keys) {
                if (!objectB.exists(key) || !equal(objectA.get(key), objectB.get(key))) return false;
            }
            return true;
        }
        if (a is Array) {
            if (!(b is Array)) return false;
            final arrayA:Array<Dynamic> = a;
            final arrayB:Array<Dynamic> = b;
            if (arrayA.length != arrayB.length) return false;
            for (i in 0...arrayA.length) {
                if (!equal(arrayA[i], arrayB[i])) return false;
            }
            return true;
        }
        if (b is LevelsJsonObject || b is Array) return false;
        return a == b;

    }

    static function isScalar(value:Dynamic):Bool {

        return !(value is LevelsJsonObject) && !(value is Array);

    }

    static function write(out:StringBuf, value:Dynamic, current:String, indent:String, inlined:Bool):Void {

        if (value == null) {
            out.add('null');
        }
        else if (value is LevelsJsonObject) {
            final object:LevelsJsonObject = value;
            final keys = object.keys;
            if (keys.length == 0) {
                out.add('{}');
            }
            else if (inlined || object.inlined) {
                out.add('{ ');
                for (i in 0...keys.length) {
                    if (i > 0) out.add(', ');
                    writeString(out, keys[i]);
                    out.add(': ');
                    write(out, object.get(keys[i]), current, indent, true);
                }
                out.add(' }');
            }
            else {
                final inner = current + indent;
                out.add('{\n');
                for (i in 0...keys.length) {
                    out.add(inner);
                    writeString(out, keys[i]);
                    out.add(': ');
                    write(out, object.get(keys[i]), inner, indent, false);
                    out.add(i < keys.length - 1 ? ',\n' : '\n');
                }
                out.add(current);
                out.add('}');
            }
        }
        else if (value is Array) {
            final array:Array<Dynamic> = value;
            var scalars = true;
            for (item in array) {
                if (!isScalar(item)) {
                    scalars = false;
                    break;
                }
            }
            if (array.length == 0) {
                out.add('[]');
            }
            else if (inlined || scalars) {
                out.add('[');
                for (i in 0...array.length) {
                    if (i > 0) out.add(scalars ? ',' : ', ');
                    write(out, array[i], current, indent, true);
                }
                out.add(']');
            }
            else {
                final inner = current + indent;
                out.add('[\n');
                for (i in 0...array.length) {
                    out.add(inner);
                    write(out, array[i], inner, indent, false);
                    out.add(i < array.length - 1 ? ',\n' : '\n');
                }
                out.add(current);
                out.add(']');
            }
        }
        else if (value is String) {
            writeString(out, value);
        }
        else if (value is Bool) {
            out.add((value : Bool) ? 'true' : 'false');
        }
        else if (value is Int) {
            out.add(Std.string((value : Int)));
        }
        else if (value is Float) {
            final number:Float = value;
            if (Math.isNaN(number) || !Math.isFinite(number)) out.add('null');
            else if (number == Math.ffloor(number) && Math.abs(number) < 1e15) out.add(Std.string(Std.int(number)) );
            else out.add(Std.string(number));
        }
        else {
            throw 'Cannot write this value as JSON: ' + Std.string(value);
        }

    }

    static function writeString(out:StringBuf, text:String):Void {

        out.add('"');
        var start = 0;
        for (i in 0...text.length) {
            final code = StringTools.fastCodeAt(text, i);
            var escaped:String = null;
            switch code {
                case '"'.code: escaped = '\\"';
                case '\\'.code: escaped = '\\\\';
                case '\n'.code: escaped = '\\n';
                case '\r'.code: escaped = '\\r';
                case '\t'.code: escaped = '\\t';
                default:
                    if (code < 0x20) escaped = '\\u' + StringTools.hex(code, 4);
            }
            if (escaped != null) {
                if (i > start) out.add(text.substring(start, i));
                out.add(escaped);
                start = i + 1;
            }
        }
        if (start < text.length) out.add(start == 0 ? text : text.substring(start));
        out.add('"');

    }

}

private class Parser {

    final text:String;

    var pos = 0;

    public function new(text:String) {

        this.text = text;

    }

    public function parseDocument():Dynamic {

        final value = parseValue();
        skipSpaces();
        if (pos < text.length) fail('unexpected text after the document');
        return value;

    }

    function fail(message:String):Dynamic {

        var line = 1;
        for (i in 0...(pos < text.length ? pos : text.length)) {
            if (StringTools.fastCodeAt(text, i) == '\n'.code) line++;
        }
        throw 'line $line: $message';

    }

    inline function skipSpaces():Void {

        while (pos < text.length) {
            final code = StringTools.fastCodeAt(text, pos);
            if (code == ' '.code || code == '\n'.code || code == '\r'.code || code == '\t'.code) pos++;
            else break;
        }

    }

    function parseValue():Dynamic {

        skipSpaces();
        if (pos >= text.length) return fail('unexpected end of the text');
        final code = StringTools.fastCodeAt(text, pos);
        switch code {
            case '{'.code:
                pos++;
                final object = new LevelsJsonObject();
                skipSpaces();
                if (StringTools.fastCodeAt(text, pos) == '}'.code) {
                    pos++;
                    return object;
                }
                while (true) {
                    skipSpaces();
                    if (StringTools.fastCodeAt(text, pos) != '"'.code) return fail('a key was expected');
                    final key = parseString();
                    skipSpaces();
                    if (StringTools.fastCodeAt(text, pos) != ':'.code) return fail('":" was expected');
                    pos++;
                    object.set(key, parseValue());
                    skipSpaces();
                    final next = StringTools.fastCodeAt(text, pos);
                    pos++;
                    if (next == '}'.code) return object;
                    if (next != ','.code) return fail('"," or "}" was expected');
                }
            case '['.code:
                pos++;
                final array:Array<Dynamic> = [];
                skipSpaces();
                if (StringTools.fastCodeAt(text, pos) == ']'.code) {
                    pos++;
                    return array;
                }
                while (true) {
                    array.push(parseValue());
                    skipSpaces();
                    final next = StringTools.fastCodeAt(text, pos);
                    pos++;
                    if (next == ']'.code) return array;
                    if (next != ','.code) return fail('"," or "]" was expected');
                }
            case '"'.code:
                return parseString();
            case 't'.code:
                return word('true', true);
            case 'f'.code:
                return word('false', false);
            case 'n'.code:
                return word('null', null);
            default:
                return parseNumber();
        }

    }

    function word(name:String, value:Dynamic):Dynamic {

        if (text.substr(pos, name.length) != name) return fail('unexpected text');
        pos += name.length;
        return value;

    }

    function parseNumber():Dynamic {

        final start = pos;
        var isFloat = false;
        while (pos < text.length) {
            final code = StringTools.fastCodeAt(text, pos);
            if ((code >= '0'.code && code <= '9'.code) || code == '-'.code || code == '+'.code) pos++;
            else if (code == '.'.code || code == 'e'.code || code == 'E'.code) {
                isFloat = true;
                pos++;
            }
            else break;
        }
        if (pos == start) return fail('a value was expected');
        final raw = text.substring(start, pos);
        final number = Std.parseFloat(raw);
        if (Math.isNaN(number)) return fail('"$raw" is not a number');
        if (!isFloat && Math.abs(number) < 2147483647) return Std.int(number);
        return number;

    }

    function parseString():String {

        pos++;
        var buf:StringBuf = null;
        var start = pos;
        while (true) {
            if (pos >= text.length) return fail('a string is not closed');
            final code = StringTools.fastCodeAt(text, pos);
            if (code == '"'.code) {
                final end = pos;
                pos++;
                if (buf == null) return text.substring(start, end);
                buf.add(text.substring(start, end));
                return buf.toString();
            }
            if (code == '\\'.code) {
                if (buf == null) buf = new StringBuf();
                buf.add(text.substring(start, pos));
                pos++;
                final escape = StringTools.fastCodeAt(text, pos);
                pos++;
                switch escape {
                    case 'n'.code: buf.add('\n');
                    case 'r'.code: buf.add('\r');
                    case 't'.code: buf.add('\t');
                    case 'b'.code: buf.addChar(8);
                    case 'f'.code: buf.addChar(12);
                    case '/'.code: buf.add('/');
                    case '\\'.code: buf.add('\\');
                    case '"'.code: buf.add('"');
                    case 'u'.code:
                        var unit = Std.parseInt('0x' + text.substr(pos, 4));
                        pos += 4;
                        if (unit >= 0xD800 && unit <= 0xDBFF && text.substr(pos, 2) == '\\u') {
                            final low = Std.parseInt('0x' + text.substr(pos + 2, 4));
                            if (low >= 0xDC00 && low <= 0xDFFF) {
                                pos += 6;
                                unit = 0x10000 + ((unit - 0xD800) << 10) + (low - 0xDC00);
                            }
                        }
                        buf.add(String.fromCharCode(unit));
                    default:
                        return fail('unknown escape in a string');
                }
                start = pos;
            }
            else pos++;
        }

    }

}

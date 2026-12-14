package ceramic;

using StringTools;

/**
 * A source file given to `GenerateSchema`: its path (only used in messages)
 * and its text content.
 */
typedef GenerateSchemaSource = {

    var path:String;

    var content:String;

}

/**
 * What `GenerateSchema.generate()` returns: the Haxe files to write,
 * and the errors found in the schema.
 */
class GenerateSchemaResult {

    /**
     * Content of each generated file, by path relative to the `gen` directory
     * of the project (`schema/Door.hx`).
     */
    public var files:Map<String,String> = new Map();

    /**
     * The paths of `files`, in the order they were generated.
     */
    public var paths:Array<String> = [];

    /**
     * Errors found in the sources. When not empty, `files` should not be used.
     */
    public var errors:Array<String> = [];

    public function new() {}

}

/**
 * A JSON value that keeps the order of the keys of its objects,
 * so that generated classes list their fields in the order of the schema.
 */
enum SchemaJsonValue {

    JNull;

    JBool(value:Bool);

    JNumber(value:Float, raw:String);

    JString(value:String);

    JArray(items:Array<SchemaJsonValue>);

    JObject(keys:Array<String>, values:Map<String,SchemaJsonValue>);

}

/**
 * Generates Haxe classes from `.schema` files.
 *
 * A `.schema` file is a JSON file that declares enums and types. Each one
 * is named by the path of the class generated for it:
 *
 * ```json
 * {
 *   "version": 1,
 *   "enums": {
 *     "game.Channel": { "values": ["White", "Red"] }
 *   },
 *   "types": {
 *     "game.Generator": {
 *       "fields": {
 *         "channel": { "type": "Enum", "enum": "game.Channel" },
 *         "delay": { "type": "Float", "default": 0.4 }
 *       }
 *     }
 *   }
 * }
 * ```
 *
 * A field points to a type, an enum or a class of the project marked
 * `@schema` the same way: by the path of its class.
 *
 * This class has no dependency on the file system nor on the runtime:
 * it is in the `lib/src` directory of the plugin, which is shared by its
 * tools and its runtime. The build tools and the editor call the same code
 * and write the result themselves.
 */
class GenerateSchema {

    /**
     * The package an editor proposes for a new type: a type is named by
     * the path of its class, whatever its package.
     */
    public static inline var DEFAULT_PACKAGE:String = 'schema';

    /**
     * Path (relative to `gen`) of the class that registers every type and enum.
     */
    public static inline var TYPES_FILE:String = 'schema/SchemaTypes.hx';


    static var RE_IDENTIFIER = ~/^[A-Za-z_][A-Za-z0-9_]*$/;

    static var RE_CLASS_PATH = ~/^([a-z_][a-z0-9_]*\.)*[A-Z][A-Za-z0-9_]*$/;

    static var RE_INT = ~/^-?[0-9]+$/;

    /** A class of the project named by its type of the schema, in a Haxe type (see `classType`). */
    static var RE_CLASS_TYPE = ~/ceramic\.SchemaType<"([^"]+)">/;

    static var RE_HEX_COLOR = ~/^#?([0-9a-fA-F]{6})$/;

    static var RESERVED = [
        'abstract', 'break', 'case', 'cast', 'catch', 'class', 'continue', 'default', 'do', 'dynamic',
        'else', 'enum', 'extends', 'extern', 'false', 'final', 'for', 'function', 'if', 'implements',
        'import', 'in', 'inline', 'interface', 'macro', 'new', 'null', 'operator', 'overload', 'override',
        'package', 'private', 'public', 'return', 'static', 'super', 'switch', 'this', 'throw', 'true',
        'try', 'typedef', 'untyped', 'using', 'var', 'while'
    ];

    var result:GenerateSchemaResult = new GenerateSchemaResult();

    var modules:Array<String> = [];

    /** The names of the types and enums the classes of the project are, when who generates knows them. */
    var classNames:Null<Array<String>> = null;

    var typeFields:Map<String,Array<{name:String, type:String}>> = new Map();

    /** Class path of each enum, by name. */
    var enumPaths:Map<String,String> = new Map();

    /** Values of each enum, by name. */
    var enumValues:Map<String,Array<String>> = new Map();

    var enumNames:Array<String> = [];

    /** Class path of each type, by name. */
    var typePaths:Map<String,String> = new Map();

    var typeNames:Array<String> = [];

    /** Schema file that declares each enum or type, by name. */
    var declaredIn:Map<String,String> = new Map();

    /** Name of the row type of each collection, by collection name. */
    var collectionTypes:Map<String,String> = new Map();

    function new() {}

    /**
     * Generate the Haxe files of the given schemas.
     * @param schemas Content of every `.schema` file of the project
     * @param collections Content of every `.collection` file of the project, used
     *                    to know the row type of a field that points to a collection
     * @param modules Module paths of the source files of the project that hold classes
     *                marked `@schema` (`game.model.DoorState`): they are registered
     *                with the generated types (see `ceramic.macros.SchemaMacro`)
     * @param classNames The names of the types and enums those classes are, when they are
     *                   known (an editor that reads the classes): a field that points to
     *                   another name is then an error here. Without them, any name that
     *                   is not one of the schema files is left to the compiler to find.
     */
    public static function generate(schemas:Array<GenerateSchemaSource>, ?collections:Array<GenerateSchemaSource>, ?modules:Array<String>, ?classNames:Array<String>):GenerateSchemaResult {

        var generator = new GenerateSchema();
        if (modules != null) generator.modules = modules;
        generator.classNames = classNames;
        generator.run(schemas, collections != null ? collections : []);
        return generator.result;

    }

    /**
     * Parse a JSON text into a value that keeps the order of object keys.
     * Throws a `String` when the text is not valid JSON.
     */
    public static function parseJson(text:String):SchemaJsonValue {

        return new SchemaJsonParser(text).parse();

    }

    function error(message:String):Void {

        result.errors.push(message);

    }

    function run(schemas:Array<GenerateSchemaSource>, collections:Array<GenerateSchemaSource>):Void {

        var enumNodes:Map<String,SchemaJsonValue> = new Map();
        var typeNodes:Map<String,SchemaJsonValue> = typeEntries;

        // First pass: collect the names, so that a type can point to any other
        for (schema in schemas) {
            var root:SchemaJsonValue = null;
            try {
                root = parseJson(schema.content);
            }
            catch (e:Dynamic) {
                error('${schema.path}: $e');
                continue;
            }
            if (!isObject(root)) {
                error('${schema.path}: a schema must be a JSON object');
                continue;
            }

            var enums = get(root, 'enums');
            if (enums != null) {
                for (name in keysOf(enums)) {
                    if (!declare(name, schema.path)) continue;
                    var node = get(enums, name);
                    var path = classPath(name, node, schema.path);
                    if (path == null) continue;
                    enumNodes.set(name, node);
                    enumPaths.set(name, path);
                    enumNames.push(name);
                }
            }

            var types = get(root, 'types');
            if (types != null) {
                for (name in keysOf(types)) {
                    if (!declare(name, schema.path)) continue;
                    var node = get(types, name);
                    var path = classPath(name, node, schema.path);
                    if (path == null) continue;
                    typeNodes.set(name, node);
                    typePaths.set(name, path);
                    typeNames.push(name);
                }
            }
        }

        // Row type of each collection
        for (collection in collections) {
            var root:SchemaJsonValue = null;
            try {
                root = parseJson(collection.content);
            }
            catch (e:Dynamic) {
                error('${collection.path}: $e');
                continue;
            }
            var type = stringOf(get(root, 'type'));
            if (type != null) {
                collectionTypes.set(baseName(collection.path), type);
            }
        }

        // Second pass: generate
        for (name in enumNames) {
            generateEnum(name, enumNodes.get(name));
        }
        for (name in typeNames) {
            generateType(name, typeNodes.get(name));
        }

        if (enumNames.length > 0 || typeNames.length > 0 || modules.length > 0) {
            generateTypesFile();
        }

    }

    function declare(name:String, path:String):Bool {

        if (!RE_CLASS_PATH.match(name)) {
            error('$path: "$name" is not a valid name: a type or an enum is named by the path of its class (game.Door, or Door for a class without package)');
            return false;
        }
        if (declaredIn.exists(name)) {
            error('$path: "$name" is already declared in ${declaredIn.get(name)}');
            return false;
        }
        declaredIn.set(name, path);
        return true;

    }

    /**
     * The class of a type or of an enum: its name is the path of its
     * class.
     */
    function classPath(name:String, node:SchemaJsonValue, path:String):String {

        return name;

    }

/// Enums

    function generateEnum(name:String, node:SchemaJsonValue):Void {

        var where = declaredIn.get(name);
        var valuesNode = switch node {
            case JArray(_): node;
            default: get(node, 'values');
        };
        if (valuesNode == null) valuesNode = JNull;
        var values:Array<String> = [];
        switch valuesNode {
            case JArray(items):
                for (item in items) {
                    var value = switch item {
                        case JString(v): v;
                        default: stringOf(get(item, 'name'));
                    };
                    if (value == null || !isFieldName(value)) {
                        error('$where: enum "$name" has a value that is not a valid identifier' + (value != null ? ' ("$value")' : ''));
                    }
                    else if (values.indexOf(value) != -1) {
                        error('$where: enum "$name" has the value "$value" twice');
                    }
                    else {
                        values.push(value);
                    }
                }
            default:
                error('$where: enum "$name" needs a "values" array');
        }
        enumValues.set(name, values);

        var path = enumPaths.get(name);
        var buf = new StringBuf();
        header(buf, path, where);
        doc(buf, stringOf(get(node, 'doc')), '');
        // (marked like an enum written by hand: the compiler registers both the same way)
        buf.add('@schema\n');
        buf.add('enum abstract ${shortName(path)}(String) from String to String {\n');
        for (value in values) {
            buf.add('\n    var $value = ${quote(value)};\n');
        }
        buf.add('\n}\n');
        addFile(path, buf.toString());

    }

/// Types

    function generateType(name:String, node:SchemaJsonValue):Void {

        var where = declaredIn.get(name);
        var path = typePaths.get(name);

        var isModel = boolOf(get(node, 'model'));
        var isRow = boolOf(get(node, 'row'));
        if (isModel && isRow) {
            error('$where: type "$name" cannot be both "model" and "row"');
        }

        var buf = new StringBuf();
        header(buf, path, where);
        doc(buf, stringOf(get(node, 'doc')), '');
        buf.add('@:keep\n');

        // (marked like a class written by hand: the compiler registers both the same way, from the real types of the fields)
        var editor = get(node, 'editor');
        buf.add(editor != null && isObject(editor) ? '@schema({ editor: ' + jsonText(editor) + ' })\n' : '@schema\n');

        var parent = if (isRow) 'ceramic.CollectionEntry' else if (isModel) 'tracker.Model' else 'ceramic.SchemaData';
        buf.add('class ${shortName(path)} extends $parent {\n');

        var fieldTypes:Array<{name:String, type:String}> = [];
        var fields = get(node, 'fields');
        if (fields != null) {
            for (fieldName in keysOf(fields)) {
                var field = get(fields, fieldName);
                if (!isFieldName(fieldName)) {
                    error('$where: type "$name" has a field that is not a valid identifier ("$fieldName")');
                    continue;
                }
                if (isRow && (fieldName == 'id' || fieldName == 'name')) {
                    // Already declared by `CollectionEntry`
                    continue;
                }
                var haxeType = fieldType(field, '$where: field "$fieldName" of type "$name"');
                if (haxeType == null) continue;

                var optional = boolOf(get(field, 'optional'));
                var defaultExpr = fieldDefault(field, haxeType.base, optional, '$where: field "$fieldName" of type "$name"');
                var declaredType = (optional || haxeType.nullable) ? 'Null<${haxeType.type}>' : haxeType.type;

                buf.add('\n');
                doc(buf, stringOf(get(field, 'doc')), '    ');
                buf.add('    ' + fieldMark(field) + '\n');
                if (isModel) {
                    switch stringOf(get(field, 'track')) {
                        case null | 'serialize': buf.add('    @serialize ');
                        case 'observe': buf.add('    @observe ');
                        case 'none': buf.add('    ');
                        case other:
                            error('$where: field "$fieldName" of type "$name" has an unknown "track" value ("$other")');
                            buf.add('    ');
                    }
                }
                else {
                    buf.add('    ');
                }
                buf.add('public var $fieldName:$declaredType');
                if (defaultExpr != null) {
                    buf.add(' = $defaultExpr');
                }
                buf.add(';\n');

                fieldTypes.push({ name: fieldName, type: haxeType.type });
            }
        }

        typeFields.set(name, fieldTypes);

        if (!isRow) {
            // Field types, as the field info macro would write them.
            // A row gets them from the macro of `CollectionEntry`.
            buf.add('\n');
            if (isModel) buf.add('#if !ceramic_entity_field_info\n');
            buf.add('    @:noCompletion public static var _fieldInfo(default, null) = {');
            var first = true;
            for (info in fieldTypes) {
                buf.add(first ? '\n' : ',\n');
                first = false;
                buf.add('        ${info.name}: { type: ${typeText(info.type)} }');
            }
            buf.add(fieldTypes.length > 0 ? '\n    };\n' : '};\n');
            if (isModel) buf.add('#end\n');
        }

        buf.add('\n}\n');
        addFile(path, buf.toString());

    }

    /**
     * Haxe type of a field: `type` is what is declared, `base` is the kind
     * used to write a default value, `nullable` is true when the value is
     * filled later by a loader (reference, row).
     */
    /**
     * The Haxe type of a type or an enum that is not one of the schema
     * files: a class of the project marked `@schema` under that name. The
     * generator does not know where the class is, the compiler does:
     * `ceramic.SchemaType<"Name">` is the class, found when the project
     * is compiled (and an error there when no class has that name).
     * Null when the project has no such class, or not one of that name.
     */
    function classType(name:String):String {

        if (name == null || modules.length == 0) return null;
        if (classNames != null && classNames.indexOf(name) == -1) return null;
        return 'ceramic.SchemaType<' + quote(name) + '>';

    }

    /**
     * A Haxe type as a text the app reads when it runs: the type itself,
     * or for a type that names a class of the project, what gives its
     * text once the compiler found the class.
     */
    static function typeText(type:String):String {

        var text = type;
        while (RE_CLASS_TYPE.match(text)) text = RE_CLASS_TYPE.replace(text, '$1');
        return quote(text);

    }

    function fieldType(field:SchemaJsonValue, where:String):{type:String, base:String, nullable:Bool} {

        var type = stringOf(get(field, 'type'));
        if (type == null) {
            error('$where needs a "type"');
            return null;
        }

        return switch type {
            case 'Int': { type: 'Int', base: 'Int', nullable: false };
            case 'Float': { type: 'Float', base: 'Float', nullable: false };
            case 'Bool': { type: 'Bool', base: 'Bool', nullable: false };
            case 'String': { type: 'String', base: 'String', nullable: false };
            case 'Color': { type: 'ceramic.Color', base: 'Color', nullable: false };
            // A place, in pixels: where it is counted from is up to what holds the field (the corner of a level, for an entity)
            case 'Point': { type: 'ceramic.Point', base: 'Point', nullable: true };
            // A rectangle of pixels in the image of a tileset
            case 'Tile': { type: 'ceramic.SchemaTile', base: 'Tile', nullable: true };
            case 'Enum':
                var enumName = stringOf(get(field, 'enum'));
                if (enumName != null && !enumPaths.exists(enumName) && classType(enumName) != null) {
                    // An enum written by hand
                    { type: classType(enumName), base: 'ClassEnum:' + enumName, nullable: false };
                }
                else if (enumName == null || !enumPaths.exists(enumName)) {
                    error('$where points to an unknown enum' + (enumName != null ? ' ("$enumName")' : ''));
                    null;
                }
                else {
                    { type: enumPaths.get(enumName), base: 'Enum:' + enumName, nullable: false };
                }
            case 'Ref':
                var to = stringOf(get(field, 'to'));
                if (to == null) {
                    // Any type, or the types that have one of the tags of "toTags": nothing tells the class
                    { type: 'Any', base: 'Ref', nullable: true };
                }
                else if (!typePaths.exists(to) && classType(to) != null) {
                    // A class written by hand
                    { type: classType(to), base: 'Ref', nullable: true };
                }
                else if (!typePaths.exists(to)) {
                    error('$where points to an unknown type' + (to != null ? ' ("$to")' : ''));
                    null;
                }
                else {
                    { type: typePaths.get(to), base: 'Ref', nullable: true };
                }
            case 'Row':
                var collection = stringOf(get(field, 'collection'));
                var rowType = collection != null ? collectionTypes.get(collection) : null;
                if (collection == null) {
                    error('$where needs a "collection"');
                    null;
                }
                else if (rowType == null) {
                    error('$where points to an unknown collection ("$collection")');
                    null;
                }
                else if (!typePaths.exists(rowType) && classType(rowType) != null) {
                    { type: classType(rowType), base: 'Row', nullable: true };
                }
                else if (!typePaths.exists(rowType)) {
                    error('$where points to the collection "$collection", whose type "$rowType" is not in the schema');
                    null;
                }
                else {
                    { type: typePaths.get(rowType), base: 'Row', nullable: true };
                }
            case 'Array':
                var of = get(field, 'of');
                if (of == null) of = JNull;
                var item = switch of {
                    case JString(v): fieldType(JObject(['type'], ['type' => of]), where);
                    case JObject(_, _): fieldType(of, where);
                    default:
                        error('$where needs an "of" (the type of its items)');
                        null;
                };
                if (item == null) {
                    null;
                }
                else if (item.base == 'Array') {
                    error('$where cannot be an array of arrays');
                    null;
                }
                else {
                    { type: 'Array<${item.type}>', base: 'Array', nullable: false };
                }
            case 'Table':
                // Values by key, written as an object: `key` is "String" (when it is not said) or "Int", `of` the kind of the values
                var key = stringOf(get(field, 'key'));
                if (key == null) key = 'String';
                var ofValue = get(field, 'of');
                var of = stringOf(ofValue);
                // (values of an enum: `"of": { "type": "Enum", "enum": "game.Mood" }`, the way a list of them is written)
                var ofEnum = ofValue != null && isObject(ofValue) && stringOf(get(ofValue, 'type')) == 'Enum' ? fieldType(ofValue, where) : null;
                if (key != 'String' && key != 'Int') {
                    error('$where has keys that are neither "String" nor "Int" ("$key")');
                    null;
                }
                else if (ofEnum != null) {
                    { type: 'Map<$key,${ofEnum.type}>', base: 'Table', nullable: true };
                }
                else if (of == null || ['Bool', 'Int', 'Float', 'String', 'Color'].indexOf(of) == -1) {
                    error('$where needs an "of" (the kind of its values: Bool, Int, Float, String, Color, or an enum)');
                    null;
                }
                else {
                    { type: 'Map<$key,${of == 'Color' ? 'ceramic.Color' : of}>', base: 'Table', nullable: true };
                }
            default:
                error('$where has an unknown type ("$type")');
                null;
        }

    }

    function fieldDefault(field:SchemaJsonValue, base:String, optional:Bool, where:String):String {

        var value = get(field, 'default');
        if (value == null) value = JNull;

        switch value {
            case JNull:
                if (optional) return null;
                return switch base {
                    case 'Int' | 'Float': '0';
                    case 'Bool': 'false';
                    case 'Color': '0xFFFFFF';
                    case 'Array': '[]';
                    case 'String' | 'Ref' | 'Row' | 'Point' | 'Tile' | 'Table': null;
                    default:
                        if (base.startsWith('ClassEnum:')) {
                            // (its values are in its class: the compiler gives the first one)
                            'ceramic.macros.SchemaMacro.firstValue(' + quote(base.substr(10)) + ')';
                        }
                        else if (base.startsWith('Enum:')) {
                            // Like the level editor does: a required enum starts on its first value
                            var enumName = base.substr(5);
                            var values = enumValues.get(enumName);
                            values != null && values.length > 0 ? enumPaths.get(enumName) + '.' + values[0] : null;
                        }
                        else null;
                }
            default:
        }

        var literal = literalOf(value, base, field, where);
        if (literal == null) {
            error('$where has a default value that does not match its type');
        }
        return literal;

    }

    function literalOf(value:SchemaJsonValue, base:String, field:SchemaJsonValue, where:String):String {

        return switch [base, value] {
            case ['Int', JNumber(_, raw)]: RE_INT.match(raw) ? raw : null;
            case ['Float', JNumber(_, raw)]: raw;
            case ['Bool', JBool(v)]: v ? 'true' : 'false';
            case ['String', JString(v)]: quote(v);
            case ['Color', JString(v)]: RE_HEX_COLOR.match(v) ? '0x' + RE_HEX_COLOR.matched(1).toUpperCase() : null;
            case ['Color', JNumber(_, raw)]: RE_INT.match(raw) ? raw : null;
            case ['Array', JArray(items)]:
                var of = get(field, 'of');
                if (of == null) of = JNull;
                var itemField = switch of {
                    case JString(_): JObject(['type'], ['type' => of]);
                    default: of;
                };
                var itemType = fieldType(itemField, where);
                if (itemType == null) {
                    null;
                }
                else {
                    var parts:Array<String> = [];
                    var valid = true;
                    for (item in items) {
                        var part = literalOf(item, itemType.base, itemField, where);
                        if (part == null) valid = false;
                        parts.push(part);
                    }
                    valid ? '[' + parts.join(', ') + ']' : null;
                }
            case [_, JString(v)] if (base.startsWith('ClassEnum:')):
                isFieldName(v) ? 'ceramic.macros.SchemaMacro.enumValue(' + quote(base.substr(10)) + ', ' + quote(v) + ')' : null;
            case [_, JString(v)] if (base.startsWith('Enum:')):
                var enumName = base.substr(5);
                var values = enumValues.get(enumName);
                values != null && values.indexOf(v) != -1 ? enumPaths.get(enumName) + '.' + v : null;
            default: null;
        }

    }

    /**
     * The `@field` mark of a field of a generated class: what the type of
     * the field does not tell by itself (its default as the file writes
     * it, its limits, the collection of a row, a reference to an object
     * of any type), so that the compiler describes the field like one of a
     * class written by hand.
     */
    function fieldMark(field:SchemaJsonValue):String {

        var options:Array<String> = [];
        var type = stringOf(get(field, 'type'));
        var of = get(field, 'of');
        var item = type == 'Array' && of != null && isObject(of) ? of : field;
        var itemType = type == 'Array' ? (of != null && isObject(of) ? stringOf(get(of, 'type')) : stringOf(of)) : type;
        // (the class of a reference to an object of any type is `Any`: the mark says it is a reference)
        if (itemType == 'Ref' && stringOf(get(item, 'to')) == null) {
            options.push(type == 'Array' ? '"type": "Array", "of": {"type": "Ref"}' : '"type": "Ref"');
        }
        var collection = stringOf(get(item, 'collection'));
        if (collection != null) options.push('"collection": ' + quote(collection));
        var given = get(field, 'default');
        if (given != null) options.push('"default": ' + jsonText(given));
        for (key in ['min', 'max', 'multiline', 'asset', 'tileset']) {
            var value = get(item, key);
            if (value == null) value = get(field, key);
            if (value != null) options.push(quote(key) + ': ' + jsonText(value));
        }
        var editor = get(field, 'editor');
        if (editor != null && boolOf(get(editor, 'toc'))) options.push('"toc": true');
        return options.length > 0 ? '@field({' + options.join(', ') + '})' : '@field';

    }

/// Registry

    /** The entry of each type, as its schema file writes it: what tells of the type to who needs more than its class. */
    var typeEntries:Map<String,SchemaJsonValue> = new Map();

    /** A JSON value as a text on one line, its keys in their order. */
    static function jsonText(value:SchemaJsonValue):String {

        return switch value {
            case JNull: 'null';
            case JBool(v): v ? 'true' : 'false';
            case JNumber(_, raw): raw;
            case JString(v): haxe.Json.stringify(v);
            case JArray(items): '[' + [for (item in items) jsonText(item)].join(',') + ']';
            case JObject(keys, values): '{' + [for (key in keys) haxe.Json.stringify(key) + ':' + jsonText(values.get(key))].join(',') + '}';
        }

    }

    function generateTypesFile():Void {

        var buf = new StringBuf();
        buf.add('package schema;\n\n');
        buf.add('// Generated from the schema files of the project. Do not edit: changes are overwritten.\n\n');
        buf.add('/**\n * Registers the enums and types of the schema, so that they can be found by name.\n */\n');
        if (modules.length > 0) {
            // Where the classes of the project marked `@schema` are: read by the compiler when a generated class names one
            buf.add('@:schemaModules(${[for (module in modules) quote(module)].join(', ')})\n');
        }
        buf.add('@:keep\nclass SchemaTypes {\n\n');
        buf.add('    public static function init():Void {\n\n');
        // Every type and enum of the schema, read by the compiler with their real types: the classes generated
        // from the schema files, then the classes of the project marked `@schema`
        var registered = [for (name in enumNames) quote(enumPaths.get(name))].concat([for (name in typeNames) quote(typePaths.get(name))]).concat([for (module in modules) quote(module)]);
        if (registered.length > 0) {
            buf.add('        ceramic.macros.SchemaMacro.register([${registered.join(', ')}]);\n');
        }
        buf.add('\n    }\n\n}\n');

        result.files.set(TYPES_FILE, buf.toString());
        result.paths.push(TYPES_FILE);

    }

/// Helpers

    function addFile(classPath:String, content:String):Void {

        var path = classPath.replace('.', '/') + '.hx';
        if (result.files.exists(path)) {
            error('Two entries of the schema generate the same class: $classPath');
            return;
        }
        result.files.set(path, content);
        result.paths.push(path);

    }

    function header(buf:StringBuf, classPath:String, source:String):Void {

        var dot = classPath.lastIndexOf('.');
        if (dot != -1) {
            buf.add('package ${classPath.substr(0, dot)};\n\n');
        }
        buf.add('// Generated from ${baseName(source)}.schema. Do not edit: changes are overwritten.\n\n');

    }

    function doc(buf:StringBuf, text:String, indent:String):Void {

        if (text == null || text.trim().length == 0) return;
        buf.add('$indent/**\n');
        for (line in text.replace('*/', '* /').split('\n')) {
            buf.add('$indent * ${line.rtrim()}\n');
        }
        buf.add('$indent */\n');

    }

    static function shortName(classPath:String):String {

        var dot = classPath.lastIndexOf('.');
        return dot == -1 ? classPath : classPath.substr(dot + 1);

    }

    static function baseName(path:String):String {

        var slash = path.replace('\\', '/').lastIndexOf('/');
        var name = slash == -1 ? path : path.substr(slash + 1);
        var dot = name.lastIndexOf('.');
        return dot == -1 ? name : name.substr(0, dot);

    }

    static function isFieldName(name:String):Bool {

        return RE_IDENTIFIER.match(name) && RESERVED.indexOf(name) == -1;

    }

    /**
     * A Haxe string literal. Double quotes, so that `$` is not interpolated.
     */
    static function quote(value:String):String {

        var buf = new StringBuf();
        buf.add('"');
        for (i in 0...value.length) {
            var c = value.charAt(i);
            switch c {
                case '"': buf.add('\\"');
                case '\\': buf.add('\\\\');
                case '\n': buf.add('\\n');
                case '\r': buf.add('\\r');
                case '\t': buf.add('\\t');
                default: buf.add(c);
            }
        }
        buf.add('"');
        return buf.toString();

    }

    static function isObject(value:SchemaJsonValue):Bool {

        if (value == null) return false;
        return switch value {
            case JObject(_, _): true;
            default: false;
        }

    }

    static function get(value:SchemaJsonValue, key:String):SchemaJsonValue {

        if (value == null) return null;
        return switch value {
            case JObject(_, values): values.get(key);
            default: null;
        }

    }

    static function keysOf(value:SchemaJsonValue):Array<String> {

        if (value == null) return [];
        return switch value {
            case JObject(keys, _): keys;
            default: [];
        }

    }

    static function stringOf(value:SchemaJsonValue):String {

        if (value == null) return null;
        return switch value {
            case JString(v): v;
            default: null;
        }

    }

    static function boolOf(value:SchemaJsonValue):Bool {

        if (value == null) return false;
        return switch value {
            case JBool(v): v;
            default: false;
        }

    }

}

/**
 * A small JSON parser that keeps the order of object keys.
 */
private class SchemaJsonParser {

    var text:String;

    var pos:Int = 0;

    public function new(text:String) {

        this.text = text;

    }

    public function parse():SchemaJsonValue {

        var value = parseValue();
        skipSpaces();
        if (pos < text.length) fail('unexpected content after the end of the value');
        return value;

    }

    function fail(message:String):Dynamic {

        var line = 1;
        for (i in 0...(pos < text.length ? pos : text.length)) {
            if (text.fastCodeAt(i) == '\n'.code) line++;
        }
        throw 'invalid JSON at line $line: $message';

    }

    function skipSpaces():Void {

        while (pos < text.length) {
            var c = text.fastCodeAt(pos);
            if (c == ' '.code || c == '\t'.code || c == '\n'.code || c == '\r'.code) pos++;
            else break;
        }

    }

    function parseValue():SchemaJsonValue {

        skipSpaces();
        if (pos >= text.length) fail('unexpected end of file');

        var c = text.fastCodeAt(pos);
        return switch c {
            case '{'.code: parseObject();
            case '['.code: parseArray();
            case '"'.code: JString(parseString());
            case 't'.code: expectWord('true'); JBool(true);
            case 'f'.code: expectWord('false'); JBool(false);
            case 'n'.code: expectWord('null'); JNull;
            default: parseNumber();
        }

    }

    function expectWord(word:String):Void {

        if (text.substr(pos, word.length) != word) fail('unexpected token');
        pos += word.length;

    }

    function parseObject():SchemaJsonValue {

        pos++;
        var keys:Array<String> = [];
        var values:Map<String,SchemaJsonValue> = new Map();
        skipSpaces();
        if (pos < text.length && text.fastCodeAt(pos) == '}'.code) {
            pos++;
            return JObject(keys, values);
        }
        while (true) {
            skipSpaces();
            if (pos >= text.length || text.fastCodeAt(pos) != '"'.code) fail('expected a key');
            var key = parseString();
            skipSpaces();
            if (pos >= text.length || text.fastCodeAt(pos) != ':'.code) fail('expected ":" after the key "$key"');
            pos++;
            var value = parseValue();
            if (!values.exists(key)) keys.push(key);
            values.set(key, value);
            skipSpaces();
            if (pos >= text.length) fail('unexpected end of file in an object');
            var c = text.fastCodeAt(pos);
            pos++;
            if (c == '}'.code) break;
            if (c != ','.code) fail('expected "," or "}"');
        }
        return JObject(keys, values);

    }

    function parseArray():SchemaJsonValue {

        pos++;
        var items:Array<SchemaJsonValue> = [];
        skipSpaces();
        if (pos < text.length && text.fastCodeAt(pos) == ']'.code) {
            pos++;
            return JArray(items);
        }
        while (true) {
            items.push(parseValue());
            skipSpaces();
            if (pos >= text.length) fail('unexpected end of file in an array');
            var c = text.fastCodeAt(pos);
            pos++;
            if (c == ']'.code) break;
            if (c != ','.code) fail('expected "," or "]"');
        }
        return JArray(items);

    }

    function parseString():String {

        pos++;
        var buf = new StringBuf();
        while (true) {
            if (pos >= text.length) fail('unexpected end of file in a string');
            var c = text.fastCodeAt(pos);
            if (c == '"'.code) {
                pos++;
                break;
            }
            if (c == '\\'.code) {
                pos++;
                if (pos >= text.length) fail('unexpected end of file in a string');
                var e = text.fastCodeAt(pos);
                switch e {
                    case 'n'.code: buf.add('\n');
                    case 't'.code: buf.add('\t');
                    case 'r'.code: buf.add('\r');
                    case 'b'.code: buf.addChar(8);
                    case 'f'.code: buf.addChar(12);
                    case 'u'.code:
                        var code = Std.parseInt('0x' + text.substr(pos + 1, 4));
                        if (code == null) fail('invalid unicode escape');
                        buf.add(String.fromCharCode(code));
                        pos += 4;
                    default: buf.addChar(e);
                }
                pos++;
            }
            else {
                // Copy the run of plain characters at once (keeps multi-unit characters intact)
                var start = pos;
                while (pos < text.length) {
                    var p = text.fastCodeAt(pos);
                    if (p == '"'.code || p == '\\'.code) break;
                    pos++;
                }
                buf.add(text.substring(start, pos));
            }
        }
        return buf.toString();

    }

    function parseNumber():SchemaJsonValue {

        var start = pos;
        while (pos < text.length) {
            var c = text.fastCodeAt(pos);
            if ((c >= '0'.code && c <= '9'.code) || c == '-'.code || c == '+'.code || c == '.'.code || c == 'e'.code || c == 'E'.code) pos++;
            else break;
        }
        var raw = text.substring(start, pos);
        var value = Std.parseFloat(raw);
        if (raw.length == 0 || Math.isNaN(value)) fail('unexpected token');
        return JNumber(value, raw);

    }

}

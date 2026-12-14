package ceramic;

/**
 * What a field of a type says besides its kind. Every key is optional.
 */
typedef SchemaFieldOptions = {

    /** The value the field has when nothing gives it one, as a file would write it. */
    @:optional var defaultValue:Dynamic;

    @:optional var min:Float;

    @:optional var max:Float;

    /** A text of several lines. */
    @:optional var multiline:Bool;

    /** A text that is the path of an asset: the kind of asset it names. */
    @:optional var asset:String;

    /** For a tile: the tileset it is a rectangle of. */
    @:optional var tileset:String;

    /** For a field of a type placed in a level: its value is listed in the table of contents. */
    @:optional var toc:Bool;

    /** The path of the class that declares the field, when it is not the class of the type itself (a class it extends). */
    @:optional var owner:String;

    /** `'save'` when the field keeps its value when its object comes back from a save. */
    @:optional var restore:String;

    /** The name of the converter that makes the value of the field from what a file writes (see `SchemaField.convert`). */
    @:optional var convert:String;

    /** For a table: the kind of its keys (`INT` or `STRING`). */
    @:optional var tableKey:Int;

    /** For a table: the kind of its values. */
    @:optional var tableValue:Int;

    /** For a table that is not a `Map` of Haxe: what its converter is registered as (see `SchemaField.tableType`). */
    @:optional var tableType:String;

    /** For a table whose values are of an enum of the schema: the path of that enum. */
    @:optional var tableValueTarget:String;

}

/**
 * A field of a type of the schema: its name, what it holds, and what a
 * file can say about it. Made when the project is compiled, from the
 * class of the type.
 */
@:keep
class SchemaField {

    public var name(default, null):String;

    /** What the field holds. For a list (`isArray`), what each of its items is. */
    public var kind(default, null):SchemaKind;

    /** The field holds a list of values of its kind. */
    public var isArray(default, null):Bool;

    /** The field can hold no value. */
    public var optional(default, null):Bool;

    /**
     * What the kind points to: the type of the objects for `REF` (null
     * for any type), the name of the enum for `ENUM`, the collection for
     * `ROW`. Null for the other kinds.
     */
    public var target(default, null):String;

    /** The Haxe type of the field, as a text (`"Array<game.Lamp>"`). */
    public var haxeType(default, null):String;

    /** Whether the field has a default value written with it (`defaultValue`, which can be null). */
    public var hasDefault(default, null):Bool = false;

    public var defaultValue(default, null):Dynamic = null;

    public var min(default, null):Null<Float> = null;

    public var max(default, null):Null<Float> = null;

    public var multiline(default, null):Bool = false;

    public var asset(default, null):String = null;

    public var tileset(default, null):String = null;

    public var toc(default, null):Bool = false;

    /**
     * The path of the class that declares the field: the class of the
     * type, or a class it extends (`ceramic.Visual` for the `x` of a
     * visual of the project).
     */
    public var owner(default, null):String = null;

    /** The field keeps its value when its object comes back from a save (see `Spawn`). */
    public var keptOnRestore(default, null):Bool = false;

    /**
     * The name of a converter of `App.namedConverters` that makes the value of
     * the field from what a file writes, or null. Said by
     * `@field({ convert: 'spine-slots' })`: it comes before the converter
     * of the type of the field. What gives the converter (a plugin, the
     * project) registers it under that name.
     */
    public var convert(default, null):String = null;

    /** For a table: the kind of its keys, `INT` or `STRING`. */
    public var keyKind(default, null):SchemaKind = SchemaKind.STRING;

    /** For a table: the kind of its values (`BOOL`, `INT`, `FLOAT`, `STRING`, `COLOR`, or `ENUM` for a `Map` of Haxe: `valueField.target` is then the enum). */
    public var valueKind(default, null):SchemaKind = SchemaKind.STRING;

    /**
     * For a table whose type is not a `Map` of Haxe: what the converter
     * that makes it is registered as in `App.converters`. The path of
     * the type (`ceramic.IntBoolMap`), followed by its kind of values
     * when the type has a parameter (`ceramic.IntMap<String>`). Null for
     * a `Map` of Haxe, which the schema makes itself.
     */
    public var tableType(default, null):String = null;

    /** For a table: what converts one of its values (a field of the kind of the values). */
    public var valueField(default, null):SchemaField = null;

    public function new(name:String, kind:SchemaKind, isArray:Bool, optional:Bool, ?target:String, ?haxeType:String, ?options:SchemaFieldOptions) {

        this.name = name;
        this.kind = kind;
        this.isArray = isArray;
        this.optional = optional;
        this.target = target;
        this.haxeType = haxeType;
        if (options != null) {
            if (Reflect.hasField(options, 'defaultValue')) {
                hasDefault = true;
                defaultValue = options.defaultValue;
            }
            if (Reflect.hasField(options, 'min')) min = options.min;
            if (Reflect.hasField(options, 'max')) max = options.max;
            if (options.multiline == true) multiline = true;
            if (options.asset != null) asset = options.asset;
            if (options.tileset != null) tileset = options.tileset;
            if (options.toc == true) toc = true;
            if (options.restore == 'save') keptOnRestore = true;
            if (options.owner != null) owner = options.owner;
            if (options.convert != null) convert = options.convert;
            if (Reflect.hasField(options, 'tableKey')) keyKind = options.tableKey;
            if (Reflect.hasField(options, 'tableValue')) valueKind = options.tableValue;
            if (options.tableType != null) tableType = options.tableType;
        }
        if (kind == SchemaKind.TABLE) valueField = new SchemaField(name, valueKind, false, false, options != null ? options.tableValueTarget : null);

    }

    /** Whether the field points to objects of the file it is filled from (one, or a list of them). */
    public var isReference(get, never):Bool;
    inline function get_isReference():Bool {
        return kind == SchemaKind.REF;
    }

}

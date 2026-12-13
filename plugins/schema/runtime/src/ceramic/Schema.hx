package ceramic;

/**
 * Registry of the enums and types declared in the schema of the project.
 *
 * It is filled at startup by the generated class `schema.SchemaTypes`
 * (see `GenerateSchema`), and lets data loaders find a class from the
 * name written in a data file.
 */
class Schema {

    static var types:Map<String,SchemaTypeInfo> = new Map();

    static var typeNamesByClassPath:Map<String,String> = new Map();

    static var enumValuesByName:Map<String,Array<String>> = new Map();

    static var enumNamesByClassPath:Map<String,String> = new Map();

    static var noArguments:Array<String> = [];

    /**
     * Register a type of the schema: its class, its fields and what
     * places its objects in a level. Called by the generated
     * `schema.SchemaTypes`, for a class written by hand as for a class
     * generated from a schema file.
     */
    public static function registerType(info:SchemaTypeInfo):Void {

        types.set(info.name, info);
        typeNamesByClassPath.set(Type.getClassName(info.typeClass), info.name);

    }

    /**
     * What the app knows of the type with the given name: its class, its
     * fields, what places its objects in a level. Null if there is no
     * such type.
     */
    public static function type(name:String):SchemaTypeInfo {

        return name != null ? types.get(name) : null;

    }

    /**
     * The fields whose value the constructor of a type takes, in the order
     * of its arguments. An empty array for a constructor without argument.
     */
    public static function constructorArguments(name:String):ReadOnlyArray<String> {

        var info = types.get(name);
        return info != null ? info.constructorArguments : noArguments;

    }

    /**
     * Whether a field of a type keeps its value when its object comes
     * back from a save: the data the object is created from (a level) then
     * leaves the field as the save gave it.
     *
     * It is so for a field marked `@serialize`, whose value is in the save,
     * and for any field marked `@field({ restore: 'save' })`. A field marked
     * `@field({ restore: 'level' })` is always given its value again.
     */
    public static function fieldKeptOnRestore(name:String, field:String):Bool {

        var info = types.get(name);
        var found = info != null ? info.field(field) : null;
        return found != null && found.keptOnRestore;

    }

    /**
     * Register an enum of the schema.
     * @param name Name of the enum in data files
     * @param classPath Class path of the Haxe `enum abstract` that holds its values
     * @param values Its values, in declaration order
     */
    public static function registerEnum(name:String, classPath:String, values:Array<String>):Void {

        enumValuesByName.set(name, values);
        enumNamesByClassPath.set(classPath, name);

    }

    /**
     * The class of the type with the given name, or `null` if there is none.
     */
    public static function typeClass(name:String):Class<Dynamic> {

        var info = types.get(name);
        return info != null ? info.typeClass : null;

    }

    /**
     * The name of the schema type implemented by the given class path, or `null`.
     */
    public static function typeName(classPath:String):String {

        return typeNamesByClassPath.get(classPath);

    }

    /**
     * Create an instance of the type with the given name, with the default
     * value of each field. Returns `null` if the type is unknown.
     */
    public static function create(name:String):Dynamic {

        var info = types.get(name);
        if (info == null) return null;
        return Type.createInstance(info.typeClass, []);

    }

    /**
     * The values of the enum with the given name, or `null` if there is none.
     */
    public static function enumValues(name:String):ReadOnlyArray<String> {

        return cast enumValuesByName.get(name);

    }

    /**
     * The name of the schema enum whose values are held by the given class path
     * (as written by field info: `schema.Channel`), or `null`.
     */
    public static function enumName(classPath:String):String {

        return enumNamesByClassPath.get(classPath);

    }

    /**
     * Resolve a raw value (from a data file) to a value of the given enum:
     * the matching value if there is one, whatever the case, `null` otherwise.
     */
    public static function enumValue(name:String, rawValue:String):String {

        var values = enumValuesByName.get(name);
        if (values == null || rawValue == null) return null;

        for (i in 0...values.length) {
            if (values[i] == rawValue) return values[i];
        }
        var lower = rawValue.toLowerCase();
        for (i in 0...values.length) {
            if (values[i].toLowerCase() == lower) return values[i];
        }
        return null;

    }

}

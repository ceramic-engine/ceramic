package ceramic;

/**
 * Registry of the enums and types declared in the schema of the project.
 *
 * It is filled at startup by the generated class `schema.SchemaTypes`
 * (see `GenerateSchema`), and lets data loaders find a class from the
 * name written in a data file.
 */
class Schema {

    static var typeClasses:Map<String,Class<Dynamic>> = new Map();

    static var typeNamesByClassPath:Map<String,String> = new Map();

    static var enumValuesByName:Map<String,Array<String>> = new Map();

    static var enumNamesByClassPath:Map<String,String> = new Map();

    static var typeFieldNames:Map<String,Array<String>> = new Map();

    static var typeConstructorArguments:Map<String,Array<String>> = new Map();

    static var noArguments:Array<String> = [];

    /**
     * The fields whose value the constructor of a type takes, in the order
     * of its arguments. An empty array for a constructor without argument.
     */
    public static function constructorArguments(name:String):ReadOnlyArray<String> {

        var names = typeConstructorArguments.get(name);
        return names != null ? names : noArguments;

    }

    static var typeFieldTypes:Map<String,Map<String,String>> = new Map();

    /**
     * Register a type of the schema with the class that implements it.
     * @param name Name of the type in data files
     * @param typeClass The class an object of that type is
     * @param fields Its fields with their Haxe type, in declaration order: those of
     *               the schema file, or the `@field` fields of a hand written class
     * @param constructorArguments For a hand written class whose constructor takes
     *               arguments: the field each one takes its value from
     */
    public static function registerType(name:String, typeClass:Class<Dynamic>, ?fields:Array<{name:String, type:String, ?restore:String}>, ?constructorArguments:Array<String>, ?description:String):Void {

        if (description != null) typeDescriptions.set(name, description);


        if (constructorArguments != null && constructorArguments.length > 0) {
            typeConstructorArguments.set(name, constructorArguments);
        }

        typeClasses.set(name, typeClass);
        typeNamesByClassPath.set(Type.getClassName(typeClass), name);

        if (fields != null) {
            var names:Array<String> = [];
            var types:Map<String,String> = new Map();
            var restores:Map<String,String> = new Map();
            for (field in fields) {
                names.push(field.name);
                types.set(field.name, field.type);
                if (field.restore != null) restores.set(field.name, field.restore);
            }
            typeFieldNames.set(name, names);
            typeFieldTypes.set(name, types);
            typeFieldRestores.set(name, restores);
        }

    }

    /**
     * The fields of the type with the given name, in declaration order.
     * An empty array if there is no such type.
     */
    public static function fieldNames(name:String):ReadOnlyArray<String> {

        var names = typeFieldNames.get(name);
        return names != null ? names : [];

    }

    /**
     * The Haxe type of a field of the type with the given name (`Float`,
     * `Array<game.Generator>`...), or `null` if there is no such field.
     */
    public static function fieldType(name:String, field:String):String {

        var types = typeFieldTypes.get(name);
        return types != null ? types.get(field) : null;

    }

    static var typeDescriptions:Map<String,String> = new Map();

    /**
     * What a type is, as the entry of a `.schema` file writes one, in
     * JSON: its `fields` by name (each with its `type` and its options)
     * and, under `editor`, what places an object of the type in a level
     * (size, pivot, icon). Null when the type is not registered.
     *
     * A type of a schema file has its entry as it is written. A class
     * marked `@schema` has the same thing, made from the class: the
     * options of its `@schema` and of its `@field`, and the types of its
     * fields.
     *
     * It is what lets a levels file place entities of a type it does not
     * describe itself.
     */
    public static function typeDescription(name:String):String {

        return typeDescriptions.get(name);

    }

    static var typeFieldRestores:Map<String,Map<String,String>> = new Map();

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

        var restores = typeFieldRestores.get(name);
        return restores != null && restores.get(field) == 'save';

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

        return typeClasses.get(name);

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

        var typeClass = typeClasses.get(name);
        if (typeClass == null) return null;
        return Type.createInstance(typeClass, []);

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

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

    static var enumValuesByName:Map<String,Array<String>> = new Map();

    // What each value of an enum stands for in the app, when it is not its name
    static var enumActualByName:Map<String,Array<Dynamic>> = new Map();

    static var haxeEnums:Map<String,Bool> = new Map();

    static var noArguments:Array<String> = [];

    /**
     * Register a type of the schema: its class, its fields and what
     * places its objects in a level. Called by the generated
     * `schema.SchemaTypes`, for a class written by hand as for a class
     * generated from a schema file.
     */
    public static function registerType(info:SchemaTypeInfo):Void {

        types.set(info.name, info);

    }

    /**
     * Register a class marked `@schema` from what the compiler wrote of
     * its fields (see `SchemaMacro.init()`): a visual of Ceramic a
     * fragment places, or any class the app has. A type that is already
     * registered (a class of the project, with its constructor and its
     * editor settings) is left as it is.
     */
    public static function registerCompiled(name:String):Void {

        if (types.exists(name)) return;
        var typeClass = Type.resolveClass(name);
        if (typeClass == null) return;
        // Each class says the fields it declares itself: those of the classes it extends first, as theirs
        var chain:Array<Class<Dynamic>> = [];
        var current:Class<Dynamic> = typeClass;
        while (current != null) {
            chain.unshift(current);
            current = Type.getSuperClass(current);
        }
        var fields:Array<SchemaField> = [];
        for (declaring in chain) {
            var meta:Dynamic = haxe.rtti.Meta.getType(declaring);
            var written:Array<Dynamic> = meta != null ? Reflect.field(meta, 'schemaFields') : null;
            if (written == null || written.length == 0) continue;
            var rows:Array<Array<Dynamic>> = written[0];
            var owner:String = declaring != typeClass ? Type.getClassName(declaring) : null;
            for (row in rows) {
                var kind:Int = row[1];
                var options:Dynamic = row[6];
                if (owner != null) {
                    // (a copy: what is written of a class is shared by every class that extends it)
                    var own:Dynamic = {};
                    if (options != null) for (key in Reflect.fields(options)) Reflect.setField(own, key, Reflect.field(options, key));
                    Reflect.setField(own, 'owner', owner);
                    options = own;
                }
                fields.push(new SchemaField(row[0], cast kind, row[2], row[3], row[4], row[5], options));
            }
        }
        types.set(name, new SchemaTypeInfo(name, typeClass, fields, null, null, false));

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
     * Registers an enum of the schema: its name (the path of its type)
     * and the names of its values.
     *
     * `actual` gives what each name stands for in the app when it is not
     * the name itself: the numbers of an enum abstract over `Int`. An
     * `enum` of Haxe is told with `haxeEnum`: its values are made from
     * their names. A file always writes a value by its name.
     */
    public static function registerEnum(name:String, values:Array<String>, ?actual:Array<Dynamic>, haxeEnum:Bool = false):Void {

        enumValuesByName.set(name, values);
        if (actual != null) enumActualByName.set(name, actual);
        else enumActualByName.remove(name);
        if (haxeEnum) haxeEnums.set(name, true);
        else haxeEnums.remove(name);

    }

    /**
     * What a value of an enum is in the app, from the name a file writes
     * (in any case): the name itself for an enum abstract over a text,
     * its number for one over `Int`, its value for an `enum` of Haxe.
     * A value that is no text is given back as it is. Null when the enum
     * has no value of that name.
     */
    public static function enumActual(name:String, raw:Dynamic):Dynamic {

        if (raw == null) return null;
        if (!Std.isOfType(raw, String)) return raw;
        var found:String = enumValue(name, StringTools.trim(raw));
        if (found == null) return null;
        var actual = enumActualByName.get(name);
        if (actual != null) {
            var index = enumValuesByName.get(name).indexOf(found);
            return index != -1 && index < actual.length ? actual[index] : null;
        }
        if (haxeEnums.exists(name)) {
            var resolved = Type.resolveEnum(name);
            return resolved != null ? Type.createEnum(resolved, found) : null;
        }
        return found;

    }

    /**
     * The class of the type with the given name, or `null` if there is none.
     */
    public static function typeClass(name:String):Class<Dynamic> {

        var info = types.get(name);
        return info != null ? info.typeClass : null;

    }

    /**
     * The values of the enum with the given name, or `null` if there is none.
     */
    public static function enumValues(name:String):ReadOnlyArray<String> {

        return cast enumValuesByName.get(name);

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

/// Objects from data

    /**
     * Create an object of the type with the given name. With `data`, what
     * a file gives for its fields, the arguments of its constructor are
     * taken from the fields they are named after (see
     * `constructorArguments()`). The other fields keep the default of the
     * class until `fill()`. Returns `null` if the type is unknown.
     * @param data The values of its fields by name, as a file writes them, or null
     */
    public static function create(name:String, ?data:Dynamic):Dynamic {

        var info = types.get(name);
        if (info == null) return null;
        var arguments:Array<Dynamic> = [];
        for (argument in info.constructorArguments) {
            var field = info.field(argument);
            var given = data != null && Reflect.hasField(data, argument);
            arguments.push(given && field != null && field.kind != SchemaKind.REF && field.kind != SchemaKind.ROW ? convert(field, Reflect.field(data, argument)) : null);
        }
        return Type.createInstance(info.typeClass, arguments);

    }

    /**
     * Give an object of a type the values a file gives for its fields:
     * each one is made a value of the kind of its field, an id is
     * replaced by the object (`REF`) or the row (`ROW`) the `context`
     * finds for it, and a field whose type has a converter (a texture, a
     * font: see `App.converters`) goes through it. A field the data says
     * nothing of keeps the value it has.
     *
     * @param object The object to fill
     * @param name The name of its type
     * @param data The values of its fields by name, as a file writes them
     * @param context What finds the objects behind ids, and the assets to load from
     * @param skip Names of fields to leave as they are
     * @param done Called once every field is filled: a field that loads an asset is filled later
     */
    public static function fill(object:Dynamic, name:String, data:Dynamic, ?context:SchemaContext, ?skip:Array<String>, ?done:Void->Void):Void {

        var info = types.get(name);
        if (info == null || object == null || data == null) {
            if (done != null) done();
            return;
        }
        if (context == null) context = defaultContext();

        // One more than the pending conversions, so that `done` cannot be
        // called before every field has been walked through
        var pending = 1;
        var finished = false;
        function release() {
            pending--;
            if (pending == 0 && !finished) {
                finished = true;
                if (done != null) done();
            }
        }

        for (field in info.fields) {
            var fieldName = field.name;
            if (!Reflect.hasField(data, fieldName)) continue;
            if (skip != null && skip.indexOf(fieldName) != -1) continue;
            var raw:Dynamic = Reflect.field(data, fieldName);
            // The converter that makes the value: the one the field names, or else the one of its type
            // (an asset is loaded by the converter of its class, a table that is no `Map` of Haxe is made by the one of its type)
            var converter:ConvertField<Dynamic,Dynamic> = null;
            if (field.convert != null) {
                converter = ceramic.App.app.namedConverters.get(field.convert);
                if (converter == null) ceramic.Shortcuts.log.warning('Schema: no converter is registered as ${field.convert} (field $fieldName of $name)');
            }
            if (converter == null) {
                switch field.kind {
                    case OTHER | ASSET:
                        if (field.haxeType != null) converter = ceramic.App.app.converters.get(field.haxeType);
                    case TABLE:
                        if (field.tableType != null) {
                            converter = ceramic.App.app.converters.get(field.tableType);
                            if (converter == null) {
                                ceramic.Shortcuts.log.warning('Schema: no converter is registered for ${field.tableType} (field $fieldName of $name)');
                                continue;
                            }
                        }
                    default:
                }
            }
            if (converter != null) {
                pending++;
                // (a table is given with its values converted already: a color as a number...)
                var given:Dynamic = field.kind == TABLE ? plainTable(field, raw) : raw;
                converter.basicToField(object, fieldName, context.assets, given, function(converted:Dynamic) {
                    if (!Std.isOfType(object, Entity) || !(object : Entity).destroyed) Reflect.setProperty(object, fieldName, converted);
                    release();
                });
                continue;
            }
            switch field.kind {
                case REF | ROW:
                    Reflect.setProperty(object, fieldName, resolve(field, raw, context));
                case OTHER | ASSET:
                    // (an enum of the code that the schema does not know: its value by name)
                    if (field.haxeType != null && Std.isOfType(raw, String)) {
                        var resolvedEnum = Type.resolveEnum(field.haxeType);
                        if (resolvedEnum != null) {
                            var text:String = raw;
                            for (constructName in Type.getEnumConstructs(resolvedEnum)) {
                                if (constructName.toLowerCase() == text.toLowerCase()) {
                                    raw = Type.createEnum(resolvedEnum, constructName);
                                    break;
                                }
                            }
                        }
                    }
                    Reflect.setProperty(object, fieldName, raw);
                case ENUM:
                    var value:Dynamic = convert(field, raw);
                    // (a name the enum does not have: the field keeps the value it has, the one of its class for a new object)
                    if (value == null && raw != null && !field.isArray) {
                        ceramic.Shortcuts.log.warning('Schema: ${field.target} has no value named $raw (field $fieldName of $name)');
                    }
                    else Reflect.setProperty(object, fieldName, value);
                default:
                    Reflect.setProperty(object, fieldName, convert(field, raw));
            }
        }

        release();

    }

    /**
     * Create the components a file describes for an object, each one
     * filled like any object of a type of the schema (see `fill()`):
     *
     * ```json
     * "components": {
     *     "hover": { "type": "Hover", "fields": { "scaleOver": 1.2, "target": "title" } },
     *     "pulse": "Pulse"
     * }
     * ```
     *
     * - `type` is the name of a type of the schema whose class is a `Component`;
     * - `fields` are the values of its fields (`props` is read as well);
     * - an entry that is a text is a type without values.
     *
     * The components are not attached: `done` gets them by name once each
     * one is filled, and what asked for them attaches them.
     *
     * @param description The components by name, as a file writes them, or null
     * @param context What finds the objects behind ids, and the assets to load from
     * @param done Called with the components by name (null when there is no description)
     */
    public static function createComponents(description:Dynamic, ?context:SchemaContext, done:Map<String,Component>->Void):Void {

        if (description == null) {
            done(null);
            return;
        }
        if (context == null) context = defaultContext();

        var value = new Map<String,Component>();
        var pending = 1;
        var finished = false;
        function release() {
            pending--;
            if (pending == 0 && !finished) {
                finished = true;
                done(value);
            }
        }

        for (name in Reflect.fields(description)) {
            var entry:Dynamic = Reflect.field(description, name);
            if (entry == null) continue;
            var typeName:String = null;
            var data:Dynamic = null;
            if (Std.isOfType(entry, String)) {
                typeName = entry;
            }
            else {
                typeName = Reflect.field(entry, 'type');
                data = Reflect.hasField(entry, 'fields') ? Reflect.field(entry, 'fields') : Reflect.field(entry, 'props');
            }
            if (typeName == null) {
                ceramic.Shortcuts.log.warning('Component $name has no type');
                continue;
            }
            var info = types.get(typeName);
            if (info == null) {
                ceramic.Shortcuts.log.warning('Component $name: no type of the schema is named $typeName');
                continue;
            }
            var created:Dynamic = create(typeName, data);
            if (!Std.isOfType(created, Component) || !Std.isOfType(created, Entity)) {
                ceramic.Shortcuts.log.warning('Component $name: type $typeName is not a component');
                continue;
            }
            // (by name: the interface only lets the name be read, which a target that checks it refuses to go around)
            Reflect.setField(created, 'initializerName', typeName);
            var component:Component = created;
            value.set(name, component);
            if (data != null) {
                pending++;
                fill(created, typeName, data, context, cast info.constructorArguments, release);
            }
        }

        release();

    }

    /**
     * The ids the components a file describes point to, through their
     * fields of kind `REF` (see `eachReference()`).
     */
    public static function eachComponentReference(description:Dynamic, found:(field:SchemaField, id:String)->Void):Void {

        if (description == null) return;
        for (name in Reflect.fields(description)) {
            var entry:Dynamic = Reflect.field(description, name);
            if (entry == null || Std.isOfType(entry, String)) continue;
            var typeName:Dynamic = Reflect.field(entry, 'type');
            if (typeName == null || !Std.isOfType(typeName, String)) continue;
            eachReference(typeName, Reflect.hasField(entry, 'fields') ? Reflect.field(entry, 'fields') : Reflect.field(entry, 'props'), found);
        }

    }

    /**
     * The ids the data of an object points to, through its fields of kind
     * `REF`: `found` is called with the field and each id, in the order of
     * the fields and of the lists.
     */
    public static function eachReference(name:String, data:Dynamic, found:(field:SchemaField, id:String)->Void):Void {

        var info = types.get(name);
        if (info == null || data == null) return;
        for (field in info.fields) {
            if (field.kind != SchemaKind.REF || !Reflect.hasField(data, field.name)) continue;
            var raw:Dynamic = Reflect.field(data, field.name);
            if (raw == null) continue;
            if (Std.isOfType(raw, String)) {
                found(field, raw);
            }
            else if (Std.isOfType(raw, Array)) {
                var ids:Array<Dynamic> = raw;
                for (id in ids) if (id != null && Std.isOfType(id, String)) found(field, id);
            }
        }

    }

    /**
     * What `data` gives for the fields of kind `REF` of a type, and nothing
     * else: to give an object its references again (see `fill()`).
     */
    public static function referenceData(name:String, data:Dynamic):Dynamic {

        var result:haxe.DynamicAccess<Dynamic> = {};
        var info = types.get(name);
        if (info == null || data == null) return result;
        for (field in info.fields) {
            if (field.kind != SchemaKind.REF || !Reflect.hasField(data, field.name)) continue;
            result.set(field.name, Reflect.field(data, field.name));
        }
        return result;

    }

    /**
     * The value of a field that is not an id, from what a file writes for
     * it: a number, a color from `"#RRGGBB"`, the value of an enum from
     * its name, a point, a tile, or a list of them. A text where a number
     * or a boolean is expected is read as one, the way a CSV writes them.
     */
    public static function convert(field:SchemaField, raw:Dynamic):Dynamic {

        if (field.isArray) {
            if (raw == null || !Std.isOfType(raw, Array)) return raw == null ? null : [];
            var items:Array<Dynamic> = raw;
            return [for (item in items) convertOne(field, item)];
        }
        return convertOne(field, raw);

    }

    /**
     * What a file writes for a table, with each value converted to the
     * kind of the values of the table: an object whose keys are texts, as
     * a file writes them. Null when the file gives no table.
     */
    public static function plainTable(field:SchemaField, raw:Dynamic):Dynamic {

        if (raw == null || !Reflect.isObject(raw) || Std.isOfType(raw, String) || Std.isOfType(raw, Array)) return null;
        var plain:Dynamic = {};
        for (key in Reflect.fields(raw)) {
            Reflect.setField(plain, key, field.valueField != null ? convertOne(field.valueField, Reflect.field(raw, key)) : Reflect.field(raw, key));
        }
        return plain;

    }

    /**
     * The `Map` of Haxe a table is, from what a file writes for it: its
     * keys are texts or integers, its values of the kind the field says.
     */
    static function mapOf(field:SchemaField, raw:Dynamic):Dynamic {

        var plain:Dynamic = plainTable(field, raw);
        if (plain == null) return null;
        var keys = Reflect.fields(plain);
        // Values of an enum: the map of what the enum is in the app (a text, a number, or a value of an enum of Haxe)
        if (field.valueKind == SchemaKind.ENUM && field.valueField != null) {
            var enumName = field.valueField.target;
            var numbers = enumActualByName.exists(enumName);
            if (haxeEnums.exists(enumName)) {
                if (field.keyKind == SchemaKind.INT) {
                    var map = new haxe.ds.IntMap<Dynamic>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
                }
                var map = new haxe.ds.StringMap<Dynamic>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
            }
            if (field.keyKind == SchemaKind.INT) {
                if (numbers) {
                    var map = new haxe.ds.IntMap<Int>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
                }
                var map = new haxe.ds.IntMap<String>();
                for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                return map;
            }
            if (numbers) {
                var map = new haxe.ds.StringMap<Int>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
            }
            var map = new haxe.ds.StringMap<String>();
            for (key in keys) map.set(key, Reflect.field(plain, key));
            return map;
        }
        // (each kind of values has its own map: a target with real generics tells them apart)
        if (field.keyKind == SchemaKind.INT) {
            switch field.valueKind {
                case BOOL:
                    var map = new haxe.ds.IntMap<Bool>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
                case INT | COLOR:
                    var map = new haxe.ds.IntMap<Int>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
                case FLOAT:
                    var map = new haxe.ds.IntMap<Float>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
                default:
                    var map = new haxe.ds.IntMap<String>();
                    for (key in keys) map.set(intKey(key), Reflect.field(plain, key));
                    return map;
            }
        }
        switch field.valueKind {
            case BOOL:
                var map = new haxe.ds.StringMap<Bool>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
            case INT | COLOR:
                var map = new haxe.ds.StringMap<Int>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
            case FLOAT:
                var map = new haxe.ds.StringMap<Float>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
            default:
                var map = new haxe.ds.StringMap<String>();
                for (key in keys) map.set(key, Reflect.field(plain, key));
                return map;
        }

    }

    static inline function intKey(key:String):Int {

        var parsed:Null<Int> = Std.parseInt(key);
        return parsed != null ? parsed : 0;

    }

    static function convertOne(field:SchemaField, raw:Dynamic):Dynamic {

        if (raw == null) return null;
        switch field.kind {
            case INT:
                if (Std.isOfType(raw, Int) || Std.isOfType(raw, Float)) return Std.int(raw);
                var parsed:Null<Int> = Std.parseInt(StringTools.trim('' + raw));
                return parsed != null ? parsed : 0;
            case FLOAT:
                if (Std.isOfType(raw, Int) || Std.isOfType(raw, Float)) return (raw : Float);
                var parsed = Std.parseFloat(StringTools.replace(StringTools.trim('' + raw), ',', '.'));
                return Math.isNaN(parsed) ? 0.0 : parsed;
            case BOOL:
                if (Std.isOfType(raw, Bool)) return raw;
                var text = StringTools.trim('' + raw).toLowerCase();
                return text != '' && text != '0' && text != 'false' && text != 'no';
            case STRING:
                return '' + raw;
            case COLOR:
                if (Std.isOfType(raw, Int) || Std.isOfType(raw, Float)) return Std.int(raw);
                var text = StringTools.trim('' + raw);
                if (StringTools.startsWith(text, '#') || StringTools.startsWith(text, '0x')) return (Color.fromString(text) : Int);
                var parsed:Null<Int> = Std.parseInt(text);
                return parsed != null ? parsed : 0;
            case ENUM:
                return enumActual(field.target, raw);
            case POINT:
                if (Std.isOfType(raw, Point)) return raw;
                return new Point(numberOf(raw, 'x'), numberOf(raw, 'y'));
            case TILE:
                if (Std.isOfType(raw, SchemaTile)) return raw;
                var width = Reflect.hasField(raw, 'w') ? numberOf(raw, 'w') : numberOf(raw, 'width');
                var height = Reflect.hasField(raw, 'h') ? numberOf(raw, 'h') : numberOf(raw, 'height');
                var tileset:Dynamic = Reflect.field(raw, 'tileset');
                var image:Dynamic = Reflect.field(raw, 'image');
                return new SchemaTile(tileset != null ? '' + tileset : field.tileset, Std.int(numberOf(raw, 'x')), Std.int(numberOf(raw, 'y')), Std.int(width), Std.int(height), image != null ? '' + image : null);
            case TABLE:
                // (a table that is no `Map` of Haxe is made by its converter: here, what the file writes with its values converted)
                return field.tableType == null ? mapOf(field, raw) : plainTable(field, raw);
            default:
                return raw;
        }

    }

    static function numberOf(holder:Dynamic, key:String):Float {

        var value:Dynamic = Reflect.field(holder, key);
        return value != null && (Std.isOfType(value, Int) || Std.isOfType(value, Float)) ? (value : Float) : 0;

    }

    /** What a field of kind `REF` or `ROW` holds for what a file writes: the object of an id, or the objects of a list of ids (the ones that are found). */
    static function resolve(field:SchemaField, raw:Dynamic, context:SchemaContext):Dynamic {

        inline function one(id:Dynamic):Dynamic {
            return id == null || !Std.isOfType(id, String) ? null : (field.kind == SchemaKind.ROW ? context.row(field.target, id) : context.reference(field, id));
        }
        if (field.isArray) {
            var objects:Array<Dynamic> = [];
            if (raw != null && Std.isOfType(raw, Array)) {
                var ids:Array<Dynamic> = raw;
                for (id in ids) {
                    var found:Dynamic = one(id);
                    if (found != null) objects.push(found);
                }
            }
            return objects;
        }
        return one(raw);

    }

/// Objects created from a file, by id

    static var spawnedById:Map<String,Dynamic> = new Map();

    // Only for an id that several objects were created from
    static var spawnedLists:Map<String,Array<Dynamic>> = new Map();

    /**
     * The object created from what has the given id in a file of the
     * project: an entity of a level, an item of a fragment. Null when
     * there is none (yet, or anymore).
     *
     * When the same fragment is displayed several times, each of them
     * creates its own objects from the same items: this gives the last
     * one created, and `spawnedAll()` gives all of them.
     */
    public static function spawned(id:String):Dynamic {

        if (id == null) return null;
        var object:Dynamic = spawnedById.get(id);
        if (object != null && Std.isOfType(object, Entity) && (object : Entity).destroyed) {
            // Destroyed by something else than what created it
            unregisterSpawned(id, object);
            object = spawnedById.get(id);
        }
        return object;

    }

    /**
     * Every object created from what has the given id (see `spawned()`),
     * in the order they were created.
     */
    public static function spawnedAll(id:String):Array<Dynamic> {

        var one:Dynamic = spawned(id);
        if (one == null) return [];
        var list = spawnedLists.get(id);
        if (list == null) return [one];
        return [for (object in list) if (!Std.isOfType(object, Entity) || !(object : Entity).destroyed) object];

    }

    /**
     * Called by what creates an object from a file (a level, a fragment),
     * so that `spawned()` finds it.
     */
    public static function registerSpawned(id:String, object:Dynamic):Void {

        if (id == null || object == null) return;
        var previous:Dynamic = spawnedById.get(id);
        if (previous != null && previous != object) {
            var list = spawnedLists.get(id);
            if (list == null) {
                list = [previous];
                spawnedLists.set(id, list);
            }
            if (list.indexOf(object) == -1) list.push(object);
        }
        spawnedById.set(id, object);

    }

    /**
     * Called by what created an object from a file when the object goes away.
     */
    public static function unregisterSpawned(id:String, object:Dynamic):Void {

        if (id == null) return;
        var list = spawnedLists.get(id);
        if (list != null) {
            list.remove(object);
            if (list.length == 0) {
                spawnedLists.remove(id);
                spawnedById.remove(id);
            }
            else {
                spawnedById.set(id, list[list.length - 1]);
                if (list.length == 1) spawnedLists.remove(id);
            }
        }
        else if (spawnedById.get(id) == object) {
            spawnedById.remove(id);
        }

    }

    static var sharedContext:SchemaContext = null;

    static function defaultContext():SchemaContext {

        if (sharedContext == null) sharedContext = new SchemaContext();
        return sharedContext;

    }

}

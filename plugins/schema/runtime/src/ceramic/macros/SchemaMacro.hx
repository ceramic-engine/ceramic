package ceramic.macros;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

using StringTools;
#end

/**
 * Registers the hand written classes of a project that are types of the
 * schema: those marked `@schema`, with their fields marked `@field`.
 *
 * ```haxe
 * @schema({ name: 'Door' })
 * class DoorState extends Model {
 *     @field public var locked:Bool = false;
 *     @field({ min: 0, max: 5 }) public var openDuration:Float = 0.4;
 * }
 * ```
 *
 * The build tools find the source files that hold such classes and list
 * their modules in the generated `schema.SchemaTypes`, which calls
 * `register()` with them. Listing them there is also what makes the
 * compiler read a class nothing else of the project refers to.
 */
class SchemaMacro {

    /**
     * Expands to the registration of every `@schema` class and enum of the
     * given modules.
     * @param modules Module paths (`game.model.DoorState`), as constant strings
     * @param taken Names of the types and enums of the `.schema` files, as constant
     *              strings: a class cannot have one of them
     * @param paths The class generated for each name of `taken`, in the same order:
     *              a field of a class whose type is one of them points to its name
     */
    macro public static function register(modules:Expr, ?taken:Expr, ?paths:Expr):Expr {

        var pos = Context.currentPos();
        var exprs:Array<Expr> = [];
        var names:Map<String,String> = new Map();
        var takenNames = strings(taken);
        var takenPaths = strings(paths);
        generatedNames = new Map();
        for (i in 0...takenNames.length) {
            names.set(takenNames[i], 'a schema file');
            if (i < takenPaths.length) generatedNames.set(takenPaths[i], takenNames[i]);
        }

        for (module in strings(modules)) {
            var types:Array<Type> = null;
            try {
                types = Context.getModule(module);
            }
            catch (e:Dynamic) {
                Context.error('Schema: the module $module could not be read: $e', pos);
            }
            for (type in types) {
                switch type {
                    case TInst(ref, _):
                        var classType = ref.get();
                        var meta = classType.meta.extract('schema');
                        if (meta.length == 0) continue;
                        var path = pathOf(classType.pack, classType.name);
                        var name = nameOf(meta[0], classType.name);
                        claim(names, name, path, classType.pos);
                        // The fields are given their values by name: none of them can be removed as unused
                        if (!classType.meta.has(':keep')) classType.meta.add(':keep', [], classType.pos);
                        var fields:Array<Expr> = [];
                        var fieldNames = new Map<String,Bool>();
                        collectFields(classType, fields, fieldNames);
                        var arguments = constructorArguments(classType, fieldNames, path);
                        // (a class of a module that is not named after it is reached through the module)
                        var modulePath = classType.module;
                        var reached = modulePath == path || modulePath.endsWith('.' + classType.name) || modulePath == classType.name
                            ? modulePath : modulePath + '.' + classType.name;
                        var typeExpr = Context.parse(reached, pos);
                        var description = descriptionOf(classType, meta[0]);
                        exprs.push(macro ceramic.Schema.registerType($v{name}, $typeExpr, $a{fields}, $v{arguments}, $v{description}));

                    case TAbstract(ref, _):
                        var abstractType = ref.get();
                        var meta = abstractType.meta.extract('schema');
                        if (meta.length == 0) continue;
                        var path = pathOf(abstractType.pack, abstractType.name);
                        var name = nameOf(meta[0], abstractType.name);
                        claim(names, name, path, abstractType.pos);
                        if (!abstractType.meta.has(':enum')) {
                            Context.error('Schema: $path is marked @schema but is not an enum abstract', abstractType.pos);
                        }
                        var values:Array<Expr> = [];
                        if (abstractType.impl != null) {
                            for (field in abstractType.impl.get().statics.get()) {
                                if (field.meta.has(':enum') && field.meta.has(':impl')) {
                                    values.push(macro $v{field.name});
                                }
                            }
                        }
                        exprs.push(macro ceramic.Schema.registerEnum($v{name}, $v{path}, $a{values}));

                    default:
                }
            }
        }

        return macro $b{exprs};

    }

    /**
     * The text of a Haxe type that names a class of the project by the
     * name of its type: `pattern` with its `%` replaced by the path of the
     * class (`typeString("Array<%>", "Door")` is `"Array<game.DoorState>"`): the text the app
     * knows the type by when it runs.
     */
    macro public static function typeString(pattern:Expr, name:Expr):Expr {

        var found = classNamed(constant(name), Context.currentPos());
        return macro $v{constant(pattern).replace('%', found.path)};

    }

    /** A value of an enum of the project, the enum told by the name of its type. */
    macro public static function enumValue(name:Expr, value:Expr):Expr {

        var pos = Context.currentPos();
        var found = classNamed(constant(name), pos);
        var wanted = constant(value);
        if (found.values.indexOf(wanted) == -1) {
            Context.error('Schema: the enum ' + constant(name) + ' (' + found.path + ') has no value ' + wanted, pos);
        }
        return Context.parse(found.reached + '.' + wanted, pos);

    }

    /** The first value of an enum of the project, the enum told by the name of its type. */
    macro public static function firstValue(name:Expr):Expr {

        var pos = Context.currentPos();
        var found = classNamed(constant(name), pos);
        if (found.values.length == 0) {
            Context.error('Schema: ' + constant(name) + ' (' + found.path + ') is not an enum with values', pos);
        }
        return Context.parse(found.reached + '.' + found.values[0], pos);

    }

#if macro

    static function strings(expr:Null<Expr>):Array<String> {

        var result:Array<String> = [];
        if (expr == null) return result;
        switch expr.expr {
            case EArrayDecl(values):
                for (value in values) {
                    switch value.expr {
                        case EConst(CString(text, _)): result.push(text);
                        default: Context.error('Schema: a constant string is expected', value.pos);
                    }
                }
            case EConst(CIdent('null')):
            default:
                Context.error('Schema: an array of constant strings is expected', expr.pos);
        }
        return result;

    }

    /** What `ceramic.SchemaType<"Name">` is: the class or the enum of the project of that name. */
    public static function buildType():haxe.macro.Type {

        var pos = Context.currentPos();
        switch Context.getLocalType() {
            case TInst(_, [TInst(_.get() => { kind: KExpr({ expr: EConst(CString(name)) }) }, _)]):
                return classNamed(name, pos).type;
            default:
                Context.error('Schema: SchemaType takes the name of a type, as a constant string', pos);
                return null;
        }

    }

    static function constant(expr:Expr):String {

        return switch expr.expr {
            case EConst(CString(value)): value;
            default: Context.error('Schema: a constant string is expected', expr.pos);
        }

    }

    /** The classes and enums of the project marked `@schema`, by the name of their type. Null before they were looked for. */
    static var classesByName:Map<String,{path:String, reached:String, type:Type, values:Array<String>}> = null;

    /**
     * The class or the enum of the project marked `@schema` under a name.
     * They are looked for once, in the modules the generated
     * `schema.SchemaTypes` lists.
     */
    static function classNamed(name:String, pos:Position):{path:String, reached:String, type:Type, values:Array<String>} {

        if (classesByName == null) {
            var byName = new Map<String,{path:String, reached:String, type:Type, values:Array<String>}>();
            var modules:Array<String> = [];
            try {
                switch Context.getType('schema.SchemaTypes') {
                    case TInst(ref, _):
                        for (meta in ref.get().meta.extract(':schemaModules')) {
                            for (param in meta.params) modules.push(constant(param));
                        }
                    default:
                }
            }
            catch (e:Dynamic) {}
            for (module in modules) {
                var types:Array<Type> = try Context.getModule(module) catch (e:Dynamic) [];
                for (type in types) {
                    switch type {
                        case TInst(ref, _):
                            var classType = ref.get();
                            var meta = classType.meta.extract('schema');
                            if (meta.length == 0) continue;
                            byName.set(nameOf(meta[0], classType.name), { path: pathOf(classType.pack, classType.name), reached: reachedPath(classType.module, classType.pack, classType.name), type: type, values: [] });
                        case TAbstract(ref, _):
                            var abstractType = ref.get();
                            var meta = abstractType.meta.extract('schema');
                            if (meta.length == 0) continue;
                            var values:Array<String> = [];
                            if (abstractType.impl != null) {
                                for (field in abstractType.impl.get().statics.get()) {
                                    if (field.meta.has(':enum') && field.meta.has(':impl')) values.push(field.name);
                                }
                            }
                            byName.set(nameOf(meta[0], abstractType.name), { path: pathOf(abstractType.pack, abstractType.name), reached: reachedPath(abstractType.module, abstractType.pack, abstractType.name), type: type, values: values });
                        default:
                    }
                }
            }
            classesByName = byName;
            // (looked for again at the next compilation: a compilation server keeps what is static)
            Context.onAfterTyping(_ -> classesByName = null);
        }
        var found = classesByName.get(name);
        if (found == null) {
            Context.error('Schema: no class of the project is marked @schema under the name "' + name + '" (a field of a schema file points to it)', pos);
        }
        return found;

    }

    /** The path a type is reached by in code: a type of a module that is not named after it is reached through the module. */
    static function reachedPath(module:String, pack:Array<String>, name:String):String {

        var path = pathOf(pack, name);
        return module == path || module.endsWith('.' + name) || module == name ? module : module + '.' + name;

    }

    /** The name of the type or the enum of a schema file each generated class is the one of, by its path. */
    static var generatedNames:Map<String,String> = new Map();

    static function pathOf(pack:Array<String>, name:String):String {

        return pack.length > 0 ? pack.join('.') + '.' + name : name;

    }

    /**
     * The name of a type in data files: the `name` of its `@schema`, or the name of its class.
     */
    /**
     * Whether a variable is where a model keeps the value of one of its
     * fields (`unobservedGold` for `gold`): it carries the marks of the
     * field, and is not a field of the schema itself.
     */
    static function isKeptCopy(classType:ClassType, field:ClassField):Bool {

        var name = field.name;
        if (!name.startsWith('unobserved') || name.length <= 10) return false;
        var of = name.charAt(10).toLowerCase() + name.substr(11);
        for (other in classType.fields.get()) {
            if (other.name == of) return true;
        }
        return false;

    }

    /**
     * A class as the entry of a `.schema` file would write it, in JSON:
     * the options of its `@schema` (its `editor` among them), and its
     * fields with the type a schema gives them and the options of their
     * `@field`. A field whose type a schema has no name for is left out.
     */
    static function descriptionOf(classType:ClassType, meta:MetadataEntry):String {

        var parts:Array<String> = [];
        if (meta.params != null && meta.params.length > 0) {
            switch meta.params[0].expr {
                case EObjectDecl(options):
                    for (option in options) {
                        if (option.field == 'name') continue;
                        parts.push(haxe.Json.stringify(option.field) + ':' + jsonOf(option.expr));
                    }
                default:
            }
        }
        var fields:Array<String> = [];
        describeFields(classType, fields, new Map());
        parts.push('"fields":{' + fields.join(',') + '}');
        return '{' + parts.join(',') + '}';

    }

    static function describeFields(classType:ClassType, into:Array<String>, seen:Map<String,Bool>):Void {

        if (classType.superClass != null) describeFields(classType.superClass.t.get(), into, seen);
        for (field in classType.fields.get()) {
            if (!field.meta.has('field') || seen.exists(field.name) || isKeptCopy(classType, field)) continue;
            seen.set(field.name, true);
            var typed = schemaTypeOf(field.type);
            if (typed == null) continue;
            var entry:Array<String> = typed.keys;
            // A field given a collection holds a row of it, not an object placed somewhere
            var collection = collectionOf(field);
            if (collection != null) {
                if (entry[0] == '"type":"Ref"') entry = ['"type":"Row"'];
                else if (entry[0] == '"type":"Array"' && entry.length > 1 && entry[1].startsWith('"of":{"type":"Ref"')) {
                    entry = ['"type":"Array"', '"of":{"type":"Row","collection":' + haxe.Json.stringify(collection) + '}'];
                }
            }
            if (typed.optional) entry.push('"optional":true');
            for (meta in field.meta.extract('field')) {
                if (meta.params == null || meta.params.length == 0) continue;
                switch meta.params[0].expr {
                    case EObjectDecl(options):
                        for (option in options) {
                            // (said by the type of the field already)
                            if (option.field == 'type' || option.field == 'of' || option.field == 'enum' || option.field == 'to') continue;
                            // (said with the items of a list of rows)
                            if (option.field == 'collection' && entry[0] == '"type":"Array"') continue;
                            entry.push(haxe.Json.stringify(option.field) + ':' + jsonOf(option.expr));
                        }
                    default:
                }
            }
            into.push(haxe.Json.stringify(field.name) + ':{' + entry.join(',') + '}');
        }

    }

    /** The collection the `@field` of a field names, or null. */
    static function collectionOf(field:ClassField):Null<String> {

        for (meta in field.meta.extract('field')) {
            if (meta.params == null || meta.params.length == 0) continue;
            switch meta.params[0].expr {
                case EObjectDecl(options):
                    for (option in options) {
                        if (option.field != 'collection') continue;
                        switch option.expr.expr {
                            case EConst(CString(value)): return value;
                            default:
                        }
                    }
                default:
            }
        }
        return null;

    }

    /**
     * The type a schema gives a field of a Haxe type, as the keys of its
     * entry (`"type":"Enum","enum":"Mood"`), or null when it has none.
     */
    static function schemaTypeOf(type:Type):Null<{keys:Array<String>, optional:Bool}> {

        return switch type {
            case TAbstract(ref, params):
                var abstractType = ref.get();
                var path = pathOf(abstractType.pack, abstractType.name);
                switch path {
                    case 'Null':
                        var inner = schemaTypeOf(params[0]);
                        inner != null ? { keys: inner.keys, optional: true } : null;
                    case 'Int': { keys: ['"type":"Int"'], optional: false };
                    case 'Float': { keys: ['"type":"Float"'], optional: false };
                    case 'Bool': { keys: ['"type":"Bool"'], optional: false };
                    case 'ceramic.Color': { keys: ['"type":"Color"'], optional: false };
                    default:
                        var named = abstractType.meta.extract('schema');
                        if (named.length > 0 && abstractType.meta.has(':enum')) {
                            { keys: ['"type":"Enum"', '"enum":' + haxe.Json.stringify(nameOf(named[0], abstractType.name))], optional: false };
                        }
                        // An enum of a schema file, by the class generated for it
                        else if (generatedNames.exists(path)) {
                            { keys: ['"type":"Enum"', '"enum":' + haxe.Json.stringify(generatedNames.get(path))], optional: false };
                        }
                        else null;
                }
            case TInst(ref, params):
                var classType = ref.get();
                var path = pathOf(classType.pack, classType.name);
                switch path {
                    case 'String': { keys: ['"type":"String"'], optional: false };
                    case 'ceramic.Point': { keys: ['"type":"Point"'], optional: false };
                    case 'ceramic.SchemaTile': { keys: ['"type":"Tile"'], optional: false };
                    case 'Array':
                        var inner = schemaTypeOf(params[0]);
                        inner != null ? { keys: ['"type":"Array"', '"of":{' + inner.keys.join(',') + '}'], optional: false } : null;
                    default:
                        var named = classType.meta.extract('schema');
                        // A field that holds an object of a type of the schema points to it
                        if (named.length > 0) { keys: ['"type":"Ref"', '"to":' + haxe.Json.stringify(nameOf(named[0], classType.name))], optional: true };
                        // A type of a schema file, by the class generated for it
                        else if (generatedNames.exists(path)) { keys: ['"type":"Ref"', '"to":' + haxe.Json.stringify(generatedNames.get(path))], optional: true };
                        else null;
                }
            case TType(ref, params):
                schemaTypeOf(Context.follow(type, true));
            case TLazy(f):
                schemaTypeOf(f());
            default: null;
        }

    }

    /** A constant of the code as JSON: what the options of `@schema` and `@field` are made of. */
    static function jsonOf(expr:Expr):String {

        return switch expr.expr {
            case EConst(CString(text, _)): haxe.Json.stringify(text);
            case EConst(CInt(text)) | EConst(CFloat(text)): text;
            case EConst(CIdent('true')): 'true';
            case EConst(CIdent('false')): 'false';
            case EConst(CIdent('null')): 'null';
            case EUnop(OpNeg, false, inner): '-' + jsonOf(inner);
            case EArrayDecl(values): '[' + [for (value in values) jsonOf(value)].join(',') + ']';
            case EObjectDecl(fields): '{' + [for (field in fields) haxe.Json.stringify(field.field) + ':' + jsonOf(field.expr)].join(',') + '}';
            case EParenthesis(inner): jsonOf(inner);
            default: Context.error('Schema: an option of @schema or @field is a constant (a number, a text, true, false, a list or an object of them)', expr.pos);
        }

    }

    /**
     * What a field does when its object comes back from a save: `save`
     * when it keeps what the save gave it, `level` when it is given its
     * value again. Said by `@field({ restore: ... })`, and otherwise `save`
     * for a field marked `@serialize`, whose value is in the save.
     */
    static function restoreOf(field:ClassField, serialized:Bool):String {

        for (meta in field.meta.extract('field')) {
            if (meta.params == null || meta.params.length == 0) continue;
            switch meta.params[0].expr {
                case EObjectDecl(options):
                    for (option in options) {
                        if (option.field != 'restore') continue;
                        switch option.expr.expr {
                            case EConst(CString(text, _)) if (text == 'save' || text == 'level'): return text;
                            default: Context.error('Schema: restore is \'save\' or \'level\'', option.expr.pos);
                        }
                    }
                default:
            }
        }
        return serialized ? 'save' : 'level';

    }

    static function nameOf(meta:MetadataEntry, fallback:String):String {

        if (meta.params != null && meta.params.length > 0) {
            switch meta.params[0].expr {
                case EObjectDecl(fields):
                    for (field in fields) {
                        if (field.field == 'name') {
                            switch field.expr.expr {
                                case EConst(CString(text, _)): return text;
                                default: Context.error('Schema: the name of a type must be a constant string', field.expr.pos);
                            }
                        }
                    }
                default:
                    Context.error('Schema: the parameter of @schema must be an object, as in @schema({ name: \'Door\' })', meta.params[0].pos);
            }
        }
        return fallback;

    }

    static function claim(names:Map<String,String>, name:String, path:String, pos:Position):Void {

        var owner = names.get(name);
        if (owner != null) {
            Context.error('Schema: two types are named $name ($path and $owner)', pos);
        }
        names.set(name, path);

    }

    /**
     * The names of the arguments of the constructor of a class, each one
     * the name of the `@field` it takes its value from. An argument that
     * has no field of its name is an error, unless it is optional: then the
     * arguments stop before it.
     */
    static function constructorArguments(classType:ClassType, fieldNames:Map<String,Bool>, path:String):Array<String> {

        var result:Array<String> = [];
        var current = classType;
        // The constructor of the class, or the one it inherits
        while (current != null && current.constructor == null) {
            current = current.superClass != null ? current.superClass.t.get() : null;
        }
        if (current == null) return result;
        switch TypeTools.follow(current.constructor.get().type) {
            case TFun(args, _):
                for (arg in args) {
                    if (fieldNames.exists(arg.name)) {
                        result.push(arg.name);
                    }
                    else if (arg.opt) {
                        break;
                    }
                    else {
                        Context.error('Schema: the constructor of $path takes "${arg.name}", but the class has no @field of that name to fill it', current.constructor.get().pos);
                    }
                }
            default:
        }
        return result;

    }

    /**
     * The `@field` fields of a class and of the classes it extends, as
     * `{ name, type }` expressions, in declaration order, a parent first.
     */
    static function collectFields(classType:ClassType, into:Array<Expr>, seen:Map<String,Bool>):Void {

        if (classType.superClass != null) {
            collectFields(classType.superClass.t.get(), into, seen);
        }
        // A field of a model marked `@serialize` is kept as `unobservedName`, which is what holds the mark once the class is built
        var serialized = new Map<String,Bool>();
        for (field in classType.fields.get()) {
            if (!field.meta.has('serialize')) continue;
            var name = field.name;
            if (name.startsWith('unobserved') && name.length > 10) name = name.charAt(10).toLowerCase() + name.substr(11);
            serialized.set(name, true);
        }
        for (field in classType.fields.get()) {
            if (!field.meta.has('field') || seen.exists(field.name) || isKeptCopy(classType, field)) continue;
            switch field.kind {
                case FVar(_, _):
                    seen.set(field.name, true);
                    var type = TypeTools.toString(field.type);
                    var restore = restoreOf(field, serialized.exists(field.name));
                    into.push(macro { name: $v{field.name}, type: $v{type}, restore: $v{restore} });
                default:
                    Context.error('Schema: @field is for a variable, ${field.name} is not one', field.pos);
            }
        }

    }

#end

}

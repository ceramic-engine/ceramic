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
 * @schema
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
     */
    macro public static function register(modules:Expr, ?taken:Expr):Expr {

        var pos = Context.currentPos();
        var exprs:Array<Expr> = [];
        var names:Map<String,String> = new Map();
        for (name in strings(taken)) {
            names.set(name, 'a schema file');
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
                        exprs.push(macro ceramic.Schema.registerType($v{name}, $typeExpr, $a{fields}, $v{arguments}));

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

    static function pathOf(pack:Array<String>, name:String):String {

        return pack.length > 0 ? pack.join('.') + '.' + name : name;

    }

    /**
     * The name of a type in data files: the `name` of its `@schema`, or the name of its class.
     */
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

    /**
     * The name of a type or of an enum in the files of data: the name of
     * its class. `@schema` has no option to give it another one, so that
     * a type is found in the code by the name the data gives it.
     */
    static function nameOf(meta:MetadataEntry, fallback:String):String {

        if (meta.params != null && meta.params.length > 0) {
            switch meta.params[0].expr {
                case EObjectDecl(fields):
                    for (field in fields) {
                        if (field.field == 'name') {
                            Context.error('Schema: a type has the name of its class, `name` is not an option of @schema (name the class $fallback as the type should be)', field.expr.pos);
                        }
                    }
                default:
                    Context.error('Schema: the parameter of @schema must be an object, as in @schema({ editor: { width: 16, height: 16 } })', meta.params[0].pos);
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
            if (!field.meta.has('field') || seen.exists(field.name)) continue;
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

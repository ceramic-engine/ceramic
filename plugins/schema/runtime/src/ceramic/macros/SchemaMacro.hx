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
     * given modules: the classes written by hand and the ones generated
     * from the schema files, the same way.
     * @param modules Module paths (`game.model.DoorState`), as constant strings
     */
    macro public static function register(modules:Expr):Expr {

        var pos = Context.currentPos();
        var exprs:Array<Expr> = [];
        var names:Map<String,String> = new Map();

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
                        var meta = marks(classType.meta, 'schema');
                        if (meta.length == 0) continue;
                        var path = pathOf(classType.pack, classType.name);
                        var name = nameOf(meta[0], path);
                        claim(names, name, path, classType.pos);
                        // The fields are given their values by name: none of them can be removed as unused
                        if (!classType.meta.has(':keep')) classType.meta.add(':keep', [], classType.pos);
                        var fields:Array<Expr> = [];
                        var fieldNames = new Map<String,Bool>();
                        collectFields(classType, fields, fieldNames, path);
                        var arguments = constructorArguments(classType, fieldNames, path);
                        // (a class of a module that is not named after it is reached through the module)
                        var modulePath = classType.module;
                        var reached = modulePath == path || modulePath.endsWith('.' + classType.name) || modulePath == classType.name
                            ? modulePath : modulePath + '.' + classType.name;
                        var typeExpr = Context.parse(reached, pos);
                        var editor = editorOf(meta[0]);
                        var isComponent = implementsInterface(classType, 'ceramic.Component');
                        // The fields of a class of Ceramic it extends that it shows as its own in a level
                        var exposed:Array<String> = [];
                        var exposeExpr = meta[0].params != null && meta[0].params.length > 0 ? objectOf(meta[0].params[0]).get('expose') : null;
                        if (exposeExpr != null) {
                            switch exposeExpr.expr {
                                case EArrayDecl(values):
                                    for (value in values) {
                                        var exposedName = textOf(value);
                                        if (exposedName == null || !fieldNames.exists(exposedName)) {
                                            Context.error('Schema: $path exposes ' + (exposedName != null ? exposedName : 'something that is not a name') + ', which is not a field marked @field of a class it extends', value.pos);
                                        }
                                        exposed.push(exposedName);
                                    }
                                default:
                                    Context.error('Schema: expose is a list of field names, as in @schema({ expose: [\'alpha\'] })', exposeExpr.pos);
                            }
                        }
                        exprs.push(macro ceramic.Schema.registerType(new ceramic.SchemaTypeInfo($v{name}, $typeExpr, $a{fields}, $v{arguments}, $editor, $v{isComponent}, $v{exposed})));

                    case TAbstract(ref, _):
                        var abstractType = ref.get();
                        var meta = marks(abstractType.meta, 'schema');
                        if (meta.length == 0) continue;
                        var path = pathOf(abstractType.pack, abstractType.name);
                        var name = nameOf(meta[0], path);
                        claim(names, name, path, abstractType.pos);
                        if (!abstractType.meta.has(':enum')) {
                            Context.error('Schema: $path is marked @schema but is not an enum abstract', abstractType.pos);
                        }
                        var values:Array<Expr> = [];
                        // (what each name stands for, when the enum is not over a text: its numbers)
                        var actual:Array<Expr> = [];
                        var texts = true;
                        if (abstractType.impl != null) {
                            for (field in abstractType.impl.get().statics.get()) {
                                if (field.meta.has(':enum') && field.meta.has(':impl')) {
                                    values.push(macro $v{field.name});
                                    var value = constantValue(field.expr());
                                    if (value == null) actual = null;
                                    else if (actual != null) {
                                        actual.push(macro ($value : Dynamic));
                                        switch value.expr {
                                            case EConst(CString(_, _)):
                                            default: texts = false;
                                        }
                                    }
                                }
                            }
                        }
                        if (actual != null && !texts) exprs.push(macro ceramic.Schema.registerEnum($v{name}, $a{values}, $a{actual}));
                        else exprs.push(macro ceramic.Schema.registerEnum($v{name}, $a{values}));

                    default:
                }
            }
        }

        return macro $b{exprs};

    }

    /**
     * Run before the app is typed (the plugin asks for it in its
     * `ceramic.yml`). Once everything the app uses is typed, each class
     * marked `@schema` gets what the schema knows of its fields as a
     * metadata the app reads when it starts (`Schema.registerCompiled()`),
     * and the plugin gets their list.
     *
     * Nothing is typed for it: a visual of Ceramic the app does not use
     * is not compiled in because it is marked. A class of the project is
     * registered by `register()` as well, which is what makes the
     * compiler read it.
     */
    public static function init():Void {

        #if macro
        Context.onGenerate(function(types:Array<Type>) {
            var started = haxe.Timer.stamp();
            var paths:Array<Expr> = [];
            var plugin:ClassType = null;
            var enums:Array<Expr> = [];
            // One pass: a class is looked at once, and describes the fields it declares itself (the app puts
            // them together with those of the classes it extends when it starts)
            for (type in types) {
                switch type {
                    case TInst(ref, _):
                        var classType = ref.get();
                        if (classType.isExtern) continue;
                        if (classType.name == 'SchemaPlugin' && classType.pack.length == 1 && classType.pack[0] == 'ceramic') plugin = classType;
                        var isType = !classType.isInterface && (classType.meta.has('schema') || classType.meta.has(':schema'));
                        var marked = false;
                        var classFields = classType.fields.get();
                        for (field in classFields) {
                            if (field.meta.has('field') || field.meta.has(':field')) {
                                marked = true;
                                break;
                            }
                        }
                        if (marked) {
                            var path = pathOf(classType.pack, classType.name);
                            var fields:Array<Expr> = [];
                            collectFields(classType, fields, new Map<String,Bool>(), path, false, true);
                            var rows:Array<Expr> = [];
                            var constant = true;
                            for (field in fields) {
                                switch field.expr {
                                    case ENew(_, params):
                                        var row = [for (param in params) constantOf(param)];
                                        if (row.indexOf(null) != -1) constant = false;
                                        rows.push(macro $a{row});
                                    default:
                                        constant = false;
                                }
                            }
                            classType.meta.remove('schemaFields');
                            // (a field whose options are not plain values: the class is left to `register()`)
                            if (constant) classType.meta.add('schemaFields', [macro $a{rows}], classType.pos);
                            else isType = false;
                            // The marks have been read: they are not written in the app, where nothing reads them
                            for (field in classFields) compileOnly(field.meta, 'field');
                        }
                        if (isType) paths.push(macro $v{pathOf(classType.pack, classType.name)});
                        if (classType.meta.has('schema')) compileOnly(classType.meta, 'schema');
                        if (classType.meta.has('asset')) compileOnly(classType.meta, 'asset');
                        if (classType.meta.has('table')) compileOnly(classType.meta, 'table');
                    case TAbstract(ref, _):
                        // An enum abstract marked `@schema`: its names, and what they stand for when it is not a text
                        var abstractType = ref.get();
                        if (marks(abstractType.meta, 'schema').length == 0 || !abstractType.meta.has(':enum') || abstractType.impl == null) continue;
                        var names:Array<Expr> = [];
                        var values:Array<Expr> = [];
                        var texts = true;
                        var known = true;
                        for (field in abstractType.impl.get().statics.get()) {
                            if (!field.meta.has(':enum') || !field.meta.has(':impl')) continue;
                            var value = constantValue(field.expr());
                            if (value == null) {
                                known = false;
                                break;
                            }
                            names.push(macro $v{field.name});
                            values.push(value);
                            switch value.expr {
                                case EConst(CString(_, _)):
                                default: texts = false;
                            }
                        }
                        if (known && names.length > 0) {
                            var path = pathOf(abstractType.pack, abstractType.name);
                            enums.push(texts ? macro [$v{path}, 0, $a{names}] : macro [$v{path}, 1, $a{names}, $a{values}]);
                        }
                        if (abstractType.meta.has('schema')) compileOnly(abstractType.meta, 'schema');
                    case TEnum(ref, _):
                        // An `enum` marked `@schema`: its values that take no argument, by name
                        var enumType = ref.get();
                        if (marks(enumType.meta, 'schema').length == 0) continue;
                        var names:Array<Expr> = [];
                        for (name in enumType.names) {
                            switch enumType.constructs.get(name).type {
                                case TEnum(_, _): names.push(macro $v{name});
                                default:
                            }
                        }
                        if (names.length > 0) enums.push(macro [$v{pathOf(enumType.pack, enumType.name)}, 2, $a{names}]);
                        if (enumType.meta.has('schema')) compileOnly(enumType.meta, 'schema');
                    default:
                }
            }
            if (plugin != null) {
                plugin.meta.remove('schemaClasses');
                plugin.meta.add('schemaClasses', [macro $a{paths}], plugin.pos);
                plugin.meta.remove('schemaEnums');
                plugin.meta.add('schemaEnums', [macro $a{enums}], plugin.pos);
            }
            // (-D ceramic_schema_time: what this pass took, to keep an eye on it)
            if (Context.defined('ceramic_schema_time')) {
                Sys.println('Schema: ' + paths.length + ' classes described among ' + types.length + ' types in ' + Math.round((haxe.Timer.stamp() - started) * 1000) + ' ms');
            }
        });
        #end

    }

    #if macro

    /**
     * The marks of that name something has. Once an app is generated a
     * mark is kept under a name only the compiler sees (`:field` for
     * `field`, see `init()`), which is what a class kept from a previous
     * build has.
     */
    public static function marks(meta:MetaAccess, name:String):Array<MetadataEntry> {

        var found = meta.extract(name);
        return found.length > 0 ? found : meta.extract(':' + name);

    }

    /** The constant a typed expression is (a number or a text), as an expression, or null. */
    static function constantValue(typed:Null<haxe.macro.Type.TypedExpr>):Expr {

        if (typed == null) return null;
        return switch typed.expr {
            case TConst(TInt(value)): macro $v{value};
            case TConst(TString(value)): macro $v{value};
            case TCast(inner, _) | TParenthesis(inner) | TMeta(_, inner): constantValue(inner);
            default: null;
        }

    }

    /** Keeps a mark for the compiler alone: it is not written in the app. */
    static function compileOnly(meta:MetaAccess, name:String):Void {

        var found = meta.extract(name);
        if (found.length == 0) return;
        meta.remove(name);
        meta.remove(':' + name);
        for (entry in found) meta.add(':' + name, entry.params != null ? entry.params : [], entry.pos);

    }

    /** An expression as a metadata can hold it (numbers, texts, booleans, arrays and objects of those), or null. */
    static function constantOf(expr:Expr):Expr {

        if (expr == null) return macro null;
        return switch expr.expr {
            case EConst(CIdent('null' | 'true' | 'false')) | EConst(CInt(_) | CFloat(_) | CString(_)): expr;
            case ECheckType(inner, _) | EParenthesis(inner) | EMeta(_, inner): constantOf(inner);
            case EUnop(OpNeg, false, inner):
                var value = constantOf(inner);
                value != null ? { expr: EUnop(OpNeg, false, value), pos: expr.pos } : null;
            case EArrayDecl(values):
                var items = [for (value in values) constantOf(value)];
                items.indexOf(null) != -1 ? null : { expr: EArrayDecl(items), pos: expr.pos };
            case EObjectDecl(fields):
                var kept = [];
                var ok = true;
                for (field in fields) {
                    var value = constantOf(field.expr);
                    if (value == null) ok = false;
                    kept.push({ field: field.field, expr: value, quotes: field.quotes });
                }
                ok ? { expr: EObjectDecl(kept), pos: expr.pos } : null;
            default: null;
        }

    }

    #end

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
                            var meta = marks(classType.meta, 'schema');
                            if (meta.length == 0) continue;
                            byName.set(pathOf(classType.pack, classType.name), { path: pathOf(classType.pack, classType.name), reached: reachedPath(classType.module, classType.pack, classType.name), type: type, values: [] });
                        case TAbstract(ref, _):
                            var abstractType = ref.get();
                            var meta = marks(abstractType.meta, 'schema');
                            if (meta.length == 0) continue;
                            var values:Array<String> = [];
                            if (abstractType.impl != null) {
                                for (field in abstractType.impl.get().statics.get()) {
                                    if (field.meta.has(':enum') && field.meta.has(':impl')) values.push(field.name);
                                }
                            }
                            byName.set(pathOf(abstractType.pack, abstractType.name), { path: pathOf(abstractType.pack, abstractType.name), reached: reachedPath(abstractType.module, abstractType.pack, abstractType.name), type: type, values: values });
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
            Context.error('Schema: no class of the project marked @schema has the path "' + name + '" (a field of a schema file points to it)', pos);
        }
        return found;

    }

    /** The path a type is reached by in code: a type of a module that is not named after it is reached through the module. */
    static function reachedPath(module:String, pack:Array<String>, name:String):String {

        var path = pathOf(pack, name);
        return module == path || module.endsWith('.' + name) || module == name ? module : module + '.' + name;

    }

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

    /** Whether a class, or a class it extends, implements the interface of that path. */
    static function implementsInterface(classType:ClassType, path:String):Bool {

        var current = classType;
        while (current != null) {
            for (implemented in current.interfaces) {
                var found = implemented.t.get();
                if (pathOf(found.pack, found.name) == path || implementsInterface(found, path)) return true;
            }
            current = current.superClass != null ? current.superClass.t.get() : null;
        }
        return false;

    }

    /** The options of a mark (`@schema({...})`, `@field({...})`) by name, or an empty map. */
    static function optionsOf(metas:Array<MetadataEntry>):Map<String,Expr> {

        var result = new Map<String,Expr>();
        for (meta in metas) {
            if (meta.params == null || meta.params.length == 0) continue;
            switch meta.params[0].expr {
                case EObjectDecl(options):
                    for (option in options) result.set(option.field, option.expr);
                default:
            }
        }
        return result;

    }

    static function textOf(expr:Null<Expr>):Null<String> {

        if (expr == null) return null;
        return switch expr.expr {
            case EConst(CString(text, _)): text;
            case EParenthesis(inner): textOf(inner);
            default: null;
        }

    }

    static function objectOf(expr:Null<Expr>):Map<String,Expr> {

        var result = new Map<String,Expr>();
        if (expr == null) return result;
        switch expr.expr {
            case EObjectDecl(fields):
                for (field in fields) result.set(field.field, field.expr);
            case EParenthesis(inner):
                return objectOf(inner);
            default:
        }
        return result;

    }

    /**
     * What the `editor` of a `@schema` says, for what the app reads of it
     * when it runs: an expression that makes a `SchemaEditorInfo`, or
     * `null` when the mark has no `editor`.
     */
    static function editorOf(meta:MetadataEntry):Expr {

        var options = optionsOf([meta]);
        var editorExpr = options.get('editor');
        if (editorExpr == null) return macro null;
        var editor = objectOf(editorExpr);
        var kept:Array<ObjectField> = [];
        for (key in ['width', 'height', 'anchorX', 'anchorY', 'color', 'nineSlice', 'tileMode', 'tileset', 'tags', 'toc']) {
            var value = editor.get(key);
            // (written `pivotX` and `pivotY` before the anchor was named so)
            if (value == null && key == 'anchorX') value = editor.get('pivotX');
            if (value == null && key == 'anchorY') value = editor.get('pivotY');
            if (value != null) kept.push({ field: key, expr: value });
        }
        var tile = editor.get('tile');
        if (tile != null) {
            var rect = objectOf(tile);
            var tileset = rect.exists('tileset') ? rect.get('tileset') : macro null;
            var image = rect.exists('image') ? rect.get('image') : macro null;
            inline function number(key:String):Expr return rect.exists(key) ? rect.get(key) : macro 0;
            kept.push({ field: 'tile', expr: macro new ceramic.SchemaTile($tileset, Std.int(${number('x')}), Std.int(${number('y')}), Std.int(${number('w')}), Std.int(${number('h')}), $image) });
        }
        var icon = editor.get('icon');
        if (icon != null) {
            var names:Array<Expr> = [];
            var parts = objectOf(icon).get('parts');
            if (parts != null) {
                switch parts.expr {
                    case EArrayDecl(values):
                        for (value in values) {
                            var name = objectOf(value).get('name');
                            names.push(name != null ? name : macro null);
                        }
                    default:
                }
            }
            kept.push({ field: 'icon', expr: macro ($a{names} : Array<String>) });
        }
        var literal:Expr = { expr: EObjectDecl(kept), pos: meta.pos };
        return macro new ceramic.SchemaEditorInfo($literal);

    }

    /**
     * What a schema calls a Haxe type: its kind (a `SchemaKind`, as its
     * number), whether it is a list, whether it can hold no value, and
     * what its kind points to. A type the schema has no name for is
     * `OTHER` (0).
     */
    public static function kindOf(type:Type):{kind:Int, isArray:Bool, optional:Bool, target:Null<String>, ?table:{key:Int, value:Int, type:Null<String>, ?valueTarget:String}} {

        return switch type {
            case TAbstract(ref, params):
                var abstractType = ref.get();
                var path = pathOf(abstractType.pack, abstractType.name);
                // A table: a `Map` of Haxe, or a type that says it is one (`@table('Int', 'Bool')`)
                var table = (path == 'haxe.ds.Map' || path == 'ceramic.ReadOnlyMap') && params.length == 2
                    ? tableOf(simpleKindOf(params[0]), simpleKindOf(params[1], true), null, enumTargetOf(params[1]))
                    : markedTable(abstractType.meta, path, [for (param in abstractType.params) param.name], params);
                if (table != null) return { kind: 12, isArray: false, optional: true, target: null, table: table };
                switch path {
                    case 'Null':
                        var inner = kindOf(params[0]);
                        { kind: inner.kind, isArray: inner.isArray, optional: true, target: inner.target, table: inner.table };
                    case 'Int': { kind: 1, isArray: false, optional: false, target: null };
                    case 'Float': { kind: 2, isArray: false, optional: false, target: null };
                    case 'Bool': { kind: 3, isArray: false, optional: false, target: null };
                    case 'ceramic.Color': { kind: 5, isArray: false, optional: false, target: null };
                    default:
                        var named = marks(abstractType.meta, 'schema');
                        if (named.length > 0 && abstractType.meta.has(':enum')) {
                            { kind: 6, isArray: false, optional: false, target: path };
                        }
                        else { kind: 0, isArray: false, optional: false, target: null };
                }
            case TInst(ref, params):
                var classType = ref.get();
                var path = pathOf(classType.pack, classType.name);
                var table = (path == 'haxe.ds.StringMap' || path == 'haxe.ds.IntMap') && params.length == 1
                    ? tableOf(path == 'haxe.ds.IntMap' ? 1 : 4, simpleKindOf(params[0], true), null, enumTargetOf(params[0]))
                    : markedTable(classType.meta, path, [for (param in classType.params) param.name], params);
                if (table != null) return { kind: 12, isArray: false, optional: true, target: null, table: table };
                switch path {
                    case 'String': { kind: 4, isArray: false, optional: false, target: null };
                    case 'ceramic.Point': { kind: 9, isArray: false, optional: false, target: null };
                    case 'ceramic.SchemaTile': { kind: 10, isArray: false, optional: false, target: null };
                    case 'Array':
                        var inner = kindOf(params[0]);
                        // (a list of lists is not something the schema names)
                        inner.isArray ? { kind: 0, isArray: false, optional: false, target: null } : { kind: inner.kind, isArray: true, optional: false, target: inner.target };
                    default:
                        // An asset, loaded from the name the data gives: its class says what it is
                        var asset = marks(classType.meta, 'asset');
                        if (asset.length > 0) {
                            var what = asset[0].params != null && asset[0].params.length > 0 ? textOf(asset[0].params[0]) : null;
                            return { kind: 11, isArray: false, optional: true, target: what };
                        }
                        var named = marks(classType.meta, 'schema');
                        // A field that holds an object of a type of the schema points to it
                        if (named.length > 0) { kind: 7, isArray: false, optional: true, target: path };
                        // Any other class: an object of that class, named by its id where there is one (an item of a
                        // fragment). Only the mark `@asset` of a class makes its fields assets.
                        else if (!classType.isExtern && classType.kind.match(KNormal)) { kind: 7, isArray: false, optional: true, target: path };
                        else { kind: 0, isArray: false, optional: false, target: null };
                }
            case TEnum(ref, _):
                var enumType = ref.get();
                // An `enum` marked `@schema` is an enum of the schema, like an enum abstract
                marks(enumType.meta, 'schema').length > 0
                    ? { kind: 6, isArray: false, optional: false, target: pathOf(enumType.pack, enumType.name) }
                    : { kind: 0, isArray: false, optional: false, target: null };
            case TType(ref, params):
                kindOf(Context.follow(type, true));
            case TLazy(f):
                kindOf(f());
            default: { kind: 0, isArray: false, optional: false, target: null };
        }

    }

    /** The kind of a type when it is a plain value a table can hold as a key or a value (a number, a text, a boolean, a color), or 0. */
    static function simpleKindOf(type:Type, enums:Bool = false):Int {

        var found = kindOf(type);
        // (a value of a table of Haxe can also be of an enum of the schema)
        return !found.isArray && ((found.kind >= 1 && found.kind <= 5) || (enums && found.kind == 6)) ? found.kind : 0;

    }

    /** The path of the enum a type is, when it is an enum of the schema, or null. */
    static function enumTargetOf(type:Type):Null<String> {

        var found = kindOf(type);
        return !found.isArray && found.kind == 6 ? found.target : null;

    }

    /** What a table is made of, or null when its keys or its values are not what a table holds. */
    static function tableOf(key:Int, value:Int, type:Null<String>, ?valueTarget:String):{key:Int, value:Int, type:Null<String>, ?valueTarget:String} {

        return (key == 1 || key == 4) && value != 0 ? { key: key, value: value, type: type, valueTarget: valueTarget } : null;

    }

    /**
     * What a type marked `@table('Int', 'Bool')` says: the kind of its
     * keys and of its values. A value can be a parameter of the type
     * (`@table('Int', 'V')` on `IntMap<V>`): the converter of the table is
     * then registered with the kind of values (`ceramic.IntMap<String>`).
     */
    static function markedTable(meta:MetaAccess, path:String, paramNames:Array<String>, params:Array<Type>):{key:Int, value:Int, type:Null<String>, ?valueTarget:String} {

        var found = marks(meta, 'table');
        if (found.length == 0) return null;
        var said = found[0].params;
        var keyName = said != null && said.length == 2 ? textOf(said[0]) : null;
        var valueName = said != null && said.length == 2 ? textOf(said[1]) : null;
        if (keyName == null || valueName == null) Context.error('Schema: @table takes the kind of the keys and of the values, as in @table(\'Int\', \'Bool\')', found[0].pos);
        inline function named(name:String):Int {
            return switch name {
                case 'Int': 1;
                case 'Float': 2;
                case 'Bool': 3;
                case 'String': 4;
                case 'Color': 5;
                default: 0;
            }
        }
        var key = named(keyName);
        var value = named(valueName);
        var type = path;
        var position = paramNames.indexOf(valueName);
        if (value == 0 && position != -1 && position < params.length) {
            value = simpleKindOf(params[position]);
            // (a color is kept as a number: the converter is the one of the numbers)
            type = path + '<' + ['', 'Int', 'Float', 'Bool', 'String', 'Int'][value] + '>';
        }
        return tableOf(key, value, type);

    }

    /**
     * What a field does when its object comes back from a save: `save`
     * when it keeps what the save gave it, `level` when it is given its
     * value again. Said by `@field({ restore: ... })`, and otherwise `save`
     * for a field marked `@serialize`, whose value is in the save.
     */
    static function restoreOf(field:ClassField, serialized:Bool):String {

        for (meta in marks(field.meta, 'field')) {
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
     * The name of a type in data files: the path of its class
     * (`game.model.DoorState`).
     */
    static function nameOf(meta:MetadataEntry, path:String):String {

        if (meta.params != null && meta.params.length > 0) {
            switch meta.params[0].expr {
                case EObjectDecl(_):
                default:
                    Context.error('Schema: the parameter of @schema must be an object, as in @schema({ editor: { width: 16, height: 16 } })', meta.params[0].pos);
            }
        }
        return path;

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
     * The `@field` fields of a class and of the classes it extends, each
     * as the expression that makes its `SchemaField`, in declaration
     * order, a parent first.
     */
    static function collectFields(classType:ClassType, into:Array<Expr>, seen:Map<String,Bool>, ?ofType:String, keep:Bool = true, own:Bool = false):Void {

        // (`own`: the fields the class declares itself, without those of the classes it extends)
        if (!own && classType.superClass != null) {
            collectFields(classType.superClass.t.get(), into, seen, ofType, keep);
        }
        var declaredBy = pathOf(classType.pack, classType.name);
        // A field of a model marked `@serialize` is kept as `unobservedName`, which is what holds the mark once the class is built
        var serialized = new Map<String,Bool>();
        for (field in classType.fields.get()) {
            if (!field.meta.has('serialize')) continue;
            var name = field.name;
            if (name.startsWith('unobserved') && name.length > 10) name = name.charAt(10).toLowerCase() + name.substr(11);
            serialized.set(name, true);
        }
        for (field in classType.fields.get()) {
            if (marks(field.meta, 'field').length == 0 || seen.exists(field.name) || isKeptCopy(classType, field)) continue;
            switch field.kind {
                case FVar(_, _):
                    seen.set(field.name, true);
                    // (the type the field holds, without the `Null` that only says it can be empty)
                    var held = field.type;
                    switch held {
                        case TAbstract(ref, [inner]) if (ref.get().name == 'Null' && ref.get().pack.length == 0): held = inner;
                        default:
                    }
                    var haxeType = TypeTools.toString(held);
                    var typed = kindOf(field.type);
                    var options = optionsOf(marks(field.meta, 'field'));
                    var kind = typed.kind;
                    var target = typed.target;
                    // A field can say its kind when its Haxe type does not tell it (a reference to an object of any type)
                    var said = textOf(options.get('type'));
                    if (said == 'Array') said = textOf(objectOf(options.get('of')).get('type'));
                    if (kind == 0 && said == 'Ref') {
                        kind = 7;
                        var to = textOf(options.get('to'));
                        if (to != null) target = to;
                    }
                    // A field given a collection holds a row of it, not an object placed somewhere
                    var collection = textOf(options.get('collection'));
                    if (collection != null) {
                        kind = 8;
                        target = collection;
                    }
                    var kept:Array<ObjectField> = [];
                    var defaultValue = options.exists('default') ? options.get('default') : options.get('defaultValue');
                    if (defaultValue != null) kept.push({ field: 'defaultValue', expr: macro ($defaultValue : Dynamic) });
                    for (key in ['min', 'max', 'multiline', 'asset', 'tileset', 'convert']) {
                        var value = options.get(key);
                        if (value != null) kept.push({ field: key, expr: value });
                    }
                    if (typed.table != null) {
                        kept.push({ field: 'tableKey', expr: macro $v{typed.table.key} });
                        kept.push({ field: 'tableValue', expr: macro $v{typed.table.value} });
                        if (typed.table.type != null) kept.push({ field: 'tableType', expr: macro $v{typed.table.type} });
                        if (typed.table.valueTarget != null) kept.push({ field: 'tableValueTarget', expr: macro $v{typed.table.valueTarget} });
                    }
                    var toc = options.exists('toc') ? options.get('toc') : objectOf(options.get('editor')).get('toc');
                    if (toc != null) kept.push({ field: 'toc', expr: toc });
                    var restore = restoreOf(field, serialized.exists(field.name));
                    if (restore == 'save') kept.push({ field: 'restore', expr: macro 'save' });
                    // (a field of a class the type extends says where it comes from)
                    if (ofType != null && declaredBy != ofType) kept.push({ field: 'owner', expr: macro $v{declaredBy} });
                    // The field of a parent class is given its value by name too: never removed as unused, with what gets and sets it
                    if (keep && declaredBy != ofType) {
                        if (!field.meta.has(':keep')) field.meta.add(':keep', [], field.pos);
                        for (other in classType.fields.get()) {
                            if ((other.name == 'get_' + field.name || other.name == 'set_' + field.name) && !other.meta.has(':keep')) other.meta.add(':keep', [], other.pos);
                        }
                    }
                    var optionsExpr:Expr = kept.length > 0 ? { expr: EObjectDecl(kept), pos: field.pos } : macro null;
                    var optional = typed.optional || kind == 7 || kind == 8;
                    into.push(macro new ceramic.SchemaField($v{field.name}, $v{kind}, $v{typed.isArray}, $v{optional}, $v{target}, $v{haxeType}, $optionsExpr));
                default:
                    Context.error('Schema: @field is for a variable, ${field.name} is not one', field.pos);
            }
        }

    }

#end

}

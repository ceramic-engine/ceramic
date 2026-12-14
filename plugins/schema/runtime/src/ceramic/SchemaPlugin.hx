package ceramic;

/**
 * Entry point of the schema plugin at runtime.
 */
class SchemaPlugin {

/// Init plugin

    static function pluginInit() {

        // The classes the app has that are marked `@schema`, the visuals of Ceramic among them: what the
        // compiler wrote of their fields once the app was typed (see `SchemaMacro.init()`)
        var compiled:Dynamic = haxe.rtti.Meta.getType(SchemaPlugin);
        var classes:Array<Dynamic> = compiled != null ? Reflect.field(compiled, 'schemaClasses') : null;
        if (classes != null && classes.length > 0) {
            var paths:Array<String> = classes[0];
            for (path in paths) Schema.registerCompiled(path);
        }
        // The enums of the app that are marked `@schema`, those of Ceramic among them: their names, and what
        // each one stands for (the numbers of an enum abstract over `Int`, the values of an `enum`)
        var enums:Array<Dynamic> = compiled != null ? Reflect.field(compiled, 'schemaEnums') : null;
        if (enums != null && enums.length > 0) {
            var rows:Array<Array<Dynamic>> = enums[0];
            for (row in rows) {
                var kind:Int = row[1];
                Schema.registerEnum(row[0], row[2], kind == 1 ? row[3] : null, kind == 2);
            }
        }

        #if ceramic_schema
        // Register the enums and types generated from the schema files of the project
        schema.SchemaTypes.init();
        #end

    }

}

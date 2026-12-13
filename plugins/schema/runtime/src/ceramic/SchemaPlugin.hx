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

        #if ceramic_schema
        // Register the enums and types generated from the schema files of the project
        schema.SchemaTypes.init();
        #end

    }

}

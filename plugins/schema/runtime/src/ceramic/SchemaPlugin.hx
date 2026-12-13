package ceramic;

/**
 * Entry point of the schema plugin at runtime.
 */
class SchemaPlugin {

/// Init plugin

    static function pluginInit() {

        // The classes of Ceramic that are types of the schema: the visuals a fragment places
        ceramic.macros.SchemaMacro.registerEngine();

        #if ceramic_schema
        // Register the enums and types generated from the schema files of the project
        schema.SchemaTypes.init();
        #end

    }

}

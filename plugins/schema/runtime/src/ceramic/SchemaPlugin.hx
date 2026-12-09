package ceramic;

/**
 * Entry point of the schema plugin at runtime.
 */
class SchemaPlugin {

/// Init plugin

    static function pluginInit() {

        #if ceramic_schema
        // Register the enums and types generated from the schema files of the project
        schema.SchemaTypes.init();
        #end

    }

}

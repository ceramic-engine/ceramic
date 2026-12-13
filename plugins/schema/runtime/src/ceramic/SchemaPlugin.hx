package ceramic;

/**
 * Entry point of the schema plugin at runtime.
 */
class SchemaPlugin {

/// Init plugin

    static function pluginInit() {

        // The visuals of the runtime that are types of the schema (a plugin registers its own when it starts)
        ceramic.macros.SchemaMacro.registerBuiltIn([
            'ceramic.Visual', 'ceramic.Quad', 'ceramic.Text', 'ceramic.NineSlice', 'ceramic.Repeat', 'ceramic.Fragment', 'ceramic.RoundedRect',
            'ceramic.Ngon', 'ceramic.Arc', 'ceramic.Triangle', 'ceramic.Border', 'ceramic.Line', 'ceramic.Shape'
        ]);

        #if ceramic_schema
        // Register the enums and types generated from the schema files of the project
        schema.SchemaTypes.init();
        #end

    }

}

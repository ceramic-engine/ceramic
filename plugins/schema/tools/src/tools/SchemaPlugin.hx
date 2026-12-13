package tools;

import haxe.io.Path;
import tools.Context;
import tools.Helpers.*;

using StringTools;

@:keep
class SchemaPlugin {

/// Tools

    public function new() {}

    public function init(context:Context):Void {

        // Schema files are only read by the build and by the editor:
        // the app gets the classes generated from them instead
        context.assetsTransformers.push({
            transform: transformAssets
        });

    }

    public function extendProject(project:Project):Void {

        var app = project.app;

        // Once the app is typed, what the schema knows of the classes it has is written for it to read when it starts
        if (tools.Helpers.context.defines.exists('plugin_schema')) {
            if (app.hxml == null) app.hxml = '';
            app.hxml += "\n" + "--macro ceramic.macros.SchemaMacro.init()";
        }

        // A project with schema files gets its generated types registered at startup
        if (app.path != null && SchemaFiles.hasSchema(Path.directory(app.path), project)) {
            if (app.hxml == null) app.hxml = '';
            app.hxml += "\n" + "-D ceramic_schema";
        }

    }

    public function ensureGeneratedFiles(projectPath:String, ?project:Project):Void {

        // Classes generated from the schema files of the project
        SchemaFiles.generate(projectPath, project);

    }

    public function transformAssets(assets:Array<tools.Asset>, transformedAssetsPath:String, changedPaths:Array<String>):Array<tools.Asset> {

        // A fragments file saved by an older version of Ceramic: an app would show nothing of it, without a word
        var old:Array<String> = [];
        for (asset in assets) {
            if (!asset.name.toLowerCase().endsWith('.fragments')) continue;
            var content = try sys.io.File.getContent(asset.absolutePath) catch (e:Dynamic) null;
            if (content != null && ceramic.FragmentsFormat.oldFormat(content) != null) old.push(asset.name);
        }
        if (old.length == 1) {
            fail(old[0] + ' was saved by an older version of Ceramic and needs to be updated before the project can be built.\n'
                + 'Open the project in the Ceramic editor: it will offer to update the file for you. Then build again.');
        }
        else if (old.length > 1) {
            fail('These files were saved by an older version of Ceramic and need to be updated before the project can be built:\n'
                + [for (name in old) '  ' + name].join('\n') + '\n'
                + 'Open the project in the Ceramic editor: it will offer to update them for you. Then build again.');
        }

        return assets.filter(asset -> !asset.name.toLowerCase().endsWith('.schema'));

    }

}

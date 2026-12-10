package tools.tasks.levels;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Helpers.*;

using StringTools;

class Levels extends Task {

/// Lifecycle

    override public function help(cwd:String):Array<Array<String>> {

        return [
            ['--from <path to .ldtk file>', 'The LDtk project to convert'],
            ['--to <path to .levels file>', 'The levels file to write (default: next to the LDtk project)'],
            ['--external-levels', 'Write each level in a file of its own'],
            ['--single-file', 'Write every level in the levels file']
        ];

    }

    override public function info(cwd:String):String {

        return "Utility to convert an LDtk project to a levels file compatible with ceramic";

    }

    override function run(cwd:String, args:Array<String>):Void {

        var fromPath = extractArgValue(args, 'from');
        var toPath = extractArgValue(args, 'to');
        final externalLevels = extractArgFlag(args, 'external-levels');
        final singleFile = extractArgFlag(args, 'single-file');

        if (fromPath == null) {
            fail('--from argument is required');
        }
        if (externalLevels && singleFile) {
            fail('--external-levels and --single-file cannot be used together');
        }

        if (!Path.isAbsolute(fromPath)) fromPath = Path.join([cwd, fromPath]);
        if (!FileSystem.exists(fromPath)) {
            fail('File not found: $fromPath');
        }
        if (toPath == null) toPath = Path.withoutExtension(fromPath) + '.levels';
        else if (!Path.isAbsolute(toPath)) toPath = Path.join([cwd, toPath]);

        var doc:LevelsJsonObject = null;
        final fromDir = Path.directory(fromPath);
        try {
            final ldtk:Dynamic = LevelsJson.parse(File.getContent(fromPath));
            if (LevelsFormat.isLevels(ldtk)) {
                fail('Already a levels file: $fromPath');
            }
            doc = LevelsFormat.fromLdtk(ldtk, null, relPath -> {
                final levelPath = Path.join([fromDir, relPath]);
                if (!FileSystem.exists(levelPath)) throw 'file of a level not found: $levelPath';
                return LevelsJson.parse(File.getContent(levelPath));
            });
        }
        catch (e:Dynamic) {
            fail('Failed to convert $fromPath: $e');
        }

        // One file per level or not: as in the LDtk project, unless asked otherwise
        if (externalLevels) LevelsFormat.setExternal(doc, true);
        else if (singleFile) LevelsFormat.setExternal(doc, false);

        final toDir = Path.directory(toPath);
        if (!FileSystem.exists(toDir)) FileSystem.createDirectory(toDir);

        final folder = Path.withoutDirectory(Path.withoutExtension(toPath));
        final parts = LevelsFormat.split(LevelsFormat.layout(doc), folder);
        final paths = [for (path in parts.levels.keys()) path];
        paths.sort(Reflect.compare);
        if (paths.length > 0 && !FileSystem.exists(Path.join([toDir, folder]))) {
            FileSystem.createDirectory(Path.join([toDir, folder]));
        }
        for (path in paths) {
            File.saveContent(Path.join([toDir, path]), LevelsJson.print(LevelsFormat.layoutLevel(parts.levels.get(path))));
        }
        File.saveContent(toPath, LevelsJson.print(parts.main));

        if (paths.length > 0) success('Levels file written: $toPath (${paths.length} levels in $folder/)');
        else success('Levels file written: $toPath');

    }

}

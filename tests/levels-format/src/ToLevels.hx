package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;

/**
 * Writes a `.levels` file from an LDtk project:
 *
 *     ToLevels <in.ldtk> <out.levels> [name of a level to write in its own file]...
 *
 * A level named after the two paths goes to `<out>/<name>.level`, next to
 * the main file. Ids are given in order, so that two runs write the same files.
 */
class ToLevels {

    static function main() {

        final args = Sys.args();
        final ldtk = LevelsJson.parse(sys.io.File.getContent(args[0]));
        final external = args.slice(2);

        var count = 0;
        final dir = haxe.io.Path.directory(args[0]);
        var doc = LevelsFormat.fromLdtk(ldtk, () -> {
            count++;
            return 'def-' + StringTools.lpad(Std.string(count), '0', 4);
        }, relPath -> LevelsJson.parse(sys.io.File.getContent(haxe.io.Path.join([dir, relPath]))));

        if (external.length > 0) {
            LevelsFormat.setExternal(doc, true, external);
            final outDir = haxe.io.Path.directory(args[1]);
            final folder = haxe.io.Path.withoutDirectory(haxe.io.Path.withoutExtension(args[1]));
            final parts = LevelsFormat.split(LevelsFormat.layout(doc), folder);
            if (!sys.FileSystem.exists(haxe.io.Path.join([outDir, folder]))) sys.FileSystem.createDirectory(haxe.io.Path.join([outDir, folder]));
            final paths = [for (path in parts.levels.keys()) path];
            paths.sort(Reflect.compare);
            for (path in paths) {
                sys.io.File.saveContent(haxe.io.Path.join([outDir, path]), LevelsJson.print(LevelsFormat.layoutLevel(parts.levels.get(path))));
                Sys.println('levels-format: $path written');
            }
            doc = parts.main;
        }

        sys.io.File.saveContent(args[1], LevelsJson.print(doc));
        Sys.println('levels-format: ${args[1]} written');

    }

}

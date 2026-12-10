package;

import ceramic.LevelsFormat;
import ceramic.LevelsJson;

/**
 * Converts an LDtk project to a `.levels` file and back:
 *
 *     Convert <in.ldtk> <out.levels> <back.ldtk>
 *
 * Ids are given in order, so that two runs write the same files.
 */
class Convert {

    static function main() {

        final args = Sys.args();
        final ldtk = LevelsJson.parse(sys.io.File.getContent(args[0]));

        var count = 0;
        final dir = haxe.io.Path.directory(args[0]);
        final doc = LevelsFormat.fromLdtk(ldtk, () -> {
            count++;
            return 'def-' + StringTools.lpad(Std.string(count), '0', 4);
        }, relPath -> LevelsJson.parse(sys.io.File.getContent(haxe.io.Path.join([dir, relPath]))));
        final text = LevelsJson.print(doc);
        sys.io.File.saveContent(args[1], text);

        // What is read back is what was written
        final read = LevelsJson.parse(text);
        if (!LevelsJson.equal(read, doc)) throw 'the file read back is not the document that was written';
        final again = LevelsJson.print(LevelsFormat.layout(read));
        if (again != text) throw 'writing the file read back gives another text';

        // One file per level: every other level taken out, written, read and put back
        final marked:ceramic.LevelsJson.LevelsJsonObject = LevelsJson.copy(doc);
        var index = 0;
        final taken:Array<String> = [];
        for (world in LevelsFormat.items(marked.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) {
                if (index++ % 2 == 0) taken.push(level.get('name'));
            }
        }
        LevelsFormat.setExternal(marked, true, taken);
        LevelsFormat.layout(marked);
        final markedText = LevelsJson.print(marked);
        final parts = LevelsFormat.split(marked, 'levels');
        final texts = new Map<String,String>();
        var files = 0;
        for (path => level in parts.levels) {
            texts.set(path, LevelsJson.print(LevelsFormat.layoutLevel(level)));
            files++;
        }
        final joined = LevelsFormat.join(LevelsJson.parse(LevelsJson.print(parts.main)), path -> LevelsJson.parse(texts.get(path)));
        if (LevelsJson.print(joined) != markedText) throw 'levels taken out in their own file then put back give another document';
        if (LevelsJson.print(marked) != markedText) throw 'taking levels out changed the document it was given';

        // The whole document switched to one file per level, then back
        final switched:ceramic.LevelsJson.LevelsJsonObject = LevelsJson.copy(doc);
        LevelsFormat.setExternal(switched, true);
        if (switched.get('externalLevels') != true) throw 'the switch to one file per level did not set what new levels get';
        var kept = 0;
        for (world in LevelsFormat.items(LevelsFormat.split(switched, 'levels').main.get('worlds'))) {
            for (level in LevelsFormat.items(world.get('levels'))) if (!level.exists('file')) kept++;
        }
        if (kept > 0) throw 'the switch to one file per level left $kept levels in the main file';
        LevelsFormat.setExternal(switched, ldtk.get('externalLevels') == true);
        if (ldtk.get('externalLevels') != true && LevelsJson.print(LevelsFormat.layout(switched)) != text) throw 'the switch to one file per level and back gives another text';

        sys.io.File.saveContent(args[2], LevelsJson.print(LevelsFormat.toLdtk(read)));
        Sys.println('levels-format: $files levels in a file of their own, put back the same');
        Sys.println('levels-format: ${args[0]} ${sys.io.File.getContent(args[0]).length} -> ${text.length} characters');

    }

}

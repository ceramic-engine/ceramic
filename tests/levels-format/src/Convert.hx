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
        for (world in LevelsFormat.items(marked.get('worlds'))) {
            final levels:Array<Dynamic> = world.get('levels');
            for (i in 0...levels.length) {
                if (index++ % 2 == 1) continue;
                // Where the key goes in a level: before its fields and its layers
                final level:ceramic.LevelsJson.LevelsJsonObject = levels[i];
                final withKey = new ceramic.LevelsJson.LevelsJsonObject();
                for (key in level.keys) {
                    if ((key == 'fields' || key == 'layers') && !withKey.exists('external')) withKey.set('external', true);
                    withKey.set(key, level.get(key));
                }
                levels[i] = withKey;
            }
        }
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

        sys.io.File.saveContent(args[2], LevelsJson.print(LevelsFormat.toLdtk(read)));
        Sys.println('levels-format: $files levels in a file of their own, put back the same');
        Sys.println('levels-format: ${args[0]} ${sys.io.File.getContent(args[0]).length} -> ${text.length} characters');

    }

}

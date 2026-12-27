package;

import ceramic.App;
import ceramic.Entity;
import ceramic.InitSettings;

/**
 * Writes everything the levels plugin builds from `.levels` files, as
 * text: one file of text for each levels file (see `check.sh`).
 *
 * Two versions of the plugin that build the same thing write the same
 * text. It is how a change of the way the files are read is checked: the
 * text written before the change is kept, and compared with the one
 * written after.
 *
 * - `LEVELS_PARITY_IN`: a folder of `.levels` files, each whole in one file;
 * - `LEVELS_PARITY_OUT`: the folder the texts are written in.
 */
class Project extends Entity {

    /** What is left out of the text, by the name of its class then of its field: said with the reason. */
    static final LEFT_OUT:Map<String, Array<String>> = [
        // The asset and the plugin objects the data came with: not part of what is read
        'ceramic.Levels' => ['asset', 'spawnCreate', 'spawnRestore', 'spawnedById',
            // What read a level kept in a file of its own, once: such levels are put back in the document before anything is built
            'loadExternalLevelData'],
        // The layer of an entity, found when it is first asked for or given when the layer is built: `layerId` says which it is either way
        'ceramic.LevelEntity' => ['_layerInstance'],
    ];

    var failures = 0;

    var files = 0;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        App.app.onceReady(this, ready);

    }

    function ready() {

        #if (sys || nodejs)
        final from = Sys.getEnv('LEVELS_PARITY_IN');
        final to = Sys.getEnv('LEVELS_PARITY_OUT');
        if (from == null || to == null || from == '' || to == '') {
            fail('LEVELS_PARITY_IN and LEVELS_PARITY_OUT are not given');
            finish();
            return;
        }
        final names = [for (name in sys.FileSystem.readDirectory(from)) if (StringTools.endsWith(name, '.levels')) name];
        names.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        for (name in names) {
            try {
                final exported = new StringBuf();
                final text = textOf(sys.io.File.getContent(from + '/' + name), from, exported);
                final base = to + '/' + name.substr(0, name.length - '.levels'.length);
                sys.io.File.saveContent(base + '.txt', text);
                sys.io.File.saveContent(base + '.export.txt', exported.toString());
                files++;
                App.app.logger.info('parity: $name, ${text.length} characters, ${exported.length} exported');
            }
            catch (e:Dynamic) {
                fail('$name: $e');
            }
        }
        #else
        fail('this check needs a file system');
        #end
        finish();

    }

    /**
     * Everything the plugin builds from the text of a levels file: the
     * levels and their definitions, then the tilesets and the tilemaps as
     * they are without the pictures of the tilesets, the tiles of the rules
     * computed.
     *
     * `exported` receives what an export to LDtk gives from the same file:
     * a line for each thing that is left out (LDtk has one image per
     * tileset, and one tileset per layer), then the project.
     */
    function textOf(source:String, folder:String, exported:StringBuf):String {

        final parser = new ceramic.LevelsParser();
        final doc = parser.readDocument(source);
        if (doc == null) throw 'not a levels file';
        #if (sys || nodejs)
        // The levels that are in a file of their own, read from the same folder
        if (parser.levelFiles(doc).length > 0) {
            ceramic.LevelsFormat.join(doc, path -> ceramic.LevelsJson.parse(sys.io.File.getContent(folder + '/' + path)));
        }
        #end
        final levels = parser.levelsOfDocument(doc);
        if (levels == null) throw 'no data built';
        parser.loadTilemaps(levels, null, []);
        ceramic.LevelRuleRunner.computeAll(levels);
        parser.loadLevelTilemaps(levels);
        final dump = new Dump(LEFT_OUT);
        dump.value(levels, 0);
        final leftOut:Array<String> = [];
        final ldtk = ceramic.LevelsExport.toLdtk(doc, levels, leftOut);
        for (line in leftOut) exported.add('left out: ' + line + '\n');
        exported.add(ceramic.LevelsJson.print(ldtk));
        return dump.out.toString();

    }

    function fail(name:String):Void {

        failures++;
        App.app.logger.error('FAILED $name');

    }

    function finish():Void {

        App.app.logger.info('parity: $files files, $failures failed');
        #if (headless && nodejs)
        js.Node.process.exit(failures == 0 ? 0 : 1);
        #end

    }

}

/** Writes a value and all it holds as text, the same way each time. */
class Dump {

    public final out = new StringBuf();

    final leftOut:Map<String, Array<String>>;

    /** The objects already written, with the number they were given: written once, named after. */
    final seen = new haxe.ds.ObjectMap<{}, Int>();

    var count = 0;

    /** The fields every entity and every model has: not what the plugin read. */
    final entityFields:Map<String, Bool> = new Map();

    public function new(leftOut:Map<String, Array<String>>) {
        this.leftOut = leftOut;
        for (name in Type.getInstanceFields(ceramic.Entity)) entityFields.set(name, true);
        for (name in Type.getInstanceFields(tracker.Model)) entityFields.set(name, true);
    }

    inline function indent(depth:Int):Void {
        for (_ in 0...depth) out.add(' ');
    }

    public function value(v:Dynamic, depth:Int):Void {

        if (v == null) {
            out.add('null');
            return;
        }
        if (Std.isOfType(v, Bool) || Std.isOfType(v, Int) || Std.isOfType(v, Float)) {
            out.add(Std.string(v));
            return;
        }
        if (Std.isOfType(v, String)) {
            out.add(haxe.Json.stringify(v));
            return;
        }
        if (Reflect.isFunction(v)) {
            out.add('<function>');
            return;
        }
        if (Reflect.isEnumValue(v)) {
            out.add(Std.string(v));
            return;
        }
        if (Std.isOfType(v, Array)) {
            final list:Array<Dynamic> = v;
            list_(list, depth);
            return;
        }
        #if js
        // A typed array: its numbers
        if (js.Syntax.code('ArrayBuffer.isView({0})', v)) {
            final numbers:Array<Dynamic> = js.Syntax.code('Array.from({0})', v);
            out.add('typed');
            list_(numbers, depth);
            return;
        }
        #end
        if (seen.exists(v)) {
            out.add('@' + seen.get(v));
            return;
        }
        final number = ++count;
        seen.set(v, number);
        if (Std.isOfType(v, haxe.Constraints.IMap)) {
            final map:haxe.Constraints.IMap<Dynamic, Dynamic> = v;
            final keys:Array<Dynamic> = [for (key in map.keys()) key];
            final texts = new Map<String, Dynamic>();
            final names:Array<String> = [];
            for (key in keys) {
                // (a key that is an object is told by what it is, which says nothing of its place)
                final name = Std.isOfType(key, String) || Std.isOfType(key, Int) ? Std.string(key) : '<object>';
                texts.set(name, key);
                names.push(name);
            }
            names.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
            out.add('map#$number {\n');
            for (name in names) {
                indent(depth + 1);
                out.add(name + ': ');
                value(map.get(texts.get(name)), depth + 1);
                out.add('\n');
            }
            indent(depth);
            out.add('}');
            return;
        }
        final cls = Type.getClass(v);
        if (cls == null) {
            // A plain object
            final names = Reflect.fields(v);
            names.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
            out.add('object#$number {\n');
            for (name in names) {
                indent(depth + 1);
                out.add(name + ': ');
                value(Reflect.field(v, name), depth + 1);
                out.add('\n');
            }
            indent(depth);
            out.add('}');
            return;
        }
        final className = Type.getClassName(cls);
        if (Std.isOfType(v, ceramic.Texture) || Std.isOfType(v, ceramic.Visual)) {
            out.add('<$className>');
            return;
        }
        final skipped = leftOut.exists(className) ? leftOut.get(className) : [];
        final isEntity = Std.isOfType(v, Entity);
        final names = [for (name in Type.getInstanceFields(cls)) if (skipped.indexOf(name) == -1 && !(isEntity && entityFields.exists(name))) name];
        names.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        out.add('$className#$number {\n');
        for (name in names) {
            final field:Dynamic = Reflect.field(v, name);
            if (Reflect.isFunction(field)) continue;
            indent(depth + 1);
            out.add(name + ': ');
            value(field, depth + 1);
            out.add('\n');
        }
        indent(depth);
        out.add('}');

    }

    function list_(list:Array<Dynamic>, depth:Int):Void {

        var plain = true;
        for (item in list) {
            if (item != null && !Std.isOfType(item, Bool) && !Std.isOfType(item, Int) && !Std.isOfType(item, Float) && !Std.isOfType(item, String)) {
                plain = false;
                break;
            }
        }
        if (plain) {
            // Numbers and texts on one line
            out.add('[');
            for (i in 0...list.length) {
                if (i > 0) out.add(',');
                value(list[i], depth);
            }
            out.add(']');
            return;
        }
        out.add('[\n');
        for (item in list) {
            indent(depth + 1);
            value(item, depth + 1);
            out.add('\n');
        }
        indent(depth);
        out.add(']');

    }

}

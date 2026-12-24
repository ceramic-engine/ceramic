package tools;

import ceramic.GenerateSchema;
import haxe.Json;
import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import tools.Helpers.*;

using StringTools;

/**
 * Finds the `.schema` and `.collection` files of a project and writes the
 * Haxe classes generated from them in its `gen/` directory.
 *
 * The generation itself is done by `ceramic.GenerateSchema`, which is shared
 * with the runtime (`lib/src` of the plugin) so that the editor runs the exact same code.
 */
class SchemaFiles {

    /**
     * File (relative to `gen/`) that lists what the last generation wrote,
     * so that a class whose type was removed from the schema is removed too.
     */
    static inline var MANIFEST:String = 'schema/.generated.json';

    /**
     * The directories where the assets of the project are: its own `assets`
     * directory, then the extra ones declared by the project and its plugins.
     */
    static function assetDirs(projectPath:String, ?project:Project):Array<String> {

        var dirs = [Path.join([projectPath, 'assets'])];
        if (project != null && project.app != null) {
            var extraAssets:Array<String> = project.app.assets;
            if (extraAssets != null) {
                for (extra in extraAssets) {
                    var dir = Path.isAbsolute(extra) ? extra : Path.join([projectPath, extra]);
                    if (dirs.indexOf(dir) == -1) dirs.push(dir);
                }
            }
        }
        return dirs;

    }

    /**
     * Every file with the given extension in the asset directories of the project.
     * When the same relative path exists in several directories, the first one wins,
     * like for any other asset.
     */
    static function find(projectPath:String, project:Project, extension:String):Array<String> {

        var found:Array<String> = [];
        var names = new Map<String,Bool>();
        for (dir in assetDirs(projectPath, project)) {
            if (FileSystem.exists(dir) && FileSystem.isDirectory(dir)) {
                for (name in Files.getFlatDirectory(dir)) {
                    if (name.toLowerCase().endsWith(extension) && !names.exists(name)) {
                        names.set(name, true);
                        found.push(Path.join([dir, name]));
                    }
                }
            }
        }
        found.sort(Reflect.compare);
        return found;

    }

    /**
     * The directories where the source files of the project are: its `src`
     * directory, then the extra class paths it declares inside its own
     * directory. The class paths of libraries and of plugins are not looked at.
     */
    static function sourceDirs(projectPath:String, ?project:Project):Array<String> {

        var root = Path.normalize(projectPath);
        var dirs = [Path.join([root, 'src'])];
        if (project != null && project.app != null) {
            var paths:Array<String> = project.app.paths;
            if (paths != null) {
                for (extra in paths) {
                    var dir = Path.normalize(Path.isAbsolute(extra) ? extra : Path.join([root, extra]));
                    if (!dir.startsWith(root + '/') || dir == Path.join([root, 'gen'])) continue;
                    if (dirs.indexOf(dir) == -1) dirs.push(dir);
                }
            }
        }
        return dirs;

    }

    /**
     * The modules of the project that hold a class or an enum marked `@schema`
     * (`game.model.DoorState`), sorted. Only the text of each file is looked
     * at: a file that does not contain `@schema` is not a candidate, and the
     * compiler tells which types of a candidate really are marked.
     *
     * A `@schema` written in a comment, a string or a regular expression does
     * not count (see `codeOnly()`).
     */
    public static function modules(projectPath:String, ?project:Project):Array<String> {

        var found:Array<String> = [];
        var marked = ~/(^|[^A-Za-z0-9_:@])@schema\b/m;
        for (dir in sourceDirs(projectPath, project)) {
            if (!FileSystem.exists(dir) || !FileSystem.isDirectory(dir)) continue;
            for (name in Files.getFlatDirectory(dir)) {
                if (!name.endsWith('.hx') || name.endsWith('import.hx')) continue;
                var content = File.getContent(Path.join([dir, name]));
                // Most files never mention `@schema`: those are skipped at once. The
                // few that do are cleaned and looked at again, as the mention can
                // be in a comment or in a string
                if (content.indexOf('@schema') == -1 || !marked.match(content)) continue;
                if (!marked.match(codeOnly(content))) continue;
                var module = name.substr(0, name.length - 3).replace('/', '.').replace('\\', '.');
                if (found.indexOf(module) == -1) found.push(module);
            }
        }
        found.sort(Reflect.compare);
        return found;

    }

    /**
     * The code of a Haxe file with its comments, the content of its strings
     * and its regular expressions replaced by spaces. Line breaks are kept,
     * so every character left is where it was.
     *
     * It reads the text like the Haxe lexer does, without parsing it: the
     * code written in the `${...}` of a single quoted string is followed to
     * find where the string ends, and is blanked with it.
     */
    public static function codeOnly(code:String):String {

        var out = new StringBuf();
        blankCode(code, 0, out, false);
        return out.toString();

    }

    /**
     * Copies code from `i`, blanking what is not code. With `inString`, the code
     * is the one of a `${...}` of a string: nothing of it is kept, and the
     * closing brace ends it.
     * @return The position after what was read
     */
    static function blankCode(code:String, i:Int, out:StringBuf, inString:Bool):Int {

        var len = code.length;
        var braces = 0;

        while (i < len) {
            var c = code.fastCodeAt(i);
            var next = i + 1 < len ? code.fastCodeAt(i + 1) : -1;

            if (c == '/'.code && next == '/'.code) {
                // Line comment: up to the end of the line
                while (i < len && code.fastCodeAt(i) != '\n'.code) {
                    out.addChar(code.fastCodeAt(i) == '\r'.code ? '\r'.code : ' '.code);
                    i++;
                }
            }
            else if (c == '/'.code && next == '*'.code) {
                // Block comment: up to the next `*/`, or to the end when it is not closed
                var end = code.indexOf('*/', i + 2);
                end = end == -1 ? len : end + 2;
                i = blankUntil(code, i, end, out);
            }
            else if (c == '~'.code && next == '/'.code) {
                // Regular expression: up to the next `/` that is not escaped, then its flags
                var end = i + 2;
                while (end < len && code.fastCodeAt(end) != '/'.code && code.fastCodeAt(end) != '\n'.code) {
                    end += code.fastCodeAt(end) == '\\'.code ? 2 : 1;
                }
                i = blankUntil(code, i, end < len ? end + 1 : len, out);
            }
            else if (c == '"'.code) {
                i = blankString(code, i, out, false);
            }
            else if (c == "'".code) {
                i = blankString(code, i, out, true);
            }
            else {
                if (inString) {
                    if (c == '{'.code) braces++;
                    else if (c == '}'.code) {
                        if (braces == 0) return i;
                        braces--;
                    }
                }
                out.addChar(inString && c != '\n'.code && c != '\r'.code ? ' '.code : c);
                i++;
            }
        }
        return i;

    }

    /**
     * Blanks a string that starts at `i` with its quote.
     * @param interpolated Whether `${...}` holds code, as in a single quoted string
     * @return The position after the closing quote
     */
    static function blankString(code:String, i:Int, out:StringBuf, interpolated:Bool):Int {

        var len = code.length;
        var quote = code.fastCodeAt(i);
        out.addChar(' '.code);
        i++;

        while (i < len) {
            var c = code.fastCodeAt(i);
            if (c == '\\'.code) {
                // An escaped character, which can be the quote itself
                i = blankUntil(code, i, i + 2 < len ? i + 2 : len, out);
            }
            else if (interpolated && c == "$".code && i + 1 < len && code.fastCodeAt(i + 1) == '{'.code) {
                // Code inside the string: read as code, to find the brace that really closes it
                i = blankUntil(code, i, i + 2, out);
                i = blankCode(code, i, out, true);
            }
            else if (c == quote) {
                out.addChar(' '.code);
                return i + 1;
            }
            else {
                out.addChar(c == '\n'.code || c == '\r'.code ? c : ' '.code);
                i++;
            }
        }
        return i;

    }

    /** Blanks from `i` to `end` (excluded), keeping the line breaks. Returns `end`. */
    static function blankUntil(code:String, i:Int, end:Int, out:StringBuf):Int {

        while (i < end) {
            var c = code.fastCodeAt(i);
            out.addChar(c == '\n'.code || c == '\r'.code ? c : ' '.code);
            i++;
        }
        return end;

    }

    /**
     * Whether the project has a schema: at least one `.schema` file, or a
     * class marked `@schema`.
     */
    public static function hasSchema(projectPath:String, ?project:Project):Bool {

        return find(projectPath, project, '.schema').length > 0 || modules(projectPath, project).length > 0;

    }

    /**
     * Generate the classes of the schema in the `gen/` directory of the project.
     * Files are only written when their content changes, and the files of a
     * previous generation that are not generated anymore are deleted.
     * Stops with an error if a schema is not valid.
     */
    public static function generate(projectPath:String, ?project:Project):Void {

        var genPath = Path.join([projectPath, 'gen']);
        var manifestPath = Path.join([genPath, MANIFEST]);

        var schemaPaths = find(projectPath, project, '.schema');
        var classModules = modules(projectPath, project);
        if (schemaPaths.length == 0 && classModules.length == 0 && !FileSystem.exists(manifestPath)) {
            // No schema, and nothing generated before: nothing to do
            return;
        }

        var schemas:Array<GenerateSchemaSource> = [];
        for (path in schemaPaths) {
            schemas.push({ path: path, content: File.getContent(path) });
        }
        var collections:Array<GenerateSchemaSource> = [];
        for (path in find(projectPath, project, '.collection')) {
            collections.push({ path: path, content: File.getContent(path) });
        }

        var result = GenerateSchema.generate(schemas, collections, classModules);

        if (result.errors.length > 0) {
            for (message in result.errors) {
                error(message);
            }
            fail('Invalid schema, see above.');
        }

        // Files of the previous generation
        var previous:Array<String> = [];
        if (FileSystem.exists(manifestPath)) {
            try {
                previous = Json.parse(File.getContent(manifestPath));
            }
            catch (e:Dynamic) {
                previous = [];
            }
        }

        // Write what changed
        for (path in result.paths) {
            var filePath = Path.join([genPath, path]);
            var content = result.files.get(path);
            if (!FileSystem.exists(filePath) || File.getContent(filePath) != content) {
                var dir = Path.directory(filePath);
                if (!FileSystem.exists(dir)) {
                    FileSystem.createDirectory(dir);
                }
                File.saveContent(filePath, content);
            }
        }

        // Delete what is not generated anymore
        for (path in previous) {
            if (result.files.exists(path)) continue;
            if (path.indexOf('..') != -1 || Path.isAbsolute(path) || !path.endsWith('.hx')) continue;
            var filePath = Path.join([genPath, path]);
            if (FileSystem.exists(filePath) && !FileSystem.isDirectory(filePath)) {
                FileSystem.deleteFile(filePath);
            }
        }

        // Remember what was written
        if (result.paths.length > 0) {
            var manifestDir = Path.directory(manifestPath);
            if (!FileSystem.exists(manifestDir)) {
                FileSystem.createDirectory(manifestDir);
            }
            var manifest = Json.stringify(result.paths, null, '  ');
            if (!FileSystem.exists(manifestPath) || File.getContent(manifestPath) != manifest) {
                File.saveContent(manifestPath, manifest);
            }
        }
        else if (FileSystem.exists(manifestPath)) {
            FileSystem.deleteFile(manifestPath);
        }

    }

}

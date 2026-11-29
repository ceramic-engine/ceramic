package tools;

import haxe.io.Path;

using StringTools;

class Ceramic {

    static function main():Void {

        var cwd = Path.normalize(Sys.getCwd());
        while (cwd.endsWith('/')) cwd = cwd.substring(0, cwd.length - 1);

        final args = Sys.args();
        final ceramicPath = Path.directory(Native.executablePath());

        // A project can name the ceramic it is made with: this one hands over to it
        final localTools = localToolsPath(cwd, args);
        if (localTools != null && !samePath(localTools, ceramicPath)) {
            var command = Path.join([localTools, 'ceramic']);
            if (Sys.systemName() == 'Windows' && sys.FileSystem.exists(command + '.exe')) command += '.exe';
            Sys.exit(Sys.command(command, args));
            return;
        }

        run(cwd, args, ceramicPath);

    }

    /** The name of the file by which a project says which ceramic it is made with. */
    public static inline final LOCAL_TOOLS_FILE:String = '.ceramic-tools';

    /**
     * The `tools` folder of the ceramic a project asks for, or `null` when it
     * asks for none.
     *
     * A project asks with a `.ceramic-tools` file, in its folder or in a
     * parent one: the file holds the path of the `tools` folder of a ceramic
     * installation, absolute or relative to the folder of the file (a ceramic
     * kept as a git submodule of the project: `git/ceramic/tools`). The
     * folder looked from is the current one, or the one given with `--cwd`.
     */
    public static function localToolsPath(cwd:String, args:Array<String>):Null<String> {

        var from = cwd;
        final index = args.indexOf('--cwd');
        if (index != -1 && index + 1 < args.length) {
            from = args[index + 1];
            if (!Path.isAbsolute(from)) from = Path.join([cwd, from]);
        }
        from = Path.normalize(from);
        while (from.length > 1 && from.endsWith('/')) from = from.substring(0, from.length - 1);

        while (true) {
            final file = Path.join([from, LOCAL_TOOLS_FILE]);
            if (sys.FileSystem.exists(file) && !sys.FileSystem.isDirectory(file)) {
                var tools = sys.io.File.getContent(file).trim();
                if (tools != '') {
                    if (!Path.isAbsolute(tools)) tools = Path.join([from, tools]);
                    tools = Path.normalize(tools);
                    var command = Path.join([tools, 'ceramic']);
                    if (!sys.FileSystem.exists(command) && !sys.FileSystem.exists(command + '.exe')) {
                        Sys.stderr().writeString('Invalid ceramic path in ' + file + ': ' + tools + '\n');
                        Sys.exit(1);
                    }
                    return tools;
                }
            }
            final parent = Path.directory(from);
            if (parent == from || parent == '') break;
            from = parent;
        }
        return null;

    }

    static function samePath(a:String, b:String):Bool {

        inline function real(path:String):String {
            var full = try sys.FileSystem.fullPath(path) catch (e:Dynamic) path;
            full = Path.normalize(full);
            while (full.length > 1 && full.endsWith('/')) full = full.substring(0, full.length - 1);
            return Sys.systemName() == 'Windows' ? full.toLowerCase() : full;
        }
        return real(a) == real(b);

    }

    static function run(cwd:String, args:Array<String>, ceramicPath:String):Void {

        if (args.length > 0 && args[0] != '--help') {
            @:privateAccess Tools.run(cwd, [].concat(args), ceramicPath);
        } else {
            @:privateAccess Tools.run(cwd, ['help'], ceramicPath);
        }

    }

}

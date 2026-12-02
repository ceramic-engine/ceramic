package ceramic;

#if (cpp && linc_efsw)
import efsw.Efsw;
import efsw.EfswAction;
#end

using StringTools;

/**
 * Folder watching with the notifications of the system: FSEvents on macOS,
 * ReadDirectoryChangesW on Windows, inotify on Linux (through efsw). A
 * watched folder costs nothing while nothing changes in it, where polling
 * lists it again and again.
 *
 * Available on native desktop builds of the clay backend (`isSupported()`).
 * Elsewhere, and when the system refuses a folder (a network volume, a
 * watch that overlaps another one), `watch` returns null and the caller
 * keeps its own polling.
 *
 * The system may report a change more than once, or report a creation and
 * a write as two events: callers should treat an event as "something
 * changed here" and compare with what they knew, as `WatchDirectory` does.
 *
 * ```haxe
 * final stop = NativeFileWatch.watch('/path/to/assets', true, (action, path, previousPath) -> {
 *     trace('$action $path');
 * });
 * if (stop == null) {
 *     // Not available: poll instead
 * }
 * ```
 */
class NativeFileWatch {

    /** The text of the last error of `watch`, if any. */
    public static var lastError(default, null):Null<String> = null;

    /** Whether folders can be watched this way on this build. */
    public static inline function isSupported():Bool {
        #if (cpp && linc_efsw)
        return true;
        #else
        return false;
        #end
    }

    #if (cpp && linc_efsw)

    /** The watches of efsw by folder (one per folder: efsw refuses the same folder twice). */
    static final byPath:Map<String, FolderWatch> = new Map();

    /** The same watches by efsw id. */
    static final byId:Map<Int, FolderWatch> = new Map();

    static var threadStarted:Bool = false;

    /** Released by the main thread once it took the events the waiting thread told about. */
    static final drained = new sys.thread.Lock();

    static final ids:Array<Int> = [];
    static final actions:Array<Int> = [];
    static final directories:Array<String> = [];
    static final names:Array<String> = [];
    static final oldNames:Array<String> = [];

    #end

    /**
     * Starts watching the folder at `path`, and its subfolders when
     * `recursive`. `onChange(action, path, previousPath)` is called on the
     * main thread for each change, with the absolute path of what changed
     * (`previousPath` is only given for `RENAME`, within the same folder).
     *
     * Returns a function that ends this watch, or null if the folder could
     * not be watched (see `lastError`).
     */
    public static function watch(path:String, recursive:Bool, onChange:(action:NativeFileWatchAction, path:String, previousPath:Null<String>) -> Void):Null<() -> Void> {

        #if (cpp && linc_efsw)

        lastError = null;
        final root = normalize(path);

        var folder = byPath.get(root);
        if (folder != null && recursive && !folder.recursive) {
            // Asked for more than the current watch gives: replaced by a recursive one
            Efsw.removeWatch(folder.id);
            byId.remove(folder.id);
            final id = Efsw.addWatch(root, true);
            if (id <= 0) {
                lastError = 'Cannot watch $root: ' + Efsw.lastError() + ' (' + id + ')';
                byPath.remove(root);
                // The listeners already there get the polling of their caller back
                for (listener in folder.listeners) listener.failed = true;
                return null;
            }
            folder.id = id;
            folder.recursive = true;
            byId.set(id, folder);
        }
        else if (folder == null) {
            final id = Efsw.addWatch(root, recursive);
            if (id <= 0) {
                lastError = 'Cannot watch $root: ' + Efsw.lastError() + ' (' + id + ')';
                return null;
            }
            folder = new FolderWatch(id, root, recursive);
            byPath.set(root, folder);
            byId.set(id, folder);
        }

        ensureThread();

        final listener = new Listener(recursive, onChange);
        folder.listeners.push(listener);
        final watched = folder;

        return () -> {
            if (!watched.listeners.remove(listener)) return;
            if (watched.listeners.length == 0 && byPath.get(watched.root) == watched) {
                Efsw.removeWatch(watched.id);
                byPath.remove(watched.root);
                byId.remove(watched.id);
            }
        };

        #else

        lastError = 'Not supported on this target';
        return null;

        #end

    }

    #if (cpp && linc_efsw)

    static function normalize(path:String):String {
        var result = Path.normalize(path);
        while (result.length > 1 && (result.endsWith('/') || result.endsWith('\\'))) result = result.substr(0, result.length - 1);
        return result;
    }

    /**
     * One thread waits for the events (out of the GC, no wake up while
     * nothing happens), tells the main thread, and waits for it to take them.
     */
    static function ensureThread():Void {

        if (threadStarted) return;
        threadStarted = true;

        sys.thread.Thread.create(() -> {
            while (true) {
                if (!Efsw.waitEvents(-1)) continue;
                Runner.runInMain(dispatch);
                drained.wait();
            }
        });

    }

    static function dispatch():Void {

        ids.resize(0);
        actions.resize(0);
        directories.resize(0);
        names.resize(0);
        oldNames.resize(0);
        final count = Efsw.pollEvents(ids, actions, directories, names, oldNames);
        drained.release();

        for (i in 0...count) {
            final folder = byId.get(ids[i]);
            if (folder == null) continue;

            final directory = folder.reported(directories[i]);
            final path = directory + names[i];
            final action:NativeFileWatchAction = switch (actions[i] : EfswAction) {
                case ADD: CREATE;
                case DELETE: REMOVE;
                case MODIFIED: MODIFY;
                case MOVED: RENAME;
            }
            final previousPath = action == RENAME ? directory + oldNames[i] : null;
            final direct = normalize(directory) == folder.root;

            for (listener in folder.listeners.copy()) {
                if (listener.failed || (!listener.recursive && !direct)) continue;
                listener.onChange(action, path, previousPath);
            }
        }

    }

    #end

}

#if (cpp && linc_efsw)

private class FolderWatch {

    public var id:Int;

    public final root:String;

    public var recursive:Bool;

    public final listeners:Array<Listener> = [];

    /**
     * The folder as the system names it, when it differs from `root` (on
     * macOS, `/tmp` is `/private/tmp` for FSEvents): events under it are
     * reported under `root`.
     */
    final realRoot:Null<String>;

    public function new(id:Int, root:String, recursive:Bool) {
        this.id = id;
        this.root = root;
        this.recursive = recursive;
        var real:Null<String> = null;
        try {
            real = Path.normalize(sys.FileSystem.fullPath(root));
            while (real.length > 1 && real.endsWith('/')) real = real.substr(0, real.length - 1);
        }
        catch (e:Dynamic) {}
        realRoot = real != null && real != root ? real : null;
    }

    /** `directory` (with a final separator) as seen from `root`. */
    public function reported(directory:String):String {
        directory = directory.replace('\\', '/');
        if (!directory.endsWith('/')) directory += '/';
        if (realRoot != null && (directory == realRoot + '/' || directory.startsWith(realRoot + '/')) && !directory.startsWith(root + '/')) {
            return root + directory.substr(realRoot.length);
        }
        return directory;
    }

}

private class Listener {

    public final recursive:Bool;

    public final onChange:(action:NativeFileWatchAction, path:String, previousPath:Null<String>) -> Void;

    /** Set when the watch it relied on was lost: it gets nothing more. */
    public var failed:Bool = false;

    public function new(recursive:Bool, onChange:(action:NativeFileWatchAction, path:String, previousPath:Null<String>) -> Void) {
        this.recursive = recursive;
        this.onChange = onChange;
    }

}

#end

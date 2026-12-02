package;

import ceramic.Entity;
import ceramic.InitSettings;
import ceramic.Shortcuts.*;
import ceramic.WatchDirectory;

/**
 * Checks `WatchDirectory` (see `check.sh`): the folder `watch-check` of the
 * app storage is watched, a file is created, modified and deleted in it,
 * and each change must come as a `directoryChange`. On native desktop
 * builds, also checks that the folder is followed with the notifications of
 * the system (`ceramic.NativeFileWatch`).
 *
 * The folder is kept from one run to the next; only the file made by the
 * check is deleted.
 *
 * Prints `WATCH` lines, then `WATCH OK` or `WATCH FAILED`, and quits.
 */
class Project extends Entity {

    final problems:Array<String> = [];

    var root:String;

    var watcher:WatchDirectory;

    var changes:Int = 0;

    var lastFiles:Null<Map<String, Float>> = null;

    function new(settings:InitSettings) {

        super();

        settings.targetWidth = 320;
        settings.targetHeight = 240;

        app.onceReady(this, ready);

    }

    function expect(what:String, ok:Bool) {
        log.info('WATCH ' + (ok ? 'ok   ' : 'FAIL ') + what);
        if (!ok) problems.push(what);
    }

    function steps(list:Array<() -> Void>) {
        if (list.length == 0) return;
        list.shift()();
        if (list.length > 0) ceramic.Timer.delay(this, 1.2, () -> steps(list));
    }

    function ready() {

        #if sys
        root = ceramic.Path.join([app.backend.info.storageDirectory(), 'watch-check']);
        if (!sys.FileSystem.exists(root)) sys.FileSystem.createDirectory(root);
        final file = root + '/a.txt';
        if (sys.FileSystem.exists(file)) sys.FileSystem.deleteFile(file);

        // Polled every 0.1 s when the notifications are not there
        watcher = new WatchDirectory(0.1);
        watcher.onDirectoryChange(this, (path, newFiles, previousFiles) -> {
            changes++;
            lastFiles = [for (name => time in newFiles) name => time];
            log.info('WATCH change: ' + [for (name in newFiles.keys()) name].join(', '));
        });
        watcher.watchDirectory(root);

        var before = 0;
        steps([
            () -> {},
            () -> {
                #if (cpp && linc_efsw)
                final native = @:privateAccess watcher.nativeWatches;
                expect('the folder is followed with the notifications of the system', native != null && native.exists(root));
                #end
                before = changes;
            },
            () -> {
                expect('no change told while nothing changes', changes == before);
                sys.io.File.saveContent(file, 'one');
            },
            () -> {
                expect('a file created is told', lastFiles != null && lastFiles.exists('a.txt'));
                before = changes;
                // Another size and another time (modification times of one
                // second on some systems)
                sys.io.File.saveContent(file, 'one, two, three');
                Sys.command('touch', ['-t', '203001010000', file]);
            },
            () -> {
                expect('a file modified is told', changes > before);
                sys.FileSystem.deleteFile(file);
            },
            () -> {
                expect('a file deleted is told', lastFiles != null && !lastFiles.exists('a.txt'));
                watcher.stopWatchingDirectory(root);
                if (problems.length == 0) log.success('WATCH OK');
                else log.error('WATCH FAILED: ' + problems.join(' / '));
                Sys.exit(problems.length == 0 ? 0 : 1);
            }
        ]);
        #else
        log.info('WATCH not checked on this target');
        #end

    }

}

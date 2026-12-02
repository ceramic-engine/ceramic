package ceramic;

/** What happened to a file or a folder watched by `NativeFileWatch`. */
enum abstract NativeFileWatchAction(String) to String {

    /** Created, or moved into the watched folder. */
    var CREATE = 'create';

    /** Its content or its attributes changed. */
    var MODIFY = 'modify';

    /** Deleted, or moved out of the watched folder. */
    var REMOVE = 'remove';

    /** Renamed within its folder (`previousPath` is its former path). */
    var RENAME = 'rename';

}

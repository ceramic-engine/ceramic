package ceramic;

import haxe.io.Bytes;

/**
 * The icons of Lucide (https://lucide.dev, ISC license), by name: their
 * SVG text, the words that describe them, and the names they had in older
 * versions of Lucide.
 *
 * The icons are one text asset (`lucide.txt`): call `Lucide.load()` once,
 * when the app starts. With the define `lucide_embedded` they are in the
 * code instead and nothing has to be loaded.
 *
 * ```haxe
 * Lucide.load(success -> {
 *     final svg = Lucide.svg('bell');
 * });
 * ```
 *
 * `LucideIcon` names every icon for the code. The set of icons is the one
 * of the version `Lucide.version`: `plugins/lucide/tools/update.js` takes
 * another one.
 */
class Lucide {

    /** What every icon of Lucide starts with: 24 x 24, drawn with a line of the current color. */
    public static inline final SVG_HEAD:String = '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">';

    /** The folder the icons have in the asset source of a glaze app: `lucide/bell.svg`. */
    public static inline final PATH_PREFIX:String = 'lucide/';

    static var loadedVersion:Null<String> = null;

    static var allNames:Array<String> = null;

    static var allTags:Array<String> = null;

    static var allBodies:Array<String> = null;

    static var indexes:Map<String, Int> = null;

    /** The names of before, to the name of now. */
    static var aliases:Map<String, String> = null;

    static var cachedBytes:Map<String, Bytes> = null;

    /** Called once the icons are there. */
    static var waiting:Array<() -> Void> = [];

    /** Whether the icons are there: always with `lucide_embedded`, else once `load()` is done. */
    public static var ready(get, never):Bool;
    static function get_ready():Bool {
        ensure();
        return allNames != null;
    }

    /** The version of Lucide the icons are from, or null while they are not there. */
    public static var version(get, never):Null<String>;
    static function get_version():Null<String> {
        ensure();
        return loadedVersion;
    }

    static inline function ensure():Void {
        #if lucide_embedded
        if (allNames == null) {
            take(LucideEmbedded.VERSION, LucideEmbedded.names(), LucideEmbedded.tags(), LucideEmbedded.bodies(), LucideEmbedded.aliases());
        }
        #end
    }

    static function take(version:String, names:Array<String>, tags:Array<String>, bodies:Array<String>, pairs:Array<String>):Void {
        loadedVersion = version;
        allNames = names;
        allTags = tags;
        allBodies = bodies;
        indexes = new Map();
        for (i in 0...names.length) indexes.set(names[i], i);
        aliases = new Map();
        var i = 0;
        while (i + 1 < pairs.length) {
            if (!indexes.exists(pairs[i]) && indexes.exists(pairs[i + 1])) aliases.set(pairs[i], pairs[i + 1]);
            i += 2;
        }
        cachedBytes = new Map();
        final callbacks = waiting;
        waiting = [];
        for (callback in callbacks) callback();
    }

    /**
     * Takes the icons from the text of a pack (`lucide.txt`): a first line
     * `lucide`, a tab and the version, then a line for each icon (its name,
     * its words separated by commas, the inside of its SVG, separated by
     * tabs) and a line for each name of before (`@`, the name, a tab, the
     * name of now). Returns false when the text is not a pack.
     */
    public static function loadPack(text:String):Bool {
        final lines = text.split('\n');
        final first = lines[0].split('\t');
        if (first.length < 2 || first[0] != 'lucide') return false;
        final names:Array<String> = [];
        final tags:Array<String> = [];
        final bodies:Array<String> = [];
        final pairs:Array<String> = [];
        for (n in 1...lines.length) {
            final line = lines[n];
            if (line.length == 0) continue;
            final parts = line.split('\t');
            if (line.charCodeAt(0) == '@'.code) {
                if (parts.length >= 2) {
                    pairs.push(parts[0].substr(1));
                    pairs.push(StringTools.trim(parts[1]));
                }
            }
            else if (parts.length >= 3) {
                names.push(parts[0]);
                tags.push(parts[1]);
                bodies.push(StringTools.trim(parts[2]));
            }
        }
        if (names.length == 0) return false;
        take(StringTools.trim(first[1]), names, tags, bodies, pairs);
        return true;
    }

    /**
     * Loads the icons from the asset `lucide.txt` of the app, then calls
     * `done`. With `lucide_embedded`, or when they are loaded already,
     * `done` is called at once.
     */
    public static function load(?done:(success:Bool) -> Void):Void {
        if (ready) {
            if (done != null) done(true);
            return;
        }
        final assets = new Assets();
        assets.addText('lucide');
        assets.onceComplete(null, success -> {
            final text = success ? assets.text('lucide') : null;
            final taken = text != null && loadPack(text);
            assets.destroy();
            if (done != null) done(taken);
        });
        assets.load();
    }

    /** Calls `callback` when the icons are there: at once when they are already. */
    public static function whenReady(callback:() -> Void):Void {
        if (ready) callback();
        else waiting.push(callback);
    }

    /** Every name of icon, in the order of the letters. Empty while the icons are not there. */
    public static function names():ReadOnlyArray<String> {
        ensure();
        return allNames != null ? allNames : [];
    }

    /**
     * The name Lucide gives now to the icon of `name`: `name` itself, or
     * the name that replaced it. Null when Lucide has no icon of that name.
     */
    public static function nameOf(name:String):Null<String> {
        ensure();
        if (indexes == null || name == null) return null;
        if (indexes.exists(name)) return name;
        return aliases.get(name);
    }

    public static inline function exists(name:String):Bool {
        return nameOf(name) != null;
    }

    /** The names of before an icon is still found by. */
    public static function namesBefore(name:String):Array<String> {
        ensure();
        final result:Array<String> = [];
        if (aliases != null) {
            for (old => now in aliases) {
                if (now == name) result.push(old);
            }
        }
        result.sort((a, b) -> a < b ? -1 : (a > b ? 1 : 0));
        return result;
    }

    /** The inside of the SVG of an icon (its paths and shapes), or null. */
    public static function body(name:String):Null<String> {
        final found = nameOf(name);
        return found != null ? allBodies[indexes.get(found)] : null;
    }

    /** The whole SVG text of an icon, or null when Lucide has no icon of that name. */
    public static function svg(name:String):Null<String> {
        final inside = body(name);
        return inside != null ? SVG_HEAD + inside + '</svg>' : null;
    }

    /** The SVG text of an icon as bytes, kept: asked again, the same bytes come back. */
    public static function bytes(name:String):Null<Bytes> {
        final found = nameOf(name);
        if (found == null) return null;
        var kept = cachedBytes.get(found);
        if (kept == null) {
            kept = Bytes.ofString(svg(found));
            cachedBytes.set(found, kept);
        }
        return kept;
    }

    /** The words Lucide describes an icon with. */
    public static function tags(name:String):Array<String> {
        final found = nameOf(name);
        if (found == null) return [];
        final text = allTags[indexes.get(found)];
        if (text.length == 0) return [];
        // A word that names a group of icons starts with `$group:`
        return [for (tag in text.split(',')) StringTools.startsWith(tag, "$group:") ? tag.substr(7) : tag];
    }

    /**
     * The icons a text finds, the best first: those whose name starts
     * with it, those whose name has it, those a word of theirs has it. Every
     * word of the text has to be found. An empty text finds every icon.
     */
    public static function search(query:String, limit:Int = -1):Array<String> {
        ensure();
        final result:Array<String> = [];
        if (allNames == null) return result;
        final words = [for (word in ~/[\s,]+/g.split(query.toLowerCase())) if (word.length > 0) word];
        if (words.length == 0) {
            for (name in allNames) {
                if (limit >= 0 && result.length >= limit) break;
                result.push(name);
            }
            return result;
        }
        final starts:Array<String> = [];
        final inName:Array<String> = [];
        final inTags:Array<String> = [];
        for (i in 0...allNames.length) {
            final name = allNames[i];
            var rank = 0;
            for (word in words) {
                final at = name.indexOf(word);
                final here = at == 0 || (at > 0 && name.charCodeAt(at - 1) == '-'.code) ? (at == 0 ? 0 : 1) : (at > 0 ? 1 : (allTags[i].indexOf(word) != -1 ? 2 : 3));
                if (here > rank) rank = here;
            }
            if (rank == 0) starts.push(name);
            else if (rank == 1) inName.push(name);
            else if (rank == 2) inTags.push(name);
        }
        // A name of before finds the icon it became
        for (old => now in aliases) {
            if (words.length == 1 && old.indexOf(words[0]) == 0 && starts.indexOf(now) == -1 && inName.indexOf(now) == -1) {
                inTags.remove(now);
                inName.push(now);
            }
        }
        for (list in [starts, inName, inTags]) {
            for (name in list) {
                if (limit >= 0 && result.length >= limit) return result;
                result.push(name);
            }
        }
        return result;
    }

    #if plugin_glaze

    /** The path of an icon in the asset source of a glaze app: `lucide/bell.svg`. A name of before gives the path of the icon of now. */
    public static function pathOf(name:String):String {
        final found = nameOf(name);
        return PATH_PREFIX + (found != null ? found : name) + '.svg';
    }

    /**
     * Gives the icons to the asset source of a glaze app, so that `Icon`,
     * buttons and whatever takes an icon of the kit draw a `LucideIcon` or
     * the path of one. Called before the icons are there, it is done when
     * they arrive.
     */
    public static function install(cx:glaze.AppContext):Void {
        final app:glaze.App = cx;
        final source = app.assetSource();
        if (!(source is glaze.CeramicAssetSource)) return;
        final target:glaze.CeramicAssetSource = cast source;
        whenReady(() -> {
            for (name in allNames) target.add(PATH_PREFIX + name + '.svg', bytes(name));
            // What was drawn without its icon draws again
            app.refreshWindows();
        });
    }

    #end

}

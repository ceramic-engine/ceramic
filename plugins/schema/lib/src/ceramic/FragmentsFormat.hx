package ceramic;

/**
 * Tells a fragments file written before the items of a fragment were
 * objects of the schema: an app does not create anything from one.
 *
 * Pure (no file access), shared by the build tools and the app: the
 * build stops on such a file and names it, instead of an app that shows
 * an empty fragment and says nothing.
 */
class FragmentsFormat {

    /**
     * Why the given content of a fragments file is of a format of
     * before, or null when it is not (or when it is not something this
     * can read: the app says what is wrong with it then).
     */
    public static function oldFormat(content:String):Null<String> {

        var root:Dynamic = try haxe.Json.parse(content) catch (e:Dynamic) null;
        if (root == null || !isObject(root)) return null;

        // The first format of the editor: a list of fragments under one key
        if (Std.isOfType(Reflect.field(root, 'fragments'), Array)) return 'its fragments are a list under "fragments"';

        for (id in Reflect.fields(root)) {
            var fragment:Dynamic = Reflect.field(root, id);
            if (!isObject(fragment)) continue;
            if (Reflect.hasField(fragment, 'schema')) return 'the fragment "$id" has a "schema" block';
            var items:Dynamic = Reflect.field(fragment, 'items');
            if (!Std.isOfType(items, Array)) continue;
            var list:Array<Dynamic> = items;
            for (item in list) {
                if (!isObject(item)) continue;
                var itemId:Dynamic = Reflect.field(item, 'id');
                if (Reflect.hasField(item, 'entity') && !Reflect.hasField(item, 'type')) return 'the item "$itemId" of "$id" names its class with "entity" (it is "type" now)';
                if (Reflect.hasField(item, 'props') && !Reflect.hasField(item, 'fields')) return 'the item "$itemId" of "$id" gives its values under "props" (it is "fields" now)';
                if (Reflect.hasField(item, 'schema')) return 'the item "$itemId" of "$id" has a "schema" block';
            }
        }
        return null;

    }

    static function isObject(value:Dynamic):Bool {

        return value != null && Type.typeof(value) == TObject;

    }

}

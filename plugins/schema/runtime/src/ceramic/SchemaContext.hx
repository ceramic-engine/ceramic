package ceramic;

/**
 * What `Schema.fill()` asks the place the data comes from: the assets to
 * load from, and the object behind an id. A levels file gives the objects
 * of its entities, a fragment the objects of its items.
 */
class SchemaContext {

    /** The assets a field that holds one (a texture, a font) is loaded from. Null for the assets of the app. */
    public var assets:Assets = null;

    public function new(?assets:Assets) {

        this.assets = assets;

    }

    /**
     * The object a field of kind `REF` points to, from the id the data
     * gives: null when there is none (yet). Nothing is found by default:
     * what fills objects from a file gives its own.
     */
    public dynamic function reference(field:SchemaField, id:String):Dynamic {

        return null;

    }

    /**
     * The row a field of kind `ROW` points to, from its id: by default,
     * the row of that id in the collection of the project the field names
     * (see `App.collections`). Null when there is none, or when the
     * collection is not loaded yet.
     */
    public dynamic function row(collection:String, id:String):Dynamic {

        var holder:Dynamic = ceramic.App.app.collections;
        if (holder == null || collection == null || id == null) return null;
        var found:Dynamic = Reflect.getProperty(holder, collection);
        if (found == null) return null;
        var rows:Collection<CollectionEntry> = found;
        return rows.get(id);

    }

}

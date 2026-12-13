package ceramic;

/**
 * What a field of a type of the schema holds, the way the schema names
 * it: the same word in a schema file, in a levels file and for a class
 * marked `@schema`.
 */
enum abstract SchemaKind(Int) from Int to Int {

    /** A type the schema has no name for: the field is known by its Haxe type alone (`SchemaField.haxeType`). */
    var OTHER = 0;

    var INT = 1;

    var FLOAT = 2;

    var BOOL = 3;

    var STRING = 4;

    /** A color, written `"#RRGGBB"` in a file. */
    var COLOR = 5;

    /** A value of an enum of the schema (`SchemaField.target` names it). */
    var ENUM = 6;

    /**
     * An object created from the same file, named by its id
     * (`SchemaField.target` is the path of its class, or null for any). A
     * class that has a converter (`App.converters`) is an asset instead,
     * loaded from what the data names.
     */
    var REF = 7;

    /** A row of a collection, named by its id (`SchemaField.target` is the collection). */
    var ROW = 8;

    /** A place, in pixels. */
    var POINT = 9;

    /** A rectangle of the image of a tileset. */
    var TILE = 10;

    /**
     * An asset, loaded from the name the data gives (`SchemaField.target`
     * is what it is: `image`, `font`...). Its class is marked `@asset`,
     * which alone says so, and has a converter (`App.converters`) that
     * loads it.
     */
    var ASSET = 11;

    /**
     * A table: values by key, written in a file as an object
     * (`{ "3": true, "7": false }`). `SchemaField.keyKind` is `INT` or
     * `STRING`, `SchemaField.valueKind` is `BOOL`, `INT`, `FLOAT`,
     * `STRING` or `COLOR`. A `Map` of Haxe is one, and so is a type marked
     * `@table('Int', 'Bool')` (`IntBoolMap`...), which a converter makes
     * from the table (`SchemaField.tableType`).
     */
    var TABLE = 12;

    /** The name of the kind, as a file writes it (`"Int"`, `"Ref"`...), or null for `OTHER`. */
    public function toString():String {

        return switch (cast this : SchemaKind) {
            case INT: 'Int';
            case FLOAT: 'Float';
            case BOOL: 'Bool';
            case STRING: 'String';
            case COLOR: 'Color';
            case ENUM: 'Enum';
            case REF: 'Ref';
            case ROW: 'Row';
            case POINT: 'Point';
            case TILE: 'Tile';
            case ASSET: 'Asset';
            case TABLE: 'Table';
            case OTHER: null;
        }

    }

}

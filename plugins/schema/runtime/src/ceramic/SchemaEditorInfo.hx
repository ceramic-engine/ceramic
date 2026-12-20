package ceramic;

/**
 * What the `editor` of a type says, for what the app reads of it when it
 * runs. Every key is optional.
 */
typedef SchemaEditorOptions = {

    @:optional var width:Float;

    @:optional var height:Float;

    @:optional var anchorX:Float;

    @:optional var anchorY:Float;

    @:optional var color:String;

    @:optional var nineSlice:Array<Int>;

    @:optional var tileMode:String;

    @:optional var tileset:String;

    @:optional var tile:SchemaTile;

    @:optional var icon:Array<String>;

    @:optional var tags:Array<String>;

    @:optional var toc:Bool;

}

/**
 * What places an object of a type in a level: the `editor` of the type
 * (in a schema file, or in the `@schema` of a class), for what the app
 * reads of it when it runs. The rest of an `editor` is for the editor
 * alone and is not kept here.
 */
@:keep
class SchemaEditorInfo {

    /** Size in pixels, or -1 when the type gives none. */
    public var width(default, null):Float = -1;

    public var height(default, null):Float = -1;

    /** The point of an object put on its position, from 0 to 1 on each axis. */
    public var anchorX(default, null):Float = 0;

    public var anchorY(default, null):Float = 0;

    /** `"#RRGGBB"`, or null. */
    public var color(default, null):String = null;

    public var nineSlice(default, null):Array<Int> = null;

    public var tileMode(default, null):String = null;

    public var tileset(default, null):String = null;

    /** The tile an object of the type is drawn as, or null. */
    public var tile(default, null):SchemaTile = null;

    /** The names of the drawings of the icon of the type, or null. */
    public var icon(default, null):Array<String> = null;

    public var tags(default, null):Array<String> = null;

    /** The objects of the type are listed in the table of contents of a levels file. */
    public var toc(default, null):Bool = false;

    public function new(?options:SchemaEditorOptions) {

        if (options == null) return;
        if (Reflect.hasField(options, 'width')) width = options.width;
        if (Reflect.hasField(options, 'height')) height = options.height;
        if (Reflect.hasField(options, 'anchorX')) anchorX = options.anchorX;
        if (Reflect.hasField(options, 'anchorY')) anchorY = options.anchorY;
        if (options.color != null) color = options.color;
        if (options.nineSlice != null) nineSlice = options.nineSlice;
        if (options.tileMode != null) tileMode = options.tileMode;
        if (options.tileset != null) tileset = options.tileset;
        if (options.tile != null) tile = options.tile;
        if (options.icon != null) icon = options.icon;
        if (options.tags != null) tags = options.tags;
        if (options.toc == true) toc = true;

    }

}

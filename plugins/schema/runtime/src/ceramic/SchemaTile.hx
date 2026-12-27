package ceramic;

/**
 * The value of a field of type `Tile` of the schema: a rectangle of pixels
 * in one of the images of a tileset.
 */
class SchemaTile {

    /** The name of the tileset, or null when the field itself tells it. */
    public var tileset:String = null;

    /** The file of the image of the tileset the rectangle is in, or null for the first image. */
    public var image:String = null;

    /** The corner of the rectangle, in pixels of the image. */
    public var x:Int = 0;

    public var y:Int = 0;

    /** The size of the rectangle, in pixels. */
    public var width:Int = 0;

    public var height:Int = 0;

    public function new(?tileset:String, x:Int = 0, y:Int = 0, width:Int = 0, height:Int = 0, ?image:String) {

        this.tileset = tileset;
        this.image = image;
        this.x = x;
        this.y = y;
        this.width = width;
        this.height = height;

    }

}

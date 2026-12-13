package ceramic;

/**
 * What tells an object where it comes from, when it was created from a
 * file (see `Spawn`): given by what created it, a level or a fragment.
 */
class SpawnContext {

    /**
     * The id of what the object was created from, in its file: an entity
     * of a level, an item of a fragment. Unique in the whole project when
     * the file was written by the editor (see `Schema.spawned()`).
     */
    public var id:String = null;

    /**
     * The name given to what the object was created from, when it has
     * one: the name it is found by in its level or its fragment.
     */
    public var name:String = null;

    /** Where the object is placed, in pixels. */
    public var x:Float = 0;

    public var y:Float = 0;

    public var width:Float = 0;

    public var height:Float = 0;

    /** Where the object is in the grid of its layer, in a level. 0 elsewhere. */
    public var col:Int = 0;

    public var row:Int = 0;

    /** Whether the object came back from a save instead of being created. */
    public var restored:Bool = false;

    /** What the object was created from: a `LevelEntity`, or the item of a fragment. */
    public var source:Dynamic = null;

    /** What created the object: a `Level`, or a `Fragment`. */
    public var container:Dynamic = null;

    public function new() {}

}

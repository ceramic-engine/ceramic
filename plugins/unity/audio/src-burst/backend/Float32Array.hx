package backend;

import haxe.ds.Vector;

/**
 * A fixed number of 32 bit floats, when the worklets are compiled to
 * Burst C#.
 */
abstract Float32Array(Vector<Single>) from Vector<Single> to Vector<Single> {

    public var length(get, never):Int;

    inline public function new(size:Int) {
        this = new Vector<Single>(size);
    }

    inline function get_length():Int {
        return this.length;
    }

    @:arrayAccess
    public inline function get(index:Int):Float {
        return this[index];
    }

    @:arrayAccess
    public inline function set(index:Int, value:Float):Float {
        this[index] = value;
        return value;
    }

}

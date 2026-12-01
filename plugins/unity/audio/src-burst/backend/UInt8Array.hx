package backend;

import haxe.ds.Vector;

/**
 * A fixed number of small integers, when the worklets are compiled to
 * Burst C#. Each one takes the room of an `Int` there.
 */
abstract UInt8Array(Vector<Int>) from Vector<Int> to Vector<Int> {

    public var length(get, never):Int;

    inline public function new(size:Int) {
        this = new Vector<Int>(size);
    }

    inline function get_length():Int {
        return this.length;
    }

    @:arrayAccess
    public inline function get(index:Int):Int {
        return this[index];
    }

    @:arrayAccess
    public inline function set(index:Int, value:Int):Int {
        this[index] = value & 0xFF;
        return value;
    }

}

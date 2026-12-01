package backend;

/**
 * The samples a worklet processes, in the interpreter of Haxe: 32 bit
 * floats, so that a sample is rounded as it is in the generated code.
 */
abstract AudioFilterBuffer(haxe.io.Float32Array) from haxe.io.Float32Array to haxe.io.Float32Array {

    @:arrayAccess
    public inline function get(index: Int): Float {
        return this[index];
    }

    @:arrayAccess
    public inline function set(index: Int, value: Float): Float {
        this[index] = value;
        return value;
    }

}

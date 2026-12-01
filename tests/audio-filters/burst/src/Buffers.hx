package;

import ceramic.AudioFilterBuffer;

/**
 * A buffer of 32 bit float samples, as the worklets get it on each side.
 */
class Buffers {

    #if burst

    public static function create(length: Int): AudioFilterBuffer {
        return new haxe.ds.Vector<Single>(length).toPtr();
    }

    #else

    public static function create(length: Int): AudioFilterBuffer {
        return new haxe.io.Float32Array(length);
    }

    #end

}

package backend;

/**
 * The samples an audio filter worklet processes, when the worklets are
 * compiled to Burst C#: a pointer to 32 bit floats, planar (every sample of
 * the first channel, then every sample of the second one, and so on).
 */
abstract AudioFilterBuffer(burst.Ptr<Single>) from burst.Ptr<Single> to burst.Ptr<Single> {

    inline public function new(buffer:burst.Ptr<Single>) {
        this = buffer;
    }

    @:arrayAccess
    public inline function get(index:Int):Float {
        return this.get(index);
    }

    @:arrayAccess
    public inline function set(index:Int, value:Float):Float {
        this.set(index, value);
        return value;
    }

}

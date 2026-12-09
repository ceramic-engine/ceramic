package ceramic;

/**
 * What a tool needs to know to show a parameter of an audio filter: its
 * range, its unit and the value it starts with.
 *
 * @see AudioFilterTypes
 */
class AudioFilterParamInfo {

    /**
     * The name of the parameter: the name of its field on the filter.
     */
    public var name:String;

    /**
     * The lowest value that makes sense.
     */
    public var min:Float;

    /**
     * The highest value that makes sense.
     */
    public var max:Float;

    /**
     * The value a new filter has.
     */
    public var defaultValue:Float;

    /**
     * The unit of the value (`Hz`, `s`), or an empty string when it is a
     * plain number such as a volume.
     */
    public var unit:String;

    /**
     * Whether a control should move through the range by ratio rather than
     * by difference: frequencies and times are better set that way.
     */
    public var exponential:Bool;

    public function new(name:String, min:Float, max:Float, defaultValue:Float, unit:String = '', exponential:Bool = false) {

        this.name = name;
        this.min = min;
        this.max = max;
        this.defaultValue = defaultValue;
        this.unit = unit;
        this.exponential = exponential;

    }

}

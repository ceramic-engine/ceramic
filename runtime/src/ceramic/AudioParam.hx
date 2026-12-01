package ceramic;

/**
 * A named value the code sets and the audio follows: the intensity of a
 * fight, the health of the player, the speed of an engine. Curves set in
 * the mixer or on an event turn it into volumes, pitches, pans and filter
 * settings.
 *
 * A parameter can move to the value it is given instead of jumping to it:
 * `speed` is how much it can change in a second.
 *
 * ```haxe
 * audio.setParam(Params.INTENSITY, 0.8);
 * ```
 *
 * @see AudioMixer
 */
class AudioParam {

    /**
     * The name of the parameter.
     */
    public var name(default, null):String;

    /**
     * The lowest value the parameter can take.
     */
    public var min:Float = 0;

    /**
     * The highest value the parameter can take.
     */
    public var max:Float = 1;

    /**
     * The value the parameter starts with.
     */
    public var defaultValue:Float = 0;

    /**
     * How much the parameter can change in one second to reach the value
     * it was given. `0` makes it jump to that value.
     */
    public var speed:Float = 0;

    /**
     * The value the parameter was given, kept between `min` and `max`.
     */
    public var value(default, set):Float = 0;
    function set_value(value:Float):Float {
        if (value < min) value = min;
        if (value > max) value = max;
        this.value = value;
        if (speed <= 0) current = value;
        return value;
    }

    /**
     * The value curves read: on its way to `value` when `speed` is not `0`.
     */
    public var current(default, null):Float = 0;

    public function new(name:String) {

        this.name = name;

    }

    /**
     * Gives the parameter a value it takes at once, whatever its speed.
     */
    public function jump(value:Float):Void {

        this.value = value;
        current = this.value;

    }

    /**
     * Moves `current` towards `value`.
     * @return `true` if `current` changed
     */
    public function update(delta:Float):Bool {

        if (current == value) return false;

        if (speed <= 0) {
            current = value;
            return true;
        }

        final step = speed * delta;
        if (current < value) {
            current += step;
            if (current > value) current = value;
        }
        else {
            current -= step;
            if (current < value) current = value;
        }

        return true;

    }

    /**
     * Reads the settings of the parameter from the data of a file. A
     * parameter that is read for the first time takes its default value.
     */
    public function apply(data:Dynamic, isNew:Bool):Void {

        min = floatOf(data, 'min', 0);
        max = floatOf(data, 'max', 1);
        if (max < min) max = min;
        defaultValue = floatOf(data, 'value', min);
        speed = floatOf(data, 'speed', 0);

        if (isNew) jump(defaultValue);
        else value = value;

    }

    static function floatOf(data:Dynamic, field:String, fallback:Float):Float {

        final raw:Dynamic = data != null ? Reflect.field(data, field) : null;
        if (raw == null) return fallback;
        if (Std.isOfType(raw, Float) || Std.isOfType(raw, Int)) {
            final result:Float = raw;
            return Math.isNaN(result) ? fallback : result;
        }
        return fallback;

    }

}

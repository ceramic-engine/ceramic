package ceramic;

/**
 * The actual worklet class that will do the audio processing of a given `AudioFilter`.
 * 
 * AudioFilterWorklet is the base class for implementing custom audio effects and
 * processors. Each worklet runs in the audio processing pipeline and can modify
 * audio data in real-time.
 * 
 * Features:
 * - Automatic parameter management via @param metadata
 * - Support for boolean, int, and float parameters
 * - Per-bus audio processing
 * 
 * To create a custom filter:
 * 1. Extend this class
 * 2. Mark parameters with @param metadata
 * 3. Override the process() method
 * 4. Create an AudioFilter wrapper for public API
 * 
 * ```haxe
 * class MyEchoWorklet extends AudioFilterWorklet {
 *     @param public var delay:Float = 0.5;
 *     @param public var feedback:Float = 0.3;
 *     @param public var mix:Float = 0.5;
 *     
 *     var delayBuffer:Array<Float> = [];
 *     var writePos:Int = 0;
 *     
 *     override function process(buffer:AudioFilterBuffer, samples:Int, 
 *                              channels:Int, sampleRate:Float, time:Float):Void {
 *         // Implement echo effect here
 *     }
 * }
 * ```
 * 
 * @see AudioFilter
 * @see AudioFilters
 * @see AudioFilterBuffer
 */
#if (!macro && !display && !completion)
@:autoBuild(ceramic.macros.AudioFiltersMacro.buildWorklet())
#end
abstract class AudioFilterWorklet {

    /**
     * The id of the audio filter this worklet is associated with
     */
    public final filterId:Int;

    /**
     * The bus this filter is attached to.
     *
     * Set by the constructor and never changed after: the worklet is handed
     * to the audio thread once it is built, so no synchronization is needed
     * to read it from there.
     */
    public var bus:Int = -1;

    /**
     * Whether this filter is currently active
     */
    public var active:Bool = true;

    /**
     * Internal storage for filter parameters.
     *
     * A fixed-size vector, allocated by the worklet itself (the generated
     * constructor) from the number of fields marked with `@param`.
     */
    private var params:haxe.ds.Vector<Float> = new haxe.ds.Vector<Float>(0);

    /**
     * Get a boolean parameter at the given position (0-based).
     * Parameters are stored as floats where 0 = false, non-zero = true.
     * @param index Parameter index (order matches @param field declaration order)
     * @return Boolean value of the parameter
     */
    private function getBool(index:Int):Bool {
        return params[index] != 0;
    }

    /**
     * Get an int parameter at the given position (0-based).
     * The float value is truncated to an integer.
     * @param index Parameter index (order matches @param field declaration order)
     * @return Integer value of the parameter
     */
    private function getInt(index:Int):Int {
        return Std.int(params[index]);
    }

    /**
     * Get a float parameter at the given position (0-based).
     * @param index Parameter index (order matches @param field declaration order)
     * @return Float value of the parameter
     */
    private function getFloat(index:Int):Float {
        return params[index];
    }

    /**
     * Creates a new audio filter worklet.
     * @param filterId Unique identifier for this filter instance
     * @param bus Audio bus ID where this filter will process audio
     */
    public function new(filterId:Int, bus:Int) {
        this.filterId = filterId;
        this.bus = bus;
    }

    /**
     * Return the number of parameters this filter has.
     * (automatically generated from fields marked with `@param`, no need to override it)
     */
    public function numParams():Int {
        return 0;
    }

    /**
     * Process audio buffer in place. Override this method to implement custom filtering.
     * CAUTION: this may be called from a background thread (the audio thread on native
     * platforms). Do not allocate here (no `new`, no array that grows): create what the
     * worklet needs in its field initializers, which run when the worklet is created.
     * @param buffer The audio buffer to process (modify in place, planar layout: one channel after another, not interleaved)
     * @param samples Number of samples per channel
     * @param channels Number of audio channels (1 = mono, 2 = stereo)
     * @param sampleRate Sample rate in Hz
     * @param time Current playback time in seconds
     */
    public abstract function process(buffer:AudioFilterBuffer, samples:Int, channels:Int, sampleRate:Float, time:Float):Void;

}

